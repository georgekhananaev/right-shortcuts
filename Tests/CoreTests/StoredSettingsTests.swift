import Foundation
@testable import RightShortcutsCore
import Testing

/// The fixtures were written by the released versions themselves, with invented names and folders.
/// Add the files of a new version when it is released, and never change the old ones.
@Suite("Settings from earlier versions")
struct StoredSettingsTests {
    private static let released = ["1.0.0", "1.1.0-store", "1.1.0-github"]

    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("RightShortcutsTests-\(UUID().uuidString)", isDirectory: true)
    private let fresh = AppConfig.makeDefault(homeDirectory: "/Users/me", apps: [])
    private var file: SharedFile<AppConfig> { SharedFile(url: directory.appendingPathComponent("config.json")) }

    private static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: Repository.root.appendingPathComponent("Tests/CoreTests/Fixtures/\(name).json"))
    }

    private static func savedEntries(_ data: Data, _ key: String) throws -> [[String: Any]] {
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try #require(object[key] as? [[String: Any]])
    }

    /// Saves what a launch would save, and returns what it loaded.
    @discardableResult
    private func launch(runsCommands: Bool = true) throws -> StoredSettings {
        let settings = StoredSettings.load(from: file, runsCommands: runsCommands) { fresh }
        if settings.needsSaving { try file.save(settings.config) }
        return settings
    }

    private func write(_ data: Data) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file.url)
    }

    private func copies() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0 != "config.json" }
    }

    /// Fails when a new version can't read an entry any more, for example because it needs a field older files lack.
    @Test(arguments: released)
    func everyEntryIsStillRead(_ version: String) throws {
        let data = try Self.fixture("config-\(version)")
        let config = try JSONDecoder().decode(AppConfig.self, from: data)
        for (key, ids) in [
            ("items", config.items.map(\.id.uuidString)),
            ("templates", config.templates.map(\.id)),
            ("quickFolders", config.quickFolders.map(\.id.uuidString)),
        ] {
            #expect(try ids == Self.savedEntries(data, key).map { $0["id"] as? String }, "\(key)")
        }

        let viewer = try #require(config.items.first { $0.customTitle == "View it" })
        #expect(viewer.customSymbol == "eye")
        #expect(viewer.contexts == [.files])
        #expect(viewer.fileExtensions == ["png", "jpg"])
        #expect(viewer.kind == .openWith(app: OpenWithApp(appPath: "/Applications/Sample Viewer.app", appName: "Sample Viewer",
                                                          bundleID: nil, target: .items)))
        #expect(config.templates.last?.source == .text(content: "Dear sample,\n"))
        #expect(config.quickFolders.last?.name == "Backups")
        #expect(config.coverage == .selectedFolders)
        #expect(config.watchedFolders == ["/Users/sample/Projects", "/Volumes/Sample Drive"])
        #expect(config.excludedFolders == ["/Users/sample/Projects/Private"])
        #expect(config.menuLayout == .inline)
        #expect(!config.showIcons && !config.askForFileName && config.openCreatedFile && !config.showConfirmations)
        #expect(config.items[0].builtinAction == .newFile && !config.items[0].isEnabled)
    }

    @Test(arguments: released)
    func anUpdateKeepsEverythingInOrder(_ version: String) throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = try Self.fixture("config-\(version)")
        try write(data)
        let before = try JSONDecoder().decode(AppConfig.self, from: data)

        let settings = try launch()
        #expect(settings.notice == nil)
        #expect(settings.config.items.prefix(before.items.count).map(\.id) == before.items.map(\.id))
        #expect(settings.config.templates.prefix(before.templates.count) == before.templates[...])
        #expect(settings.config.quickFolders == before.quickFolders)
        #expect(settings.config.items[0].contexts.contains(.files), "New File reached files in 1.1.0")
        #expect(try copies().isEmpty)
        #expect(try !launch().needsSaving, "the second launch changes nothing")
    }

    @Test(arguments: released)
    func theAccessListIsStillRead(_ version: String) throws {
        let access = try JSONDecoder().decode(HostAccess.self, from: Self.fixture("access-\(version)"))
        #expect(access.folders == ["/Users/sample", "/Volumes/Sample Drive"])
        #expect(access.canRunCommands == (version != "1.1.0-store"))
    }

    @Test func theStoreEditionKeepsCommandsInACopy() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = try Self.fixture("config-1.1.0-github")
        try write(data)
        let settings = try launch(runsCommands: false)
        #expect(settings.config.items.filter(\.isCommand).isEmpty)
        #expect(settings.notice == nil)
        let copy = try #require(try copies().first)
        #expect(copy.hasPrefix("config.commands-"))
        #expect(try Data(contentsOf: directory.appendingPathComponent(copy)) == data)
        try launch(runsCommands: false)
        #expect(try copies().count == 1)
    }

    @Test func anUnreadableEntryIsKeptInOneCopy() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var object = try #require(try JSONSerialization.jsonObject(with: Self.fixture("config-1.1.0-store")) as? [String: Any])
        var items = try #require(object["items"] as? [[String: Any]])
        items[3]["kind"] = ["builtin": ["action": "teleport"]]
        object["items"] = items
        try write(JSONSerialization.data(withJSONObject: object))

        let settings = try launch()
        #expect(settings.config.items.count >= items.count - 1, "the rest of the menu keeps working")
        let copy = try #require(try copies().first)
        #expect(copy.hasPrefix("config.unreadable-"))
        #expect(settings.notice == .unreadableEntries(copy: copy))
        #expect(try String(contentsOf: directory.appendingPathComponent(copy), encoding: .utf8).contains("teleport"))

        #expect(try launch().notice == nil)
        #expect(try launch().notice == nil)
        #expect(try copies().count == 1)
    }

    @Test func settingsFromANewerVersionAreCopiedOnce() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write(Data(#"{ "schemaVersion": \#(AppConfig.currentSchemaVersion + 1), "items": [{ "id": "?" }] }"#.utf8))
        let settings = try launch()
        let copy = try #require(try copies().first)
        #expect(settings.notice == .newerVersion(copy: copy))
        #expect(try launch().notice == nil)
        #expect(try copies().count == 1)
    }

    @Test func aDamagedFileIsSetAside() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try write(Data("{ not json".utf8))
        let settings = try launch()
        #expect(settings.config == fresh)
        #expect(try settings.notice == .damaged(copy: #require(try copies().first)))
        #expect(try launch().notice == nil)
    }

    @Test func aFirstStartSavesTheDefaults() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = try launch()
        #expect(settings.config == fresh)
        #expect(settings.notice == nil)
        #expect(try !launch().needsSaving)
    }

    #if DIRECT_DOWNLOAD
    @Test func onlyTheUntouchedPNGExampleIsReplaced() throws {
        let old = #"for f in "$@"; do sips -s format png "$f" --out "${f%.*}.png"; done"#
        let config = try JSONDecoder().decode(AppConfig.self, from: Self.fixture("config-1.1.0-github"))
        #expect(scripts(config).contains(old))
        #expect(scripts(config.withCurrentExamples()) == scripts(config).map { $0 == old ? CommandExamples.convertToPNG : $0 })

        var edited = config
        edited.items = [MenuItem(kind: .command(command: CustomCommand(name: "Convert to PNG", script: old + " # mine")))]
        #expect(edited.withCurrentExamples() == edited)
    }

    private func scripts(_ config: AppConfig) -> [String] {
        config.items.compactMap { if case .command(let command) = $0.kind { command.script } else { nil } }
    }
    #endif
}

