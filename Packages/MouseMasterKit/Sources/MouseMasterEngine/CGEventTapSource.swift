import CoreGraphics
import Foundation
import MouseMasterDomain

/// Magic value stamped (via the event source's user data) on every event this
/// app synthesizes, so the tap can recognize and skip its own output — a
/// remapped click must not re-enter the tap and re-trigger or infinitely loop
/// (e.g. X→Y with Y→X). Chosen arbitrarily; only its uniqueness matters.
let mouseMasterSyntheticEventMarker: Int64 = 0x4D4D_5359 // "MMSY"

/// Whether an event carrying `userData` was synthesized by this app.
func isMouseMasterSynthetic(_ userData: Int64) -> Bool {
    userData == mouseMasterSyntheticEventMarker
}

/// Holds the state the C tap callback needs. Passed to the tap as an opaque
/// `refcon` and reconstructed via `Unmanaged` inside the callback.
///
/// `@unchecked Sendable` with a clear ownership split:
/// - `engine` / `enabled` are swapped from the main actor and read on the tap
///   thread — guarded by `stateLock` (the atomic rule-snapshot swap).
/// - `processor` is touched **only** on the tap thread (in `decide`), so it
///   needs no lock.
/// - `subscribers` (the broadcast) and `tap` are guarded by their own locks.
private final class TapContext: @unchecked Sendable {
    private let dispatch: @Sendable (Action) -> Void

    private let stateLock = NSLock()
    private var engine = RuleEngine(ruleSet: CompiledRuleSet(mappings: []))
    private var enabled = true

    private var processor = EventProcessor() // tap-thread only

    // Broadcast: one continuation per subscriber, so several consumers can
    // observe the same input independently.
    private let subLock = NSLock()
    private var subscribers: [Int: AsyncStream<MouseEvent>.Continuation] = [:]
    private var nextSubscriberID = 0

    private let tapLock = NSLock()
    private var tap: CFMachPort?

    init(dispatch: @escaping @Sendable (Action) -> Void) {
        self.dispatch = dispatch
    }

    func updateEngine(_ engine: RuleEngine) { stateLock.lock(); self.engine = engine; stateLock.unlock() }
    func setEnabled(_ enabled: Bool) { stateLock.lock(); self.enabled = enabled; stateLock.unlock() }

    // MARK: Broadcast

    func makeStream() -> AsyncStream<MouseEvent> {
        AsyncStream(bufferingPolicy: .bufferingNewest(256)) { continuation in
            subLock.lock()
            let id = nextSubscriberID
            nextSubscriberID += 1
            subscribers[id] = continuation
            subLock.unlock()
            continuation.onTermination = { [weak self] _ in
                self?.removeSubscriber(id)
            }
        }
    }

    private func removeSubscriber(_ id: Int) {
        subLock.lock(); subscribers[id] = nil; subLock.unlock()
    }

    func observe(_ event: MouseEvent) {
        // Hot path: with no subscribers (the common case — debug view closed and
        // not recording) skip the array allocation entirely. Avoids per-event work
        // for high-frequency drag events on the tap thread.
        subLock.lock()
        if subscribers.isEmpty { subLock.unlock(); return }
        let continuations = Array(subscribers.values)
        subLock.unlock()
        for continuation in continuations { continuation.yield(event) }
    }

    // MARK: Decision & dispatch

    /// Decides consume-vs-pass for an event. Called only on the tap thread.
    func decide(_ event: MouseEvent) -> EventDecision {
        stateLock.lock()
        let engine = self.engine
        let enabled = self.enabled
        stateLock.unlock()
        return processor.decide(event, using: engine, isEnabled: enabled)
    }

    func run(_ action: Action) { dispatch(action) }

    // MARK: Tap re-enable

    func setTap(_ tap: CFMachPort) { tapLock.lock(); self.tap = tap; tapLock.unlock() }

