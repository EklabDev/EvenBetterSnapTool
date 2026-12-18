import Combine
import Foundation
import SnapCore

/// User preferences, stored in UserDefaults.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            Keys.dragSnapping: true,
            Keys.layoutPicker: true,
            Keys.linkedResize: true,
            Keys.dividerHandles: true,
            Keys.hotkeys: true,
            Keys.snapAssist: true,
            Keys.gap: 0.0,
        ])
    }

    private enum Keys {
        static let dragSnapping = "dragSnapping"
        static let layoutPicker = "layoutPicker"
        static let linkedResize = "linkedResize"
        static let dividerHandles = "dividerHandles"
        static let hotkeys = "hotkeys"
        static let snapAssist = "snapAssist"
        static let gap = "gap"
    }

    /// Drag a window to a screen edge or corner to snap it.
    var dragSnapping: Bool {
        get { defaults.bool(forKey: Keys.dragSnapping) }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Keys.dragSnapping) }
    }

    /// Drag a window to the top centre of a display to pick from layouts (rows, grids…).
    var layoutPicker: Bool {
        get { defaults.bool(forKey: Keys.layoutPicker) }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Keys.layoutPicker) }
    }

    /// Resizing one snapped window resizes the windows that share its edge.
    var linkedResize: Bool {
        get { defaults.bool(forKey: Keys.linkedResize) }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Keys.linkedResize) }
    }

    /// Show a grab handle on the line between snapped windows.
    var dividerHandles: Bool {
        get { defaults.bool(forKey: Keys.dividerHandles) }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Keys.dividerHandles) }
    }

    /// After dropping a window into a grid layout, offer other windows for the empty slots.
    var snapAssist: Bool {
        get { defaults.bool(forKey: Keys.snapAssist) }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Keys.snapAssist) }
    }

    var hotkeys: Bool {
        get { defaults.bool(forKey: Keys.hotkeys) }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Keys.hotkeys) }
    }

    /// Space between snapped windows, in points.
    var gap: CGFloat {
        get { CGFloat(defaults.double(forKey: Keys.gap)) }
        set { objectWillChange.send(); defaults.set(Double(newValue), forKey: Keys.gap) }
    }

    var resizeConfig: LinkedResizeConfig { LinkedResizeConfig(gap: gap) }
}
