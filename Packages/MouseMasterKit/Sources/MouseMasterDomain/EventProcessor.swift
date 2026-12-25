/// The outcome of evaluating one event against the active rules.
public struct EventDecision: Equatable, Sendable {
    /// Actions to run off the hot path, in order. Usually zero or one; two when
    /// an event first flushes an expired pending click and then fires its own.
    public let actions: [Action]
    /// Whether to swallow the original event (`true`) or pass it through.
    public let consume: Bool
    /// Set when a click is being held to see whether a second one follows; the
    /// caller must call `EventProcessor.expirePendingClick` after the delay.
    public let pendingClick: PendingClickExpiry?
    /// Buttons whose swallowed press turned out to be an ordinary drag: the
    /// caller must post a synthetic button-down for each *synchronously*,
    /// before letting later events through, so the app sees down → drags → up.
    public let replayPresses: [MouseButton]

    /// The first action, for the common single-action case.
    public var action: Action? { actions.first }

    public init(action: Action?, consume: Bool) {
        self.init(actions: action.map { [$0] } ?? [], consume: consume)
    }

    public init(
        actions: [Action],
        consume: Bool,
        pendingClick: PendingClickExpiry? = nil,
        replayPresses: [MouseButton] = []
    ) {
        self.actions = actions
        self.consume = consume
        self.pendingClick = pendingClick
        self.replayPresses = replayPresses
    }

    /// Deliver the event untouched and run nothing.
    public static let passThrough = EventDecision(action: nil, consume: false)
}

/// A timer request: after `delay` seconds, call
/// `EventProcessor.expirePendingClick(buttonNumber:releasedAt:using:)` with
/// these values to fire the held single click if no second click came.
public struct PendingClickExpiry: Equatable, Sendable {
    public let buttonNumber: Int
    /// The held click's button-up timestamp; identifies *this* pending click so a
    /// stale timer can't fire a newer one.
    public let releasedAt: Double
    public let delay: Double
}

/// Decides, per event, what the tap should do — the logic that runs on the
/// event-tap hot path.
///
/// Kept pure and free of CoreGraphics so it is fully unit-testable without a
/// running tap. Holds small per-button state: buttons whose *down* was
/// consumed (so the matching *up* is consumed too and an app never receives a
/// dangling half-press), presses deferred until release, and clicks held for a
/// possible double-click.
///
/// "Replace" semantics only: a matched trigger always consumes the original
/// event. There is no augment mode (fire *and* pass through).
public struct EventProcessor: Sendable {
    /// Distance (screen points) a held button must travel to count as a gesture.
    static let gestureDistance = 25.0
    /// How long (seconds) a button must be held to count as a long-press.
    static let longPressDuration = 0.4
    /// Max gap (seconds) from the first click's *up* to the second click's
    /// *down* for a double-click. Measured from the up, not the down, so a
    /// slower first press doesn't eat into the window. Shorter than the
    /// system's default double-click interval (0.5 s) because this delay is
    /// added to every single click on a button that also has a double binding.
    static let doubleClickInterval = 0.25
    /// Motion (screen points) after which a deferred press on a button with *no*
    /// gesture binding counts as a drag and is handed back to the app. Small so
    /// panning starts almost immediately; large enough to ignore hand jitter
    /// during a long-press.
    static let dragSlop = 4.0

    /// A button whose *down* was consumed by an instant single-click match, so
    /// its matching up is consumed too (no dangling half-press).
    private var consumedButtons: Set<Int> = []

    /// A deferred press in flight: its down was swallowed and the trigger is
    /// resolved on button-up from the accumulated motion and elapsed time.
    private struct Press {
        let start: Double
        let modifiers: ModifierKeys
        var dx = 0
        var dy = 0
        /// Set once the press was handed back to the app as a drag: from then
        /// on its motion and release pass through untouched.
        var released = false
        /// Set once the motion crossed the gesture threshold in a *bound*
        /// direction. Sticky, so later drift into an unbound direction never
        /// posts a synthetic press mid-gesture; the release decides the result.
        var committedToGesture = false
    }
    private var presses: [Int: Press] = [:]

    /// A completed click held back because its button has a double-click
    /// binding: fires as a single click when the window passes, or is upgraded
    /// to a double if a second matching down arrives first.
    private struct HeldClick {
        let button: MouseButton
        let modifiers: ModifierKeys
        let releasedAt: Double
    }
    private var heldClicks: [Int: HeldClick] = [:]

    public init() {}

