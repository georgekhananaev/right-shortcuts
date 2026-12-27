import Darwin
import Foundation
import RightShortcutsCore

/// How far a copy or move has come.
public struct TransferProgress: Equatable, Sendable {
    public var completedBytes: Int64
    public var totalBytes: Int64

    /// Between 0 and 1, or nil when there is nothing to measure, such as a move on the same disk.
    public var fraction: Double? {
        totalBytes > 0 ? min(1, Double(completedBytes) / Double(totalBytes)) : nil
    }
}

/// What a copy or move did.
public struct TransferResult: Equatable, Sendable {
    /// How many items were copied or moved.
    public var count: Int
    /// The names of moved items whose original stayed, because it changed while it was copied.
    public var keptOriginals: [String] = []
}

/// Thrown instead of the plain error when some originals had already been kept by then,
/// because the user has to hear about those as well.
public struct StoppedTransfer: Error {
    public let reason: any Error
    public let keptOriginals: [String]
}

/// Copies and moves items with progress and the option to stop part-way.
public enum FileTransfer {
    /// The items a transfer works on: a selected item inside a folder that is also selected goes
    /// with that folder, and moving an item to the folder it is already in changes nothing.
    public static func handledPaths(_ paths: [String], to folder: String, move: Bool) -> [String] {
        let destination = URL(fileURLWithPath: folder, isDirectory: true).standardizedFileURL
        return ExtraDataFile.withoutThem(PathMatching.withoutNested(paths.filter { path in
            !(move && URL(fileURLWithPath: path).deletingLastPathComponent().standardizedFileURL == destination)
        }))
    }

    /// Copies or moves items into `folder`. Never overwrites: clashing names get a number.
    /// An item that fails or is cancelled part-way is removed again, so nothing half-copied stays behind.
    /// Items already finished stay where they are.
    @discardableResult
    public static func run(
        _ paths: [String],
        to folder: String,
        move: Bool,
        homeDirectory: String = UserHome.path,
        control: OperationControl = OperationControl(),
        progress: @escaping (TransferProgress) -> Void = { _ in }
    ) throws -> TransferResult {
        try run(paths, to: folder, move: move, homeDirectory: homeDirectory, treatsDisksAsDifferent: false,
                control: control, progress: progress)
    }

    /// - Parameter treatsDisksAsDifferent: Copies byte by byte and then deletes, as between two disks,
    ///   even on one disk. Lets the tests watch such a move.
    static func run(
        _ paths: [String],
        to folder: String,
        move: Bool,
        homeDirectory: String,
        treatsDisksAsDifferent: Bool,
        control: OperationControl,
        progress: @escaping (TransferProgress) -> Void
    ) throws -> TransferResult {
        let destination = URL(fileURLWithPath: folder, isDirectory: true)
        // Check everything first so a problem never leaves a move half done.
        if move { try FileOperations.ensureUnprotected(paths, homeDirectory: homeDirectory) }
        if let nested = paths.first(where: { PathMatching.isPath(folder, inside: $0) }) {
            throw FileOperations.Failure.intoItself((nested as NSString).lastPathComponent)
        }
        try control.checkCancelled()

        let steps = try handledPaths(paths, to: folder, move: move).map { path in
            let source = URL(fileURLWithPath: path)
            let renames = move && !treatsDisksAsDifferent && isSameVolume(source, destination)
            if renames {
                // A locked item can't be renamed.
                if FileOperations.isLocked(source) { throw FileOperations.Failure.locked(source.lastPathComponent) }
            } else if move {
                // Moving to another disk copies, then deletes the original, which would stop at an item
                // that is locked or that a rule protects.
                try FileOperations.ensureNothingLocked([source.path], control: control)
                try FileOperations.ensureNoRuleForbidsDeleting(source, control: control)
            }
            return Step(source: source, renames: renames, bytes: renames ? 0 : try byteCount(of: source, control: control))
        }

        var result = TransferResult(count: steps.count)
        do {
            try perform(steps, in: destination, move: move, clones: !treatsDisksAsDifferent, control: control,
                        progress: progress) { result.keptOriginals.append($0) }
        } catch where !result.keptOriginals.isEmpty {
            throw StoppedTransfer(reason: error, keptOriginals: result.keptOriginals)
        }
        return result
    }

