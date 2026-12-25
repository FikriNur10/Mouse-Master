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

    /// An imported configuration awaiting the user's merge decision.
    public struct PendingMerge: Identifiable, Sendable {
        public let id = UUID()
        public let imported: Configuration
        /// Computed against the configuration at prepare time.
        public let preview: ImportPreview
    }

    /// First half of a merge: reads `url` and previews the result without
    /// changing anything. Returns `nil` (with `lastError` set) if the file
    /// can't be imported.
    ///
    /// Split from `merge(_:strategy:)` so id conflicts are resolved by an
    /// explicit, previewed choice rather than a silent default.
    public func prepareMerge(from url: URL) -> PendingMerge? {
        guard let imported = tryImport(url) else { return nil }
        return PendingMerge(imported: imported, preview: configuration.importPreview(of: imported))
    }

    /// Second half of a merge: applies `pending` with the chosen strategy and
    /// saves. Merges against the *current* configuration, so edits made while
    /// the preview was open are kept.
    public func merge(_ pending: PendingMerge, strategy: MergeStrategy) {
        configuration = configuration.merging(pending.imported, strategy: strategy)
        save()
    }

    /// Mappings of the first global profile (all of them, enabled or not) — the
    /// list the mapping editor works with.
    public var globalMappings: [Mapping] {
        configuration.profiles.first { $0.scope == .global }?.mappings ?? []
    }

    /// The first global profile's id, or `nil` if the configuration has none
    /// (the global mutations below create one on demand).
    public var globalProfileID: Profile.ID? {
        configuration.profiles.first { $0.scope == .global }?.id
    }

    public func addMapping(_ mapping: Mapping) {
        mutateGlobalProfile { $0.mappings.append(mapping) }
    }

    public func updateMapping(_ mapping: Mapping) {
        mutateGlobalProfile { Self.update(mapping, in: &$0) }
    }

    public func deleteMapping(id: Mapping.ID) {
        mutateGlobalProfile { $0.mappings.removeAll { $0.id == id } }
    }

    public func toggleMapping(id: Mapping.ID) {
        mutateGlobalProfile { Self.toggle(id, in: &$0) }
    }

    // MARK: - Any profile

    /// Mappings of the profile with `id` (enabled or not), or `[]` if absent.
    public func mappings(inProfile id: Profile.ID) -> [Mapping] {
        configuration.profiles.first { $0.id == id }?.mappings ?? []
    }

    // Unlike the global variants, these are no-ops for an unknown profile id:
    // an app profile removed elsewhere (e.g. by an import) must not be
    // silently recreated by a late edit.
    public func addMapping(_ mapping: Mapping, toProfile id: Profile.ID) {
        mutateProfile(id) { $0.mappings.append(mapping) }
    }

    public func updateMapping(_ mapping: Mapping, inProfile id: Profile.ID) {
        mutateProfile(id) { Self.update(mapping, in: &$0) }
    }

    public func deleteMapping(id mappingID: Mapping.ID, inProfile id: Profile.ID) {
        mutateProfile(id) { $0.mappings.removeAll { $0.id == mappingID } }
    }

    public func toggleMapping(id mappingID: Mapping.ID, inProfile id: Profile.ID) {
        mutateProfile(id) { Self.toggle(mappingID, in: &$0) }
    }

    // MARK: - App profiles

    /// Adds an empty profile scoped to `bundleIdentifier` and returns its id.
    /// If one already exists for that app, returns the existing id instead —
    /// resolution only ever uses the first match, so a second would be dead.
    @discardableResult
    public func addAppProfile(bundleIdentifier: String, name: String) -> Profile.ID {
        let scope = ProfileScope.app(bundleIdentifier: bundleIdentifier)
        if let existing = configuration.profiles.first(where: { $0.scope == scope }) {
            return existing.id
        }
        let profile = Profile(name: name, scope: scope)
        configuration.profiles.append(profile)
        save()
        return profile.id
    }

    /// Turns a profile on or off. An off app profile falls back to Global; an
    /// off Global profile leaves only app profiles active.
    public func setProfileEnabled(id: Profile.ID, _ isEnabled: Bool) {
        mutateProfile(id) { $0.isEnabled = isEnabled }
    }

    /// Removes an app-scoped profile. Global profiles can't be removed here:
    /// the global profile is the fallback every app resolves against.
    public func deleteProfile(id: Profile.ID) {
        guard let index = configuration.profiles.firstIndex(where: { $0.id == id }),
              configuration.profiles[index].scope != .global
        else { return }
        configuration.profiles.remove(at: index)
        save()
    }

    // MARK: - Helpers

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

    private func mutateProfile(_ id: Profile.ID, _ transform: (inout Profile) -> Void) {
        guard let index = configuration.profiles.firstIndex(where: { $0.id == id }) else { return }
        transform(&configuration.profiles[index])
        save()
    }

    private static func update(_ mapping: Mapping, in profile: inout Profile) {
        if let index = profile.mappings.firstIndex(where: { $0.id == mapping.id }) {
            profile.mappings[index] = mapping
        }
    }

    private static func toggle(_ id: Mapping.ID, in profile: inout Profile) {
        if let index = profile.mappings.firstIndex(where: { $0.id == id }) {
            profile.mappings[index].isEnabled.toggle()
        }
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
