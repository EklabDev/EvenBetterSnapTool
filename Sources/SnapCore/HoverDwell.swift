import CoreGraphics
import Foundation

/// How long the cursor must rest on an island item to activate it.
public enum DwellTimes {
    /// Hover a layout thumbnail this long to pick it for the display.
    public static let pickLayout: TimeInterval = 0.7
    /// Hover the "Clear layout" island this long to forget the display's layout.
    public static let clearLayout: TimeInterval = 1.0
}

/// "Hover over something for N seconds to activate it." Pure state machine: feed it
/// the thing under the cursor (or nil) and the current time; it reports progress
/// (0...1) and fires exactly once when the cursor has stayed on the same target for
/// `duration`. Changing or losing the target starts over.
public struct HoverDwell {
    public let duration: TimeInterval
    public private(set) var target: AnyHashable?
    private var startedAt: TimeInterval?
    private var hasFired = false

    public init(duration: TimeInterval) {
        self.duration = duration
    }

    public mutating func update(target newTarget: AnyHashable?, now: TimeInterval) -> (progress: Double, fired: Bool) {
        guard let newTarget else {
            reset()
            return (0, false)
        }
        if newTarget != target || startedAt == nil {
            target = newTarget
            startedAt = now
            hasFired = false
        }
        let elapsed = now - (startedAt ?? now)
        let progress = duration <= 0 ? 1 : min(1, max(0, elapsed / duration))
        if progress >= 1, !hasFired {
            hasFired = true
            return (1, true)
        }
        return (progress, false)
    }

    public mutating func reset() {
        target = nil
        startedAt = nil
        hasFired = false
    }
}

extension LayoutCatalog {
    /// A layout by id among the layouts offered for `orientation`. Nil if the id
    /// isn't offered (any more), in which case the island is shown again.
    public static func layout(id: String, for orientation: Orientation) -> SnapLayout? {
        layouts(for: orientation).first { $0.id == id }
    }
}

extension SnapLayout {
    /// Which zones already hold a window: zone index -> index into `windows`. A window
    /// occupies the zone it mostly covers (more than half of the smaller of the two).
    public func occupiedZones(by windows: [CGRect], in area: CGRect, gap: CGFloat = 0) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for (zi, zone) in zones.enumerated() {
            let z = zone.frame(in: area, gap: gap)
            var best: (index: Int, ratio: CGFloat)?
            for (wi, w) in windows.enumerated() {
                let i = z.intersection(w)
                guard !i.isNull else { continue }
                let smaller = min(z.width * z.height, w.width * w.height)
                guard smaller > 0 else { continue }
                let ratio = i.width * i.height / smaller
                if ratio > 0.5, ratio > (best?.ratio ?? 0) { best = (wi, ratio) }
            }
            if let best { out[zi] = best.index }
        }
        return out
    }

    /// Index of the zone containing `point`, where zones are laid out over `area`.
    /// Points outside the area are clamped onto its edge, so the cursor in the menu
    /// bar still picks a top zone.
    public func zoneIndex(at point: CGPoint, in area: CGRect) -> Int? {
        guard area.width > 0, area.height > 0 else { return nil }
        let below1 = 1 - 1e-9
        let u = min(below1, max(0, Double((point.x - area.minX) / area.width)))
        let v = min(below1, max(0, Double((point.y - area.minY) / area.height)))
        return zones.firstIndex { u >= $0.x && u < $0.x + $0.w && v >= $0.y && v < $0.y + $0.h }
    }
}