    private static func perform(
        _ steps: [Step],
        in destination: URL,
        move: Bool,
        clones: Bool,
        control: OperationControl,
        progress: @escaping (TransferProgress) -> Void,
        keptOriginal: (String) -> Void
    ) throws {
        let total = steps.reduce(0) { $0 + $1.bytes }
        var done: Int64 = 0
        for step in steps {
            try control.checkCancelled()
            let name = step.source.lastPathComponent
            // Packages keep their extension: "App 2.app", not "App.app 2".
            let isFolder = FileOperations.isFolder(step.source.path)
            if step.renames {
                try place(step.source, in: destination, named: name, isFolder: isFolder)
            } else {
                // Copied under a hidden temporary name first. A half-copied item never shows up as
                // the real thing, and cleaning up can only ever remove what this copy created.
                let staging = destination.appendingPathComponent(".\(UUID().uuidString).partial", isDirectory: isFolder)
                let base = done
                let original = move ? CopiedOriginal(step.source) : nil
                do {
                    let extraData = CopyObserver.ExtraData(from: step.source, to: destination)
                    let observer = CopyObserver(step.source, control: control, original: original, extraData: extraData) { bytes in
                        progress(TransferProgress(completedBytes: min(total, base + bytes), totalBytes: total))
                    }
                    try copy(step.source, to: staging, control: control, observer: observer, clones: clones)
                    try placeCopy(staging, in: destination, named: name, isFolder: isFolder)
                } catch {
                    discard(staging)
                    throw error
                }
                if let original {
                    if let code = WrittenData.settle(destination.path) {
                        throw FileOperations.Failure.couldNotMove(name: name, reason: FileOperations.reason(for: code))
                    }
                    if try !original.remove() { keptOriginal(name) }
                }
                done += step.bytes
                progress(TransferProgress(completedBytes: done, totalBytes: total))
            }
        }
    }

    /// Gives a finished copy its real name. A copy of a locked item is locked too and can't be
    /// renamed, so the lock comes off for the rename and goes back on afterwards. A rule against
    /// deleting would stop the rename as well, and stays off.
    private static func placeCopy(_ staging: URL, in folder: URL, named name: String, isFolder: Bool) throws {
        let isLocked = FileOperations.isLocked(staging)
        if isLocked { setLocked(false, staging) }
        DeletionRules.lift(from: staging.path)
        let placed = try place(staging, in: folder, named: name, isFolder: isFolder)
        if isLocked { setLocked(true, placed) }
    }

    /// Renames `item` to the first free "name", "name 2", … in `folder`. The rename itself refuses
    /// to replace anything, so a name another app takes at the last moment is skipped, not overwritten.
    @discardableResult
    private static func place(_ item: URL, in folder: URL, named name: String, isFolder: Bool) throws -> URL {
        guard !DownloadMark.isHidden(at: item.path) else {
            throw FileOperations.Failure.couldNotMove(name: name, reason: FileOperations.reason(for: EACCES))
        }
        let downloadMark = DownloadMark.properties(of: item)
        let target = try rename(item, in: folder, named: name, isFolder: isFolder)
        if let downloadMark { DownloadMark.restore(downloadMark, on: target) }
        return target
    }

    private static func rename(_ item: URL, in folder: URL, named name: String, isFolder: Bool) throws -> URL {
        var attempt = 1
        while true {
            let candidate = FileNaming.candidateName(name, isDirectory: isFolder, attempt: attempt)
            let target = folder.appendingPathComponent(candidate, isDirectory: isFolder)
            attempt += 1
            if renamex_np(item.path, target.path, UInt32(RENAME_EXCL)) == 0 { return target }
            switch errno {
            case EEXIST:
                continue
            case ENOTSUP:
                // This disk can't rename exclusively. FileManager still refuses to replace an existing item.
                if FileNaming.itemExists(target) { continue }
                try FileManager.default.moveItem(at: item, to: target)
                return target
            case let code:
                throw FileOperations.Failure.couldNotMove(name: name, reason: FileOperations.reason(for: code))
            }
        }
    }

