import Foundation

/// The entire persisted configuration: every profile plus a schema version.
///
/// This is the aggregate the repository loads and saves, and the unit of
/// import/export. Pure and `Codable` — the JSON on disk is exactly this shape.
public struct Configuration: Sendable, Codable, Equatable {
    /// Bumped when the persisted shape changes in a way older builds can't read.
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var profiles: [Profile]

    public init(
        schemaVersion: Int = Configuration.currentSchemaVersion,
        profiles: [Profile] = []
    ) {
        self.schemaVersion = schemaVersion
        self.profiles = profiles
    }

    /// The configuration a fresh install starts from: one empty global profile.
    public static func makeDefault() -> Configuration {
        Configuration(profiles: [Profile(name: "Default", scope: .global)])
    }

    /// Rejects a configuration written by a newer, unknown schema rather than
    /// importing a shape we can't fully understand. Older schemas are accepted
    /// (there is only v1 today; migration hooks land here when v2 arrives).
    public func validated() throws -> Configuration {
        guard schemaVersion <= Self.currentSchemaVersion else {
            throw ConfigurationError.unsupportedSchemaVersion(
                found: schemaVersion,
                supported: Self.currentSchemaVersion
            )
        }
        return self
    }
}

/// How an import resolves a profile that already exists (same `id`).
public enum MergeStrategy: Sendable, Equatable {
    /// Keep the profile already present; ignore the imported one.
    case keepExisting
    /// Replace the existing profile with the imported one.
    case takeImported
}

public extension Configuration {
    /// Profile ids present in both this configuration and `other`.
    func collidingProfileIDs(with other: Configuration) -> Set<UUID> {
        let mine = Set(profiles.map(\.id))
        return Set(other.profiles.map(\.id)).intersection(mine)
    }

    /// A new configuration merging `imported` into this one by profile id.
    ///
    /// Non-colliding imported profiles are appended; colliding ones resolve by
    /// `strategy`. Never mutates in place. Collisions are silent here — callers
    /// that want to preview them use `collidingProfileIDs(with:)` first.
    func merging(_ imported: Configuration, strategy: MergeStrategy) -> Configuration {
        var result = profiles
        let indexByID = Dictionary(
            uniqueKeysWithValues: profiles.enumerated().map { ($1.id, $0) }
        )

        for profile in imported.profiles {
            if let existing = indexByID[profile.id] {
                if strategy == .takeImported {
                    result[existing] = profile
                }
            } else {
                result.append(profile)
            }
        }
        return Configuration(schemaVersion: Self.currentSchemaVersion, profiles: result)
    }
}

public extension Configuration {
    /// The first enabled profile scoped to `bundleIdentifier`, or `nil` when
    /// none matches (or no app is given). The single lookup both rule
    /// resolution and the menu's active-profile indicator use, so they agree.
    func activeAppProfile(forApp bundleIdentifier: String?) -> Profile? {
        guard let bundleIdentifier else { return nil }
        return profiles.first { $0.scope == .app(bundleIdentifier: bundleIdentifier) && $0.isEnabled }
    }

    /// Whether an enabled global profile exists.
    var hasActiveGlobalProfile: Bool {
        profiles.contains { $0.scope == .global && $0.isEnabled }
    }

    /// Mappings from the first enabled global profile.
    var activeGlobalMappings: [Mapping] {
        profiles.first { $0.scope == .global && $0.isEnabled }?.mappings ?? []
    }

    /// The active rule set for the given frontmost app: the enabled global
    /// profile's mappings with the matching enabled app-scoped profile layered on
    /// top. App mappings override global ones on trigger conflicts — the app
    /// profile is the more specific scope. Falls back to global-only when no
    /// `bundleIdentifier` is given or no enabled app profile matches.
    func activeMappings(forApp bundleIdentifier: String?) -> [Mapping] {
        let global = activeGlobalMappings
        guard let appMappings = activeAppProfile(forApp: bundleIdentifier)?.mappings else {
            return global
        }
        // App wins on conflicts: drop any global mapping whose trigger an *enabled*
        // app mapping also binds, then append the app mappings. Pre-filtering here
        // (rather than leaning on CompiledRuleSet's last-wins) keeps intentional
        // cross-scope overrides out of the conflict-warning set — a global rule
        // shadowed by an app rule is by design, not a mistake to flag.
        let appTriggers = Set(appMappings.filter(\.isEnabled).map(\.trigger))
        return global.filter { !appTriggers.contains($0.trigger) } + appMappings
    }
}

public enum ConfigurationError: Error, Equatable, Sendable {
    case unsupportedSchemaVersion(found: Int, supported: Int)
}
