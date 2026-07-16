import SwiftUI
import MouseMasterDomain

// Presentation-only formatting for domain event types. Kept in the UI layer so
// the Domain stays free of display concerns.

extension MouseEvent.Kind {
    /// Human-readable one-line description for the live event log.
    var label: String {
        switch self {
        case .buttonDown(let button): "\(button.description) button down"
        case .buttonUp(let button): "\(button.description) button up"
        case .scroll(let deltaX, let deltaY): "scroll  Δx \(deltaX)  Δy \(deltaY)"
        case .dragged(let deltaX, let deltaY): "drag  Δx \(deltaX)  Δy \(deltaY)"
        }
    }
}

extension MouseEvent {
    var symbolName: String {
        switch kind {
        case .buttonDown, .buttonUp: "cursorarrow.click"
        case .scroll: "arrow.up.arrow.down"
        case .dragged: "arrow.up.and.down.and.arrow.left.and.right"
        }
    }
}

extension ModifierKeys {
    /// Compact glyph string in the conventional ⌃⌥⇧⌘ order.
    var symbolString: String {
        var glyphs = ""
        if contains(.control) { glyphs += "⌃" }
        if contains(.option) { glyphs += "⌥" }
        if contains(.shift) { glyphs += "⇧" }
        if contains(.command) { glyphs += "⌘" }
        return glyphs
    }
}
