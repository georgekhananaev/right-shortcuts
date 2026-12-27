import Foundation
@testable import RightShortcutsActions
import RightShortcutsCore
import Testing

@Suite("File operations")
struct FileOperationsTests {
    private let box: Sandbox
    private var home: String { box.path("Home") }

    init() throws {
        box = try Sandbox()
    }

    private func isHidden(_ path: String) -> Bool? {
        try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isHiddenKey]).isHidden
    }

    @Test func hidesAndShowsItems() throws {
        let file = try box.file("notes.txt")
        try FileOperations.setHidden(true, paths: [file], homeDirectory: home)
        #expect(isHidden(file) == true)
        try FileOperations.setHidden(false, paths: [file], homeDirectory: home)
        #expect(isHidden(file) == false)
    }

    @Test func refusesToHideProtectedFolders() throws {
        let downloads = try box.folder("Home/Downloads")
        #expect(throws: FileOperations.Failure.protected("Downloads")) {
            try FileOperations.setHidden(true, paths: [downloads], homeDirectory: home)
        }
        #expect(isHidden(downloads) == false)
    }

    @Test func makeExecutableAddsRunPermissionWhereReadingIsAllowed() throws {
        let script = try box.file("run.sh", permissions: 0o640)
        try FileOperations.makeExecutable([script])
        #expect(box.permissions("run.sh") == 0o750)
    }

    @Test func makeExecutableFollowsLinksToTheRealFile() throws {
        try box.file("real.sh", permissions: 0o644)
        try FileManager.default.createSymbolicLink(atPath: box.path("link.sh"), withDestinationPath: box.path("real.sh"))
        try FileOperations.makeExecutable([box.path("link.sh")])
        #expect(box.permissions("real.sh") == 0o755)
    }

    @Test func deletesFilesAndFolders() throws {
        let file = try box.file("notes.txt")
        let folder = try box.folder("Project")
        try box.file("Project/a.txt")
        try FileOperations.deletePermanently(FileOperations.itemsToDelete([file, folder]), homeDirectory: home)
        #expect(box.names().isEmpty)
    }

    @Test func refusesToDeleteProtectedFoldersAndDeletesNothingElse() throws {
        let file = try box.file("notes.txt")
        let desktop = try box.folder("Home/Desktop")
        #expect(throws: FileOperations.Failure.protected("Desktop")) {
            try FileOperations.deletePermanently(FileOperations.itemsToDelete([file, desktop]), homeDirectory: home)
        }
        #expect(box.exists("notes.txt"))
    }

    @Test func protectedFoldersAreRecognisedByAnyPathThatLeadsToThem() throws {
        let documents = try box.folder("Home/Documents")
        // The same folder as the system also names it, and reached through a linked parent folder.
        let real = try #require(try URL(fileURLWithPath: documents).resourceValues(forKeys: [.canonicalPathKey]).canonicalPath)
        let dataVolumeForm = "/System/Volumes/Data" + real
        try #require(FileManager.default.fileExists(atPath: dataVolumeForm))
        try FileManager.default.createSymbolicLink(atPath: box.path("HomeLink"), withDestinationPath: home)
        try FileManager.default.createSymbolicLink(atPath: box.path("shortcut"), withDestinationPath: documents)

        for path in [dataVolumeForm, box.path("HomeLink/Documents"), documents + "/"] {
            #expect(throws: FileOperations.Failure.protected("Documents"), "\(path)") {
                try FileOperations.ensureUnprotected([path], homeDirectory: home)
            }
        }
        // A link to a protected folder is only a link; removing it leaves the folder alone.
        #expect(throws: Never.self) {
            try FileOperations.ensureUnprotected([box.path("shortcut")], homeDirectory: home)
        }
        #expect(throws: Never.self) {
            try FileOperations.ensureUnprotected([try box.file("Home/Documents/report.txt")], homeDirectory: home)
        }
    }

    @Test func nothingIsDeletedWhenSomethingInsideIsLocked() throws {
        let folder = try box.folder("Project")
        try box.file("Project/a.txt")
        try box.file("Project/Deep/locked.txt")
        box.setLocked(true, box.path("Project/Deep/locked.txt"))
        let plain = try box.file("notes.txt")

        #expect(throws: FileOperations.Failure.locked("locked.txt")) {
            try FileOperations.deletePermanently(FileOperations.itemsToDelete([plain, folder]), homeDirectory: home)
        }
        #expect(box.exists("notes.txt"))
        #expect(box.exists("Project/a.txt"))
    }

    // MARK: - Items that changed while the question was open

    private func delete(_ items: [ItemIdentity], control: OperationControl = OperationControl()) throws {
        try FileOperations.deletePermanently(items, homeDirectory: home, control: control)
    }

    @Test func aFileThatTookTheOldOnesPlaceIsNotDeleted() throws {
        let first = try box.file("first.txt")
        let report = try box.file("report.pdf", "old")
        let items = try FileOperations.itemsToDelete([first, report])
        // How most programs save: write a new file, then put it in the old one's place.
        try FileManager.default.moveItem(atPath: box.file("new.pdf", "new"), toPath: box.path("moved.pdf"))
        try FileManager.default.removeItem(atPath: report)
        try FileManager.default.moveItem(atPath: box.path("moved.pdf"), toPath: report)

        #expect(throws: FileOperations.Failure.replaced("report.pdf")) { try delete(items) }
        #expect(box.text("report.pdf") == "new")
        #expect(box.exists("first.txt"), "nothing at all is deleted")
    }

    @Test func aLinkSwappedInForAFolderIsNotDeleted() throws {
        let folder = try box.folder("Project")
        let precious = try box.file("Precious/a.txt")
        let items = try FileOperations.itemsToDelete([folder])
        try FileManager.default.removeItem(atPath: folder)
        try FileManager.default.createSymbolicLink(atPath: folder, withDestinationPath: box.path("Precious"))
        #expect(throws: FileOperations.Failure.replaced("Project")) { try delete(items) }
        #expect(FileManager.default.fileExists(atPath: precious))
    }

    @Test func anItemThatIsGoneStopsTheDeletion() throws {
        let kept = try box.file("kept.txt")
        let gone = try box.file("gone.txt")
        let items = try FileOperations.itemsToDelete([kept, gone])
        try FileManager.default.removeItem(atPath: gone)
        #expect(throws: FileOperations.Failure.replaced("gone.txt")) { try delete(items) }
        #expect(box.exists("kept.txt"))
        #expect(throws: FileOperations.Failure.replaced("gone.txt")) { try FileOperations.itemsToDelete([gone]) }
    }

    @Test func aFileChangedInPlaceIsStillTheSameItem() throws {
        let file = try box.file("notes.txt")
        let items = try FileOperations.itemsToDelete([file])
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: file))
        try handle.write(contentsOf: Data("longer than before".utf8))
        try handle.close()
        try delete(items)
        #expect(!box.exists("notes.txt"))
    }

    @Test func anItemInsideASelectedFolderIsDeletedWithIt() throws {
        let folder = try box.folder("Project")
        let inner = try box.file("Project/a.txt")
        try delete(FileOperations.itemsToDelete([folder, inner]))
        #expect(box.names().isEmpty)
    }

    @Test func cancelledDeletionStopsBeforeTheNextItem() throws {
        let file = try box.file("notes.txt")
        let control = OperationControl()
        control.cancel()
        #expect(throws: CancellationError.self) {
            try FileOperations.deletePermanently(FileOperations.itemsToDelete([file]), homeDirectory: home, control: control)
        }
        #expect(box.exists("notes.txt"))
    }

    @Test func readsTextFilesJoinedByBlankLines() throws {
        let first = try box.file("a.txt", "one")
        let second = try box.file("b.txt", "two")
        #expect(try FileOperations.readText([first, second]) == "one\n\ntwo")
    }

    @Test func refusesBinaryAndOversizedFiles() throws {
        let binary = try box.file("image.bin", data: Data([0x89, 0x50, 0x00, 0x01]))
        #expect(throws: FileOperations.Failure.notText("image.bin")) { try FileOperations.readText([binary]) }
        let large = try box.file("large.txt", String(repeating: "a", count: 200))
        #expect(throws: FileOperations.Failure.tooLarge("large.txt")) { try FileOperations.readText([large], limit: 100) }
    }

    @Test func packagesCountAsFiles() throws {
        #expect(FileOperations.isFolder(try box.folder("Project")))
        #expect(!FileOperations.isFolder(try box.folder("Tool.app")))
        #expect(!FileOperations.isFolder(try box.file("notes.txt")))
        #expect(!FileOperations.isFolder(box.path("missing")))
    }

    @Test func ordinaryFoldersAreNotCloudSynced() throws {
        #expect(!CloudFolders.isSynced(try box.folder("Project")))
        #expect(!CloudFolders.isSynced(box.path("missing")))
    }
}

