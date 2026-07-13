import Observation
import MouseMasterDomain

/// Presentation state for the mapping list and its editor.
///
/// Operates on the global profile (per-app profiles arrive in Milestone 7).
/// Every mutation goes through `ConfigurationStore`, which saves — so changes
/// are picked up live by the `RemappingCoordinator`.
@MainActor
@Observable
public final class MappingsViewModel {
    private let store: ConfigurationStore
    private let source: EventSource
    private let coordinator: RemappingCoordinator

    public init(store: ConfigurationStore, source: EventSource, coordinator: RemappingCoordinator) {
        self.store = store
        self.source = source
        self.coordinator = coordinator
    }

    public var mappings: [Mapping] { store.globalMappings }

    public func delete(_ id: Mapping.ID) { store.deleteMapping(id: id) }
    public func toggle(_ id: Mapping.ID) { store.toggleMapping(id: id) }

    public func save(_ mapping: Mapping, isNew: Bool) {
        if isNew {
            store.addMapping(mapping)
        } else {
            store.updateMapping(mapping)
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
}
