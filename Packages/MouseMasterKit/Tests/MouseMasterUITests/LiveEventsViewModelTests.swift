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
}