#if DIRECT_DOWNLOAD
@Suite("Example commands")
struct CommandExampleTests {
    /// Runs the line with a stand-in for `sips` that copies, so the test needs no real pictures.
    @Test func convertingToPNGNeverReplacesAPicture() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RightShortcutsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let paths = ["photo.jpg", "photo.heic", "a b.jpg"].map { directory.appendingPathComponent($0).path }
        for path in paths { try Data(path.utf8).write(to: URL(fileURLWithPath: path)) }
        try Data("mine".utf8).write(to: directory.appendingPathComponent("photo.png"))

        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
        shell.arguments = ["-f", "-c", #"sips() { cp "$4" "$6" }; "# + CommandExamples.convertToPNG, "zsh"] + paths
        try shell.run()
        shell.waitUntilExit()

        func text(_ name: String) throws -> String {
            try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
        }
        #expect(try text("photo.png") == "mine")
        #expect(try text("photo 2.png") == paths[0])
        #expect(try text("photo 3.png") == paths[1])
        #expect(try text("a b.png") == paths[2])
    }

    @Test func theReadMeShowsTheSameLines() throws {
        let readMe = try String(contentsOf: Repository.root.appendingPathComponent("README.md"), encoding: .utf8)
        #expect(readMe.contains(CommandExamples.convertToPNG))
        #expect(readMe.contains(CommandExamples.checksum))
    }
}
#endif
