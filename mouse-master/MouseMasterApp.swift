import SwiftUI
import MouseMasterUI

/// Application entry point.
///
/// Mouse Master runs as a menu-bar *agent* — `LSUIElement` is set in the build
/// settings, so there is no Dock icon and no main window. The `MenuBarExtra`
/// scene is the app's primary surface, and the `Settings` scene provides the
/// on-demand window that currently hosts onboarding.
///
/// `CompositionRoot` owns app-wide dependencies and is held in `@State` so it
/// survives `App` value re-creation; both scenes share its one view model.
@main
struct MouseMasterApp: App {
    @State private var root = CompositionRoot()

    var body: some Scene {
        MenuBarExtra("Mouse Master", systemImage: "cursorarrow.click") {
            MenuBarContent(
                coordinator: root.remappingCoordinator,
                permissions: root.permissionsViewModel,
                launchAtLogin: root.launchAtLoginViewModel
            )
        }

        Settings {
            SettingsView(
                permissions: root.permissionsViewModel,
                liveEvents: root.liveEventsViewModel,
                configuration: root.configurationStore,
                mappings: root.mappingsViewModel,
                launchAtLogin: root.launchAtLoginViewModel
            )
        }
    }
}
