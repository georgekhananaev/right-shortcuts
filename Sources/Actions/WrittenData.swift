import Darwin

/// What was written stays in memory for a while before it reaches the disk. A move waits for that,
/// so pulling out a drive a moment later can't cost the only copy.
enum WrittenData {
    /// Sends a file's contents to its disk.
    /// - Returns: The error code if the disk didn't take them.
    static func flush(_ file: String) -> Int32? {
        withOpen(file) { fsync($0) }
    }

    /// Has the disk that holds `folder` store what it was sent. Disks keep some of it in memory of their own.
    static func settle(_ folder: String) -> Int32? {
        withOpen(folder) { fcntl($0, F_FULLFSYNC) }
    }

    /// Some disks and servers can't do this, and a file that can't be opened can't be waited for.
    /// Neither says that anything went wrong with the copy.
    private static func withOpen(_ path: String, _ work: (Int32) -> Int32) -> Int32? {
        let file = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard file >= 0 else { return nil }
        defer { close(file) }
        guard work(file) != 0 else { return nil }
        let code = errno
        return [ENOTSUP, EINVAL, ENOTTY].contains(code) ? nil : code
    }
}
