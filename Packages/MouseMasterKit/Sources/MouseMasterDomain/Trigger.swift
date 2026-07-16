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
    /// A "mouse gesture": hold a button, move the pointer past a distance
    /// threshold in a cardinal direction, release. Recognized on button-up.
    /// Reuses `ScrollDirection` for the four cardinal directions.
    case gesture(MouseButton, ScrollDirection, modifiers: ModifierKeys)
}

public extension ScrollDirection {
    /// The cardinal direction of pointer *motion*, in screen coordinates
    /// (`+x` right, `+y` down). Distinct from `init(deltaX:deltaY:)`, whose
    /// scroll convention treats `+y` as up. Dominant axis wins; `nil` for no
    /// motion.
    init?(motionX: Int, motionY: Int) {
        if motionX == 0 && motionY == 0 { return nil }
        if abs(motionX) >= abs(motionY) {
            self = motionX > 0 ? .right : .left
        } else {
            self = motionY > 0 ? .down : .up
        }
    }
}
