import Testing
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("MappingEditorViewModel")
struct MappingEditorViewModelTests {

    /// Event source that never yields — recording is not exercised here.
    final class NoopEventSource: EventSource, @unchecked Sendable {
        func events() -> AsyncStream<MouseEvent> { AsyncStream { _ in } }
        func start() {}
        func stop() {}
    }

    private func editor(existing: Mapping? = nil) -> MappingEditorViewModel {
        MappingEditorViewModel(existing: existing, source: NoopEventSource(), setRecording: { _ in })
    }

    private let aTrigger = Trigger.button(.extra(4), click: .single, modifiers: [])

    @Test("a new mapping is invalid until a trigger is set")
    func invalidUntilTrigger() {
        let vm = editor()
        #expect(!vm.isValid)
        #expect(vm.buildMapping() == nil)

        vm.trigger = aTrigger
        #expect(vm.isValid)
        #expect(vm.buildMapping() != nil)
    }

    @Test("builds a keystroke action from fields")
    func buildsKeystroke() {
        let vm = editor()
        vm.trigger = aTrigger
        vm.actionKind = .keystroke
        vm.keystroke = KeyStroke(keyCode: 8, modifiers: [.command])
        #expect(vm.buildMapping()?.action == .sendKeystroke(KeyStroke(keyCode: 8, modifiers: [.command])))
    }

    @Test("builds a system action from fields")
    func buildsSystem() {
        let vm = editor()
        vm.trigger = .scroll(.up, modifiers: [])
        vm.actionKind = .system
        vm.systemAction = .launchpad
        #expect(vm.buildMapping()?.action == .system(.launchpad))
    }

    // Editing decomposes the existing action back into the right fields.
    @Test("decomposes an existing action into fields")
    func decomposesExisting() {
        let mapping = Mapping(
            trigger: .button(.middle, click: .single, modifiers: []),
            action: .launchApp(bundleIdentifier: "com.apple.Safari")
        )
        let vm = editor(existing: mapping)
        #expect(vm.isEditing)
        #expect(vm.actionKind == .launchApp)
        #expect(vm.bundleIdentifier == "com.apple.Safari")
        #expect(vm.trigger == mapping.trigger)
    }

    // Editing preserves the mapping's identity so it updates in place.
    @Test("editing preserves the mapping id")
    func preservesID() {
        let mapping = Mapping(trigger: .button(.middle, click: .single, modifiers: []), action: .doNothing)
        let vm = editor(existing: mapping)
        #expect(vm.buildMapping()?.id == mapping.id)
    }

    // The gesture qualifier turns a recorded button into a gesture trigger.
    @Test("gesture qualifier produces a gesture trigger")
    func gestureQualifier() {
        let vm = editor()
        vm.trigger = aTrigger
        vm.triggerKind = .gesture
        vm.gestureDirection = .right
        #expect(vm.effectiveTrigger == .gesture(.extra(4), .right, modifiers: []))
        #expect(vm.buildMapping()?.trigger == .gesture(.extra(4), .right, modifiers: []))
    }

    @Test("long-press qualifier produces a long-press trigger")
    func longPressQualifier() {
        let vm = editor()
        vm.trigger = aTrigger
        vm.triggerKind = .longPress
        #expect(vm.effectiveTrigger == .button(.extra(4), click: .longPress, modifiers: []))
    }

    // Scroll triggers can't be held/flicked, so the qualifier is ignored.
    @Test("scroll trigger ignores the button qualifier")
    func scrollIgnoresQualifier() {
        let vm = editor()
        vm.trigger = .scroll(.up, modifiers: [])
        vm.triggerKind = .gesture
        #expect(!vm.isButtonTrigger)
        #expect(vm.effectiveTrigger == .scroll(.up, modifiers: []))
    }

    // Editing a gesture mapping round-trips through the pickers.
    @Test("decomposes an existing gesture into pickers")
    func decomposesGesture() {
        let mapping = Mapping(trigger: .gesture(.extra(5), .down, modifiers: [.control]), action: .doNothing)
        let vm = editor(existing: mapping)
        #expect(vm.triggerKind == .gesture)
        #expect(vm.gestureDirection == .down)
        #expect(vm.isButtonTrigger)
        #expect(vm.effectiveTrigger == mapping.trigger)
        #expect(vm.buildMapping()?.trigger == mapping.trigger)
    }

    @Test("decomposes an existing long-press into the kind picker")
    func decomposesLongPress() {
        let mapping = Mapping(trigger: .button(.middle, click: .longPress, modifiers: []), action: .doNothing)
        let vm = editor(existing: mapping)
        #expect(vm.triggerKind == .longPress)
        #expect(vm.effectiveTrigger == mapping.trigger)
    }
}
