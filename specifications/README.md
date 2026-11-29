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
/home/hoskinson/software-factory/tools/drwatt/drwatt --root . validate
/home/hoskinson/software-factory/tools/drwatt/drwatt --root . ears --strict
python3 -I /home/hoskinson/software-factory/skills/ears/scripts/ears_lint.py --drwatt requirements.json

# OpenSpec delta EARS validation
python3 -I /home/hoskinson/software-factory/skills/ears/scripts/ears_lint.py --openspec --strict \
  openspec/changes/selunecraft-e2e/specs/*/spec.md

# MARS obligation & source coverage validation
python3 -I /home/hoskinson/wt/mars-v0.4/interleaving/mars/marsc.py check spec/SELUNE.mars
python3 -I /home/hoskinson/wt/mars-v0.4/interleaving/mars/marsc.py coverage --docs specifications spec/SELUNE.mars
```
