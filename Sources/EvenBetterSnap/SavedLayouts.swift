import AppKit
import SnapCore

/// The layout the user picked from the layout island, remembered per display.
/// Stored in UserDefaults as [stable screen id: layout id].
enum SavedLayouts {
    private static let key = "savedLayoutsByScreen"
    private static var defaults: UserDefaults { .standard }

    private static var all: [String: String] {
        get { defaults.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: key) }
    }

    /// The saved layout for a display, if one is saved and still offered for the
    /// display's current orientation (a deleted custom layout isn't).
    static func layout(for screen: NSScreen) -> SnapLayout? {
        guard let id = all[screen.stableID] else { return nil }
        return LayoutCatalog.layout(id: id, for: screen.orientation, custom: CustomLayoutStore.all)
    }

    static func save(_ layout: SnapLayout, for screen: NSScreen) {
        all[screen.stableID] = layout.id
    }

    static func clear(_ screen: NSScreen) {
        clear(screenID: screen.stableID)
    }

    static func clear(screenID: String) {
        all[screenID] = nil
    }

    static func clearAll() {
        defaults.removeObject(forKey: key)
    }
}

extension NSScreen {
    /// An id for this display that survives reboots and reconnection: the display's
    /// UUID, or its name and size if macOS can't give one.
    var stableID: String {
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let string = CFUUIDCreateString(nil, uuid) {
            return string as String
        }
        return "\(localizedName)-\(Int(frame.width))x\(Int(frame.height))"
    }
}
