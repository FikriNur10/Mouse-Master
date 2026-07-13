import Testing
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("PermissionsViewModel")
struct PermissionsViewModelTests {

    /// In-memory fake `PermissionService`. `@unchecked Sendable` is acceptable
    /// here: the tests drive it single-threaded on the main actor.
    final class MockService: PermissionService, @unchecked Sendable {
        var statuses: [PermissionKind: PermissionStatus]
        private(set) var requested: [PermissionKind] = []
        private(set) var opened: [PermissionKind] = []

        init(_ statuses: [PermissionKind: PermissionStatus]) {
            self.statuses = statuses
        }

        func status(of kind: PermissionKind) -> PermissionStatus {
            statuses[kind] ?? .notDetermined
        }
        func request(_ kind: PermissionKind) { requested.append(kind) }
        func openSystemSettings(for kind: PermissionKind) { opened.append(kind) }
    }

    // Happy path: the view model starts from the service's snapshot.
    @Test("initial snapshot reflects the service")
    func initialSnapshot() {
        let vm = PermissionsViewModel(service: MockService([
            .accessibility: .granted,
            .inputMonitoring: .denied,
        ]))
        #expect(vm.snapshot.status(of: .accessibility) == .granted)
        #expect(vm.snapshot.status(of: .inputMonitoring) == .denied)
        #expect(!vm.isReady)
    }

    // Edge: refresh picks up an out-of-process grant change.
    @Test("refresh picks up changed status")
    func refreshUpdates() {
        let mock = MockService([.accessibility: .denied, .inputMonitoring: .denied])
        let vm = PermissionsViewModel(service: mock)
        #expect(!vm.isReady)

        mock.statuses = [.accessibility: .granted, .inputMonitoring: .granted]
        vm.refresh()
        #expect(vm.isReady)
    }

    // Edge: request is forwarded to the port (no synchronous status flip).
    @Test("request is forwarded to the service")
    func requestForwarded() {
        let mock = MockService([:])
        let vm = PermissionsViewModel(service: mock)
        vm.request(.accessibility)
        #expect(mock.requested == [.accessibility])
        // Requesting must not fabricate a grant.
        #expect(!vm.isReady)
    }

    // Edge: opening settings is forwarded to the port.
    @Test("open settings is forwarded to the service")
    func openForwarded() {
        let mock = MockService([:])
        let vm = PermissionsViewModel(service: mock)
        vm.openSettings(for: .inputMonitoring)
        #expect(mock.opened == [.inputMonitoring])
    }
}
