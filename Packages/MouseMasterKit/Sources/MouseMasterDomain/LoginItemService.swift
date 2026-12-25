/// Whether the app is registered to launch when the user logs in.
public enum LoginItemStatus: Sendable, Equatable {
    /// Registered and allowed to launch at login.
    case enabled
    /// Not registered.
    case disabled
    /// Registered, but the user must allow it in System Settings → Login Items
    /// before it launches (also reported after the user switches it off there).
    case requiresApproval
    /// The system can't manage a login item for this copy of the app.
    case unavailable

    /// `true` when the app is registered, approved or not. Drives the toggle:
    /// an unapproved registration is still "on" from the user's point of view,
    /// and switching it off must unregister.
    public var isRegistered: Bool {
        self == .enabled || self == .requiresApproval
    }
}

/// Port for the launch-at-login registration.
///
/// The concrete adapter (`SystemLoginItemService`, in the Engine) wraps
/// `SMAppService.mainApp`; the UI depends only on this protocol so the toggle
/// logic is testable with a fake.
public protocol LoginItemService: Sendable {
    /// Current registration state, read from the system (never cached), so
    /// changes made in System Settings are reflected.
    func status() -> LoginItemStatus

    /// Registers (`true`) or unregisters (`false`) the app as a login item.
    func setEnabled(_ enabled: Bool) throws

    /// Opens System Settings → General → Login Items.
    func openSystemSettings()
}