    /// Removes a copy this transfer made and gave up on. Locked and read-only parts would
    /// stop a plain delete, so they are opened up first.
    private static func discard(_ staging: URL) {
        guard FileNaming.itemExists(staging) else { return }
        func open(_ item: URL) {
            unlock(item.path)
            DeletionRules.clear(item.path)
        }
        open(staging)
        let enumerator = FileManager.default.enumerator(at: staging, includingPropertiesForKeys: nil)
        while let item = enumerator?.nextObject() as? URL { open(item) }
        do {
            try FileManager.default.removeItem(at: staging)
        } catch {
            Log.app.error("Couldn’t remove an unfinished copy at \(staging.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Clears every flag on an item and lets its owner change and delete it.
    fileprivate static func unlock(_ path: String) {
        lchflags(path, 0)
        DeletionRules.lift(from: path)
        var info = stat()
        if lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR { chmod(path, info.st_mode | S_IRWXU) }
    }

    private static func setLocked(_ locked: Bool, _ url: URL) {
        var url = url
        var values = URLResourceValues()
        values.isUserImmutable = locked
        try? url.setResourceValues(values)
    }

    private struct Step {
        let source: URL
        /// A move within one disk only renames; nothing is copied.
        let renames: Bool
        let bytes: Int64
    }

    private static func isSameVolume(_ first: URL, _ second: URL) -> Bool {
        guard let one = try? first.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier,
              let other = try? second.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier else { return false }
        return one.isEqual(other)
    }

    /// The size of a file, or of every file inside a folder.
    private static func byteCount(of url: URL, control: OperationControl) throws -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey]
        let values = try url.resourceValues(forKeys: keys)
        guard values.isDirectory == true else { return Int64(values.fileSize ?? 0) }

        var total: Int64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys))
        while let item = enumerator?.nextObject() as? URL {
            try control.checkCancelled()
            let itemValues = try? item.resourceValues(forKeys: keys)
            if itemValues?.isRegularFile == true { total += Int64(itemValues?.fileSize ?? 0) }
        }
        return total
    }

    /// Copies one item with `copyfile`, which clones instantly where the disk allows it,
    /// reports bytes as it goes and can be stopped between chunks. The caller removes what
    /// a failed copy left at `target`.
    private static func copy(
        _ source: URL,
        to target: URL,
        control: OperationControl,
        observer: CopyObserver,
        clones: Bool
    ) throws {
        guard let state = copyfile_state_alloc() else { throw POSIXError(.ENOMEM) }
        defer { copyfile_state_free(state) }

        let callback: copyfile_callback_t = { what, stage, state, sourcePath, targetPath, context in
            guard let context else { return COPYFILE_CONTINUE }
            return Unmanaged<CopyObserver>.fromOpaque(context).takeUnretainedValue()
                .handle(what: what, stage: stage, state: state, sourcePath: sourcePath, targetPath: targetPath)
        }
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), unsafeBitCast(callback, to: UnsafeRawPointer.self))
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), Unmanaged.passUnretained(observer).toOpaque())

        // Links are copied as links, like Finder does, never followed.
        var flags = copyfile_flags_t(COPYFILE_ALL | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW)
        if clones { flags |= copyfile_flags_t(COPYFILE_CLONE) }
        let status = withExtendedLifetime(observer) { copyfile(source.path, target.path, state, flags) }
        guard status != 0 else { return try observer.addExtraData() }

        let code = observer.failure?.code ?? errno
        try control.checkCancelled()
        throw FileOperations.Failure.couldNotCopy(
            name: observer.failure?.name ?? source.lastPathComponent,
            reason: FileOperations.reason(for: code)
        )
    }
}

/// Which problems with a file's extra attributes, such as tags, stop a copy.
enum ExtraAttributes {
    /// A full or broken disk always does: skipping the attribute would cut it off without a word.
    /// So does anything that goes wrong with the resource fork during a move, because old fonts and
    /// some older Mac files keep nearly everything there and the original is deleted afterwards.
    /// Other attributes the disk can't store are not worth failing for.
    static func problemStopsTheCopy(code: Int32, attribute: String?, isMove: Bool) -> Bool {
        [ENOSPC, EDQUOT, EIO].contains(code) || (isMove && attribute == XATTR_RESOURCEFORK_NAME)
    }
}

/// Receives `copyfile`'s callbacks for one item.
private final class CopyObserver {
    private let source: String
    private let control: OperationControl
    /// Set for a move: the original that is deleted once its copy is complete.
    private let original: CopiedOriginal?
    private let extraData: ExtraData
    /// "._" files that were ordinary files where they came from, each with the copy it belongs to.
    private var looseExtraData: [(file: String, copy: String)] = []
    private let report: (Int64) -> Void
    private var finishedBytes: Int64 = 0
    private var reportedBytes: Int64 = 0
    private(set) var failure: (name: String, code: Int32)?

    /// Reporting every chunk would flood the interface; this is often enough for a smooth bar.
    private static let reportStep: Int64 = 1_048_576

    /// Which of the two disks keep extra data in "._" files.
    struct ExtraData {
        let isInFilesAtSource: Bool
        let isInFilesAtTarget: Bool

        init(from source: URL, to target: URL) {
            isInFilesAtSource = ExtraDataFile.isUsed(on: source)
            isInFilesAtTarget = ExtraDataFile.isUsed(on: target)
        }
    }

    init(
        _ source: URL,
        control: OperationControl,
        original: CopiedOriginal?,
        extraData: ExtraData,
        report: @escaping (Int64) -> Void
    ) {
        self.source = source.path
        self.control = control
        self.original = original
        self.extraData = extraData
        self.report = report
    }

