import Foundation
@testable import RightShortcutsCore
import Testing

/// Apple rejected version 1.0.0 for asking for more than the user's home folder (Guideline 2.4.5(v)).
@Suite("Folders the app never asks for")
struct AccessPolicyTests {
    private func refuses(_ folder: String, home: String = "/Users/me", shared: Bool = false) -> Bool {
        AccessPolicy.refuses(folder, home: home, allowsSharedFolders: shared)
    }

    @Test(arguments: [
        "/", "/System/Volumes/Data", "/System/Volumes/Data/", "/Users", "/Users/", "/System/Volumes/Data/Users",
        "/Volumes", "/System", "/System/Applications", "/Library", "/Library/Fonts", "/usr/local",
        "/Users/other", "/Users/other/Public", "/System/Volumes/Data/Users/other", "/Users/me/../other",
    ])
    func foldersBeyondTheUsersOwnFiles(_ folder: String) {
        #expect(refuses(folder))
        #expect(refuses(folder, shared: true), "the same in both editions")
    }

    @Test(arguments: [
        "/Users/me", "/Users/me/", "/Users/me/Documents", "/Users/me/Library", "/Users/me/Applications",
        "/System/Volumes/Data/Users/me/Desktop", "/Users/Shared", "/Users/Shared/Music",
        "/Volumes/Backup", "/Volumes/Backup/Photos", "/Volumes/Library", FileManager.default.temporaryDirectory.path,
    ])
    func theHomeFolderAndSingleDrives(_ folder: String) {
        #expect(!refuses(folder))
    }

    /// Only the edition from GitHub works in the Applications folder and other places all users share.
    @Test(arguments: ["/Applications", "/Applications/Utilities", "/opt/homebrew", "/private/etc", "/etc", "/private/var/log", "/tmp"])
    func sharedFoldersDependOnTheEdition(_ folder: String) {
        #expect(refuses(folder))
        #expect(!refuses(folder, shared: true))
    }

    @Test func eachEditionHasItsOwnRule() {
        #if DIRECT_DOWNLOAD
        #expect(AccessPolicy.allowsSharedFolders)
        #else
        #expect(!AccessPolicy.allowsSharedFolders)
        #endif
    }

    @Test func aHomeFolderOnAnotherDrive() {
        let home = "/Volumes/Big/Users/me"
        for folder in ["/Volumes/Big", "/Volumes/Big/Users", "/Volumes/Big/Users/other", "/Volumes", "/", "/Users", "/Users/other"] {
            #expect(refuses(folder, home: home), "\(folder)")
        }
        for folder in [home, home + "/Desktop", "/Volumes/Big/Users/Shared", "/Volumes/Big/Projects", "/Volumes/Backup"] {
            #expect(!refuses(folder, home: home), "\(folder)")
        }
        #expect(refuses("/Volumes/Big", home: "/Volumes/Big/me"))
        #expect(!refuses("/Volumes/Big/Projects", home: "/Volumes/Big/me"), "a neighbour that is nobody's home folder")
    }

    @Test func linksCountAsThePlaceTheyLeadTo() throws {
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("RightShortcutsTests-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/", isDirectory: true))
        defer { try? FileManager.default.removeItem(at: link) }
        #expect(refuses(link.path), "like /Volumes/Macintosh HD")
        #expect(refuses(link.path + "/Users"))
    }

    @Test func theMessageNamesTheFolder() {
        #expect(throws: AccessPolicy.Refusal(folder: "/Users")) { try AccessPolicy.check("/Users") }
        #expect(throws: Never.self) { try AccessPolicy.check(UserHome.path) }
        #expect(AccessPolicy.Refusal(folder: "/Volumes/Backup").localizedDescription.contains("Backup"))
    }
}

@Suite("Names as Finder shows them")
struct FinderNameTests {
    @Test func aStandardFolderHasTheNameFinderShows() {
        let desktop = UserHome.path + "/Desktop"
        #expect(FinderName.of(desktop) == FileManager.default.displayName(atPath: desktop))
        #expect(QuickFolder(path: desktop).name == FinderName.of(desktop))
    }

    @Test func missingFoldersAndDrivesUseTheirPath() {
        #expect(FinderName.of("/Users/nobody-here/Old Projects") == "Old Projects")
        #expect(FinderName.of("/Volumes/Not Connected/Photos") == "Photos")
    }

    @Test func aNameTheUserChoseWins() {
        #expect(QuickFolder(path: "/Users/me/Desktop", customName: "Inbox").name == "Inbox")
    }
}
