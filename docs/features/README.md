# Features

Catalog of Mouse Master's user-facing features. Each feature has its own spec file defining
*what* it does, the behavior contract, and its acceptance criteria — independent of *how*
it's implemented (that lives in `docs/architecture/`).

Features are defined here first, then built across the milestones in the
[roadmap](../README.md#development-roadmap). A single feature often spans several milestones
(e.g. remapping needs the engine in M2, the domain model in M3, execution in M5, and UI in
M6).

## Catalog

| Feature                                                    | Primary milestone(s) | Status  |
| ---------------------------------------------------------- | -------------------- | ------- |
| [Button Remapping](button-remapping.md)                    | M2, M3, M5, M6       | In progress |
| [Scroll & Gesture Triggers](scroll-and-gesture-triggers.md) | M2, M3, M5           | In progress |
| [Action Library](action-library.md)                        | M5                   | In progress |
| [Per-App Profiles](per-app-profiles.md)                    | M7                   | In progress |
| [Configuration Import/Export](configuration-import-export.md) | M4                | In progress |
| [Menu-Bar Control](menu-bar-control.md)                    | M0, M8               | In progress |
| [Permissions & Onboarding](permissions-and-onboarding.md)  | M1                   | In progress |
| [Launch at Login](launch-at-login.md)                      | M8                   | Shipped |

Status values: **Planned** → **In progress** → **Shipped**. Update the row when a feature's
state changes.

## Feature spec template

New features get a file in this folder using the shape below, and a row in the catalog above.

```markdown
# Feature: <Name>

**Status:** Planned — <milestone(s)>
**Depends on:** <permissions / other features / none>

## Summary
One paragraph: what the user can do.

## User value
Why it matters — the job the user is hiring this feature for.

## Behavior
- The concrete, observable behavior contract.

## Acceptance criteria
- [ ] Testable statements that define "done".

## Open questions
- Decisions not yet made.
```

## Concepts shared across features

- **Trigger** — the input that fires a mapping: a mouse button, a scroll, or a gesture,
  optionally qualified by modifier keys, click type, and per-app scope.
- **Action** — what happens when a trigger fires (see [Action Library](action-library.md)).
- **Mapping** — a single `Trigger → Action` binding.
- **Profile** — a named set of mappings, either global or scoped to one app
  (see [Per-App Profiles](per-app-profiles.md)).
