import Observation
import MouseMasterDomain

/// Presentation state for the live-events debug view.
///
/// Consumes the `EventSource` stream and keeps a capped, newest-first history.
/// The tap's lifecycle is owned by `RemappingCoordinator` (it runs app-wide when
/// permissions are ready), so this view model only *observes* — it does not
/// start or stop the tap.
@MainActor
@Observable
public final class LiveEventsViewModel {

    public struct Entry: Identifiable, Sendable {
        public let id: Int
        public let event: MouseEvent
    }

    public private(set) var entries: [Entry] = []

    private var nextID = 0
    private let maxEntries = 200
    private var consumeTask: Task<Void, Never>?

    public init(source: EventSource) {
        // One long-lived subscriber; `events()` vends an independent stream so
        // this coexists with the trigger recorder.
        consumeTask = Task { [weak self] in
            for await event in source.events() {
                self?.append(event)
            }
        }
    }

    public func clear() { entries.removeAll() }

    private func append(_ event: MouseEvent) {
        entries.insert(Entry(id: nextID, event: event), at: 0)
        nextID += 1
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
    }
}
