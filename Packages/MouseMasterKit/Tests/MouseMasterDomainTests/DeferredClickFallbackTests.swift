import Testing
@testable import MouseMasterDomain

/// A button whose press is deferred (it has a long-press or gesture binding)
/// must keep its ordinary click when no single-click mapping exists.
@Suite("EventProcessor deferred-click fallback")
struct DeferredClickFallbackTests {
    private let button = MouseButton.middle

    private func engine(_ bindings: [(Trigger, Action)]) -> RuleEngine {
        RuleEngine(ruleSet: CompiledRuleSet(mappings: bindings.map { Mapping(trigger: $0.0, action: $0.1) }))
    }

    private func click(_ e: RuleEngine, holdFor duration: Double, modifiers: ModifierKeys = []) -> EventDecision {
        var p = EventProcessor()
        _ = p.decide(MouseEvent(kind: .buttonDown(button), modifiers: modifiers, timestamp: 0), using: e, isEnabled: true)
        return p.decide(MouseEvent(kind: .buttonUp(button), modifiers: modifiers, timestamp: duration), using: e, isEnabled: true)
    }

    private var longPressOnly: RuleEngine {
        engine([(.button(button, click: .longPress, modifiers: []), .system(.launchpad))])
    }

    // The bug: a short click on a long-press-only button was swallowed.
    @Test("short click on a long-press-only button is replayed")
    func longPressOnlyShortClick() {
        #expect(click(longPressOnly, holdFor: 0.1).actions == [.remapToButton(button)])
    }

    @Test("short click on a gesture-only button is replayed")
    func gestureOnlyShortClick() {
        let e = engine([(.gesture(button, .up, modifiers: []), .system(.missionControl))])
        #expect(click(e, holdFor: 0.1).actions == [.remapToButton(button)])
    }

    // Held past the threshold, but long-press isn't bound: just a slow click.
    @Test("slow click on a gesture-only button is replayed")
    func gestureOnlySlowClick() {
        let e = engine([(.gesture(button, .up, modifiers: []), .system(.missionControl))])
        #expect(click(e, holdFor: 0.8).actions == [.remapToButton(button)])
    }

    // Unchanged: a bound long-press still fires.
    @Test("long hold still fires the long-press")
    func longPressStillFires() {
        #expect(click(longPressOnly, holdFor: 0.6).actions == [.system(.launchpad)])
    }

    // Unchanged: a bound single click fires its mapping, not a replay.
    @Test("short click fires the single mapping when one exists")
    func singleMappingWins() {
        let e = engine([
            (.button(button, click: .longPress, modifiers: []), .system(.launchpad)),
            (.button(button, click: .single, modifiers: []), .system(.mute)),
        ])
        #expect(click(e, holdFor: 0.1).actions == [.system(.mute)])
    }

    // Motion on a long-press-only button is a drag, not a click: it is handed
    // back to the app (see the drag pass-through suite) and fires nothing.
    @Test("motion on a long-press-only button fires no click")
    func motionIsNotAClick() {
        var p = EventProcessor()
        let e = longPressOnly
        _ = p.decide(MouseEvent(kind: .buttonDown(button), timestamp: 0), using: e, isEnabled: true)
        let drag = p.decide(MouseEvent(kind: .dragged(deltaX: 60, deltaY: 0), timestamp: 0.05), using: e, isEnabled: true)
        #expect(drag.replayPresses == [button])
        let up = p.decide(MouseEvent(kind: .buttonUp(button), timestamp: 0.1), using: e, isEnabled: true)
        #expect(up.actions.isEmpty)
    }

    // Crossed the threshold in a bound direction, then ended in an unbound one:
    // the motion was already swallowed as a gesture, so nothing fires.
    @Test("a gesture ending in an unbound direction fires nothing")
    func unboundFinalDirection() {
        var p = EventProcessor()
        let e = engine([(.gesture(button, .up, modifiers: []), .system(.missionControl))])
        _ = p.decide(MouseEvent(kind: .buttonDown(button), timestamp: 0), using: e, isEnabled: true)
        _ = p.decide(MouseEvent(kind: .dragged(deltaX: 0, deltaY: -30), timestamp: 0.05), using: e, isEnabled: true)
        _ = p.decide(MouseEvent(kind: .dragged(deltaX: 80, deltaY: 0), timestamp: 0.1), using: e, isEnabled: true)
        let up = p.decide(MouseEvent(kind: .buttonUp(button), timestamp: 0.2), using: e, isEnabled: true)
        #expect(up.actions.isEmpty)
        #expect(up.consume)
    }

    // The release is still consumed: the down was swallowed, so passing the up
    // through would leave the app with a dangling half-press.
    @Test("the release is consumed when replaying")
    func upConsumed() {
        #expect(click(longPressOnly, holdFor: 0.1).consume)
    }
}
