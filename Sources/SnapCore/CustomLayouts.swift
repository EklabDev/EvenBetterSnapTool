import CoreGraphics
import Foundation

/// Which displays a custom layout is offered on.
public enum ScreenFilter: String, Codable, CaseIterable, Sendable {
    case all, landscape, portrait

    public func includes(_ orientation: Orientation) -> Bool {
        switch self {
        case .all: return true
        case .landscape: return orientation == .landscape
        case .portrait: return orientation == .portrait
        }
    }

    public var title: String {
        switch self {
        case .all: return "All screens"
        case .landscape: return "Landscape only"
        case .portrait: return "Portrait only"
        }
    }
}

/// A layout the user drew in the Layout Editor.
public struct CustomLayout: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var zones: [UnitRect]
    public var screens: ScreenFilter

    public init(id: UUID = UUID(), name: String, zones: [UnitRect] = [], screens: ScreenFilter = .all) {
        self.id = id; self.name = name; self.zones = zones; self.screens = screens
    }

    /// Id used in the island and when saved for a display. Prefixed so it can never
    /// collide with a built-in id.
    public var layoutID: String { "custom-\(id.uuidString)" }

    public var snapLayout: SnapLayout { SnapLayout(id: layoutID, name: name, zones: zones) }

    public static func encode(_ layouts: [CustomLayout]) throws -> Data {
        try JSONEncoder().encode(layouts)
    }

    public static func decode(_ data: Data) throws -> [CustomLayout] {
        try JSONDecoder().decode([CustomLayout].self, from: data)
    }
}

extension LayoutCatalog {
    /// Island contents for a display: the defaults, then the custom layouts offered
    /// for its orientation (in the editor's order). Custom layouts with no zones are skipped.
    public static func layouts(for orientation: Orientation, custom: [CustomLayout]) -> [SnapLayout] {
        layouts(for: orientation) + custom
            .filter { $0.screens.includes(orientation) && !$0.zones.isEmpty }
            .map(\.snapLayout)
    }

    /// A layout by id among what the island offers on a display of `orientation`.
    /// Nil if it's gone (deleted, or filtered out for this orientation).
    public static func layout(id: String, for orientation: Orientation, custom: [CustomLayout]) -> SnapLayout? {
        layouts(for: orientation, custom: custom).first { $0.id == id }
    }
}

/// Which edges of a zone a resize handle moves.
public struct ZoneEdges: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let left = ZoneEdges(rawValue: 1)
    public static let right = ZoneEdges(rawValue: 2)
    public static let top = ZoneEdges(rawValue: 4)
    public static let bottom = ZoneEdges(rawValue: 8)
}

/// Grid snapping for the Layout Editor. All values are unit fractions (0...1) of
/// the screen; `steps` is the grid resolution (12 = twelfths). Every edge lands on
/// a multiple of 1/steps, so zones drawn next to each other share exact edges and
/// linked co-resize treats them as neighbours.
public enum ZoneGrid {
    public static let stepChoices = [4, 6, 8, 12, 24]

    /// Rounds to the nearest grid line, clamped to 0...1.
    public static func snap(_ v: Double, steps: Int) -> Double {
        let s = Double(max(1, steps))
        return min(1, max(0, (v * s).rounded() / s))
    }

    /// The zone for a drag from `a` to `b` (unit points, any direction, may be outside
    /// 0...1). Nil if it collapses to nothing on the grid.
    public static func zone(from a: CGPoint, to b: CGPoint, steps: Int) -> UnitRect? {
        let left = snap(Double(min(a.x, b.x)), steps: steps)
        let right = snap(Double(max(a.x, b.x)), steps: steps)
        let top = snap(Double(min(a.y, b.y)), steps: steps)
        let bottom = snap(Double(max(a.y, b.y)), steps: steps)
        guard right - left > 1e-9, bottom - top > 1e-9 else { return nil }
        return UnitRect(left, top, right - left, bottom - top)
    }

    /// `zone` moved by (du, dv), snapped to the grid and kept inside the screen.
    public static func move(_ zone: UnitRect, du: Double, dv: Double, steps: Int) -> UnitRect {
        let x = min(max(0, snap(zone.x + du, steps: steps)), max(0, 1 - zone.w))
        let y = min(max(0, snap(zone.y + dv, steps: steps)), max(0, 1 - zone.h))
        return UnitRect(x, y, zone.w, zone.h)
    }

    /// `zone` with `edges` dragged to the unit point `p`, snapped. A zone never gets
    /// smaller than one grid step and never leaves the screen.
    public static func resize(_ zone: UnitRect, edges: ZoneEdges, to p: CGPoint, steps: Int) -> UnitRect {
        let step = 1 / Double(max(1, steps))
        var left = zone.x, right = zone.x + zone.w
        var top = zone.y, bottom = zone.y + zone.h
        if edges.contains(.left) { left = min(snap(Double(p.x), steps: steps), right - step) }
        if edges.contains(.right) { right = max(snap(Double(p.x), steps: steps), left + step) }
        if edges.contains(.top) { top = min(snap(Double(p.y), steps: steps), bottom - step) }
        if edges.contains(.bottom) { bottom = max(snap(Double(p.y), steps: steps), top + step) }
        left = max(0, left); top = max(0, top)
        right = min(1, right); bottom = min(1, bottom)
        return UnitRect(left, top, right - left, bottom - top)
    }

    /// Indices of zones that overlap another zone (touching edges don't count).
    public static func overlapping(_ zones: [UnitRect]) -> Set<Int> {
        var out = Set<Int>()
        let eps = 1e-9
        for i in zones.indices {
            for j in zones.indices where j > i {
                let a = zones[i], b = zones[j]
                let w = min(a.x + a.w, b.x + b.w) - max(a.x, b.x)
                let h = min(a.y + a.h, b.y + b.h) - max(a.y, b.y)
                if w > eps, h > eps { out.insert(i); out.insert(j) }
            }
        }
        return out
    }
}
