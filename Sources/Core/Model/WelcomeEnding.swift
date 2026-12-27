/// What the last welcome step can promise on this Mac.
public enum WelcomeEnding: Equatable, Sendable {
    case extensionOff
    /// The menu shows in chosen folders only. The path is the first of them where it does.
    case inside(String)
    /// Every chosen folder is cloud-synced, so the menu shows in none of them.
    case onlySynced
    /// Everywhere, except in standard folders such as Desktop, because they are cloud-synced.
    case besideSynced
    case anywhere

    public init(extensionIsOn: Bool, config: AppConfig, hasSyncedHomeFolders: Bool, isSynced: (String) -> Bool) {
        if !extensionIsOn {
            self = .extensionOff
        } else if config.coverage == .selectedFolders {
            self = config.watchedFolders.first { !isSynced($0) }.map(Self.inside) ?? .onlySynced
        } else {
            self = hasSyncedHomeFolders ? .besideSynced : .anywhere
        }
    }
}
