import AppKit
import RightShortcutsCore
import UniformTypeIdentifiers

/// The system's windows for picking folders and new places, set up one way everywhere.
@MainActor
enum Panels {
    /// A picker for folders. It opens at `start` rather than wherever the previous picker ended up.
    static func folderPicker(
        message: String,
        prompt: String,
        startingAt start: URL?,
        allowsMultiple: Bool = false,
        canCreateFolders: Bool = false
    ) -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = allowsMultiple
        panel.canCreateDirectories = canCreateFolders
        panel.directoryURL = start
        panel.message = message
        panel.prompt = prompt
        return panel
    }

    /// Shows a picker above other apps.
    /// - Parameter forFinderClick: The picker answers a click in Finder, so Finder gets the focus back afterwards.
    /// - Returns: The chosen folder, or nil if the user closed the picker.
    static func run(_ panel: NSOpenPanel, forFinderClick: Bool) -> URL? {
        bringToFront(panel)
        let response = panel.runModal()
        if forFinderClick { FocusHandoff.returnToFinder() }
        return response == .OK ? panel.url : nil
    }

    /// Asks where a new file goes. A name that is taken isn't accepted, so nothing is ever replaced.
    /// The app the user was in gets the focus back afterwards.
    static func newFile(named name: String, type: UTType?, startingAt folder: URL) async -> URL? {
        let previousApp = NSWorkspace.shared.frontmostApplication
        let panel = NSSavePanel()
        let guardian = TakenNameGuard()
        panel.delegate = guardian
        panel.directoryURL = folder
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type].compactMap { $0 }
        panel.allowsOtherFileTypes = true
        panel.isExtensionHidden = false
        panel.prompt = String(localized: "Create")
        bringToFront(panel)
        let response = await panel.begin()
        // The panel only holds on to its delegate weakly.
        withExtendedLifetime(guardian) {}
        FocusHandoff.give(to: previousApp)
        return response == .OK ? panel.url : nil
    }

    /// A click in Finder brings the app forward, but macOS may still decline; keep the picker visible.
    private static func bringToFront(_ panel: NSSavePanel) {
        panel.level = .modalPanel
        NSApp.activate()
    }
}

/// Keeps the save window open when the name is taken, where macOS would offer to replace the file.
private final class TakenNameGuard: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, userEnteredFilename filename: String, confirmed okFlag: Bool) -> String? {
        guard okFlag, let panel = sender as? NSSavePanel, let folder = panel.directoryURL,
              FileNaming.itemExists(folder.appendingPathComponent(filename)) else { return filename }
        let alert = NSAlert()
        alert.messageText = String(localized: "There’s already an item named “\(filename)” here.")
        // The save window waits for this answer, so the explanation comes right after it.
        Task { await alert.beginSheetModal(for: panel) }
        return nil
    }
}
