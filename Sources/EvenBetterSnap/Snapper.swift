import AppKit
import SnapCore

/// Applies snap actions to windows and registers snapped windows into groups.
enum Snapper {
    /// Frames from before a window was first snapped, for "Restore".
    private static var previousFrames: [AXWindow: CGRect] = [:]

    static func perform(_ action: SnapAction) {
        guard Accessibility.isTrusted else {
            Accessibility.requestIfNeeded()
            return
        }
        guard let window = AXWindow.focused(), let frame = window.frame,
              let screen = NSScreen.best(for: frame) else { NSSound.beep(); return }

        switch action {
        case .restore:
            SnapGroupManager.shared.remove(window)
            if let prev = previousFrames.removeValue(forKey: window) { window.setFrame(prev) }
        case .nextDisplay:
            moveToNextDisplay(window, frame: frame, from: screen)
        case .growFocused, .shrinkFocused:
            let step: CGFloat = action == .growFocused ? 60 : -60
            SnapGroupManager.shared.nudge(window, step: step)
        case .maximize, .center:
            if let unit = action.unitRect(for: screen.orientation) {
                snap(window, to: unit.frame(in: screen.ssVisibleFrame, gap: Settings.shared.gap),
                     on: screen, joinGroup: false)
            }
        default:
            if let unit = action.unitRect(for: screen.orientation) {
                snap(window, to: unit.frame(in: screen.ssVisibleFrame, gap: Settings.shared.gap), on: screen)
            }
        }
    }

    /// Moves `window` to `target` and (optionally) adds it to that display's snap group.
    static func snap(_ window: AXWindow, to target: CGRect, on screen: NSScreen, joinGroup: Bool = true) {
        if previousFrames[window] == nil, let current = window.frame, !SnapGroupManager.shared.contains(window) {
            previousFrames[window] = current
        }
        SnapGroupManager.shared.suppress(window)
        window.setFrame(target)
        // Read back what the app actually accepted (minimum sizes, cell sizing…).
        let actual = window.frame ?? target
        if joinGroup {
            SnapGroupManager.shared.didSnap(window, frame: actual, display: screen.displayID)
        } else {
            SnapGroupManager.shared.remove(window)
        }
    }

    private static func moveToNextDisplay(_ window: AXWindow, frame: CGRect, from screen: NSScreen) {
        let screens = NSScreen.screens
        guard screens.count > 1, let index = screens.firstIndex(of: screen) else { return }
        let next = screens[(index + 1) % screens.count]
        let src = screen.ssVisibleFrame, dst = next.ssVisibleFrame
        // Keep the same relative position and size.
        let unit = UnitRect(Double((frame.minX - src.minX) / src.width), Double((frame.minY - src.minY) / src.height),
                            Double(frame.width / src.width), Double(frame.height / src.height))
        SnapGroupManager.shared.remove(window)
        window.setFrame(unit.frame(in: dst))
    }
}
