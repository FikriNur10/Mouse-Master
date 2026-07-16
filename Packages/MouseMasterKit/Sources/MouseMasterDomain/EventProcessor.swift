/// The outcome of evaluating one event against the active rules.
public struct EventDecision: Equatable, Sendable {
    /// The action to run off the hot path, if a mapping matched.
    public let action: Action?
    /// Whether to swallow the original event (`true`) or pass it through.
    public let consume: Bool

    public init(action: Action?, consume: Bool) {
        self.action = action
        self.consume = consume
    }

    /// Deliver the event untouched and run nothing.
    public static let passThrough = EventDecision(action: nil, consume: false)
}

/// Decides, per event, what the tap should do — the logic that runs on the
/// event-tap hot path.
///
/// Kept pure and free of CoreGraphics so it is fully unit-testable without a
/// running tap. Holds one small piece of state: the buttons whose *down* was
/// consumed, so the matching *up* is consumed too and an app never receives a
/// dangling half-press.
///
/// Milestone 5 is "replace" semantics only: a matched trigger always consumes
/// the original event. Augment mode (fire *and* pass through) is a later
/// refinement.
public struct EventProcessor: Sendable {
    /// Distance (screen points) a held button must travel to count as a gesture.
    static let gestureDistance = 25.0
    /// How long (seconds) a button must be held to count as a long-press.
    static let longPressDuration = 0.4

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
    }
    private var presses: [Int: Press] = [:]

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
        guard isEnabled else { return .passThrough }

        switch event.kind {
        case .buttonDown(let button):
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
            guard !presses.isEmpty else { return .passThrough }
            for key in presses.keys {
                presses[key]?.dx += deltaX
                presses[key]?.dy += deltaY
            }
            return EventDecision(action: nil, consume: true) // mid-gesture; swallow motion

        case .buttonUp(let button):
            if let press = presses.removeValue(forKey: button.buttonNumber) {
                let trigger = Self.recognize(button: button, press: press, upTime: event.timestamp)
                return EventDecision(action: engine.action(for: trigger), consume: true)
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
