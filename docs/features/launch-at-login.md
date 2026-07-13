# Feature: Launch at Login

**Status:** Planned — M8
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
- A single toggle in Settings registers/unregisters the login item and reflects the current
  registration state read back from the system.
- Disabled by default; enabling it is an explicit user choice.
- If the system reports the login item as disabled by the user (via System Settings → General
  → Login Items), the toggle reflects that truthfully rather than showing a stale "on".

## Acceptance criteria

- [ ] Enabling the toggle registers the app as a login item; disabling unregisters it.
- [ ] The toggle reflects the actual system registration state, including out-of-app changes.
- [ ] Default state is off.
- [ ] No deprecated login-item APIs or separate helper target are used.

## Open questions

- Launch **hidden** (menu-bar only, no window) on login — assume yes, since the app is a
  menu-bar agent with no main window anyway.
