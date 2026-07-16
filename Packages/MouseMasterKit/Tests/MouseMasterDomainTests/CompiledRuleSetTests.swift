import Testing
@testable import MouseMasterDomain

@Suite("CompiledRuleSet")
struct CompiledRuleSetTests {
    private let triggerA = Trigger.button(.extra(3), click: .single, modifiers: [])
    private let triggerB = Trigger.button(.middle, click: .single, modifiers: [.command])

    @Test("compiles enabled mappings into a lookup")
    func compilesEnabled() {
        let set = CompiledRuleSet(mappings: [
            Mapping(trigger: triggerA, action: .doNothing),
            Mapping(trigger: triggerB, action: .system(.launchpad)),
        ])
        #expect(set.count == 2)
        #expect(set.action(for: triggerA) == .doNothing)
        #expect(set.action(for: triggerB) == .system(.launchpad))
    }

    // Edge: disabled mappings are excluded from the compiled set.
    @Test("skips disabled mappings")
    func skipsDisabled() {
        let set = CompiledRuleSet(mappings: [
            Mapping(trigger: triggerA, action: .doNothing, isEnabled: false),
        ])
        #expect(set.isEmpty)
        #expect(set.action(for: triggerA) == nil)
    }

    // Edge: duplicate triggers resolve last-wins and are recorded as conflicts.
    @Test("last mapping wins on a duplicate trigger")
    func lastWins() {
        let set = CompiledRuleSet(mappings: [
            Mapping(trigger: triggerA, action: .doNothing),
            Mapping(trigger: triggerA, action: .system(.mute)),
        ])
        #expect(set.action(for: triggerA) == .system(.mute))
        #expect(set.conflicts.contains(triggerA))
        #expect(set.count == 1)
    }

    // Edge: an unbound trigger looks up to nil.
    @Test("lookup miss returns nil")
    func lookupMiss() {
        let set = CompiledRuleSet(mappings: [Mapping(trigger: triggerA, action: .doNothing)])
        #expect(set.action(for: triggerB) == nil)
    }

    @Test("distinct triggers report no conflicts")
    func noConflicts() {
        let set = CompiledRuleSet(mappings: [
            Mapping(trigger: triggerA, action: .doNothing),
            Mapping(trigger: triggerB, action: .doNothing),
        ])
        #expect(set.conflicts.isEmpty)
    }

    // The recognizer defers a button only when it carries a long-press or gesture
    // binding for the exact modifiers held.
    @Test("hasDeferredTrigger detects long-press and gesture bindings")
    func deferredDetection() {
        let gestureButton = MouseButton.extra(4)
        let set = CompiledRuleSet(mappings: [
            Mapping(trigger: .gesture(gestureButton, .left, modifiers: []), action: .doNothing),
            Mapping(trigger: .button(.middle, click: .longPress, modifiers: []), action: .doNothing),
            Mapping(trigger: .button(.right, click: .single, modifiers: []), action: .doNothing),
        ])
        #expect(set.hasDeferredTrigger(for: gestureButton, modifiers: []))    // gesture
        #expect(set.hasDeferredTrigger(for: .middle, modifiers: []))          // long-press
        #expect(!set.hasDeferredTrigger(for: .right, modifiers: []))          // only single
        #expect(!set.hasDeferredTrigger(for: gestureButton, modifiers: [.command])) // modifier mismatch
    }
}
