import Foundation

/// Where a profile's mappings apply.
///
/// `global` is the default fallback; `app` scopes a profile to one application
/// by bundle identifier. Resolving *which* profile is active from the frontmost
/// app is Milestone 7 — this type just carries the intent.
public enum ProfileScope: Hashable, Sendable, Codable {
    case global
    case app(bundleIdentifier: String)
}

/// A named set of mappings, global or scoped to one application.
public struct Profile: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var name: String
    public var scope: ProfileScope
    public var isEnabled: Bool
    public var mappings: [Mapping]

    public init(
        id: UUID = UUID(),
        name: String,
        scope: ProfileScope = .global,
        isEnabled: Bool = true,
        mappings: [Mapping] = []
    ) {
        self.id = id
        self.name = name
        self.scope = scope
        self.isEnabled = isEnabled
        self.mappings = mappings
    }
}
