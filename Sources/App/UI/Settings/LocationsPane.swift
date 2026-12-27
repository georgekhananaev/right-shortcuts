import RightShortcutsCore
import SwiftUI

/// Where the app may work, where the menu appears and never appears, and the favorite folders.
struct LocationsPane: View {
    @Environment(AppModel.self) private var model
    @Environment(AccessController.self) private var access
    @State private var cloudFolders: [String] = []
    /// Favorite folders that can't be reached right now, by path.
    @State private var absent: [String: FolderPresence] = [:]

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PaneHeader(title: "Folders", subtitle: "Decide where Right Shortcuts may work, where your menu appears and which folders Copy To and Move To offer.")
            Form {
                accessSection

                Section {
                    Picker("Show the menu", selection: $model.config.coverage) {
                        Text("Everywhere on this Mac").tag(Coverage.everywhere)
                        Text("Only in folders I choose").tag(Coverage.selectedFolders)
                    }
                    .pickerStyle(.radioGroup)

                    if model.config.coverage == .selectedFolders {
                        ForEach(model.config.watchedFolders, id: \.self) { path in
                            FolderRow(path: path) { model.config.watchedFolders.removeAll { $0 == path } }
                        }
                        if model.config.watchedFolders.isEmpty {
                            Text("Add at least one folder. The menu also works in every folder inside it.")
                                .foregroundStyle(.secondary)
                        }
                        addButton("Add Folder…") {
                            add(Pickers.folders(message: String(localized: "Choose folders where the menu should appear.")),
                                to: \.watchedFolders)
                        }
                    }
                } header: {
                    Text("Where the menu appears")
                } footer: {
                    if model.config.coverage == .everywhere {
                        FooterText(verbatim: everywhereNote)
                    }
                }

                Section {
                    ForEach(model.config.excludedFolders, id: \.self) { path in
                        FolderRow(path: path) { model.config.excludedFolders.removeAll { $0 == path } }
                    }
                    if model.config.excludedFolders.isEmpty {
                        Text("No exceptions.")
                            .foregroundStyle(.secondary)
                    }
                    addButton("Add Exception…") {
                        add(Pickers.folders(message: String(localized: "Choose folders where the menu should never appear.")),
                            to: \.excludedFolders)
                    }
                } header: {
                    Text("Never show the menu in")
                } footer: {
                    FooterText("The menu stays hidden in these folders and everything inside them.")
                }

                Section {
                    ForEach(Array(model.config.quickFolders.enumerated()), id: \.element.id) { index, folder in
                        let position = FolderRow.Position(
                            canMoveUp: index > 0,
                            canMoveDown: index < model.config.quickFolders.count - 1,
                            move: { model.config.quickFolders.shift(at: index, by: $0) }
                        )
                        FolderRow(path: folder.path, name: title(of: folder), position: position) {
                            model.config.quickFolders.removeAll { $0.id == folder.id }
                        }
                    }
                    if model.config.quickFolders.isEmpty {
                        Text("No favorite folders. Copy To and Move To will only offer Choose Folder.")
                            .foregroundStyle(.secondary)
                    }
                    addButton("Add Favorite Folder…") {
                        let existing = Set(model.config.quickFolders.map(\.path))
                        let picked = Pickers.folders(message: String(localized: "Choose folders to offer in Copy To, Move To and Go To."))
                        for path in picked {
                            ToastCenter.shared.reportingFailure {
                                // Picking a folder here is permission enough to copy and move into it later.
                                try access.remember(URL(fileURLWithPath: path, isDirectory: true))
                                if !existing.contains(path) { model.config.quickFolders.append(QuickFolder(path: path)) }
                            }
                        }
                    }
                } header: {
                    Text("Favorite folders")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        FooterText("Offered in Copy To, Move To and Go To. Right-click a folder to reorder it.")
                        FooterText("This list is separate from the Favorites in Finder’s sidebar.")
                    }
                }
            }
            .formStyle(.grouped)
        }
        .task { cloudFolders = AccessController.cloudSyncedHomeFolders() }
        // Runs again when a folder is added, and for as long as the pane is open: drives come and go.
        .task(id: model.config.quickFolders) {
            let paths = model.config.quickFolders.map(\.path)
            while !Task.isCancelled {
                // A network drive can take its time to answer, and the window shouldn't wait for it.
                absent = await Task.detached {
                    paths.reduce(into: [:]) { result, path in
                        let presence = FolderPresence(of: path)
                        if presence != .present { result[path] = presence }
                    }
                }.value
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func title(of folder: QuickFolder) -> String {
        switch absent[folder.path] {
        case .driveMissing: String(localized: "\(folder.name) (not connected)")
        case .missing: String(localized: "\(folder.name) (not found)")
        case .present, nil: folder.name
        }
    }

    private var accessSection: some View {
        Section {
            ForEach(access.folders, id: \.self) { path in
                let name = FinderName.of(path)
                FolderRow(path: path, name: access.unavailableFolders.contains(path)
                    ? String(localized: "\(name) (not connected)") : name) {
                    access.revoke(path)
                }
            }
            if access.folders.isEmpty {
                Text("Nothing allowed yet. Right Shortcuts asks the first time an action needs your files.")
                    .foregroundStyle(.secondary)
            }
            if !access.coversHomeFolder {
                addButton("Allow Home Folder…") { access.allowHomeFolder() }
            }
            addButton("Allow a Folder…") { access.allowAnotherFolder() }
        } header: {
            Text("Where Right Shortcuts can work")
        } footer: {
            FooterText("macOS asks before any app may use your files. Your home folder covers Desktop, Documents, Downloads and everything else in it. For an external drive, allow the drive itself. Copying a path or a name never needs it.")
        }
    }

    private var everywhereNote: String {
        guard !cloudFolders.isEmpty else {
            return String(localized: "Includes external drives and network volumes. Finder doesn’t show menus from extensions in iCloud Drive or other cloud-synced folders.")
        }
        return String(localized: "Includes external drives and network volumes. Finder doesn’t show menus from extensions in iCloud Drive or other cloud-synced folders, which on this Mac includes \(FinderName.list(cloudFolders)).")
    }

    private func addButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
        }
        .buttonStyle(.borderless)
    }

    private func add(_ paths: [String], to keyPath: WritableKeyPath<AppConfig, [String]>) {
        let existing = Set(model.config[keyPath: keyPath])
        model.config[keyPath: keyPath] += paths.filter { !existing.contains($0) }
    }
}
