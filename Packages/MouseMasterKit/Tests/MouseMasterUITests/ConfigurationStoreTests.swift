import Testing
import Foundation
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("ConfigurationStore")
struct ConfigurationStoreTests {

    /// In-memory fake repository. `toImport == nil` makes import throw.
    final class MockRepository: ProfileRepository, @unchecked Sendable {
        var stored: Configuration
        private(set) var saved: [Configuration] = []
        var toImport: Configuration?

        init(_ stored: Configuration) { self.stored = stored }

        func load() throws -> Configuration { stored }
        func save(_ configuration: Configuration) throws {
            saved.append(configuration)
            stored = configuration
        }
        func export(_ configuration: Configuration, to url: URL) throws {}
        func importConfiguration(from url: URL) throws -> Configuration {
            guard let toImport else {
                throw ConfigurationError.unsupportedSchemaVersion(found: 99, supported: 1)
            }
            return toImport
        }
    }

    private let dummyURL = URL(fileURLWithPath: "/tmp/x.json")

    @Test("loads the repository's configuration at init")
    func loadsAtInit() {
        let store = ConfigurationStore(repository: MockRepository(
            Configuration(profiles: [Profile(name: "A")])
        ))
        #expect(store.profiles.map(\.name) == ["A"])
        #expect(store.lastError == nil)
    }

    @Test("replace adopts the imported config and saves")
    func replaceAndSave() {
        let repo = MockRepository(.makeDefault())
        repo.toImport = Configuration(profiles: [Profile(name: "Imported")])
        let store = ConfigurationStore(repository: repo)

        store.replaceConfiguration(from: dummyURL)
        #expect(store.profiles.map(\.name) == ["Imported"])
        #expect(repo.saved.count == 1)
    }

    @Test("merge appends imported profiles and saves")
    func mergeAndSave() throws {
        let repo = MockRepository(Configuration(profiles: [Profile(name: "Existing")]))
        repo.toImport = Configuration(profiles: [Profile(name: "New")])
        let store = ConfigurationStore(repository: repo)

        let pending = store.prepareMerge(from: dummyURL)
        #expect(repo.saved.isEmpty) // preparing changes nothing
        store.merge(try #require(pending), strategy: .takeImported)
        #expect(Set(store.profiles.map(\.name)) == ["Existing", "New"])
        #expect(repo.saved.count == 1)
    }

    // Edge: a failing import records an error and leaves config untouched.
    @Test("import failure surfaces an error and does not save")
    func importFailure() {
        let repo = MockRepository(.makeDefault())
        repo.toImport = nil // triggers throw
        let store = ConfigurationStore(repository: repo)

        store.replaceConfiguration(from: dummyURL)
        #expect(store.lastError != nil)
        #expect(repo.saved.isEmpty)
    }

    // Mapping CRUD on the global profile, each persisting through the repo.
    @Test("add / update / toggle / delete mapping on the global profile")
    func mappingMutations() {
        let store = ConfigurationStore(repository: MockRepository(.makeDefault()))
        let mapping = Mapping(
            trigger: .button(.extra(4), click: .single, modifiers: []),
            action: .doNothing
        )

        store.addMapping(mapping)
        #expect(store.globalMappings.contains(mapping))

        var updated = mapping
        updated.action = .system(.mute)
        store.updateMapping(updated)
        #expect(store.globalMappings.first { $0.id == mapping.id }?.action == .system(.mute))

        store.toggleMapping(id: mapping.id)
        #expect(store.globalMappings.first { $0.id == mapping.id }?.isEnabled == false)

        store.deleteMapping(id: mapping.id)
        #expect(!store.globalMappings.contains { $0.id == mapping.id })
    }
}

/// Repository whose operations can each be made to throw, for the store's
/// error paths. Separate from `MockRepository` so the existing happy-path
/// fake stays trivial.
final class FailingRepository: ProfileRepository, @unchecked Sendable {
    struct Failure: Error, CustomStringConvertible {
        var description: String { "disk on fire" }
    }

    var failLoad = false
    var failSave = false
    var failExport = false
    var stored: Configuration
    private(set) var saveCount = 0
    private(set) var exported: [(Configuration, URL)] = []

    init(_ stored: Configuration = .makeDefault()) { self.stored = stored }

