import CoreGraphics
import Foundation

/// All geometry in SnapCore uses "screen space": origin at the top-left of the
/// primary display, y grows downward. That is the same space the macOS
/// Accessibility API uses for window positions, so no flipping is needed there.

public enum Orientation: String, Codable, Sendable {
    case landscape, portrait

    public init(size: CGSize) {
        self = size.height > size.width ? .portrait : .landscape
    }
}

/// A rectangle expressed as fractions (0...1) of a screen's usable area.
public struct UnitRect: Equatable, Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double

    public init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }

    public static let full = UnitRect(0, 0, 1, 1)

    /// Converts to a pixel frame inside `area`. Edges are rounded independently so two
    /// zones that share a fractional edge always share the exact same pixel edge.
    /// `gap` is the space left between neighbouring windows and around the outside.
    public func frame(in area: CGRect, gap: CGFloat = 0) -> CGRect {
        func px(_ f: Double, _ origin: CGFloat, _ length: CGFloat) -> CGFloat {
            (origin + length * CGFloat(f)).rounded()
        }
        var left = px(x, area.minX, area.width)
        var right = px(x + w, area.minX, area.width)
        var top = px(y, area.minY, area.height)
        var bottom = px(y + h, area.minY, area.height)
        if gap > 0 {
            let eps = 0.0001
            left += x < eps ? gap : gap / 2
            right -= (x + w) > 1 - eps ? gap : gap / 2
            top += y < eps ? gap : gap / 2
            bottom -= (y + h) > 1 - eps ? gap : gap / 2
            left = left.rounded(.down); top = top.rounded(.down)
            right = right.rounded(.down); bottom = bottom.rounded(.down)
        }
        return CGRect(x: left, y: top, width: max(0, right - left), height: max(0, bottom - top))
    }
}

/// A named arrangement of zones, e.g. "3 rows".
public struct SnapLayout: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let zones: [UnitRect]

    public init(id: String, name: String, zones: [UnitRect]) {
        self.id = id; self.name = name; self.zones = zones
    }

    /// Equal columns × rows, zones ordered row by row.
    public static func grid(columns: Int, rows: Int, id: String? = nil, name: String? = nil) -> SnapLayout {
        var zones: [UnitRect] = []
        for r in 0..<rows {
            for c in 0..<columns {
                zones.append(UnitRect(Double(c) / Double(columns), Double(r) / Double(rows),
                                      1 / Double(columns), 1 / Double(rows)))
            }
        }
        return SnapLayout(id: id ?? "grid\(columns)x\(rows)",
                          name: name ?? "\(columns)×\(rows)", zones: zones)
    }

    /// Side-by-side columns with the given relative widths.
    public static func columns(_ weights: [Double], id: String, name: String) -> SnapLayout {
        let total = weights.reduce(0, +)
        var x = 0.0
        let zones = weights.map { wgt -> UnitRect in
            defer { x += wgt / total }
            return UnitRect(x, 0, wgt / total, 1)
        }
        return SnapLayout(id: id, name: name, zones: zones)
    }

    /// Stacked rows with the given relative heights (the portrait-monitor case).
    public static func rows(_ weights: [Double], id: String, name: String) -> SnapLayout {
        let total = weights.reduce(0, +)
        var y = 0.0
        let zones = weights.map { wgt -> UnitRect in
            defer { y += wgt / total }
            return UnitRect(0, y, 1, wgt / total)
        }
        return SnapLayout(id: id, name: name, zones: zones)
    }
}

public enum LayoutCatalog {
    public static let landscape: [SnapLayout] = [
        .columns([1, 1], id: "cols2", name: "Halves"),
        .columns([2, 1], id: "cols21", name: "⅔ + ⅓"),
        .columns([1, 1, 1], id: "cols3", name: "Thirds"),
        .columns([1, 2, 1], id: "cols121", name: "Focus centre"),
        .grid(columns: 2, rows: 2, id: "quad", name: "Quarters"),
        .grid(columns: 3, rows: 2, id: "six", name: "Sixths"),
    ]

    public static let portrait: [SnapLayout] = [
        .rows([1, 1], id: "rows2", name: "2 rows"),
        .rows([1, 1, 1], id: "rows3", name: "3 rows"),
        .rows([1, 1, 1, 1], id: "rows4", name: "4 rows"),
        .rows([2, 1], id: "rows21", name: "⅔ + ⅓ rows"),
        SnapLayout(id: "top1bottom2", name: "1 over 2", zones: [
            UnitRect(0, 0, 1, 0.5), UnitRect(0, 0.5, 0.5, 0.5), UnitRect(0.5, 0.5, 0.5, 0.5),
        ]),
        .grid(columns: 2, rows: 2, id: "quad", name: "Quarters"),
    ]

    public static func layouts(for orientation: Orientation) -> [SnapLayout] {
        orientation == .portrait ? portrait : landscape
    }
}
