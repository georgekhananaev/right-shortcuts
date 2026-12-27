import Foundation
import Testing

/// The files the app is built from, read straight from the repository.
enum Repository {
    /// Tests/CoreTests/<this file>, three levels below the repository's root.
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func propertyList(at relativePath: String) throws -> [String: Any] {
        let data = try Data(contentsOf: root.appendingPathComponent(relativePath))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    static func contents(of relativePath: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(relativePath).path)
            .filter { $0 != ".DS_Store" }
            .sorted()
    }
}

@Suite("Bundle requirements")
struct BundleRequirementsTests {
    /// App Store Connect refuses an upload whose Finder extension doesn't declare itself an agent:
    /// "A value for the key 'LSUIElement' in bundle …FinderExtension.appex is required."
    @Test func finderExtensionDeclaresItselfAnAgent() throws {
        let plist = try Repository.propertyList(at: "Resources/FinderExtension/Info.plist")
        #expect(plist["LSUIElement"] as? Bool == true)
    }

    /// App Review rejected 1.0.0 under Guideline 2.4.5(ii) for the helper script that custom
    /// commands need. Nothing of it may sit in the files every edition ships.
    @Test func theStoreEditionShipsNoCommandHelper() throws {
        let shipped = try Repository.contents(of: "Resources/App/Bundle")
        #expect(!shipped.contains { $0.localizedCaseInsensitiveContains("helper") })

        // Controlling another app is something only a command can do.
        let plist = try Repository.propertyList(at: "Resources/App/Info.plist")
        #expect(plist["NSAppleEventsUsageDescription"] == nil)
    }

    /// App Review asks what each entitlement is for. One that isn't here, such as network access or a
    /// temporary exception, needs a reason first, then a line in the review notes, then a line here.
    private static let entitlements = [
        "Resources/App/RightShortcuts.entitlements": [
            "com.apple.security.app-sandbox",
            "com.apple.security.application-groups",
            "com.apple.security.files.bookmarks.app-scope",
            "com.apple.security.files.user-selected.executable",
            "com.apple.security.files.user-selected.read-write",
        ],
        "Resources/FinderExtension/FinderExtension.entitlements": [
            "com.apple.security.app-sandbox",
            "com.apple.security.application-groups",
        ],
    ]

    private static func reviewNotes() throws -> String {
        try String(contentsOf: Repository.root.appendingPathComponent("docs/app-store/review-notes.md"), encoding: .utf8)
    }

    @Test(arguments: entitlements) func noEntitlementIsAddedUnnoticed(file: String, allowed: [String]) throws {
        #expect(try Repository.propertyList(at: file).keys.sorted() == allowed)
    }

    @Test func theReviewNotesExplainEveryEntitlement() throws {
        let notes = try Self.reviewNotes()
        for entitlement in Set(Self.entitlements.values.joined()) {
            #expect(notes.contains(entitlement), "the review notes don't mention \(entitlement)")
        }
    }

    /// App Store Connect counts bytes in this field, not characters.
    @Test func theReviewNotesFitTheirField() throws {
        #expect(try Self.reviewNotes().utf8.count <= 4_000)
    }

    @Test func theDirectEditionHasItsExtras() throws {
        let extras = try Repository.contents(of: "Resources/App/Direct")
        #expect(extras.contains("CommandHelper.txt"))
        let additions = try Repository.propertyList(at: "Resources/App/Direct/Info-additions.plist")
        #expect(additions.keys.allSatisfy { $0.hasSuffix("UsageDescription") })
        #expect(!additions.isEmpty)
    }

    /// macOS can ask about these places even after the user allowed a folder around them, and shows the reason.
    @Test func everyQuestionAboutFilesHasAReasonInEveryLanguage() throws {
        let reasons = try Repository.propertyList(at: "Resources/App/Info.plist").filter { $0.key.hasSuffix("UsageDescription") }
        #expect(reasons.keys.sorted() == [
            "NSDesktopFolderUsageDescription", "NSDocumentsFolderUsageDescription", "NSDownloadsFolderUsageDescription",
            "NSNetworkVolumesUsageDescription", "NSRemovableVolumesUsageDescription",
        ])
        for language in try Repository.contents(of: "Resources/Localizations") where language.hasSuffix(".lproj") {
            let translated = try Repository.propertyList(at: "Resources/Localizations/\(language)/InfoPlist.strings")
            #expect(translated.keys.sorted() == reasons.keys.sorted(), "\(language)")
        }
    }

    /// macOS finds the entry's code by these names, and nothing else would tell that they don't match.
    @Test func theEntryUnderServicesLeadsToTheApp() throws {
        let plist = try Repository.propertyList(at: "Resources/App/Info.plist")
        let services = try #require(plist["NSServices"] as? [[String: Any]])
        let service = try #require(services.first)
        #expect(services.count == 1)
        #expect(service["NSMessage"] as? String == "openMenu")
        #expect(service["NSRestricted"] == nil, "Finder refuses to open a restricted service")
        #expect(service["NSPortName"] as? String == "RightShortcuts")
        #expect(service["NSSendFileTypes"] as? [String] == ["public.item"])
        #expect((service["NSRequiredContext"] as? [String: String])?["NSApplicationIdentifier"] == "com.apple.finder")
    }
}
