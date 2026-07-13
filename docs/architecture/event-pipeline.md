# Event Pipeline

How mouse input flows from the OS into Mouse Master. This documents the implementation shipped
in Milestone 2 and notes how it evolves for remapping (Milestone 5).

Overview design rationale lives in the main [`../README.md`](../README.md#the-event-pipeline-hot-path);
this file is the concrete, code-level view.

## Where it lives

| Piece | Type | Location |
| ----- | ---- | -------- |
| `MouseEvent`, `MouseEvent.Kind`, `ModifierKeys` | Domain value types | `MouseMasterDomain` |
| `EventSource` | Domain port | `MouseMasterDomain` |
| `CGEventTapSource` | Platform adapter (the tap) | `MouseMasterEngine` |
| `translate(_:ofType:)`, `ModifierKeys(cgFlags:)` | CoreGraphics → domain boundary | `MouseMasterEngine` |
| `LiveEventsViewModel` / `LiveEventsView` | Debug consumer | `MouseMasterUI` |

## Flow

```
CGEventTap (session, head-insert, ACTIVE / .defaultTap — needs Accessibility)
   │  C callback on the tap thread — captures nothing, reads TapContext via Unmanaged refcon
   ▼
translate(CGEvent) ──► MouseEvent?          (nil for unmodeled types → passed through)
   ├─► broadcast → one AsyncStream (256) per subscriber → LiveEventsViewModel + trigger recorder
   │
   ▼
EventProcessor.decide(event, ruleSnapshot, isEnabled) ──► EventDecision(action?, consume)
   │      rule snapshot swapped atomically under lock; processor state is tap-thread-only
   ├─ action? ──► Task ──► ActionDispatcher actor   (off-thread: keystroke / launch / system / …)
   ▼
return consume ? nil : passUnretained(event)        (nil swallows the original event)
```

## Key decisions

### Listen-only in M2, active in M5 (now active)
M2 created the tap with `.listenOnly` (Input Monitoring only) so observation could never break
the user's mouse. **Milestone 5 upgraded it to `.defaultTap`** — an active tap (needs
**Accessibility**) that can consume and remap. The callback still yields every translated event
to the debug stream, then asks `EventProcessor` for a decision and either swallows the event
(returns `nil`) or passes it through unchanged.

### Consume decision & dangling-up handling
`EventProcessor` (pure, in Domain, unit-tested) decides per event: a matched button *press*
dispatches its action and consumes the event; the matching button *up* is consumed too (no
dangling half-press reaches apps); unmatched events and everything-while-disabled pass through.
M5 is "replace" semantics — a match always consumes. The compiled rules are read as an
**atomic snapshot** swapped under a lock, so the hot path never blocks the editor; the
processor's own state (which downs it consumed) is touched only on the tap thread.

### Actions run off the hot path
A matched `Action` is enqueued to the `ActionDispatcher` **actor** via `Task { await … }` and
the callback returns immediately — nothing heavy (launching apps, posting keystrokes) runs on
the tap thread. Event synthesis uses thread-safe CoreGraphics; AppKit-backed actions hop to the
main actor.

### Dedicated run-loop thread
The tap runs on its own `userInteractive` `Thread` with a private `CFRunLoop`, not the main
thread. If the tap callback shared the main run loop, UI work could stall event delivery and
trip the tap's watchdog timeout. `start()` spins up the thread; `stop()` calls `CFRunLoopStop`
on the stored run-loop reference (safe cross-thread) and the thread tears the tap down and
exits.

### The C callback and Swift 6 concurrency
`CGEventTapCallBack` is a `@convention(c)` function pointer, so the callback is a top-level
function that **captures nothing**; its context arrives as an opaque `refcon` and is
reconstructed with `Unmanaged<TapContext>`. `TapContext` is `@unchecked Sendable`: it holds the
`Sendable` stream continuation and a lock-guarded reference to the tap (used only by the
re-enable path). `CGEventTapSource` is likewise `@unchecked Sendable`, its lifecycle state
guarded by an `NSLock`.

### Auto re-enable
macOS disables a tap that is too slow (`tapDisabledByTimeout`) or on certain user input
(`tapDisabledByUserInput`). The callback detects these types and calls
`CGEvent.tapEnable(enable: true)` to re-arm, so the app recovers transparently instead of going
silently dead.

### Bounded buffer
Each subscriber stream uses `.bufferingNewest(256)`: under a burst of high-frequency scroll
events with a lagging consumer, the oldest events are dropped rather than letting the buffer
grow without bound.

### Observation broadcast & trigger recording (M6)
`events()` vends an **independent** `AsyncStream` per call — the tap keeps a lock-guarded map of
continuations and yields each observed event to all of them. This lets the debug log and the
**trigger recorder** observe the same input at once. When the recorder is capturing, the
`RemappingCoordinator` sets `isRecording`, which forces the tap into pass-through
(`setEnabled(isEnabled && !isRecording)`), so pressing an already-mapped button records it
instead of firing its action. The recorder reuses `RuleEngine.immediateTrigger(for:)` to turn
the first captured event into a `Trigger`.

### Translation boundary
`translate(_:ofType:)` is the single place raw CoreGraphics button numbers and `CGEventFlags`
become semantic `MouseButton` / `ModifierKeys`. It returns `nil` for types the app does not
model (e.g. plain moves), which the tap passes straight through. It is `internal` so it is unit
tested directly against constructed `CGEvent`s — the tap itself needs live input and is verified
by running the app.

## Lifecycle (M5)

The tap now runs **app-wide**, owned by `RemappingCoordinator` rather than a debug view. The
coordinator reconciles state on a 1-second poll: it starts the tap when permissions are ready
(and retries if a start failed), stops it when they are revoked, pushes the current rules from
the active global profile, and applies the menu-bar **Enable** kill switch. The poll is a
deliberate choice — a windowless menu-bar agent has no root view for reactive wiring, and the
poll robustly picks up out-of-process permission grants and config imports at imperceptible
latency.

The `RemappingEngine` port exposes `start`/`stop`/`updateRules`/`setEnabled`; the same
`CGEventTapSource` also conforms to `EventSource` for the debug stream, so one tap instance
serves both control and observation.
