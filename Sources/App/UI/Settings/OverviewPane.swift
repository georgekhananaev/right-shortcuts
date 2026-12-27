import AppKit
import RightShortcutsCore
import SwiftUI

/// Status at a glance and the few things needed to get going.
struct OverviewPane: View {
    @Environment(AppModel.self) private var model
    @Environment(ExtensionController.self) private var extensionController
    @Environment(LoginItemController.self) private var loginItem
    @Environment(AccessController.self) private var access
    @State private var cloudFolders: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            hero
            Form {
                Section("Setup") {
                    extensionRow
                    accessRow
                    #if DIRECT_DOWNLOAD
                    CommandHelperSetupRow()
                    #endif
                    Toggle(isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.setEnabled($0) })) {
                        SetupRowLabel(title: String(localized: "Open at login"),
                                      detail: String(localized: "Keeps your menu ready after you restart."),
                                      symbol: "power", color: .green)
                    }
                    LabeledContent {
                        Button("Change…") { model.selectedPane = .locations }
                    } label: {
                        SetupRowLabel(title: String(localized: "Menu appears in"), detail: coverageText,
                                      symbol: "folder.fill", color: .teal)
                    }
                    if !cloudFolders.isEmpty {
                        SetupRowLabel(title: cloudTitle,
                                      detail: String(localized: "Finder doesn’t show menus from extensions in cloud-synced folders. For a file or folder there, choose Services > Right Shortcuts… in Finder’s own menu."),
                                      symbol: "icloud.fill", color: .cyan)
                    }
                }

                Section("Your menu") {
                    summaryRow("Menu items", value: String(localized: "\(enabledItemCount) on"),
                               symbol: "contextualmenu.and.cursorarrow", color: .blue, pane: .menu)
                    summaryRow("File templates",
                               value: String(localized: "\(model.config.templates.filter(\.isEnabled).count) on"),
                               symbol: "doc.badge.plus", color: .orange, pane: .templates)
                    summaryRow("Favorite folders", value: model.config.quickFolders.count.formatted(),
                               symbol: "star.fill", color: .yellow, pane: .locations)
                }

                Section {
                    SetupRowLabel(title: String(localized: "Add a toolbar button"),
                                  detail: String(localized: "Right-click Finder’s toolbar, choose Customize Toolbar, and drag Right Shortcuts in."),
                                  symbol: "menubar.rectangle", color: .gray)
                }
            }
            .formStyle(.grouped)
        }
        .task {
            while !Task.isCancelled {
                extensionController.refresh()
                loginItem.refresh()
                cloudFolders = AccessController.cloudSyncedHomeFolders()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var hero: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(AppIdentity.displayName)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text(statusText)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle("Show menu in Finder", isOn: Binding(
                get: { !model.config.isPaused },
                set: { model.config.isPaused = !$0 }
            ))
            .toggleStyle(.switch)
            .controlSize(.large)
            .labelsHidden()
            .help(model.config.isPaused ? "Resume" : "Pause")
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 4)
    }

    private var extensionRow: some View {
        LabeledContent {
            if extensionController.isEnabled {
                HStack(spacing: 10) {
                    ExtensionStatusLabel(status: extensionController.status)
                    Button("Manage…") { extensionController.openSystemSettings() }
                }
            } else {
                Button("Turn On…") { extensionController.openSystemSettings() }
                    .buttonStyle(.borderedProminent)
            }
        } label: {
            SetupRowLabel(title: String(localized: "Finder extension"), detail: String(localized: "Lets Finder show your menu."),
                          symbol: "puzzlepiece.extension.fill", color: .brand)
        }
    }

    private var accessRow: some View {
        LabeledContent {
            if access.folders.isEmpty {
                Button("Allow…") { access.allowHomeFolder() }
                    .buttonStyle(.borderedProminent)
            } else {
                HStack(spacing: 10) {
                    Text("\(access.folders.count) folders")
                        .foregroundStyle(.secondary)
                    Button("Change…") { model.selectedPane = .locations }
                }
            }
        } label: {
            SetupRowLabel(title: String(localized: "File access"),
                          detail: String(localized: "Lets actions create, copy, move and delete where you right-click."),
                          symbol: "lock.open.fill", color: .orange)
        }
    }

    private func summaryRow(_ title: LocalizedStringKey, value: String, symbol: String, color: Color,
                            pane: SettingsPane) -> some View {
        Button {
            model.selectedPane = pane
        } label: {
            HStack(spacing: 12) {
                IconTile(symbol: symbol, color: color, size: 28)
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                Text(value)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var enabledItemCount: Int {
        model.config.items.filter { $0.isEnabled && !$0.isSeparator }.count
    }

    private var coverageText: String {
        switch model.config.coverage {
        case .everywhere:
            cloudFolders.isEmpty
                ? String(localized: "Every folder and drive on this Mac.")
                : String(localized: "Every folder and drive that isn’t cloud-synced.")
        case .selectedFolders:
            String(localized: "\(model.config.watchedFolders.count) folders you chose.")
        }
    }

    /// One folder is named on its own; several are listed.
    private var cloudTitle: String {
        cloudFolders.count == 1
            ? String(localized: "\(cloudFolders[0]) is cloud-synced")
            : String(localized: "\(FinderName.list(cloudFolders)) are cloud-synced")
    }

    private var statusText: String {
        if !extensionController.isEnabled {
            return String(localized: "The Finder extension is off. Turn it on below to see your menu in Finder.")
        }
        if extensionController.status == .notResponding {
            return String(localized: "Finder hasn’t started the extension, so your menu doesn’t show. To restart Finder, hold Option, Control-click Finder in the Dock and choose Relaunch.")
        }
        if model.config.isPaused {
            return String(localized: "Paused. Your menu is hidden in Finder until you switch it back on.")
        }
        if access.folders.isEmpty {
            return String(localized: "Your menu is showing. Allow file access below so actions like New File and Copy To can do their work.")
        }
        switch model.config.coverage {
        case .everywhere where !cloudFolders.isEmpty:
            return String(localized: "Your menu is ready in Finder, except in cloud-synced folders.")
        case .everywhere:
            return String(localized: "Your menu is ready in every Finder window.")
        case .selectedFolders where model.config.watchedFolders.isEmpty:
            return String(localized: "Add a folder in Folders so the menu has somewhere to appear.")
        case .selectedFolders:
            return String(localized: "Your menu is ready in the folders you chose.")
        }
    }
}
