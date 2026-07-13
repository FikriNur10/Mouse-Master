# Configuration

How Mouse Master persists its configuration and moves it between machines. Shipped in
Milestone 4.

Feature spec: [`../features/configuration-import-export.md`](../features/configuration-import-export.md).

## Location & format

The entire configuration is one file:

```
~/Library/Application Support/MouseMaster/config.json
```

It is the `Configuration` aggregate encoded as **pretty-printed, sorted-key JSON** — chosen so
the file is human-readable and diff-friendly (reviewable, version-controllable). Writes are
**atomic**: a crash mid-save can never leave a truncated file.

```json
{
  "schemaVersion" : 1,
  "profiles" : [
    {
      "id" : "…UUID…",
      "name" : "Default",
      "scope" : { "global" : {} },
      "isEnabled" : true,
      "mappings" : []
    }
  ]
}
```

`ModifierKeys` values encode as a bare integer bitmask; enums encode by case.

## Schema versioning

`Configuration.currentSchemaVersion` is `1`. On load, `validated()` **rejects a newer**
schema (`ConfigurationError.unsupportedSchemaVersion`) rather than importing a shape it can't
fully understand. Older schemas are accepted; migration hooks land in `validated()` when a v2
arrives.

## First run

`load()` returns `Configuration.makeDefault()` — one empty global profile — when no file
exists yet, so callers never special-case an empty install.

## Import / export

| Operation | Behavior |
| --------- | -------- |
| **Export** | Writes the current configuration to a chosen `.json` file. |
| **Import → Merge** | Reads a file and merges by profile `id`; imported profiles win on a collision (`MergeStrategy.takeImported`). Non-colliding profiles are appended. |
| **Import → Replace** | Adopts the imported configuration wholesale. |

Both import modes validate the schema and then **save**, so an import survives relaunch.
`Configuration.collidingProfileIDs(with:)` exposes collisions up front for a future preview UI.

## Layering

| Layer | Type | Role |
| ----- | ---- | ---- |
| Domain | `Configuration`, `MergeStrategy`, `ConfigurationError` | Aggregate + merge/validate logic (pure, tested) |
| Domain | `ProfileRepository` | Port: `load` / `save` / `export` / `importConfiguration` |
| Data | `JSONFileProfileRepository` | JSON file adapter: atomic write, schema-validated load, `standard()` location |
| UI | `ConfigurationStore` | `@Observable` state; loads at launch, saves on change, drives import/export |

The repository is the single authority on file format — the UI's export/import panels route
through it rather than encoding JSON themselves.

## Testing

`ProfileRepository` is verified against throwaway temp directories, including the core
guarantee that **a saved config survives a reload** (a fresh repository instance reading the
same file). Merge/replace, schema rejection, and export→import round-trips are covered in the
domain and data test suites. `ConfigurationStore` is tested against a mock repository.
