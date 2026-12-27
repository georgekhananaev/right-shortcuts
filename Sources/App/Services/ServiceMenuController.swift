import AppKit
import RightShortcutsCore

/// Opens the user's menu for the files behind "Right Shortcuts…", the app's entry under Services in
/// Finder's own menu. It works in cloud-synced folders too, where Finder asks no extension.
@MainActor
final class ServiceMenuController: NSObject {
    private let model: AppModel
    private let runner: ActionRunner
    private let icons = MenuIcons()
    private var actions: [Int: ActionTarget] = [:]
    private var selectedPaths: [String] = []
    #if DIRECT_DOWNLOAD
    /// Where and when the user last right-clicked in another app, which is what opened Finder's menu.
    private var lastClick: (location: NSPoint, time: Date)?
    #endif

    init(model: AppModel, runner: ActionRunner) {
        self.model = model
        self.runner = runner
        super.init()
        #if DIRECT_DOWNLOAD
        // macOS lets an app see clicks without any permission. This one runs for as long as the app does.
        _ = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard event.type == .rightMouseDown || event.modifierFlags.contains(.control) else { return }
            self?.lastClick = (NSEvent.mouseLocation, .now)
        }
        #endif
    }

    /// Beside the clicked item, where Finder's menu was: by the time the entry is chosen, the pointer has
    /// moved far away from it. Without a recent click, for example with a keyboard shortcut, it's the
    /// pointer. So it always is in the App Store edition, which doesn't look at clicks in other apps.
    private var menuLocation: NSPoint {
        #if DIRECT_DOWNLOAD
        if let lastClick, lastClick.time.timeIntervalSinceNow > -30 { return lastClick.location }
        #endif
        return NSEvent.mouseLocation
    }

    private var targetPath: String? {
        selectedPaths.first.map { ($0 as NSString).deletingLastPathComponent }
    }

    /// Called by macOS. The name has to match `NSMessage` in the app's Info.plist.
    @objc func openMenu(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        Log.app.info("Chosen under Services for \(urls.count) item(s)")
        guard !urls.isEmpty else { return }
        // Finder waits for this call to return, so the menu opens after it.
        afterThisCall { self.open(for: urls) }
    }

    /// Not with a `Task`: it would keep the main queue busy while the menu or a folder window is open,
    /// and a window that checks what the user picks would never get to answer.
    private func afterThisCall(_ work: @escaping @MainActor () -> Void) {
        RunLoop.main.perform { MainActor.assumeIsolated(work) }
    }

    private func open(for urls: [URL]) {
        selectedPaths = urls.map(\.path)
        let scenario = MenuScenario(location: .items, targetPath: targetPath, items: urls.map(SelectedItem.init(url:)))
        let nodes = MenuResolver.entries(for: model.config, scenario: scenario)
        guard !nodes.isEmpty else {
            let reason = MenuResolver.emptyReason(for: model.config, scenario: scenario)
            return ToastCenter.shared.show(Self.explanation(of: reason), symbol: AppIdentity.menuSymbol)
        }

        icons.clear()
        let result = MenuFactory.makeMenu(from: nodes, icons: model.config.showIcons ? icons : nil, action: #selector(choose(_:)))
        actions = result.actions
        result.menu.setTarget(self)
        result.menu.popUp(positioning: nil, at: menuLocation, in: nil)
    }

    private static func explanation(of reason: MenuResolver.EmptyReason) -> String {
        switch reason {
        case .paused: String(localized: "Your menu is paused. Switch it back on in Right Shortcuts.")
        case .excluded: String(localized: "This folder is one of your exceptions, so your menu doesn’t show here.")
        case .nothingFits: String(localized: "None of your menu items fit what you selected.")
        }
    }

    @objc private func choose(_ item: NSMenuItem) {
        guard let target = actions[item.tag] else { return }
        let request = ActionRequest(target: target, location: .items, targetPath: targetPath, selectedPaths: selectedPaths)
        // Started once the menu has closed, because some actions ask something first.
        afterThisCall { self.runner.run([request]) }
    }
}

private extension NSMenu {
    /// Items in Finder's menus get their target from Finder. In a menu of the app's own they need one.
    func setTarget(_ target: AnyObject) {
        for item in items {
            if let submenu = item.submenu { submenu.setTarget(target) } else { item.target = target }
        }
    }
}
