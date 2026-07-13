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
