/// An immutable, fast-lookup form of a profile's mappings.
///
/// This is the "compiled rule snapshot" the architecture calls for: mappings
/// are reduced to a `[Trigger: Action]` table so matching is an O(1) hash
/// lookup with no allocation — cheap enough to run on the event-tap hot path.
///
/// Compilation drops disabled mappings and resolves duplicate triggers
/// **last-wins** (a later mapping overrides an earlier one). Overridden triggers
/// are reported in `conflicts` so the UI can warn about them.
public struct CompiledRuleSet: Sendable, Equatable {
    private let table: [Trigger: Action]

    /// Triggers bound by more than one enabled mapping (last one won).
    public let conflicts: Set<Trigger>

    public init(mappings: [Mapping]) {
        var table: [Trigger: Action] = [:]
        var conflicts: Set<Trigger> = []

        for mapping in mappings where mapping.isEnabled {
            if table[mapping.trigger] != nil {
                conflicts.insert(mapping.trigger)
            }
            table[mapping.trigger] = mapping.action // last-wins
        }

        self.table = table
        self.conflicts = conflicts
    }

    /// The action bound to `trigger`, or `nil` if none.
    public func action(for trigger: Trigger) -> Action? {
        table[trigger]
    }

    /// Whether `button` (with these `modifiers`) has any binding that can only be
    /// resolved *after* the press — a long-press, a gesture, or a double-click. The recognizer
    /// uses this to decide whether to defer a button-down or fire it instantly,
    /// so ordinary single-click mappings keep their zero-latency behavior.
    public func hasDeferredTrigger(for button: MouseButton, modifiers: ModifierKeys) -> Bool {
        if action(for: .button(button, click: .longPress, modifiers: modifiers)) != nil
            || action(for: .button(button, click: .double, modifiers: modifiers)) != nil {
            return true
        }
        return ScrollDirection.allCases.contains {
            action(for: .gesture(button, $0, modifiers: modifiers)) != nil
        }
    }

    /// Number of distinct bound triggers.
    public var count: Int { table.count }

    /// Whether any mapping is bound.
    public var isEmpty: Bool { table.isEmpty }
}
