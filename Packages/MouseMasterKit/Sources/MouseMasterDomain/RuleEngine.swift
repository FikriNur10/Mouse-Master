/// Resolves an input into the action it should trigger.
///
/// Wraps a `CompiledRuleSet` and adds *stateless* recognition: it derives the
/// immediate trigger a single `MouseEvent` implies and looks up its action.
/// Fires on button **press**; button-up yields nothing. Temporal recognition
/// (double-click, long-press, gestures) needs state kept across events and is
/// layered on by the recognizer in Milestone 5 — this engine stays pure.
public struct RuleEngine: Sendable {
    public let ruleSet: CompiledRuleSet

    public init(ruleSet: CompiledRuleSet) {
        self.ruleSet = ruleSet
    }

    public init(profile: Profile) {
        self.ruleSet = CompiledRuleSet(mappings: profile.mappings)
    }

    /// Looks up the action bound to an already-recognized trigger.
    public func action(for trigger: Trigger) -> Action? {
        ruleSet.action(for: trigger)
    }

    /// Derives the immediate trigger from a single event and looks up its
    /// action. Returns `nil` when the event implies no trigger (e.g. button-up)
    /// or nothing is bound to it.
    public func action(for event: MouseEvent) -> Action? {
        guard let trigger = Self.immediateTrigger(for: event) else { return nil }
        return ruleSet.action(for: trigger)
    }

    /// The trigger a single event immediately implies, if any.
    ///
    /// Public because the trigger recorder reuses it to turn a recorded event
    /// into a `Trigger` (button-down → single click, scroll → direction).
    public static func immediateTrigger(for event: MouseEvent) -> Trigger? {
        switch event.kind {
        case .buttonDown(let button):
            return .button(button, click: .single, modifiers: event.modifiers)
        case .buttonUp:
            return nil
        case .scroll(let deltaX, let deltaY):
            guard let direction = ScrollDirection(deltaX: deltaX, deltaY: deltaY) else {
                return nil
            }
            return .scroll(direction, modifiers: event.modifiers)
        case .dragged:
            // Motion carries no immediate trigger on its own; gestures are
            // recognized statefully in `EventProcessor` across a whole press.
            return nil
        }
    }
}

extension ScrollDirection {
    /// Derives a cardinal direction from scroll deltas.
    ///
    /// The dominant axis wins; ties resolve to the vertical axis. Returns `nil`
    /// for a zero delta. Sign convention: positive Y is up, positive X is right.
    init?(deltaX: Int, deltaY: Int) {
        if deltaX == 0 && deltaY == 0 { return nil }
        if abs(deltaY) >= abs(deltaX) {
            self = deltaY > 0 ? .up : .down
        } else {
            self = deltaX > 0 ? .right : .left
        }
    }
}
