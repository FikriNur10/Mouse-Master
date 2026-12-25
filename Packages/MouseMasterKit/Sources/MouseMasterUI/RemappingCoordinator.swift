import Observation
import Foundation
import MouseMasterDomain

/// Owns the remapping lifecycle: keeps the active tap running when permissions
/// are ready, pushes the current rules into it, and honors the global kill
/// switch.
///
/// Reconciliation runs on a 1-second poll rather than reactive observation.
/// A windowless menu-bar agent has no root view to hang reactive wiring on, and
/// the poll robustly picks up out-of-process permission grants and config
/// imports; the sub-second latency is imperceptible for this control path.
@MainActor
@Observable
public final class RemappingCoordinator {
    /// Global on/off — the menu-bar kill switch. Off = pass everything through.
    public var isEnabled = true {
        didSet { applyEnabled() }
    }

    /// Set while the trigger recorder is capturing input, so pressing an
    /// already-mapped button records it instead of firing its action.
    public var isRecording = false {
        didSet { applyEnabled() }
    }

    /// What applies right now, for the menu's indicator: the frontmost app's
    /// enabled profile name, "Global", or "None". Updated on each
    /// reconciliation tick, so it lags an app switch by up to 1 s.
    public private(set) var activeProfileName = "Global"

    private let engine: RemappingEngine
    private let permissions: PermissionsViewModel
    private let configuration: ConfigurationStore
    private let frontmostApp: FrontmostAppProviding
    private var loop: Task<Void, Never>?

    public init(
        engine: RemappingEngine,
        permissions: PermissionsViewModel,
        configuration: ConfigurationStore,
        frontmostApp: FrontmostAppProviding
    ) {
        self.engine = engine
        self.permissions = permissions
        self.configuration = configuration
        self.frontmostApp = frontmostApp
    }

    /// Starts the reconciliation loop. Idempotent.
    public func activate() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.sync()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    public func deactivate() {
        loop?.cancel()
        loop = nil
    }

    /// One reconciliation pass. `internal` so it can be unit-tested directly
    /// without waiting on the timer.
    func sync() {
        if permissions.isReady {
            engine.start() // idempotent; retries if a prior start failed
        } else {
            engine.stop()
        }
        // Resolve rules against the frontmost app so an app-scoped profile layers
        // over global. Read on every tick — the poll already picks up permission
        // and config changes; app switches ride the same path (≤1s latency).
        let bundleID = frontmostApp.currentBundleIdentifier()
        let config = configuration.configuration
        let mappings = config.activeMappings(forApp: bundleID)
        let name = config.activeAppProfile(forApp: bundleID)?.name
            ?? (config.hasActiveGlobalProfile ? "Global" : "None")
        // Assign only on change: every write notifies observers, and this runs
        // once a second.
        if name != activeProfileName { activeProfileName = name }
        engine.updateRules(RuleEngine(ruleSet: CompiledRuleSet(mappings: mappings)))
        applyEnabled()
    }

    /// Remapping is on only when enabled *and* not currently recording a trigger.
    private func applyEnabled() {
        engine.setEnabled(isEnabled && !isRecording)
    }
}
