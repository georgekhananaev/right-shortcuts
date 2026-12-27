import Darwin
import Foundation

/// Whether a folder the user picked earlier is still where it was.
public enum FolderPresence: Equatable, Sendable {
    case present
    /// Moved, renamed or deleted.
    case missing
    /// On a drive that isn't connected.
    case driveMissing

    /// - Parameter drives: The names of the connected drives. One can come back under another path
    ///   ("USB 1"), and then the folder is missing and not the drive.
    public init(of path: String, drives: () -> [String] = Self.connectedDrives, isGone: (String) -> Bool = Self.isGone) {
        guard isGone(path) else {
            self = .present
            return
        }
        let parts = path.split(separator: "/")
        guard parts.count > 1, parts[0] == "Volumes" else {
            self = .missing
            return
        }
        let drive = String(parts[1])
        self = isGone("/Volumes/\(drive)") && !drives().contains(drive) ? .driveMissing : .missing
    }

    /// Only "no such file" counts. A folder the app may not look into is still there.
    public static func isGone(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) != 0 && errno == ENOENT
    }

    public static func connectedDrives() -> [String] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeNameKey], options: [.skipHiddenVolumes])
        return (urls ?? []).compactMap { try? $0.resourceValues(forKeys: [.volumeNameKey]).volumeName }
    }
}
