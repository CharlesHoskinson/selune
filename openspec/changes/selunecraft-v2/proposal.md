# Change: SeluneCraft v2 Survival, Crafting, Mobs, Persistence, Audio and Verified Kernel

## Why

SeluneCraft v1 (`SC-001` to `SC-006`) is a creative sandbox: the player flies, takes no damage, breaks every block on one click, and has a fixed hotbar of 9 block types. It has no inventory, crafting, mobs, sky light, save file or mixed audio. v2 turns it into a survival game and uses the build of v2 as an end-to-end test of every Selune framework library. The survival arithmetic is a small pure-integer kernel, so it can carry `moon prove` contracts and a Quint model can check the same invariants.

## What Changes

- **Survival and crafting (`src/survival`, `src/survival/kernel`)**: Survival and Creative modes, health and hunger in `0..20`, 10-bubble oxygen, fall damage beyond 3 blocks, death drops and respawn at the Moonstone Shrine, a 36-slot inventory (9 hotbar, 27 backpack, stacks of 64, tools of 1), the 27-slot Moonstone Chest, 2x2 and 3x3 crafting with at least 24 recipes and 4 tool tiers, the Silverfire Furnace (10 s per item), and hold-to-break mining with 4 crack stages and tool durability.
- **World and mobs (`src/world`, `src/mesher`, `src/physics`, new `src/entities`)**: 3 seeded biomes, caves with at least 2 surface mouths, 4 ore bands, flowing water up to 7 blocks, gravity sand, torches, doors and the 3 functional blocks (block table grows from 13 to 32 IDs), 4 mobs in an entity table of 64 mobs and 256 item entities, melee combat, a 20-minute day with 8 lunar phases, and a sky light channel. The packed vertex stride grows from the current 10 floats to 11 floats (`sky_light`).
- **Persistence and audio (`src/web`, `web/`)**: the `selunecraft-save/2` JSON delta in localStorage and as an exported file, autosave, seed presets, pause and settings menus, and a Web Audio mixer with music, ambience and effects buses for the 23 cues of `games/selunecraft/audio-cue-sheet.json`.
- **Bridge (`src/web`)**: new `mc_*` exports for inventory, crafting, furnace, chest, mining progress, entities, sky state, save and load, and binary mesh transfer as `Float32Array`.
- **Verification**: the Quint model `games/selunecraft/spec/survival_crafting.qnt` with 2 mutants, the MARS 1.0 ledger `games/selunecraft/obligations.mars`, and the held-out suite `games/selunecraft/held_out_tests/` guarded by `libs/policy`.

## Impact

- Affected specs: `specs/survival-crafting/spec.md`, `specs/world-mobs/spec.md`, `specs/audio-persistence/spec.md`, `specs/formal-selune/spec.md`.
- Traceability (each OpenSpec requirement matches one DrWatt requirement in `requirements.json` and `specifications/selunecraft-v2.md`):

| SC2 ID | Title | OpenSpec spec | Held-out suite |
| --- | --- | --- | --- |
| SC2-001 | Survival and Creative game modes | survival-crafting | `held_out_tests/survival` |
| SC2-002 | Bounded health and hunger | survival-crafting | `held_out_tests/survival` |
| SC2-003 | Oxygen and fall damage | survival-crafting | `held_out_tests/survival` |
| SC2-004 | Death and respawn at the Moonstone Shrine | survival-crafting | `held_out_tests/survival` |
| SC2-005 | Backpack and hotbar inventory | survival-crafting | `held_out_tests/inventory` |
| SC2-006 | Moonstone Chest storage | survival-crafting | `held_out_tests/inventory` |
| SC2-007 | Hand and table crafting | survival-crafting | `held_out_tests/crafting` |
| SC2-008 | Silverfire Furnace smelting | survival-crafting | `held_out_tests/crafting` |
| SC2-009 | Hold-to-break mining | survival-crafting | `held_out_tests/mining` |
| SC2-010 | Biomes, caves and ore veins | world-mobs | `held_out_tests/worldgen` |
| SC2-011 | Flowing water, gravity sand, functional blocks | world-mobs | `held_out_tests/worldgen` |
| SC2-012 | Mobs and melee combat | world-mobs | `held_out_tests/entities` |
| SC2-013 | Day and night cycle, lunar phases, light | world-mobs | `held_out_tests/sky` |
| SC2-014 | Save, load and settings | audio-persistence | `held_out_tests/persistence` |
| SC2-015 | Audio cue sheet and mixer | audio-persistence | `tools/validate_cue_sheet.py`, `web/smoke_test.py` |
| SC2-016 | Verified kernel and framework coverage | formal-selune (3 requirements, all tagged SC2-016) | Quint, MARS, `moon prove` gates |

- Formal artifacts: `games/selunecraft/spec/survival_crafting.qnt` (Level 1 Quint simulation, witness `wit_crafted_and_smelted`), `games/selunecraft/spec/mutants/unclamped_damage.qnt` and `duplicating_chest.qnt`, the compiled IR `games/selunecraft/spec/survival_crafting.ir.json` (Level 2 input, open in v2.0), and `games/selunecraft/obligations.mars` (Level 3 `moon prove` obligations at status open).
- v1 requirements `SC-001` to `SC-006` stay in force. v3 (multiplayer, Nether and End, Redstone, chunk streaming) has no requirement in this change.