    func load() throws -> Configuration {
        if failLoad { throw Failure() }
        return stored
    }
    func save(_ configuration: Configuration) throws {
        if failSave { throw Failure() }
        saveCount += 1
        stored = configuration
    }
    func export(_ configuration: Configuration, to url: URL) throws {
        if failExport { throw Failure() }
        exported.append((configuration, url))
    }
    func importConfiguration(from url: URL) throws -> Configuration { stored }
}

extension ConfigurationStoreTests {
    // An unreadable store must not leave the app without a config.
    @Test("load failure falls back to the default config and reports the error")
    func loadFailureFallsBack() {
        let repo = FailingRepository(Configuration(profiles: [Profile(name: "Never seen")]))
        repo.failLoad = true
        let store = ConfigurationStore(repository: repo)

        #expect(store.profiles.map(\.name) == ["Default"])
        #expect(store.profiles.map(\.scope) == [.global])
        #expect(store.lastError?.hasPrefix("Couldn't load configuration") == true)
        #expect(store.lastError?.contains("disk on fire") == true)
    }

    @Test("save failure reports the error but keeps the in-memory change")
    func saveFailureKeepsChange() {
        let repo = FailingRepository()
        repo.failSave = true
        let store = ConfigurationStore(repository: repo)
        let mapping = Mapping(trigger: .scroll(.up, modifiers: []), action: .doNothing)

        store.addMapping(mapping)
        #expect(store.globalMappings.contains(mapping))
        #expect(store.lastError?.hasPrefix("Couldn't save configuration") == true)
        #expect(repo.saveCount == 0)
    }

    // A transient failure must not leave a stale error banner after recovery.
    @Test("a successful save clears a previous save error")
    func saveRecoveryClearsError() {
        let repo = FailingRepository()
        repo.failSave = true
        let store = ConfigurationStore(repository: repo)
        store.save()
        #expect(store.lastError != nil)

        repo.failSave = false
        store.save()
        #expect(store.lastError == nil)
        #expect(repo.saveCount == 1)
    }

    @Test("export forwards the current config to the URL and clears errors")
    func exportSuccess() {
        let config = Configuration(profiles: [Profile(name: "Exported")])
        let repo = FailingRepository(config)
        repo.failSave = true
        let store = ConfigurationStore(repository: repo)
        store.save() // seed an error to prove export clears it
        let url = URL(fileURLWithPath: "/tmp/out.json")

        store.export(to: url)
        #expect(repo.exported.count == 1)
        #expect(repo.exported.first?.0 == config)
        #expect(repo.exported.first?.1 == url)
        #expect(store.lastError == nil)
    }

    @Test("export failure reports the error and leaves the config untouched")
    func exportFailure() {
        let repo = FailingRepository()
        repo.failExport = true
        let store = ConfigurationStore(repository: repo)

        store.export(to: URL(fileURLWithPath: "/tmp/out.json"))
        #expect(store.lastError?.hasPrefix("Export failed") == true)
        #expect(store.configuration == repo.stored)
    }

    // Mutating mappings with only app-scoped profiles present creates a global
    // "Default" profile rather than writing into an app profile.
    @Test("mapping mutation creates a global profile when none exists")
    func createsGlobalProfileWhenMissing() {
        let appProfile = Profile(name: "Safari", scope: .app(bundleIdentifier: "com.apple.Safari"))
        let repo = FailingRepository(Configuration(profiles: [appProfile]))
        let store = ConfigurationStore(repository: repo)
        #expect(store.globalMappings.isEmpty)
        let mapping = Mapping(trigger: .scroll(.down, modifiers: []), action: .doNothing)

        store.addMapping(mapping)
        let global = store.profiles.filter { $0.scope == .global }
        #expect(global.count == 1)
        #expect(global.first?.name == "Default")
        #expect(global.first?.mappings == [mapping])
        #expect(store.profiles.first { $0.id == appProfile.id }?.mappings.isEmpty == true)
        #expect(repo.saveCount == 1)
    }

