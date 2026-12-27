import AppKit
import RightShortcutsActions
import RightShortcutsCore

/// Carries out the clicks the Finder extension forwards, in the order they arrive.
@MainActor
final class ActionRunner {
    struct ActionError: LocalizedError {
        let errorDescription: String?

        init(_ message: String) {
            errorDescription = message
        }
    }

    private let model: AppModel
    private let access: AccessController
    private var queue: [ActionRequest] = []
    private var isRunning = false

    #if DIRECT_DOWNLOAD
    /// Runs custom commands. Set once at launch.
    var commandHelper: CommandHelperController?
    #endif

    init(model: AppModel, access: AccessController) {
        self.model = model
        self.access = access
    }

    /// Picks up every waiting request from the shared inbox.
    func drainInbox() {
        queue.append(contentsOf: ActionInbox.drain())
        // While a picker is open the clicks behind it wait their turn.
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        while !queue.isEmpty {
            perform(queue.removeFirst())
        }
    }

    private func perform(_ request: ActionRequest) {
        guard let item = model.config.items.first(where: { $0.id == request.target.itemID }) else {
            fail(String(localized: "That menu item was removed. Right-click again to see the current menu."))
            return
        }
        Log.app.info("Running “\(item.title, privacy: .public)” on \(request.operandPaths.count) item(s)")
        do {
            // Said before any question: allowing a folder wouldn't help with these.
            if let action = item.builtinAction, action.refusesProtectedItems {
                try FileOperations.ensureUnprotected(request.operands(for: action))
            }
            // The sandbox only lets the app touch folders the user allowed; ask before the first use.
            try access.ensureAccess(to: model.config.pathsNeedingAccess(for: request, isDirectory: FileOperations.isFolder))
            switch item.kind {
            case .builtin(let action):
                try run(action, option: request.target.option, request: request)
            case .openWith(let app):
                open(request, with: app)
            #if DIRECT_DOWNLOAD
            case .command(let command):
                try run(command, title: item.title, request: request)
            #else
            case .command:
                // This edition can't run commands. AppModel takes them out of the menu when it loads.
                break
            #endif
            case .separator:
                break
            }
        } catch {
            report(error)
        }
    }

    // MARK: - Built-in actions

