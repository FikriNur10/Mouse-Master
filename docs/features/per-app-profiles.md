# Feature: Per-App Profiles

**Status:** In progress — core resolution shipped (`Configuration.activeMappings(forApp:)`
+ `FrontmostAppProviding`, resolved in `RemappingCoordinator.sync()`); isolated mode pending.
**Depends on:** [Button Remapping](button-remapping.md),
[Configuration Import/Export](configuration-import-export.md)

## Summary

Scope mappings to the frontmost application. A **Global** profile provides defaults; per-app
profiles override or extend them when a specific app is active. "Side button → back" in the
browser, "side button → previous track" in the music app.

## User value

The right action for a button depends on context. Without per-app scoping, users are forced
into one-size-fits-all mappings and lose most of the value of remapping.

## Behavior

- Profiles are keyed by application **bundle identifier**.
- **Resolution order:** the active-app profile is layered over Global, with the app profile
  winning on any shared trigger (it is the more specific scope). Non-conflicting Global rules
  still apply. Implemented by pre-filtering shadowed Global triggers so an intentional override
  is not reported as a conflict.
- The **frontmost app** is read via `NSWorkspace` on the coordinator's 1-second reconciliation
  poll (not activation notifications), and the compiled rule snapshot is swapped when it
  changes. The swap is off the hot path (≤1s latency on app switch; events are never lagged).
- Profiles can be individually enabled/disabled (a disabled app profile falls back to Global).
- *Pending:* a per-app profile opting to **not** fall through to Global (isolated mode).

## Acceptance criteria

- [x] A trigger bound in an app's profile fires only when that app is frontmost.
- [x] With no app-specific match, the Global profile's mapping applies.
- [x] Switching frontmost apps swaps the active rule set without dropping or lagging events.
- [x] Disabling a profile removes its mappings from resolution immediately.
- [ ] Isolated-mode profiles suppress Global fall-through.

## Open questions

- Match apps by bundle ID only, or also support path/wildcard for apps without a stable
  bundle ID? (Leaning bundle ID for v1.)
- Handle per-window or per-URL scope later? (Out of scope for v1.)
