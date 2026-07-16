import SwiftUI

/// The app's Settings window, organized as tabs.
///
/// Grows a tab per milestone: Setup (onboarding, M1), Mappings (editor +
/// import/export, M4/M6), and Live Events (debug, M2).
public struct SettingsView: View {
    private let permissions: PermissionsViewModel
    private let liveEvents: LiveEventsViewModel
    private let configuration: ConfigurationStore
    private let mappings: MappingsViewModel

    public init(
        permissions: PermissionsViewModel,
        liveEvents: LiveEventsViewModel,
        configuration: ConfigurationStore,
        mappings: MappingsViewModel
    ) {
        self.permissions = permissions
        self.liveEvents = liveEvents
        self.configuration = configuration
        self.mappings = mappings
    }

    public var body: some View {
        TabView {
            SetupTab(permissions: permissions)
                .tabItem { Label("Setup", systemImage: "checklist") }

            ProfilesView(mappings: mappings, store: configuration)
                .padding()
                .tabItem { Label("Mappings", systemImage: "cursorarrow.click.2") }

            LiveEventsView(model: liveEvents, permissions: permissions)
                .padding()
                .tabItem { Label("Live Events", systemImage: "dot.radiowaves.left.and.right") }

            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 580, height: 480)
    }
}

/// Onboarding / identity tab: app title plus the permissions flow.
private struct SetupTab: View {
    let permissions: PermissionsViewModel

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Image(systemName: "cursorarrow.click.2")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                Text("Mouse Master")
                    .font(.title2.weight(.semibold))
            }

            PermissionsView(model: permissions)
            Spacer()
        }
        .padding(24)
    }
}
