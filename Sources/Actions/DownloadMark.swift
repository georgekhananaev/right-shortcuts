import Darwin
import Foundation
import RightShortcutsCore

/// The mark macOS puts on everything that was downloaded, so that it checks a program before it is
/// first opened. In the sandbox, renaming an item drops its mark, and a moved or copied item gets its
/// name with a rename. The app then has to put the mark back, or that check would never happen.
enum DownloadMark {
    typealias Properties = [String: Any]

    /// The mark of an item, or nil if it has none or the user has already agreed to open it.
    /// Throws when an access rule on the item hides whether there is one: a download could come with
    /// such a rule, and would lose its mark without anyone noticing.
    static func properties(of url: URL) throws(POSIXError) -> Properties? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw lastError }
        // A link has no mark of its own, and what it points to is somewhere else.
        guard info.st_mode & S_IFMT != S_IFLNK else { return nil }
        // Any other failure means that the disk has no such marks.
        if !isThere(url), errno == EACCES || errno == EPERM { throw lastError }
        return try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties
    }

    /// Puts the mark back on an item that lost it.
    static func restore(_ properties: Properties, on url: URL) {
        guard !isThere(url) else { return }
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return }
        // Nothing can be added to a read-only item, not even by its owner.
        let isReadOnly = info.st_mode & S_IWUSR == 0
        if isReadOnly { chmod(url.path, info.st_mode | S_IWUSR) }
        defer { if isReadOnly { chmod(url.path, info.st_mode) } }

        var values = URLResourceValues()
        values.quarantineProperties = properties
        var item = url
        try? item.setResourceValues(values)
        if !isThere(url) { Log.app.error("Couldn’t keep the download mark on \(url.path, privacy: .public)") }
    }

    private static func isThere(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) > 0
    }

    private static var lastError: POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}
