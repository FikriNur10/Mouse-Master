/// A synthesized keyboard shortcut.
public struct KeyStroke: Hashable, Sendable, Codable {
    /// Virtual key code (Carbon `kVK_*` space) of the main key.
    public let keyCode: Int
    /// Modifier keys held with the main key.
    public let modifiers: ModifierKeys

    public init(keyCode: Int, modifiers: ModifierKeys = []) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

/// A built-in macOS system action a trigger can invoke.
///
/// String-backed and `CaseIterable` so the UI can enumerate options and the
/// value survives persistence by name.
public enum SystemAction: String, Hashable, Sendable, Codable, CaseIterable {
    case missionControl
    case applicationWindows
    case launchpad
    case showDesktop
    // Switch to the Space to the left / right — the mouse equivalent of a
    // 4-finger trackpad swipe. Executed as the default Mission Control
    // "Move left/right a space" shortcut (⌃← / ⌃→); see the dispatcher.
    case spaceLeft
    case spaceRight
    case volumeUp
    case volumeDown
    case mute
    case brightnessUp
    case brightnessDown
    case playPause
    case nextTrack
    case previousTrack
    case sleepDisplay
}

/// What happens when a trigger fires.
///
/// A pure data description — *how* each case is executed lives in the Engine's
/// action dispatcher (Milestone 5). Kept `Codable` so mappings persist, and
/// `Hashable` so it can be a dictionary value alongside its trigger key.
public enum Action: Hashable, Sendable, Codable {
    case sendKeystroke(KeyStroke)
    case launchApp(bundleIdentifier: String)
    case openURL(String)
    case runShortcut(name: String)
    case system(SystemAction)
    /// Remap this trigger to emit a different mouse button.
    case remapToButton(MouseButton)
    /// Consume the input and do nothing (disable a button).
    case doNothing
}
