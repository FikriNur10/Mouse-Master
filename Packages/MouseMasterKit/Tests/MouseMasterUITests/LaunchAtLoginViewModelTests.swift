import Testing
import Foundation
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("LaunchAtLoginViewModel")
struct LaunchAtLoginViewModelTests {

    /// Fake that models the system: `setEnabled` moves `current` to
    /// `afterRegister` / `.disabled`, unless `failure` is set.
    final class MockService: LoginItemService, @unchecked Sendable {
        struct Failure: LocalizedError {
            var errorDescription: String? { "Operation not permitted" }
        }
        var current: LoginItemStatus
        var afterRegister: LoginItemStatus = .enabled
        var failure: Failure?
        private(set) var calls: [Bool] = []
        private(set) var openedSettings = 0

        init(_ current: LoginItemStatus) { self.current = current }

        func status() -> LoginItemStatus { current }
        func setEnabled(_ enabled: Bool) throws {
            calls.append(enabled)
            if let failure { throw failure }
            current = enabled ? afterRegister : .disabled
        }
        func openSystemSettings() { openedSettings += 1 }
    }

    @Test("off by default when the system reports not registered")
    func defaultOff() {
        let vm = LaunchAtLoginViewModel(service: MockService(.disabled))
        #expect(!vm.isOn)
        #expect(vm.isAvailable)
        #expect(!vm.needsApproval)
    }

    @Test("enabling registers and turns the toggle on")
    func enable() {
        let service = MockService(.disabled)
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(true)
        #expect(service.calls == [true])
        #expect(vm.isOn)
        #expect(vm.status == .enabled)
        #expect(vm.lastError == nil)
    }

    @Test("disabling unregisters")
    func disable() {
        let service = MockService(.enabled)
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(false)
        #expect(service.calls == [false])
        #expect(!vm.isOn)
    }

    // Registration can succeed but still need the user's OK; the toggle stays
    // on (it is registered) and the approval hint shows.
    @Test("registration pending approval stays on and flags approval")
    func requiresApproval() {
        let service = MockService(.disabled)
        service.afterRegister = .requiresApproval
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(true)
        #expect(vm.isOn)
        #expect(vm.needsApproval)

        vm.openSystemSettings()
        #expect(service.openedSettings == 1)
    }

    // Turning off a registered-but-unapproved item must still unregister.
    @Test("switching off while awaiting approval unregisters")
    func disableWhileAwaitingApproval() {
        let service = MockService(.requiresApproval)
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(false)
        #expect(service.calls == [false])
        #expect(!vm.isOn)
    }

    // The toggle must snap back to the system's truth, not the requested value.
    @Test("a failed registration reports the error and stays off")
    func failure() {
        let service = MockService(.disabled)
        service.failure = .init()
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(true)
        #expect(!vm.isOn)
        #expect(vm.lastError == "Couldn't enable launch at login: Operation not permitted")
    }

    @Test("a later success clears the previous error")
    func errorClears() {
        let service = MockService(.disabled)
        service.failure = .init()
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(true)
        service.failure = nil
        vm.setEnabled(true)
        #expect(vm.isOn)
        #expect(vm.lastError == nil)
    }

    // A redundant set (e.g. a SwiftUI binding echo) must not hit the system.
    @Test("setting the current value is a no-op")
    func redundantSet() {
        let service = MockService(.enabled)
        let vm = LaunchAtLoginViewModel(service: service)
        vm.setEnabled(true)
        #expect(service.calls.isEmpty)
    }

    @Test("refresh picks up a change made in System Settings")
    func refreshPicksUpExternalChange() {
        let service = MockService(.enabled)
        let vm = LaunchAtLoginViewModel(service: service)
        service.current = .requiresApproval // user switched it off in Login Items
        #expect(vm.isOn) // stale until refreshed
        vm.refresh()
        #expect(vm.needsApproval)
    }

    @Test("unavailable disables the control and reads as off")
    func unavailable() {
        let vm = LaunchAtLoginViewModel(service: MockService(.unavailable))
        #expect(!vm.isAvailable)
        #expect(!vm.isOn)
    }
}
