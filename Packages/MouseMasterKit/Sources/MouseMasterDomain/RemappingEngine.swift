/// Port that controls the active event tap: its lifecycle, the rules it
/// applies, and whether remapping is on.
///
/// Separate from `EventSource` (which only exposes the observation stream): the
/// same concrete tap conforms to both, but the coordinator drives control
/// through this interface while the debug view reads events through the other.
public protocol RemappingEngine: Sendable {
    func start()
    func stop()
    /// Atomically swaps the compiled rules the tap applies on its hot path.
    func updateRules(_ engine: RuleEngine)
    /// Global kill switch; when `false` the tap passes everything through.
    func setEnabled(_ isEnabled: Bool)
}
