import Testing
import Foundation
import MouseMasterDomain
@testable import MouseMasterData

@Suite("JSONFileProfileRepository")
struct JSONFileProfileRepositoryTests {

    /// A unique, non-existent config path under a throwaway temp directory.
    private func tempConfigURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("mm-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    private func cleanup(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    // A fresh default profile has a random id, so assert structure rather than
    // equality against another `makeDefault()` (which would mint a different id).
    @Test("first run returns a default configuration")
    func firstRun() throws {
        let config = try JSONFileProfileRepository(fileURL: tempConfigURL()).load()
        #expect(config.schemaVersion == Configuration.currentSchemaVersion)
        #expect(config.profiles.count == 1)
        #expect(config.profiles.first?.scope == .global)
        #expect(config.profiles.first?.mappings.isEmpty == true)
    }

    // The core promise: a saved config survives a "relaunch" (a fresh repo
    // instance reading the same file).
    @Test("saved configuration survives a reload")
    func survivesReload() throws {
        let url = tempConfigURL()
        defer { cleanup(url) }

        var config = Configuration.makeDefault()
        config.profiles.append(Profile(name: "Gaming", mappings: [
            Mapping(trigger: .button(.extra(4), click: .single, modifiers: []), action: .doNothing),
        ]))
        try JSONFileProfileRepository(fileURL: url).save(config)

        let reloaded = try JSONFileProfileRepository(fileURL: url).load()
        #expect(reloaded == config)
    }

    @Test("export then import round-trips")
    func exportImport() throws {
        let repo = JSONFileProfileRepository(fileURL: tempConfigURL())
        let exportURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mm-export-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: exportURL) }

        let config = Configuration(profiles: [Profile(name: "Shared")])
        try repo.export(config, to: exportURL)
        #expect(try repo.importConfiguration(from: exportURL) == config)
    }

    // Edge: a file written by a newer schema is refused on load.
    @Test("a newer schema on disk is rejected")
    func rejectsNewerSchema() throws {
        let url = tempConfigURL()
        defer { cleanup(url) }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let future = Configuration(schemaVersion: Configuration.currentSchemaVersion + 1)
        try JSONEncoder().encode(future).write(to: url)

        #expect(throws: ConfigurationError.self) {
            try JSONFileProfileRepository(fileURL: url).load()
        }
    }
}