    func handle(
        what: Int32,
        stage: Int32,
        state: copyfile_state_t?,
        sourcePath: UnsafePointer<CChar>?,
        targetPath: UnsafePointer<CChar>?
    ) -> Int32 {
        // Read before anything else can change it.
        let code = errno
        if control.isCancelled { return COPYFILE_QUIT }
        // The copy may be on a disk without access rules, so only the original tells.
        if stage == COPYFILE_START, [COPYFILE_RECURSE_DIR, COPYFILE_RECURSE_FILE].contains(what), let sourcePath,
           DownloadMark.isHidden(at: String(cString: sourcePath)) {
            return stop(at: sourcePath, code: EACCES)
        }
        switch (what, stage) {
        case (COPYFILE_RECURSE_DIR, COPYFILE_START):
            if let sourcePath { original?.noteFolder(String(cString: sourcePath)) }
        case (COPYFILE_RECURSE_FILE, COPYFILE_START):
            guard let sourcePath, let targetPath else { break }
            return start(String(cString: sourcePath), to: String(cString: targetPath))
        case (COPYFILE_RECURSE_DIR, COPYFILE_FINISH):
            // The new folder already has its final permissions and lock, before anything is in it.
            // Open it up so a read-only or locked folder can be filled; copyfile restores both at the end.
            if let targetPath { FileTransfer.unlock(String(cString: targetPath)) }
        case (COPYFILE_COPY_DATA, COPYFILE_PROGRESS):
            var copied: off_t = 0
            copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied)
            announce(finishedBytes + Int64(copied))
        case (COPYFILE_RECURSE_FILE, COPYFILE_FINISH):
            var info = stat()
            if let sourcePath, lstat(sourcePath, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG {
                finishedBytes += Int64(info.st_size)
                if original != nil, let targetPath, let code = flush(String(cString: targetPath)) {
                    return stop(at: sourcePath, code: code)
                }
            }
            announce(finishedBytes)
        case (COPYFILE_COPY_XATTR, COPYFILE_ERR):
            let attribute = Self.currentAttribute(state)
            guard ExtraAttributes.problemStopsTheCopy(code: code, attribute: attribute, isMove: original != nil) else {
                Log.app.info("Left out the attribute \(attribute ?? "?", privacy: .public) (error \(code))")
                return COPYFILE_SKIP
            }
            return stop(at: sourcePath, code: code)
        case (_, COPYFILE_ERR):
            return stop(at: sourcePath, code: code)
        default:
            break
        }
        return COPYFILE_CONTINUE
    }

    /// The original is deleted once the copy is complete, so the copy has to be on the disk by then.
    private func flush(_ target: String) -> Int32? {
        WrittenData.flush(target) ?? (extraData.isInFilesAtTarget ? WrittenData.flush(ExtraDataFile.path(for: target)) : nil)
    }

    /// Notes a file before it is copied. A "._" file is left out where a disk gives it a meaning:
    /// its data comes along with the item it belongs to. Picked by itself, it is a file like any other.
    private func start(_ source: String, to target: String) -> Int32 {
        guard source != self.source, extraData.isInFilesAtSource || extraData.isInFilesAtTarget,
              let owner = ExtraDataFile.owner(of: source) else {
            original?.noteFile(source)
            return COPYFILE_CONTINUE
        }
        original?.noteExtraDataFile(source)
        if !extraData.isInFilesAtSource {
            let folder = (target as NSString).deletingLastPathComponent as NSString
            looseExtraData.append((source, folder.appendingPathComponent((owner as NSString).lastPathComponent)))
        }
        return COPYFILE_SKIP
    }

    /// Puts the data of loose "._" files where the new disk looks for it, once everything is copied.
    func addExtraData() throws {
        for (file, copy) in looseExtraData {
            do {
                try ExtraDataFile.add(file, to: copy, isMove: original != nil)
            } catch {
                let code = (error as? POSIXError)?.code.rawValue ?? EIO
                throw FileOperations.Failure.couldNotCopy(name: (copy as NSString).lastPathComponent,
                                                          reason: FileOperations.reason(for: code))
            }
        }
    }

    /// Once a callback stops the copy, `copyfile` reports "canceled" for the folders around the
    /// item as well. Only the first report names the real reason.
    private func stop(at path: UnsafePointer<CChar>?, code: Int32) -> Int32 {
        if failure == nil {
            failure = (path.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? "", code)
        }
        return COPYFILE_QUIT
    }

    /// The name of the attribute `copyfile` is working on.
    private static func currentAttribute(_ state: copyfile_state_t?) -> String? {
        var name: UnsafePointer<CChar>?
        guard let state, copyfile_state_get(state, UInt32(COPYFILE_STATE_XATTRNAME), &name) == 0 else { return nil }
        return name.map { String(cString: $0) }
    }

    private func announce(_ bytes: Int64) {
        guard bytes - reportedBytes >= Self.reportStep else { return }
        reportedBytes = bytes
        report(bytes)
    }
}
