import Foundation
import Observation
import MouseMasterDomain

/// One entry in the Mappings tab's profile picker.
public struct ProfileOption: Identifiable, Hashable, Sendable {
    public let id: Profile.ID
    /// Picker title: "Global" for the global profile, the app's name otherwise.
    public let title: String
    /// The app's bundle identifier, or `nil` for the global profile.
    public let bundleIdentifier: String?
    /// Whether the profile's mappings take part in resolution.
    public let isEnabled: Bool

    public var isGlobal: Bool { bundleIdentifier == nil }
}

/// Presentation state for the mapping list and its editor.
///
/// Edits the profile chosen in the profile picker: the global profile by
/// default, or one app-scoped profile. Every mutation goes through
/// `ConfigurationStore`, which saves — so changes are picked up live by the
/// `RemappingCoordinator`.
@MainActor
@Observable
public final class MappingsViewModel {
    private let store: ConfigurationStore
    private let source: EventSource
    private let coordinator: RemappingCoordinator

    /// The picked profile; `nil` means the global profile. Kept as a raw id and
    /// resolved through `selectedProfile`, so a profile removed underneath the
    /// picker (e.g. by "Import → Replace") falls back to Global instead of
    /// pointing at nothing.
    public var selectedProfileID: Profile.ID?

    public init(store: ConfigurationStore, source: EventSource, coordinator: RemappingCoordinator) {
        self.store = store
        self.source = source
        self.coordinator = coordinator
    }

    // MARK: - Profiles

    /// Global first, then app profiles by title (case-insensitive) — a stable
    /// order regardless of creation or import order.
    public var profiles: [ProfileOption] {
        let global = store.profiles.first { $0.scope == .global }.map {
            ProfileOption(id: $0.id, title: "Global", bundleIdentifier: nil, isEnabled: $0.isEnabled)
        }
        let apps = store.profiles.compactMap { profile -> ProfileOption? in
            guard case .app(let bundleIdentifier) = profile.scope else { return nil }
            return ProfileOption(
                id: profile.id, title: profile.name,
                bundleIdentifier: bundleIdentifier, isEnabled: profile.isEnabled
            )
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        return (global.map { [$0] } ?? []) + apps
    }

    /// The profile being edited; `nil` only when the configuration has no
    /// global profile and nothing (valid) is selected.
    public var selectedProfile: ProfileOption? {
        let options = profiles
        return options.first { $0.id == selectedProfileID } ?? options.first { $0.isGlobal }
    }

    /// Adds (or re-selects, if it already exists) a profile for an app and
    /// selects it.
    public func addAppProfile(bundleIdentifier: String, name: String) {
        selectedProfileID = store.addAppProfile(bundleIdentifier: bundleIdentifier, name: name)
    }

    /// Turns the selected profile on or off. No-op when there is no profile
    /// to select (no global profile and nothing selected).
    public func setSelectedProfileEnabled(_ isEnabled: Bool) {
        guard let selected = selectedProfile else { return }
        store.setProfileEnabled(id: selected.id, isEnabled)
    }

    /// Removes the selected app profile and returns to Global. No-op on Global.
    public func deleteSelectedProfile() {
        guard let selected = selectedProfile, !selected.isGlobal else { return }
        store.deleteProfile(id: selected.id)
        selectedProfileID = nil
    }

    // MARK: - Mappings of the selected profile

    public var mappings: [Mapping] {
        guard let selected = selectedProfile, !selected.isGlobal else { return store.globalMappings }
        return store.mappings(inProfile: selected.id)
    }

    public func delete(_ id: Mapping.ID) {
        if let appID = selectedAppProfileID {
            store.deleteMapping(id: id, inProfile: appID)
        } else {
            store.deleteMapping(id: id)
        }
    }

    public func toggle(_ id: Mapping.ID) {
        if let appID = selectedAppProfileID {
            store.toggleMapping(id: id, inProfile: appID)
        } else {
            store.toggleMapping(id: id)
        }
    }

    public func save(_ mapping: Mapping, isNew: Bool) {
        switch (selectedAppProfileID, isNew) {
        case (let appID?, true): store.addMapping(mapping, toProfile: appID)
        case (let appID?, false): store.updateMapping(mapping, inProfile: appID)
        case (nil, true): store.addMapping(mapping)
        case (nil, false): store.updateMapping(mapping)
        }
    }

    /// An editor for a new mapping, or for editing `mapping`. The editor drives
    /// recording suppression through the coordinator.
    public func makeEditor(for mapping: Mapping? = nil) -> MappingEditorViewModel {
        MappingEditorViewModel(
            existing: mapping,
            source: source,
            setRecording: { [coordinator] recording in coordinator.isRecording = recording }
        )
    }

    /// The selected profile's id when it's an app profile; `nil` for Global.
    /// Global edits go through the store's global API, which creates the
    /// global profile if it is missing.
    private var selectedAppProfileID: Profile.ID? {
        guard let selected = selectedProfile, !selected.isGlobal else { return nil }
        return selected.id
    }
}
