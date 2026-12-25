import Testing
@testable import MouseMasterDomain

@Suite("RuleEngine")
struct RuleEngineTests {
    private func engine(_ mappings: [Mapping]) -> RuleEngine {
        RuleEngine(ruleSet: CompiledRuleSet(mappings: mappings))
    }

    // Happy path: a button press with exactly the bound modifiers fires.
    @Test("button press matches on exact modifiers")
    func exactMatch() {
        let trigger = Trigger.button(.extra(4), click: .single, modifiers: [.command])
        let e = engine([Mapping(trigger: trigger, action: .system(.missionControl))])
        let event = MouseEvent(kind: .buttonDown(.extra(4)), modifiers: [.command])
        #expect(e.action(for: event) == .system(.missionControl))
    }

    // Edge: extra modifiers held → different set → no match (exact semantics).
    @Test("a different modifier set does not match")
    func modifierMismatch() {
        let trigger = Trigger.button(.extra(4), click: .single, modifiers: [.command])
        let e = engine([Mapping(trigger: trigger, action: .system(.missionControl))])
        let event = MouseEvent(kind: .buttonDown(.extra(4)), modifiers: [.command, .shift])
        #expect(e.action(for: event) == nil)
    }

    // Edge: the engine fires on press; button-up yields nothing.
    @Test("button up yields no action")
    func buttonUpNoAction() {
        let trigger = Trigger.button(.left, click: .single, modifiers: [])
        let e = engine([Mapping(trigger: trigger, action: .doNothing)])
        #expect(e.action(for: MouseEvent(kind: .buttonUp(.left))) == nil)
    }

    // Edge: a disabled mapping never fires.
    @Test("disabled mapping does not fire")
    func disabledMapping() {
        let trigger = Trigger.button(.middle, click: .single, modifiers: [])
        let e = engine([Mapping(trigger: trigger, action: .doNothing, isEnabled: false)])
        #expect(e.action(for: MouseEvent(kind: .buttonDown(.middle))) == nil)
    }

    @Test("scroll matches on its derived direction")
    func scrollMatch() {
        let trigger = Trigger.scroll(.up, modifiers: [.control])
        let e = engine([Mapping(trigger: trigger, action: .system(.launchpad))])
        let event = MouseEvent(kind: .scroll(deltaX: 0, deltaY: 5), modifiers: [.control])
        #expect(e.action(for: event) == .system(.launchpad))
    }

    // A recognized trigger can be looked up directly, even for temporal kinds
    // the stateless recognizer cannot yet produce from an event.
    @Test("direct recognized-trigger lookup works")
    func directLookup() {
        let trigger = Trigger.button(.right, click: .double, modifiers: [])
        let e = engine([Mapping(trigger: trigger, action: .doNothing)])
        #expect(e.action(for: trigger) == .doNothing)
    }
}

@Suite("immediateTrigger")
struct ImmediateTriggerTests {
    @Test("button down becomes a single-click trigger")
    func buttonDown() {
        let event = MouseEvent(kind: .buttonDown(.extra(5)), modifiers: [.option])
        #expect(RuleEngine.immediateTrigger(for: event) == .button(.extra(5), click: .single, modifiers: [.option]))
    }

    @Test("button up implies no trigger")
    func buttonUp() {
        #expect(RuleEngine.immediateTrigger(for: MouseEvent(kind: .buttonUp(.left))) == nil)
    }

    @Test("a zero-delta scroll implies no trigger")
    func zeroScroll() {
        #expect(RuleEngine.immediateTrigger(for: MouseEvent(kind: .scroll(deltaX: 0, deltaY: 0))) == nil)
    }
}

@Suite("SystemAction catalog")
struct SystemActionCatalogTests {
    // The UI picker enumerates `allCases`; this guards the new space-switching
    // actions against accidental removal from the catalog.
    @Test("space switching actions are in the catalog")
    func spaceActionsPresent() {
        #expect(SystemAction.allCases.contains(.spaceLeft))
        #expect(SystemAction.allCases.contains(.spaceRight))
    }
}

@Suite("ScrollDirection derivation")
struct ScrollDirectionTests {
    @Test("vertical axis dominates")
    func vertical() {
        #expect(ScrollDirection(deltaX: 1, deltaY: 5) == .up)
        #expect(ScrollDirection(deltaX: 1, deltaY: -5) == .down)
    }

    @Test("horizontal axis dominates")
    func horizontal() {
        #expect(ScrollDirection(deltaX: 5, deltaY: 1) == .right)
        #expect(ScrollDirection(deltaX: -5, deltaY: 1) == .left)
    }

    @Test("a tie resolves to the vertical axis")
    func tie() {
        #expect(ScrollDirection(deltaX: 3, deltaY: 3) == .up)
        #expect(ScrollDirection(deltaX: 3, deltaY: -3) == .down)
    }

    @Test("zero delta yields nil")
    func zero() {
        #expect(ScrollDirection(deltaX: 0, deltaY: 0) == nil)
    }

    // Motion uses screen coordinates: +y is DOWN (opposite of the scroll init).
    @Test("motion direction treats +y as down")
    func motionDirection() {
        #expect(ScrollDirection(motionX: 30, motionY: 1) == .right)
        #expect(ScrollDirection(motionX: -30, motionY: 1) == .left)
        #expect(ScrollDirection(motionX: 1, motionY: 30) == .down)
        #expect(ScrollDirection(motionX: 1, motionY: -30) == .up)
        #expect(ScrollDirection(motionX: 0, motionY: 0) == nil)
    }
}

extension RuleEngineTests {
    // The profile convenience init compiles the profile's mappings, including
    // its enabled/disabled filtering.
    @Test("init(profile:) compiles the profile's mappings")
    func initFromProfile() {
        let enabled = Trigger.button(.extra(4), click: .single, modifiers: [])
        let disabled = Trigger.button(.extra(5), click: .single, modifiers: [])
        let profile = Profile(name: "P", scope: .global, mappings: [
            Mapping(trigger: enabled, action: .system(.mute)),
            Mapping(trigger: disabled, action: .doNothing, isEnabled: false),
        ])
        let e = RuleEngine(profile: profile)
        #expect(e.action(for: enabled) == .system(.mute))
        #expect(e.action(for: disabled) == nil)
    }

    @Test("init(profile:) with an empty profile matches nothing")
    func initFromEmptyProfile() {
        let e = RuleEngine(profile: Profile(name: "Empty", scope: .global))
        #expect(e.action(for: MouseEvent(kind: .buttonDown(.middle))) == nil)
    }

    // Drag motion alone never implies a trigger, even with modifiers held or
    // a bound button — gestures are recognized statefully elsewhere.
    @Test("dragged events imply no immediate trigger")
    func draggedNoTrigger() {
        #expect(RuleEngine.immediateTrigger(for: MouseEvent(kind: .dragged(deltaX: 40, deltaY: 0))) == nil)
        #expect(RuleEngine.immediateTrigger(
            for: MouseEvent(kind: .dragged(deltaX: 0, deltaY: -40), modifiers: [.command])
        ) == nil)
        let e = engine([Mapping(trigger: .gesture(.middle, .right, modifiers: []), action: .doNothing)])
        #expect(e.action(for: MouseEvent(kind: .dragged(deltaX: 100, deltaY: 0))) == nil)
    }

    @Test("zero-delta scroll implies no trigger")
    func zeroScrollNoTrigger() {
        #expect(RuleEngine.immediateTrigger(for: MouseEvent(kind: .scroll(deltaX: 0, deltaY: 0))) == nil)
    }
}
