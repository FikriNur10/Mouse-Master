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

@Suite("Configuration import preview")
struct ImportPreviewTests {
    private let safari = ProfileScope.app(bundleIdentifier: "com.apple.Safari")

    @Test("new profiles are listed as added, with no review needed")
    func cleanAdd() {
        let current = Configuration(profiles: [Profile(name: "Default")])
        let imported = Configuration(profiles: [Profile(name: "Safari", scope: safari)])
        let preview = current.importPreview(of: imported)
        #expect(preview.added.map(\.name) == ["Safari"])
        #expect(preview.conflicts.isEmpty)
        #expect(preview.duplicateScopes.isEmpty)
        #expect(!preview.needsReview)
    }

    @Test("same-id profiles are conflicts pairing both sides")
    func idConflict() {
        let mine = Profile(name: "Mine", scope: safari)
        var theirs = mine
        theirs.name = "Theirs"
        let preview = Configuration(profiles: [mine]).importPreview(of: Configuration(profiles: [theirs]))
        #expect(preview.conflicts == [.init(existing: mine, imported: theirs)])
        #expect(preview.added.isEmpty)
        #expect(preview.needsReview)
    }

    // The cross-Mac case: every install has its own global profile id, so a
    // by-id merge would append a second Global. The preview must flag it.
    @Test("a new-id profile for an existing scope is flagged as a duplicate")
    func duplicateScope() {
        let current = Configuration(profiles: [
            Profile(name: "Default"),
            Profile(name: "Safari", scope: safari),
        ])
        let imported = Configuration(profiles: [
            Profile(name: "Default"),
            Profile(name: "Safari 2", scope: safari),
            Profile(name: "Music", scope: .app(bundleIdentifier: "com.apple.Music")),
        ])
        let preview = current.importPreview(of: imported)
        #expect(preview.added.count == 3)
        #expect(Set(preview.duplicateScopes.map(\.name)) == ["Default", "Safari 2"])
        #expect(preview.needsReview)
    }

    @Test("importing an empty configuration previews nothing")
    func emptyImport() {
        let preview = Configuration.makeDefault().importPreview(of: Configuration(profiles: []))
        #expect(preview.added.isEmpty && preview.conflicts.isEmpty && !preview.needsReview)
    }

    // The preview must describe exactly what merging does.
    @Test("preview agrees with merging")
    func previewMatchesMerge() {
        let mine = Profile(name: "Mine")
        var theirs = mine
        theirs.name = "Theirs"
        let current = Configuration(profiles: [mine])
        let imported = Configuration(profiles: [theirs, Profile(name: "New", scope: safari)])
        let preview = current.importPreview(of: imported)
        let merged = current.merging(imported, strategy: .keepExisting)
        #expect(merged.profiles.count == current.profiles.count + preview.added.count)
    }
}

@Suite("Configuration active profile")
struct ActiveProfileTests {
    private let safari = ProfileScope.app(bundleIdentifier: "com.apple.Safari")

    @Test("finds the enabled profile for the app")
    func findsAppProfile() {
        let config = Configuration(profiles: [Profile(name: "Default"), Profile(name: "Safari", scope: safari)])
        #expect(config.activeAppProfile(forApp: "com.apple.Safari")?.name == "Safari")
    }

    @Test("skips a disabled app profile")
    func skipsDisabled() {
        let config = Configuration(profiles: [Profile(name: "Safari", scope: safari, isEnabled: false)])
        #expect(config.activeAppProfile(forApp: "com.apple.Safari") == nil)
    }

    // Disabled first, enabled second: the enabled one applies.
    @Test("a later enabled duplicate wins over a disabled one")
    func enabledDuplicate() {
        let config = Configuration(profiles: [
            Profile(name: "Old", scope: safari, isEnabled: false),
            Profile(name: "New", scope: safari),
        ])
        #expect(config.activeAppProfile(forApp: "com.apple.Safari")?.name == "New")
    }

    @Test("no app or unknown app has no app profile")
    func noApp() {
        let config = Configuration(profiles: [Profile(name: "Safari", scope: safari)])
        #expect(config.activeAppProfile(forApp: nil) == nil)
        #expect(config.activeAppProfile(forApp: "com.unknown") == nil)
    }

    @Test("hasActiveGlobalProfile tracks the global switch")
    func globalSwitch() {
        #expect(Configuration(profiles: [Profile(name: "Default")]).hasActiveGlobalProfile)
        #expect(!Configuration(profiles: [Profile(name: "Default", isEnabled: false)]).hasActiveGlobalProfile)
        #expect(!Configuration(profiles: [Profile(name: "Safari", scope: safari)]).hasActiveGlobalProfile)
    }
}
