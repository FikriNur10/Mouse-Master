import Observation
import MouseMasterDomain

/// Presentation state for the launch-at-login toggle, shared by the Setup tab
/// and the menu-bar menu.
///
/// The toggle always shows what the system reports, never what was last
/// requested: after every change (and on `refresh()`) the status is re-read, so
/// a failed registration or a switch-off in System Settings is reflected
/// rather than leaving a stale "on".
@MainActor
@Observable
public final class LaunchAtLoginViewModel {
    public private(set) var status: LoginItemStatus
    /// Last registration error shown to the user, or `nil`.
    public private(set) var lastError: String?

    private let service: LoginItemService

    public init(service: LoginItemService) {
        self.service = service
        self.status = service.status()
    }

    /// Toggle state: on while registered, including registered-but-unapproved.
    public var isOn: Bool { status.isRegistered }

    /// The system can't manage a login item for this copy of the app.
    public var isAvailable: Bool { status != .unavailable }

    /// The user must still allow the login item in System Settings.
    public var needsApproval: Bool { status == .requiresApproval }

    public func setEnabled(_ enabled: Bool) {
        guard enabled != isOn else { return }
        do {
            try service.setEnabled(enabled)
            lastError = nil
        } catch {
            lastError = enabled
                ? "Couldn't enable launch at login: \(error.localizedDescription)"
                : "Couldn't disable launch at login: \(error.localizedDescription)"
        }
        refresh()
    }

    /// Re-reads the status from the system; picks up changes made in System
    /// Settings while the app was running.
    public func refresh() {
        status = service.status()
    }

    public func openSystemSettings() {
        service.openSystemSettings()
    }
}
