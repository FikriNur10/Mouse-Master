import Observation
import MouseMasterDomain

/// Presentation state for the permissions / onboarding flow.
///
/// MVVM view model: `@MainActor`-isolated, `@Observable`, and dependent only on
/// the `PermissionService` *port* — it never imports SwiftUI or touches TCC
/// directly. That keeps it unit-testable with a fake service (see the UI tests)
/// and keeps the view a thin projection of this state.
@MainActor
@Observable
public final class PermissionsViewModel {
    /// The latest known state of every permission.
    public private(set) var snapshot: PermissionsSnapshot

    private let service: PermissionService

    public init(service: PermissionService) {
        self.service = service
        self.snapshot = service.snapshot()
    }

    /// `true` when every required permission is granted — the gate the engine
    /// will check before starting in later milestones.
    public var isReady: Bool { snapshot.isReady }

    /// Re-reads current state from the system. Cheap; called on a poll and when
    /// the app returns to the foreground, since grants change out-of-process.
    public func refresh() {
        snapshot = service.snapshot()
    }

    /// Kicks off the native request flow for `kind`. Status does not flip
    /// synchronously, so `refresh()` (via the poll) reflects the result.
    public func request(_ kind: PermissionKind) {
        service.request(kind)
    }

    /// Opens the relevant System Settings pane for `kind`.
    public func openSettings(for kind: PermissionKind) {
        service.openSystemSettings(for: kind)
    }
}
