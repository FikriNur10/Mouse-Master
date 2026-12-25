import Testing
@testable import MouseMasterDomain

@Suite("EventProcessor double-click")
struct DoubleClickTests {
    private let button = MouseButton.extra(4)
    private var single: Trigger { .button(button, click: .single, modifiers: []) }
    private var double: Trigger { .button(button, click: .double, modifiers: []) }

    private func engine(_ bindings: [(Trigger, Action)]) -> RuleEngine {
        RuleEngine(ruleSet: CompiledRuleSet(mappings: bindings.map { Mapping(trigger: $0.0, action: $0.1) }))
    }

    private var bothBound: RuleEngine {
        engine([(single, .system(.mute)), (double, .system(.missionControl))])
    }

    /// Drives one event; `t` is the timestamp in seconds.
    private func send(
        _ processor: inout EventProcessor,
        _ kind: MouseEvent.Kind,
        at t: Double,
        modifiers: ModifierKeys = [],
        engine: RuleEngine
    ) -> EventDecision {
        processor.decide(MouseEvent(kind: kind, modifiers: modifiers, timestamp: t), using: engine, isEnabled: true)
    }

    // Happy path: two quick clicks fire the double on the second press, and
    // nothing reaches the app.
    @Test("two clicks within the window fire the double on the second down")
    func doubleFires() {
        var p = EventProcessor()
        let e = bothBound
        #expect(send(&p, .buttonDown(button), at: 0, engine: e) == EventDecision(action: nil, consume: true))
        let up1 = send(&p, .buttonUp(button), at: 0.05, engine: e)
        #expect(up1.actions.isEmpty && up1.consume)
        #expect(up1.pendingClick == PendingClickExpiry(buttonNumber: button.buttonNumber, releasedAt: 0.05, delay: 0.25))

        let down2 = send(&p, .buttonDown(button), at: 0.2, engine: e)
        #expect(down2.actions == [.system(.missionControl)])
        #expect(down2.consume)
        let up2 = send(&p, .buttonUp(button), at: 0.25, engine: e)
        #expect(up2 == EventDecision(action: nil, consume: true))

        // The first click's timer firing afterwards must not also fire single.
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == nil)
    }

    @Test("a lone click fires the single mapping when its timer expires")
    func singleOnExpiry() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == .system(.mute))
        // Fires once only.
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == nil)
    }

    // Only the double is bound: a lone click must still behave as a normal click.
    @Test("with only a double bound, a lone click is replayed")
    func replayWhenSingleUnbound() {
        var p = EventProcessor()
        let e = engine([(double, .system(.missionControl))])
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == .remapToButton(button))
    }

    // Edge: the second press comes too late — two singles, never a double,
    // and the first fires before the second press is handled.
    @Test("a second click after the window is two singles")
    func tooSlow() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        let late = send(&p, .buttonDown(button), at: 0.5, engine: e) // timer hasn't run yet
        #expect(late.actions == [.system(.mute)]) // flushed first click
        #expect(late.consume) // new press deferred again
        let up = send(&p, .buttonUp(button), at: 0.55, engine: e)
        #expect(up.pendingClick?.releasedAt == 0.55)
    }

    // Exactly at the boundary still counts (window is inclusive). Timestamps are
    // exact binary fractions so the 0.25 s gap has no rounding error, and the
    // first press stays under the 0.4 s long-press threshold.
    @Test("a second press exactly at the window edge is a double")
    func boundary() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.25, engine: e)
        #expect(send(&p, .buttonDown(button), at: 0.5, engine: e).actions == [.system(.missionControl)])
    }

    // Edge: modifiers differ between the clicks → not a double.
    @Test("a second click with different modifiers is not a double")
    func modifierMismatch() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        let second = send(&p, .buttonDown(button), at: 0.1, modifiers: [.command], engine: e)
        #expect(second.actions == [.system(.mute)]) // held click released as single
        #expect(!second.actions.contains(.system(.missionControl)))
        #expect(!second.consume) // ⌘-click has no binding: passes through
    }

    // Edge: another button in the window leaves the held click alone; its
    // timer still fires the single.
    @Test("a different button inside the window does not affect the held click")
    func otherButton() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        #expect(send(&p, .buttonDown(.left), at: 0.1, engine: e) == .passThrough)
        #expect(send(&p, .buttonUp(.left), at: 0.12, engine: e) == .passThrough)
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == .system(.mute))
    }

    // A late timer from an older click must not fire a newer held click.
    @Test("a stale timer does not fire a newer held click")
    func staleTimer() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        _ = send(&p, .buttonDown(button), at: 1.0, engine: e) // flushes the first
        _ = send(&p, .buttonUp(button), at: 1.05, engine: e)  // holds a new one
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == nil)
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 1.05, using: e) == .system(.mute))
    }

    // No double binding → the instant single path is untouched (zero latency).
    @Test("without a double binding, single clicks fire instantly")
    func noLatencyWithoutDouble() {
        var p = EventProcessor()
        let e = engine([(single, .system(.mute))])
        let down = send(&p, .buttonDown(button), at: 0, engine: e)
        #expect(down.actions == [.system(.mute)])
        #expect(down.pendingClick == nil)
    }

    // A long-press on a button that also has a double binding is still a long-press.
    @Test("long-press still wins on a button with a double binding")
    func longPressCoexists() {
        var p = EventProcessor()
        let e = engine([
            (double, .system(.missionControl)),
            (.button(button, click: .longPress, modifiers: []), .system(.launchpad)),
        ])
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        let up = send(&p, .buttonUp(button), at: 0.6, engine: e)
        #expect(up.actions == [.system(.launchpad)])
        #expect(up.pendingClick == nil)
    }

    // Turning remapping off drops held clicks instead of firing them later.
    @Test("disabling remapping drops held clicks")
    func disableDrops() {
        var p = EventProcessor()
        let e = bothBound
        _ = send(&p, .buttonDown(button), at: 0, engine: e)
        _ = send(&p, .buttonUp(button), at: 0.05, engine: e)
        _ = p.decide(MouseEvent(kind: .buttonDown(.left), timestamp: 0.1), using: e, isEnabled: false)
        #expect(p.expirePendingClick(buttonNumber: button.buttonNumber, releasedAt: 0.05, using: e) == nil)
    }

    @Test("a double binding marks the button as deferred")
    func deferredLookup() {
        let set = CompiledRuleSet(mappings: [Mapping(trigger: double, action: .doNothing)])
        #expect(set.hasDeferredTrigger(for: button, modifiers: []))
        #expect(!set.hasDeferredTrigger(for: button, modifiers: [.shift]))
    }
}
