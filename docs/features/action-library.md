# Feature: Action Library

**Status:** In progress — M5 (execution shipped; desktop system actions best-effort)
**Depends on:** [Permissions & Onboarding](permissions-and-onboarding.md); Automation grant
for script actions

## Summary

The catalog of actions a trigger can invoke. Triggers ([buttons](button-remapping.md),
[scroll/gestures](scroll-and-gesture-triggers.md)) are the inputs; the Action Library is the
set of outputs. Actions are extensible — new action types slot in without touching the
trigger or engine layers.

## User value

A remap is only as useful as what it can do. A broad, reliable action set is what lets a
single mouse button replace a keyboard shortcut, a Dock click, or a system gesture.

## Action types (v1)

| Action                | Effect                                                          | Extra permission |
| --------------------- | -------------------------------------------------------------- | ---------------- |
| **Send Keystroke**    | Synthesize a key combo (e.g. ⌘W, ⌃→)                           | —                |
| **Launch / Activate App** | Open an app, or focus it if already running                | —                |
| **Open URL or File**  | Open a URL, file, or folder with its default handler           | —                |
| **Run Shortcut**      | Invoke a macOS Shortcuts workflow by name                      | —                |
| **System Action**     | Mission Control, App Exposé, Launchpad, Show Desktop, switch space left/right, media/volume/brightness keys, sleep display | — |
| **Mouse Action**      | Emit a different mouse event (e.g. remap a side button to middle-click) | —        |
| **Run Script**        | Execute a shell or AppleScript snippet                         | Automation       |
| **Block / No-op**     | Consume the event and do nothing (disable a button)            | —                |

## Behavior

- Every action conforms to one uniform contract so triggers bind to actions polymorphically
  (Open/Closed — adding an action type requires no change to existing code).
- **Actions never run on the event-tap thread.** They are dispatched to an `ActionDispatcher`
  actor off the hot path so a slow action (launching an app, running a script) can't stall or
  disable the tap.
- Actions are **fire-and-forget** from the trigger's perspective; failures surface as
  non-blocking notifications, never as a hang.

## Acceptance criteria

- [ ] Each v1 action type executes correctly from a bound trigger.
- [ ] Actions execute off the event-tap thread; a deliberately slow action never disables the
      tap.
- [ ] Send Keystroke reproduces the exact modifier + key combination.
- [ ] Script actions are disabled/hidden until the Automation permission is granted.
- [ ] An action failure produces a user-visible, non-blocking error, not a crash or hang.

## Open questions

- Action chaining (one trigger → sequence of actions) — v1 or later? (Leaning later; single
  action per mapping for v1.)
- Do we ship a curated preset list of common System Actions, or expose the raw catalog?
