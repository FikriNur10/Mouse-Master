import Testing
import Foundation
@testable import MouseMasterUI

@Suite("AboutInfo")
struct AboutInfoTests {

    // The credit link must point at the author's real profile.
    @Test("github URL is the author's profile")
    func githubURL() {
        #expect(AboutInfo.githubURL.absoluteString == "https://github.com/FikriNur10")
        #expect(AboutInfo.author == "Fikri Nur Diega")
    }

    // Happy path: version combines short version and build number.
    @Test("version combines short version and build")
    func versionFormat() {
        let info = AboutInfo.make(info: [
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
        ])
        #expect(info.version == "1.0 (1)")
        #expect(info.appName == "Mouse Master")
        #expect(info.author == "Fikri Nur Diega")
    }

    // Edge: a nil info dictionary falls back rather than crashing the About tab.
    @Test("missing info dictionary falls back safely")
    func nilInfoFallsBack() {
        let info = AboutInfo.make(info: nil)
        #expect(info.version == "1.0 (1)")
    }

    // Edge: partial info (build key missing) still resolves.
    @Test("a missing build key falls back to 1")
    func partialInfo() {
        let info = AboutInfo.make(info: ["CFBundleShortVersionString": "2.3"])
        #expect(info.version == "2.3 (1)")
    }

    // Edge: overrides are carried through unchanged.
    @Test("custom author and url are preserved")
    func customValues() {
        let url = URL(string: "https://example.com/x")!
        let info = AboutInfo.make(info: [:], author: "Someone", githubURL: url)
        #expect(info.author == "Someone")
        #expect(info.githubURL == url)
    }
}
