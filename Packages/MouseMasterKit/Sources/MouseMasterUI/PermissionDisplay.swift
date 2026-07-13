import SwiftUI
import MouseMasterDomain

// Presentation-only display metadata for the domain permission types. Kept in
// the UI layer (not Domain) because copy, icons, and colors are presentation
// concerns and localizable here without polluting the model.

extension PermissionKind {
    /// Short, human-facing name shown as the row title.
    var displayTitle: String {
        switch self {
        case .accessibility: "Accessibility"
        case .inputMonitoring: "Input Monitoring"
        }
    }

    /// Plain-language reason the permission is needed — shown under the title so
    /// the user understands the ask rather than blindly granting.
    var rationale: String {
        switch self {
        case .accessibility:
            "Lets Mouse Master modify and intercept mouse events, so it can remap your buttons."
        case .inputMonitoring:
            "Lets Mouse Master read mouse and keyboard input to detect your triggers."
        }
    }
}

extension PermissionStatus {
    /// Explicit text label. The status is carried by this word, not by color —
    /// color only reinforces it — so the row is unambiguous without a legend.
    var label: String {
        switch self {
        case .granted: "Granted"
        case .denied: "Denied"
        case .notDetermined: "Not granted"
        }
    }

    var symbolName: String {
        switch self {
        case .granted: "checkmark.circle.fill"
        case .denied, .notDetermined: "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .granted: .green
        case .denied, .notDetermined: .orange
        }
    }
}
