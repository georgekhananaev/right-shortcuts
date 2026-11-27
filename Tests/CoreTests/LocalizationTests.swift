import Foundation
import Testing

/// Every language carries the same texts as English, with the same placeholders.
@Suite("Translations")
struct LocalizationTests {
    private static let shared = "Resources/Localizations"
    private static let commands = "Resources/App/Direct/Localizations"

    private static func languages(in folder: String) throws -> [String] {
        try Repository.contents(of: folder).filter { $0.hasSuffix(".lproj") }
    }

    private static func strings(_ folder: String, _ language: String, _ table: String) throws -> [String: String] {
        try #require(try Repository.propertyList(at: "\(folder)/\(language)/\(table).strings") as? [String: String])
    }

    /// The kinds of placeholders by argument position: "%@" and "%2$lld" style.
    private static func placeholders(in text: String) -> [Int: Character] {
        var found: [Int: Character] = [:]
        var next = 1
        let pattern = /%(?:(\d+)\$)?(lld|ld|d|@)/
        for match in text.replacing("%%", with: "").matches(of: pattern) {
            let position = match.1.flatMap { Int($0) } ?? next
            if match.1 == nil { next += 1 }
            found[position] = match.2 == "@" ? "@" : "n"
        }
        return found
    }

    private static func expectSameTexts(_ folder: String, table: String) throws {
        let english = try strings(folder, "en.lproj", table)
        #expect(!english.isEmpty)
        for language in try languages(in: folder) {
            let translated = try strings(folder, language, table)
            #expect(Set(translated.keys) == Set(english.keys), "\(language) \(table): keys differ from English")
            for (key, value) in translated {
                #expect(!value.isEmpty, "\(language): empty text for “\(key)”")
                #expect(placeholders(in: value) == placeholders(in: key), "\(language): placeholders differ in “\(key)”")
            }
        }
    }

    @Test func everyLanguageHasEveryText() throws {
        try Self.expectSameTexts(Self.shared, table: "Localizable")
    }

    @Test func everyLanguageHasEveryCommandText() throws {
        try Self.expectSameTexts(Self.commands, table: "Commands")
        #expect(try Self.languages(in: Self.commands) == Self.languages(in: Self.shared))
    }

    @Test func pluralTextsCoverEveryLanguage() throws {
        let english = try Repository.propertyList(at: "\(Self.shared)/en.lproj/Localizable.stringsdict")
        #expect(!english.isEmpty)
        for language in try Self.languages(in: Self.shared) {
            let plurals = try Repository.propertyList(at: "\(Self.shared)/\(language)/Localizable.stringsdict")
            #expect(Set(plurals.keys) == Set(english.keys), "\(language): plural keys differ from English")
            for (key, entry) in plurals {
                let rule = (entry as? [String: Any])?["count"] as? [String: Any]
                let forms = (rule ?? [:]).filter { !$0.key.hasPrefix("NS") }
                #expect(forms["other"] != nil, "\(language): “\(key)” has no general form")
                for (form, text) in forms {
                    var expected = Self.placeholders(in: key)
                    let found = Self.placeholders(in: text as? String ?? "")
                    // "One item" or a dual may spell the number out instead of showing it.
                    if ["zero", "one", "two"].contains(form), !found.values.contains("n") {
                        expected = expected.filter { $0.value != "n" }
                    }
                    #expect(found == expected, "\(language): placeholders differ in “\(key)” (\(form))")
                }
            }
        }
    }

    /// The texts every edition ships must not talk about the helper or custom commands, which
    /// the Mac App Store edition doesn't have.
    @Test func sharedTextsNeverMentionCustomCommands() throws {
        let english = try Self.strings(Self.shared, "en.lproj", "Localizable")
        for text in english.keys {
            #expect(!text.localizedCaseInsensitiveContains("helper"), "“\(text)”")
            #expect(!text.localizedCaseInsensitiveContains("custom command"), "“\(text)”")
            #expect(!text.localizedCaseInsensitiveContains("every folder at once"), "“\(text)”")
        }
    }
}
