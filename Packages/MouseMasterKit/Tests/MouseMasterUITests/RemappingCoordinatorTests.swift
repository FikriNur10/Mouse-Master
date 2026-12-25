import Testing
import Foundation
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("RemappingCoordinator")
struct RemappingCoordinatorTests {

    final class MockEngine: RemappingEngine, @unchecked Sendable {
        private(set) var started = 0
        private(set) var stopped = 0
        private(set) var ruleUpdates = 0
        private(set) var lastEnabled: Bool?
        private(set) var lastRules: RuleEngine?
        func start() { started += 1 }
        func stop() { stopped += 1 }
        func updateRules(_ engine: RuleEngine) { ruleUpdates += 1; lastRules = engine }
        func setEnabled(_ isEnabled: Bool) { lastEnabled = isEnabled }
    }

    final class MockFrontmostAppProvider: FrontmostAppProviding, @unchecked Sendable {
        let bundleID: String?
        init(_ bundleID: String?) { self.bundleID = bundleID }
        func currentBundleIdentifier() -> String? { bundleID }
    }

    final class MockPermissionService: PermissionService, @unchecked Sendable {
        let ready: Bool
        init(ready: Bool) { self.ready = ready }
        func status(of kind: PermissionKind) -> PermissionStatus { ready ? .granted : .denied }
        func request(_ kind: PermissionKind) {}
        func openSystemSettings(for kind: PermissionKind) {}
    }

    final class MockRepository: ProfileRepository, @unchecked Sendable {
        let config: Configuration
        init(_ config: Configuration) { self.config = config }
        func load() throws -> Configuration { config }
        func save(_ configuration: Configuration) throws {}
        func export(_ configuration: Configuration, to url: URL) throws {}
        func importConfiguration(from url: URL) throws -> Configuration { config }
    }

    private func makeCoordinator(
        ready: Bool,
        config: Configuration = .makeDefault(),
        frontmost: String? = nil
    ) -> (RemappingCoordinator, MockEngine) {
        let engine = MockEngine()
        let permissions = PermissionsViewModel(service: MockPermissionService(ready: ready))
        let store = ConfigurationStore(repository: MockRepository(config))
        let coordinator = RemappingCoordinator(
            engine: engine,
            permissions: permissions,
            configuration: store,
            frontmostApp: MockFrontmostAppProvider(frontmost)
        )
        return (coordinator, engine)
    }

    @Test("starts the tap and pushes rules when ready")
    func startsWhenReady() {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.sync()
        #expect(engine.started == 1)
        #expect(engine.stopped == 0)
        #expect(engine.ruleUpdates == 1)
        #expect(engine.lastEnabled == true)
    }

    @Test("stops the tap when not ready")
    func stopsWhenNotReady() {
        let (coordinator, engine) = makeCoordinator(ready: false)
        coordinator.sync()
        #expect(engine.started == 0)
        #expect(engine.stopped == 1)
    }

    // The kill switch propagates immediately via didSet, not just on the next tick.
    @Test("toggling isEnabled propagates immediately")
    func togglePropagates() {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.isEnabled = false
        #expect(engine.lastEnabled == false)
    }

    // Per-app profiles: the frontmost app's rules layer over global.
    private var perAppConfig: Configuration {
        let trigger = Trigger.button(.extra(4), click: .single, modifiers: [])
        return Configuration(profiles: [
            Profile(name: "Global", scope: .global,
                    mappings: [Mapping(trigger: trigger, action: .system(.missionControl))]),
            Profile(name: "Safari", scope: .app(bundleIdentifier: "com.apple.Safari"),
                    mappings: [Mapping(trigger: trigger, action: .doNothing)]),
        ])
    }

    @Test("applies the app profile's rules for the frontmost app")
    func appProfileApplied() {
        let trigger = Trigger.button(.extra(4), click: .single, modifiers: [])
        let (coordinator, engine) = makeCoordinator(ready: true, config: perAppConfig, frontmost: "com.apple.Safari")
        coordinator.sync()
        #expect(engine.lastRules?.action(for: trigger) == .doNothing) // app wins over global
    }

