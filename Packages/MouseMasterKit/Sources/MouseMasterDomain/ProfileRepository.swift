import Foundation

/// Port for persisting and transferring the configuration.
///
/// The concrete adapter (`JSONFileProfileRepository`, in the Data layer) owns
/// the file format and location; Domain and UI depend only on this protocol.
/// `load()` returns a default on first run, so callers never have to special-
/// case an empty install. Export/import move the same configuration to and from
/// arbitrary files for backup and sharing.
public protocol ProfileRepository: Sendable {
    /// Loads the stored configuration, or a default on first run.
    func load() throws -> Configuration

    /// Persists the configuration to the store's own location.
    func save(_ configuration: Configuration) throws

    /// Writes the configuration to an arbitrary file (export).
    func export(_ configuration: Configuration, to url: URL) throws

    /// Reads and validates a configuration from an arbitrary file (import).
    func importConfiguration(from url: URL) throws -> Configuration
}
