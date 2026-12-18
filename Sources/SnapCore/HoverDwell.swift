import CoreGraphics
import Foundation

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
    /// isn't offered there (e.g. the display was rotated since it was saved).
    public static func layout(id: String, for orientation: Orientation) -> SnapLayout? {
        layouts(for: orientation).first { $0.id == id }
    }
}

extension SnapLayout {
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
