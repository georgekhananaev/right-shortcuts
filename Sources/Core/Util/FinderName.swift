import Foundation

/// The name Finder shows for an item: "Schreibtisch" for the Desktop folder on a Mac in German.
public enum FinderName {
    public static func of(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        // Drives have one name in every language, and asking about one that is slow or gone would hold up the menu.
        guard !PathMatching.isPath(path, inside: "/Volumes"), FileManager.default.fileExists(atPath: path) else { return name }
        return FileManager.default.displayName(atPath: path)
    }

    /// Joins names inside a sentence: "Desktop and Documents".
    public static func list(_ names: [String], locale: Locale = .autoupdatingCurrent) -> String {
        names.map(withoutDirectionMarks).formatted(.list(type: .and).locale(locale))
    }

    /// In languages written from right to left, macOS puts invisible marks around the names it hands out.
    /// They hide from the list that the next word is Hebrew, and it would write "ו-מסמכים" with a hyphen.
    private static func withoutDirectionMarks(_ name: String) -> String {
        let marks: Set<Unicode.Scalar> = ["\u{200E}", "\u{200F}", "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}"]
        return String(String.UnicodeScalarView(name.unicodeScalars.filter { !marks.contains($0) }))
    }
}