    /// - Parameters:
    ///   - event: the observed event.
    ///   - engine: the current compiled rules (an immutable snapshot).
    ///   - isEnabled: the global kill switch; when `false`, everything passes.
    public mutating func decide(
        _ event: MouseEvent,
        using engine: RuleEngine,
        isEnabled: Bool
    ) -> EventDecision {
        guard isEnabled else {
            // Drop held clicks rather than firing them once remapping is off.
            heldClicks.removeAll()
            return .passThrough
        }

        // Any held click whose window has passed by this event's time fires
        // first, so actions stay in input order even if its timer is late.
        let flushed = flushExpiredClicks(before: event, using: engine)
        let decision = decideFresh(event, using: engine)
        guard !flushed.isEmpty else { return decision }
        return EventDecision(
            actions: flushed + decision.actions,
            consume: decision.consume,
            pendingClick: decision.pendingClick
        )
    }

    /// Fires the held click for `buttonNumber` as a single click, if it is
    /// still held and is the one released at `releasedAt` (a newer click on the
    /// same button invalidates an older timer). Returns the action to run.
    public mutating func expirePendingClick(
        buttonNumber: Int,
        releasedAt: Double,
        using engine: RuleEngine
    ) -> Action? {
        guard let held = heldClicks[buttonNumber], held.releasedAt == releasedAt else { return nil }
        heldClicks[buttonNumber] = nil
        return Self.singleClickAction(for: held, using: engine)
    }

    private mutating func decideFresh(_ event: MouseEvent, using engine: RuleEngine) -> EventDecision {
        switch event.kind {
        case .buttonDown(let button):
            // Second press of a double-click: fire on the down for responsiveness,
            // and consume the matching up.
            if let held = heldClicks[button.buttonNumber] {
                heldClicks[button.buttonNumber] = nil
                if held.modifiers == event.modifiers,
                   let action = engine.action(for: .button(button, click: .double, modifiers: held.modifiers)) {
                    consumedButtons.insert(button.buttonNumber)
                    return EventDecision(action: action, consume: true)
                }
                // Different modifiers: not a double. Release the held click now,
                // then treat this press on its own.
                let fresh = decideFresh(event, using: engine)
                return EventDecision(
                    actions: [Self.singleClickAction(for: held, using: engine)] + fresh.actions,
                    consume: fresh.consume,
                    pendingClick: fresh.pendingClick
                )
            }
            // Defer disambiguation only for buttons that carry a temporal/gesture
            // binding; every other button keeps the instant fire-on-press path,
            // so ordinary single-click mappings are unchanged.
            if engine.ruleSet.hasDeferredTrigger(for: button, modifiers: event.modifiers) {
                presses[button.buttonNumber] = Press(start: event.timestamp, modifiers: event.modifiers)
                return EventDecision(action: nil, consume: true) // swallow; decide on up
            }
            if let action = engine.action(for: event) {
                consumedButtons.insert(button.buttonNumber)
                return EventDecision(action: action, consume: true)
            }
            return .passThrough

        case .dragged(let deltaX, let deltaY):
            // Accumulate motion into any in-flight deferred press(es). If none is
            // active this is an ordinary drag and passes straight through.
            var replay: [MouseButton] = []
            var undecided = false
            for (number, var press) in presses where !press.released {
                press.dx += deltaX
                press.dy += deltaY
                let button = MouseButton(buttonNumber: number)
                switch press.committedToGesture ? .gesture : Self.classifyMotion(press, button: button, using: engine) {
                case .drag:
                    press.released = true
                    replay.append(button)
                case .gesture:
                    press.committedToGesture = true
                    undecided = true
                case .undecided:
                    undecided = true
                }
                presses[number] = press
            }
            if !replay.isEmpty {
                // Swallow this motion: the replayed down is posted now and must
                // reach the app before any further drag.
                return EventDecision(actions: [], consume: true, replayPresses: replay)
            }
            return undecided ? EventDecision(action: nil, consume: true) : .passThrough

        case .buttonUp(let button):
            if let press = presses.removeValue(forKey: button.buttonNumber) {
                if press.released {
                    return .passThrough // the app holds the replayed down; let it see the up
                }
                let trigger = Self.recognize(button: button, press: press, upTime: event.timestamp)
                // A plain click on a button with a double binding is held to see
                // whether a second click follows.
                if trigger == .button(button, click: .single, modifiers: press.modifiers),
                   engine.action(for: .button(button, click: .double, modifiers: press.modifiers)) != nil {
                    heldClicks[button.buttonNumber] = HeldClick(
                        button: button, modifiers: press.modifiers, releasedAt: event.timestamp
                    )
                    return EventDecision(
                        actions: [],
                        consume: true,
                        pendingClick: PendingClickExpiry(
                            buttonNumber: button.buttonNumber,
                            releasedAt: event.timestamp,
                            delay: Self.doubleClickInterval
                        )
                    )
                }
                if let action = engine.action(for: trigger) {
                    return EventDecision(action: action, consume: true)
                }
                // Nothing bound to what was recognized. A still press — short, or
                // held past an *unbound* long-press — is just a click: fire the
                // single mapping or replay the click, so a button with only
                // long-press/gesture bindings keeps its normal click. An unbound
                // gesture fires nothing: it only gets here if the motion crossed
                // the threshold in a bound direction (so it was swallowed as a
                // gesture) and then ended in an unbound one; a click replayed at
                // the end of that motion would be wrong.
                if case .gesture = trigger {
                    return EventDecision(action: nil, consume: true)
                }
                return EventDecision(
                    action: Self.singleClickAction(button: button, modifiers: press.modifiers, using: engine),
                    consume: true
                )
            }
            // Consume the up iff we consumed its down.
            if consumedButtons.remove(button.buttonNumber) != nil {
                return EventDecision(action: nil, consume: true)
            }
            return .passThrough

        case .scroll:
            if let action = engine.action(for: event) {
                return EventDecision(action: action, consume: true)
            }
            return .passThrough
        }
    }

