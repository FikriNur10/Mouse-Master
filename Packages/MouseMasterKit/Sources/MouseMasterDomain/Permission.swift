/// A macOS privacy permission that Mouse Master depends on.
///
/// Kept in the Domain layer as a plain, framework-free value so permission
/// *state* and *readiness* logic can be reasoned about and unit-tested without
/// touching TCC or the real system. The concrete checks live behind the
/// `PermissionService` port, implemented in the platform layer.
public enum PermissionKind: String, CaseIterable, Sendable {
    /// Required to create an *active* event tap that can modify/consume events.
    case accessibility
    /// Required to listen to HID-level mouse/keyboard input (macOS 10.15+).
    case inputMonitoring
    // No `automation` (Apple Events) case: no action sends Apple Events —
    // shortcuts run via the `shortcuts://` URL scheme instead.
}

public extension PermissionKind {
    /// The permissions the app cannot operate without. The event engine must
    /// not start until every one of these is `.granted`.
    static var required: [PermissionKind] { [.accessibility, .inputMonitoring] }
}

/// The grant state of a single permission.
///
/// `notDetermined` covers both "never requested" and "can't tell" — some macOS
/// APIs (e.g. Accessibility) cannot distinguish a denial from a first run, so
/// we collapse those into one non-granted state and let the UI drive the user
/// to System Settings either way.
public enum PermissionStatus: Sendable, Equatable {
    case granted
    case denied
    case notDetermined
}

/// An immutable, comparable view of every permission's current state.
///
/// This is the unit the UI renders and the engine gates on. Being a value type
/// with pure derived properties (`isReady`, `missingRequired`) keeps the
/// "are we good to go?" decision fully testable.
public struct PermissionsSnapshot: Sendable, Equatable {
    public let statuses: [PermissionKind: PermissionStatus]

    public init(statuses: [PermissionKind: PermissionStatus]) {
        self.statuses = statuses
    }

    /// The status of `kind`, defaulting to `.notDetermined` when absent.
    public func status(of kind: PermissionKind) -> PermissionStatus {
        statuses[kind] ?? .notDetermined
    }

    /// `true` only when every required permission is granted.
    public var isReady: Bool {
        PermissionKind.required.allSatisfy { status(of: $0) == .granted }
    }

    /// The required permissions still needing action, in canonical order.
    public var missingRequired: [PermissionKind] {
        PermissionKind.required.filter { status(of: $0) != .granted }
    }
}
