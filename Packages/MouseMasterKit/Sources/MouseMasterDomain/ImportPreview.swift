/// What merging an imported configuration would do, computed before anything
/// changes so the user can review conflicts and choose a `MergeStrategy`.
public struct ImportPreview: Sendable, Equatable {
    /// An imported profile whose id matches a profile already present.
    public struct Conflict: Sendable, Equatable {
        public let existing: Profile
        public let imported: Profile
    }

    /// Imported profiles with a new id; merging appends them.
    public let added: [Profile]
    /// Same-id pairs; `MergeStrategy` decides which side survives.
    public let conflicts: [Conflict]
    /// The subset of `added` whose *scope* (Global, or the same app) already
    /// has a profile. Merging by id appends them anyway, which leaves two
    /// profiles for one scope where only the first enabled one applies — the
    /// common case when importing a config exported on another Mac, whose
    /// profiles carry different ids.
    public let duplicateScopes: [Profile]

    /// `true` when there is something for the user to decide or be warned
    /// about; otherwise the merge can proceed without a prompt.
    public var needsReview: Bool { !conflicts.isEmpty || !duplicateScopes.isEmpty }
}

public extension Configuration {
    /// Previews `merging(imported, strategy:)` without performing it.
    func importPreview(of imported: Configuration) -> ImportPreview {
        let existingByID = Dictionary(profiles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let existingScopes = Set(profiles.map(\.scope))

        var added: [Profile] = []
        var conflicts: [ImportPreview.Conflict] = []
        for profile in imported.profiles {
            if let existing = existingByID[profile.id] {
                conflicts.append(.init(existing: existing, imported: profile))
            } else {
                added.append(profile)
            }
        }
        let duplicateScopes = added.filter { existingScopes.contains($0.scope) }
        return ImportPreview(added: added, conflicts: conflicts, duplicateScopes: duplicateScopes)
    }
}
