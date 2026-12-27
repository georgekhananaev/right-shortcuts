import Foundation
@testable import RightShortcutsActions
import Testing

@Suite("Copy and move")
struct FileTransferTests {
    private let box: Sandbox
    private let destination: String

    init() throws {
        box = try Sandbox()
        destination = try box.folder("Destination")
    }

    @discardableResult
    private func transfer(_ paths: [String], move: Bool = false, control: OperationControl = OperationControl(),
                          progress: @escaping (TransferProgress) -> Void = { _ in }) throws -> Int {
        try FileTransfer.run(paths, to: destination, move: move, homeDirectory: box.path("Home"),
                             control: control, progress: progress).count
    }

    /// Moves the way it works between two disks: copy, check the original, delete it.
    @discardableResult
    private func moveToAnotherDisk(_ paths: [String],
                                   progress: @escaping (TransferProgress) -> Void = { _ in }) throws -> TransferResult {
        try FileTransfer.run(paths, to: destination, move: true, homeDirectory: box.path("Home"),
                             treatsDisksAsDifferent: true, control: OperationControl(), progress: progress)
    }

    @Test func copiesFilesAndWholeFolders() throws {
        let file = try box.file("Source/notes.txt", "hello")
        let folder = try box.folder("Source/Project")
        try box.file("Source/Project/a.txt", "A")
        try box.file("Source/Project/Deep/b.txt", "B")
        try box.file("Source/Project/run.sh", "#!/bin/sh\n", permissions: 0o755)
        try FileManager.default.createSymbolicLink(atPath: box.path("Source/Project/link"), withDestinationPath: "a.txt")

        #expect(try transfer([file, folder]) == 2)

        #expect(box.text("Destination/notes.txt") == "hello")
        #expect(box.text("Destination/Project/a.txt") == "A")
        #expect(box.text("Destination/Project/Deep/b.txt") == "B")
        #expect(box.permissions("Destination/Project/run.sh") == 0o755)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: box.path("Destination/Project/link")) == "a.txt")
        #expect(box.exists("Source/notes.txt"), "copying leaves the original")
    }

    @Test func neverOverwrites() throws {
        try box.file("Destination/notes.txt", "old")
        try box.folder("Destination/Photos")
        try box.folder("Destination/Tool.app")
        let file = try box.file("Source/notes.txt", "new")
        let folder = try box.folder("Source/Photos")
        let package = try box.folder("Source/Tool.app")

        #expect(try transfer([file, folder, package]) == 3)

        #expect(box.text("Destination/notes.txt") == "old")
        #expect(box.text("Destination/notes 2.txt") == "new")
        #expect(box.names("Destination") == ["Photos", "Photos 2", "Tool 2.app", "Tool.app", "notes 2.txt", "notes.txt"])
    }

    @Test func itemsWithTheSameNameBothArrive() throws {
        let first = try box.file("One/report.txt", "1")
        let second = try box.file("Two/report.txt", "2")
        #expect(try transfer([first, second]) == 2)
        #expect(box.text("Destination/report.txt") == "1")
        #expect(box.text("Destination/report 2.txt") == "2")
    }

    @Test func movingRemovesTheOriginal() throws {
        let file = try box.file("Source/notes.txt", "hello")
        #expect(try transfer([file], move: true) == 1)
        #expect(box.text("Destination/notes.txt") == "hello")
        #expect(!box.exists("Source/notes.txt"))
    }

    @Test func movingToTheFolderItIsAlreadyInDoesNothing() throws {
        let file = try box.file("Destination/notes.txt", "hello")
        #expect(try transfer([file], move: true) == 0)
        #expect(box.names("Destination") == ["notes.txt"])
    }

