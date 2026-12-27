import RightShortcutsActions
import RightShortcutsCore
import SwiftUI

/// The file types offered in the New File submenu.
struct TemplatesPane: View {
    @Environment(AppModel.self) private var model
    @State private var editing: EditTarget?
    @State private var importError: String?

    private struct EditTarget: Identifiable {
        let template: FileTemplate
        var isNew = false

        var id: String { template.id }
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PaneHeader(
                title: "New File",
                subtitle: "Pick the kinds of files you can create from the New File submenu. Drag to reorder."
            ) {
                Button {
                    pickTemplate()
                } label: {
                    Label("Add Template…", systemImage: "plus")
                }
            }

            HStack(spacing: 24) {
                Toggle("Ask for a name first", isOn: $model.config.askForFileName)
                Toggle("Open the file after creating it", isOn: $model.config.openCreatedFile)
                Spacer()
            }
            .toggleStyle(.checkbox)
            .padding(.horizontal, 24)
            .padding(.bottom, 10)

            if let importError {
                Label(importError, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }

            List {
                ForEach($model.config.templates) { $template in
                    TemplateRow(template: $template) {
                        editing = EditTarget(template: template)
                    }
                    .contextMenu {
                        Button("Edit…") { editing = EditTarget(template: template) }
                        if !template.isBuiltin {
                            Button("Remove", role: .destructive) { remove(template.id) }
                        }
                    }
                }
                .onMove { model.config.templates.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.inset)

            Text("To create Pages, Numbers or Keynote files, save an empty document and add it with Add Template.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
        }
        .sheet(item: $editing) { target in
            TemplateEditor(template: target.template, isNew: target.isNew) { updated in
                if target.isNew {
                    add(updated)
                } else if let index = model.config.templates.firstIndex(where: { $0.id == updated.id }) {
                    model.config.templates[index] = updated
                }
            } onRemove: {
                remove(target.id)
            }
        }
    }

    private func pickTemplate() {
        guard let url = Pickers.templateFile() else { return }
        importError = nil
        editing = EditTarget(template: TemplateWriter.draft(from: url), isNew: true)
    }

    /// The picked file is copied only now, so Cancel leaves nothing behind.
    private func add(_ draft: FileTemplate) {
        do {
            model.config.templates.append(try TemplateWriter.store(draft, in: SharedContainer.templatesURL))
        } catch {
            importError = String(localized: "Couldn’t add “\(draft.displayName)”: \(error.localizedDescription)")
        }
    }

    private func remove(_ id: String) {
        guard let template = model.config.templates.first(where: { $0.id == id }), !template.isBuiltin else { return }
        TemplateWriter.removeStoredFile(of: template, in: SharedContainer.templatesURL)
        model.config.templates.removeAll { $0.id == id }
    }
}

private struct TemplateRow: View {
    @Binding var template: FileTemplate
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                FileTypeIcon(fileExtension: template.fileExtension, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(template.displayName)
                        .fontWeight(.medium)
                    Text("Creates \(template.defaultFileName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .opacity(template.isEnabled ? 1 : 0.5)
            Spacer()
            Button(action: onEdit) {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(.borderless)
            .help("Edit…")
            .accessibilityLabel("Edit \(template.displayName)")
            Toggle("Show \(template.displayName)", isOn: $template.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onEdit)
    }
}

/// Edits a template's name, default file name and, for text templates, its content.
private struct TemplateEditor: View {
    @State private var draft: FileTemplate
    let isNew: Bool
    let onSave: (FileTemplate) -> Void
    let onRemove: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(template: FileTemplate, isNew: Bool, onSave: @escaping (FileTemplate) -> Void, onRemove: @escaping () -> Void) {
        _draft = State(initialValue: template)
        self.isNew = isNew
        self.onSave = onSave
        self.onRemove = onRemove
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                FileTypeIcon(fileExtension: draft.fileExtension, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.name.isEmpty ? String(localized: "Template") : draft.displayName)
                        .font(.system(size: 18, weight: .semibold))
                    Text("New files are named \(draft.defaultFileName)")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(20)

            Form {
                Section {
                    TextField("Menu title", text: shownText(\.name, as: \.displayName))
                    TextField("File name", text: shownText(\.baseName, as: \.displayBaseName))
                    if draft.isTextBased {
                        TextField("Extension", text: $draft.fileExtension)
                    } else {
                        LabeledContent("Extension", value: draft.fileExtension.isEmpty ? String(localized: "None") : draft.fileExtension)
                    }
                    Toggle("Make the file executable", isOn: $draft.makesExecutable)
                }
                if case .text(let content) = draft.source {
                    Section("Starts with") {
                        TextEditor(text: Binding(
                            get: { content },
                            set: { draft.source = .text(content: $0) }
                        ))
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 140)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Template content")
                    }
                }
                Section("Icon in menu") {
                    SymbolPicker(selection: symbolBinding, defaultSymbol: "doc")
                }
            }
            .formStyle(.grouped)

            HStack {
                if !draft.isBuiltin && !isNew {
                    Button("Remove Template", role: .destructive) {
                        onRemove()
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add Template" : "Done") {
                    onSave(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isInvalid)
            }
            .padding(16)
        }
        .frame(width: 520, height: 540)
    }

    private var isInvalid: Bool {
        draft.name.trimmingCharacters(in: .whitespaces).isEmpty
            || FileNaming.problem(with: draft.defaultFileName) != nil
    }

    /// Shows a built-in name in the user's language until they type their own.
    private func shownText(_ stored: WritableKeyPath<FileTemplate, String>,
                           as shown: KeyPath<FileTemplate, String>) -> Binding<String> {
        Binding(get: { draft[keyPath: shown] }, set: { draft[keyPath: stored] = $0 })
    }

    private var symbolBinding: Binding<String?> {
        Binding(
            get: { draft.symbol == "doc" ? nil : draft.symbol },
            set: { draft.symbol = $0 ?? "doc" }
        )
    }
}
