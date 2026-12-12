# Selune specifications

This directory holds the narrative specifications for the Selune MoonBit Agentic Programming Platform and for SeluneCraft, the browser voxel sandbox that serves as the end-to-end validation target.

## Authority and traceability

- Authoritative requirement statements live in [`requirements.json`](../requirements.json) (DrWatt version 1 manifest, strict EARS syntax).
- Narrative design context and rationale live in:
  - [`selune-platform.md`](selune-platform.md) (`SEL-001` through `SEL-012`)
  - [`selunecraft-e2e.md`](selunecraft-e2e.md) (`SC-001` through `SC-006`)
- Change-level OpenSpec delta specifications for SeluneCraft live in [`../openspec/changes/selunecraft-e2e/`](../openspec/changes/selunecraft-e2e/).
- Formal Lean 4.35.0, Veil 2.0, `moon prove`, and empirical evidence obligations are tracked in [`../spec/SELUNE.mars`](../spec/SELUNE.mars).

## Validation commands

```bash
# DrWatt manifest, anchor link, and strict EARS grammar validation
# drwatt on PATH (software-factory tools/drwatt); SOFTWARE_FACTORY is your checkout of that repo.
SOFTWARE_FACTORY="${SOFTWARE_FACTORY:-$HOME/code/software-factory}"
drwatt version
drwatt --root . validate
drwatt --root . ears --strict
python3 -I "$SOFTWARE_FACTORY/skills/ears/scripts/ears_lint.py" --manifest --drwatt requirements.json

# OpenSpec delta EARS validation (one spec.md at a time; zero requirements is a failure)
for f in openspec/changes/selunecraft-e2e/specs/*/spec.md; do
  python3 -I "$SOFTWARE_FACTORY/skills/ears/scripts/ears_lint.py" --openspec --require-ids --strict "$f"
done

# MARS obligation, pin and source coverage validation (native compiler in libs/mars, mars1 1.1.0)
./bin/selune mars check spec/SELUNE.mars --fresh --format json
./bin/selune mars status spec/SELUNE.mars --json   # read uncovered_sources and stale_sources
./bin/selune mars audit spec/SELUNE.mars           # the only step that grants proof credit
```