    @Test("falls back to global when the frontmost app has no profile")
    func fallsBackToGlobal() {
        let trigger = Trigger.button(.extra(4), click: .single, modifiers: [])
        let (coordinator, engine) = makeCoordinator(ready: true, config: perAppConfig, frontmost: "com.unknown.App")
        coordinator.sync()
        #expect(engine.lastRules?.action(for: trigger) == .system(.missionControl))
    }
}

// MARK: - Lifecycle

extension RemappingCoordinatorTests {
    // The first reconciliation runs immediately, not after the 1s poll interval.
    @Test("activate reconciles immediately")
    func activateSyncsImmediately() async {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.activate()
        #expect(await waitUntil(timeout: .milliseconds(500)) { engine.ruleUpdates == 1 })
        #expect(engine.started == 1)
        coordinator.deactivate()
    }

    // A second activate must not spawn a second loop (which would double the
    // tick rate and fire a second immediate sync).
    @Test("activate is idempotent")
    func activateIsIdempotent() async {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.activate()
        coordinator.activate()
        #expect(await waitUntil { engine.ruleUpdates >= 1 })
        try? await Task.sleep(for: .milliseconds(100))
        #expect(engine.ruleUpdates == 1)
        coordinator.deactivate()
    }

    // Deactivating before the loop's first turn means it never syncs.
    @Test("deactivate before the first tick prevents any sync")
    func deactivateBeforeFirstTick() async {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.activate()
        coordinator.deactivate() // same actor turn: the loop task hasn't run yet
        try? await Task.sleep(for: .milliseconds(100))
        #expect(engine.ruleUpdates == 0)
    }

    // Waits past one poll interval (1s) to prove the running loop stops. Real
    // time instead of an injected clock: one ~1.3s test doesn't justify adding
    // a clock dependency to the production type.
    @Test("deactivate stops a running loop")
    func deactivateStopsLoop() async {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.activate()
        #expect(await waitUntil { engine.ruleUpdates == 1 })
        coordinator.deactivate()
        try? await Task.sleep(for: .milliseconds(1300))
        #expect(engine.ruleUpdates == 1)
    }

    @Test("activate after deactivate starts a fresh loop")
    func reactivate() async {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.activate()
        #expect(await waitUntil { engine.ruleUpdates == 1 })
        coordinator.deactivate()
        coordinator.activate()
        #expect(await waitUntil(timeout: .milliseconds(500)) { engine.ruleUpdates == 2 })
        coordinator.deactivate()
    }

    // Recording suppresses remapping even while the kill switch is on.
    @Test("recording disables remapping until it ends")
    func recordingSuppresses() {
        let (coordinator, engine) = makeCoordinator(ready: true)
        coordinator.isRecording = true
        #expect(engine.lastEnabled == false)
        coordinator.sync()
        #expect(engine.lastEnabled == false)
        coordinator.isRecording = false
        #expect(engine.lastEnabled == true)
    }
}

// MARK: - Active-profile indicator

extension RemappingCoordinatorTests {
    @Test("indicator shows the frontmost app's profile")
    func indicatorAppProfile() {
        let (coordinator, _) = makeCoordinator(ready: true, config: perAppConfig, frontmost: "com.apple.Safari")
        coordinator.sync()
        #expect(coordinator.activeProfileName == "Safari")
    }

    @Test("indicator shows Global when the app has no profile")
    func indicatorGlobal() {
        let (coordinator, _) = makeCoordinator(ready: true, config: perAppConfig, frontmost: "com.unknown.App")
        coordinator.sync()
        #expect(coordinator.activeProfileName == "Global")
    }

    @Test("indicator shows None when Global is off and no app profile applies")
    func indicatorNone() {
        let config = Configuration(profiles: [Profile(name: "Default", isEnabled: false)])
        let (coordinator, _) = makeCoordinator(ready: true, config: config, frontmost: nil)
        coordinator.sync()
        #expect(coordinator.activeProfileName == "None")
    }

    // A disabled app profile falls back, and the indicator must say so.
    @Test("indicator falls back to Global for a disabled app profile")
    func indicatorDisabledApp() {
        var config = perAppConfig
        config.profiles[1].isEnabled = false
        let (coordinator, _) = makeCoordinator(ready: true, config: config, frontmost: "com.apple.Safari")
        coordinator.sync()
        #expect(coordinator.activeProfileName == "Global")
    }
}
