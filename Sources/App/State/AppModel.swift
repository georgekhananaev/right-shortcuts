import Foundation
import Observation
import RightShortcutsCore

/// The app's single source of truth. Changes to `config` are saved and pushed to the extension.
@MainActor
@Observable
final class AppModel {
    var config: AppConfig {
        didSet { if config != oldValue { scheduleSave() } }
    }

    var showMenuBarIcon: Bool {
        didSet {
            defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
            onMenuBarIconChange?()
        }
    }

    var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    /// Where the last new file from the menu bar went.
    var newFileFolder: String? {
        get { defaults.string(forKey: Keys.newFileFolder) }
        set { defaults.set(newValue, forKey: Keys.newFileFolder) }
    }

    var selectedPane: SettingsPane = .overview
    var onboardingStep: OnboardingView.Step = .welcome
    private(set) var saveError: String?
    /// Something to tell the user once the app has started, such as a settings file that couldn't be read.
    let startupNotice: String?

    @ObservationIgnored var onMenuBarIconChange: (() -> Void)?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Keys {
        static let showMenuBarIcon = "showMenuBarIcon"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
        static let newFileFolder = "newFileFolder"
    }

    init() {
        showMenuBarIcon = defaults.object(forKey: Keys.showMenuBarIcon) as? Bool ?? true
        hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
        let stored = StoredSettings.load(from: SharedFiles.config, runsCommands: Edition.hasCustomCommands,
                                         makeDefault: Self.freshConfig)
        config = stored.config
        startupNotice = stored.notice.map(Self.text)
        if stored.needsSaving { saveNow() }
    }

    private static func text(for notice: StoredSettings.Notice) -> String {
        switch notice {
        case .newerVersion(let copy):
            String(localized: "Your settings come from a newer version of Right Shortcuts. A copy is saved as “\(copy)” next to the settings file.")
        case .unreadableEntries(let copy):
            String(localized: "Some of your menu settings couldn’t be read. The old file is saved as “\(copy)” next to the settings file.")
        case .damaged(let copy):
            String(localized: "Your settings file couldn’t be read, so Right Shortcuts started with the defaults. The old file is saved as “\(copy)” next to the new one.")
        }
    }

    static func freshConfig() -> AppConfig {
        AppConfig.makeDefault(homeDirectory: UserHome.path, apps: AppCatalog.defaultApps(),
                              extraItems: Edition.extraDefaultItems)
    }

    func resetToDefaults() {
        config = Self.freshConfig()
    }

    /// Where an app from the menu is now, or nil if this Mac doesn't have it anymore. A new place or name is saved.
    func locate(_ app: OpenWithApp) -> OpenWithApp? {
        guard let current = AppCatalog.current(app) else { return nil }
        if AppLookup.isWorthSaving(current, insteadOf: app) {
            for index in config.items.indices where config.items[index].kind == .openWith(app: app) {
                config.items[index].kind = .openWith(app: current)
            }
        }
        return current
    }

    /// Looks again at every app in the menu: apps move, get new names, and follow the language of the Mac.
    func refreshApps() {
        for item in config.items {
            if case .openWith(let app) = item.kind { _ = locate(app) }
        }
    }

    /// Writes immediately, for example right before quitting.
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        do {
            try SharedFiles.config.save(config)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }

    func flushPendingSave() {
        if saveTask != nil { saveNow() }
    }

    /// Coalesces quick successive edits, like typing a title, into one write.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }
}
