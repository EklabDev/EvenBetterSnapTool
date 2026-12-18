import CoreGraphics
import Foundation

/// Keyboard-driven snap commands. Many are orientation-aware: on a portrait
/// display "thirds" become rows instead of columns.
public enum SnapAction: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case maximize, center
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, middleThird, lastThird, firstTwoThirds, lastTwoThirds
    case row1of4, row2of4, row3of4, row4of4
    case restore, nextDisplay
    case growFocused, shrinkFocused

    public var title: String {
        switch self {
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .maximize: return "Maximize"
        case .center: return "Center"
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        case .firstThird: return "First Third (left / top row)"
        case .middleThird: return "Middle Third"
        case .lastThird: return "Last Third (right / bottom row)"
        case .firstTwoThirds: return "First Two Thirds"
        case .lastTwoThirds: return "Last Two Thirds"
        case .row1of4: return "Row 1 of 4"
        case .row2of4: return "Row 2 of 4"
        case .row3of4: return "Row 3 of 4"
        case .row4of4: return "Row 4 of 4"
        case .restore: return "Restore Previous Size"
        case .nextDisplay: return "Move to Next Display"
        case .growFocused: return "Grow Window (pushes snapped neighbours)"
        case .shrinkFocused: return "Shrink Window (neighbours fill the space)"
        }
    }

    /// The zone this action targets, or nil for actions that are not a plain zone.
    public func unitRect(for orientation: Orientation) -> UnitRect? {
        let portrait = orientation == .portrait
        // Lays out "slot i of n along the long axis".
        func along(_ start: Double, _ length: Double) -> UnitRect {
            portrait ? UnitRect(0, start, 1, length) : UnitRect(start, 0, length, 1)
        }
        switch self {
        case .leftHalf: return UnitRect(0, 0, 0.5, 1)
        case .rightHalf: return UnitRect(0.5, 0, 0.5, 1)
        case .topHalf: return UnitRect(0, 0, 1, 0.5)
        case .bottomHalf: return UnitRect(0, 0.5, 1, 0.5)
        case .maximize: return .full
        case .center: return portrait ? UnitRect(0.05, 0.2, 0.9, 0.6) : UnitRect(0.2, 0.1, 0.6, 0.8)
        case .topLeft: return UnitRect(0, 0, 0.5, 0.5)
        case .topRight: return UnitRect(0.5, 0, 0.5, 0.5)
        case .bottomLeft: return UnitRect(0, 0.5, 0.5, 0.5)
        case .bottomRight: return UnitRect(0.5, 0.5, 0.5, 0.5)
        case .firstThird: return along(0, 1.0 / 3)
        case .middleThird: return along(1.0 / 3, 1.0 / 3)
        case .lastThird: return along(2.0 / 3, 1.0 / 3)
        case .firstTwoThirds: return along(0, 2.0 / 3)
        case .lastTwoThirds: return along(1.0 / 3, 2.0 / 3)
        case .row1of4: return UnitRect(0, 0, 1, 0.25)
        case .row2of4: return UnitRect(0, 0.25, 1, 0.25)
        case .row3of4: return UnitRect(0, 0.5, 1, 0.25)
        case .row4of4: return UnitRect(0, 0.75, 1, 0.25)
        case .restore, .nextDisplay, .growFocused, .shrinkFocused: return nil
        }
    }
}
