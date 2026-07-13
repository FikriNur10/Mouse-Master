import SwiftUI
import AppKit
import MouseMasterDomain

/// Onboarding surface listing each required permission with its status and the
/// action to grant it. Reads its state from `PermissionsViewModel`.
///
/// Grants happen out-of-process (the user flips a switch in System Settings),
/// so the view refreshes on a light poll while visible and whenever the app
/// returns to the foreground — the status updates without the user clicking
/// "re-check".
public struct PermissionsView: View {
    private let model: PermissionsViewModel

    public init(model: PermissionsViewModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Permissions")
                .font(.headline)
            Text("Mouse Master needs these macOS permissions to read and remap mouse input. Nothing works until they are granted.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(PermissionKind.required, id: \.self) { kind in
                PermissionRow(
                    kind: kind,
                    status: model.snapshot.status(of: kind),
                    onGrant: { model.request(kind) },
                    onOpenSettings: { model.openSettings(for: kind) }
                )
            }

            // The Input Monitoring grant state is cached inside our own process
            // by IOKit HID, so a grant made while the app is running never shows
            // up here. Surface a quit-and-relaunch affordance whenever that
            // permission is still non-granted, with copy that explains *why*
            // this button exists (so the user doesn't assume something is
            // broken when they've already flipped the toggle).
            if model.snapshot.status(of: .inputMonitoring) != .granted {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Already granted Input Monitoring in System Settings?")
                        .font(.callout.weight(.medium))
                    Text("macOS caches this permission per-app-launch — Mouse Master needs to restart to see the change.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Quit & Relaunch Mouse Master", action: AppRelaunch.quitAndRelaunch)
                        .controlSize(.small)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            HStack {
                if model.isReady {
                    Label("All set", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                        .font(.callout.weight(.medium))
                }
                Spacer()
                Button("Re-check", action: model.refresh)
            }
            .padding(.top, 2)
        }
        // A short poll while this view is on screen: grants change out-of-process,
        // and `.task` is auto-cancelled when the view disappears, so there is no
        // lingering timer to manage.
        .task {
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        // Immediate refresh when the user tabs back from System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
    }
}

/// A single permission's row: status icon + label, rationale, and grant actions.
private struct PermissionRow: View {
    let kind: PermissionKind
    let status: PermissionStatus
    let onGrant: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: status.symbolName)
                .foregroundStyle(status.tint)
                .font(.title3)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(kind.displayTitle)
                    .font(.body.weight(.medium))
                Text(kind.rationale)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 4) {
                Text(status.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(status.tint)
                if status != .granted {
                    Button("Grant", action: onGrant)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    Button("Open Settings", action: onOpenSettings)
                        .buttonStyle(.link)
                        .controlSize(.small)
                }
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }
}
