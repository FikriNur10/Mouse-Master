# Permissions

How Mouse Master detects, requests, and surfaces the macOS privacy permissions it needs. This
documents the design shipped in Milestone 1.

See also the feature spec: [`../features/permissions-and-onboarding.md`](../features/permissions-and-onboarding.md).

## Design: port + adapter

Permission handling is split across layers so the flow is testable without real TCC state:

| Layer | Type | Responsibility |
| ----- | ---- | -------------- |
| Domain | `PermissionKind`, `PermissionStatus`, `PermissionsSnapshot` | Value model + readiness logic (`isReady`, `missingRequired`) — pure, unit-tested |
| Domain | `PermissionService` (protocol) | The port: `status(of:)`, `request(_:)`, `openSystemSettings(for:)`, and a default `snapshot()` |
| Engine | `SystemPermissionService` | The adapter: the only code that calls TCC APIs and opens System Settings |
| UI | `PermissionsViewModel` | `@MainActor @Observable` presentation state over the port |
| UI | `PermissionsView` | Onboarding rows + poll/foreground refresh |

Tests inject a fake `PermissionService`, so the view model and readiness logic are verified
with no real permissions involved.

## Permissions

| Permission | Detect | Request | When |
| ---------- | ------ | ------- | ---- |
| **Accessibility** | `AXIsProcessTrusted()` | `AXIsProcessTrustedWithOptions([...Prompt: true])` | Required, day one |
| **Input Monitoring** | `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)` | `IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)` | Required, day one |
| **Automation** (Apple Events) | — | — | Deferred to Milestone 5 (script actions only) |

### Status mapping

`IOHIDCheckAccess` returns granted / denied / unknown, mapped directly to `PermissionStatus`.

Accessibility exposes only *trusted / not-trusted* — it **cannot distinguish a denial from a
first run** — so a non-trusted result maps to `.notDetermined`. The UI treats anything other
than `.granted` as "needs action" and drives the user to System Settings either way, so the
lost distinction has no user-facing cost.

### Gotcha: `kAXTrustedCheckOptionPrompt`

That symbol is imported into Swift as a global **mutable `var`**, which Swift 6 strict
concurrency rejects as shared mutable state. We pass the option key by its stable literal value
`"AXTrustedCheckOptionPrompt"` instead of referencing the symbol.

## Deep-linking System Settings

Once a permission is denied, no prompt reappears, so the reliable path is to open the exact
Privacy pane:

```
x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility
x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent
```

Opened via `NSWorkspace.shared.open(_:)`.

## Refresh model

Grants change **out-of-process** (the user flips a switch in System Settings), so status is not
event-driven. `PermissionsView` refreshes:

- on a lightweight 2-second poll while the view is visible (a `.task` loop, auto-cancelled on
  disappear — no lingering timer), and
- immediately on `NSApplication.didBecomeActiveNotification` when the user tabs back.

## Entitlements note

Accessibility and Input Monitoring need **no** `Info.plist` usage-description strings (unlike
camera/mic). Automation will require `NSAppleEventsUsageDescription` when it lands in M5. The
app is non-sandboxed with Hardened Runtime on (set as build settings; see
[`../README.md`](../README.md)).