    private func run(_ action: BuiltinAction, option: String?, request: ActionRequest) throws {
        let paths = request.operands(for: action)
        guard !paths.isEmpty || action == .newFile || action == .goTo else { return }
        switch action {
        case .newFile:
            guard let template = model.config.templates.first(where: { $0.id == option }),
                  let directory = workingDirectory(of: request) else { return }
            runBeside { try await self.createFile(from: template, in: directory) }

        case .copyPath:
            copy(.fullPath, paths, message: paths.count == 1
                ? String(localized: "Path copied") : String(localized: "\(paths.count) paths copied"))
        case .copyName:
            copy(.name, paths, message: paths.count == 1
                ? String(localized: "Name copied") : String(localized: "\(paths.count) names copied"))
        case .copyPathAs:
            let format = option.flatMap(CopyFormat.init(rawValue:)) ?? .fullPath
            copy(format, paths, message: String(localized: "Copied: \(format.title)"))
        case .copyContents:
            setPasteboard(try FileOperations.readText(paths))
            confirm(paths.count == 1
                ? String(localized: "Contents copied") : String(localized: "Contents of \(paths.count) files copied"),
                symbol: "doc.on.clipboard.fill")

        case .copyTo, .moveTo:
            let isMove = action == .moveTo
            guard let folder = try destinationFolder(option: option, isMove: isMove, near: request.targetPath) else { return }
            transfer(paths, to: folder, move: isMove)
        case .goTo:
            guard let folder = quickFolder(option) else { return }
            guard NSWorkspace.shared.open(URL(fileURLWithPath: folder.path, isDirectory: true)) else {
                throw ActionError(String(localized: "“\(folder.name)” couldn’t be opened. It may have been moved or deleted."))
            }

        case .makeExecutable:
            try FileOperations.makeExecutable(paths)
            confirm(paths.count == 1
                ? String(localized: "“\(name(of: paths[0]))” can now run") : String(localized: "\(paths.count) files can now run"),
                symbol: "terminal.fill")
        case .hide:
            try FileOperations.setHidden(true, paths: paths)
            confirm(paths.count == 1
                ? String(localized: "“\(name(of: paths[0]))” is now hidden") : String(localized: "\(paths.count) items are now hidden"),
                symbol: "eye.slash.fill")
        case .unhide:
            try FileOperations.setHidden(false, paths: paths)
            confirm(paths.count == 1
                ? String(localized: "“\(name(of: paths[0]))” is visible again")
                : String(localized: "\(paths.count) items are visible again"),
                symbol: "eye.fill")

        case .airDrop:
            let urls = paths.map { URL(fileURLWithPath: $0) }
            guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
                throw ActionError(String(localized: "AirDrop isn’t available. Check that Wi-Fi and Bluetooth are on."))
            }
            NSApp.activate()
            service.perform(withItems: urls)

        case .deletePermanently:
            // Checked again now that links can be followed, and remembered before the question,
            // which can stay open for as long as the user likes.
            try FileOperations.ensureUnprotected(paths)
            let items = try FileOperations.itemsToDelete(paths)
            runBeside {
                guard await Prompts.confirmPermanentDeletion(of: items.map(\.path)) else { return }
                self.delete(items)
            }
        }
    }

    /// Work that waits, on a prompt, another app or a script, runs beside the queue,
    /// so an unanswered prompt or a slow script never holds up later clicks.
    func runBeside(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await work()
            } catch {
                report(error)
            }
        }
    }

    private func createFile(from template: FileTemplate, in directory: String) async throws {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        var destination = FileNaming.availableURL(in: folder, name: template.defaultFileName)
        if model.config.askForFileName {
            let chosen = await Prompts.fileName(for: template, in: folder, suggestedName: destination.lastPathComponent)
            guard let chosen else { return }
            destination = folder.appendingPathComponent(chosen)
        }
        try TemplateWriter.write(template, to: destination,
                                 bundledTemplates: Bundle.main.resourceURL?.appendingPathComponent("Templates"))
        // Finder doesn't always notice a new file in an open window by itself (seen on macOS 26, even
        // for files made in Terminal). Selecting it makes Finder show it, like its own New Folder does.
        NSWorkspace.shared.activateFileViewerSelecting([destination])
        if model.config.openCreatedFile {
            NSWorkspace.shared.open(destination)
        } else {
            confirm(String(localized: "Created “\(destination.lastPathComponent)”"), symbol: "doc.badge.plus")
        }
    }

    // MARK: - Long operations

    /// Copies and moves run beside the queue with a progress bar, so a large one never holds up other clicks.
    private func transfer(_ paths: [String], to folder: String, move: Bool) {
        let handled = FileTransfer.handledPaths(paths, to: folder, move: move)
        guard !handled.isEmpty else { return }
        let place = FinderName.of(folder)
        runInBackground(TransferPhrases.inProgress(handled, to: place, move: move)) { job in
            try FileTransfer.run(paths, to: folder, move: move, control: job.control) { progress in
                Task { @MainActor in job.update(progress) }
            }
        } finished: { [weak self] result in
            guard result.keptOriginals.isEmpty else {
                self?.warn(TransferPhrases.kept(result.keptOriginals))
                return
            }
            self?.confirm(TransferPhrases.finished(handled, to: place, move: move),
                          symbol: move ? "folder.fill" : "doc.on.doc.fill")
        }
    }

    private func delete(_ items: [ItemIdentity]) {
        let paths = items.map(\.path)
        runInBackground(TransferPhrases.deleting(paths)) { job in
            try FileOperations.deletePermanently(items, control: job.control)
        } finished: { [weak self] in
            self?.confirm(TransferPhrases.deleted(paths), symbol: "xmark.bin.fill")
        }
    }

    private func runInBackground<Outcome: Sendable>(
        _ title: String,
        work: @escaping @Sendable (OperationJob) throws -> Outcome,
        finished: @escaping (Outcome) -> Void
    ) {
        let job = ProgressCenter.shared.begin(title)
        runBeside {
            defer { ProgressCenter.shared.end(job) }
            finished(try await Task.detached(priority: .userInitiated) { try work(job) }.value)
        }
    }

    // MARK: - Open with an app

    /// Above this many items, "Open in …" asks first, so Select All by accident can't open dozens of windows.
    private static let itemsToOpenWithoutAsking = 5

    private func open(_ request: ActionRequest, with app: OpenWithApp) {
        let paths = request.pathsToOpen(with: app, isDirectory: FileOperations.isFolder)
        guard !paths.isEmpty else { return }
        runBeside {
            guard FileManager.default.fileExists(atPath: app.appPath) else {
                throw ActionError(String(localized: "\(app.appName) isn’t installed anymore. Pick it again in Right Shortcuts settings."))
            }
            if paths.count > Self.itemsToOpenWithoutAsking,
               !(await Prompts.confirmOpening(count: paths.count, in: app)) { return }
            _ = try await NSWorkspace.shared.open(
                paths.map { URL(fileURLWithPath: $0) },
                withApplicationAt: URL(fileURLWithPath: app.appPath),
                configuration: NSWorkspace.OpenConfiguration()
            )
        }
    }

    // MARK: - Helpers

    func workingDirectory(of request: ActionRequest) -> String? {
        request.workingDirectory(isDirectory: FileOperations.isFolder)
    }

    private func quickFolder(_ option: String?) -> QuickFolder? {
        model.config.quickFolders.first { $0.id.uuidString == option }
    }

    /// - Parameter start: Where the picker opens: the folder the click came from.
    private func destinationFolder(option: String?, isMove: Bool, near start: String?) throws -> String? {
        guard option == ActionTarget.chooseFolderOption else { return quickFolder(option)?.path }
        let panel = Panels.folderPicker(
            message: isMove ? String(localized: "Choose where to move the items.") : String(localized: "Choose where to copy the items."),
            prompt: isMove ? String(localized: "Move Here") : String(localized: "Copy Here"),
            startingAt: start.map { URL(fileURLWithPath: $0, isDirectory: true) },
            canCreateFolders: true
        )
        guard let folder = Panels.run(panel, forFinderClick: true)?.path else { return nil }
        try AccessPolicy.check(folder)
        return folder
    }

    private func copy(_ format: CopyFormat, _ paths: [String], message: String) {
        setPasteboard(format.string(for: paths, homeDirectory: UserHome.path))
        confirm(message, symbol: "doc.on.clipboard.fill")
    }

    private func setPasteboard(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }

    private func name(of path: String) -> String {
        (path as NSString).lastPathComponent
    }

    /// Tells the user an action is done, unless they switched confirmations off.
    func confirm(_ message: String, symbol: String) {
        #if !DIRECT_DOWNLOAD
        ReviewPrompt.noteCompletedAction()
        #endif
        guard model.config.showConfirmations else { return }
        ToastCenter.shared.show(message, symbol: symbol)
    }

    /// Shows what went wrong. A picker or prompt the user closed, or an operation they stopped,
    /// is no failure: nothing was done and nothing needs saying. Originals that stayed always do.
    private func report(_ error: Error) {
        guard let stopped = error as? StoppedTransfer else {
            if !(error is CancellationError) { fail(error.localizedDescription) }
            return
        }
        let kept = TransferPhrases.kept(stopped.keptOriginals)
        if stopped.reason is CancellationError {
            warn(kept)
        } else {
            fail(stopped.reason.localizedDescription + "\n" + kept)
        }
    }

    private func fail(_ message: String) {
        Log.app.error("Action failed: \(message, privacy: .public)")
        warn(message)
    }

    /// Shown even when confirmations are off: there is something for the user to look at.
    private func warn(_ message: String) {
        ToastCenter.shared.show(message, symbol: "exclamationmark.triangle.fill", style: .failure)
    }
}

