import AppKit
import CoreGraphics
import Foundation
import MouseMasterDomain

// Key codes defined locally to avoid depending on Carbon/IOKit headers for a
// handful of constants.
// Virtual key codes (Carbon `kVK_*`):
private let vkUpArrow = 126
private let vkDownArrow = 125
private let vkLeftArrow = 123
private let vkRightArrow = 124
private let vkF11 = 103
// System-defined media keys (IOKit `ev_keymap` `NX_KEYTYPE_*`):
private let nxSoundUp: Int32 = 0
private let nxSoundDown: Int32 = 1
private let nxBrightnessUp: Int32 = 2
private let nxBrightnessDown: Int32 = 3
private let nxMute: Int32 = 7
private let nxPlay: Int32 = 16
private let nxNext: Int32 = 17
private let nxPrevious: Int32 = 18

/// Executes matched actions off the event-tap hot path.
///
/// An `actor`, so actions serialize and never run on the tap thread. Event
/// synthesis (keystrokes, clicks) uses CoreGraphics, which is thread-safe; app
/// launches and system/media keys hop to the main actor for AppKit.
///
/// This is platform glue with no branch-worthy logic, so it is not unit-tested
/// (like the permission adapter). The decision logic that *selects* an action
/// is tested in `EventProcessor`. Some system actions are best-effort — they
/// follow the user's default shortcuts — and are verified by running.
public actor SystemActionDispatcher: ActionDispatching {
    public init() {}

    public func dispatch(_ action: Action) async {
        switch action {
        case .sendKeystroke(let keystroke): postKeystroke(keystroke)
        case .launchApp(let bundleIdentifier): await launchApp(bundleIdentifier)
        case .openURL(let string): await open(urlString: string)
        case .runShortcut(let name): await runShortcut(named: name)
        case .system(let systemAction): await perform(systemAction)
        case .remapToButton(let button): postMouseClick(button)
        case .doNothing: break
        }
    }

    // MARK: - Keyboard & mouse synthesis (CoreGraphics — thread-safe)

    /// A CoreGraphics event source stamped with our marker, so the app's own tap
    /// skips events made from it (loop guard — see `CGEventTapSource`). Every
    /// synthesized event goes through one of these.
    private func syntheticSource(_ stateID: CGEventSourceStateID) -> CGEventSource? {
        let source = CGEventSource(stateID: stateID)
        source?.userData = mouseMasterSyntheticEventMarker
        return source
    }

    private func postKeystroke(_ keystroke: KeyStroke) {
        let source = syntheticSource(.combinedSessionState)
        let flags = keystroke.modifiers.cgEventFlags
        let key = CGKeyCode(keystroke.keyCode)
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown) else { continue }
            event.flags = flags
            event.post(tap: .cgSessionEventTap)
        }
    }

    /// Posts a WindowServer symbolic hotkey (Mission Control, Spaces, Show
    /// Desktop) so the *global* hotkey handler actually receives it.
    ///
    /// Differs from `postKeystroke` in three deliberate ways, because the
    /// session-tap/flag-only recipe reaches the focused app but is silently
    /// ignored by the WindowServer (why Mission Control & Spaces never fired):
    /// - posts to `.cghidEventTap` (HID level, where the hotkey handler listens)
    ///   — the same tap the working media-key path uses;
    /// - uses a `.hidSystemState` source so the event looks hardware-originated;
    /// - synthesizes the modifier key *itself* down/up around the main key,
    ///   rather than only setting the flag (the handler tracks real modifier
    ///   key events). Sequence: modifiers down → key down → key up → modifiers up.
    private func postSymbolicHotkey(_ keystroke: KeyStroke) {
        let source = syntheticSource(.hidSystemState)
        let modifierFlags = keystroke.modifiers.cgEventFlags
        // The main key needs `.maskNumericPad` for arrows (see the helper) — the
        // reason ⌃←/⌃→ were ignored while ⌃↑ worked. Modifier key events keep
        // just their own flags.
        let keyFlags = symbolicHotkeyKeyFlags(keyCode: keystroke.keyCode, modifiers: keystroke.modifiers)
        let key = CGKeyCode(keystroke.keyCode)
        let modifierCodes = keystroke.modifiers.modifierKeyCodes

        func post(_ code: CGKeyCode, keyDown: Bool, flags: CGEventFlags) {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: keyDown) else { return }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }

        for code in modifierCodes { post(code, keyDown: true, flags: modifierFlags) }
        post(key, keyDown: true, flags: keyFlags)
        post(key, keyDown: false, flags: keyFlags)
        for code in modifierCodes.reversed() { post(code, keyDown: false, flags: []) }
    }

    /// Switches to the adjacent Space via the native ⌃←/⌃→ shortcut.
    ///
    /// Deliberately different from `postSymbolicHotkey`, because the *Spaces*
    /// hotkey behaves differently from Mission Control (confirmed on-device and
    /// in multiple reports):
    /// - Posted to `.cgSessionEventTap`, NOT `.cghidEventTap`. The WindowServer's
    ///   Spaces handler listens at the session level; HID-tap events get
    ///   re-normalized and the modifier is dropped, so ⌃←/⌃→ silently fail there.
    ///   (Mission Control's ⌃↑ still works on the HID tap — hence the split.)
    /// - The full real-arrow flag set (control + numeric-pad + Fn) is set directly
    ///   on the arrow event (flags-only, no separate modifier key events), which
    ///   is what the handler validates against a genuine keypress.
    ///
    /// Best-effort: rides the default "Move left/right a space" shortcut (must be
    /// enabled) and does nothing when only one Space exists.
    private func postSpaceSwitch(keyCode: Int) {
        let source = syntheticSource(.hidSystemState)
        let key = CGKeyCode(keyCode)
        let flags = symbolicHotkeyKeyFlags(keyCode: keyCode, modifiers: [.control])
        for keyDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown) else { continue }
            event.flags = flags
            event.post(tap: .cgSessionEventTap)
        }
    }

    private func postMouseClick(_ button: MouseButton) {
        let location = CGEvent(source: nil)?.location ?? .zero
        let source = syntheticSource(.combinedSessionState)
        let (down, up, cgButton) = mouseTypes(for: button)
        for type in [down, up] {
            guard let event = CGEvent(
                mouseEventSource: source, mouseType: type,
                mouseCursorPosition: location, mouseButton: cgButton
            ) else { continue }
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button.buttonNumber))
            event.post(tap: .cgSessionEventTap)
        }
    }

    private func mouseTypes(for button: MouseButton) -> (CGEventType, CGEventType, CGMouseButton) {
        switch button {
        case .left: (.leftMouseDown, .leftMouseUp, .left)
        case .right: (.rightMouseDown, .rightMouseUp, .right)
        case .middle, .extra: (.otherMouseDown, .otherMouseUp, .center)
        }
    }

    // MARK: - AppKit-backed actions (main actor)

    private func launchApp(_ bundleIdentifier: String) async {
        await MainActor.run {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func open(urlString: String) async {
        guard let url = URL(string: urlString) else { return }
        await MainActor.run { NSWorkspace.shared.open(url) }
    }

    private func runShortcut(named name: String) async {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        guard let url = URL(string: "shortcuts://run-shortcut?name=\(encoded)") else { return }
        await MainActor.run { NSWorkspace.shared.open(url) }
    }

    // MARK: - System actions

    private func perform(_ action: SystemAction) async {
        switch action {
        case .volumeUp: await postMediaKey(nxSoundUp)
        case .volumeDown: await postMediaKey(nxSoundDown)
        case .mute: await postMediaKey(nxMute)
        case .brightnessUp: await postMediaKey(nxBrightnessUp)
        case .brightnessDown: await postMediaKey(nxBrightnessDown)
        case .playPause: await postMediaKey(nxPlay)
        case .nextTrack: await postMediaKey(nxNext)
        case .previousTrack: await postMediaKey(nxPrevious)
        // Best-effort: these follow the user's default keyboard shortcuts.
        // Most WindowServer symbolic hotkeys go through the HID tap (session tap
        // is ignored by the global hotkey handler). Mission Control works there.
        case .missionControl: postSymbolicHotkey(KeyStroke(keyCode: vkUpArrow, modifiers: [.control]))
        case .applicationWindows: postSymbolicHotkey(KeyStroke(keyCode: vkDownArrow, modifiers: [.control]))
        case .showDesktop: postSymbolicHotkey(KeyStroke(keyCode: vkF11))
        // Spaces switching is the exception: its handler listens at the *session*
        // level and drops HID-tap events, so ⌃←/⌃→ need `postSpaceSwitch`.
        case .spaceLeft: postSpaceSwitch(keyCode: vkLeftArrow)
        case .spaceRight: postSpaceSwitch(keyCode: vkRightArrow)
        case .launchpad:
            await MainActor.run {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Launchpad.app"))
            }
        case .sleepDisplay: sleepDisplay()
        }
    }

    /// Posts a system-defined media key (down then up) — the standard recipe for
    /// volume/brightness/playback keys.
    private func postMediaKey(_ key: Int32) async {
        await MainActor.run {
            for isDown in [true, false] {
                let state = isDown ? 0xA : 0xB
                let event = NSEvent.otherEvent(
                    with: .systemDefined,
                    location: .zero,
                    modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: 0,
                    context: nil,
                    subtype: 8,
                    data1: (Int(key) << 16) | (state << 8),
                    data2: -1
                )
                event?.cgEvent?.post(tap: .cghidEventTap)
            }
        }
    }

    private func sleepDisplay() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        try? process.run()
    }
}
