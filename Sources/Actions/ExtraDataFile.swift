import Darwin
import Foundation
import RightShortcutsCore

/// Disks such as exFAT can't keep extra data, such as tags, with a file. macOS puts it into a second,
/// hidden file there: "._photo.jpg" beside "photo.jpg". That file belongs to the first one. Copied like
/// any other file it would end up as clutter, or collide with the one macOS makes for the copy.
enum ExtraDataFile {
    private static let prefix = "._"
    /// How such a file begins (AppleDouble, version 2).
    private static let signature: [UInt8] = [0x00, 0x05, 0x16, 0x07]

    /// Whether macOS keeps extra data in such files on the disk `url` is on.
    static func isUsed(on url: URL) -> Bool {
        struct Answer {
            var length: UInt32 = 0
            var capabilities = vol_capabilities_attr_t()
        }
        // Only the top folder of a disk answers questions about the disk.
        guard let disk = try? url.resourceValues(forKeys: [.volumeURLKey]).volume else { return false }
        var question = attrlist()
        question.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        question.volattr = attrgroup_t(ATTR_VOL_INFO) | attrgroup_t(ATTR_VOL_CAPABILITIES)
        var answer = Answer()
        guard getattrlist(disk.path, &question, &answer, MemoryLayout<Answer>.size, 0) == 0 else { return false }
        return answer.capabilities.capabilities.1 & UInt32(VOL_CAP_INT_EXTENDED_ATTR) == 0
    }

    /// Where the extra data of the item at `path` is, if its disk keeps it in a file.
    static func path(for item: String) -> String {
        let item = item as NSString
        return (item.deletingLastPathComponent as NSString).appendingPathComponent(prefix + item.lastPathComponent)
    }

    /// The item that the file at `path` holds the extra data of. Nil for every other file.
    static func owner(of path: String) -> String? {
        let name = (path as NSString).lastPathComponent
        guard name.hasPrefix(prefix), name.count > prefix.count else { return nil }
        let folder = (path as NSString).deletingLastPathComponent as NSString
        let owner = folder.appendingPathComponent(String(name.dropFirst(prefix.count)))
        guard FileNaming.itemExists(URL(fileURLWithPath: owner)),
              let file = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? file.close() }
        guard let start = try? file.read(upToCount: signature.count), Array(start) == signature else { return nil }
        return owner
    }

    /// The list without the files that hold the extra data of another item in it. They go wherever that goes.
    static func withoutThem(_ paths: [String]) -> [String] {
        let all = Set(paths)
        return paths.filter { path in
            guard let owner = owner(of: path), all.contains(owner) else { return true }
            return !isUsed(on: URL(fileURLWithPath: path))
        }
    }

    /// Gives `item` the extra data in the file at `path`, except for what the item already has.
    static func add(_ path: String, to item: String, isMove: Bool) throws {
        let unpacked = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        guard FileManager.default.createFile(atPath: unpacked, contents: nil) else { throw POSIXError(.EIO) }
        defer { unlink(unpacked) }
        try unpack(path, to: unpacked)
        // On a disk like this every file seems to have a resource fork, so an empty one doesn't count.
        for name in try attributeNames(of: unpacked) where getxattr(item, name, nil, 0, 0, XATTR_NOFOLLOW) <= 0 {
            let size = getxattr(unpacked, name, nil, 0, 0, 0)
            try check(Int32(clamping: size))
            var value = [UInt8](repeating: 0, count: size)
            try check(Int32(clamping: getxattr(unpacked, name, &value, size, 0, 0)))
            if setxattr(item, name, value, size, 0, XATTR_NOFOLLOW) != 0,
               ExtraAttributes.problemStopsTheCopy(code: errno, attribute: name, isMove: isMove) { try check(-1) }
        }
    }

    /// Writes the extra data in the file at `path` to an empty file. The sandbox doesn't let an app mark
    /// a file as downloaded, and without an answer to that `copyfile` would leave out all that follows.
    private static func unpack(_ path: String, to target: String) throws {
        guard let state = copyfile_state_alloc() else { throw POSIXError(.ENOMEM) }
        defer { copyfile_state_free(state) }
        let callback: copyfile_callback_t = { _, stage, _, _, _, _ in
            let isRefused = stage == COPYFILE_ERR && [EPERM, EACCES].contains(errno)
            return isRefused ? COPYFILE_SKIP : stage == COPYFILE_ERR ? COPYFILE_QUIT : COPYFILE_CONTINUE
        }
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
        // Problems come back as 1 as well as -1.
        if copyfile(path, target, state, copyfile_flags_t(COPYFILE_UNPACK | COPYFILE_XATTR)) != 0 { try check(-1) }
    }

    private static func attributeNames(of path: String) throws -> [String] {
        let size = listxattr(path, nil, 0, 0)
        try check(Int32(clamping: size))
        var names = [UInt8](repeating: 0, count: size)
        try check(Int32(clamping: names.withUnsafeMutableBytes {
            listxattr(path, $0.baseAddress?.assumingMemoryBound(to: CChar.self), size, 0)
        }))
        return names.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
    }

    private static func check(_ status: Int32) throws {
        if status < 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
