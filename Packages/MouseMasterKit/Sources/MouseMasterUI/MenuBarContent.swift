import SwiftUI
import AppKit

/// The contents of the menu-bar (status item) menu.
///
/// The Enable toggle is the global kill switch (the escape hatch referenced by
/// button remapping); a permission warning appears until setup is complete.
/// The active-profile indicator arrives with per-app profiles in Milestone 7.
public struct MenuBarContent: View {
    private let coordinator: RemappingCoordinator
    private let permissions: PermissionsViewModel

    public init(coordinator: RemappingCoordinator, permissions: PermissionsViewModel) {
        self.coordinator = coordinator
        self.permissions = permissions
    }

    public var body: some View {
        Toggle("Enable Remapping", isOn: Binding(
            get: { coordinator.isEnabled },
            set: { coordinator.isEnabled = $0 }
        ))

        Divider()

        if !permissions.isReady {
            Text("⚠ Permissions required")
            SettingsLink { Text("Finish Setup…") }
            Divider()
        }

        SettingsLink { Text("Settings…") }
            .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button("Quit Mouse Master") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
