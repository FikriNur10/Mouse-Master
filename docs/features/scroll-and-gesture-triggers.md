# Feature: Scroll & Gesture Triggers

**Status:** Scroll shipped. Gesture (hold + flick) and long-press shipped — recognized
on button-up by `EventProcessor`; double-click deferred to a follow-up.
**Depends on:** [Permissions & Onboarding](permissions-and-onboarding.md),
[Action Library](action-library.md)

## Summary

Fire actions from scroll-wheel events and from directional "mouse gestures" (hold a button,
move the mouse in a direction, release). Extends triggers beyond discrete clicks into
motion.

## User value

A scroll wheel and pointer motion are expressive inputs that macOS underuses. Users want
"⌃+scroll → zoom", "horizontal scroll → switch desktops", or "hold side button + flick right
→ next tab" without buying a gesture pad.

## Behavior

- **Scroll triggers:**
  - Direction: scroll up / down / left / right.
  - Optional modifier keys held during the scroll.
  - Optional per-app **scroll inversion** (natural ↔ reverse) independent of the system
    setting.
- **Gesture triggers:**
  - A gesture = hold a designated button → move the pointer past a distance threshold in a
    cardinal direction (↑ ↓ ← →) → release.
  - Recognized on button-up by evaluating the accumulated motion vector; no on-screen
    drawing required for v1.
- **Long-press:** hold a button past a duration threshold without moving → recognized on
  button-up (fires on release).
- **Binding-aware deferral:** the recognizer defers a button's decision to button-up **only**
  when that button+modifiers carries a gesture or long-press binding
  (`CompiledRuleSet.hasDeferredTrigger`); otherwise single-click keeps its instant
  fire-on-press behavior — zero latency/regression for ordinary mappings. A deferred button's
  short, still click falls back to single-click.
- Thresholds (current defaults, `EventProcessor`): gesture distance 25 pt, long-press 0.4 s.
- Scroll, gesture, and drag events with no matching rule pass through natively.

## Performance note

Scroll and motion events arrive at high frequency and land on the hot path. Gesture
detection accumulates a lightweight motion delta per active gesture and only classifies on
release — it must not allocate or lock per event (see
[event pipeline](../README.md#the-event-pipeline-hot-path)).

## Acceptance criteria

- [x] Vertical and horizontal scroll directions are distinguished.
- [x] Modifier-qualified scroll triggers fire only with the modifier held.
- [x] A gesture fires only when motion exceeds the distance threshold in the matched
      direction.
- [ ] Per-app scroll inversion applies without affecting other apps.
- [ ] High-frequency scroll input does not disable the event tap (no timeout).

## Open questions

- Diagonal / multi-segment gestures (e.g. ↑ then →) — defer to a later release? (Leaning
  defer; cardinal-only for v1.)
- Should gesture distance threshold be in points or a percentage of screen size?
