import Testing
import Foundation
@testable import MouseMasterDomain

/// Round-trip tests proving the domain model persists faithfully — the
/// foundation the Milestone 4 config store relies on.
@Suite("Codable round-trips")
struct RuleCodableTests {
    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(T.self, from: data)
    }

    @Test("MouseButton round-trips, including extra buttons")
    func mouseButton() throws {
        #expect(try roundTrip(MouseButton.left) == .left)
        #expect(try roundTrip(MouseButton.extra(7)) == .extra(7))
    }

    @Test("ModifierKeys encodes as a bare integer")
    func modifierKeys() throws {
        let mods: ModifierKeys = [.command, .shift]
        let data = try JSONEncoder().encode(mods)
        #expect(String(data: data, encoding: .utf8) == "\(mods.rawValue)")
        #expect(try roundTrip(mods) == mods)
    }

    @Test("Trigger round-trips for button and scroll")
    func trigger() throws {
        let button = Trigger.button(.extra(4), click: .longPress, modifiers: [.command, .option])
        let scroll = Trigger.scroll(.left, modifiers: [])
        let gesture = Trigger.gesture(.extra(5), .down, modifiers: [.control])
        #expect(try roundTrip(button) == button)
        #expect(try roundTrip(scroll) == scroll)
        #expect(try roundTrip(gesture) == gesture)
    }

    @Test("Action round-trips across its cases")
    func action() throws {
        let keystroke = Action.sendKeystroke(KeyStroke(keyCode: 8, modifiers: [.command]))
        #expect(try roundTrip(keystroke) == keystroke)
        #expect(try roundTrip(Action.system(.missionControl)) == .system(.missionControl))
        #expect(try roundTrip(Action.system(.spaceLeft)) == .system(.spaceLeft))
        #expect(try roundTrip(Action.system(.spaceRight)) == .system(.spaceRight))
        #expect(try roundTrip(Action.remapToButton(.middle)) == .remapToButton(.middle))
        #expect(try roundTrip(Action.launchApp(bundleIdentifier: "com.apple.Safari")) == .launchApp(bundleIdentifier: "com.apple.Safari"))
        #expect(try roundTrip(Action.doNothing) == .doNothing)
    }

    @Test("Profile round-trips with its mappings")
    func profile() throws {
        let profile = Profile(
            name: "Browser",
            scope: .app(bundleIdentifier: "com.apple.Safari"),
            mappings: [
                Mapping(trigger: .button(.extra(3), click: .single, modifiers: []),
                        action: .sendKeystroke(KeyStroke(keyCode: 123))),
                Mapping(trigger: .scroll(.up, modifiers: [.command]),
                        action: .system(.volumeUp), isEnabled: false),
            ]
        )
        #expect(try roundTrip(profile) == profile)
    }
}
