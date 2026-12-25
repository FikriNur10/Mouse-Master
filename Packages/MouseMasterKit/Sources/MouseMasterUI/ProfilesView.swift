import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MouseMasterDomain

/// The Mappings tab: a profile picker (Global or one app), the selected
/// profile's editable mapping list, plus import/export.
///
/// Add/edit open the `MappingEditorView` sheet (with the trigger recorder);
/// toggle/delete act in place. Every change saves and is picked up live by the
/// coordinator.
public struct ProfilesView: View {
    private let mappings: MappingsViewModel
    private let store: ConfigurationStore

    @State private var editor: MappingEditorViewModel?
    @State private var pendingMerge: ConfigurationStore.PendingMerge?

    public init(mappings: MappingsViewModel, store: ConfigurationStore) {
        self.mappings = mappings
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ProfilePicker(mappings: mappings)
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

            if let selected = mappings.selectedProfile, !selected.isEnabled {
                Label(offDescription(for: selected), systemImage: "pause.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if mappings.mappings.isEmpty {
                ContentUnavailableView(
                    "No mappings",
                    systemImage: "cursorarrow.click.badge.clock",
                    description: Text(emptyDescription)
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
        .sheet(item: $pendingMerge) { pending in
            MergeReviewView(
                preview: pending.preview,
                onMerge: { strategy in
                    store.merge(pending, strategy: strategy)
                    pendingMerge = nil
                },
                onCancel: { pendingMerge = nil }
            )
        }
    }

    private var emptyDescription: String {
        guard let profile = mappings.selectedProfile, !profile.isGlobal else {
            return "Add a mapping to remap a mouse button or scroll."
        }
        // App profiles layer over Global, so an empty one changes nothing.
        return "Add a mapping that applies only while \(profile.title) is in front. Global mappings still apply."
    }

    private func offDescription(for profile: ProfileOption) -> String {
        profile.isGlobal
            ? "Global is off: its mappings don't apply in any app."
            : "This profile is off: \(profile.title) uses the Global mappings."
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
        } else if let pending = store.prepareMerge(from: url) {
            // Prompt only when there is a conflict to resolve or a duplicate to
            // warn about; a clean merge of new profiles needs no decision.
            if pending.preview.needsReview {
                pendingMerge = pending
            } else {
                store.merge(pending, strategy: .takeImported)
            }
        }
    }
}

/// "Profile: [Global ▾]" — a menu listing Global and every app profile, plus
/// adding an app profile and removing the selected one.
///
/// A `Menu` wrapping an inline `Picker` rather than a plain `Picker`: a picker
/// can only hold selectable values, and the add/remove commands belong in the
/// same popup.
private struct ProfilePicker: View {
    let mappings: MappingsViewModel

    var body: some View {
        HStack(spacing: 6) {
            Text("Profile:").font(.headline)
            Menu {
                Picker("Profile", selection: Binding(
                    get: { mappings.selectedProfile?.id },
                    set: { mappings.selectedProfileID = $0 }
                )) {
                    ForEach(mappings.profiles) { option in
                        // "(off)" in words: the popup has no room for a switch.
                        Text(option.isEnabled ? option.title : "\(option.title) (off)")
                            .tag(Optional(option.id))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()

                Divider()
                Button("Add App Profile…", action: chooseApp)
                if let selected = mappings.selectedProfile, !selected.isGlobal {
                    Button("Remove “\(selected.title)” Profile", role: .destructive) {
                        mappings.deleteSelectedProfile()
                    }
                }
            } label: {
                Text(mappings.selectedProfile?.title ?? "Global")
            }
            .fixedSize()
            .help(mappings.selectedProfile?.bundleIdentifier ?? "Applies in every app")

            if let selected = mappings.selectedProfile {
                Toggle("Enabled", isOn: Binding(
                    get: { selected.isEnabled },
                    set: { mappings.setSelectedProfileEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .help("Turn this profile's mappings on or off")
            }
        }
    }

    /// Picks an application bundle and adds a profile for it. Selecting an app
    /// that already has a profile just switches to it.
    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add Profile"
        guard panel.runModal() == .OK,
              let url = panel.url,
              let bundle = Bundle(url: url),
              let bundleIdentifier = bundle.bundleIdentifier
        else { return }
        // Info.plist name first (what the menu bar shows), then the file name.
        let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        mappings.addAppProfile(bundleIdentifier: bundleIdentifier, name: name)
    }
}

/// Review sheet for a merge import: lists what will be added, asks how to
/// resolve profiles that exist on both sides, and warns about profiles that
/// would duplicate an existing scope.
private struct MergeReviewView: View {
    let preview: ImportPreview
    let onMerge: (MergeStrategy) -> Void
    let onCancel: () -> Void

    // Keep-mine is the default: the non-destructive choice.
    @State private var strategy: MergeStrategy = .keepExisting

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Review Import").font(.title3.weight(.semibold))

            if !preview.added.isEmpty {
                section("Will be added", names: preview.added.map(Self.title))
            }

            if !preview.conflicts.isEmpty {
                section("Already exist (\(preview.conflicts.count))",
                        names: preview.conflicts.map { Self.title($0.existing) })
                Picker("For these profiles", selection: $strategy) {
                    Text("Keep mine").tag(MergeStrategy.keepExisting)
                    Text("Use imported").tag(MergeStrategy.takeImported)
                }
                .pickerStyle(.radioGroup)
            }

            if !preview.duplicateScopes.isEmpty {
                Label {
                    Text("You already have a profile for \(ListFormatter.localizedString(byJoining: preview.duplicateScopes.map(Self.title))). The imported one will be added alongside it, and only the first enabled one applies.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Merge") { onMerge(strategy) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func section(_ title: String, names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(names.joined(separator: ", "))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Global" for the global scope (its stored name is usually "Default"),
    /// the profile's name for app scopes.
    private static func title(_ profile: Profile) -> String {
        profile.scope == .global ? "Global" : profile.name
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