    // Update/toggle of an unknown id must not create or alter anything.
    @Test("update and toggle of an unknown mapping are no-ops")
    func unknownMappingNoOp() {
        let store = ConfigurationStore(repository: FailingRepository())
        let ghost = Mapping(trigger: .scroll(.left, modifiers: []), action: .doNothing)

        store.updateMapping(ghost)
        store.toggleMapping(id: ghost.id)
        store.deleteMapping(id: ghost.id)
        #expect(store.globalMappings.isEmpty)
    }
}

// MARK: - Profile-scoped operations

extension ConfigurationStoreTests {
    private func storeWithSafari() -> (ConfigurationStore, Profile.ID, FailingRepository) {
        let repo = FailingRepository()
        let store = ConfigurationStore(repository: repo)
        let id = store.addAppProfile(bundleIdentifier: "com.apple.Safari", name: "Safari")
        return (store, id, repo)
    }

    @Test("addAppProfile appends an empty app-scoped profile and saves")
    func addAppProfile() {
        let (store, id, repo) = storeWithSafari()
        let profile = store.profiles.first { $0.id == id }
        #expect(profile?.scope == .app(bundleIdentifier: "com.apple.Safari"))
        #expect(profile?.name == "Safari")
        #expect(profile?.mappings.isEmpty == true)
        #expect(repo.saveCount == 1)
    }

    // Only the first profile per app is ever resolved, so a duplicate would be dead.
    @Test("adding a profile for an app that has one returns the existing id")
    func addAppProfileDeduplicates() {
        let (store, id, repo) = storeWithSafari()
        let again = store.addAppProfile(bundleIdentifier: "com.apple.Safari", name: "Other")
        #expect(again == id)
        #expect(store.profiles.count == 2) // global + Safari
        #expect(repo.saveCount == 1)
    }

    @Test("mapping CRUD targets only the given profile")
    func profileScopedCRUD() {
        let (store, id, _) = storeWithSafari()
        let mapping = Mapping(trigger: .scroll(.up, modifiers: []), action: .doNothing)

        store.addMapping(mapping, toProfile: id)
        #expect(store.mappings(inProfile: id) == [mapping])
        #expect(store.globalMappings.isEmpty)

        var edited = mapping
        edited.action = .system(.mute)
        store.updateMapping(edited, inProfile: id)
        #expect(store.mappings(inProfile: id).first?.action == .system(.mute))

        store.toggleMapping(id: mapping.id, inProfile: id)
        #expect(store.mappings(inProfile: id).first?.isEnabled == false)

        store.deleteMapping(id: mapping.id, inProfile: id)
        #expect(store.mappings(inProfile: id).isEmpty)
    }

    // A late edit to a profile that was removed (e.g. by an import) must not
    // recreate it or spill into Global.
    @Test("edits to an unknown profile are dropped without saving")
    func unknownProfileNoOp() {
        let repo = FailingRepository()
        let store = ConfigurationStore(repository: repo)
        let mapping = Mapping(trigger: .scroll(.up, modifiers: []), action: .doNothing)

        store.addMapping(mapping, toProfile: UUID())
        #expect(store.globalMappings.isEmpty)
        #expect(store.profiles.count == 1)
        #expect(repo.saveCount == 0)
        #expect(store.mappings(inProfile: UUID()).isEmpty)
    }

    @Test("deleteProfile removes an app profile")
    func deleteAppProfile() {
        let (store, id, repo) = storeWithSafari()
        store.deleteProfile(id: id)
        #expect(!store.profiles.contains { $0.id == id })
        #expect(repo.saveCount == 2)
    }

    // Global is the fallback every app resolves against.
    @Test("deleteProfile refuses to remove the global profile")
    func deleteGlobalRefused() throws {
        let repo = FailingRepository()
        let store = ConfigurationStore(repository: repo)
        let globalID = try #require(store.globalProfileID)
        store.deleteProfile(id: globalID)
        #expect(store.globalProfileID == globalID)
        #expect(repo.saveCount == 0)
    }

    @Test("globalProfileID is nil when only app profiles exist")
    func noGlobalProfileID() {
        let store = ConfigurationStore(repository: FailingRepository(Configuration(profiles: [
            Profile(name: "Safari", scope: .app(bundleIdentifier: "com.apple.Safari")),
        ])))
        #expect(store.globalProfileID == nil)
    }
}

// MARK: - Two-step merge

extension ConfigurationStoreTests {
    @Test("prepareMerge previews conflicts without changing the config")
    func prepareMergePreviews() throws {
        let shared = Profile(name: "Mine", scope: .app(bundleIdentifier: "com.apple.Safari"))
        let repo = MockRepository(Configuration(profiles: [shared]))
        var theirs = shared
        theirs.name = "Theirs"
        repo.toImport = Configuration(profiles: [theirs])
        let store = ConfigurationStore(repository: repo)

        let pending = try #require(store.prepareMerge(from: dummyURL))
        #expect(pending.preview.conflicts.map(\.imported.name) == ["Theirs"])
        #expect(pending.preview.needsReview)
        #expect(store.profiles.map(\.name) == ["Mine"])
        #expect(repo.saved.isEmpty)
    }

