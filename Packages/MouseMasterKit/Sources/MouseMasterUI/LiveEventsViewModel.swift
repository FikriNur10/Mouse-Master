import Observation
import MouseMasterDomain

/// Presentation state for the live-events debug view.
///
/// Consumes the `EventSource` stream and keeps a capped, newest-first history.
/// The tap's lifecycle is owned by `RemappingCoordinator` (it runs app-wide when
/// permissions are ready), so this view model only *observes* — it does not
/// start or stop the tap.
///
/// Observation is **visibility-gated**: it only subscribes while the Live Events
/// view is on screen (`start()`/`stop()` driven by `onAppear`/`onDisappear`).
/// This matters because the tap now also emits high-frequency drag events (for
/// gesture recognition); an always-on subscriber would hop to the main actor and
/// mutate `entries` hundreds of times a second even with the debug tab closed.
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
    private let source: EventSource
    private var consumeTask: Task<Void, Never>?

    public init(source: EventSource) {
        self.source = source
    }

    /// Whether the view model is currently subscribed to the event stream.
    public var isObserving: Bool { consumeTask != nil }

    /// Begins observing the event stream. Idempotent; call from `onAppear`.
    /// `events()` vends an independent stream, so this coexists with the trigger
    /// recorder, and cancelling the task removes the subscriber (see the tap's
    /// `onTermination`), letting the hot path skip broadcasting entirely.
    public func start() {
        guard consumeTask == nil else { return }
        consumeTask = Task { [weak self] in
            guard let self else { return }
            for await event in self.source.events() {
                self.append(event)
            }
        }
    }

    /// Stops observing and releases the subscription. Call from `onDisappear`.
    public func stop() {
        consumeTask?.cancel()
        consumeTask = nil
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
