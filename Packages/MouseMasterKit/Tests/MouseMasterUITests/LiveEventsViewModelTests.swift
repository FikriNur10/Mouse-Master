import Testing
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("LiveEventsViewModel")
struct LiveEventsViewModelTests {

    /// Event source that never yields — only the subscription lifecycle is under
    /// test here, not event delivery.
    final class NoopEventSource: EventSource, @unchecked Sendable {
        func events() -> AsyncStream<MouseEvent> { AsyncStream { _ in } }
        func start() {}
        func stop() {}
    }

    private func makeViewModel() -> LiveEventsViewModel {
        LiveEventsViewModel(source: NoopEventSource())
    }

    // The whole point of the perf fix: no subscription until the view appears.
    @Test("does not observe until started")
    func idleAtInit() {
        #expect(!makeViewModel().isObserving)
    }

    @Test("start begins observing; stop ends it")
    func startStop() {
        let vm = makeViewModel()
        vm.start()
        #expect(vm.isObserving)
        vm.stop()
        #expect(!vm.isObserving)
    }

    // Repeated onAppear (e.g. tab re-selection) must not stack subscriptions.
    @Test("start is idempotent")
    func startIdempotent() {
        let vm = makeViewModel()
        vm.start()
        vm.start()
        #expect(vm.isObserving)
        vm.stop()
        #expect(!vm.isObserving)
    }

    // A stray onDisappear before onAppear is harmless.
    @Test("stop before start is safe")
    func stopBeforeStart() {
        let vm = makeViewModel()
        vm.stop()
        #expect(!vm.isObserving)
    }

    // Throttling: ingested events stay buffered (no observed mutation) until a flush.
    @Test("events are buffered until flushed")
    func buffersUntilFlush() {
        let vm = makeViewModel()
        vm.ingest(MouseEvent(kind: .buttonDown(.left)))
        vm.ingest(MouseEvent(kind: .buttonUp(.left)))
        #expect(vm.entries.isEmpty)
        vm.flush()
        #expect(vm.entries.count == 2)
    }

    // Newest event ends up first (the view shows newest-first).
    @Test("flush inserts the batch newest-first")
    func newestFirst() {
        let vm = makeViewModel()
        vm.ingest(MouseEvent(kind: .buttonDown(.left)))
        vm.ingest(MouseEvent(kind: .scroll(deltaX: 0, deltaY: 1)))
        vm.flush()
        guard case .scroll? = vm.entries.first?.event.kind else {
            Issue.record("expected the most recent event (scroll) first"); return
        }
    }

    @Test("flush with nothing pending is a no-op")
    func emptyFlush() {
        let vm = makeViewModel()
        vm.flush()
        #expect(vm.entries.isEmpty)
    }

    // The history stays capped even under a flood.
    @Test("entries are capped at the maximum")
    func capped() {
        let vm = makeViewModel()
        for _ in 0..<250 { vm.ingest(MouseEvent(kind: .dragged(deltaX: 1, deltaY: 0))) }
        vm.flush()
        #expect(vm.entries.count == 200)
    }

    // Clear empties both the visible list and the pending buffer.
    @Test("clear empties entries and the pending buffer")
    func clearResets() {
        let vm = makeViewModel()
        vm.ingest(MouseEvent(kind: .buttonDown(.left)))
        vm.flush()
        vm.ingest(MouseEvent(kind: .buttonUp(.left))) // now pending
        vm.clear()
        vm.flush()
        #expect(vm.entries.isEmpty)
    }
}
