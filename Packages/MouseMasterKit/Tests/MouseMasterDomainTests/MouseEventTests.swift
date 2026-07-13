import Testing
@testable import MouseMasterDomain

@Suite("ModifierKeys")
struct ModifierKeysTests {

    @Test("contains reports individual members")
    func containsIndividual() {
        let m: ModifierKeys = [.command, .shift]
        #expect(m.contains(.command))
        #expect(m.contains(.shift))
        #expect(!m.contains(.option))
        #expect(!m.contains(.control))
    }

    @Test("empty set contains nothing")
    func emptyHasNone() {
        let m: ModifierKeys = []
        #expect(m.isEmpty)
        #expect(!m.contains(.command))
    }

    @Test("set algebra behaves")
    func setAlgebra() {
        let a: ModifierKeys = [.command]
        let b: ModifierKeys = [.shift]
        #expect(a.union(b) == [.command, .shift])
        #expect(a.intersection(b).isEmpty)
        #expect(a.union(b).contains(.command))
    }
}

@Suite("MouseEvent")
struct MouseEventTests {

    @Test("equality distinguishes kind")
    func equality() {
        #expect(MouseEvent(kind: .buttonDown(.left)) == MouseEvent(kind: .buttonDown(.left)))
        #expect(MouseEvent(kind: .buttonDown(.left)) != MouseEvent(kind: .buttonUp(.left)))
    }

    @Test("carries button and modifiers")
    func carriesModifiers() {
        let e = MouseEvent(kind: .buttonDown(.extra(4)), modifiers: [.command])
        #expect(e.modifiers.contains(.command))
        guard case .buttonDown(let button) = e.kind else {
            Issue.record("expected buttonDown"); return
        }
        #expect(button == .extra(4))
    }

    @Test("scroll carries deltas, defaults to no modifiers")
    func scroll() {
        let e = MouseEvent(kind: .scroll(deltaX: -2, deltaY: 3))
        #expect(e.kind == .scroll(deltaX: -2, deltaY: 3))
        #expect(e.modifiers.isEmpty)
    }
}
