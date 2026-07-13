/// Port that executes a matched `Action`, off the event-tap hot path.
///
/// The concrete actor (`SystemActionDispatcher`, in the Engine) does the real
/// platform work — synthesizing keystrokes, launching apps, and so on — so the
/// tap callback only enqueues an action and returns immediately, never blocking
/// event delivery.
public protocol ActionDispatching: Sendable {
    func dispatch(_ action: Action) async
}
