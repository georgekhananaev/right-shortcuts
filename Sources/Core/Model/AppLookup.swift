import Foundation

/// Finds the app behind an "Open in" item again after it was renamed, moved or translated.
public enum AppLookup {
    /// - Parameter copies: Every copy of the app macOS knows, best first. Only asked for when the saved one is gone.
    /// - Returns: Where the app is now, or nil if it isn't on this Mac. A copy in the Trash doesn't count.
    public static func path(of app: OpenWithApp, exists: (String) -> Bool, copies: () -> [String]) -> String? {
        exists(app.appPath) ? app.appPath : copies().first { !isInTrash($0) }
    }

    /// The app with the place and the name it has now.
    /// - Parameter name: The name from the app's own files, or nil if the sandbox keeps them closed. The
    ///   file's name then only counts when it is a new one, so "Notizen" doesn't turn back into "Notes".
    public static func updated(_ app: OpenWithApp, path: String, name: String?) -> OpenWithApp {
        var current = app
        current.appPath = path
        if let name {
            current.appName = name
        } else if fileName(path) != fileName(app.appPath) {
            current.appName = fileName(path)
        }
        return current
    }

    /// Whether to remember a new place. An app found on another drive can be on a disk image that is only open now.
    public static func isWorthSaving(_ found: OpenWithApp, insteadOf saved: OpenWithApp) -> Bool {
        found != saved && (found.appPath == saved.appPath || !PathMatching.isPath(found.appPath, inside: "/Volumes"))
    }

    private static func isInTrash(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0 == ".Trash" || $0 == ".Trashes" }
    }

    private static func fileName(_ path: String) -> String {
        ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    }
}
