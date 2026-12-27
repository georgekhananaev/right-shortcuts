import AppKit
import Observation
import RightShortcutsActions
import RightShortcutsCore

/// What the sandbox lets the app do, and the questions that widen it: which folders it may work in.
@MainActor
@Observable
final class AccessController {
    enum Problem: LocalizedError {
        case notCovered(needed: String, chosen: String)

        var errorDescription: String? {
            switch self {
            case .notCovered(let needed, let chosen):
                String(localized: "“\(chosen)” doesn’t include “\(needed)”, so nothing was changed.")
            }
        }
    }

    /// Every folder the user allowed, in the order they were added.
    private(set) var folders: [String] = []
    /// Allowed folders that can't be reached right now, such as on a drive that isn't connected.
    private(set) var unavailableFolders: [String] = []

    #if DIRECT_DOWNLOAD
    /// Whether the command helper is installed. The Finder extension needs to know.
    @ObservationIgnored var canRunCommands = false {
        didSet { if canRunCommands != oldValue { update() } }
    }
    #endif

    @ObservationIgnored private let grants = FolderGrants()
    @ObservationIgnored private var published = SharedFiles.hostAccess.load()

    init() {
        update()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    /// Whether the home folder, and so Desktop, Documents, Downloads and the rest, is allowed.
    var coversHomeFolder: Bool { grants.covers(UserHome.path) }

    /// Permissions from older versions that were dropped at launch, so the user hears why once.
    var droppedFolders: [String] { grants.dropped }

    /// Looks again at drives that came or went.
    func refresh() {
        grants.refresh()
        update()
    }

    // MARK: - Folders

    /// From settings: asks for the home folder, which covers the user's own folders in one step.
    func allowHomeFolder() {
        ToastCenter.shared.reportingFailure {
            try requestAccess(
                covering: [], startingAt: UserHome.path, forFinderClick: false,
                message: String(localized: "Click Allow to let Right Shortcuts work in your home folder: Desktop, Documents, Downloads and everything else in it. It only touches files when you pick one of its menu items.")
            )
        }
    }

    /// From settings: asks for one more folder of the user's choice.
    func allowAnotherFolder() {
        ToastCenter.shared.reportingFailure {
            try requestAccess(
                covering: [], startingAt: UserHome.path, forFinderClick: false,
                message: String(localized: "Choose a folder Right Shortcuts may work in, including everything inside it.")
            )
        }
    }

    func revoke(_ folder: String) {
        grants.remove(folder)
        update()
    }

    /// Quietly remembers a folder the user just picked for something else, like a favorite folder.
    /// - Throws: `AccessPolicy.Refusal` for a folder the app doesn't take.
    func remember(_ folder: URL) throws {
        do {
            try grants.add(folder)
            update()
        } catch let refusal as AccessPolicy.Refusal {
            throw refusal
        } catch {
            // Not fatal: the app asks again when an action first needs the folder.
            Log.app.error("Couldn’t remember a folder: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// After a click in Finder: makes sure the app may work on `paths`, asking for the folders
    /// that hold them when it may not yet.
    /// - Throws: `CancellationError` if the user closed the picker, or the reason it didn't help.
    func ensureAccess(to paths: [String]) throws {
        let missing = paths.filter { !grants.covers($0) }
        let requests = PathMatching.foldersToRequest(for: missing, isDirectory: FileOperations.isFolder, home: UserHome.path)
        // Checked before the first question, so nobody allows one folder and then hears about another.
        try requests.forEach(AccessPolicy.check)
        for folder in requests {
            // An earlier answer may already cover this one.
            let waiting = missing.filter { PathMatching.isPath($0, inside: folder) && !grants.covers($0) }
            guard let first = waiting.first else { continue }
            let name = FinderName.of(first)
            try requestAccess(
                covering: waiting, startingAt: folder, forFinderClick: true,
                message: String(localized: "Right Shortcuts needs your permission to work with “\(name)”. Click Allow to let it use this folder.")
            )
        }
    }

    private func requestAccess(covering paths: [String], startingAt start: String, forFinderClick: Bool,
                               message: String) throws {
        let panel = Panels.folderPicker(message: message, prompt: String(localized: "Allow"),
                                        startingAt: URL(fileURLWithPath: start, isDirectory: true))
        guard let chosen = Panels.run(panel, forFinderClick: forFinderClick) else { throw CancellationError() }

        try grants.add(chosen)
        update()
        if let uncovered = paths.first(where: { !grants.covers($0) }) {
            throw Problem.notCovered(needed: FinderName.of(uncovered), chosen: FinderName.of(chosen.path))
        }
    }

    /// The names of the standard folders a cloud service keeps in sync, as Finder shows them.
    /// Finder shows no extension menus in those, which is worth telling the user before they wonder.
    static func cloudSyncedHomeFolders() -> [String] {
        #if DEBUG
        // A picture for the store shouldn't tell where this Mac keeps its files.
        if ScreenshotArguments.pane != nil { return [] }
        #endif
        return ["Desktop", "Documents"]
            .map { (UserHome.path as NSString).appendingPathComponent($0) }
            .filter(CloudFolders.isSynced)
            .map(FinderName.of)
    }

    // MARK: - Plumbing

    /// Refreshes what the interface shows and tells the Finder extension when something changed.
    private func update() {
        folders = grants.folders
        unavailableFolders = grants.unavailableFolders
        #if DEBUG
        if ScreenshotArguments.pane != nil {
            folders = ScreenshotArguments.sampleFolders
            return
        }
        #endif

        #if DIRECT_DOWNLOAD
        let current = HostAccess(folders: grants.availableFolders, canRunCommands: canRunCommands)
        #else
        let current = HostAccess(folders: grants.availableFolders)
        #endif
        guard current != published else { return }
        do {
            try SharedFiles.hostAccess.save(current)
            published = current
        } catch {
            Log.app.error("Couldn’t share the access list: \(error.localizedDescription, privacy: .public)")
        }
    }
}
