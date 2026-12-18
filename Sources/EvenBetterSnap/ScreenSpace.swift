import AppKit
import SnapCore

/// Converts between Cocoa coordinates (origin bottom-left of the primary display,
/// y up) and "screen space" (origin top-left, y down) used by the Accessibility API
/// and by SnapCore.
enum ScreenSpace {
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func fromCocoa(_ r: NSRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func toCocoa(_ r: CGRect) -> NSRect {
        NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    static func fromCocoa(_ p: NSPoint) -> CGPoint {
        CGPoint(x: p.x, y: primaryHeight - p.y)
    }

    /// Current mouse location in screen space.
    static var mouse: CGPoint { fromCocoa(NSEvent.mouseLocation) }
}

extension NSScreen {
    /// Full display frame in screen space.
    var ssFrame: CGRect { ScreenSpace.fromCocoa(frame) }
    /// Usable area (minus menu bar and Dock) in screen space.
    var ssVisibleFrame: CGRect { ScreenSpace.fromCocoa(visibleFrame) }
    var orientation: Orientation { Orientation(size: frame.size) }

    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// The display a screen-space rect overlaps the most.
    static func best(for rect: CGRect) -> NSScreen? {
        var best: NSScreen?
        var bestArea: CGFloat = -1
        for s in screens {
            let i = s.ssFrame.intersection(rect)
            let area = i.isNull ? 0 : i.width * i.height
            if area > bestArea { bestArea = area; best = s }
        }
        return best ?? main
    }

    /// The display under a screen-space point.
    static func at(_ p: CGPoint) -> NSScreen? {
        screens.first { $0.ssFrame.insetBy(dx: -1, dy: -1).contains(p) } ?? main
    }

    static func withID(_ id: CGDirectDisplayID) -> NSScreen? {
        screens.first { $0.displayID == id }
    }
}
