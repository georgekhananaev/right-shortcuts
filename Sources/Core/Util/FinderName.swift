import Foundation

/// The name Finder shows for an item: "Schreibtisch" for the Desktop folder on a Mac in German.
public enum FinderName {
    public static func of(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        // Drives have one name in every language, and asking about one that is slow or gone would hold up the menu.
        guard !PathMatching.isPath(path, inside: "/Volumes"), FileManager.default.fileExists(atPath: path) else { return name }
        return FileManager.default.displayName(atPath: path)
    }
}
