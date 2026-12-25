import SwiftUI

/// Launch-at-login toggle for the Setup tab, with the approval / unavailable
/// state spelled out in text beneath it.
struct LaunchAtLoginView: View {
    let model: LaunchAtLoginViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Launch at login", isOn: Binding(
                get: { model.isOn },
                set: { model.setEnabled($0) }
            ))
            .toggleStyle(.switch)
            .disabled(!model.isAvailable)

            if model.needsApproval {
                HStack(spacing: 6) {
                    Label("Allow Mouse Master in Login Items to finish.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Open Login Items…", action: model.openSystemSettings)
                        .buttonStyle(.link)
                }
                .font(.caption)
            } else if !model.isAvailable {
                Text("Launch at login isn't available for this copy of the app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = model.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Re-read on appear: the user may have changed it in System Settings.
        .onAppear { model.refresh() }
    }
}
