import Testing
@testable import MouseMasterDomain

@Suite("MouseButton")
struct MouseButtonTests {

    // Happy path: the well-known indices map to their named cases, both ways.
    @Test("named buttons map to their canonical index")
    func namedButtonsRoundTrip() {
        #expect(MouseButton(buttonNumber: 0) == .left)
        #expect(MouseButton(buttonNumber: 1) == .right)
        #expect(MouseButton(buttonNumber: 2) == .middle)

        #expect(MouseButton.left.buttonNumber == 0)
        #expect(MouseButton.right.buttonNumber == 1)
        #expect(MouseButton.middle.buttonNumber == 2)
    }

    // Edge: the boundary at index 3 and arbitrary higher indices.
    @Test("index 3 and above become extra buttons")
    func extraButtons() {
        #expect(MouseButton(buttonNumber: 3) == .extra(3))
        #expect(MouseButton(buttonNumber: 7) == .extra(7))
        #expect(MouseButton.extra(4).buttonNumber == 4)
    }

    // Edge: index is preserved across a full round-trip for a representative range.
    @Test("button number round-trips for a representative range")
    func roundTrip() {
        for n in 0...31 {
            #expect(MouseButton(buttonNumber: n).buttonNumber == n)
        }
    }

    // Edge: only left/right are primary — this drives the remap-safety gate.
    @Test("only left and right are primary")
    func primaryClassification() {
        #expect(MouseButton.left.isPrimary)
        #expect(MouseButton.right.isPrimary)
        #expect(!MouseButton.middle.isPrimary)
        #expect(!MouseButton.extra(4).isPrimary)
    }

    // Edge: extra buttons are distinguished by their index; named cases differ.
    @Test("equality distinguishes buttons by identity")
    func equality() {
        #expect(MouseButton.extra(3) == MouseButton.extra(3))
        #expect(MouseButton.extra(3) != MouseButton.extra(4))
        #expect(MouseButton.left != MouseButton.right)
    }

    @Test("description is stable and human-readable")
    func descriptions() {
        #expect(MouseButton.left.description == "left")
        #expect(MouseButton.right.description == "right")
        #expect(MouseButton.middle.description == "middle")
        #expect(MouseButton.extra(5).description == "extra(5)")
    }
}
