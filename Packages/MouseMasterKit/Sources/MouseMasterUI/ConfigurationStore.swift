import Observation
import Foundation
import MouseMasterDomain

/// Holds the app's live configuration and mediates all persistence through the
/// `ProfileRepository` port.
///
/// Loads at init (falling back to a default if the store is unreadable), and
/// saves after any mutation. Import/export are expressed as replace vs merge so
/// the UI can offer both without knowing the merge rules. Depends only on the
/// Domain port — never on the concrete file store.
@MainActor
@Observable
public final class ConfigurationStore {
    public private(set) var configuration: Configuration
    /// Last user-facing error (load/save/import), or `nil`.
    public private(set) var lastError: String?

    private let repository: ProfileRepository

    public init(repository: ProfileRepository) {
        self.repository = repository
        do {
            self.configuration = try repository.load()
        } catch {
            self.configuration = .makeDefault()
            self.lastError = "Couldn't load configuration: \(error)"
        }
    }

    public var profiles: [Profile] { configuration.profiles }

    /// Persists the current configuration.
    public func save() {
        do {
            try repository.save(configuration)
            lastError = nil
        } catch {
            lastError = "Couldn't save configuration: \(error)"
        }
    }

    /// Exports the current configuration to `url`.
    public func export(to url: URL) {
        do {
            try repository.export(configuration, to: url)
            lastError = nil
        } catch {
            lastError = "Export failed: \(error)"
        }
    }

    /// Replaces the entire configuration with the one imported from `url`.
    public func replaceConfiguration(from url: URL) {
        guard let imported = tryImport(url) else { return }
        configuration = imported
        save()
    }

    /// Merges the configuration imported from `url` into the current one
    /// (imported profiles win on an id collision), then saves.
    public func mergeConfiguration(from url: URL) {
        guard let imported = tryImport(url) else { return }
        configuration = configuration.merging(imported, strategy: .takeImported)
        save()
    }

    /// Mappings of the first global profile (all of them, enabled or not) — the
    /// list the mapping editor works with.
    public var globalMappings: [Mapping] {
        configuration.profiles.first { $0.scope == .global }?.mappings ?? []
    }

    public func addMapping(_ mapping: Mapping) {
        mutateGlobalProfile { $0.mappings.append(mapping) }
    }

    public func updateMapping(_ mapping: Mapping) {
        mutateGlobalProfile { profile in
            if let index = profile.mappings.firstIndex(where: { $0.id == mapping.id }) {
                profile.mappings[index] = mapping
            }
        }
    }

    public func deleteMapping(id: Mapping.ID) {
        mutateGlobalProfile { $0.mappings.removeAll { $0.id == id } }
    }

    public func toggleMapping(id: Mapping.ID) {
        mutateGlobalProfile { profile in
            if let index = profile.mappings.firstIndex(where: { $0.id == id }) {
                profile.mappings[index].isEnabled.toggle()
            }
        }
    }

    /// Applies a change to the first global profile (creating one if absent),
    /// then saves — so any edit is persisted and picked up live by the
    /// coordinator's reconciliation.
    private func mutateGlobalProfile(_ transform: (inout Profile) -> Void) {
        if let index = configuration.profiles.firstIndex(where: { $0.scope == .global }) {
            transform(&configuration.profiles[index])
        } else {
            var profile = Profile(name: "Default", scope: .global)
            transform(&profile)
            configuration.profiles.append(profile)
        }
        save()
    }

    private func tryImport(_ url: URL) -> Configuration? {
        do {
            lastError = nil
            return try repository.importConfiguration(from: url)
        } catch {
            lastError = "Import failed: \(error)"
            return nil
        }
    }
}
