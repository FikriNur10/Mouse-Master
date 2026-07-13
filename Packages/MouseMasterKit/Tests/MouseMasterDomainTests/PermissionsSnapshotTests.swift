import Testing
@testable import MouseMasterDomain

@Suite("PermissionsSnapshot")
struct PermissionsSnapshotTests {

    // Happy path: everything required granted → ready, nothing missing.
    @Test("ready only when all required permissions are granted")
    func readyWhenAllGranted() {
        let snap = PermissionsSnapshot(statuses: [
            .accessibility: .granted,
            .inputMonitoring: .granted,
        ])
        #expect(snap.isReady)
        #expect(snap.missingRequired.isEmpty)
    }

    // Edge: a denied required permission blocks readiness and is reported.
    @Test("a denied required permission blocks readiness")
    func notReadyWhenDenied() {
        let snap = PermissionsSnapshot(statuses: [
            .accessibility: .granted,
            .inputMonitoring: .denied,
        ])
        #expect(!snap.isReady)
        #expect(snap.missingRequired == [.inputMonitoring])
    }

    // Edge: notDetermined also counts as missing (not just denied).
    @Test("notDetermined counts as missing")
    func notDeterminedIsMissing() {
        let snap = PermissionsSnapshot(statuses: [
            .accessibility: .notDetermined,
            .inputMonitoring: .granted,
        ])
        #expect(!snap.isReady)
        #expect(snap.missingRequired == [.accessibility])
    }

    // Edge: absent keys default to notDetermined; empty snapshot is fully missing.
    @Test("absent statuses default to notDetermined")
    func defaultsToNotDetermined() {
        let snap = PermissionsSnapshot(statuses: [:])
        #expect(snap.status(of: .accessibility) == .notDetermined)
        #expect(!snap.isReady)
        #expect(Set(snap.missingRequired) == Set(PermissionKind.required))
    }
}
