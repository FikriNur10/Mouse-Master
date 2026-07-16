import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MouseMasterDomain

/// Add/edit-mapping sheet: record a trigger, choose an action, save.
struct MappingEditorView: View {
    @Bindable var model: MappingEditorViewModel
    let onSave: (Mapping) -> Void
    let onCancel: () -> Void

    // A small fixed set offered for "Remap to Button" (MouseButton isn't
    // enumerable because of `.extra(Int)`).
    private let buttonChoices: [MouseButton] = [.left, .right, .middle, .extra(3), .extra(4), .extra(5)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.isEditing ? "Edit Mapping" : "New Mapping")
                .font(.headline)

            GroupBox("Trigger") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(model.effectiveTrigger?.summary ?? "Not set")
                            .font(.body.monospaced())
                            .foregroundStyle(model.effectiveTrigger == nil ? .secondary : .primary)
                        Spacer()
                        if model.isRecording {
                            Text("Press a button or scroll…").foregroundStyle(.secondary)
                            Button("Cancel", action: model.cancelRecording)
                        } else {
                            Button(model.trigger == nil ? "Record" : "Re-record", action: model.startRecording)
                        }
                    }
                    // Qualifier applies to buttons only (scroll can't be held/flicked).
                    if model.isButtonTrigger {
                        Picker("Kind", selection: $model.triggerKind) {
                            ForEach(TriggerKind.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        if model.triggerKind == .gesture {
                            Picker("Direction", selection: $model.gestureDirection) {
                                ForEach(ScrollDirection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                        }
                    }
                }
                .padding(6)
            }

            GroupBox("Action") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Type", selection: $model.actionKind) {
                        ForEach(ActionKind.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    actionFields
                }
                .padding(6)
            }

            HStack {
                Button("Cancel", role: .cancel, action: onCancel)
                Spacer()
                Button("Save") {
                    if let mapping = model.buildMapping() { onSave(mapping) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.isValid)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onDisappear { model.cancelRecording() }
    }

    @ViewBuilder private var actionFields: some View {
        switch model.actionKind {
        case .keystroke:
            KeystrokeRecorder(keystroke: $model.keystroke).frame(height: 28)
        case .launchApp:
            HStack {
                TextField("Bundle identifier", text: $model.bundleIdentifier)
                Button("Choose App…", action: chooseApp)
            }
        case .openURL:
            TextField("https://…", text: $model.urlString)
        case .runShortcut:
            TextField("Shortcut name", text: $model.shortcutName)
        case .system:
            Picker("Action", selection: $model.systemAction) {
                ForEach(SystemAction.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        case .remapButton:
            Picker("Button", selection: $model.targetButton) {
                ForEach(buttonChoices, id: \.self) { Text($0.description).tag($0) }
            }
        case .doNothing:
            Text("Consumes the input and does nothing.")
                .foregroundStyle(.secondary)
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK,
              let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        model.bundleIdentifier = bundleID
    }
}
