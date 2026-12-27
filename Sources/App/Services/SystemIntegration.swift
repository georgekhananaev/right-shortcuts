import AppKit
import FinderSync
import Observation
import RightShortcutsCore
import ServiceManagement

/// Tracks whether the Finder extension is switched on and running. Only the user can switch it on,
/// in System Settings.
///
/// Finder's own answer, `FIFinderSyncController.isExtensionEnabled`, can stay "off" while the
/// extension runs and the menu works (seen on macOS 26 after reinstalling). So the extension
/// also counts as on when it answers a ping, which it can only do while it runs.
@MainActor
@Observable
final class ExtensionController {
    /// How long a running extension gets to answer before the app trusts Finder's answer alone.
    private static let answerTime: Duration = .seconds(1)
    /// After the user switches the extension off, macOS lets it run for another 15 to 25 seconds,
    /// and it keeps answering. When the two answers disagree, the app looks again after this.
    private static let lingerTime: Duration = .seconds(30)

    private(set) var status = ExtensionStatus(answered: false, finderSaysOn: FIFinderSyncController.isExtensionEnabled, silence: 0)
    @ObservationIgnored private var answered = false
    /// Since when the extension hasn't answered.
    @ObservationIgnored private var silentSince: Date?
    @ObservationIgnored private var pendingCheck: Task<Void, Never>?

    /// Whether it is switched on, running or not.
    var isEnabled: Bool { status != .off }

    init() {
        DarwinNotification.extensionPong.observe { [weak self] in
            MainActor.assumeIsolated { self?.extensionAnswered() }
        }
        refresh()
    }

    /// Asks the extension and settles the status once it had time to answer. Until then the
    /// last known status stays, so the interface doesn't flicker.
    func refresh() {
        check(lookAgain: true)
    }

    /// Opens System Settings at the list of Finder extensions.
    func openSystemSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    private func check(lookAgain: Bool) {
        answered = false
        DarwinNotification.extensionPing.post()
        pendingCheck?.cancel()
        pendingCheck = Task { [weak self] in
            try? await Task.sleep(for: Self.answerTime)
            guard !Task.isCancelled, let self else { return }
            let finderSaysOn = FIFinderSyncController.isExtensionEnabled
            let start = answered ? nil : silentSince ?? .now
            silentSince = start
            status = ExtensionStatus(answered: answered, finderSaysOn: finderSaysOn,
                                     silence: start.map { Date.now.timeIntervalSince($0) } ?? 0)
            guard lookAgain, answered != finderSaysOn else { return }
            // Answered, but Finder says off: either Finder's answer is stale, or the extension was just
            // switched off and hasn't stopped yet. Silent, but Finder says on: it may still be starting.
            // One more look, once either would be over, tells which.
            try? await Task.sleep(for: answered ? Self.lingerTime : .seconds(ExtensionStatus.patience))
            guard !Task.isCancelled else { return }
            check(lookAgain: false)
        }
    }

    /// The extension answered a ping, or Finder just started it: it is on.
    private func extensionAnswered() {
        answered = true
        silentSince = nil
        if status != .on { status = .on }
    }
}

/// Tracks and changes whether the app opens at login.
@MainActor
@Observable
final class LoginItemController {
    private(set) var status = SMAppService.mainApp.status
    private(set) var lastError: String?

    var isEnabled: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    /// Whether macOS started the app at login, which should stay quiet.
    static func isLoginLaunch(appleEvent: NSAppleEventDescriptor?) -> Bool {
        appleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}

/// Gives keyboard focus back after a system window, like the folder picker, closed.
@MainActor
enum FocusHandoff {
    static func returnToFinder() {
        give(to: NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
    }

    static func give(to app: NSRunningApplication?) {
        guard NSApp.isActive, let app, app != .current else { return }
        NSApp.yieldActivation(to: app)
        app.activate()
    }
}
