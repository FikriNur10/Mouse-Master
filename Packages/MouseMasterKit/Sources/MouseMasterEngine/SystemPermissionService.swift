import AppKit
import ApplicationServices
import IOKit.hid
import MouseMasterDomain

/// The real macOS adapter for `PermissionService`.
///
/// A thin, stateless translation layer over TCC APIs — deliberately holds no
/// logic worth unit-testing (readiness lives in `PermissionsSnapshot`, flow in
/// the view model). Its correctness is verified by running the app, since these
/// calls depend on live system permission state that a unit test cannot fake.
public struct SystemPermissionService: PermissionService {
    public init() {}

    public func status(of kind: PermissionKind) -> PermissionStatus {
        switch kind {
        case .accessibility:
            // Accessibility exposes only trusted / not-trusted — a denial is
            // indistinguishable from "never asked", so both map to notDetermined.
            return AXIsProcessTrusted() ? .granted : .notDetermined

        case .inputMonitoring:
            let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
            if access == kIOHIDAccessTypeGranted { return .granted }
            if access == kIOHIDAccessTypeDenied { return .denied }
            return .notDetermined
        }
    }

    public func request(_ kind: PermissionKind) {
        switch kind {
        case .accessibility:
            // Passing the prompt option both requests trust and adds the app to
            // the Accessibility list, surfacing the system prompt on first run.
            //
            // We use the literal key value rather than `kAXTrustedCheckOptionPrompt`
            // because that symbol is imported as a global mutable `var`, which Swift
            // 6 strict concurrency rejects as shared mutable state. The string value
            // is stable and documented.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)

        case .inputMonitoring:
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }
    }

    public func openSystemSettings(for kind: PermissionKind) {
        // The pane anchors are stable, undocumented-but-ubiquitous identifiers
        // used across the ecosystem to deep-link Privacy panes.
        let anchor: String
        switch kind {
        case .accessibility: anchor = "Privacy_Accessibility"
        case .inputMonitoring: anchor = "Privacy_ListenEvent"
        }
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}
