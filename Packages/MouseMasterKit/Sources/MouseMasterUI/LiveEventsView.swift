import SwiftUI
import MouseMasterDomain

/// Debug surface showing a live, newest-first log of intercepted mouse events.
///
/// The tap runs app-wide (owned by `RemappingCoordinator`) whenever permissions
/// are ready, so this view just displays what flows through — it no longer
/// controls the tap. When permissions are missing it explains why nothing
/// appears.
public struct LiveEventsView: View {
    private let model: LiveEventsViewModel
    private let permissions: PermissionsViewModel

    public init(model: LiveEventsViewModel, permissions: PermissionsViewModel) {
        self.model = model
        self.permissions = permissions
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Live Events").font(.headline)
                Spacer()
                Button("Clear", action: model.clear)
                    .disabled(model.entries.isEmpty)
            }

            if !permissions.isReady {
                unavailable(
                    "Permissions required",
                    systemImage: "hand.raised",
                    message: "Grant Accessibility and Input Monitoring in Setup to see live events."
                )
            } else if model.entries.isEmpty {
                unavailable(
                    "Waiting for input",
                    systemImage: "cursorarrow.rays",
                    message: "Click a mouse button or scroll to see events appear here."
                )
            } else {
                List(model.entries) { entry in
                    EventRow(event: entry.event)
                }
                .listStyle(.inset)
            }
        }
        // Only observe while this debug view is visible — see LiveEventsViewModel.
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func unavailable(_ title: String, systemImage: String, message: String) -> some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text(message))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct EventRow: View {
    let event: MouseEvent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: event.symbolName)
                .foregroundStyle(.secondary)
                .frame(width: 20)
            Text(event.kind.label)
                .font(.body.monospaced())
            Spacer()
            if !event.modifiers.isEmpty {
                Text(event.modifiers.symbolString)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
