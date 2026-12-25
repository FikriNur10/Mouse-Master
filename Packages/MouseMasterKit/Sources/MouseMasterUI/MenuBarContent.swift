import SwiftUI
import AppKit

/// The contents of the menu-bar (status item) menu.
///
/// The Enable toggle is the global kill switch (the escape hatch referenced by
/// button remapping); a permission warning appears until setup is complete.
/// An indicator line shows which profile applies to the frontmost app.
public struct MenuBarContent: View {
    private let coordinator: RemappingCoordinator
    private let permissions: PermissionsViewModel
    private let launchAtLogin: LaunchAtLoginViewModel

    public init(
        coordinator: RemappingCoordinator,
        permissions: PermissionsViewModel,
        launchAtLogin: LaunchAtLoginViewModel
    ) {
        self.coordinator = coordinator
        self.permissions = permissions
        self.launchAtLogin = launchAtLogin
    }

    public var body: some View {
        Toggle("Enable Remapping", isOn: Binding(
            get: { coordinator.isEnabled },
            set: { coordinator.isEnabled = $0 }
        ))

        // Informational, not a command: a disabled item renders as grey text.
        Text("Active Profile: \(coordinator.activeProfileName)")

        Divider()

        if !permissions.isReady {
            Text("⚠ Permissions required")
            SettingsLink { Text("Finish Setup…") }
            Divider()
        }

        // Menu-style MenuBarExtra renders a Toggle as a checkmark item. The
        // unapproved state is spelled out in the title because a menu item
        // has no room for the Setup tab's explanatory caption.
        Toggle(
            launchAtLogin.needsApproval ? "Launch at Login (needs approval)" : "Launch at Login",
            isOn: Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.setEnabled($0) })
        )
        .disabled(!launchAtLogin.isAvailable)
        .onAppear { launchAtLogin.refresh() }

        SettingsLink { Text("Settings…") }
            .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button("Quit Mouse Master") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
