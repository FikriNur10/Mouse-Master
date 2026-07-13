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
    func mergeAndSave() {
        let repo = MockRepository(Configuration(profiles: [Profile(name: "Existing")]))
        repo.toImport = Configuration(profiles: [Profile(name: "New")])
        let store = ConfigurationStore(repository: repo)

        store.mergeConfiguration(from: dummyURL)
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