@Suite("Templates")
struct TemplateWriterTests {
    private let box: Sandbox

    init() throws {
        box = try Sandbox()
    }

    private func template(_ source: FileTemplate.Source, executable: Bool = false) -> FileTemplate {
        FileTemplate(id: "test", name: "Test", fileExtension: "txt", source: source, makesExecutable: executable)
    }

    @Test func writesTextTemplates() throws {
        let destination = box.root.appendingPathComponent("Untitled.txt")
        try TemplateWriter.write(template(.text(content: "hello")), to: destination, bundledTemplates: nil)
        #expect(box.text("Untitled.txt") == "hello")
    }

    @Test func neverOverwritesAnExistingFile() throws {
        try box.file("Untitled.txt", "mine")
        let destination = box.root.appendingPathComponent("Untitled.txt")
        #expect(throws: (any Error).self) {
            try TemplateWriter.write(template(.text(content: "new")), to: destination, bundledTemplates: nil)
        }
        #expect(box.text("Untitled.txt") == "mine")
    }

    @Test func scriptsCanRunStraightAway() throws {
        let destination = box.root.appendingPathComponent("run.sh")
        try TemplateWriter.write(template(.text(content: "#!/bin/sh\n"), executable: true), to: destination,
                                 bundledTemplates: nil)
        #expect(box.permissions("run.sh") == 0o755)
    }

    @Test func aDraftCopiesNothingUntilItIsStored() throws {
        let source = URL(fileURLWithPath: try box.file("Invoice.pages", "pages-bytes"))
        let library = box.root.appendingPathComponent("Templates", isDirectory: true)
        var draft = TemplateWriter.draft(from: source)
        #expect(!box.exists("Templates"))

        draft.name = "My invoice"
        let stored = try TemplateWriter.store(draft, in: library)
        #expect(stored.name == "My invoice")
        #expect(stored.id == draft.id)
        #expect(box.names("Templates") == [draft.id + ".pages"])
        #expect(box.text("Invoice.pages") == "pages-bytes", "the picked file stays")
    }

    @Test(arguments: [("US", "letter"), ("CA", "letter"), ("PH", "letter"), ("DE", "a4"), ("JP", "a4"), ("GB", "a4"), (nil, "a4")])
    func wordDocumentsUseThePaperOfTheRegion(region: String?, paper: String) throws {
        try box.file("Bundle/Blank.docx", "letter")
        try box.file("Bundle/Blank-A4.docx", "a4")
        try box.file("Bundle/Blank.xlsx", "sheet")
        let bundle = box.root.appendingPathComponent("Bundle"), region = region.map { Locale.Region($0) }
        try TemplateWriter.write(template(.bundled(resource: "Blank.docx")), to: box.root.appendingPathComponent("New.docx"),
                                 bundledTemplates: bundle, region: region)
        #expect(box.text("New.docx") == paper)
        try TemplateWriter.write(template(.bundled(resource: "Blank.xlsx")), to: box.root.appendingPathComponent("New.xlsx"),
                                 bundledTemplates: bundle, region: region)
        #expect(box.text("New.xlsx") == "sheet")
    }

    @Test func tellsWhenABundledTemplateIsMissing() throws {
        let bundle = URL(fileURLWithPath: try box.folder("Bundle"))
        #expect(throws: TemplateWriter.Failure.missingResource("Gone.docx")) {
            try TemplateWriter.write(template(.bundled(resource: "Gone.docx")),
                                     to: box.root.appendingPathComponent("x.docx"), bundledTemplates: bundle)
        }
    }

    private static let downloadAddress = "com.apple.metadata:kMDItemWhereFroms"
    private static let encodingNote = "com.apple.TextEncoding"

    private func hasAttribute(_ name: String, _ path: String) -> Bool {
        getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW) >= 0
    }

    /// Years old, locked, read-only, tagged and with the address it was downloaded from.
    private func makeWornTemplate(_ relative: String) throws -> String {
        let path = try box.file(relative, "contents")
        for name in [Self.downloadAddress, "com.apple.metadata:_kMDItemUserTags", "com.apple.lastuseddate#PS", Self.encodingNote] {
            try #require(setxattr(path, name, "x", 1, 0, 0) == 0)
        }
        let old = Date(timeIntervalSince1970: 1_550_000_000)
        try FileManager.default.setAttributes([.creationDate: old, .modificationDate: old, .posixPermissions: 0o444], ofItemAtPath: path)
        box.setLocked(true, path)
        return path
    }

    @Test(arguments: [false, true])
    func aFileFromAWornTemplateIsLikeNew(_ isExecutable: Bool) throws {
        let start = Date().addingTimeInterval(-2)
        let source = FileTemplate.Source.file(path: try makeWornTemplate("Old.txt"))
        let new = box.root.appendingPathComponent("New.txt")
        try TemplateWriter.write(template(source, executable: isExecutable), to: new, bundledTemplates: nil)

        let attributes = try FileManager.default.attributesOfItem(atPath: new.path)
        #expect(try #require(attributes[.creationDate] as? Date) > start)
        #expect(try #require(attributes[.modificationDate] as? Date) > start)
        #expect(!box.isLocked("New.txt"))
        #expect(box.permissions("New.txt") == (isExecutable ? 0o755 : 0o644))
        #expect(!hasAttribute(Self.downloadAddress, new.path))
        #expect(!hasAttribute("com.apple.metadata:_kMDItemUserTags", new.path))
        #expect(!hasAttribute("com.apple.lastuseddate#PS", new.path))
        #expect(hasAttribute(Self.encodingNote, new.path), "says how to read the text")
        #expect(box.text("New.txt") == "contents")
        #expect(box.isLocked("Old.txt"), "the template itself stays as it is")
        #expect(hasAttribute(Self.downloadAddress, box.path("Old.txt")))
    }

    @Test func aLockedTemplateNeverReplacesAFileAndCanBeRemoved() throws {
        let source = URL(fileURLWithPath: try makeWornTemplate("Old.txt"))
        let library = box.root.appendingPathComponent("Templates", isDirectory: true)
        let imported = try TemplateWriter.store(TemplateWriter.draft(from: source), in: library)
        guard case .file(let stored) = imported.source else {
            Issue.record("Expected a stored file")
            return
        }
        #expect(!box.isLocked("Templates/" + (stored as NSString).lastPathComponent))

        let existing = try box.file("Mine.txt", "mine")
        #expect(throws: (any Error).self) {
            try TemplateWriter.write(imported, to: URL(fileURLWithPath: existing), bundledTemplates: nil)
        }
        #expect(box.text("Mine.txt") == "mine")

        // Copies stored by earlier versions kept the lock.
        box.setLocked(true, stored)
        TemplateWriter.removeStoredFile(of: imported, in: library)
        #expect(!FileManager.default.fileExists(atPath: stored))
    }

    @Test func importsAFileAsATemplateAndRemovesItAgain() throws {
        let source = URL(fileURLWithPath: try box.file("Invoice Draft.pages", "pages-bytes"))
        let library = box.root.appendingPathComponent("Templates", isDirectory: true)

        let imported = try TemplateWriter.store(TemplateWriter.draft(from: source), in: library)
        #expect(imported.name == "Invoice Draft")
        #expect(imported.id != TemplateWriter.draft(from: source).id, "every draft is a template of its own")
        #expect(imported.fileExtension == "pages")
        guard case .file(let stored) = imported.source else {
            Issue.record("Expected a stored file")
            return
        }
        #expect(stored.hasPrefix(library.path + "/"))
        #expect(try String(contentsOfFile: stored, encoding: .utf8) == "pages-bytes")

        let destination = box.root.appendingPathComponent("New.pages")
        try TemplateWriter.write(imported, to: destination, bundledTemplates: nil)
        #expect(box.text("New.pages") == "pages-bytes")

        TemplateWriter.removeStoredFile(of: imported, in: library)
        #expect(!FileManager.default.fileExists(atPath: stored))
    }

    @Test func removingNeverTouchesFilesOutsideTheLibrary() throws {
        let outside = try box.file("precious.txt")
        let library = box.root.appendingPathComponent("Templates", isDirectory: true)
        TemplateWriter.removeStoredFile(of: template(.file(path: outside)), in: library)
        TemplateWriter.removeStoredFile(of: template(.file(path: library.path)), in: library)
        #expect(box.exists("precious.txt"))
    }
}
