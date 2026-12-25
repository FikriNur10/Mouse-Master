# Mouse Master

A lightweight, native macOS app for **mouse customization** — a focused alternative to
BetterTouchTool that does one thing well: remap and extend what your mouse can do.

> **Status:** Pre-implementation. Architecture and roadmap are locked; code begins at
> Milestone 0. This document is the single source of truth for *what* we're building and
> *why*. It will grow into a `docs/` tree (see [Documentation map](#documentation-map)) as
> milestones land.

> **Names used in this doc:** product name is **Mouse Master**; the Xcode project and app
> target are **`mouse-master`**; Swift package modules use the **`MouseMaster`** prefix
> (module names cannot contain hyphens).

---

## Table of contents

- [What Mouse Master is](#what-mouse-master-is)
- [Product principles](#product-principles)
- [Locked decisions](#locked-decisions)
- [Technology stack](#technology-stack)
- [Architecture](#architecture)
  - [Layering](#layering-clean-architecture--mvvm)
  - [Module structure](#module-structure)
  - [The event pipeline](#the-event-pipeline-hot-path)
- [macOS permissions & entitlements](#macos-permissions--entitlements)
- [Development roadmap](#development-roadmap)
- [Documentation map](#documentation-map)

---

## What Mouse Master is

Mouse Master intercepts global mouse input and lets the user bind **triggers** (extra
buttons, clicks, scroll gestures, modifier combinations) to **actions** (send a keystroke,
launch an app, run a shortcut, invoke a system action) — optionally scoped **per
application**.

It runs as an always-on **menu-bar agent**. There is no Dock icon; a settings window opens
on demand.

**In scope:** mouse button remapping, scroll/gesture triggers, per-app profiles, action
library, import/export of configuration.

**Explicitly out of scope:** trackpad gestures, keyboard-only remapping, window management,
touch bar — the deliberate narrowness is the point.

## Product principles

- **Native-first.** Apple frameworks over third-party libraries. The core has *zero*
  external dependencies.
- **Performance is a feature.** The event-interception path is on the critical path of every
  mouse movement the OS delivers. It must be lock-free and allocation-free.
- **Testable core.** The domain logic (rule matching) is pure Swift with no UI or platform
  framework imports (only Foundation value types such as `UUID`), so it is fully unit-testable
  without permissions, UI, or a running Mac session.
- **Open-source ready.** Readable, documented, modular. Assume strangers will read this code.

## Locked decisions

These three decisions gate the project structure, entitlements, and API surface. They are
settled; changing one is a re-architecture, not a tweak.

| Decision            | Choice                          | Consequence                                                                 |
| ------------------- | ------------------------------- | --------------------------------------------------------------------------- |
| **Distribution**    | Developer ID + notarized        | No App Sandbox, Hardened Runtime on, full `CGEventTap` access. The only model that supports global mouse interception. |
| **Min deployment**  | macOS 14 Sonoma                 | Free to use `MenuBarExtra`, `@Observable`, `SMAppService`, SwiftData — no back-compatibility shims. |
| **App presence**    | Menu-bar agent (`LSUIElement`)  | No Dock icon; the `MenuBarExtra` *is* the app. Engine lifecycle is independent of any open window. |

> **Why not the Mac App Store?** An *active* event tap (one that can modify or consume
> events) requires the Accessibility grant and cannot run inside the App Store sandbox. This
> is why comparable tools (BetterTouchTool, Karabiner-Elements) ship as notarized direct
> downloads. Choosing the App Store would gut the core feature set.

## Technology stack

| Concern              | Choice                                                        |
| -------------------- | ------------------------------------------------------------- |
| Language             | Swift 6 (strict concurrency enabled across all modules)       |
| UI                   | SwiftUI (`MenuBarExtra`, settings window)                     |
| Architecture pattern | Clean Architecture + MVVM (MVVM only in the presentation layer) |
| Event interception   | CoreGraphics `CGEventTap` (Quartz Event Services)             |
| App/context awareness | AppKit `NSWorkspace`                                          |
| Launch at login      | ServiceManagement `SMAppService`                              |
| Persistence          | **Deferred to Milestone 4** — leaning Codable/JSON over SwiftData (git-diffable, portable, no store migrations) |
| Concurrency          | Swift Concurrency (`actor`, `@MainActor`, `Sendable`)         |
| Dependencies         | None in the core. `Sparkle` (auto-update) is a *deferred, optional* candidate. |

## Architecture

### Layering (Clean Architecture + MVVM)

Dependencies point **inward only** (the Dependency Rule). The performance-critical event
path and the UI never reference each other directly — they meet at the domain.

```
┌─────────────────────────────────────────────────────────┐
│  Presentation  (SwiftUI + MVVM)                          │
│  MenuBarExtra, Settings window, ViewModels (@MainActor)  │
└───────────────┬─────────────────────────────────────────┘
                │ depends on ↓ (protocols only)
┌───────────────▼─────────────────────────────────────────┐
│  Domain  (pure Swift, no platform frameworks)            │
│  Entities: Trigger, Action, Mapping, Profile             │
│  UseCases: MatchEvent, ResolveActiveProfile, EditMapping │
│  Ports (protocols): MappingRepository, EventSource,      │
│                     ActionDispatcher, PermissionService  │
└───────────────▲───────────────────────▲─────────────────┘
                │ implements            │ implements
┌───────────────┴──────────┐  ┌─────────┴──────────────────┐
│ Infrastructure/Platform  │  │ Data                       │
│ CGEventTap engine,       │  │ Codable/SwiftData store,   │
│ NSWorkspace app monitor, │  │ Profile persistence,       │
│ Action executors,        │  │ Import/export              │
│ AX/Input-Monitoring perms│  │                            │
└──────────────────────────┘  └────────────────────────────┘
                ▲
      Composition Root (App target) wires concrete → protocols
```

**Why this split**

- **Framework-free domain** → the rule-matching logic (most likely home for subtle bugs) is
  unit-testable with no macOS APIs, permissions, or UI.
- **Ports & Adapters** (SOLID's Dependency-Inversion + Interface-Segregation) → the event tap
  is just one `EventSource` implementation. Tests inject a fake `EventSource` that replays
  recorded events, and a fake `ActionDispatcher` that asserts "would launch X" without
  launching anything.
- **MVVM confined to presentation** → ViewModels are `@MainActor` and depend on domain
  use-cases; they never touch `CGEvent`.

### Module structure

Modularized as **one** local Swift Package (`MouseMasterKit`) with a library target per layer,
plus a thin app target on top. One package (rather than four separate ones) keeps the Xcode
integration minimal while still enforcing the dependency rule at **compile time** — a target
can only `import` a module it declares as a dependency, so `MouseMasterDomain`, which declares
none, literally cannot import the UI, Engine, or Data layers.

```
mouse-master/                        # repo root
├── mouse-master.xcworkspace         # OPEN THIS — project + package as roots (needed for Cmd-U)
├── mouse-master.xcodeproj           # app target; shared scheme in xcshareddata/xcschemes/
├── mouse-master/                    # App target sources (auto-synchronized file group)
│   ├── MouseMasterApp.swift         # @main — MenuBarExtra + Settings scenes
│   ├── CompositionRoot.swift        # dependency-injection wiring (grows per milestone)
│   └── Assets.xcassets
│                                    # no Info.plist / .entitlements files: LSUIElement and
│                                    # sandbox-off are set as build settings (generated plist)
├── Packages/
│   └── MouseMasterKit/              # one SPM package, four library targets
│       ├── Package.swift            # declares the modules and their dependency graph
│       ├── Sources/
│       │   ├── MouseMasterDomain/   # entities, use-cases, ports — no UI/platform frameworks
│       │   ├── MouseMasterData/     # repositories, persistence          → depends on Domain
│       │   ├── MouseMasterEngine/   # CGEventTap, app monitor, executors → depends on Domain
│       │   └── MouseMasterUI/       # SwiftUI views + view models         → depends on Domain
│       └── Tests/                   # one test target per library target
│           ├── MouseMasterDomainTests/
│           ├── MouseMasterDataTests/
│           ├── MouseMasterEngineTests/
│           └── MouseMasterUITests/
└── docs/
```

Dependency graph: `app → { MouseMasterUI, MouseMasterEngine, MouseMasterData } →
MouseMasterDomain`. No module depends sideways on another peer.

#### Running tests

- **Xcode:** open `mouse-master.xcworkspace` (not the `.xcodeproj`) and press Cmd-U. The
  `mouse-master` scheme lists all four package test targets with coverage on. Opened via the
  bare `.xcodeproj`, the package is only a dependency, so Xcode exposes none of its test
  bundles ("There are no test bundles available to test").
- **Terminal:** `cd Packages/MouseMasterKit && swift test`. If `xcode-select -p` points at
  the Command Line Tools, the UI target fails to build (the CLT toolchain lacks the SwiftUI
  macro plugins) — prefix with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

### The event pipeline (hot path)

This is the highest-risk part of the system and deserves explicit design.

`CGEventTap`'s callback runs **synchronously inside the OS event-delivery path**, on a
dedicated run-loop thread. If the callback is slow, macOS *disables the tap*
(`kCGEventTapDisabledByTimeout`). Therefore the callback must be lean and lock-free.

**Design — compiled rule snapshot + atomic swap:**

1. User configuration (mappings) is compiled into an **immutable, `Sendable` lookup table**
   keyed by `(button, modifierFlags, appBundleID)` for O(1) matching.
2. The tap thread reads the *current snapshot* through an atomic reference. **No allocation,
   no async, no contended locks on the hot path.**
3. Editing a mapping builds a *new* snapshot off-thread and atomically publishes it. The tap
   thread never blocks on the editor.
4. The callback decides in microseconds: **pass / modify / consume**. Anything heavy
   (launching an app, running a script) is handed to an **`ActionDispatcher` actor** off the
   tap thread; the callback returns immediately.

**Swift 6 concurrency note:** the tap callback is a `@convention(c)` C function pointer and
*cannot* be actor-isolated. Context is passed as a raw `refcon` pointer reconstructed via
`Unmanaged`. Because the callback only ever reads immutable `Sendable` snapshot data (all
mutation happens by swapping the whole snapshot), this satisfies strict concurrency without
`@unchecked Sendable` escape hatches.

**Robustness:** the engine auto-re-enables the tap on `kCGEventTapDisabledByTimeout` /
`ByUserInput` — the tap *will* be disabled occasionally, and a production tool recovers
transparently.

## macOS permissions & entitlements

| Permission                              | Needed for                                                        | When                          |
| --------------------------------------- | ----------------------------------------------------------------- | ----------------------------- |
| **Accessibility** (`AXIsProcessTrusted`) | An active tap that **modifies/consumes** events — the core grant | Required, day one             |
| **Input Monitoring**                    | Listening to HID-level mouse/keyboard input (macOS 10.15+)        | Required for capturing input  |
| **Automation** (Apple Events)           | *Only if* an action runs AppleScript or controls another app     | Conditional (later milestone) |

**Entitlements / Info.plist:**

- **App Sandbox off** (`com.apple.security.app-sandbox = false`) — mandatory for the tap.
- **Hardened Runtime on** — required for notarization.
- `NSAppleEventsUsageDescription` — added only when script/automation actions ship.
- Distribution: **Developer ID + notarization** (not App Store).

A dedicated `PermissionService` port drives an onboarding flow — detect grant → deep-link to
the correct System Settings pane → poll until granted — so the app never silently fails when
a permission is missing.

## Development roadmap

Each milestone ships **complete, compilable code with tests**, then stops for review before
the next begins.

| #      | Milestone         | Scope                                                                    | "Done" =                                                          |
| ------ | ----------------- | ------------------------------------------------------------------------ | ----------------------------------------------------------------- |
| **M0** | Scaffolding       | SPM packages, targets, entitlements, `Info.plist`, menu-bar app launches | Menu-bar icon appears; empty settings window opens; `swift test` passes in Domain |
| **M1** | Permissions       | `PermissionService` port + Accessibility/Input-Monitoring detection + onboarding UI | App detects grants, deep-links to Settings, polls  |
| **M2** | Event engine      | `CGEventTap` wrapper, receive + **log** mouse events (no actions), auto-re-enable | Live event stream visible in a debug view          |
| **M3** | Domain core       | `Trigger`/`Action`/`Mapping`/`Profile` + rule compiler + matcher (pure)  | Matcher passes happy + edge-case tests, no macOS deps             |
| **M4** | Persistence       | Repository + store, load/save profiles, import/export                    | Config survives relaunch                                          |
| **M5** | Actions           | Remap→keystroke, launch app, run shortcut, system actions via dispatcher | Real button remap works end-to-end                                |
| **M6** | Settings UI       | MVVM: list/add/edit mappings, trigger recorder                           | Create a mapping in the UI; it takes effect live                  |
| **M7** | Per-app profiles  | Frontmost-app detection, profile scoping                                 | Different mappings per active app                                 |
| **M8** | Polish            | Launch-at-login (`SMAppService`), menu-bar quick toggles, updates        | Ship-ready                                                        |

M0–M3 build the skeleton and the testable core **before** any risky OS integration goes live,
proving the architecture holds before the hard parts are wired.

## Documentation map

Today this is a single overview file. As milestones land, docs will expand into a topic tree:

| Directory              | Content                                              | Introduced |
| ---------------------- | ---------------------------------------------------- | ---------- |
| `docs/README.md`       | This overview — the entry point                      | Now        |
| `docs/features/`       | Per-feature specs and acceptance criteria            | Now        |
| `docs/architecture/`   | Detailed design: event pipeline, DI, module contracts | M0–M3      |
| `docs/permissions/`    | Permission flows, entitlements, onboarding           | M1         |
| `docs/configuration/`  | Config schema, import/export format                  | M4         |
| `docs/development/`    | Local build, test, notarization, contributing        | M0         |

_Update this table whenever a documentation directory is added or removed._
