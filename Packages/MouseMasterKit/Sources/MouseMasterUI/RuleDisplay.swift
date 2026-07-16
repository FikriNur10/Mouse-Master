import MouseMasterDomain

// Presentation-only summaries for the rule entities, shown in the Profiles tab.

extension Trigger {
    /// Compact one-line description, e.g. "⌘extra(4)" or "⌃scroll up".
    var summary: String {
        switch self {
        case .button(let button, let click, let modifiers):
            let suffix = click == .single ? "" : " (\(click.rawValue))"
            return "\(modifiers.symbolString)\(button.description)\(suffix)"
        case .scroll(let direction, let modifiers):
            return "\(modifiers.symbolString)scroll \(direction.rawValue)"
        case .gesture(let button, let direction, let modifiers):
            return "\(modifiers.symbolString)\(button.description) gesture \(direction.rawValue)"
        }
    }
}

extension Action {
    /// Compact one-line description of what the action does.
    var summary: String {
        switch self {
        case .sendKeystroke(let keystroke):
            return "keystroke \(keystroke.modifiers.symbolString)#\(keystroke.keyCode)"
        case .launchApp(let bundleIdentifier):
            return "launch \(bundleIdentifier)"
        case .openURL(let string):
            return "open \(string)"
        case .runShortcut(let name):
            return "shortcut “\(name)”"
        case .system(let action):
            return "system: \(action.rawValue)"
        case .remapToButton(let button):
            return "→ \(button.description)"
        case .doNothing:
            return "do nothing"
        }
    }
}
