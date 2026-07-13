import SwiftUI
import AppKit
import MouseMasterDomain

/// A control that records a keyboard shortcut: click it, then press the combo.
///
/// Wraps an `NSView` because capturing a raw key press (key code + modifiers)
/// needs `keyDown`/first-responder handling that SwiftUI does not expose.
struct KeystrokeRecorder: NSViewRepresentable {
    @Binding var keystroke: KeyStroke?

    func makeNSView(context: Context) -> RecorderNSView {
        let view = RecorderNSView()
        view.onCapture = { keystroke = $0 }
        view.keystroke = keystroke
        return view
    }

    func updateNSView(_ nsView: RecorderNSView, context: Context) {
        nsView.keystroke = keystroke
        nsView.needsDisplay = true
    }
}

final class RecorderNSView: NSView {
    var onCapture: ((KeyStroke) -> Void)?
    var keystroke: KeyStroke?
    private var recording = false

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 28) }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    override func becomeFirstResponder() -> Bool {
        recording = true; needsDisplay = true
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        recording = false; needsDisplay = true
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        // `keyDown` only fires for real keys (not lone modifiers), so the
        // modifier flags on the event are the combo held with the key.
        let captured = KeyStroke(
            keyCode: Int(event.keyCode),
            modifiers: ModifierKeys(nsFlags: event.modifierFlags)
        )
        keystroke = captured
        onCapture?(captured)
        window?.makeFirstResponder(nil)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        NSColor.textBackgroundColor.setFill(); path.fill()
        (recording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = recording ? 2 : 1
        path.stroke()

        let text: String
        if recording { text = "Press a shortcut…" }
        else if let keystroke { text = display(keystroke) }
        else { text = "Click to record" }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: (keystroke == nil && !recording) ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(
            at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
            withAttributes: attributes
        )
    }

    private func display(_ keystroke: KeyStroke) -> String {
        "\(keystroke.modifiers.symbolString)#\(keystroke.keyCode)"
    }
}

extension ModifierKeys {
    /// Maps AppKit modifier flags onto the domain modifier set.
    init(nsFlags: NSEvent.ModifierFlags) {
        var keys: ModifierKeys = []
        if nsFlags.contains(.command) { keys.insert(.command) }
        if nsFlags.contains(.option) { keys.insert(.option) }
        if nsFlags.contains(.control) { keys.insert(.control) }
        if nsFlags.contains(.shift) { keys.insert(.shift) }
        self = keys
    }
}
