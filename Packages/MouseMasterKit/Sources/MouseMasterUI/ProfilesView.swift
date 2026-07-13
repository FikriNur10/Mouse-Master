import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MouseMasterDomain

/// The Mappings tab: an editable list of the global profile's mappings, plus
/// import/export.
///
/// Add/edit open the `MappingEditorView` sheet (with the trigger recorder);
/// toggle/delete act in place. Every change saves and is picked up live by the
/// coordinator. App-scoped profiles are persisted through import but managed in
/// Milestone 7; this tab operates on the global profile.
public struct ProfilesView: View {
    private let mappings: MappingsViewModel
    private let store: ConfigurationStore

    @State private var editor: MappingEditorViewModel?

    public init(mappings: MappingsViewModel, store: ConfigurationStore) {
        self.mappings = mappings
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Mappings").font(.headline)
                Spacer()
                Button {
                    editor = mappings.makeEditor()
                } label: {
                    Label("Add", systemImage: "plus")
                }
                Button("Export…", action: runExport)
                Menu("Import…") {
                    Button("Merge…") { runImport(replace: false) }
                    Button("Replace…") { runImport(replace: true) }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            if mappings.mappings.isEmpty {
                ContentUnavailableView(
                    "No mappings",
                    systemImage: "cursorarrow.click.badge.clock",
                    description: Text("Add a mapping to remap a mouse button or scroll.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(mappings.mappings) { mapping in
                        MappingRow(
                            mapping: mapping,
                            onToggle: { mappings.toggle(mapping.id) },
                            onEdit: { editor = mappings.makeEditor(for: mapping) },
                            onDelete: { mappings.delete(mapping.id) }
                        )
                    }
                }
                .listStyle(.inset)
            }

            if let error = store.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .sheet(item: $editor) { editorModel in
            MappingEditorView(
                model: editorModel,
                onSave: { mapping in
                    mappings.save(mapping, isNew: !editorModel.isEditing)
                    editor = nil
                },
                onCancel: { editor = nil }
            )
        }
    }

    private func runExport() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MouseMaster.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.export(to: url)
    }

    private func runImport(replace: Bool) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if replace {
            store.replaceConfiguration(from: url)
        } else {
            store.mergeConfiguration(from: url)
        }
    }
}

private struct MappingRow: View {
    let mapping: Mapping
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(get: { mapping.isEnabled }, set: { _ in onToggle() }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            Text(mapping.trigger.summary).font(.body.monospaced())
            Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.secondary)
            Text(mapping.action.summary).foregroundStyle(.secondary)

            Spacer()

            Button(action: onEdit) { Image(systemName: "pencil") }
                .buttonStyle(.borderless)
            Button(action: onDelete) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .foregroundStyle(.red)
        }
        .padding(.vertical, 2)
    }
}
