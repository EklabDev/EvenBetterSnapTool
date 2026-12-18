import Foundation
import SnapCore

/// Custom layouts from the Layout Editor, stored as JSON in UserDefaults.
enum CustomLayoutStore {
    private static let key = "customLayouts"

    static var all: [CustomLayout] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
            return (try? CustomLayout.decode(data)) ?? []
        }
        set {
            if let data = try? CustomLayout.encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }
}
