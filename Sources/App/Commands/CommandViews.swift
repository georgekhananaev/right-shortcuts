#if DIRECT_DOWNLOAD
import AppKit
import RightShortcutsCore
import SwiftUI

/// The script and run mode of a custom command, inside the menu item editor.
struct CommandScriptSection: View {
    let command: CustomCommand
    let onChange: (CustomCommand) -> Void
    @Environment(CommandHelperController.self) private var helper

    var body: some View {
        Section {
            TextEditor(text: binding(\.script))
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 120)
                .autocorrectionDisabled()
                .accessibilityLabel(commandText("Script"))
            Picker(commandText("Run"), selection: binding(\.runMode)) {
                ForEach(RunMode.allCases) { Text($0.title).tag($0) }
            }
            if helper.state != .installed {
                LabeledContent {
                    CommandHelperInstallButton()
                } label: {
                    Label(commandText("Commands need a small helper installed once before they can run."),
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
        } header: {
            Text(commandText("Script"))
        } footer: {
            FooterText(verbatim: commandText("Runs with zsh in the current folder. Selected items arrive as \"$@\". $RS_DIR holds the folder and $RS_PATHS lists every path on its own line."))
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<CustomCommand, Value>) -> Binding<Value> {
        Binding(
            get: { command[keyPath: keyPath] },
            set: { value in
                var updated = command
                updated[keyPath: keyPath] = value
                onChange(updated)
            }
        )
    }
}

/// "Install…", or "Update…" when an older helper is in place.
struct CommandHelperInstallButton: View {
    @Environment(CommandHelperController.self) private var helper

    var body: some View {
        Button(helper.state == .outdated ? commandText("Update…") : commandText("Install…")) {
            helper.installFromSettings()
        }
    }
}

/// The helper's status and its buttons, in General settings.
struct CommandHelperSection: View {
    @Environment(CommandHelperController.self) private var helper

    var body: some View {
        Section {
            LabeledContent(commandText("Command helper")) {
                Label(status.text, systemImage: status.symbol)
                    .foregroundStyle(status.color)
            }
            Button(helper.state == .missing ? commandText("Install Helper…") : commandText("Install Helper Again…")) {
                helper.installFromSettings()
            }
            if helper.state != .missing, let folder = helper.scriptsFolder {
                Button(commandText("Show Helper in Finder")) { NSWorkspace.shared.open(folder) }
            }
        } header: {
            Text(commandText("Custom commands"))
        } footer: {
            FooterText(verbatim: commandText("Your shell commands run through a small script that macOS keeps in a folder only you can add to. Right Shortcuts asks before putting it there."))
        }
    }

    private var status: (text: String, symbol: String, color: Color) {
        switch helper.state {
        case .installed: (commandText("Installed"), "checkmark.circle.fill", .green)
        case .outdated: (commandText("Needs an update"), "exclamationmark.triangle.fill", .orange)
        case .missing: (commandText("Not installed"), "minus.circle.fill", .secondary)
        }
    }
}

/// A row in Overview that shows while a custom command is switched on but nothing can run it yet.
struct CommandHelperSetupRow: View {
    @Environment(AppModel.self) private var model
    @Environment(CommandHelperController.self) private var helper

    var body: some View {
        if helper.state != .installed, model.config.items.contains(where: { $0.isCommand && $0.isEnabled }) {
            LabeledContent {
                CommandHelperInstallButton()
                    .buttonStyle(.borderedProminent)
            } label: {
                SetupRowLabel(title: commandText("Command helper"),
                              detail: commandText("Your custom commands need it before they can run."),
                              symbol: "terminal.fill", color: .indigo)
            }
        }
    }
}

/// "Custom Command…" in the Add Item menu.
struct AddCommandButton: View {
    let onAdd: (MenuItem) -> Void

    var body: some View {
        Button(commandText("Custom Command…")) {
            let command = CustomCommand(name: commandText("New Command"), script: #"echo "$@""#)
            onAdd(MenuItem(kind: .command(command: command)))
        }
    }
}

extension CustomCommand {
    /// The first line of the script, to tell commands apart in the list.
    var summary: String {
        script.split(whereSeparator: \.isNewline).first.map(String.init) ?? commandText("Empty script")
    }

    static var explanation: String { commandText("Runs your own shell script.") }
}
#endif
