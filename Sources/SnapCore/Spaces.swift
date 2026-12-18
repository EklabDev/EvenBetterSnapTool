import CoreGraphics
import Foundation

/// One entry of the window server's on-screen window list (CGWindowListCopyWindowInfo),
/// reduced to what EvenBetterSnap needs. Only windows on the active Space of each
/// display are "on screen", which is how snap groups tell Spaces apart without
/// private APIs.
public struct OnScreenWindow: Hashable, Sendable {
    public let windowID: UInt32
    public let pid: Int32
    public let bounds: CGRect
    public let layer: Int
    public let alpha: Double
    public let ownerName: String

    public init(windowID: UInt32, pid: Int32, bounds: CGRect, layer: Int = 0, alpha: Double = 1, ownerName: String = "") {
        self.windowID = windowID; self.pid = pid; self.bounds = bounds
        self.layer = layer; self.alpha = alpha; self.ownerName = ownerName
    }
}

public enum WindowMatching {
    /// The on-screen window of process `pid` whose bounds match an Accessibility frame.
    /// Nil means that window is not on the active Space (or is minimised / hidden).
    public static func match(pid: Int32, frame: CGRect, in list: [OnScreenWindow],
                             tolerance: CGFloat = 2) -> OnScreenWindow? {
        list.first {
            $0.pid == pid && $0.layer == 0
                && abs($0.bounds.minX - frame.minX) <= tolerance && abs($0.bounds.minY - frame.minY) <= tolerance
                && abs($0.bounds.width - frame.width) <= tolerance && abs($0.bounds.height - frame.height) <= tolerance
        }
    }

    /// Members of a snap group that are on the active Space. Linked resize, divider
    /// handles and "replace the window in this zone" only ever look at these, so
    /// windows snapped on another desktop are neither moved nor evicted.
    public static func visible<ID: Hashable>(_ members: [ID: CGRect], pid: (ID) -> Int32,
                                             in list: [OnScreenWindow]) -> [ID: CGRect] {
        members.filter { match(pid: pid($0.key), frame: $0.value, in: list) != nil }
    }

    /// Ordinary app windows a user could snap: normal layer, visible, not tiny,
    /// not ours, not already snapped (by window id).
    public static func assistCandidates(_ list: [OnScreenWindow], ownPID: Int32,
                                        excluding: Set<UInt32>, minSize: CGFloat = 80) -> [OnScreenWindow] {
        list.filter {
            $0.layer == 0 && $0.alpha > 0.01 && $0.pid != ownPID && !excluding.contains($0.windowID)
                && $0.bounds.width >= minSize && $0.bounds.height >= minSize
        }
    }
}

/// Decides when Accessibility move/resize notifications should be trusted.
/// Switching Spaces makes some apps post moves for windows that didn't really move,
/// which used to look like "the user dragged this window out of its group".
public struct SpaceChangeGuard: Sendable {
    public let grace: TimeInterval
    public private(set) var lastChange: TimeInterval?

    public init(grace: TimeInterval = 1.0) { self.grace = grace }

    public mutating func spaceDidChange(at now: TimeInterval) { lastChange = now }

    public func isSettling(at now: TimeInterval) -> Bool {
        guard let lastChange else { return false }
        return now - lastChange < grace
    }

    /// A window only leaves its group when it was really dragged: its size stayed the
    /// same while it moved, the left mouse button is down, and no Space switch is settling.
    public func shouldDetach(isPlainMove: Bool, mouseButtonDown: Bool, now: TimeInterval) -> Bool {
        isPlainMove && mouseButtonDown && !isSettling(at: now)
    }
}
