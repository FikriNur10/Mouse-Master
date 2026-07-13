# Feature: Permissions & Onboarding

**Status:** In progress — M1 (detection + onboarding shipped; Automation deferred to M5)
**Depends on:** none (gates every event-related feature)
**Design doc:** [`../permissions/README.md`](../permissions/README.md)

## Summary

Guide the user through granting the macOS permissions Mouse Master needs, detect grant state,
and keep the app honest about what it can and can't do until permissions are in place. Without
this, the app silently fails — the event tap simply never receives events.

## User value

The single biggest source of "it doesn't work" for tools in this class is ungranted
permissions with no explanation. A clear, guided flow turns a dead app into a working one and
builds trust.

## Required permissions

| Permission                              | Needed for                                                   | When            |
| --------------------------------------- | ------------------------------------------------------------ | --------------- |
| **Accessibility** (`AXIsProcessTrusted`) | An active tap that modifies/consumes events — the core grant | Day one         |
| **Input Monitoring**                    | Listening to HID-level mouse/keyboard input (macOS 10.15+)   | Day one         |
| **Automation** (Apple Events)           | Only if a mapping runs a script/AppleScript action           | Conditional     |

## Behavior

- On launch, detect each permission's state via its native API.
- If a required grant is missing, present a **guided onboarding** step that:
  - Explains *why* the permission is needed in plain language.
  - **Deep-links** to the exact System Settings pane (Privacy & Security → Accessibility /
    Input Monitoring).
  - **Polls / re-checks** on window foreground and via periodic checks, advancing
    automatically once granted — no manual "I'm done" button required.
- The event engine **does not start** until required grants are present; state is reflected in
  [Menu-Bar Control](menu-bar-control.md).
- Automation is requested lazily — only when the user first configures a script action.
- Exposed to the domain as a `PermissionService` port so the flow is fully testable with a
  fake permission provider.

## Acceptance criteria

- [ ] Each permission's granted/denied state is detected accurately at launch.
- [ ] A missing required grant blocks engine start and shows a clear explanation.
- [ ] Onboarding deep-links to the correct System Settings pane.
- [ ] Granting a permission is detected without an app restart (poll/foreground re-check).
- [ ] Automation is only requested when a script action is first configured.
- [ ] The flow is unit-testable via an injected fake `PermissionService`.

## Open questions

- If the user revokes a permission while running, do we hard-stop or degrade to disabled with
  a prompt? (Leaning: degrade + prominent prompt.)
