import AppKit
import RightShortcutsCore

/// The menu bar shown while one of the app's windows is open: the app, Edit and Window menus.
@MainActor
final class MainMenu: NSObject {
    private let windows: WindowCoordinator

    init(windows: WindowCoordinator) {
        self.windows = windows
    }

    func install() {
        let menu = NSMenu()
        menu.addItem(submenuItem(appMenu()))
        menu.addItem(submenuItem(editMenu()))
        let windowMenu = windowMenu()
        menu.addItem(submenuItem(windowMenu))
        NSApp.mainMenu = menu
        NSApp.windowsMenu = windowMenu
    }

    private func appMenu() -> NSMenu {
        let name = AppIdentity.displayName
        let menu = NSMenu(title: name)
        menu.addItem(item(String(localized: "About \(name)"), #selector(showAbout), target: self))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Settings…"), #selector(showSettings), key: ",", target: self))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Hide \(name)"), #selector(NSApplication.hide(_:)), key: "h"))
        menu.addItem(item(String(localized: "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)),
                          key: "h", modifiers: [.command, .option]))
        menu.addItem(item(String(localized: "Show All"), #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Quit Right Shortcuts"), #selector(NSApplication.terminate(_:)), key: "q"))
        return menu
    }

    private func editMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Edit"))
        menu.addItem(item(String(localized: "Undo"), Selector(("undo:")), key: "z"))
        menu.addItem(item(String(localized: "Redo"), Selector(("redo:")), key: "z", modifiers: [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Cut"), #selector(NSText.cut(_:)), key: "x"))
        menu.addItem(item(String(localized: "Copy"), #selector(NSText.copy(_:)), key: "c"))
        menu.addItem(item(String(localized: "Paste"), #selector(NSText.paste(_:)), key: "v"))
        menu.addItem(item(String(localized: "Select All"), #selector(NSText.selectAll(_:)), key: "a"))
        return menu
    }

    private func windowMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Window"))
        menu.addItem(item(String(localized: "Minimize"), #selector(NSWindow.performMiniaturize(_:)), key: "m"))
        menu.addItem(item(String(localized: "Close"), #selector(NSWindow.performClose(_:)), key: "w"))
        return menu
    }

    /// A top-level menu bar entry that opens `menu`.
    private func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    /// An item without a target is handled by the first responder, as the standard menus do.
    private func item(_ title: String, _ action: Selector, key: String = "",
                      modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = target
        return item
    }

    @objc private func showAbout() {
        windows.showSettings(pane: .about)
    }

    @objc private func showSettings() {
        windows.showSettings()
    }
}
