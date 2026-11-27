#if DEBUG
import Foundation
import RightShortcutsCore

/// Launch arguments for taking pictures of the app, used by scripts/store-screenshots. Debug builds only.
enum ScreenshotArguments {
    /// `-ScreenshotPane locations` opens settings at that pane and shows sample folders as
    /// allowed, so a picture never depends on what this Mac's real list holds.
    static let pane = UserDefaults.standard.string(forKey: "ScreenshotPane").flatMap(SettingsPane.init(rawValue:))

    /// Folders every Mac has, which carry no personal name.
    static let sampleFolders = ["Documents", "Downloads"].map { (UserHome.path as NSString).appendingPathComponent($0) }
}
#endif
