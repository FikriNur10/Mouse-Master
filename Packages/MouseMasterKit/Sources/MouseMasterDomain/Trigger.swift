/// How a button press is qualified in time.
///
/// The model supports all three; the *stateless* recognizer in `RuleEngine`
/// only produces `.single` from a lone event. Recognizing `.double` and
/// `.longPress` requires timing state and arrives with Milestone 5.
public enum ClickKind: String, Hashable, Sendable, Codable, CaseIterable {
    case single
    case double
    case longPress
}

/// A cardinal scroll direction.
public enum ScrollDirection: String, Hashable, Sendable, Codable, CaseIterable {
    case up
    case down
    case left
    case right
}

/// The input that fires a mapping.
///
/// A pure, `Hashable` value so it can be the key of the compiled rule table:
/// matching is an exact-equality dictionary lookup. "Exact" means modifiers
/// must match precisely — a ⌘-click trigger does not fire on a ⌘⇧-click.
public enum Trigger: Hashable, Sendable, Codable {
    /// A mouse button, qualified by click kind and the modifiers held.
    case button(MouseButton, click: ClickKind, modifiers: ModifierKeys)
    /// A scroll in a direction, qualified by the modifiers held.
    case scroll(ScrollDirection, modifiers: ModifierKeys)
}
