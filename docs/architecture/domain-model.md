# Domain Model

The framework-free core: the entities that describe a user's configuration and the rule
engine that turns input into an action. Shipped in Milestone 3. All types live in
`MouseMasterDomain` and import no UI/platform frameworks (only `Foundation`, for `UUID`).

## Entities

```
Profile ──< Mapping >── Trigger  ─→ fires ─→  Action
   │                      (key)               (value)
   └─ scope: global | app(bundleID)
```

| Type | Shape | Notes |
| ---- | ----- | ----- |
| `Trigger` | `.button(MouseButton, click: ClickKind, modifiers:)` or `.scroll(ScrollDirection, modifiers:)` | `Hashable` — used as the rule-table key |
| `ClickKind` | `.single`, `.double`, `.longPress` | Only `.single` is recognized statelessly in M3 |
| `Action` | keystroke / launch app / open URL / run shortcut / system action / remap-to-button / do-nothing | Pure data; executed in M5 |
| `Mapping` | `id` + `Trigger` + `Action` + `isEnabled` | `UUID` identity |
| `Profile` | `id` + `name` + `scope` + `isEnabled` + `[Mapping]` | Scope resolution is M7 |

Every entity is `Codable`, so the whole configuration persists (Milestone 4).
`ModifierKeys` encodes as a bare integer; `MouseButton` and the enums encode by case.

## Matching

### Compilation — `CompiledRuleSet`

A profile's mappings are compiled into a `[Trigger: Action]` table — the "compiled rule
snapshot" from the [event pipeline](event-pipeline.md) design. Matching is then an **O(1)
hash lookup** with no allocation, cheap enough for the event-tap hot path in M5.

- Disabled mappings are excluded.
- Duplicate triggers resolve **last-wins**; the overridden triggers are reported in
  `conflicts` for the UI to warn about.

### Lookup — `RuleEngine`

`RuleEngine` wraps a `CompiledRuleSet` and offers two entry points:

- `action(for trigger:)` — direct lookup of an already-recognized trigger.
- `action(for event:)` — **stateless recognition**: derive the immediate trigger a single
  `MouseEvent` implies, then look it up.

Key rules:

- **Exact modifier semantics.** A `⌘`-click trigger does **not** fire on a `⌘⇧`-click. The
  trigger's modifier set must equal the event's exactly. (Only `⌘⌥⌃⇧` participate; `fn` /
  caps-lock are never captured, so they never affect matching.)
- **Fire on press.** `buttonDown` becomes a `.single` trigger; `buttonUp` yields nothing.
- **Scroll direction** is derived from deltas: the dominant axis wins, ties go vertical, a
  zero delta yields nothing. Sign convention: `+Y` up, `+X` right.

### What's deferred

Temporal recognition — `.double`, `.longPress`, and directional gestures — needs state kept
across events (timing, motion accumulation) and arrives with the stateful recognizer in
Milestone 5. The model already represents these kinds, and `action(for trigger:)` will match
them once the recognizer produces them; only the stateless `action(for event:)` path is
limited to `.single` and scroll today.

## Testing

The rule engine is verified entirely in-process (no permissions, no OS): compilation
(enabled/disabled, last-wins, conflicts), matching (exact modifiers, fire-on-press, scroll
derivation), and `Codable` round-trips for every entity. See
`Tests/MouseMasterDomainTests/`.
