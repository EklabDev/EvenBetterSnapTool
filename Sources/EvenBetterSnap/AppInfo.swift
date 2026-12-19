import Foundation

/// The app's user-facing name, from the bundle (Info.plist CFBundleDisplayName), so the
/// store name is set in one place: project.yml (APP_DISPLAY_NAME) / Resources/Info.plist.
enum AppInfo {
    static let name: String =
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
        ?? "PaneLink"

    /// Subsystem for os_log; follows the bundle ID.
    static let logSubsystem = Bundle.main.bundleIdentifier ?? "com.eklab.PaneLink"
}
