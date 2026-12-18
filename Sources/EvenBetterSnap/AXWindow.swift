import AppKit
import ApplicationServices

/// A thin wrapper around an Accessibility window element of another app.
final class AXWindow: Hashable, CustomStringConvertible {
    let element: AXUIElement
    let pid: pid_t

    init(element: AXUIElement, pid: pid_t) {
        self.element = element
        self.pid = pid
    }

    convenience init?(element: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return nil }
        self.init(element: element, pid: pid)
    }

    static func == (a: AXWindow, b: AXWindow) -> Bool { CFEqual(a.element, b.element) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }
    var description: String { "AXWindow(pid: \(pid), title: \(title ?? "?"))" }

    // MARK: Lookup

    /// The focused window of the frontmost app.
    static func focused() -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let window: AXUIElement = appElement.attribute(kAXFocusedWindowAttribute) else { return nil }
        return AXWindow(element: window, pid: app.processIdentifier)
    }

    /// The window under a screen-space point, if any.
    static func at(_ point: CGPoint) -> AXWindow? {
        let systemWide = AXUIElementCreateSystemWide()
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &hit) == .success,
              let element = hit else { return nil }
        if (element.attribute(kAXRoleAttribute) as String?) == kAXWindowRole as String {
            return AXWindow(element: element)
        }
        if let window: AXUIElement = element.attribute(kAXWindowAttribute) {
            return AXWindow(element: window)
        }
        return nil
    }

    // MARK: Attributes

    var title: String? { element.attribute(kAXTitleAttribute) }

    /// True only when the window definitely no longer exists. A window on another
    /// Space, minimised, or in an app that is briefly busy is not gone.
    var isGone: Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }

    func raise() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    var isStandardWindow: Bool {
        let subrole: String? = element.attribute(kAXSubroleAttribute)
        return subrole == nil || subrole == kAXStandardWindowSubrole as String
    }

    /// Frame in screen space (top-left origin), or nil if the window is gone.
    var frame: CGRect? {
        guard let posValue: AXValue = element.attribute(kAXPositionAttribute),
              let sizeValue: AXValue = element.attribute(kAXSizeAttribute) else { return nil }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posValue, .cgPoint, &pos)
        AXValueGetValue(sizeValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

    /// Moves and resizes the window. Size is set before and after the move so that
    /// apps which clamp to the current display still end up with the right size.
    func setFrame(_ rect: CGRect) {
        let app = AXUIElementCreateApplication(pid)
        // "Enhanced user interface" (turned on by some assistive apps) makes
        // windows animate every frame change, which makes snapping feel laggy.
        let enhanced: Bool? = app.attribute("AXEnhancedUserInterface")
        if enhanced == true { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        defer {
            if enhanced == true { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
        }
        setSize(rect.size)
        setPosition(rect.origin)
        setSize(rect.size)
    }

    private func setPosition(_ p: CGPoint) {
        var point = p
        if let value = AXValueCreate(.cgPoint, &point) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
        }
    }

    private func setSize(_ s: CGSize) {
        var size = s
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
    }
}

extension AXUIElement {
    func attribute<T>(_ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success, let value else { return nil }
        // AXUIElement / AXValue are CF types; a conditional cast handles them and Swift types alike.
        if T.self == AXUIElement.self, CFGetTypeID(value) == AXUIElementGetTypeID() {
            return (value as! T)
        }
        if T.self == AXValue.self, CFGetTypeID(value) == AXValueGetTypeID() {
            return (value as! T)
        }
        return value as? T
    }
}

enum Accessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to System Settings.
    @discardableResult
    static func requestIfNeeded() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
