import AppKit
import SnapCore

/// The window server's list of windows on the active Space of every display.
/// Public API only, and it needs no Screen Recording permission (we never read titles
/// or pixels from it; titles come from Accessibility).
enum WindowList {
    static func onScreen() -> [OnScreenWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return info.compactMap { d in
            guard let id = d[kCGWindowNumber as String] as? UInt32,
                  let pid = d[kCGWindowOwnerPID as String] as? Int32,
                  let b = d[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: b) else { return nil }
            return OnScreenWindow(windowID: id, pid: pid, bounds: bounds,
                                  layer: d[kCGWindowLayer as String] as? Int ?? 0,
                                  alpha: d[kCGWindowAlpha as String] as? Double ?? 1,
                                  ownerName: d[kCGWindowOwnerName as String] as? String ?? "")
        }
    }

    /// Accessibility windows of a process, for matching on-screen entries to something we can move.
    static func axWindows(pid: pid_t) -> [AXWindow] {
        let app = AXUIElementCreateApplication(pid)
        let elements: [AXUIElement] = app.attribute(kAXWindowsAttribute) ?? []
        return elements.map { AXWindow(element: $0, pid: pid) }
    }

    /// The Accessibility window behind an on-screen entry (same process, same frame).
    static func axWindow(for entry: OnScreenWindow) -> AXWindow? {
        axWindows(pid: entry.pid).first { w in
            guard let f = w.frame else { return false }
            return WindowMatching.match(pid: entry.pid, frame: f, in: [entry]) != nil
        }
    }
}