    private enum MotionClass { case undecided, drag, gesture }

    /// What a deferred press's motion so far makes it. Without gesture
    /// bindings on the button, any motion past `dragSlop` rules out a
    /// long-press/click → drag. With gesture bindings, wait for the gesture
    /// threshold; then a bound direction is a gesture, an unbound one a drag.
    private static func classifyMotion(_ press: Press, button: MouseButton, using engine: RuleEngine) -> MotionClass {
        let distance = Double(press.dx * press.dx + press.dy * press.dy).squareRoot()
        let hasGesture = ScrollDirection.allCases.contains {
            engine.action(for: .gesture(button, $0, modifiers: press.modifiers)) != nil
        }
        guard hasGesture else { return distance >= dragSlop ? .drag : .undecided }
        guard distance >= gestureDistance,
              let direction = ScrollDirection(motionX: press.dx, motionY: press.dy)
        else { return .undecided }
        return engine.action(for: .gesture(button, direction, modifiers: press.modifiers)) == nil ? .drag : .gesture
    }

    /// Fires every held click whose window closed before `event`, oldest
    /// first. Includes the event's own button: a second press that arrives too
    /// late is a new click, and the held one must fire before it is handled.
    private mutating func flushExpiredClicks(before event: MouseEvent, using engine: RuleEngine) -> [Action] {
        guard !heldClicks.isEmpty else { return [] }
        let expired = heldClicks.filter { _, held in
            event.timestamp - held.releasedAt > Self.doubleClickInterval
        }
        var actions: [Action] = []
        for (number, held) in expired.sorted(by: { $0.value.releasedAt < $1.value.releasedAt }) {
            heldClicks[number] = nil
            actions.append(Self.singleClickAction(for: held, using: engine))
        }
        return actions
    }

    /// What a deferred click does once it's known to be a plain click: its
    /// single-click mapping, or — when none is bound — a replay of the original
    /// click, so the button keeps its normal behavior in the app. Shared by the
    /// double-click hold and the long-press/gesture deferral.
    private static func singleClickAction(
        button: MouseButton,
        modifiers: ModifierKeys,
        using engine: RuleEngine
    ) -> Action {
        engine.action(for: .button(button, click: .single, modifiers: modifiers))
            ?? .remapToButton(button)
    }

    private static func singleClickAction(for held: HeldClick, using engine: RuleEngine) -> Action {
        singleClickAction(button: held.button, modifiers: held.modifiers, using: engine)
    }

    /// Classifies a completed deferred press: a gesture if it moved past the
    /// distance threshold, else a long-press if held long enough, else a plain
    /// single click.
    private static func recognize(button: MouseButton, press: Press, upTime: Double) -> Trigger {
        let distance = Double(press.dx * press.dx + press.dy * press.dy).squareRoot()
        if distance >= gestureDistance, let direction = ScrollDirection(motionX: press.dx, motionY: press.dy) {
            return .gesture(button, direction, modifiers: press.modifiers)
        }
        if upTime - press.start >= longPressDuration {
            return .button(button, click: .longPress, modifiers: press.modifiers)
        }
        return .button(button, click: .single, modifiers: press.modifiers)
    }
}
