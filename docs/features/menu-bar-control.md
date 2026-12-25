# Feature: Menu-Bar Control

**Status:** In progress — enable switch, permission warning, launch-at-login item, Settings and
Quit, and active-profile indicator shipped; enabled/disabled icon states not implemented
**Depends on:** none (the app's primary surface)

## Summary

Mouse Master runs as a menu-bar agent with no Dock icon. The menu-bar item is the app's home:
it shows status, exposes the global enable/disable switch, surfaces the active profile, and
opens Settings.

## User value

An always-on utility must be unobtrusive yet instantly reachable. The menu bar gives users a
one-click way to pause remapping (critical when a mapping misbehaves) and to see at a glance
whether the app is active.

## Behavior

- A `MenuBarExtra` status item is present whenever the app runs; `LSUIElement` keeps it out of
  the Dock and app switcher.
- Menu contents:
  - **Enable / Disable Mouse Master** — global kill switch that pauses *all* remapping and
    lets events pass through natively. The always-available escape hatch referenced by
    [Button Remapping](button-remapping.md).
  - **Active profile** indicator (from [Per-App Profiles](per-app-profiles.md)) — a grey
    *Active Profile: <name>* line: the frontmost app's enabled profile, else *Global*, else
    *None* (Global switched off). Set by `RemappingCoordinator` on its 1 s tick from
    `Configuration.activeAppProfile(forApp:)` — the same lookup rule resolution uses — so it
    lags an app switch by up to 1 s.
  - **Launch at Login** — checkmark item mirroring the Setup-tab toggle; reads *Launch at
    Login (needs approval)* while System Settings approval is pending (see
    [Launch at Login](launch-at-login.md)).
  - **Open Settings…** — opens the settings window on demand.
  - **Permissions status** — a warning affordance when a required grant is missing
    (see [Permissions & Onboarding](permissions-and-onboarding.md)).
  - **Quit.**
- The engine's lifecycle is independent of any window: closing Settings does not stop
  remapping.

## Acceptance criteria

- [ ] The menu-bar item appears on launch; no Dock icon or app-switcher entry is present.
- [ ] Disable pauses all remapping immediately; Enable resumes it — without restarting the
      app.
- [ ] Settings opens and closes without affecting the running engine.
- [ ] A missing required permission is reflected as a visible warning in the menu.
- [ ] The icon communicates enabled vs disabled state at a glance.

## Open questions

- Icon states and their exact visual encoding (enabled/disabled/permission-missing) — to be
  decided with the settings UI in M6, and shipped with a legend so the meaning is
  self-explanatory.
