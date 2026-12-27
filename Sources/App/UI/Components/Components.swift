import AppKit
import RightShortcutsCore
import SwiftUI
import UniformTypeIdentifiers

extension Color {
    /// The app's accent: a cursor-blue violet taken from the app icon.
    static let brand = Color(red: 0.416, green: 0.353, blue: 0.976)
}

/// A rounded square with a white symbol, in the style of System Settings.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The real icon of an app on disk.
struct AppIconView: View {
    let path: String
    var size: CGFloat = 24

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The system icon for a file type, like the one Finder shows.
struct FileTypeIcon: View {
    let fileExtension: String
    var size: CGFloat = 24

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: fileExtension) ?? .data))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The icon for a menu item: the app's own icon for "Open in …", otherwise a tinted tile.
struct MenuItemIcon: View {
    let item: MenuItem
    var size: CGFloat = 28

    var body: some View {
        if case .openWith(let app) = item.kind {
            AppIconView(path: app.appPath, size: size)
        } else {
            IconTile(symbol: item.symbol, color: item.tint, size: size)
        }
    }
}

extension MenuItem {
    var tint: Color {
        switch kind {
        case .builtin(let action):
            switch action {
            case .newFile: .orange
            case .copyPath, .copyName, .copyPathAs, .copyContents: .blue
            case .copyTo, .moveTo, .goTo: .teal
            case .makeExecutable: .green
            case .hide, .unhide: .gray
            case .airDrop: .cyan
            case .deletePermanently: .red
            }
        case .command: .indigo
        case .openWith, .separator: .secondary
        }
    }
}

/// Title, explanation and an optional trailing control at the top of a pane.
struct PaneHeader<Accessory: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            accessory
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 14)
    }
}

extension PaneHeader where Accessory == EmptyView {
    init(title: LocalizedStringKey, subtitle: LocalizedStringKey) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A folder shown with its icon, name and path.
struct FolderRow: View {
    /// Where the row stands in a list the user can put in order.
    struct Position {
        let canMoveUp: Bool
        let canMoveDown: Bool
        let move: (_ offset: Int) -> Void
    }

    let path: String
    /// Replaces the name Finder shows.
    var name: String?
    /// Nil in a list without an order of its own.
    var position: Position?
    let onRemove: () -> Void

    private var title: String { name ?? FinderName.of(path) }

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(path: path, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(UserHome.abbreviate(path))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Remove")
            .accessibilityLabel("Remove \(title)")
        }
        .contextMenu {
            if let position {
                Button("Move Up") { position.move(-1) }
                    .disabled(!position.canMoveUp)
                Button("Move Down") { position.move(1) }
                    .disabled(!position.canMoveDown)
                Divider()
            }
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            }
            Button("Remove", role: .destructive, action: onRemove)
        }
        .accessibilityActions {
            if let position {
                if position.canMoveUp { Button("Move Up") { position.move(-1) } }
                if position.canMoveDown { Button("Move Down") { position.move(1) } }
            }
        }
    }
}

@MainActor
enum Pickers {
    /// Pickers start in the home folder instead of wherever the previous one ended up.
    private static var home: URL { URL(fileURLWithPath: UserHome.path, isDirectory: true) }

    /// Asks for one or more folders.
    static func folders(message: String) -> [String] {
        let panel = Panels.folderPicker(message: message, prompt: String(localized: "Add"), startingAt: home,
                                        allowsMultiple: true, canCreateFolders: true)
        return panel.runModal() == .OK ? panel.urls.map(\.path) : []
    }

    /// Asks for an application.
    static func application() -> URL? {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose an app to open files and folders with.")
        panel.prompt = String(localized: "Choose")
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Asks for any file to use as a template.
    static func templateFile() -> URL? {
        let panel = NSOpenPanel()
        panel.directoryURL = home
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.treatsFilePackagesAsDirectories = false
        panel.message = String(localized: "Choose a file. New files will start as a copy of it.")
        panel.prompt = String(localized: "Add Template")
        return panel.runModal() == .OK ? panel.url : nil
    }
}

/// Section footer text, aligned with the rows above it.
struct FooterText: View {
    private let text: Text

    /// A fixed text, looked up in the app's translations.
    init(_ key: LocalizedStringKey) {
        text = Text(key)
    }

    /// A text that is already in the user's language.
    init(verbatim string: String) {
        text = Text(verbatim: string)
    }

    var body: some View {
        text
            .multilineTextAlignment(.leading)
            .padding(.leading, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "On", "Off" or "Not responding", with a sign and a color to match.
struct ExtensionStatusLabel: View {
    let status: ExtensionStatus

    var body: some View {
        switch status {
        case .on: Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .off: Label("Off", systemImage: "xmark.circle.fill").foregroundStyle(.red)
        case .notResponding: Label("Not responding", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}

/// An icon tile with a title and a line of explanation, for the rows in Overview.
struct SetupRowLabel: View {
    let title: String
    let detail: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension Array {
    /// Moves the element at `index` one step up or down, if possible.
    mutating func shift(at index: Int, by offset: Int) {
        let target = index + offset
        guard indices.contains(index), indices.contains(target) else { return }
        swapAt(index, target)
    }
}
