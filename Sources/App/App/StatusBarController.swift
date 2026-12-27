import AppKit
import RightShortcutsCore

/// The menu bar icon and its menu.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let extensionController: ExtensionController
    private let windows: WindowCoordinator
    private let runner: ActionRunner
    private var statusItem: NSStatusItem?

    init(model: AppModel, extensionController: ExtensionController, windows: WindowCoordinator,
         runner: ActionRunner) {
        self.model = model
        self.extensionController = extensionController
        self.windows = windows
        self.runner = runner
    }

    func updateVisibility() {
        if model.showMenuBarIcon {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: AppIdentity.menuSymbol, accessibilityDescription: AppIdentity.displayName)
            item.button?.image?.isTemplate = true
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
        } else if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        extensionController.refresh()
        menu.removeAllItems()

        let status = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        if !extensionController.isEnabled {
            menu.addItem(item(String(localized: "Turn On Finder Extension…"), #selector(enableExtension)))
        }
        if ToastCenter.shared.hasLastProblem {
            menu.addItem(item(String(localized: "Show Last Problem"), #selector(showLastProblem)))
        }
        if let newFile = newFileItem() {
            menu.addItem(.separator())
            menu.addItem(newFile)
        }
        menu.addItem(item(model.config.isPaused ? String(localized: "Resume") : String(localized: "Pause"), #selector(togglePause)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Settings…"), #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Quit Right Shortcuts"), #selector(quit), key: "q"))
    }

    private var statusTitle: String {
        switch extensionController.status {
        case .off: String(localized: "Finder extension is off")
        case .notResponding: String(localized: "Finder extension isn’t responding")
        case .on: model.config.isPaused ? String(localized: "Paused") : String(localized: "Active in Finder")
        }
    }

    /// The way to a new file on a Desktop kept in iCloud, where Finder shows no menu on empty space.
    private func newFileItem() -> NSMenuItem? {
        let templates = model.config.templates.filter(\.isEnabled)
        guard !templates.isEmpty else { return nil }
        let submenu = NSMenu()
        for template in templates {
            let entry = item(template.displayName, #selector(createFile(_:)))
            entry.representedObject = template.id
            submenu.addItem(entry)
        }
        let newFile = NSMenuItem(title: BuiltinAction.newFile.title, action: nil, keyEquivalent: "")
        newFile.submenu = submenu
        return newFile
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func createFile(_ item: NSMenuItem) {
        guard let template = model.config.templates.first(where: { $0.id == item.representedObject as? String }) else { return }
        runner.createFileWhereAsked(from: template)
    }

    @objc private func showLastProblem() {
        ToastCenter.shared.showLastProblem()
    }

    @objc private func togglePause() {
        model.config.isPaused.toggle()
    }

    @objc private func enableExtension() {
        extensionController.openSystemSettings()
    }

    @objc private func openSettings() {
        windows.showSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
