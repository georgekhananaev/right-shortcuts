import Darwin
import Foundation

/// What an original looked like while it was copied. A move to another disk deletes the original
/// afterwards, but only if it is still what was copied.
final class CopiedOriginal {
    /// The parts of a file's state that change when somebody works on it.
    private struct Fingerprint: Equatable {
        let size: off_t
        let modified: Int
        let modifiedNanoseconds: Int
        /// Nil on disks that make file numbers up as they go.
        let number: UInt64?
        /// When anything about the file last changed, tags included. Nil where that proves nothing:
        /// deleting one hard link changes the others, and downloading a cloud file changes it too.
        let changed: Int?
        let changedNanoseconds: Int?

        init(_ info: stat, hasLastingNumbers: Bool) {
            size = info.st_size
            modified = info.st_mtimespec.tv_sec
            modifiedNanoseconds = info.st_mtimespec.tv_nsec
            number = hasLastingNumbers ? info.st_ino : nil
            let isTelling = hasLastingNumbers && info.st_nlink == 1 && info.st_flags & UInt32(SF_DATALESS) == 0
            changed = isTelling ? info.st_ctimespec.tv_sec : nil
            changedNanoseconds = isTelling ? info.st_ctimespec.tv_nsec : nil
        }

        /// Only what both states can tell counts.
        func matches(_ other: Fingerprint) -> Bool {
            guard size == other.size, modified == other.modified,
                  modifiedNanoseconds == other.modifiedNanoseconds, number == other.number else { return false }
            guard let changed, let otherChanged = other.changed else { return true }
            return changed == otherChanged && changedNanoseconds == other.changedNanoseconds
        }
    }

    /// What people attach to a folder in Finder: its tags, comment, label and icon. A folder's dates
    /// say nothing, because they change with every file in it.
    private struct FinderMarks: Equatable {
        private static let names = [XATTR_FINDERINFO_NAME, "com.apple.metadata:_kMDItemUserTags",
                                    "com.apple.metadata:kMDItemFinderComment"]
        private let values: [[UInt8]?]

        init(_ path: String) {
            values = Self.names.map { name in
                let size = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
                guard size >= 0 else { return nil }
                var value = [UInt8](repeating: 0, count: size)
                return getxattr(path, name, &value, size, 0, XATTR_NOFOLLOW) == size ? value : nil
            }
        }
    }

    /// Thrown when the original isn't what was copied anymore.
    private struct Changed: Error {}

    private let source: String
    private let hasLastingNumbers: Bool
    private let usesExtraDataFiles: Bool
    private var files: [String: Fingerprint] = [:]
    /// Nil for a folder whose marks are in a file of their own, which is noted like any other file.
    private var folders: [String: FinderMarks?] = [:]

    init(_ source: URL) {
        self.source = source.path
        hasLastingNumbers = ItemIdentity.isReliable(on: source)
        usesExtraDataFiles = ExtraDataFile.isUsed(on: source)
    }

    /// Notes a file at the moment its copy starts.
    func noteFile(_ path: String) {
        note(path)
        if usesExtraDataFiles { note(ExtraDataFile.path(for: path)) }
    }

    func noteFolder(_ path: String) {
        folders.updateValue(marks(of: path), forKey: path)
        if usesExtraDataFiles { note(ExtraDataFile.path(for: path)) }
    }

    /// Notes a file with another item's extra data, unless that was done when the other item was copied.
    func noteExtraDataFile(_ path: String) {
        if files[path] == nil { note(path) }
    }

    private func marks(of folder: String) -> FinderMarks? {
        usesExtraDataFiles ? nil : FinderMarks(folder)
    }

    private func note(_ path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        files[path] = Fingerprint(info, hasLastingNumbers: hasLastingNumbers)
        if !hasLastingNumbers { waitForNextTimeStep(after: info.st_mtimespec) }
    }

    /// Disks without lasting numbers also keep coarse times: exFAT in steps of a hundredth of a second, FAT32
    /// of two seconds. A second change within one step would look like none, so the copy of a file that was
    /// changed just now starts with the next step. Files changed earlier don't wait.
    private func waitForNextTimeStep(after modified: timespec) {
        let step = modified.tv_nsec == 0 ? 2 : 0.01
        let age = Date().timeIntervalSince1970 - (Double(modified.tv_sec) + Double(modified.tv_nsec) / 1_000_000_000)
        if (0..<step).contains(age) { Thread.sleep(forTimeInterval: step - age + 0.001) }
    }

    /// Deletes the original if nothing in it is new or changed. All of it is looked at first, so an
    /// app or a photo library that changed stays complete.
    /// - Returns: False when the original was kept.
    func remove() throws -> Bool {
        do {
            // It lies beside the original, so the visit below doesn't come past it.
            if usesExtraDataFiles { try visit(ExtraDataFile.path(for: source), isLast: false) }
            try visit(source, isLast: false)
            try visit(source, isLast: true)
            return true
        } catch is Changed {
            return false
        }
    }

    /// Checks one item and everything in it. The last visit deletes each part right after its check.
    private func visit(_ path: String, isLast: Bool) throws {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            // Gone already: deleted by somebody else, or a "._" file that left together with its main file.
            if errno == ENOENT { return }
            throw failure(path)
        }
        guard info.st_mode & S_IFMT == S_IFDIR else {
            // Finder rewrites this one whenever it likes.
            if (path as NSString).lastPathComponent != ".DS_Store" {
                guard let copied = files[path],
                      copied.matches(Fingerprint(info, hasLastingNumbers: hasLastingNumbers)) else { throw Changed() }
            }
            if isLast, unlink(path) != 0, errno != ENOENT { throw failure(path) }
            return
        }

        guard let copied = folders[path], copied == marks(of: path) else { throw Changed() }
        for name in try FileManager.default.contentsOfDirectory(atPath: path) {
            try visit(path + "/" + name, isLast: isLast)
        }
        guard isLast, rmdir(path) != 0, errno != ENOENT else { return }
        // Something new arrived a moment ago.
        if errno == ENOTEMPTY || errno == EEXIST { throw Changed() }
        throw failure(path)
    }

    private func failure(_ path: String) -> FileOperations.Failure {
        .couldNotMove(name: (path as NSString).lastPathComponent, reason: FileOperations.reason(for: errno))
    }
}