    @Test func refusesToPutAFolderInsideItself() throws {
        let outer = try box.folder("Outer")
        #expect(throws: FileOperations.Failure.intoItself("Outer")) {
            try FileTransfer.run([outer], to: box.folder("Outer/Inner"), move: false, homeDirectory: box.path("Home"))
        }
    }

    @Test func refusesToMoveProtectedFoldersButCopiesThem() throws {
        let documents = try box.folder("Home/Documents")
        try box.file("Home/Documents/a.txt")
        #expect(throws: FileOperations.Failure.protected("Documents")) {
            try transfer([documents], move: true)
        }
        #expect(box.exists("Home/Documents/a.txt"))
        #expect(try transfer([documents]) == 1)
    }

    @Test func aProblemIsFoundBeforeAnythingMoves() throws {
        let file = try box.file("Source/notes.txt")
        let documents = try box.folder("Home/Documents")
        #expect(throws: FileOperations.Failure.self) { try transfer([file, documents], move: true) }
        #expect(box.exists("Source/notes.txt"))
        #expect(box.names("Destination").isEmpty)
    }

    @Test func progressEndsAtTheTotal() throws {
        var bytes = [UInt8](repeating: 0, count: 3_000_000)
        for index in bytes.indices { bytes[index] = UInt8(truncatingIfNeeded: index &* 31 &+ 7) }
        let big = try box.file("Source/big.bin", data: Data(bytes))
        let small = try box.file("Source/Folder/small.txt", "12345")
        var reports: [TransferProgress] = []

        try transfer([big, (small as NSString).deletingLastPathComponent]) { reports.append($0) }

        let last = try #require(reports.last)
        #expect(last.totalBytes == 3_000_005)
        #expect(last.completedBytes == last.totalBytes)
        #expect(last.fraction == 1)
        #expect(reports.map(\.completedBytes) == reports.map(\.completedBytes).sorted(), "progress never goes backwards")
    }

    @Test func cancellingBeforeTheStartCopiesNothing() throws {
        let file = try box.file("Source/notes.txt")
        let control = OperationControl()
        control.cancel()
        #expect(throws: CancellationError.self) { try transfer([file], control: control) }
        #expect(box.names("Destination").isEmpty)
    }

    @Test func cancellingPartWayRemovesTheUnfinishedItem() throws {
        let first = try box.file("Source/first.txt", "1")
        let folder = try box.folder("Source/Big")
        for index in 0..<40 { try box.file("Source/Big/\(index).bin", data: Data(count: 200_000)) }
        let control = OperationControl()
        var stoppedInsideBig = false

        #expect(throws: CancellationError.self) {
            try transfer([first, folder], control: control) { progress in
                // More than first.txt's single byte means Big is being copied right now.
                guard progress.completedBytes > 1_000_000, progress.completedBytes < progress.totalBytes else { return }
                stoppedInsideBig = true
                control.cancel()
            }
        }
        #expect(stoppedInsideBig)
        #expect(box.names("Destination") == ["first.txt"], "finished items stay, the unfinished one is removed")
        #expect(box.names("Source/Big").count == 40)
    }

    @Test func aNameTakenWhileCopyingIsLeftAlone() throws {
        let source = try box.file("Source/big.bin", data: Data(count: 2_500_000))
        var othersWrote = false

        // Another app creates the same name while the copy is still running.
        try transfer([source]) { [box] _ in
            guard !othersWrote else { return }
            othersWrote = true
            try? Data("theirs".utf8).write(to: URL(fileURLWithPath: box.path("Destination/big.bin")))
        }

        #expect(othersWrote)
        #expect(box.text("Destination/big.bin") == "theirs")
        #expect(box.names("Destination") == ["big 2.bin", "big.bin"])
        #expect(try Data(contentsOf: URL(fileURLWithPath: box.path("Destination/big 2.bin"))).count == 2_500_000)
    }

    @Test func nothingIsVisibleUnderTheRealNameUntilTheCopyIsComplete() throws {
        let folder = try box.folder("Source/Album")
        for index in 0..<12 { try box.file("Source/Album/\(index).bin", data: Data(count: 300_000)) }
        var namesSeenDuringCopy: Set<String> = []

        try transfer([folder]) { [box] progress in
            guard progress.completedBytes < progress.totalBytes else { return }
            namesSeenDuringCopy.formUnion(box.names("Destination").filter { !$0.hasPrefix(".") })
        }

        #expect(namesSeenDuringCopy.isEmpty, "a half-copied folder never shows up as the real thing")
        #expect(box.names("Destination") == ["Album"])
        #expect(box.names("Destination/Album").count == 12)
    }

    @Test func aBrokenLinkWithTheSameNameIsSteppedAround() throws {
        let file = try box.file("Source/notes.txt", "mine")
        try FileManager.default.createSymbolicLink(atPath: box.path("Destination/notes.txt"), withDestinationPath: "/nowhere/at/all")

        #expect(try transfer([file]) == 1)

        #expect(box.text("Destination/notes 2.txt") == "mine")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: box.path("Destination/notes.txt")) == "/nowhere/at/all")
    }

    @Test func readOnlyFoldersAreCopiedWithTheirContents() throws {
        let folder = try box.folder("Source/Vendor")
        try box.file("Source/Vendor/Inner/lib.txt", "code")
        for path in ["Source/Vendor/Inner", "Source/Vendor"] {
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: box.path(path))
        }

        #expect(try transfer([folder]) == 1)

        #expect(box.text("Destination/Vendor/Inner/lib.txt") == "code")
        #expect(box.permissions("Destination/Vendor") == 0o555)
        #expect(box.permissions("Destination/Vendor/Inner") == 0o555)
    }

    @Test func lockedItemsAreCopiedAndStayLocked() throws {
        let file = try box.file("Source/contract.txt", "signed")
        let folder = try box.folder("Source/Archive")
        try box.file("Source/Archive/old.txt", "old")
        box.setLocked(true, box.path("Source/Archive/old.txt"))
        box.setLocked(true, file)
        box.setLocked(true, folder)

        #expect(try transfer([file, folder]) == 2)

        #expect(box.text("Destination/contract.txt") == "signed")
        #expect(box.isLocked("Destination/contract.txt"))
        #expect(box.text("Destination/Archive/old.txt") == "old")
        #expect(box.isLocked("Destination/Archive"))
        #expect(box.isLocked("Destination/Archive/old.txt"))
    }

    @Test func aLockedItemIsNotMoved() throws {
        let file = try box.file("Source/contract.txt", "signed")
        box.setLocked(true, file)
        #expect(throws: FileOperations.Failure.locked("contract.txt")) { try transfer([file], move: true) }
        #expect(box.exists("Source/contract.txt"))
        #expect(box.names("Destination").isEmpty)
    }

    @Test func cancellingLeavesNothingEvenWhenLockedFilesWereAlreadyCopied() throws {
        let folder = try box.folder("Source/Big")
        for index in 0..<30 { try box.file("Source/Big/\(index).bin", data: Data(count: 200_000)) }
        for index in 0..<30 { box.setLocked(true, box.path("Source/Big/\(index).bin")) }
        let control = OperationControl()

        #expect(throws: CancellationError.self) {
            try transfer([folder], control: control) { progress in
                if progress.completedBytes > 1_000_000 { control.cancel() }
            }
        }
        #expect(box.names("Destination").isEmpty)
    }

    @Test func aFailedCopyLeavesNoPartialItemAndNamesTheCulprit() throws {
        let folder = try box.folder("Source/Mixed")
        try box.file("Source/Mixed/fine.txt")
        try box.file("Source/Mixed/locked.txt", "secret", permissions: 0o000)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: box.path("Source/Mixed/locked.txt")) }

        #expect {
            try transfer([folder])
        } throws: { error in
            guard case FileOperations.Failure.couldNotCopy(let name, _) = error else { return false }
            return name == "locked.txt"
        }
        #expect(box.names("Destination").isEmpty)
    }

    // MARK: - Moving to another disk

    @Test func anUnchangedFolderIsMovedCompletely() throws {
        let folder = try box.folder("Source/Project")
        try box.file("Source/Project/a.txt", "A")
        try box.file("Source/Project/Deep/b.txt", "B")
        try box.folder("Source/Project/Empty")
        try box.file("Source/Project/.DS_Store", "old view", permissions: 0o644)
        try FileManager.default.createSymbolicLink(atPath: box.path("Source/Project/link"), withDestinationPath: "a.txt")
        try FileManager.default.linkItem(atPath: box.path("Source/Project/a.txt"), toPath: box.path("Source/Project/hard.txt"))
        try box.file("Source/Project/big.bin", data: Data(count: 3_000_000))
        var rewroteView = false

        let result = try moveToAnotherDisk([folder]) { [box] _ in
            // Finder rewrites its view settings whenever it likes.
            guard !rewroteView else { return }
            rewroteView = true
            _ = try? box.file("Source/Project/.DS_Store", "a new and longer view")
        }

        #expect(rewroteView)
        #expect(result == TransferResult(count: 1))
        #expect(!box.exists("Source/Project"))
        #expect(box.text("Destination/Project/Deep/b.txt") == "B")
        #expect(box.names("Destination/Project").contains("Empty"))
    }

    @Test func aFileAddedDuringTheMoveIsNotLost() throws {
        let folder = try box.folder("Source/Project")
        try box.file("Source/Project/big.bin", data: Data(count: 3_000_000))
        let result = try moveToAnotherDisk([folder]) { [box] _ in
            _ = try? box.file("Source/Project/new.txt", "just saved")
        }
        #expect(result == TransferResult(count: 1, keptOriginals: ["Project"]))
        #expect(box.text("Source/Project/new.txt") == "just saved")
        #expect(box.names("Source/Project") == ["big.bin", "new.txt"], "nothing of the original is gone")
        #expect(box.exists("Destination/Project/big.bin"))
    }

    @Test func aFileEditedAfterItWasCopiedKeepsItsNewContent() throws {
        let library = try box.folder("Source/Photos.photoslibrary")
        for name in ["a", "b", "c"] { try box.file("Source/Photos.photoslibrary/\(name).bin", data: Data(count: 2_000_000)) }
        let other = try box.file("Source/other.txt", "other")
        var edited: String?

        let result = try moveToAnotherDisk([library, other]) { [box] progress in
            // By now the first file is copied; its name depends on the order the disk lists them in.
            guard edited == nil, progress.completedBytes > 2_500_000,
                  let staging = box.names("Destination").first(where: { $0.hasSuffix(".partial") }),
                  let copied = box.names("Destination/" + staging).first(where: { name in
                      let size = try? FileManager.default.attributesOfItem(atPath: box.path("Destination/\(staging)/\(name)"))[.size] as? Int
                      return size == 2_000_000
                  }) else { return }
            edited = copied
            _ = try? box.file("Source/Photos.photoslibrary/" + copied, "edited")
        }

        let name = try #require(edited)
        #expect(result == TransferResult(count: 2, keptOriginals: ["Photos.photoslibrary"]))
        #expect(box.text("Source/Photos.photoslibrary/" + name) == "edited")
        #expect(box.names("Source/Photos.photoslibrary").count == 3, "a library that changed stays complete")
        #expect(!box.exists("Source/other.txt"), "the other items are still moved")
    }

    @Test func aTagAddedDuringTheMoveKeepsTheOriginal() throws {
        let file = try box.file("Source/big.bin", data: Data(count: 3_000_000))
        let result = try moveToAnotherDisk([file]) { _ in
            _ = setxattr(file, "com.apple.metadata:_kMDItemUserTags", "x", 1, 0, 0)
        }
        #expect(result.keptOriginals == ["big.bin"])
        #expect(box.exists("Source/big.bin"))
    }

    @Test func aTagAddedToAFolderInsideKeepsTheOriginal() throws {
        let folder = try box.folder("Source/Project")
        let inner = try box.folder("Source/Project/Inner")
        try box.file("Source/Project/Inner/big.bin", data: Data(count: 3_000_000))
        let result = try moveToAnotherDisk([folder]) { _ in
            _ = setxattr(inner, "com.apple.metadata:_kMDItemUserTags", "x", 1, 0, 0)
        }
        #expect(result.keptOriginals == ["Project"])
        #expect(box.exists("Source/Project/Inner/big.bin"))
    }

    /// The user has two versions of the first item to look at, whatever happens to the next one.
    /// Some disks copy 3 MB in several steps, others in one, as 1 MiB usually is.
    @Test(arguments: [1 << 20, 3_000_000]) func keptOriginalsAreNamedWhenTheMoveStopsLater(size: Int) throws {
        let first = try box.file("Source/first.bin", data: Data(count: size))
        let second = try box.file("Source/second.bin", data: Data(count: size))
        let control = OperationControl()
        var isEdited = false
        let error = #expect(throws: StoppedTransfer.self) {
            try FileTransfer.run([first, second], to: destination, move: true, homeDirectory: box.path("Home"),
                                 treatsDisksAsDifferent: true, control: control) { [box] progress in
                if !isEdited { isEdited = (try? box.file("Source/first.bin", "edited")) != nil }
                if progress.completedBytes > size { control.cancel() }
            }
        }
        #expect(error?.keptOriginals == ["first.bin"])
        #expect(error?.reason is CancellationError)
        #expect(box.text("Source/first.bin") == "edited")
        #expect(box.exists("Source/second.bin"))
        #expect(box.names("Destination") == ["first.bin"])
    }

    // MARK: - Extra attributes

    @Test func onlySeriousAttributeProblemsStopACopy() {
        func stops(_ code: Int32, _ attribute: String? = "com.apple.metadata:_kMDItemUserTags", move: Bool = false) -> Bool {
            ExtraAttributes.problemStopsTheCopy(code: code, attribute: attribute, isMove: move)
        }
        for code in [ENOSPC, EDQUOT, EIO] {
            #expect(stops(code))
            #expect(stops(code, nil, move: true))
        }
        #expect(!stops(ENOTSUP))
        #expect(!stops(EPERM, move: true), "a disk without room for tags must not stop a move")
        #expect(stops(EPERM, "com.apple.ResourceFork", move: true))
        #expect(!stops(EPERM, "com.apple.ResourceFork"), "copying leaves the original, so nothing is lost")
    }

    // MARK: - Folders macOS protects against deleting

    private func addRule(_ rule: String, to path: String) throws {
        let chmod = try Process.run(URL(fileURLWithPath: "/bin/chmod"), arguments: ["+a", rule, path])
        chmod.waitUntilExit()
        try #require(chmod.terminationStatus == 0)
    }

    private func rules(_ relative: String) throws -> String {
        let list = try #require(acl_get_file(box.path(relative), ACL_TYPE_EXTENDED), "no rules at all")
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        let text = try #require(acl_to_text(list, nil))
        defer { acl_free(text) }
        return String(cString: text)
    }

    @Test func aCopyOfAProtectedFolderIsAnOrdinaryFolder() throws {
        let documents = try box.folder("Home/Documents")
        try box.file("Home/Documents/Inner/a.txt", "A")
        for path in ["Home/Documents", "Home/Documents/Inner"] {
            try addRule("everyone deny delete", to: box.path(path))
            try addRule("everyone deny writeextattr", to: box.path(path))
            try addRule("everyone allow list", to: box.path(path))
        }

        #expect(try transfer([documents]) == 1)

        #expect(box.names("Destination") == ["Documents"], "no hidden leftovers")
        for path in ["Destination/Documents", "Destination/Documents/Inner"] {
            let left = try rules(path)
            #expect(!left.contains("deny"), "\(path): \(left)")
            #expect(left.contains("allow"), "other rules stay")
            #expect(setxattr(box.path(path), "com.apple.metadata:_kMDItemUserTags", "x", 1, 0, 0) == 0, "can be tagged")
        }
        try FileManager.default.moveItem(atPath: box.path("Destination/Documents/Inner"), toPath: box.path("Destination/Renamed"))
        try FileManager.default.removeItem(atPath: box.path("Destination/Documents"))
        #expect(try rules("Home/Documents").contains("deny"), "the original keeps its rules")
    }

    @Test func aStoppedCopyOfAProtectedFolderLeavesNothing() throws {
        let folder = try box.folder("Source/Big")
        for index in 0..<10 { try box.file("Source/Big/In/\(index).bin", data: Data(count: 500_000)) }
        try addRule("everyone deny delete", to: folder)
        try addRule("everyone deny delete,delete_child", to: box.path("Source/Big/In"))
        let control = OperationControl()
        #expect(throws: CancellationError.self) {
            try transfer([folder], control: control) { if $0.completedBytes > 1_000_000 { control.cancel() } }
        }
        #expect(box.names("Destination").isEmpty)
    }

    @Test func aProtectedFolderInsideIsNotMovedToAnotherDisk() throws {
        let folder = try box.folder("Source/Backup")
        try box.file("Source/Backup/Documents/a.txt", "A")
        try addRule("everyone deny delete", to: box.path("Source/Backup/Documents"))
        #expect {
            try moveToAnotherDisk([folder])
        } throws: { error in
            guard case FileOperations.Failure.couldNotMove(let name, _) = error else { return false }
            return name == "Documents"
        }
        #expect(box.text("Source/Backup/Documents/a.txt") == "A")
        #expect(box.names("Destination").isEmpty)
    }

    // MARK: - A folder and an item in it

    @Test func anItemInsideASelectedFolderGoesWithIt() throws {
        let folder = try box.folder("Source/b")
        let inner = try box.file("Source/b/x", "inner")
        let neighbour = try box.file("Source/b c", "neighbour")

        #expect(try transfer([folder, neighbour, inner]) == 2)
        #expect(box.names("Destination") == ["b", "b c"], "no loose second copy")

        #expect(try transfer([folder, inner, neighbour], move: true) == 2)
        #expect(box.names("Source").isEmpty)
        #expect(box.text("Destination/b 2/x") == "inner")
    }

    @Test func anItemMovesOutOfAFolderThatIsAlreadyInPlace() throws {
        let folder = try box.folder("Destination/Folder")
        let inner = try box.file("Destination/Folder/x.txt", "inner")
        #expect(try transfer([folder, inner], move: true) == 1)
        #expect(box.names("Destination") == ["Folder", "x.txt"])
    }
}
