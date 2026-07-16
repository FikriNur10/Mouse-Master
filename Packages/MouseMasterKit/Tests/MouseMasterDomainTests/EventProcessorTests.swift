import Testing
@testable import MouseMasterDomain

@Suite("EventProcessor")
struct EventProcessorTests {
    private let button = MouseButton.extra(4)

    private func engine(binding trigger: Trigger, to action: Action) -> RuleEngine {
        RuleEngine(ruleSet: CompiledRuleSet(mappings: [Mapping(trigger: trigger, action: action)]))
    }

    private var mappedEngine: RuleEngine {
        engine(binding: .button(button, click: .single, modifiers: []), to: .system(.missionControl))
    }

    // Happy path: a matched press dispatches the action and consumes the event.
    @Test("matched button press dispatches and consumes")
    func matchedPress() {
        var processor = EventProcessor()
        let decision = processor.decide(
            MouseEvent(kind: .buttonDown(button)), using: mappedEngine, isEnabled: true
        )
        #expect(decision.action == .system(.missionControl))
        #expect(decision.consume)
    }

    // The up of a consumed button is also consumed, with no action — no dangling
    // half-press reaches the app.
    @Test("button up of a consumed button is consumed silently")
    func consumedUp() {
        var processor = EventProcessor()
        _ = processor.decide(MouseEvent(kind: .buttonDown(button)), using: mappedEngine, isEnabled: true)
        let up = processor.decide(MouseEvent(kind: .buttonUp(button)), using: mappedEngine, isEnabled: true)
        #expect(up.action == nil)
        #expect(up.consume)
    }

    // The up of a button we never consumed passes through untouched.
    @Test("button up of an unconsumed button passes through")
    func unconsumedUp() {
        var processor = EventProcessor()
        let up = processor.decide(MouseEvent(kind: .buttonUp(button)), using: mappedEngine, isEnabled: true)
        #expect(up == .passThrough)
    }

    // No mapping → pass through, run nothing.
    @Test("unmapped press passes through")
    func unmappedPress() {
        var processor = EventProcessor()
        let decision = processor.decide(
            MouseEvent(kind: .buttonDown(.middle)), using: mappedEngine, isEnabled: true
        )
        #expect(decision == .passThrough)
    }

    // Kill switch off → everything passes, even a mapped press.
    @Test("disabled passes everything through")
    func disabled() {
        var processor = EventProcessor()
        let decision = processor.decide(
            MouseEvent(kind: .buttonDown(button)), using: mappedEngine, isEnabled: false
        )
        #expect(decision == .passThrough)
    }

    @Test("matched scroll dispatches and consumes")
    func matchedScroll() {
        let scrollEngine = engine(binding: .scroll(.up, modifiers: [.command]), to: .doNothing)
        var processor = EventProcessor()
        let decision = processor.decide(
            MouseEvent(kind: .scroll(deltaX: 0, deltaY: 3), modifiers: [.command]),
            using: scrollEngine, isEnabled: true
        )
        #expect(decision.action == .doNothing)
        #expect(decision.consume)
    }

    // The headline use case: horizontal scroll left → switch to the space on the
    // left (the mouse equivalent of a 4-finger trackpad swipe). Negative deltaX
    // is left; the whole path (event → scroll trigger → action) must resolve.
    @Test("scroll left switches to the left space")
    func scrollLeftSwitchesSpace() {
        let spaceEngine = engine(binding: .scroll(.left, modifiers: []), to: .system(.spaceLeft))
        var processor = EventProcessor()
        let decision = processor.decide(
            MouseEvent(kind: .scroll(deltaX: -3, deltaY: 0)),
            using: spaceEngine, isEnabled: true
        )
        #expect(decision.action == .system(.spaceLeft))
        #expect(decision.consume)
    }

