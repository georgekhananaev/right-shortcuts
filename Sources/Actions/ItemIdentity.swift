import Darwin
import Foundation

/// An item the user picked, recognised by more than its path, so that something else that takes
/// its place later isn't mistaken for it.
public struct ItemIdentity: Equatable, Sendable {
    public let path: String
    private let device: dev_t
    /// Nil on disks that make file numbers up as they go; there its dates and size count.
    private let number: UInt64?
    private let created: Int
    /// Servers don't always tell when a file was created. What is in it counts there as well.
    private let size: off_t
    private let modified: Int
    private let kind: mode_t
    /// Disks such as FAT32 round dates, so a date read again can be this many seconds off.
    private static let roundedSeconds = 2

    /// Nil when nothing is there. Links are not followed, so a link swapped in for a folder is noticed.
    public init?(_ path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        self.path = path
        device = info.st_dev
        kind = info.st_mode & S_IFMT
        created = info.st_birthtimespec.tv_sec
        size = info.st_size
        modified = info.st_mtimespec.tv_sec
        number = Self.isReliable(on: URL(fileURLWithPath: path)) ? info.st_ino : nil
    }

    /// Whether the same item is still at its path.
    var isStillThere: Bool {
        guard let current = ItemIdentity(path), current.device == device, current.kind == kind else { return false }
        if let number { return current.number == number }
        guard abs(current.created - created) <= Self.roundedSeconds else { return false }
        // Finder's own notes change a folder's date and size at any time.
        return kind != S_IFREG || (current.size == size && abs(current.modified - modified) <= Self.roundedSeconds)
    }

    /// Whether the disk keeps an item's number for as long as the item exists.
    static func isReliable(on url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.volumeSupportsPersistentIDsKey]).volumeSupportsPersistentIDs) == true
    }
}
