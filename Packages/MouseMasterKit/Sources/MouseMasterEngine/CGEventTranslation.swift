import CoreGraphics
import MouseMasterDomain

extension ModifierKeys {
    /// Maps CoreGraphics event flags onto the domain modifier set. Lives in the
    /// Engine so the Domain type stays free of any CoreGraphics dependency.
    init(cgFlags: CGEventFlags) {
        var keys: ModifierKeys = []
        if cgFlags.contains(.maskCommand) { keys.insert(.command) }
        if cgFlags.contains(.maskAlternate) { keys.insert(.option) }
        if cgFlags.contains(.maskControl) { keys.insert(.control) }
        if cgFlags.contains(.maskShift) { keys.insert(.shift) }
        self = keys
    }

    /// The CoreGraphics flags equivalent — the inverse of `init(cgFlags:)`, used
    /// when synthesizing keystrokes for actions.
    var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if contains(.command) { flags.insert(.maskCommand) }
        if contains(.option) { flags.insert(.maskAlternate) }
        if contains(.control) { flags.insert(.maskControl) }
        if contains(.shift) { flags.insert(.maskShift) }
        return flags
    }

    /// Carbon virtual key codes (left-hand variants) for the modifier keys in
    /// this set, used to synthesize *explicit* modifier key-presses. The
    /// WindowServer's symbolic-hotkey handler (Mission Control, Spaces) tracks
    /// modifiers from real modifier-key events, not from a flag on a key event,
    /// so those hotkeys need the modifier posted as its own key-down/up. Order is
    /// stable so the press/release sequence is deterministic.
    var modifierKeyCodes: [CGKeyCode] {
        var codes: [CGKeyCode] = []
        if contains(.command) { codes.append(55) } // kVK_Command
        if contains(.shift) { codes.append(56) }   // kVK_Shift
        if contains(.option) { codes.append(58) }  // kVK_Option
        if contains(.control) { codes.append(59) } // kVK_Control
        return codes
    }
}

/// The flags a synthesized *symbolic-hotkey main-key* event needs: the modifier
/// flags, plus the full real-arrow signature (`.maskNumericPad` + `.maskSecondaryFn`)
/// for arrow keys.
///
/// A hardware arrow key (←→↑↓) reports as BOTH a numeric-pad key and an Fn key,
/// and the WindowServer's "Move left/right a space" handler validates both — a
/// synthetic ⌃←/⌃→ that omits either is silently ignored. (Mission Control's ⌃↑
/// handler is lenient and fires without them, which is why ⌃↑ worked while ⌃←/⌃→
/// did not through the same code path — the numeric-pad flag alone was not enough.)
///
/// Internal (not private) so it can be unit-tested directly.
func symbolicHotkeyKeyFlags(keyCode: Int, modifiers: ModifierKeys) -> CGEventFlags {
    // Carbon arrow key codes: Left 123, Right 124, Down 125, Up 126.
    let arrowKeyCodes: Set<Int> = [123, 124, 125, 126]
    var flags = modifiers.cgEventFlags
    if arrowKeyCodes.contains(keyCode) {
        flags.insert(.maskNumericPad)
        flags.insert(.maskSecondaryFn)
    }
    return flags
}

/// Translates a CoreGraphics event into a domain `MouseEvent`, or `nil` for
/// event types we do not model (which the tap passes straight through).
///
/// This is the single boundary where raw button numbers and flags become
/// semantic domain values. Kept `internal` (not `private`) so it can be
/// unit-tested directly against constructed `CGEvent`s.
func translate(_ event: CGEvent, ofType type: CGEventType) -> MouseEvent? {
    let modifiers = ModifierKeys(cgFlags: event.flags)
    // CoreGraphics timestamps are nanoseconds since boot; seconds are the unit
    // the temporal recognizer reasons in.
    let timestamp = Double(event.timestamp) / 1_000_000_000

    switch type {
    case .leftMouseDown:
        return MouseEvent(kind: .buttonDown(.left), modifiers: modifiers, timestamp: timestamp)
    case .leftMouseUp:
        return MouseEvent(kind: .buttonUp(.left), modifiers: modifiers, timestamp: timestamp)
    case .rightMouseDown:
        return MouseEvent(kind: .buttonDown(.right), modifiers: modifiers, timestamp: timestamp)
    case .rightMouseUp:
        return MouseEvent(kind: .buttonUp(.right), modifiers: modifiers, timestamp: timestamp)
    case .otherMouseDown:
        let number = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        return MouseEvent(kind: .buttonDown(MouseButton(buttonNumber: number)), modifiers: modifiers, timestamp: timestamp)
    case .otherMouseUp:
        let number = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        return MouseEvent(kind: .buttonUp(MouseButton(buttonNumber: number)), modifiers: modifiers, timestamp: timestamp)
    case .scrollWheel:
        // Axis 1 is vertical, axis 2 is horizontal (line units).
        let deltaY = Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
        let deltaX = Int(event.getIntegerValueField(.scrollWheelEventDeltaAxis2))
        return MouseEvent(kind: .scroll(deltaX: deltaX, deltaY: deltaY), modifiers: modifiers, timestamp: timestamp)
    case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
        // Incremental pointer motion while a button is held (screen points).
        let deltaX = Int(event.getIntegerValueField(.mouseEventDeltaX))
        let deltaY = Int(event.getIntegerValueField(.mouseEventDeltaY))
        return MouseEvent(kind: .dragged(deltaX: deltaX, deltaY: deltaY), modifiers: modifiers, timestamp: timestamp)
    default:
        return nil
    }
}
