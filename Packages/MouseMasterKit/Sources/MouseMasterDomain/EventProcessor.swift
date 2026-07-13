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
    private var consumedButtons: Set<Int> = []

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
            if let action = engine.action(for: event) {
                consumedButtons.insert(button.buttonNumber)
                return EventDecision(action: action, consume: true)
            }
            return .passThrough

        case .buttonUp(let button):
            // Consume the up iff we consumed its down; no action on release in M5.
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
}
