import SwiftUI
import AppKit

/// Static facts shown on the credits screen. Pure and testable — the view is
/// just a projection of this, and version resolution has safe fallbacks so a
/// missing Info.plist key never crashes the About tab.
public struct AboutInfo: Sendable, Equatable {
    public let appName: String
    public let author: String
    public let githubURL: URL
    public let version: String

    public init(appName: String, author: String, githubURL: URL, version: String) {
        self.appName = appName
        self.author = author
        self.githubURL = githubURL
        self.version = version
    }

    /// This app's credit details.
    public static let author = "Fikri Nur Diega"
    // Force-unwrap is safe: a compile-time constant, valid literal (also covered
    // by a unit test so a typo can't slip through).
    public static let githubURL = URL(string: "https://github.com/FikriNur10")!

    /// Builds from a bundle info dictionary, keeping the branded display name and
    /// falling back to sensible defaults when version keys are absent.
    public static func make(
        info: [String: Any]?,
        appName: String = "Mouse Master",
        author: String = AboutInfo.author,
        githubURL: URL = AboutInfo.githubURL
    ) -> AboutInfo {
        let short = (info?["CFBundleShortVersionString"] as? String) ?? "1.0"
        let build = (info?["CFBundleVersion"] as? String) ?? "1"
        return AboutInfo(
            appName: appName,
            author: author,
            githubURL: githubURL,
            version: "\(short) (\(build))"
        )
    }

    public static func current(bundle: Bundle = .main) -> AboutInfo {
        make(info: bundle.infoDictionary)
    }
}

/// The About / credits tab.
///
/// Styled to echo the app icon's dark-and-gold identity: the real app icon,
/// name + version, and a highlighted credit for the author with a tappable
/// GitHub link. Kept a thin projection of `AboutInfo`.
public struct AboutView: View {
    private let info: AboutInfo

    public init(info: AboutInfo = .current()) {
        self.info = info
    }

    // The crown gold from the app icon, reused as the section accent.
    private let gold = Color(red: 0.80, green: 0.66, blue: 0.42)

    public var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            appIcon
                .resizable()
                .interpolation(.high)
                .frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.30), radius: 10, y: 5)

            Text(info.appName)
                .font(.largeTitle.weight(.bold))
                .padding(.top, 14)

            Text("Version \(info.version)")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Divider()
                .frame(maxWidth: 200)
                .padding(.vertical, 22)

            Text("CREATED BY")
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(.secondary)

            Text(info.author)
                .font(.title2.weight(.semibold))
                .foregroundStyle(gold)
                .padding(.top, 4)

            Link(destination: info.githubURL) {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                    Text(hostAndPath)
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(gold)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(Capsule().fill(gold.opacity(0.14)))
                .overlay(Capsule().strokeBorder(gold.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 18)
            // Link doesn't switch the cursor on macOS by itself; nudge it so the
            // affordance reads as clickable.
            .onHover { inside in
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }

            Spacer(minLength: 0)

            Text("Mouse Master · Made with SwiftUI")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    /// GitHub URL without the scheme, e.g. `github.com/FikriNur10`.
    private var hostAndPath: String {
        info.githubURL.absoluteString.replacingOccurrences(of: "https://", with: "")
    }

    /// The live app icon, falling back to an SF Symbol if unavailable.
    private var appIcon: Image {
        if let icon = NSApplication.shared.applicationIconImage {
            return Image(nsImage: icon)
        }
        return Image(systemName: "cursorarrow.click.2")
    }
}
