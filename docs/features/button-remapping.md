# Feature: Button Remapping

**Status:** In progress — M2 (capture), M3 (model), M5 (execution), M6 (editor + trigger recorder shipped); double-click and long-press shipped; triple/press-and-hold not implemented
**Depends on:** [Permissions & Onboarding](permissions-and-onboarding.md),
[Action Library](action-library.md)

## Summary

Bind any mouse button — including the extra side buttons (button 3, 4, 5 … up to 32) — to an
action. The core feature of the app: it turns a cheap multi-button mouse into a productivity
device.

## User value

Multi-button mice ship with buttons that macOS ignores or maps to fixed behaviors. Users want
"back button → Mission Control", "side button → paste", "middle click → close tab". Button
Remapping makes every button programmable.

## Behavior

- **Recognized triggers:** button number (0 = left, 1 = right, 2 = middle, 3+ = extra),
  qualified by:
  - **Modifier keys** held at click time (⌘ ⌥ ⌃ ⇧, any combination).
  - **Click type:** single, double, triple, long-press (hold ≥ threshold), and press-and-hold.
- **Two remap modes per mapping:**
  - **Replace** — the original button event is *consumed*; only the mapped action fires.
  - **Augment** — the original event passes through *and* the action fires.
- A button with no mapping behaves natively (pass-through) — Mouse Master never touches
  events it has no rule for.
- **Recorder UI (M6):** the user captures a trigger by physically performing it; the app
  reads it off the live event stream rather than asking the user to pick from a list.

## Safety

- Remapping **left-click (button 0)** to a consuming action can lock the user out of their
  own UI. Left/right remaps are gated behind an explicit confirmation, and the global
  disable toggle in [Menu-Bar Control](menu-bar-control.md) is an always-available escape
  hatch.

## Acceptance criteria

- [ ] Extra buttons (3, 4, 5) are detected and distinguishable from each other.
- [ ] A mapping fires only when its exact `(button, modifiers, click type)` trigger matches.
- [ ] Replace mode suppresses the native behavior; Augment mode preserves it.
- [ ] Unmapped buttons pass through untouched.
- [x] Long-press vs single-click are disambiguated by the configured threshold.
- [ ] Remapping a primary button (0/1) requires explicit confirmation.

## Open questions

- Do we support chording (two buttons pressed together) as a trigger, or defer to a later
  release? (Leaning defer — adds state-machine complexity to the hot path.)
- Default long-press threshold (leaning ~250 ms) — make it user-configurable?
