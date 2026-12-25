import Testing
@testable import MouseMasterDomain

/// A deferred button (long-press / gesture / double binding) whose motion can't
/// become a bound gesture must hand the drag back to the app: replay the press
/// once, then pass the rest of the drag and the release through.
@Suite("EventProcessor drag pass-through")
struct DragPassThroughTests {
    private let button = MouseButton.middle

    private func engine(_ bindings: [(Trigger, Action)]) -> RuleEngine {
        RuleEngine(ruleSet: CompiledRuleSet(mappings: bindings.map { Mapping(trigger: $0.0, action: $0.1) }))
    }

    private var longPressOnly: RuleEngine {
        engine([(.button(button, click: .longPress, modifiers: []), .system(.launchpad))])
    }

    private var gestureUpOnly: RuleEngine {
        engine([(.gesture(button, .up, modifiers: []), .system(.missionControl))])
    }

    private func down(_ p: inout EventProcessor, _ e: RuleEngine) -> EventDecision {
        p.decide(MouseEvent(kind: .buttonDown(button), timestamp: 0), using: e, isEnabled: true)
    }

    private func drag(_ p: inout EventProcessor, _ e: RuleEngine, _ dx: Int, _ dy: Int, at t: Double = 0.05) -> EventDecision {
        p.decide(MouseEvent(kind: .dragged(deltaX: dx, deltaY: dy), timestamp: t), using: e, isEnabled: true)
    }

    private func up(_ p: inout EventProcessor, _ e: RuleEngine, at t: Double = 0.3) -> EventDecision {
        p.decide(MouseEvent(kind: .buttonUp(button), timestamp: t), using: e, isEnabled: true)
    }

    // Happy path: no gestures bound → a few points of motion hands the drag back.
    @Test("with no gesture bound, motion past the slop replays the press")
    func slopReleases() {
        var p = EventProcessor()
        let e = longPressOnly
        _ = down(&p, e)
        let small = drag(&p, e, 2, 0)
        #expect(small.consume && small.replayPresses.isEmpty) // still could be a long-press

        let past = drag(&p, e, 3, 0) // total 5 pt ≥ 4 pt slop
        #expect(past.replayPresses == [button])
        #expect(past.consume) // the down must reach the app before more drags
        #expect(past.actions.isEmpty)

        #expect(drag(&p, e, 10, 0) == .passThrough)
        #expect(up(&p, e) == .passThrough) // app holds the replayed down
    }

    @Test("the press is replayed only once per drag")
    func replayOnce() {
        var p = EventProcessor()
        let e = longPressOnly
        _ = down(&p, e)
        _ = drag(&p, e, 10, 0)
        #expect(drag(&p, e, 10, 0).replayPresses.isEmpty)
    }

    // With gestures bound, the decision waits for the gesture threshold.
    @Test("an unbound direction past the gesture threshold replays the press")
    func unboundDirectionReleases() {
        var p = EventProcessor()
        let e = gestureUpOnly
        _ = down(&p, e)
        #expect(drag(&p, e, 20, 0).replayPresses.isEmpty) // < 25 pt: undecided
        #expect(drag(&p, e, 10, 0).replayPresses == [button]) // 30 pt right: unbound
        #expect(up(&p, e) == .passThrough)
    }

    // Unchanged: a bound gesture is still recognized and swallowed.
    @Test("a bound gesture is still recognized")
    func boundGestureStillFires() {
        var p = EventProcessor()
        let e = gestureUpOnly
        _ = down(&p, e)
        #expect(drag(&p, e, 0, -30).replayPresses.isEmpty)
        #expect(up(&p, e).actions == [.system(.missionControl)])
    }

    // Unchanged: a still hold is still a long-press, never replayed.
    @Test("a still hold is still a long-press")
    func stillHold() {
        var p = EventProcessor()
        let e = longPressOnly
        _ = down(&p, e)
        _ = drag(&p, e, 1, 1) // jitter under the slop
        #expect(up(&p, e, at: 0.6).actions == [.system(.launchpad)])
    }

    // A replayed drag must not also fire the click fallback on release.
    @Test("releasing a replayed drag fires nothing")
    func noClickAfterDrag() {
        var p = EventProcessor()
        let e = longPressOnly
        _ = down(&p, e)
        _ = drag(&p, e, 10, 0)
        #expect(up(&p, e, at: 0.1).actions.isEmpty)
    }

    // Ordinary buttons (no deferral) were never affected.
    @Test("drags with no deferred press pass straight through")
    func ordinaryDrag() {
        var p = EventProcessor()
        #expect(drag(&p, longPressOnly, 50, 0) == .passThrough)
    }
}
