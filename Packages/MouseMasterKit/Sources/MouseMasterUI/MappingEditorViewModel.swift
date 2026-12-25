import Foundation
import Observation
import MouseMasterDomain

/// The action variants the editor can build, for the type picker.
public enum ActionKind: String, CaseIterable, Sendable {
    case keystroke
    case launchApp
    case openURL
    case runShortcut
    case system
    case remapButton
    case doNothing

    public var label: String {
        switch self {
        case .keystroke: "Send Keystroke"
        case .launchApp: "Launch App"
        case .openURL: "Open URL"
        case .runShortcut: "Run Shortcut"
        case .system: "System Action"
        case .remapButton: "Remap to Button"
        case .doNothing: "Do Nothing"
        }
    }
}

/// The qualifier applied to a recorded *button* trigger. Recording captures the
/// button; the user then picks how it must be performed to fire.
public enum TriggerKind: String, CaseIterable, Sendable {
    case single
    case double
    case longPress
    case gesture

    public var label: String {
        switch self {
        case .single: "Single Click"
        case .double: "Double Click"
        case .longPress: "Long Press"
        case .gesture: "Gesture (hold + flick)"
        }
    }
}

/// State for the add/edit-mapping form.
///
/// The action is edited as flat fields (one per variant) and assembled into an
/// `Action` on save, which keeps the SwiftUI bindings simple. Recording is
/// decoupled from the coordinator via a `setRecording` callback so this view
/// model is unit-testable without the whole app graph.
@MainActor
@Observable
public final class MappingEditorViewModel: Identifiable {
    /// Stable identity so the editor can drive a `.sheet(item:)`.
    public let id = UUID()

    /// The recorded base trigger. For buttons this is always the plain
    /// single-click form; the qualifier lives in `triggerKind`/`gestureDirection`
    /// and is applied in `effectiveTrigger`.
    public var trigger: Trigger?
    public var triggerKind: TriggerKind = .single
    public var gestureDirection: ScrollDirection = .up
    public private(set) var isRecording = false

    public var actionKind: ActionKind
    public var keystroke: KeyStroke?
    public var bundleIdentifier: String
    public var urlString: String
    public var shortcutName: String
    public var systemAction: SystemAction
    public var targetButton: MouseButton

    public let isEditing: Bool
    private let editingID: UUID?
    private let source: EventSource
    private let setRecording: @MainActor (Bool) -> Void
    private var recordTask: Task<Void, Never>?

    public init(
        existing: Mapping?,
        source: EventSource,
        setRecording: @escaping @MainActor (Bool) -> Void
    ) {
        self.source = source
        self.setRecording = setRecording
        self.isEditing = existing != nil
        self.editingID = existing?.id

        // Decompose an existing trigger: normalize the base to a plain button and
        // carry the qualifier (kind + gesture direction) separately, so the
        // editor's pickers round-trip an edited mapping.
        var baseTrigger = existing?.trigger
        var triggerKind = TriggerKind.single
        var gestureDirection = ScrollDirection.up
        switch existing?.trigger {
        case .button(let button, .longPress, let modifiers):
            baseTrigger = .button(button, click: .single, modifiers: modifiers)
            triggerKind = .longPress
        case .button(let button, .double, let modifiers):
            baseTrigger = .button(button, click: .single, modifiers: modifiers)
            triggerKind = .double
        case .gesture(let button, let direction, let modifiers):
            baseTrigger = .button(button, click: .single, modifiers: modifiers)
            triggerKind = .gesture
            gestureDirection = direction
        case .button, .scroll, .none:
            break // single-click button, scroll, or new mapping: base as-is
        }
        self.trigger = baseTrigger
        self.triggerKind = triggerKind
        self.gestureDirection = gestureDirection

        // Decompose an existing action into editable fields; defaults otherwise.
        var kind = ActionKind.keystroke
        var keystroke: KeyStroke?
        var bundleIdentifier = ""
        var urlString = ""
        var shortcutName = ""
        var systemAction = SystemAction.missionControl
        var targetButton = MouseButton.middle

        switch existing?.action {
        case .sendKeystroke(let value): kind = .keystroke; keystroke = value
        case .launchApp(let value): kind = .launchApp; bundleIdentifier = value
        case .openURL(let value): kind = .openURL; urlString = value
        case .runShortcut(let value): kind = .runShortcut; shortcutName = value
        case .system(let value): kind = .system; systemAction = value
        case .remapToButton(let value): kind = .remapButton; targetButton = value
        case .doNothing: kind = .doNothing
        case .none: break // new mapping: keep defaults
        }

        self.actionKind = kind
        self.keystroke = keystroke
        self.bundleIdentifier = bundleIdentifier
        self.urlString = urlString
        self.shortcutName = shortcutName
        self.systemAction = systemAction
        self.targetButton = targetButton
    }

    public var isValid: Bool { effectiveTrigger != nil }

    /// `true` when a button (not a scroll) is recorded, so the kind/gesture
    /// pickers apply.
    public var isButtonTrigger: Bool {
        if case .button? = trigger { return true }
        return false
    }

    /// The trigger to persist: the recorded base with the chosen qualifier
    /// applied. Scroll triggers ignore the qualifier (it only applies to buttons).
    public var effectiveTrigger: Trigger? {
        guard case .button(let button, _, let modifiers)? = trigger else { return trigger }
        switch triggerKind {
        case .single: return .button(button, click: .single, modifiers: modifiers)
        case .double: return .button(button, click: .double, modifiers: modifiers)
        case .longPress: return .button(button, click: .longPress, modifiers: modifiers)
        case .gesture: return .gesture(button, gestureDirection, modifiers: modifiers)
        }
    }

    // MARK: - Trigger recording

    /// Captures the next button press or scroll as the trigger, suppressing
    /// remapping while it does so (so an already-mapped button records instead
    /// of firing).
    public func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        setRecording(true)
        recordTask = Task { [weak self] in
            guard let self else { return }
            for await event in source.events() {
                if let trigger = RuleEngine.immediateTrigger(for: event) {
                    self.trigger = trigger
                    self.finishRecording()
                    break
                }
            }
        }
    }

    public func cancelRecording() { finishRecording() }

    private func finishRecording() {
        recordTask?.cancel()
        recordTask = nil
        isRecording = false
        setRecording(false)
    }

    // MARK: - Result

    public func buildMapping() -> Mapping? {
        guard let trigger = effectiveTrigger else { return nil }
        return Mapping(id: editingID ?? UUID(), trigger: trigger, action: buildAction())
    }

    private func buildAction() -> Action {
        switch actionKind {
        case .keystroke: .sendKeystroke(keystroke ?? KeyStroke(keyCode: 0))
        case .launchApp: .launchApp(bundleIdentifier: bundleIdentifier)
        case .openURL: .openURL(urlString)
        case .runShortcut: .runShortcut(name: shortcutName)
        case .system: .system(systemAction)
        case .remapButton: .remapToButton(targetButton)
        case .doNothing: .doNothing
        }
    }
}
