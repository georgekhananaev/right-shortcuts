import Darwin
import Foundation
@testable import RightShortcutsActions
import Testing

/// Renaming only drops the mark inside the sandbox, so these tests take it off themselves.
@Suite("Downloaded items")
struct DownloadMarkTests {
    private static let name = "com.apple.quarantine"
    private let box: Sandbox

    init() throws { box = try Sandbox() }

    /// - Parameter flags: 0083 after a download, 00c3 once the user has opened the item.
    private func mark(_ path: String, flags: String = "0083") {
        let value = "\(flags);6b3098e8;Safari;D702D2AF-34E2-47B2-AC59-2EBEB4FD7D54"
        #expect(setxattr(path, Self.name, value, value.utf8.count, 0, XATTR_NOFOLLOW) == 0)
    }

    private func markValue(_ path: String) -> String? {
        var buffer = [UInt8](repeating: 0, count: 512)
        let length = getxattr(path, Self.name, &buffer, buffer.count, 0, XATTR_NOFOLLOW)
        return length > 0 ? String(decoding: buffer[..<length], as: UTF8.self) : nil
    }

    /// Whether macOS still checks the item before it opens it: 0x40 is set once the user has agreed.
    private func isUnchecked(_ path: String) throws -> Bool {
        let flags = try #require(markValue(path)?.prefix(4))
        return try #require(Int(flags, radix: 16)) & 0x40 == 0
    }

    @Test(arguments: [0o644, 0o755, 0o444]) func aLostMarkIsPutBack(permissions: Int) throws {
        let path = try box.file("Setup.command", "#!/bin/sh\n", permissions: permissions)
        chmod(path, 0o644)
        mark(path)
        chmod(path, mode_t(permissions))
        let url = URL(fileURLWithPath: path)
        let properties = try #require(try DownloadMark.properties(of: url))

        chmod(path, 0o644)
        removexattr(path, Self.name, 0)
        chmod(path, mode_t(permissions))
        #expect(markValue(path) == nil)
        DownloadMark.restore(properties, on: url)
        #expect(try isUnchecked(path))
        #expect(markValue(path)?.hasSuffix("D702D2AF-34E2-47B2-AC59-2EBEB4FD7D54") == true, "still the same download")
        #expect(box.permissions("Setup.command") == permissions)
    }

    @Test func anAppKeepsItsMarkAsAFolder() throws {
        try box.file("Setup.app/Contents/MacOS/Tool", "#!/bin/sh\n", permissions: 0o755)
        let app = URL(fileURLWithPath: box.path("Setup.app"))
        mark(app.path)
        let properties = try #require(try DownloadMark.properties(of: app))
        removexattr(app.path, Self.name, 0)
        DownloadMark.restore(properties, on: app)
        #expect(try isUnchecked(app.path))
    }

    @Test func aMarkThatIsStillThereStaysAsItIs() throws {
        let path = try box.file("Setup.dmg", "image")
        mark(path)
        let before = markValue(path)
        DownloadMark.restore(try #require(try DownloadMark.properties(of: URL(fileURLWithPath: path))), on: URL(fileURLWithPath: path))
        #expect(markValue(path) == before)
    }

    @Test func onlyMarkedItemsHaveSomethingToKeep() throws {
        let plain = try box.file("mine.txt", "mine")
        #expect(try DownloadMark.properties(of: URL(fileURLWithPath: plain)) == nil)

        let downloaded = try box.file("Setup.dmg", "image")
        mark(downloaded)
        try FileManager.default.createSymbolicLink(atPath: box.path("link"), withDestinationPath: downloaded)
        #expect(try DownloadMark.properties(of: URL(fileURLWithPath: box.path("link"))) == nil, "a link isn't the download")
    }

    @Test(arguments: [false, true], [false, true]) func copiesAndMovesKeepIt(move: Bool, acrossDisks: Bool) throws {
        let destination = try box.folder("Destination")
        let image = try box.file("Source/Setup.dmg", "image")
        mark(image)
        try FileTransfer.run([image], to: destination, move: move, homeDirectory: box.path("Home"),
                             treatsDisksAsDifferent: acrossDisks, control: OperationControl(), progress: { _ in })
        #expect(try isUnchecked(box.path("Destination/Setup.dmg")))
    }

    private static let hidingRules = ["readextattr", "readattr", "readattr,readextattr", "readattr,readextattr,readsecurity"]

    private func changeRules(_ arguments: [String]) throws {
        let chmod = try Process.run(URL(fileURLWithPath: "/bin/chmod"), arguments: arguments)
        chmod.waitUntilExit()
        try #require(chmod.terminationStatus == 0)
    }

    @Test(arguments: hidingRules) func aHiddenMarkIsNotTakenForNone(rule: String) throws {
        let path = try box.file("Setup.command", "#!/bin/sh\n")
        mark(path)
        try changeRules(["+a", "everyone deny \(rule)", path])
        #expect(throws: POSIXError(.EACCES)) { try DownloadMark.properties(of: URL(fileURLWithPath: path)) }
    }

    @Test(arguments: hidingRules, [(false, true), (true, true), (true, false)])
    func aHiddenMarkIsKeptOrNothingHappens(rule: String, how: (move: Bool, acrossDisks: Bool)) throws {
        let destination = try box.folder("Destination")
        let image = try box.file("Source/Setup.dmg", "image")
        mark(image)
        try changeRules(["+a", "everyone deny \(rule)", image])
        let transfer = Result {
            try FileTransfer.run([image], to: destination, move: how.move, homeDirectory: box.path("Home"),
                                 treatsDisksAsDifferent: how.acrossDisks, control: OperationControl(), progress: { _ in })
        }
        let copy = box.path("Destination/Setup.dmg")
        switch transfer {
        case .success:
            try changeRules(["-N", copy])
            #expect(try isUnchecked(copy))
        case .failure:
            #expect(box.names("Destination").isEmpty)
            #expect(box.exists("Source/Setup.dmg"))
        }
    }
}
