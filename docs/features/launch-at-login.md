# Feature: Launch at Login

**Status:** Shipped — toggle in the Setup tab and a checkmark item in the menu-bar menu
**Depends on:** none

## Summary

Optionally start Mouse Master automatically when the user logs in, so remapping is active
without a manual launch. Off by default; a single toggle in Settings.

## User value

An always-on utility that the user must remember to start is an always-on utility that's
usually off. Launch-at-login makes the configured mappings simply *always there*.

## Behavior

- Backed by `SMAppService.mainApp` (the modern, sandbox-friendly, Ventura+ API) — no legacy
  login-item shims or helper bundles.
- A toggle in the Setup tab and a checkmark item in the menu-bar menu register/unregister the
  login item. Both read the state back from the system after every change and whenever they
  appear, so a failed registration or an out-of-app change never leaves a stale "on".
- **Requires approval** (registered, but not yet allowed in Login Items — also what the system
  reports after the user switches it off there): the toggle stays on, the Setup tab shows an
  orange hint with an *Open Login Items…* link, and the menu item reads *Launch at Login (needs
  approval)*. Switching it off unregisters.
- **Unavailable** (`SMAppService.Status.notFound`, e.g. an unsigned or relocated build): the
  control is disabled with an explanatory caption.
- Registration errors are shown under the Setup toggle; the next success clears them.
- Disabled by default; enabling it is an explicit user choice.
- If the system reports the login item as disabled by the user (via System Settings → General
  → Login Items), the toggle reflects that truthfully rather than showing a stale "on".

## Acceptance criteria

- [x] Enabling the toggle registers the app as a login item; disabling unregisters it.
- [x] The toggle reflects the actual system registration state, including out-of-app changes.
- [x] Default state is off.
- [x] No deprecated login-item APIs or separate helper target are used.

## Implementation

- Port: `LoginItemService` + `LoginItemStatus` (Domain).
- Adapter: `SystemLoginItemService` over `SMAppService.mainApp` (Engine).
- View model: `LaunchAtLoginViewModel` (UI), shared by `LaunchAtLoginView` (Setup tab) and
  `MenuBarContent`; unit-tested against a fake service.
- Gotcha: `SMAppService` registration needs a signed build; from a debug build in DerivedData
  the status may be `requiresApproval` or `notFound`. Verify in a signed build in
  `/Applications`.

## Open questions

- Launch **hidden** (menu-bar only, no window) on login — assume yes, since the app is a
  menu-bar agent with no main window anyway.
