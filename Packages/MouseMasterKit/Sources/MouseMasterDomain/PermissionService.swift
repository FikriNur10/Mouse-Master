/// Port for querying and requesting macOS privacy permissions.
///
/// This is the seam between the app's logic and TCC. The Domain and
/// Presentation layers depend only on this protocol; the concrete adapter
/// (`SystemPermissionService`, in the platform layer) is the only code that
/// touches `AXIsProcessTrusted`, `IOHIDCheckAccess`, and System Settings. Tests
/// inject a fake conformer, so the onboarding flow is verifiable with no real
/// permission state involved.
public protocol PermissionService: Sendable {
    /// The current grant state of a single permission. Cheap; safe to poll.
    func status(of kind: PermissionKind) -> PermissionStatus

    /// Triggers the native request flow for `kind` (system prompt where the
    /// API supports one). The result is not synchronous — callers refresh
    /// status afterwards rather than expecting an immediate flip.
    func request(_ kind: PermissionKind)

    /// Opens the System Settings pane where the user grants `kind` — the
    /// reliable path once a permission has been denied and no prompt reappears.
    func openSystemSettings(for kind: PermissionKind)
}

public extension PermissionService {
    /// A full snapshot across every `PermissionKind`, derived from `status(of:)`.
    /// Conformers get this for free and only implement the three primitives.
    func snapshot() -> PermissionsSnapshot {
        PermissionsSnapshot(
            statuses: Dictionary(
                uniqueKeysWithValues: PermissionKind.allCases.map { ($0, status(of: $0)) }
            )
        )
    }
}
