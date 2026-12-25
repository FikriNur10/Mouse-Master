# Feature: Scroll & Gesture Triggers

**Status:** Scroll shipped. Gesture (hold + flick) and long-press shipped — recognized
on button-up by `EventProcessor`; double-click shipped.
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
- **Double-click:** two clicks of the same button with the same modifiers, the second *down*
  within **0.25 s** of the first *up* (inclusive). Fires on the second down; its up is consumed.
  - A plain click on a button+modifiers with a double binding is **held**: the tap schedules a
    one-shot timer on its own run loop (`EventDecision.pendingClick` →
    `EventProcessor.expirePendingClick`). If no second click arrives, the single-click mapping
    fires — or, when only the double is bound, the original click is **replayed**
    (`.remapToButton`), so the button keeps its normal behavior in the app.
  - Any later event first flushes held clicks whose window has passed, so actions stay in
    input order even if the timer is late. A stale timer (older click on the same button) is
    ignored by matching the held click's release time.
  - A second click with different modifiers releases the held click as a single; other
    buttons inside the window don't affect it. Turning remapping off drops held clicks.
  - Window is shorter than macOS's default double-click interval (0.5 s) because it is added
    to every single click on such a button. Long-press and gestures still win on release.
  - Gotcha: the replayed click is a synthetic down+up at the current pointer position without
    the original modifiers.
- **Binding-aware deferral:** the recognizer defers a button's decision to button-up **only**
  when that button+modifiers carries a gesture, long-press, or double-click binding
  (`CompiledRuleSet.hasDeferredTrigger`); otherwise single-click keeps its instant
  fire-on-press behavior — zero latency/regression for ordinary mappings. A deferred button's
  still click (short, or held past an *unbound* long-press) falls back to its single-click
  mapping, or — when none is bound — replays the original click, so a button with only
  long-press/gesture bindings keeps its normal click in apps.
- **Drag pass-through:** a deferred press whose motion can't become a bound gesture is handed
  back to the app, so drag-with-button (e.g. middle-button panning) keeps working:
  - No gesture bound on that button+modifiers → released after **4 pt** of motion
    (`dragSlop`; ignores long-press jitter). Gestures bound → released once the motion
    crosses the 25 pt threshold in an **unbound** direction.
  - Release = the tap posts a synthetic button-down at the current pointer position,
    synchronously in the callback (`EventDecision.replayPresses`), swallows the motion event
    that triggered it, then passes all later drags and the real button-up through. The app
    misses only the few points of motion spent deciding.
  - Crossing the threshold in a **bound** direction commits to the gesture (sticky): later
    drift never triggers a mid-gesture release. If the release then lands in an unbound
    direction, nothing fires.
- Thresholds (current defaults, `EventProcessor`): gesture distance 25 pt, long-press 0.4 s,
  double-click window 0.25 s.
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
