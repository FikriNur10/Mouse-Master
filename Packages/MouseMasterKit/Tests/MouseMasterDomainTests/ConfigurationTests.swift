import Testing
import Foundation
@testable import MouseMasterDomain

@Suite("Configuration")
struct ConfigurationTests {

    @Test("default is one empty global profile at the current schema")
    func makeDefault() {
        let config = Configuration.makeDefault()
        #expect(config.schemaVersion == Configuration.currentSchemaVersion)
        #expect(config.profiles.count == 1)
        #expect(config.profiles.first?.scope == .global)
        #expect(config.profiles.first?.mappings.isEmpty == true)
    }

    @Test("codable round-trip")
    func roundTrip() throws {
        let config = Configuration(profiles: [Profile(name: "A"), Profile(name: "B")])
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(Configuration.self, from: data) == config)
    }

    // Edge: a config from a newer build is rejected, not silently loaded.
    @Test("validated rejects a newer schema version")
    func rejectsNewer() {
        let future = Configuration(schemaVersion: Configuration.currentSchemaVersion + 1)
        #expect(throws: ConfigurationError.self) {
            try future.validated()
        }
    }

    @Test("validated accepts the current schema")
    func acceptsCurrent() throws {
        let config = Configuration.makeDefault()
        #expect(try config.validated() == config)
    }
}

@Suite("Configuration.activeMappings(forApp:)")
struct ConfigurationActiveMappingsTests {
    private let shared = Trigger.button(.extra(4), click: .single, modifiers: [])
    private let appOnly = Trigger.button(.extra(5), click: .single, modifiers: [])
    private let globalOnly = Trigger.scroll(.left, modifiers: [])

    private func config(appEnabled: Bool = true) -> Configuration {
        Configuration(profiles: [
            Profile(name: "Global", scope: .global, mappings: [
                Mapping(trigger: shared, action: .system(.missionControl)),
                Mapping(trigger: globalOnly, action: .doNothing),
            ]),
            Profile(
                name: "Safari",
                scope: .app(bundleIdentifier: "com.apple.Safari"),
                isEnabled: appEnabled,
                mappings: [
                    Mapping(trigger: shared, action: .system(.spaceLeft)),
                    Mapping(trigger: appOnly, action: .doNothing),
                ]
            ),
        ])
    }

    private func action(_ mappings: [Mapping], for trigger: Trigger) -> Action? {
        CompiledRuleSet(mappings: mappings).action(for: trigger)
    }

    @Test("nil bundle id returns global mappings only")
    func nilIsGlobal() {
        let m = config().activeMappings(forApp: nil)
        #expect(action(m, for: shared) == .system(.missionControl))
        #expect(action(m, for: appOnly) == nil)
    }

    // Happy path: the frontmost app's profile layers over global.
    @Test("app profile overrides global on shared triggers and adds its own")
    func appOverridesAndAdds() {
        let m = config().activeMappings(forApp: "com.apple.Safari")
        #expect(action(m, for: shared) == .system(.spaceLeft)) // app wins
        #expect(action(m, for: appOnly) == .doNothing)         // app-only added
        #expect(action(m, for: globalOnly) == .doNothing)      // non-conflicting global kept
    }

    // A global rule shadowed by an app rule is by design — not a conflict warning.
    @Test("cross-scope override is not flagged as a conflict")
    func noFalseConflict() {
        let m = config().activeMappings(forApp: "com.apple.Safari")
        #expect(CompiledRuleSet(mappings: m).conflicts.isEmpty)
    }

    // Edge: an app with no matching profile falls back to global.
    @Test("a different frontmost app falls back to global")
    func unknownAppFallsBack() {
        let m = config().activeMappings(forApp: "com.other.App")
        #expect(action(m, for: shared) == .system(.missionControl))
        #expect(action(m, for: appOnly) == nil)
    }

    // Edge: a disabled app profile is ignored, global still applies.
    @Test("a disabled app profile is ignored")
    func disabledAppIgnored() {
        let m = config(appEnabled: false).activeMappings(forApp: "com.apple.Safari")
        #expect(action(m, for: shared) == .system(.missionControl))
        #expect(action(m, for: appOnly) == nil)
    }
}

@Suite("Configuration merge")
struct ConfigurationMergeTests {
    private func profile(_ name: String, id: UUID) -> Profile { Profile(id: id, name: name) }

    @Test("non-colliding profiles are appended")
    func appendsNew() {
        let a = Configuration(profiles: [profile("A", id: UUID())])
        let b = Configuration(profiles: [profile("B", id: UUID())])
        #expect(a.merging(b, strategy: .takeImported).profiles.count == 2)
    }

    // Edge: keepExisting retains the original on an id collision.
    @Test("collision + keepExisting retains the original")
    func keepExisting() {
        let id = UUID()
        let merged = Configuration(profiles: [profile("Original", id: id)])
            .merging(Configuration(profiles: [profile("Imported", id: id)]), strategy: .keepExisting)
        #expect(merged.profiles.count == 1)
        #expect(merged.profiles.first?.name == "Original")
    }

    // Edge: takeImported replaces on an id collision.
    @Test("collision + takeImported replaces")
    func takeImported() {
        let id = UUID()
        let merged = Configuration(profiles: [profile("Original", id: id)])
            .merging(Configuration(profiles: [profile("Imported", id: id)]), strategy: .takeImported)
        #expect(merged.profiles.count == 1)
        #expect(merged.profiles.first?.name == "Imported")
    }

    // Edge: collisions are detectable up front for a preview.
    @Test("colliding ids are detectable")
    func detectsCollisions() {
        let id = UUID()
        let a = Configuration(profiles: [profile("A", id: id)])
        let b = Configuration(profiles: [profile("B", id: id), profile("C", id: UUID())])
        #expect(a.collidingProfileIDs(with: b) == [id])
    }
}
