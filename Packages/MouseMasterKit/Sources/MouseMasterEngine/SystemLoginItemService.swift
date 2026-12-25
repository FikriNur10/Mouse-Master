import ServiceManagement
import MouseMasterDomain

/// The real macOS adapter for `LoginItemService`, over `SMAppService.mainApp`.
///
/// `SMAppService` rather than a bundled helper or the deprecated
/// `SMLoginItemSetEnabled`: the app itself is the login item, and the system's
/// Login Items pane shows it under the app's own name. Stateless translation
/// only; verified by running a signed build, since registration depends on
/// live system state a unit test can't fake.
public struct SystemLoginItemService: LoginItemService {
    public init() {}

    public func status() -> LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .notRegistered: .disabled
        case .requiresApproval: .requiresApproval
        case .notFound: .unavailable
        @unknown default: .unavailable
        }
    }

    public func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    public func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
