import Foundation
import MouseMasterDomain

/// `ProfileRepository` backed by a single JSON file.
///
/// Design choices: the on-disk format is the `Configuration` aggregate encoded
/// as **pretty-printed, sorted-key JSON** — human-readable and diff-friendly, so
/// a config can be reviewed or version-controlled. Writes are **atomic** so a
/// crash mid-save never leaves a truncated file. On first run (no file yet)
/// `load()` returns the default configuration instead of failing.
public struct JSONFileProfileRepository: ProfileRepository {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() throws -> Configuration {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .makeDefault() // first run
        }
        return try decode(Data(contentsOf: fileURL))
    }

    public func save(_ configuration: Configuration) throws {
        try write(configuration, to: fileURL)
    }

    public func export(_ configuration: Configuration, to url: URL) throws {
        try write(configuration, to: url)
    }

    public func importConfiguration(from url: URL) throws -> Configuration {
        try decode(Data(contentsOf: url))
    }

    // MARK: - Coding

    // Encoders/decoders are created per call rather than cached in a `static`:
    // JSONEncoder is not Sendable, and a cached global would trip Swift 6 strict
    // concurrency. Construction is cheap relative to disk I/O.
    private func decode(_ data: Data) throws -> Configuration {
        let configuration = try JSONDecoder().decode(Configuration.self, from: data)
        return try configuration.validated()
    }

    private func write(_ configuration: Configuration, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(configuration)
        try data.write(to: url, options: [.atomic])
    }
}

public extension JSONFileProfileRepository {
    /// The standard on-disk location:
    /// `~/Library/Application Support/MouseMaster/config.json`.
    static func standard() -> JSONFileProfileRepository {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? FileManager.default.temporaryDirectory
        return JSONFileProfileRepository(
            fileURL: base.appendingPathComponent("MouseMaster/config.json")
        )
    }
}
