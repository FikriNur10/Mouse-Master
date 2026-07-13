import Foundation

/// A single `Trigger → Action` binding.
///
/// `import Foundation` here is the Domain's only framework dependency, and only
/// for `UUID` as a stable identity — avoiding it would push identity concerns
/// into the data layer for no real benefit. No UI/platform frameworks are
/// imported.
public struct Mapping: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var trigger: Trigger
    public var action: Action
    /// Disabled mappings are kept (so the user can toggle them) but are excluded
    /// when the rule set is compiled.
    public var isEnabled: Bool

    public init(id: UUID = UUID(), trigger: Trigger, action: Action, isEnabled: Bool = true) {
        self.id = id
        self.trigger = trigger
        self.action = action
        self.isEnabled = isEnabled
    }
}
