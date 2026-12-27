#if DEBUG
import AppKit
import RightShortcutsCore

/// Launch arguments for taking pictures of the app, used by scripts/store-screenshots. Debug builds only.
enum ScreenshotArguments {
    /// `-ScreenshotPane locations` opens settings at that pane and shows sample folders as
    /// allowed, so a picture never depends on what this Mac's real list holds.
    static let pane = UserDefaults.standard.string(forKey: "ScreenshotPane").flatMap(SettingsPane.init(rawValue:))

    /// Folders every Mac has, which carry no personal name.
    static let sampleFolders = ["Documents", "Downloads"].map { (UserHome.path as NSString).appendingPathComponent($0) }

    /// With keyboard navigation switched on, macOS puts a ring around the first button. A picture
    /// shouldn't depend on that setting.
    @MainActor static func hideFocusRing() {
        Task {
            // The window picks its first button a moment after it opens, and again when it comes forward.
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(100))
                NSApp.windows.filter(\.isVisible).forEach { $0.makeFirstResponder(nil) }
            }
        }
    }
}
#endif
