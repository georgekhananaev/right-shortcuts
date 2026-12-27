import Foundation
@testable import RightShortcutsCore
import Testing

@Suite("What the app can tell about this Mac")
struct StatusTests {
    @Test func theExtensionIsOnOffOrSilent() {
        func status(_ answered: Bool, _ finderSaysOn: Bool, silence: TimeInterval = 60) -> ExtensionStatus {
            ExtensionStatus(answered: answered, finderSaysOn: finderSaysOn, silence: silence)
        }
        #expect(status(true, true) == .on)
        #expect(status(true, false) == .on, "Finder's own answer can be old")
        #expect(status(false, false) == .off)
        #expect(status(false, true) == .notResponding)
        #expect(status(false, true, silence: 1) == .on, "it may still be starting")
    }

    @Test func aFolderIsThereOrGoneOrOnADriveThatIsNotConnected() {
        func presence(_ path: String, existing: Set<String>, drives: [String] = []) -> FolderPresence {
            FolderPresence(of: path, drives: { drives }, isGone: { !existing.contains($0) })
        }
        #expect(presence("/Users/me/Photos", existing: ["/Users/me/Photos"]) == .present)
        #expect(presence("/Users/me/Photos", existing: []) == .missing)
        #expect(presence("/Volumes/USB/Photos", existing: []) == .driveMissing)
        #expect(presence("/Volumes/USB", existing: []) == .driveMissing)
        #expect(presence("/Volumes/USB/Photos", existing: ["/Volumes/USB"]) == .missing)
        #expect(presence("/Volumes/USB/Photos", existing: [], drives: ["USB"]) == .missing, "the drive is there as “USB 1”")
        #expect(FolderPresence(of: "/usr/bin") == .present)
        #expect(FolderPresence(of: "/usr/no such folder") == .missing)
    }

    @Test func theWelcomeStepsPromiseOnlyWhatIsTrue() {
        func ending(on: Bool = true, folders: [String]? = nil, synced: Set<String> = [], homeIsSynced: Bool = false) -> WelcomeEnding {
            var config = AppConfig()
            config.coverage = folders == nil ? .everywhere : .selectedFolders
            config.watchedFolders = folders ?? []
            return WelcomeEnding(extensionIsOn: on, config: config, hasSyncedHomeFolders: homeIsSynced) { synced.contains($0) }
        }
        #expect(ending() == .anywhere)
        #expect(ending(homeIsSynced: true) == .besideSynced)
        #expect(ending(on: false, homeIsSynced: true) == .extensionOff)
        #expect(ending(folders: ["/a", "/b"], synced: ["/a"], homeIsSynced: true) == .inside("/b"))
        #expect(ending(folders: ["/a"], synced: ["/a"]) == .onlySynced)
    }

    @Test func joinedNamesReadLikeASentence() {
        // The way macOS hands out Desktop and Documents on a Mac in Hebrew.
        let marked = ["\u{2068}מכתבה\u{2069}", "\u{2068}מסמכים\u{2069}"]
        #expect(FinderName.list(marked, locale: Locale(identifier: "he")) == "מכתבה ומסמכים")
        // A Latin word does get the hyphen, and macOS marks its direction.
        #expect(FinderName.list(["מכתבה", "Projects"], locale: Locale(identifier: "he")) == "מכתבה ו-\u{2068}Projects\u{2069}")
        #expect(FinderName.list(["Desktop", "Documents"], locale: Locale(identifier: "en")) == "Desktop and Documents")
    }

    @Test func anAppIsFoundAgain() {
        let saved = OpenWithApp(appPath: "/Applications/Cursor.app", appName: "Cursor", bundleID: "com.example.editor", target: .folder)
        func path(existing: Bool = false, copies: [String] = []) -> String? {
            AppLookup.path(of: saved, exists: { _ in existing }, copies: { copies })
        }
        #expect(path(existing: true, copies: ["/Applications/Other.app"]) == saved.appPath)
        #expect(path(copies: ["/Users/me/.Trash/Cursor.app", "/Applications/Grok Build.app"]) == "/Applications/Grok Build.app")
        #expect(path(copies: ["/Users/me/.Trash/Cursor.app"]) == nil)
        #expect(path() == nil)

        let renamed = AppLookup.updated(saved, path: "/Applications/Grok Build.app", name: "Grok Build")
        #expect(renamed == OpenWithApp(appPath: "/Applications/Grok Build.app", appName: "Grok Build",
                                       bundleID: "com.example.editor", target: .folder))
        #expect(AppLookup.updated(saved, path: "/Applications/Grok Build.app", name: nil).appName == "Grok Build")
        let notes = OpenWithApp(appPath: "/System/Applications/Notes.app", appName: "Notizen", bundleID: nil)
        #expect(AppLookup.updated(notes, path: "/Users/me/Applications/Notes.app", name: nil).appName == "Notizen")

        #expect(AppLookup.isWorthSaving(renamed, insteadOf: saved))
        #expect(!AppLookup.isWorthSaving(saved, insteadOf: saved))
        var onImage = saved
        onImage.appPath = "/Volumes/Cursor/Cursor.app"
        #expect(!AppLookup.isWorthSaving(onImage, insteadOf: saved))
    }

    @Test(arguments: ["png,jpg", "png، jpg", "png、jpg", "png，jpg", "png; jpg", "png；jpg", "png؛jpg", "png jpg", "png\njpg",
                      "*.png, .JPG", "png, PNG, jpg,"])
    func everySeparatorBetweenFileTypesWorks(typed: String) {
        let item = MenuItem(kind: .builtin(action: .copyPath), fileExtensions: [typed])
        #expect(item.extensionList == ["png", "jpg"])
        #expect(item.normalizedExtensions == ["png", "jpg"])
    }

    @Test func aFileTypeWithADotInsideStaysOne() {
        #expect(MenuItem(kind: .builtin(action: .copyPath), fileExtensions: ["tar.gz"]).extensionList == ["tar.gz"])
    }
}
