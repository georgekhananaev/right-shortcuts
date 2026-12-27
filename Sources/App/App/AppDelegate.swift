import AppKit
import RightShortcutsCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private let extensionController = ExtensionController()
    private let loginItem = LoginItemController()
    private let access = AccessController()
    private lazy var runner = ActionRunner(model: model, access: access)
    private lazy var serviceMenu = ServiceMenuController(model: model, runner: runner)
    #if DIRECT_DOWNLOAD
    private lazy var commandHelper = CommandHelperController(access: access)
    private lazy var windows = WindowCoordinator(model: model, extensionController: extensionController,
                                                 loginItem: loginItem, access: access, commandHelper: commandHelper)
    #else
    private lazy var windows = WindowCoordinator(model: model, extensionController: extensionController,
                                                 loginItem: loginItem, access: access)
    #endif
    private lazy var mainMenu = MainMenu(windows: windows)
    private lazy var statusBar = StatusBarController(model: model, extensionController: extensionController, windows: windows,
                                                            runner: runner)

    func applicationDidFinishLaunching(_ notification: Notification) {
        Diagnostics.start()
        keepTypedTextAsTyped()
        model.refreshApps()
        mainMenu.install()
        NSApp.servicesProvider = serviceMenu
        #if DIRECT_DOWNLOAD
        runner.commandHelper = commandHelper
        #endif
        if let notice = model.startupNotice {
            Log.app.error("\(notice, privacy: .public)")
            ToastCenter.shared.show(notice, symbol: "exclamationmark.triangle.fill", style: .failure)
        }
        if !access.droppedFolders.isEmpty {
            let names = ItemNames.list(access.droppedFolders.map(FinderName.of))
            let notice = String(localized: "Right Shortcuts no longer has access to \(names). Open Folders and allow your home folder or a single drive instead.")
            Log.app.info("\(notice, privacy: .public)")
            ToastCenter.shared.show(notice, symbol: "exclamationmark.triangle.fill", style: .failure)
        }
        model.onMenuBarIconChange = { [weak self] in self?.statusBar.updateVisibility() }
        statusBar.updateVisibility()

        #if DEBUG
        if let pane = ScreenshotArguments.pane {
            windows.showSettings(pane: pane)
            ScreenshotArguments.hideFocusRing()
            return
        }
        #endif

        // A menu click launches the app with a URL event; only a launch by the user shows a window.
        let launchEvent = NSAppleEventManager.shared().currentAppleEvent
        let launchedAtLogin = LoginItemController.isLoginLaunch(appleEvent: launchEvent)
        // Choosing the entry under Services starts the app too. macOS doesn't call that a default launch.
        let isDefaultLaunch = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true
        let openedByUser = launchEvent?.eventID == AEEventID(kAEOpenApplication) && !launchedAtLogin && isDefaultLaunch
        Log.app.info("Launched (event \(launchEvent.map { Self.fourCharacterCode($0.eventID) } ?? "none", privacy: .public), login item: \(launchedAtLogin))")

        if openedByUser { windows.showMainWindow() }
        runner.drainInbox()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.contains(where: { $0.scheme == AppIdentity.urlScheme }) else { return }
        runner.drainInbox()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        windows.showMainWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard ProgressCenter.shared.isBusy else { return .terminateNow }
        // A copy in progress is stopped and its unfinished item removed before the app goes away.
        Task {
            await ProgressCenter.shared.stopAll()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.flushPendingSave()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        extensionController.refresh()
        loginItem.refresh()
        access.refresh()
        #if DIRECT_DOWNLOAD
        commandHelper.refresh()
        #endif
    }

    /// Templates and scripts break when macOS turns their quotes curly or two dashes into one.
    /// Set rather than registered, because a choice in System Settings wins over a registered default.
    private func keepTypedTextAsTyped() {
        for key in ["NSAutomaticQuoteSubstitutionEnabled", "NSAutomaticDashSubstitutionEnabled",
                    "NSAutomaticPeriodSubstitutionEnabled", "NSAutomaticCapitalizationEnabled"] {
            UserDefaults.standard.set(false, forKey: key)
        }
    }

    private static func fourCharacterCode(_ code: FourCharCode) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8((code >> $0) & 0xFF) }, encoding: .macOSRoman) ?? "\(code)"
    }
}
