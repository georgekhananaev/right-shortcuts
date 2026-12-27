import AppKit
import RightShortcutsActions
import RightShortcutsCore
import SwiftUI

/// First-run setup: turn on the extension, allow file access, choose where the menu shows, finish.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(ExtensionController.self) private var extensionController
    @Environment(LoginItemController.self) private var loginItem
    @Environment(AccessController.self) private var access
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Standard folders such as Desktop that a cloud service keeps in sync, by the name Finder shows.
    @State private var cloudFolders: [String] = []
    /// Whether the extension was on when the user last left the app, for example for System Settings.
    @State private var wasEnabledBefore = false
    @AccessibilityFocusState private var isAtHeadline: Bool
    let onFinish: () -> Void

    /// Kept in the model, so the welcome window opens again where it was closed.
    private var step: Step {
        get { model.onboardingStep }
        nonmutating set { model.onboardingStep = newValue }
    }

    enum Step: Int, CaseIterable {
        case welcome
        case finderExtension
        case fileAccess
        case coverage
        case finish
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: welcome
                case .finderExtension: extensionStep
                case .fileAccess: accessStep
                case .coverage: coverageStep
                case .finish: finishStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 48)
            .padding(.top, 36)
            .transition(reduceMotion ? .opacity
                : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                              removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            bottomBar
        }
        .frame(width: 620, height: 540)
        .tint(.brand)
        .task {
            while !Task.isCancelled {
                extensionController.refresh()
                cloudFolders = AccessController.cloudSyncedHomeFolders()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
        .task(id: step) {
            // Once the new step is in place, VoiceOver starts reading at its headline.
            isAtHeadline = false
            try? await Task.sleep(for: .milliseconds(400))
            isAtHeadline = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            wasEnabledBefore = extensionController.isEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await announceExtension() }
        }
    }

    /// The extension is switched on in System Settings, so VoiceOver tells about it on the way back.
    private func announceExtension() async {
        // The extension needs a moment to answer.
        try? await Task.sleep(for: .seconds(1.5))
        guard extensionController.isEnabled, !wasEnabledBefore else { return }
        wasEnabledBefore = true
        AccessibilityNotification.Announcement("\(String(localized: "Finder extension")): \(String(localized: "On"))").post()
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            headline("Welcome to Right Shortcuts", size: 28)
            Text("Put the actions you use most into Finder’s right-click menu, and leave out the rest.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            VStack(alignment: .leading, spacing: 14) {
                feature("doc.badge.plus", .orange, "New files in a click", "Text, Markdown, Word, Excel, scripts or your own templates.")
                feature("terminal", .indigo, "Open in your tools", "Terminal, VS Code, Cursor, Zed or any app you like.")
                feature("doc.on.clipboard", .blue, "Copy, move and more", "Copy paths, send files to favorite folders, hide items and more.")
            }
            .padding(.top, 10)
        }
    }

    private var extensionStep: some View {
        VStack(spacing: 18) {
            IconTile(symbol: "puzzlepiece.extension.fill", color: .brand, size: 72)
            headline("Turn on the Finder extension")
            Text("Finder only shows Right Shortcuts once its extension is on. The extension runs in a sandbox and only draws the menu. Right Shortcuts does the work when you pick an item.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .fixedSize(horizontal: false, vertical: true)

            if extensionController.isEnabled {
                Label("The extension is on", systemImage: "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.top, 8)
            } else {
                Button {
                    extensionController.openSystemSettings()
                } label: {
                    Text("Open System Settings").frame(minWidth: 180)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
                Text("Switch on Right Shortcuts in the list of Finder extensions, then come back here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var accessStep: some View {
        VStack(spacing: 16) {
            IconTile(symbol: "lock.open.fill", color: .orange, size: 72)
            headline("Allow access to your files")
            Text("macOS keeps every app out of your files until you say otherwise. Right Shortcuts only touches files when you pick one of its menu items.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 470)
                .fixedSize(horizontal: false, vertical: true)

            if access.folders.isEmpty {
                Button {
                    access.allowHomeFolder()
                } label: {
                    Text("Allow Home Folder…").frame(minWidth: 200)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
                Text("Click Allow in the window that opens. That covers Desktop, Documents, Downloads and your other folders.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Button("Choose Other Folders…") { access.allowAnotherFolder() }
                    .buttonStyle(.link)
                Text("Or skip this. Right Shortcuts then asks for each folder the first time you use it there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            } else {
                Label(allowedSummary, systemImage: "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
                Button("Allow Another Folder…") { access.allowAnotherFolder() }
                    .buttonStyle(.link)
            }
        }
    }

    private var allowedSummary: String {
        String(localized: "Allowed: \(FinderName.list(access.folders.map(FinderName.of)))")
    }

    private var coverageStep: some View {
        @Bindable var model = model
        return VStack(spacing: 18) {
            headline("Where should the menu appear?")
            Text("You can change this anytime in Folders.")
                .foregroundStyle(.secondary)
            HStack(spacing: 14) {
                coverageCard(.everywhere, symbol: "globe", title: "Everywhere",
                             detail: "Every folder, the desktop and all your drives.")
                coverageCard(.selectedFolders, symbol: "folder.badge.plus", title: "Only some folders",
                             detail: "Just the folders you pick, and the folders inside them.")
            }
            .padding(.top, 8)

            if model.config.coverage == .selectedFolders {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(model.config.watchedFolders, id: \.self) { path in
                        FolderRow(path: path) { model.config.watchedFolders.removeAll { $0 == path } }
                    }
                    Button {
                        let picked = Pickers.folders(message: String(localized: "Choose folders where the menu should appear."))
                        let existing = Set(model.config.watchedFolders)
                        model.config.watchedFolders += picked.filter { !existing.contains($0) }
                    } label: {
                        Label("Add Folder…", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                }
                .frame(maxWidth: 440, alignment: .leading)
            }
        }
    }

    private var finishStep: some View {
        @Bindable var model = model
        return VStack(spacing: 18) {
            if ending == .extensionOff {
                IconTile(symbol: "puzzlepiece.extension.fill", color: .orange, size: 72)
                headline("One more step", size: 28)
                Text("The Finder extension is off, so your menu doesn’t show yet.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Open System Settings") { extensionController.openSystemSettings() }
                    .controlSize(.large)
            } else {
                IconTile(symbol: "checkmark", color: .green, size: 72)
                headline("You’re all set", size: 28)
                Text(whereToTry)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 12) {
                switchRow("Open Right Shortcuts at login", isOn: Binding(
                    get: { loginItem.isEnabled },
                    set: { loginItem.setEnabled($0) }
                ))
                Divider()
                switchRow("Show Right Shortcuts in the menu bar", isOn: $model.showMenuBarIcon)
            }
            .padding(18)
            .frame(maxWidth: 420, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.top, 6)
            Text("Next, pick your menu items. The preview shows exactly what Finder will display.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
    }

    private var ending: WelcomeEnding {
        WelcomeEnding(extensionIsOn: extensionController.isEnabled, config: model.config,
                      hasSyncedHomeFolders: !cloudFolders.isEmpty, isSynced: CloudFolders.isSynced)
    }

    private var whereToTry: String {
        switch ending {
        case .inside(let folder):
            String(localized: "Right-click inside “\(FinderName.of(folder))” to try it.")
        case .onlySynced:
            String(localized: "Every folder you chose is cloud-synced, and Finder doesn’t show your menu there. Right-click a file or folder and choose Services > Right Shortcuts… instead.")
        case .besideSynced:
            String(localized: "Try it in \(FinderName.of((UserHome.path as NSString).appendingPathComponent("Downloads"))). In cloud-synced folders, which on this Mac includes \(FinderName.list(cloudFolders)), right-click a file or folder and choose Services > Right Shortcuts…")
        case .anywhere, .extensionOff:
            String(localized: "Right-click any file, folder or empty space in Finder to try it.")
        }
    }

    // MARK: - Pieces

    private func headline(_ title: LocalizedStringKey, size: CGFloat = 26) -> some View {
        Text(title)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isAtHeadline)
    }

    private func switchRow(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var bottomBar: some View {
        HStack {
            if step != .welcome {
                Button("Back") { move(by: -1) }
                    .keyboardShortcut(.cancelAction)
            }
            Spacer()
            HStack(spacing: 7) {
                ForEach(Step.allCases, id: \.self) { item in
                    Circle()
                        .fill(item == step ? Color.brand : Color.primary.opacity(0.18))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
            Spacer()
            Button(primaryTitle) {
                if step == .finish {
                    onFinish()
                } else {
                    move(by: 1)
                }
            }
            // A button of its own for every step: the ring of keyboard navigation doesn't follow a new width.
            .id(step)
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .disabled(step == .coverage && model.config.coverage == .selectedFolders && model.config.watchedFolders.isEmpty)
        }
        .padding(20)
        .background(.bar)
    }

    private var primaryTitle: LocalizedStringKey {
        switch step {
        case .welcome: "Get Started"
        case .finderExtension: extensionController.isEnabled ? "Continue" : "Skip for Now"
        case .fileAccess: access.folders.isEmpty ? "Ask When Needed" : "Continue"
        case .coverage: "Continue"
        case .finish: "Choose Menu Items"
        }
    }

    private func move(by offset: Int) {
        guard let next = Step(rawValue: step.rawValue + offset) else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { step = next }
    }

    private func feature(_ symbol: String, _ color: Color, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            IconTile(symbol: symbol, color: color, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func coverageCard(_ coverage: Coverage, symbol: String, title: LocalizedStringKey,
                              detail: LocalizedStringKey) -> some View {
        let isSelected = model.config.coverage == coverage
        return Button {
            model.config.coverage = coverage
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(isSelected ? Color.brand : .secondary)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.brand : Color.secondary)
                }
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(width: 220, height: 140, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Color.brand.opacity(0.1) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? Color.brand : Color.primary.opacity(0.1), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
