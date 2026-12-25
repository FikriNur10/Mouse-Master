import MouseMasterDomain

/// Event source whose stream the test drives by hand. Counts subscriptions so
/// a test can wait until a consumer is listening before yielding events
/// (events yielded before `events()` is called would be lost).
final class ControllableEventSource: EventSource, @unchecked Sendable {
    private(set) var subscriptions = 0
    private var continuation: AsyncStream<MouseEvent>.Continuation?

    func events() -> AsyncStream<MouseEvent> {
        subscriptions += 1
        let (stream, continuation) = AsyncStream<MouseEvent>.makeStream()
        self.continuation = continuation
        return stream
    }
    func start() {}
    func stop() {}

    func send(_ event: MouseEvent) { continuation?.yield(event) }
}

/// Polls `condition` until true or `timeout` elapses. Used for work that runs
/// in an unstructured `Task` the test can't await directly. Polling with a
/// short sleep rather than `Task.yield()` alone: a yield doesn't guarantee the
/// other task gets scheduled.
@MainActor
func waitUntil(
    timeout: Duration = .seconds(2),
    _ condition: @MainActor () -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}