    // Hold + flick past the distance threshold resolves to a gesture on release.
    @Test("hold + flick past the threshold fires a gesture")
    func gestureFlick() {
        let engine = engine(binding: .gesture(button, .right, modifiers: []), to: .doNothing)
        var processor = EventProcessor()
        let down = processor.decide(MouseEvent(kind: .buttonDown(button), timestamp: 0), using: engine, isEnabled: true)
        #expect(down.action == nil)   // deferred: not fired on press
        #expect(down.consume)         // but swallowed
        _ = processor.decide(MouseEvent(kind: .dragged(deltaX: 30, deltaY: 2), timestamp: 0.05), using: engine, isEnabled: true)
        let up = processor.decide(MouseEvent(kind: .buttonUp(button), timestamp: 0.1), using: engine, isEnabled: true)
        #expect(up.action == .doNothing)
        #expect(up.consume)
    }

    // Holding past the duration (without moving) resolves to a long-press.
    @Test("holding past the duration fires a long-press")
    func longPress() {
        let engine = engine(binding: .button(button, click: .longPress, modifiers: []), to: .system(.mute))
        var processor = EventProcessor()
        _ = processor.decide(MouseEvent(kind: .buttonDown(button), timestamp: 0), using: engine, isEnabled: true)
        let up = processor.decide(MouseEvent(kind: .buttonUp(button), timestamp: 0.5), using: engine, isEnabled: true)
        #expect(up.action == .system(.mute))
        #expect(up.consume)
    }

    // A quick, still click on a gesture button falls back to single-click.
    @Test("a quick click on a gesture button falls back to single")
    func deferredQuickClickIsSingle() {
        let engine = RuleEngine(ruleSet: CompiledRuleSet(mappings: [
            Mapping(trigger: .gesture(button, .right, modifiers: []), action: .doNothing),
            Mapping(trigger: .button(button, click: .single, modifiers: []), action: .system(.mute)),
        ]))
        var processor = EventProcessor()
        _ = processor.decide(MouseEvent(kind: .buttonDown(button), timestamp: 0), using: engine, isEnabled: true)
        let up = processor.decide(MouseEvent(kind: .buttonUp(button), timestamp: 0.1), using: engine, isEnabled: true)
        #expect(up.action == .system(.mute)) // single, not gesture
    }

    // A drag with no deferred press in flight is an ordinary drag — pass through.
    @Test("a drag with no active press passes through")
    func idleDragPassesThrough() {
        let engine = engine(binding: .button(button, click: .single, modifiers: []), to: .doNothing)
        var processor = EventProcessor()
        let drag = processor.decide(MouseEvent(kind: .dragged(deltaX: 40, deltaY: 0)), using: engine, isEnabled: true)
        #expect(drag == .passThrough)
    }

    // Each consumed down is matched by exactly one consumed up (state clears).
    @Test("consumed-button state clears after the up")
    func stateClears() {
        var processor = EventProcessor()
        _ = processor.decide(MouseEvent(kind: .buttonDown(button)), using: mappedEngine, isEnabled: true)
        _ = processor.decide(MouseEvent(kind: .buttonUp(button)), using: mappedEngine, isEnabled: true)
        // A second up (no matching down) must now pass through.
        let secondUp = processor.decide(MouseEvent(kind: .buttonUp(button)), using: mappedEngine, isEnabled: true)
        #expect(secondUp == .passThrough)
    }
}

@Suite("Configuration.activeGlobalMappings")
struct ActiveGlobalMappingsTests {
    private let mapping = Mapping(trigger: .button(.extra(3), click: .single, modifiers: []), action: .doNothing)

    @Test("returns the enabled global profile's mappings")
    func globalMappings() {
        let config = Configuration(profiles: [Profile(name: "G", scope: .global, mappings: [mapping])])
        #expect(config.activeGlobalMappings == [mapping])
    }

    @Test("ignores app-scoped and disabled profiles")
    func ignoresOthers() {
        let config = Configuration(profiles: [
            Profile(name: "App", scope: .app(bundleIdentifier: "x"), mappings: [mapping]),
            Profile(name: "Disabled", scope: .global, isEnabled: false, mappings: [mapping]),
        ])
        #expect(config.activeGlobalMappings.isEmpty)
    }
}
