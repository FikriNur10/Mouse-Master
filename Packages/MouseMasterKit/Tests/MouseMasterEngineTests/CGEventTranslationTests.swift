import Testing
import CoreGraphics
import MouseMasterDomain
@testable import MouseMasterEngine

@Suite("ModifierKeys from CGEventFlags")
struct ModifierFlagsTests {

    @Test("each flag maps to its modifier")
    func mapsEachModifier() {
        #expect(ModifierKeys(cgFlags: .maskCommand).contains(.command))
        #expect(ModifierKeys(cgFlags: .maskAlternate).contains(.option))
        #expect(ModifierKeys(cgFlags: .maskControl).contains(.control))
        #expect(ModifierKeys(cgFlags: .maskShift).contains(.shift))
    }

    @Test("combined flags map to combined modifiers")
    func mapsCombination() {
        #expect(ModifierKeys(cgFlags: [.maskCommand, .maskShift]) == [.command, .shift])
    }

    @Test("no flags maps to no modifiers")
    func emptyFlags() {
        #expect(ModifierKeys(cgFlags: []).isEmpty)
    }
}

@Suite("ModifierKeys to key codes")
struct ModifierKeyCodeTests {

    // Each modifier resolves to its Carbon virtual key code, so symbolic hotkeys
    // can synthesize the modifier as a real key-press.
    @Test("each modifier maps to its key code")
    func mapsEach() {
        #expect(ModifierKeys.command.modifierKeyCodes == [55])
        #expect(ModifierKeys.shift.modifierKeyCodes == [56])
        #expect(ModifierKeys.option.modifierKeyCodes == [58])
        #expect(ModifierKeys.control.modifierKeyCodes == [59])
    }

    // Order is stable (command, shift, option, control) so the press/release
    // sequence is deterministic.
    @Test("combined modifiers map in a stable order")
    func stableOrder() {
        let mods: ModifierKeys = [.control, .command]
        #expect(mods.modifierKeyCodes == [55, 59])
    }

    @Test("empty set yields no key codes")
    func emptySet() {
        #expect(ModifierKeys().modifierKeyCodes.isEmpty)
    }
}

@Suite("Synthetic event marker")
struct SyntheticEventMarkerTests {

    // The tap skips events carrying this app's marker so a remap can't loop.
    @Test("the app's own marker is recognized")
    func recognizesMarker() {
        #expect(isMouseMasterSynthetic(mouseMasterSyntheticEventMarker))
    }

    // Edge: real events (userData 0) and any other value are not our own.
    @Test("foreign user data is not treated as synthetic")
    func rejectsOthers() {
        #expect(!isMouseMasterSynthetic(0))
        #expect(!isMouseMasterSynthetic(12345))
    }
}

@Suite("Symbolic hotkey key flags")
struct SymbolicHotkeyFlagsTests {

    // Arrow keys report as numeric-pad AND Fn keys; the Spaces handler validates
    // both, so ⌃←/⌃→ are ignored unless the synthetic event carries the full
    // real-arrow signature. This is the switch-desktop fix.
    @Test("arrow keys gain the numeric-pad and Fn flags alongside modifiers")
    func arrowsGainArrowFlags() {
        let flags = symbolicHotkeyKeyFlags(keyCode: 123, modifiers: [.control])
        #expect(flags.contains(.maskControl))
        #expect(flags.contains(.maskNumericPad))
        #expect(flags.contains(.maskSecondaryFn))
    }

    @Test("all four arrow key codes get the full arrow flag set")
    func allArrows() {
        for code in [123, 124, 125, 126] {
            let flags = symbolicHotkeyKeyFlags(keyCode: code, modifiers: [])
            #expect(flags.contains(.maskNumericPad))
            #expect(flags.contains(.maskSecondaryFn))
        }
    }

    // Edge: a non-arrow symbolic hotkey (F11 Show Desktop) must NOT get arrow flags.
    @Test("non-arrow keys keep only their modifier flags")
    func nonArrowsUnchanged() {
        let flags = symbolicHotkeyKeyFlags(keyCode: 103, modifiers: [])
        #expect(!flags.contains(.maskNumericPad))
        #expect(!flags.contains(.maskSecondaryFn))
        #expect(flags.isEmpty)
    }
}

@Suite("CGEvent translation")
struct EventTranslationTests {

    private func mouseEvent(_ type: CGEventType, button: CGMouseButton = .left) throws -> CGEvent {
        try #require(CGEvent(
            mouseEventSource: nil,
            mouseType: type,
            mouseCursorPosition: .zero,
            mouseButton: button
        ))
    }

    @Test("left button down and up")
    func leftDownAndUp() throws {
        #expect(translate(try mouseEvent(.leftMouseDown), ofType: .leftMouseDown)?.kind == .buttonDown(.left))
        #expect(translate(try mouseEvent(.leftMouseUp), ofType: .leftMouseUp)?.kind == .buttonUp(.left))
    }

    @Test("right button down")
    func rightDown() throws {
        let event = try mouseEvent(.rightMouseDown, button: .right)
        #expect(translate(event, ofType: .rightMouseDown)?.kind == .buttonDown(.right))
    }

    // Edge: extra buttons come through as the raw button number, not a named case.
    @Test("extra button uses the button number field")
    func extraButton() throws {
        let event = try mouseEvent(.otherMouseDown, button: .center)
        event.setIntegerValueField(.mouseEventButtonNumber, value: 3)
        #expect(translate(event, ofType: .otherMouseDown)?.kind == .buttonDown(.extra(3)))
    }

    // Edge: modifier flags on the event become domain modifiers.
    @Test("flags become modifiers")
    func flagsBecomeModifiers() throws {
        let event = try mouseEvent(.leftMouseDown)
        event.flags = [.maskCommand, .maskShift]
        #expect(translate(event, ofType: .leftMouseDown)?.modifiers == [.command, .shift])
    }

    // Edge: scroll axis1 → vertical (deltaY), axis2 → horizontal (deltaX).
    @Test("scroll carries axis deltas")
    func scrollDeltas() throws {
        let event = try #require(CGEvent(
            scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: 3, wheel2: -1, wheel3: 0
        ))
        guard case .scroll(let deltaX, let deltaY)? = translate(event, ofType: .scrollWheel)?.kind else {
            Issue.record("expected a scroll event"); return
        }
        #expect(deltaY == 3)
        #expect(deltaX == -1)
    }

    // Edge: an unmodeled type is dropped (passed through by the tap).
    @Test("unmodeled event type returns nil")
    func unmodeledType() throws {
        #expect(translate(try mouseEvent(.mouseMoved), ofType: .mouseMoved) == nil)
    }

    // Dragged events carry incremental pointer motion for gesture recognition.
    @Test("dragged carries motion deltas")
    func draggedDeltas() throws {
        let event = try mouseEvent(.leftMouseDragged)
        event.setIntegerValueField(.mouseEventDeltaX, value: 12)
        event.setIntegerValueField(.mouseEventDeltaY, value: -3)
        guard case .dragged(let dx, let dy)? = translate(event, ofType: .leftMouseDragged)?.kind else {
            Issue.record("expected a dragged event"); return
        }
        #expect(dx == 12)
        #expect(dy == -3)
    }
}
