import Foundation

/// The settings the app starts with, and what the user should hear about them.
public struct StoredSettings: Sendable {
    /// Something in the file was lost or replaced. Each case names the copy of the old file.
    public enum Notice: Equatable, Sendable {
        case newerVersion(copy: String)
        case unreadableEntries(copy: String)
        case damaged(copy: String)
    }

    public let config: AppConfig
    public let notice: Notice?
    /// False when the file already holds exactly these settings.
    public let needsSaving: Bool

    /// Reads the file and brings it up to date. Whatever this version can't keep stays in a copy next to it.
    /// - Parameters:
    ///   - runsCommands: Whether this edition can run custom commands. The other one takes them out.
    ///   - makeDefault: The settings of a fresh start.
    public static func load(
        from file: SharedFile<AppConfig>,
        runsCommands: Bool,
        makeDefault: () -> AppConfig
    ) -> StoredSettings {
        switch file.read() {
        case .none:
            return StoredSettings(config: makeDefault(), notice: nil, needsSaving: true)
        case .damaged:
            let copy = backUp(file, label: "damaged", removingOriginal: true)
            return StoredSettings(config: makeDefault(), notice: .damaged(copy: copy), needsSaving: true)
        case .valid(let stored):
            return update(stored, from: file, runsCommands: runsCommands)
        }
    }

    private static func update(_ stored: AppConfig, from file: SharedFile<AppConfig>, runsCommands: Bool) -> StoredSettings {
        let hasUnreadableEntries = stored.leavesOutEntries(of: file.url)
        let losesCommands = !runsCommands && stored.items.contains(where: \.isCommand)

        var updated = stored.reconciled()
        if losesCommands { updated = updated.withoutCommands() }
        #if DIRECT_DOWNLOAD
        updated = updated.withCurrentExamples()
        #endif
        updated.schemaVersion = AppConfig.currentSchemaVersion

        // One copy holds the whole old file, whatever the reason for it.
        var notice: Notice?
        if stored.isFromNewerVersion {
            notice = .newerVersion(copy: backUp(file, label: "newer"))
        } else if hasUnreadableEntries {
            notice = .unreadableEntries(copy: backUp(file, label: "unreadable"))
        } else if losesCommands {
            _ = backUp(file, label: "commands")
        }
        // Entries that can't be read are missing from `stored` as well. Saving takes them out of
        // the file, so the next launch doesn't make another copy.
        return StoredSettings(config: updated, notice: notice, needsSaving: updated != stored || hasUnreadableEntries)
    }

    /// - Returns: The file name of the copy, or a stand-in when it couldn't be made.
    private static func backUp(_ file: SharedFile<AppConfig>, label: String, removingOriginal: Bool = false) -> String {
        (try? file.backUp(label: label, removingOriginal: removingOriginal))?.lastPathComponent ?? file.url.lastPathComponent
    }
}

extension AppConfig {
    /// True when the file lists more menu items, templates or folders than could be read from it.
    fileprivate func leavesOutEntries(of file: URL) -> Bool {
        guard let data = try? Data(contentsOf: file),
              let saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
        let counts = ["items": items.count, "templates": templates.count, "quickFolders": quickFolders.count]
        return counts.contains { key, count in ((saved[key] as? [Any])?.count ?? count) > count }
    }
}
