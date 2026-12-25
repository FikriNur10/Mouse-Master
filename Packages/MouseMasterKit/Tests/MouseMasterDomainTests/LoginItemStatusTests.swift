import Testing
@testable import MouseMasterDomain

@Suite("LoginItemStatus")
struct LoginItemStatusTests {
    @Test("registered covers enabled and awaiting approval only", arguments: [
        (LoginItemStatus.enabled, true),
        (.requiresApproval, true),
        (.disabled, false),
        (.unavailable, false),
    ])
    func isRegistered(status: LoginItemStatus, expected: Bool) {
        #expect(status.isRegistered == expected)
    }
}
