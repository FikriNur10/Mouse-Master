# Feature: Scroll & Gesture Triggers

**Status:** Planned — M2 (capture), M3 (model), M5 (execution)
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
- Scroll and gesture events with no matching rule pass through natively.

## Performance note

Scroll and motion events arrive at high frequency and land on the hot path. Gesture
detection accumulates a lightweight motion delta per active gesture and only classifies on
release — it must not allocate or lock per event (see
[event pipeline](../README.md#the-event-pipeline-hot-path)).

## Acceptance criteria

- [ ] Vertical and horizontal scroll directions are distinguished.
- [ ] Modifier-qualified scroll triggers fire only with the modifier held.
- [ ] A gesture fires only when motion exceeds the distance threshold in the matched
      direction.
- [ ] Per-app scroll inversion applies without affecting other apps.
- [ ] High-frequency scroll input does not disable the event tap (no timeout).

## Open questions

- Diagonal / multi-segment gestures (e.g. ↑ then →) — defer to a later release? (Leaning
  defer; cardinal-only for v1.)
- Should gesture distance threshold be in points or a percentage of screen size?
