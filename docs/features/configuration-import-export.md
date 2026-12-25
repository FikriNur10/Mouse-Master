# Feature: Configuration Import/Export

**Status:** In progress — M4 (persistence + import/export + merge review shipped)
**Depends on:** persistence layer (M4)
**Design doc:** [`../configuration/README.md`](../configuration/README.md)

## Summary

Export the full configuration — all profiles and their mappings — to a single portable file,
and import it back. Enables backup, migration between Macs, and sharing setups with others.

## User value

Users invest effort building their mappings. They need to back them up, move them to a new
machine, and share a good setup with a colleague without rebuilding it by hand.

## Behavior

- **Export** writes all profiles + mappings to one human-readable, **versioned** JSON file.
- **Import** offers two modes:
  - **Replace** — the imported config becomes the entire configuration.
  - **Merge** — imported profiles are added; collisions are resolved by an explicit,
    previewed rule (keep-mine / take-theirs), never silently.
    - Two steps: `ConfigurationStore.prepareMerge(from:)` reads the file and computes an
      `ImportPreview` (Domain) without changing anything; `merge(_:strategy:)` applies it
      against the *current* configuration, so edits made while the sheet is open survive.
    - A **Review Import** sheet appears only when there is something to decide or warn about
      (`ImportPreview.needsReview`); a clean merge of new profiles applies directly.
    - **Conflicts** (same profile id on both sides) get a *Keep mine* (default — the
      non-destructive choice) / *Use imported* choice, applied to all conflicts at once.
    - **Duplicate scopes**: merge matches by id, so an imported profile with a new id for a
      scope that already has one (Global, or the same app) is appended next to it — the usual
      outcome when importing an export from another Mac, whose profiles have different ids.
      The sheet warns about these; only the first enabled profile per scope applies.
      *Open question:* whether merge should match by scope as well as id.
- The file carries a **schema version**; import validates it and refuses or migrates
  incompatible versions rather than corrupting state.
- Export is the same on-disk format the app persists to (see
  [tech stack](../README.md#technology-stack)) — leaning Codable/JSON precisely because it is
  git-diffable and portable.

## Acceptance criteria

- [ ] Export produces a single file containing every profile and mapping.
- [ ] Importing an exported file reproduces the exact configuration (round-trip fidelity).
- [x] Replace mode fully overwrites; Merge mode surfaces collisions for user resolution.
- [ ] Importing a file with an unknown/newer schema version is rejected with a clear message,
      not a partial/corrupt import.
- [ ] The export file is human-readable and diff-friendly.

## Open questions

- Encrypt/obfuscate exports (they may embed script actions)? (Leaning no for v1; plain,
  reviewable JSON.)
- Provide a small library of shareable preset configs out of the box?
