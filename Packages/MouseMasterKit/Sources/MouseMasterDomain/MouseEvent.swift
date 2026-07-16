/// The set of keyboard modifiers held while a mouse event occurred.
///
/// A framework-free `OptionSet` so triggers (Milestone 3) can be matched on
/// modifier combinations without importing CoreGraphics. The Engine maps the
/// platform's `CGEventFlags` onto this type at the boundary.
public struct ModifierKeys: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = ModifierKeys(rawValue: 1 << 0)
    public static let option  = ModifierKeys(rawValue: 1 << 1)
    public static let control = ModifierKeys(rawValue: 1 << 2)
    public static let shift   = ModifierKeys(rawValue: 1 << 3)
}

extension ModifierKeys: Codable {
    // Persist as a bare integer rather than `{ "rawValue": N }` — cleaner,
    // stable JSON for the config files added in Milestone 4.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(rawValue: try container.decode(Int.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// A single observed mouse event, expressed in domain terms.
///
/// This is what flows out of the `EventSource` port. It is a pure, `Sendable`
/// value type with no CoreGraphics dependency, so it can cross freely from the
/// event-tap thread to the UI actor and be matched by the (framework-free)
/// rule engine in later milestones. Deliberately minimal for Milestone 2:
/// enough to observe and log input, not yet to act on it.
public struct MouseEvent: Sendable, Equatable {
    /// What happened. Associated values carry the button or scroll deltas.
    public enum Kind: Sendable, Equatable {
        case buttonDown(MouseButton)
        case buttonUp(MouseButton)
        /// Scroll deltas: `deltaX` horizontal, `deltaY` vertical (line units).
        case scroll(deltaX: Int, deltaY: Int)
        /// Pointer motion while a button is held, in screen points (`+x` right,
        /// `+y` down). Accumulated between a button's down and up to recognize
        /// mouse gestures.
        case dragged(deltaX: Int, deltaY: Int)
    }

    public let kind: Kind
    public let modifiers: ModifierKeys
    /// Monotonic event time in seconds. Used for temporal recognition
    /// (long-press duration). Defaults to `0` for events where timing is
    /// irrelevant or unavailable (e.g. constructed in tests).
    public let timestamp: Double

    public init(kind: Kind, modifiers: ModifierKeys = [], timestamp: Double = 0) {
        self.kind = kind
        self.modifiers = modifiers
        self.timestamp = timestamp
    }
}
