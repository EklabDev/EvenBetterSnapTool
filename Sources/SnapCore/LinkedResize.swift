import CoreGraphics
import Foundation

/// The heart of "co-resize": snapped windows that share an edge behave like
/// panes separated by a splitter. Pure functions over frames, keyed by any ID.
public struct LinkedResizeConfig: Sendable {
    /// Space between neighbouring windows.
    public var gap: CGFloat
    /// How far apart two edges may be and still count as shared. Some apps
    /// (Terminal, iTerm) size in character-cell steps, so this is generous.
    public var tolerance: CGFloat
    public var minSize: CGSize

    public init(gap: CGFloat = 0, tolerance: CGFloat = 16, minSize: CGSize = CGSize(width: 160, height: 100)) {
        self.gap = gap; self.tolerance = tolerance; self.minSize = minSize
    }
}

public enum DividerAxis: Equatable, Sendable {
    /// A vertical line at x = position (windows side by side).
    case vertical
    /// A horizontal line at y = position (windows stacked in rows).
    case horizontal
}

public struct Divider<ID: Hashable>: Equatable {
    public var axis: DividerAxis
    /// Centre of the gap between the windows, in screen space.
    public var position: CGFloat
    /// Extent along the line (y range for vertical, x range for horizontal).
    public var start: CGFloat
    public var end: CGFloat
    /// Windows whose right (or bottom) edge sits on this divider.
    public var leading: Set<ID>
    /// Windows whose left (or top) edge sits on this divider.
    public var trailing: Set<ID>
}

public enum LinkedResize {

    static func overlap(_ a0: CGFloat, _ a1: CGFloat, _ b0: CGFloat, _ b1: CGFloat) -> CGFloat {
        min(a1, b1) - max(a0, b0)
    }

    /// One member changed from its stored frame to `newFrame`. Returns the new
    /// frames for neighbours whose shared edge must follow. Only neighbours
    /// that actually change are returned.
    public static func propagate<ID: Hashable>(frames: [ID: CGRect], changed id: ID, to newFrame: CGRect,
                                               config: LinkedResizeConfig = .init()) -> [ID: CGRect] {
        guard let old = frames[id] else { return [:] }
        let g = config.gap, tol = config.tolerance
        var result: [ID: CGRect] = [:]

        for (otherID, original) in frames where otherID != id {
            var n = result[otherID] ?? original
            var left = n.minX, right = n.maxX, top = n.minY, bottom = n.maxY
            let vOverlap = overlap(old.minY, old.maxY, n.minY, n.maxY) > 1
            let hOverlap = overlap(old.minX, old.maxX, n.minX, n.maxX) > 1

            // Right edge of the changed window moved -> neighbour on the right follows.
            if vOverlap, abs(old.maxX - newFrame.maxX) > 0.5, abs(n.minX - (old.maxX + g)) <= tol {
                left = min(newFrame.maxX + g, right - config.minSize.width)
            }
            // Left edge moved -> neighbour on the left follows.
            if vOverlap, abs(old.minX - newFrame.minX) > 0.5, abs(n.maxX + g - old.minX) <= tol {
                right = max(newFrame.minX - g, left + config.minSize.width)
            }
            // Bottom edge moved -> row below follows.
            if hOverlap, abs(old.maxY - newFrame.maxY) > 0.5, abs(n.minY - (old.maxY + g)) <= tol {
                top = min(newFrame.maxY + g, bottom - config.minSize.height)
            }
            // Top edge moved -> row above follows.
            if hOverlap, abs(old.minY - newFrame.minY) > 0.5, abs(n.maxY + g - old.minY) <= tol {
                bottom = max(newFrame.minY - g, top + config.minSize.height)
            }

            let updated = CGRect(x: left, y: top, width: right - left, height: bottom - top)
            if updated != n {
                n = updated
                result[otherID] = n
            }
        }
        return result
    }

    /// True when a window was dragged (moved without changing size), which
    /// means the user is pulling it out of its snap group.
    public static func isPlainMove(from old: CGRect, to new: CGRect, sizeTolerance: CGFloat = 2) -> Bool {
        abs(old.width - new.width) <= sizeTolerance &&
            abs(old.height - new.height) <= sizeTolerance &&
            (abs(old.minX - new.minX) > 2 || abs(old.minY - new.minY) > 2)
    }