    @Test("merge honors keep-mine and use-imported", arguments: [
        (MergeStrategy.keepExisting, "Mine"),
        (.takeImported, "Theirs"),
    ])
    func mergeStrategy(strategy: MergeStrategy, expected: String) throws {
        let shared = Profile(name: "Mine")
        let repo = MockRepository(Configuration(profiles: [shared]))
        var theirs = shared
        theirs.name = "Theirs"
        repo.toImport = Configuration(profiles: [theirs])
        let store = ConfigurationStore(repository: repo)

        store.merge(try #require(store.prepareMerge(from: dummyURL)), strategy: strategy)
        #expect(store.profiles.map(\.name) == [expected])
        #expect(repo.saved.count == 1)
    }

    @Test("prepareMerge of an unreadable file reports the error")
    func prepareMergeFailure() {
        let repo = MockRepository(.makeDefault())
        repo.toImport = nil
        let store = ConfigurationStore(repository: repo)
        #expect(store.prepareMerge(from: dummyURL) == nil)
        #expect(store.lastError?.hasPrefix("Import failed") == true)
    }

    // Edits made while the review sheet is open must survive the merge.
    @Test("merge applies against the current config, keeping edits made meanwhile")
    func mergeKeepsInterimEdits() throws {
        let repo = MockRepository(.makeDefault())
        repo.toImport = Configuration(profiles: [
            Profile(name: "Notes", scope: .app(bundleIdentifier: "com.apple.Notes")),
        ])
        let store = ConfigurationStore(repository: repo)
        let pending = try #require(store.prepareMerge(from: dummyURL))

        let mapping = Mapping(trigger: .scroll(.up, modifiers: []), action: .doNothing)
        store.addMapping(mapping)
        store.merge(pending, strategy: .takeImported)
        #expect(store.globalMappings == [mapping])
        #expect(store.profiles.contains { $0.name == "Notes" })
    }
}

// MARK: - Profile enable switch

extension ConfigurationStoreTests {
    @Test("setProfileEnabled turns a profile off and back on, saving each time")
    func toggleProfile() {
        let repo = FailingRepository()
        let store = ConfigurationStore(repository: repo)
        let id = store.addAppProfile(bundleIdentifier: "com.apple.Safari", name: "Safari")

        store.setProfileEnabled(id: id, false)
        #expect(store.profiles.first { $0.id == id }?.isEnabled == false)
        store.setProfileEnabled(id: id, true)
        #expect(store.profiles.first { $0.id == id }?.isEnabled == true)
        #expect(repo.saveCount == 3) // add + two toggles
    }

    // Resolution must honor the switch: an off app profile falls back to Global.
    @Test("an off app profile no longer applies to its app")
    func offProfileFallsBack() {
        let store = ConfigurationStore(repository: FailingRepository())
        let trigger = Trigger.button(.extra(4), click: .single, modifiers: [])
        store.addMapping(Mapping(trigger: trigger, action: .system(.mute)))
        let id = store.addAppProfile(bundleIdentifier: "com.apple.Safari", name: "Safari")
        store.addMapping(Mapping(trigger: trigger, action: .doNothing), toProfile: id)

        store.setProfileEnabled(id: id, false)
        let active = store.configuration.activeMappings(forApp: "com.apple.Safari")
        #expect(active.map(\.action) == [.system(.mute)])
    }

    @Test("setProfileEnabled on an unknown profile does nothing")
    func toggleUnknownProfile() {
        let repo = FailingRepository()
        let store = ConfigurationStore(repository: repo)
        store.setProfileEnabled(id: UUID(), false)
        #expect(repo.saveCount == 0)
        #expect(store.profiles.allSatisfy { $0.isEnabled })
    }
}
