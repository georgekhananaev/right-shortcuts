import Foundation

/// Which folders the app never asks for, and doesn't take when somebody picks them. Apple rejected
/// version 1.0.0 for asking for more than the user's home folder.
public enum AccessPolicy {
    public struct Refusal: LocalizedError, Equatable {
        public let folder: String

        public var errorDescription: String? {
            String(localized: "Right Shortcuts never asks for access to “\(FinderName.of(folder))”. It works in your home folder and on your other drives.")
        }
    }

    /// Whether the app works in folders all users share, such as Applications.
    #if DIRECT_DOWNLOAD
    public static let allowsSharedFolders = true
    #else
    public static let allowsSharedFolders = false
    #endif

    private static let sharedFolders = ["/Applications", "/opt", "/private", "/etc", "/tmp", "/var"]
    /// Each user's own temporary folder is in here.
    private static let temporaryFolders = "/var/folders"
    private static let systemFolders = ["/System", "/Library", "/bin", "/sbin", "/usr"]
    /// The startup disk's own name for the part of it that can change.
    private static let dataVolume = "/System/Volumes/Data"

    /// True for system folders, other users' home folders and every folder that holds more than
    /// the user's own files: the startup disk, all users, all drives, or the drive the home folder is on.
    public static func refuses(
        _ folder: String,
        home: String = UserHome.path,
        allowsSharedFolders: Bool = AccessPolicy.allowsSharedFolders
    ) -> Bool {
        let homes = names(of: home)
        return names(of: folder).contains { name in
            if PathMatching.isPath(name, insideAny: homes + [temporaryFolders]) { return false }
            return ["/Volumes", "/Users"].contains(name)
                || homes.contains { PathMatching.isPath($0, inside: name) }
                || PathMatching.isPath(name, insideAny: systemFolders)
                || (!allowsSharedFolders && PathMatching.isPath(name, insideAny: sharedFolders))
                || isInsideAnotherHome(name, homes: homes)
        }
    }

    /// - Throws: `Refusal` for a folder the app doesn't take.
    public static func check(_ folder: String) throws {
        if refuses(folder) { throw Refusal(folder: folder) }
    }

    /// Home folders sit next to each other in a folder called Users. So does "Shared", which everybody may use.
    private static func isInsideAnotherHome(_ path: String, homes: [String]) -> Bool {
        let parents = homes.map { ($0 as NSString).deletingLastPathComponent }.filter { $0.hasSuffix("/Users") } + ["/Users"]
        return parents.contains { PathMatching.isPath(path, inside: $0) && !PathMatching.isPath(path, inside: $0 + "/Shared") }
    }

    /// The path as given and the place it leads to: "/Volumes/Macintosh HD" is a link to "/",
    /// and "/System/Volumes/Data/Users" is another name for "/Users".
    private static func names(of path: String) -> [String] {
        [(path as NSString).standardizingPath, URL(fileURLWithPath: path).resolvingSymlinksInPath().path].map { name in
            guard PathMatching.isPath(name, inside: dataVolume) else { return name }
            let rest = String(name.dropFirst(dataVolume.count))
            return rest.isEmpty ? "/" : rest
        }
    }
}
