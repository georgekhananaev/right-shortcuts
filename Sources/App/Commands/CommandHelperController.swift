#if DIRECT_DOWNLOAD
import AppKit
import Observation
import RightShortcutsActions
import RightShortcutsCore

/// Looks up a text about custom commands. Those texts live in their own table, which only
/// this edition ships.
func commandText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: Localized.commandsTable)
}

/// The helper script custom commands run through: whether it is installed, and installing it.
/// A sandboxed app can't start a shell that reaches the user's files and tools, so macOS runs
/// scripts kept in the app's scripts folder for it. Only the user can put a script there.
@MainActor
@Observable
final class CommandHelperController {
    enum Problem: LocalizedError {
        case wrongScriptsFolder
        case helperUnavailable

        var errorDescription: String? {
            switch self {
            case .wrongScriptsFolder:
                commandText("The command helper only works in the folder that opens. Try again without choosing another folder.")
            case .helperUnavailable:
                commandText("The command helper is missing from this copy of Right Shortcuts. Install the app again.")
            }
        }
    }

    private(set) var state: HelperScript.State = .missing

    @ObservationIgnored private let helper = CommandHelperController.makeHelper()
    @ObservationIgnored private let access: AccessController

    init(access: AccessController) {
        self.access = access
        refresh()
    }

    /// The folder macOS runs this app's scripts from.
    var scriptsFolder: URL? { helper?.installed.deletingLastPathComponent() }

    /// Looks again at the installed helper and tells the Finder extension what it found.
    func refresh() {
        state = helper?.state ?? .missing
        access.canRunCommands = state == .installed
    }

    /// After a click in Finder: the helper, ready to run commands. Asks to install it first when needed.
    func ensureHelper() throws -> HelperScript {
        guard let helper else { throw Problem.helperUnavailable }
        if helper.state != .installed { try install(forFinderClick: true) }
        return helper
    }

    /// For buttons in settings: installs the helper and shows what went wrong, if anything.
    func installFromSettings() {
        ToastCenter.shared.reportingFailure { try install(forFinderClick: false) }
    }

    /// Shows the scripts folder and installs the helper there once the user agrees.
    /// macOS only lets an app add scripts to that folder with the user's say-so.
    private func install(forFinderClick: Bool) throws {
        guard let helper, let folder = scriptsFolder else { throw Problem.helperUnavailable }
        let panel = Panels.folderPicker(
            message: commandText("Custom commands run through a small helper script that macOS keeps in this folder. Click Install to add it here."),
            prompt: commandText("Install"),
            startingAt: folder
        )
        guard let chosen = Panels.run(panel, forFinderClick: forFinderClick) else { throw CancellationError() }
        guard chosen.standardizedFileURL.path == folder.standardizedFileURL.path else { throw Problem.wrongScriptsFolder }

        try helper.install()
        refresh()
    }

    private static func makeHelper() -> HelperScript? {
        guard let bundled = Bundle.main.url(forResource: "CommandHelper", withExtension: "txt"),
              let folder = try? FileManager.default.url(for: .applicationScriptsDirectory, in: .userDomainMask,
                                                        appropriateFor: nil, create: true) else { return nil }
        // The bundled copy is plain text so no build tool compiles it; macOS runs it as an AppleScript once installed.
        return HelperScript(bundled: bundled, installed: folder.appendingPathComponent("Right Shortcuts Commands.applescript"))
    }
}

/// Commands that show what custom scripts can do. Off until the user turns them on.
enum CommandExamples {
    static let items: [MenuItem] = [
        MenuItem(
            kind: .command(command: CustomCommand(
                name: "Copy SHA-256 Checksum",
                script: #"shasum -a 256 "$@" | awk '{print $1}' | pbcopy"#
            )),
            customSymbol: "number.square",
            isEnabled: false,
            contexts: [.files, .toolbar]
        ),
        MenuItem(
            kind: .command(command: CustomCommand(
                name: "Convert to PNG",
                script: #"for f in "$@"; do sips -s format png "$f" --out "${f%.*}.png"; done"#
            )),
            customSymbol: "photo",
            isEnabled: false,
            contexts: [.files, .toolbar],
            fileExtensions: ["jpg", "jpeg", "heic", "tiff", "webp", "gif", "bmp"]
        ),
    ]
}

extension ActionRunner {
    /// Runs one of the user's commands beside the queue, so a slow script never holds up later clicks.
    func run(_ command: CustomCommand, title: String, request: ActionRequest) throws {
        guard let helper = try commandHelper?.ensureHelper() else { return }
        let paths = request.operandPaths
        let directory = workingDirectory(of: request)
        runBeside {
            try await helper.run(command, paths: paths, directory: directory, targetPath: request.targetPath)
            if command.runMode == .background {
                self.confirm(commandText("\(title) finished"), symbol: "checkmark.circle.fill")
            }
        }
    }
}
#endif
