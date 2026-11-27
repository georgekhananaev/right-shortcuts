import Foundation

/// Looks up the app's own texts. This module runs inside the app and inside its Finder extension,
/// and both carry the same translations, so every lookup uses the main bundle.
public enum Localized {
    /// For a fixed English text that isn't written at the call site, such as the name of a
    /// built-in template read from the settings file.
    public static func text(_ english: String) -> String {
        Bundle.main.localizedString(forKey: english, value: english, table: nil)
    }

    #if DIRECT_DOWNLOAD
    /// The table holding the texts for custom commands, which only this edition ships.
    public static let commandsTable = "Commands"
    #endif
}