/// The sentences shown while and after items are copied, moved or deleted. One item is named;
/// several are counted.
enum TransferPhrases {
    static func inProgress(_ paths: [String], to place: String, move: Bool) -> String {
        if let name = singleName(paths) {
            return move ? String(localized: "Moving “\(name)” to \(place)") : String(localized: "Copying “\(name)” to \(place)")
        }
        return move
            ? String(localized: "Moving \(paths.count) items to \(place)")
            : String(localized: "Copying \(paths.count) items to \(place)")
    }

    static func finished(_ paths: [String], to place: String, move: Bool) -> String {
        if let name = singleName(paths) {
            return move ? String(localized: "Moved “\(name)” to \(place)") : String(localized: "Copied “\(name)” to \(place)")
        }
        return move
            ? String(localized: "Moved \(paths.count) items to \(place)")
            : String(localized: "Copied \(paths.count) items to \(place)")
    }

    /// - Parameter names: The moved items whose original stayed.
    static func kept(_ names: [String]) -> String {
        names.count == 1
            ? String(localized: "“\(names[0])” changed while it was being moved, so the original was kept. The copy may be missing the latest changes.")
            : String(localized: "\(ItemNames.list(names)) changed while they were being moved, so the originals were kept. The copies may be missing the latest changes.")
    }

    static func deleting(_ paths: [String]) -> String {
        if let name = singleName(paths) { return String(localized: "Deleting “\(name)”") }
        return String(localized: "Deleting \(paths.count) items")
    }

    static func deleted(_ paths: [String]) -> String {
        if let name = singleName(paths) { return String(localized: "Deleted “\(name)”") }
        return String(localized: "Deleted \(paths.count) items")
    }

    private static func singleName(_ paths: [String]) -> String? {
        paths.count == 1 ? (paths[0] as NSString).lastPathComponent : nil
    }
}
