import Foundation
import Testing
@testable import RightShortcutsActions

/// Copies, moves and deletes on a disk that can't do what the Mac's own disk can: exFAT has no lasting
/// file numbers and no room for extra data such as tags beside a file's contents.
@Suite("Other disks")
struct OtherDiskTests {
    private static let tag = "com.example.tag"

    private func tag(_ path: String, _ value: String, name: String = tag) {
        #expect(value.withCString { setxattr(path, name, $0, strlen($0), 0, 0) } == 0)
    }

    private func tagValue(_ path: String, name: String = tag) -> String? {
        var value = [UInt8](repeating: 0, count: 256)
        let size = getxattr(path, name, &value, value.count, 0, 0)
        return size < 0 ? nil : String(decoding: value.prefix(size), as: UTF8.self)
    }

    private func names(_ folder: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder).sorted()
    }

    /// macOS keeps the tags of "photo.txt" in "._photo.txt" on such a disk. That file used to come back
    /// as an ordinary one, and then nothing could be copied to such a disk again: "File exists".
    @Test(arguments: [false, true]) func aFolderSurvivesTheTripToAUSBStickAndBack(move: Bool) throws {
        let sandbox = try Sandbox(), disk = try DiskImage()
        try sandbox.file("trip/photo.txt", "photo")
        try sandbox.file("trip/inner/note.txt", "note")
        tag(sandbox.path("trip/photo.txt"), "red")
        tag(sandbox.path("trip/inner"), "blue")
        try sandbox.folder("back")

        try FileTransfer.run([sandbox.path("trip")], to: disk.folder.path, move: move)
        #expect(tagValue(disk.path("trip/photo.txt")) == "red")
        #expect(sandbox.exists("trip") == !move)

        let result = try FileTransfer.run([disk.path("trip")], to: sandbox.path("back"), move: move)
        #expect(result.keptOriginals.isEmpty)
        #expect(FileManager.default.fileExists(atPath: disk.path("trip")) == !move)
        #expect(try names(sandbox.path("back/trip")) == ["inner", "photo.txt"])
        #expect(try names(sandbox.path("back/trip/inner")) == ["note.txt"])
        #expect(tagValue(sandbox.path("back/trip/photo.txt")) == "red")
        #expect(tagValue(sandbox.path("back/trip/inner")) == "blue")

        try FileTransfer.run([sandbox.path("back/trip")], to: disk.folder.path, move: move)
        #expect(tagValue(disk.path(move ? "trip/photo.txt" : "trip 2/photo.txt")) == "red")
    }

    /// Other tools do leave such files on the Mac's own disk. Their data joins the file it belongs to,
    /// which keeps what it already has.
    @Test func looseExtraDataJoinsItsFile() throws {
        let sandbox = try Sandbox(), disk = try DiskImage()
        try sandbox.file("source.txt")
        tag(sandbox.path("source.txt"), "loose")
        tag(sandbox.path("source.txt"), "only loose", name: "com.example.other")
        tag(sandbox.path("source.txt"), String(repeating: "old font", count: 100), name: XATTR_RESOURCEFORK_NAME)
        try sandbox.file("folder/file.txt", "contents")
        tag(sandbox.path("folder/file.txt"), "own")
        #expect(copyfile(sandbox.path("source.txt"), sandbox.path("folder/._file.txt"), nil,
                         copyfile_flags_t(COPYFILE_PACK | COPYFILE_XATTR)) == 0)
        try sandbox.file("folder/._ordinary", "not extra data, just an odd name")

        try FileTransfer.run([sandbox.path("folder")], to: disk.folder.path, move: true)
        #expect(!sandbox.exists("folder"))
        #expect(tagValue(disk.path("folder/file.txt")) == "own")
        #expect(tagValue(disk.path("folder/file.txt"), name: "com.example.other") == "only loose")
        #expect(getxattr(disk.path("folder/file.txt"), XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0) == 800)
        #expect(FileManager.default.contents(atPath: disk.path("folder/file.txt")) == Data("contents".utf8))
        #expect(FileManager.default.contents(atPath: disk.path("folder/._ordinary")) == Data("not extra data, just an odd name".utf8))
    }

    /// With hidden files showing, somebody can select both.
    @Test func extraDataSelectedWithItsFileIsNotAnItemOfItsOwn() throws {
        let disk = try DiskImage()
        #expect(FileManager.default.createFile(atPath: disk.path("a.txt"), contents: Data("a".utf8)))
        tag(disk.path("a.txt"), "red")
        let both = [disk.path("._a.txt"), disk.path("a.txt")]
        #expect(FileTransfer.handledPaths(both, to: "/tmp", move: true) == [disk.path("a.txt")])
        try FileOperations.deletePermanently(FileOperations.itemsToDelete(both))
        #expect(!FileManager.default.fileExists(atPath: disk.path("a.txt")))
    }

    /// Picked by itself it is a file like any other, and an unrelated file of the same name stays as it is.
    @Test func extraDataPickedAloneIsCopiedAsAFile() throws {
        let sandbox = try Sandbox(), disk = try DiskImage()
        #expect(FileManager.default.createFile(atPath: disk.path("a.txt"), contents: Data("a".utf8)))
        tag(disk.path("a.txt"), "red")
        try FileTransfer.run([disk.path("._a.txt")], to: sandbox.root.path, move: false)
        #expect(sandbox.exists("._a.txt"))
        #expect(FileManager.default.contents(atPath: sandbox.path("._a.txt")) == FileManager.default.contents(atPath: disk.path("._a.txt")))

        try sandbox.file("a.txt", "another file")
        try sandbox.folder("there")
        try FileTransfer.run([sandbox.path("._a.txt")], to: sandbox.path("there"), move: true)
        #expect(sandbox.exists("there/._a.txt") && !sandbox.exists("._a.txt"))
        #expect(tagValue(sandbox.path("a.txt")) == nil)
    }

    /// The tag of an item on such a disk is in a file beside it, not in it. These disks keep times in
    /// coarse steps, FAT32 in steps of two seconds, so a change right after the last one is easy to miss.
    @Test(arguments: ["ExFAT", "MS-DOS FAT32"]) func aTagChangedDuringTheMoveKeepsTheOriginal(format: String) throws {
        let sandbox = try Sandbox(), disk = try DiskImage(megabytes: 64, format: format)
        for name in ["first.bin", "second.bin"] {
            let path = disk.path(name)
            #expect(FileManager.default.createFile(atPath: path, contents: Data(count: 3_000_000)))
            tag(path, "old")
            let result = try FileTransfer.run([path], to: sandbox.root.path, move: true) { _ in
                _ = setxattr(path, Self.tag, "new", 3, 0, 0)
            }
            #expect(result.keptOriginals == [name])
            #expect(tagValue(path) == "new")
        }
    }

    /// Old fonts keep nearly everything in the resource fork. When it doesn't fit, the original must stay.
    @Test func aFullDiskKeepsTheOriginal() throws {
        let sandbox = try Sandbox(), disk = try DiskImage()
        let free = try #require(try disk.folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity)
        #expect(FileManager.default.createFile(atPath: disk.path("filler"), contents: Data(count: free - 2_500_000)))
        try sandbox.file("font", "f")
        let fork = [UInt8](repeating: 7, count: 3_145_728)
        #expect(setxattr(sandbox.path("font"), XATTR_RESOURCEFORK_NAME, fork, fork.count, 0, 0) == 0)

        #expect(throws: FileOperations.Failure.couldNotCopy(name: "font", reason: FileOperations.reason(for: ENOSPC))) {
            try FileTransfer.run([sandbox.path("font")], to: disk.folder.path, move: true)
        }
        #expect(getxattr(sandbox.path("font"), XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0) == fork.count)
        #expect(try names(disk.folder.path).filter { !$0.hasPrefix(".") && $0 != "filler" }.isEmpty)
        #expect(try names(disk.folder.path).allSatisfy { !$0.contains("partial") })
    }

    /// Without lasting file numbers, dates and size tell one file from another.
    @Test func somethingElseInTheSamePlaceIsNotDeleted() throws {
        let disk = try DiskImage()
        let path = disk.path("report.txt")
        #expect(FileManager.default.createFile(atPath: path, contents: Data("old".utf8)))
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -3_600)], ofItemAtPath: path)
        let items = try FileOperations.itemsToDelete([path])
        try FileManager.default.removeItem(atPath: path)
        #expect(FileManager.default.createFile(atPath: path, contents: Data("new".utf8)))

        #expect(throws: FileOperations.Failure.replaced("report.txt")) { try FileOperations.deletePermanently(items) }
        #expect(FileManager.default.contents(atPath: path) == Data("new".utf8))

        let latest = try FileOperations.itemsToDelete([path])
        try Data("new and longer".utf8).write(to: URL(fileURLWithPath: path), options: [])
        #expect(throws: FileOperations.Failure.replaced("report.txt")) { try FileOperations.deletePermanently(latest) }
        try FileOperations.deletePermanently(FileOperations.itemsToDelete([path]))
        #expect(!FileManager.default.fileExists(atPath: path))
    }
}
