/// Port that supplies live streams of observed mouse events.
///
/// The concrete adapter (`CGEventTapSource`, in the platform layer) owns the
/// `CGEventTap`; consumers here depend only on this protocol and `MouseEvent`,
/// so the rule engine and UI never import CoreGraphics.
///
/// `events()` returns an **independent** stream on each call, so multiple
/// consumers can observe concurrently — the debug log and the trigger recorder
/// both read the same input without stealing events from each other. `start()`
/// and `stop()` control the underlying tap.
public protocol EventSource: Sendable {
    func events() -> AsyncStream<MouseEvent>
    func start()
    func stop()
}
