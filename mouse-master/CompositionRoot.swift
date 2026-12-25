import MouseMasterData
import MouseMasterDomain
import MouseMasterEngine
import MouseMasterUI

/// Composition Root — the single place where concrete implementations are
/// constructed and wired to the domain's port protocols.
///
/// This is the only type that knows every concrete adapter, which keeps the
/// modules below unaware of each other (Dependency Inversion).
@MainActor
final class CompositionRoot {
    // Platform adapters (Domain ports → Engine/Data implementations).
    let permissionService: PermissionService
    let actionDispatcher: ActionDispatching
    let eventSource: EventSource
    let profileRepository: ProfileRepository

    // View models / coordinators shared across the app's scenes.
    let permissionsViewModel: PermissionsViewModel
    let liveEventsViewModel: LiveEventsViewModel
    let configurationStore: ConfigurationStore
    let remappingCoordinator: RemappingCoordinator
    let mappingsViewModel: MappingsViewModel
    let launchAtLoginViewModel: LaunchAtLoginViewModel

    init() {
        let service = SystemPermissionService()
        self.permissionService = service
        self.permissionsViewModel = PermissionsViewModel(service: service)

        // One CGEventTapSource instance serves two ports: EventSource (the debug
        // stream) and RemappingEngine (the coordinator's control surface).
        let dispatcher = SystemActionDispatcher()
        let tap = CGEventTapSource(dispatcher: dispatcher)
        self.actionDispatcher = dispatcher
        self.eventSource = tap
        self.liveEventsViewModel = LiveEventsViewModel(source: tap)

        let repository = JSONFileProfileRepository.standard()
        self.profileRepository = repository
        let store = ConfigurationStore(repository: repository)
        self.configurationStore = store

        let coordinator = RemappingCoordinator(
            engine: tap,
            permissions: permissionsViewModel,
            configuration: store,
            frontmostApp: SystemFrontmostAppService()
        )
        self.remappingCoordinator = coordinator

        self.mappingsViewModel = MappingsViewModel(store: store, source: tap, coordinator: coordinator)

        self.launchAtLoginViewModel = LaunchAtLoginViewModel(service: SystemLoginItemService())

        // Begin reconciling tap lifecycle + rules with permissions and config.
        coordinator.activate()
    }
}
