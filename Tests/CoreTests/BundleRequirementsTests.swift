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

        // The reasons macOS shows when a command reaches for a protected folder belong to the helper too.
        let plist = try Repository.propertyList(at: "Resources/App/Info.plist")
        #expect(!plist.keys.contains { $0.hasSuffix("UsageDescription") })
    }

    @Test func theDirectEditionHasItsExtras() throws {
        let extras = try Repository.contents(of: "Resources/App/Direct")
        #expect(extras.contains("CommandHelper.txt"))
        let additions = try Repository.propertyList(at: "Resources/App/Direct/Info-additions.plist")
        #expect(additions.keys.allSatisfy { $0.hasSuffix("UsageDescription") })
        #expect(!additions.isEmpty)
    }
}
