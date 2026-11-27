import RightShortcutsCore

/// What this copy of the app includes. The Mac App Store edition leaves out custom commands:
/// they run through a helper script kept outside the app, which the store doesn't allow.
/// The edition downloaded from GitHub is built with the `DIRECT_DOWNLOAD` compilation condition,
/// in every module, and has them.
enum Edition {
    #if DIRECT_DOWNLOAD
    static let hasCustomCommands = true
    /// Items a fresh menu gets on top of the built-in ones.
    static let extraDefaultItems = CommandExamples.items
    #else
    static let hasCustomCommands = false
    static let extraDefaultItems: [MenuItem] = []
    #endif
}
