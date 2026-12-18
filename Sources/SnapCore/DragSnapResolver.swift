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

    /// The hot area at the top centre of a display that opens the layout island
    /// while a window is being dragged: the display's menu-bar area plus `below` points
    /// under the top of its usable area, centred and `width` wide (clamped to the
    /// display). Every display gets its own, in its own coordinates, and it reaches far
    /// enough down that the cursor can enter it even when macOS stops the dragged
    /// window (and the cursor holding it) below the menu bar, or the notch sits at the
    /// very top centre.
    /// - Parameters:
    ///   - screen: the display's full frame (screen space).
    ///   - visible: the display's usable frame (screen space), i.e. minus menu bar and Dock.
    public static func layoutPickerTrigger(screen: CGRect, visible: CGRect,
                                           width: CGFloat = 360, below: CGFloat = 24) -> CGRect {
        let w = min(width, screen.width)
        let menuBar = max(0, visible.minY - screen.minY)
        let h = min(screen.height, menuBar + below)
        return CGRect(x: screen.midX - w / 2, y: screen.minY, width: w, height: h)
    }

    /// When a display already has a saved layout, its grid backdrop comes up as soon as
    /// the dragged window's cursor gets near the island: a wider, deeper area than the
    /// trigger (twice as wide, reaching `below` points under the top of the usable area).
    public static func layoutGridProximity(screen: CGRect, visible: CGRect,
                                           triggerWidth: CGFloat = 360, below: CGFloat = 120) -> CGRect {
        layoutPickerTrigger(screen: screen, visible: visible, width: triggerWidth * 2, below: below)
    }
}
