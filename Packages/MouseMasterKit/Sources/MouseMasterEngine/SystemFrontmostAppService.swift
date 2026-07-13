import AppKit
import MouseMasterDomain

/// The real macOS adapter for `FrontmostAppProviding`.
///
/// Thin platform glue over `NSWorkspace`, holding no branch-worthy logic (the
/// merge decision lives in `Configuration.activeMappings(forApp:)`), so it is not
/// unit-tested — like the permission adapter. Reading `NSWorkspace.shared` from a
/// nonisolated method mirrors `SystemPermissionService`.
public struct SystemFrontmostAppService: FrontmostAppProviding {
    public init() {}

    public func currentBundleIdentifier() -> String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
}
