/// Port for the frontmost application's bundle identifier.
///
/// The seam that lets per-app profile resolution stay in the Domain and fully
/// testable: the coordinator asks *what app is in front* through this protocol,
/// and the concrete adapter (`SystemFrontmostAppService`, in the Engine) is the
/// only code that touches AppKit's `NSWorkspace`. Tests inject a fake.
public protocol FrontmostAppProviding: Sendable {
    /// The bundle identifier of the frontmost application, or `nil` when there is
    /// none or it can't be determined (e.g. a process without a bundle id).
    func currentBundleIdentifier() -> String?
}
