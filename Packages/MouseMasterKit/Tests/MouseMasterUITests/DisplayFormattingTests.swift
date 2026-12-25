import Testing
import SwiftUI
import MouseMasterDomain
@testable import MouseMasterUI

@Suite("Display formatting")
struct DisplayFormattingTests {

    // MARK: ModifierKeys

    // The order is the macOS menu convention, independent of option-set bit order.
    @Test("modifier glyphs follow ⌃⌥⇧⌘ order")
    func modifierOrder() {
        #expect(ModifierKeys([.command, .shift, .option, .control]).symbolString == "⌃⌥⇧⌘")
        #expect(ModifierKeys([.command, .control]).symbolString == "⌃⌘")
    }

    @Test("no modifiers yields an empty string")
    func noModifiers() {
        #expect(ModifierKeys().symbolString == "")
    }

    @Test("single modifiers map to their glyphs")
    func singleModifiers() {
        #expect(ModifierKeys.control.symbolString == "⌃")
        #expect(ModifierKeys.option.symbolString == "⌥")
        #expect(ModifierKeys.shift.symbolString == "⇧")
        #expect(ModifierKeys.command.symbolString == "⌘")
    }

    // MARK: Trigger.summary

    // Single click is the default and is left implicit.
    @Test("single-click button summary has no click suffix")
    func singleClickSummary() {
        #expect(Trigger.button(.extra(4), click: .single, modifiers: [.command]).summary == "⌘extra(4)")
    }

    @Test("non-single clicks are suffixed with the click kind")
    func clickSuffix() {
        #expect(Trigger.button(.middle, click: .double, modifiers: []).summary == "middle (double)")
        #expect(Trigger.button(.left, click: .longPress, modifiers: [.option]).summary == "⌥left (longPress)")
    }

    @Test("scroll and gesture summaries")
    func scrollAndGestureSummary() {
        #expect(Trigger.scroll(.up, modifiers: [.control]).summary == "⌃scroll up")
        #expect(Trigger.gesture(.extra(5), .left, modifiers: []).summary == "extra(5) gesture left")
    }

    // MARK: Action.summary

    @Test("action summaries", arguments: [
        (Action.sendKeystroke(KeyStroke(keyCode: 8, modifiers: [.command, .shift])), "keystroke ⇧⌘#8"),
        (.sendKeystroke(KeyStroke(keyCode: 0)), "keystroke #0"),
        (.launchApp(bundleIdentifier: "com.apple.Safari"), "launch com.apple.Safari"),
        (.openURL("https://example.com"), "open https://example.com"),
        (.runShortcut(name: "Focus"), "shortcut “Focus”"),
        (.system(.missionControl), "system: missionControl"),
        (.remapToButton(.middle), "→ middle"),
        (.doNothing, "do nothing"),
    ])
    func actionSummary(action: Action, expected: String) {
        #expect(action.summary == expected)
    }

    // Empty user-entered fields still render a non-empty prefix rather than
    // collapsing to a blank row.
    @Test("empty action fields still produce a visible summary")
    func emptyFieldSummaries() {
        #expect(Action.launchApp(bundleIdentifier: "").summary == "launch ")
        #expect(Action.runShortcut(name: "").summary == "shortcut “”")
    }

    // MARK: MouseEvent

    @Test("event kind labels")
    func eventLabels() {
        #expect(MouseEvent.Kind.buttonDown(.left).label == "left button down")
        #expect(MouseEvent.Kind.buttonUp(.extra(3)).label == "extra(3) button up")
        #expect(MouseEvent.Kind.scroll(deltaX: 0, deltaY: -2).label == "scroll  Δx 0  Δy -2")
        #expect(MouseEvent.Kind.dragged(deltaX: 5, deltaY: 7).label == "drag  Δx 5  Δy 7")
    }

    @Test("event symbols group button down and up together")
    func eventSymbols() {
        #expect(MouseEvent(kind: .buttonDown(.left)).symbolName == "cursorarrow.click")
        #expect(MouseEvent(kind: .buttonUp(.left)).symbolName == "cursorarrow.click")
        #expect(MouseEvent(kind: .scroll(deltaX: 0, deltaY: 1)).symbolName == "arrow.up.arrow.down")
        #expect(MouseEvent(kind: .dragged(deltaX: 1, deltaY: 0)).symbolName
            == "arrow.up.and.down.and.arrow.left.and.right")
    }

    // MARK: Permissions

    @Test("permission kinds have titles and rationales")
    func permissionKinds() {
        #expect(PermissionKind.accessibility.displayTitle == "Accessibility")
        #expect(PermissionKind.inputMonitoring.displayTitle == "Input Monitoring")
        #expect(!PermissionKind.accessibility.rationale.isEmpty)
        #expect(PermissionKind.accessibility.rationale != PermissionKind.inputMonitoring.rationale)
    }

    // Status must be conveyed by text: denied and not-determined share an icon
    // and tint, so their labels have to differ.
    @Test("permission status display")
    func permissionStatus() {
        #expect(PermissionStatus.granted.label == "Granted")
        #expect(PermissionStatus.denied.label == "Denied")
        #expect(PermissionStatus.notDetermined.label == "Not granted")

        #expect(PermissionStatus.granted.symbolName == "checkmark.circle.fill")
        #expect(PermissionStatus.denied.symbolName == PermissionStatus.notDetermined.symbolName)
        #expect(PermissionStatus.granted.symbolName != PermissionStatus.denied.symbolName)

        #expect(PermissionStatus.granted.tint == .green)
        #expect(PermissionStatus.denied.tint == .orange)
        #expect(PermissionStatus.notDetermined.tint == .orange)
    }
}