    /// Finds every shared edge in a group. Collinear edges are merged into a single
    /// divider, so dragging the middle line of a 2×2 grid moves all four windows.
    public static func dividers<ID: Hashable>(frames: [ID: CGRect], config: LinkedResizeConfig = .init()) -> [Divider<ID>] {
        let g = config.gap, tol = config.tolerance
        var result: [Divider<ID>] = []

        func add(_ axis: DividerAxis, _ pos: CGFloat, _ s: CGFloat, _ e: CGFloat, _ a: ID, _ b: ID) {
            if let i = result.firstIndex(where: { $0.axis == axis && abs($0.position - pos) <= tol }) {
                result[i].start = min(result[i].start, s)
                result[i].end = max(result[i].end, e)
                result[i].leading.insert(a)
                result[i].trailing.insert(b)
            } else {
                result.append(Divider(axis: axis, position: pos, start: s, end: e, leading: [a], trailing: [b]))
            }
        }

        let items = Array(frames)
        for (ida, a) in items {
            for (idb, b) in items where ida != idb {
                // a on the left of b
                if abs(a.maxX + g - b.minX) <= tol, overlap(a.minY, a.maxY, b.minY, b.maxY) > 1 {
                    add(.vertical, ((a.maxX + b.minX) / 2).rounded(),
                        max(a.minY, b.minY), min(a.maxY, b.maxY), ida, idb)
                }
                // a above b
                if abs(a.maxY + g - b.minY) <= tol, overlap(a.minX, a.maxX, b.minX, b.maxX) > 1 {
                    add(.horizontal, ((a.maxY + b.minY) / 2).rounded(),
                        max(a.minX, b.minX), min(a.maxX, b.maxX), ida, idb)
                }
            }
        }
        return result
    }

    /// Moves a divider by `delta` points, resizing every window on both sides.
    /// The delta is clamped so no window gets smaller than `minSize`.
    public static func move<ID: Hashable>(_ divider: Divider<ID>, by delta: CGFloat, frames: [ID: CGRect],
                                          config: LinkedResizeConfig = .init()) -> [ID: CGRect] {
        let vertical = divider.axis == .vertical
        let minLen = vertical ? config.minSize.width : config.minSize.height
        func length(_ r: CGRect) -> CGFloat { vertical ? r.width : r.height }

        var d = delta
        for id in divider.leading { if let r = frames[id] { d = max(d, minLen - length(r)) } }
        for id in divider.trailing { if let r = frames[id] { d = min(d, length(r) - minLen) } }
        guard abs(d) > 0.01 else { return [:] }

        var out: [ID: CGRect] = [:]
        for id in divider.leading {
            guard var r = frames[id] else { continue }
            if vertical { r.size.width += d } else { r.size.height += d }
            out[id] = r
        }
        for id in divider.trailing {
            guard var r = out[id] ?? frames[id] else { continue }
            if vertical { r.origin.x += d; r.size.width -= d } else { r.origin.y += d; r.size.height -= d }
            out[id] = r
        }
        return out
    }

    /// Keyboard grow/shrink: moves the focused window's shared edges outward
    /// (grow) or inward (shrink) by `step`, and its neighbours follow.
    /// Returns new frames for the window and its neighbours.
    public static func nudge<ID: Hashable>(_ id: ID, step: CGFloat, frames: [ID: CGRect],
                                           config: LinkedResizeConfig = .init()) -> [ID: CGRect] {
        var out: [ID: CGRect] = [:]
        var current = frames
        for divider in dividers(frames: frames, config: config) {
            // Leading side grows when the divider moves forward, trailing when it moves back.
            let delta: CGFloat
            if divider.leading.contains(id) { delta = step }
            else if divider.trailing.contains(id) { delta = -step }
            else { continue }
            let moved = move(divider, by: delta, frames: current, config: config)
            for (k, v) in moved { out[k] = v; current[k] = v }
        }
        return out
    }
}
