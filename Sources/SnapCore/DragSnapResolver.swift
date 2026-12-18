import CoreGraphics
import Foundation

public enum EdgeRegion: Equatable, Sendable {
    case left, right, top, bottom
    case topLeft, topRight, bottomLeft, bottomRight
}

/// Decides where a window being dragged should snap, based on the cursor.
public enum DragSnapResolver {
    /// - Parameters:
    ///   - cursor: cursor position in screen space.
    ///   - screen: the full frame of the display under the cursor (screen space).
    ///   - threshold: how close to the edge (pt) counts as "at the edge".
    ///   - cornerSize: how far from a corner still counts as the corner.
    public static func region(cursor: CGPoint, screen: CGRect,
                              threshold: CGFloat = 6, cornerSize: CGFloat = 60) -> EdgeRegion? {
        guard screen.insetBy(dx: -2, dy: -2).contains(cursor) else { return nil }
        let atLeft = cursor.x <= screen.minX + threshold
        let atRight = cursor.x >= screen.maxX - threshold - 1
        let atTop = cursor.y <= screen.minY + threshold
        let atBottom = cursor.y >= screen.maxY - threshold - 1
        let nearLeft = cursor.x <= screen.minX + cornerSize
        let nearRight = cursor.x >= screen.maxX - cornerSize
        let nearTop = cursor.y <= screen.minY + cornerSize
        let nearBottom = cursor.y >= screen.maxY - cornerSize

        if (atLeft && nearTop) || (atTop && nearLeft) { return .topLeft }
        if (atRight && nearTop) || (atTop && nearRight) { return .topRight }
        if (atLeft && nearBottom) || (atBottom && nearLeft) { return .bottomLeft }
        if (atRight && nearBottom) || (atBottom && nearRight) { return .bottomRight }
        if atLeft { return .left }
        if atRight { return .right }
        if atTop { return .top }
        if atBottom { return .bottom }
        return nil
    }

    /// The zone an edge maps to. Portrait displays treat top/bottom as halves
    /// (instead of top = maximize), which is what stacking rows needs.
    public static func unitRect(for region: EdgeRegion, orientation: Orientation) -> UnitRect? {
        switch (region, orientation) {
        case (.left, _): return UnitRect(0, 0, 0.5, 1)
        case (.right, _): return UnitRect(0.5, 0, 0.5, 1)
        case (.top, .landscape): return .full
        case (.top, .portrait): return UnitRect(0, 0, 1, 0.5)
        case (.bottom, .landscape): return nil // bottom edge is usually the Dock
        case (.bottom, .portrait): return UnitRect(0, 0.5, 1, 0.5)
        case (.topLeft, _): return UnitRect(0, 0, 0.5, 0.5)
        case (.topRight, _): return UnitRect(0.5, 0, 0.5, 0.5)
        case (.bottomLeft, _): return UnitRect(0, 0.5, 0.5, 0.5)
        case (.bottomRight, _): return UnitRect(0.5, 0.5, 0.5, 0.5)
        }
    }

    /// The hot area at the top centre of a display that opens the layout picker
    /// (like Windows 11 snap layouts) while a window is being dragged.
    public static func layoutPickerTrigger(screen: CGRect, width: CGFloat = 360, height: CGFloat = 8) -> CGRect {
        CGRect(x: screen.midX - width / 2, y: screen.minY, width: width, height: height)
    }
}
