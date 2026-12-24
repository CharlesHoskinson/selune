# Selune specifications

This directory holds the narrative specifications for the Selune MoonBit 1.0 RC3 Agentic Programming Platform (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`) and for SeluneCraft, the browser voxel sandbox that serves as the end-to-end validation target.

## Authority and traceability

- Authoritative requirement statements live in [`requirements.json`](../requirements.json) (DrWatt `0.3.0` version 1 manifest, strict EARS syntax, `333` requirements at `28fdeb4c`).
- Narrative design context and rationale live in:
  - [`selune-platform.md`](selune-platform.md) (`SEL-001` through `SEL-012`; bound by `spec/SELUNE.mars`)
  - [`selunecraft-e2e.md`](selunecraft-e2e.md) (`SC-001` through `SC-006`; bound by `spec/SELUNE.mars`)
  - [`selunecraft-v2.md`](selunecraft-v2.md) (`SC2-001` through `SC2-016`)
- Change-level OpenSpec delta specifications live under [`../openspec/changes/`](../openspec/changes/), including [`../openspec/changes/selunecraft-e2e/`](../openspec/changes/selunecraft-e2e/) and [`../openspec/changes/selunecraft-v2/`](../openspec/changes/selunecraft-v2/).
- Formal Lean 4.36.0, Veil 2.0, Quint 0.35.0, `moon prove` (`moonc-prove 1.0.0-rc3+59b6157b9`), and empirical evidence obligations are tracked in [`../spec/SELUNE.mars`](../spec/SELUNE.mars) (`mars 1.0`), [`../spec/SILVERFIRE.mars`](../spec/SILVERFIRE.mars) (`mars 1.1`), and `32` additional per-module `.mars` ledgers (`34` tracked `.mars` files repo-wide: `21` `mars 1.0` and `13` `mars 1.1` at `28fdeb4c`).

Do not edit `selune-platform.md` or `selunecraft-e2e.md` without re-pinning and re-checking [`../spec/SELUNE.mars`](../spec/SELUNE.mars) via `mars1 1.1.0`.

## Validation commands

```bash
# DrWatt 0.3.0 manifest, anchor link, and strict EARS grammar validation.
# drwatt on PATH (from the external software-factory repo, tools/drwatt);
# SOFTWARE_FACTORY points to an external software-factory checkout (outside Selune's runtime).
SOFTWARE_FACTORY="${SOFTWARE_FACTORY:-$HOME/code/software-factory}"
drwatt version
drwatt --root . validate
drwatt --root . ears --strict
python3 -I "$SOFTWARE_FACTORY/skills/ears/scripts/ears_lint.py" --manifest --drwatt requirements.json

# OpenSpec delta EARS validation (one spec.md at a time; zero requirements is a failure)
for f in openspec/changes/selunecraft-e2e/specs/*/spec.md; do
  python3 -I "$SOFTWARE_FACTORY/skills/ears/scripts/ears_lint.py" --openspec --require-ids --strict "$f"
done

# MARS obligation, pin and source coverage validation (native MoonBit compiler in libs/mars, mars1 1.1.0)
./bin/selune mars --version
./bin/selune mars check spec/SELUNE.mars --fresh --format json
./bin/selune mars status spec/SELUNE.mars --json   # read uncovered_sources and stale_sources
./bin/selune mars audit spec/SELUNE.mars           # the only step that grants proof credit
```
