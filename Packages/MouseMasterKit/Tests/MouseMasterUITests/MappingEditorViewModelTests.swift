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

// MARK: - Recording

extension MappingEditorViewModelTests {
    private func recordingEditor() -> (MappingEditorViewModel, ControllableEventSource, RecordingLog) {
        let source = ControllableEventSource()
        let log = RecordingLog()
        let vm = MappingEditorViewModel(existing: nil, source: source, setRecording: { log.calls.append($0) })
        return (vm, source, log)
    }

    @MainActor
    final class RecordingLog {
        var calls: [Bool] = []
    }

    @Test("recording captures the first button press with its modifiers")
    func recordsButtonPress() async {
        let (vm, source, log) = recordingEditor()
        vm.startRecording()
        #expect(vm.isRecording)
        #expect(log.calls == [true])
        #expect(await waitUntil { source.subscriptions == 1 })

        source.send(MouseEvent(kind: .buttonDown(.extra(4)), modifiers: [.command]))
        #expect(await waitUntil { !vm.isRecording })
        #expect(vm.trigger == .button(.extra(4), click: .single, modifiers: [.command]))
        #expect(log.calls == [true, false])
    }

    // Events that imply no trigger (button-up, drag, zero scroll) are skipped,
    // and recording continues until a real one arrives.
    @Test("recording ignores events that imply no trigger")
    func skipsNonTriggerEvents() async {
        let (vm, source, _) = recordingEditor()
        vm.startRecording()
        #expect(await waitUntil { source.subscriptions == 1 })

        source.send(MouseEvent(kind: .buttonUp(.left)))
        source.send(MouseEvent(kind: .dragged(deltaX: 50, deltaY: 0)))
        source.send(MouseEvent(kind: .scroll(deltaX: 0, deltaY: 0)))
        source.send(MouseEvent(kind: .scroll(deltaX: 0, deltaY: -3)))
        #expect(await waitUntil { !vm.isRecording })
        #expect(vm.trigger == .scroll(.down, modifiers: []))
    }

    @Test("starting twice does not subscribe or signal twice")
    func startIsIdempotent() async {
        let (vm, source, log) = recordingEditor()
        vm.startRecording()
        vm.startRecording()
        #expect(await waitUntil { source.subscriptions >= 1 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(source.subscriptions == 1)
        #expect(log.calls == [true])
    }

    // Cancel must release suppression and keep whatever trigger was there.
    @Test("cancel stops recording without changing the trigger")
    func cancelKeepsTrigger() async {
        let existing = Mapping(trigger: .button(.middle, click: .single, modifiers: []), action: .doNothing)
        let source = ControllableEventSource()
        let log = RecordingLog()
        let vm = MappingEditorViewModel(existing: existing, source: source, setRecording: { log.calls.append($0) })

        vm.startRecording()
        #expect(await waitUntil { source.subscriptions == 1 })
        vm.cancelRecording()
        source.send(MouseEvent(kind: .buttonDown(.extra(7))))
        try? await Task.sleep(for: .milliseconds(50))

        #expect(!vm.isRecording)
        #expect(vm.trigger == existing.trigger)
        #expect(log.calls == [true, false])
    }

    @Test("recording can be restarted after finishing")
    func restartAfterFinish() async {
        let (vm, source, log) = recordingEditor()
        vm.startRecording()
        vm.cancelRecording()
        vm.startRecording()
        #expect(vm.isRecording)
        #expect(await waitUntil { source.subscriptions == 2 })
        source.send(MouseEvent(kind: .buttonDown(.right)))
        #expect(await waitUntil { !vm.isRecording })
        #expect(vm.trigger == .button(.right, click: .single, modifiers: []))
        #expect(log.calls == [true, false, true, false])
    }
}

// MARK: - Picker labels

extension MappingEditorViewModelTests {
    @Test("every action kind has a distinct, non-empty label")
    func actionKindLabels() {
        let labels = ActionKind.allCases.map(\.label)
        #expect(labels.allSatisfy { !$0.isEmpty })
        #expect(Set(labels).count == ActionKind.allCases.count)
        #expect(ActionKind.remapButton.label == "Remap to Button")
    }

    @Test("every trigger kind has a distinct, non-empty label")
    func triggerKindLabels() {
        let labels = TriggerKind.allCases.map(\.label)
        #expect(labels.allSatisfy { !$0.isEmpty })
        #expect(Set(labels).count == TriggerKind.allCases.count)
        #expect(TriggerKind.gesture.label == "Gesture (hold + flick)")
    }
}

// MARK: - Double click

extension MappingEditorViewModelTests {
    @Test("double-click qualifier produces a double-click trigger")
    func doubleQualifier() {
        let vm = editor()
        vm.trigger = aTrigger
        vm.triggerKind = .double
        #expect(vm.effectiveTrigger == .button(.extra(4), click: .double, modifiers: []))
    }

    @Test("decomposes an existing double-click into the kind picker")
    func decomposesDouble() {
        let mapping = Mapping(trigger: .button(.middle, click: .double, modifiers: [.option]), action: .doNothing)
        let vm = editor(existing: mapping)
        #expect(vm.triggerKind == .double)
        #expect(vm.trigger == .button(.middle, click: .single, modifiers: [.option]))
        #expect(vm.buildMapping()?.trigger == mapping.trigger)
    }
}
