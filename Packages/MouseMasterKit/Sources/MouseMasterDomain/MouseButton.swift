/// A physical mouse button, identified by its platform-neutral button index.
///
/// Button indices follow the convention used by the operating system's event
/// system: `0` = left, `1` = right, `2` = middle (wheel), and `3` and above are
/// auxiliary ("extra") buttons such as the side buttons on a multi-button mouse.
///
/// `MouseButton` is a pure domain value type with **no dependency on any
/// platform framework**, so button-matching logic can be unit-tested without a
/// running event system. The translation between a raw index and this type
/// lives here so the rest of the domain speaks in semantic names rather than
/// magic numbers; the Engine layer is the only place that deals in raw indices.
public enum MouseButton: Hashable, Sendable, Codable {
    /// The primary (left) button — index `0`.
    case left
    /// The secondary (right) button — index `1`.
    case right
    /// The tertiary (middle / wheel) button — index `2`.
    case middle
    /// An auxiliary button with index `3` or greater (e.g. side buttons).
    ///
    /// Prefer `init(buttonNumber:)` to construct values: it normalizes indices
    /// `0`–`2` to their named cases so a value like `.extra(1)` never arises
    /// from real input. The invariant this type expects is `index >= 3`.
    case extra(Int)

    /// Creates a button from a raw OS button index, normalizing the well-known
    /// indices (`0`–`2`) to their named cases.
    public init(buttonNumber: Int) {
        switch buttonNumber {
        case 0: self = .left
        case 1: self = .right
        case 2: self = .middle
        default: self = .extra(buttonNumber)
        }
    }

    /// The raw OS button index for this button.
    public var buttonNumber: Int {
        switch self {
        case .left: 0
        case .right: 1
        case .middle: 2
        case .extra(let index): index
        }
    }

    /// `true` for the primary and secondary buttons (left / right).
    ///
    /// Remapping a primary button can lock the user out of their own UI, so the
    /// UI layer gates such remaps behind an explicit confirmation.
    /// See `docs/features/button-remapping.md`.
    public var isPrimary: Bool {
        self == .left || self == .right
    }
}

extension MouseButton: CustomStringConvertible {
    /// A short, stable, human-readable name — handy for the live event log the
    /// Engine will surface in Milestone 2.
    public var description: String {
        switch self {
        case .left: "left"
        case .right: "right"
        case .middle: "middle"
        case .extra(let index): "extra(\(index))"
        }
    }
}
