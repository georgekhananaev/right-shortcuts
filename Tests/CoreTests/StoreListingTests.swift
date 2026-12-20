import Foundation
import Testing

/// The App Store page texts in docs/app-store/listing, one file per App Store language.
@Suite("Store listing")
struct StoreListingTests {
    private struct Listing: Decodable {
        let name: String
        let subtitle: String
        let keywords: String
    }

    private struct File: Decodable {
        let listing: Listing
    }

    private static let folder = "docs/app-store/listing"

    private static func listings() throws -> [(locale: String, listing: Listing)] {
        try Repository.contents(of: folder).filter { $0.hasSuffix(".json") }.map { name in
            let data = try Data(contentsOf: Repository.root.appendingPathComponent("\(folder)/\(name)"))
            return (String(name.dropLast(5)), try JSONDecoder().decode(File.self, from: data).listing)
        }
    }

    /// App Review rejected 1.1.0 (2) under Guideline 5.2.5 for "Finder" in the app name. Apple's
    /// product names don't belong in the name, subtitle or keywords; the description may still say
    /// where the menu appears.
    @Test func noAppleTrademarksInTheShortFields() throws {
        let trademark = /(?i)finder|访达|ファインダー|파인더|פיינדר|فايندر|\bmacos\b|\bmac\b|\biphone\b|\bipad\b|\bicloud\b|\bairdrop\b|\bapple\b|(^|,)מק(,|$)/
        let all = try Self.listings()
        #expect(all.count == 50)
        for (locale, listing) in all {
            for (field, text) in [("name", listing.name), ("subtitle", listing.subtitle), ("keywords", listing.keywords)] {
                #expect(text.firstMatch(of: trademark) == nil, "\(locale): \(field) uses an Apple trademark: \(text)")
            }
        }
    }

    /// App Store Connect counts characters: name and subtitle 30, keywords 100, comma-separated.
    @Test func shortFieldsFitAppStoreConnect() throws {
        for (locale, listing) in try Self.listings() {
            #expect(listing.name.count <= 30, "\(locale): name is \(listing.name.count) characters")
            #expect(listing.subtitle.count <= 30, "\(locale): subtitle is \(listing.subtitle.count) characters")
            #expect(listing.keywords.count <= 100, "\(locale): keywords are \(listing.keywords.count) characters")
            #expect(!listing.keywords.contains(", ") && !listing.keywords.contains(" ,"), "\(locale): spaces around commas")
            #expect(listing.name.hasPrefix("Right Shortcuts"), "\(locale): the store name starts with the app's name")
        }
    }
}