    func reEnable() {
        tapLock.lock(); let tap = self.tap; tapLock.unlock()
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}

/// The C tap callback. Captures nothing so it converts to a C function pointer.
/// Runs synchronously on the tap thread in the OS event path — it stays lean:
/// observe, decide, enqueue, return.
private func tapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        context.reEnable()
        return Unmanaged.passUnretained(event)
    }

    // Pass our own synthesized events straight through: without this a remapped
    // click (`remapToButton`) re-enters here and could re-trigger or loop.
    if isMouseMasterSynthetic(event.getIntegerValueField(.eventSourceUserData)) {
        return Unmanaged.passUnretained(event)
    }

    guard let mouseEvent = translate(event, ofType: type) else {
        return Unmanaged.passUnretained(event) // unmodeled type: pass through
    }

    context.observe(mouseEvent) // feed every subscriber (debug log, recorder)

    let decision = context.decide(mouseEvent)
    if let action = decision.action {
        context.run(action) // dispatched off-thread; returns immediately
    }
    return decision.consume ? nil : Unmanaged.passUnretained(event)
}

/// `EventSource` + `RemappingEngine` backed by a CoreGraphics session event tap.
///
/// Active (`.defaultTap`, needs Accessibility): it can consume and remap events,
/// and broadcasts every translated event to any number of observers. Runs on a
/// dedicated `userInteractive` thread with its own run loop, isolated from the
/// main thread so UI work can never stall event delivery.
public final class CGEventTapSource: EventSource, RemappingEngine, @unchecked Sendable {
    private let context: TapContext

    private let lock = NSLock()
    private var runLoop: CFRunLoop?
    private var thread: Thread?
    private var isRunning = false

    public init(dispatcher: ActionDispatching) {
        let dispatch: @Sendable (Action) -> Void = { action in
            Task { await dispatcher.dispatch(action) }
        }
        self.context = TapContext(dispatch: dispatch)
    }

    // MARK: - EventSource

    public func events() -> AsyncStream<MouseEvent> { context.makeStream() }

    // MARK: - RemappingEngine

    public func updateRules(_ engine: RuleEngine) { context.updateEngine(engine) }
    public func setEnabled(_ isEnabled: Bool) { context.setEnabled(isEnabled) }

    public func start() {
        lock.lock()
        guard !isRunning else { lock.unlock(); return }
        isRunning = true
        lock.unlock()

        let thread = Thread { [weak self] in
            self?.runTapLoop()
        }
        thread.name = "com.mousemaster.eventtap"
        thread.qualityOfService = .userInteractive

        lock.lock(); self.thread = thread; lock.unlock()
        thread.start()
    }

    public func stop() {
        lock.lock()
        guard isRunning else { lock.unlock(); return }
        isRunning = false
        let runLoop = self.runLoop
        self.runLoop = nil
        self.thread = nil
        lock.unlock()

        if let runLoop { CFRunLoopStop(runLoop) }
    }

    /// Runs on the dedicated tap thread until `stop()` stops its run loop.
    private func runTapLoop() {
        let mask = eventMask(
            .leftMouseDown, .leftMouseUp,
            .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp,
            .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
            .scrollWheel
        )

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap, // active: may consume/modify events (needs Accessibility)
            eventsOfInterest: mask,
            callback: tapCallback,
            userInfo: Unmanaged.passUnretained(context).toOpaque()
        ) else {
            lock.lock(); isRunning = false; lock.unlock()
            return
        }
        context.setTap(tap)

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            lock.lock(); isRunning = false; lock.unlock()
            return
        }

        let runLoop = CFRunLoopGetCurrent()
        lock.lock(); self.runLoop = runLoop; lock.unlock()

        CFRunLoopAddSource(runLoop, source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        CFRunLoopRun() // blocks until stop() calls CFRunLoopStop

        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(runLoop, source, .commonModes)
        CFMachPortInvalidate(tap)
    }
}

/// Builds a `CGEventMask` from a list of event types.
private func eventMask(_ types: CGEventType...) -> CGEventMask {
    types.reduce(0) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
}
