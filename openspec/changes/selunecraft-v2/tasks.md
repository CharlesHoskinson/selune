# Tasks: SeluneCraft v2 Survival, Crafting, Mobs, Persistence, Audio and Verified Kernel

Each shard runs in its own `libs/cells` worktree cell and owns only the paths listed for it. No two shards own the same path. Paths that start with `specifications/`, `openspec/`, `requirements.json`, `llm-wiki/` or `docs/` are at the repository root. All other paths are relative to `games/selunecraft/`. A shard that needs a change in a path it does not own files a request to the owning shard. Implementation shards never write `held_out_tests/`.

## 1. Shard `spec-lead` (owns `specifications/selunecraft-v2.md`, the SC2 entries of `requirements.json`, `openspec/changes/selunecraft-v2/`, `V2-FEATURE-GAP.md`)
- [x] 1.1 Register `SC2-001`..`SC2-016` as EARS requirements in `requirements.json` and `specifications/selunecraft-v2.md` (SC2-001..SC2-016).
- [x] 1.2 Write the OpenSpec package `openspec/changes/selunecraft-v2/` and pass `ears_lint --openspec --strict` with 0 defects and 0 warnings (SC2-001..SC2-016).
- [ ] 1.3 Write `V2-FEATURE-GAP.md` with the v1 to Minecraft gap matrix and the section 10 framework coverage matrix (SC2-016).

## 2. Shard `formal` (owns `spec/survival_crafting.qnt`, `spec/mutants/`, `spec/survival_crafting.ir.json`, `spec/lean/`, `obligations.mars`)
- [x] 2.1 Write the Quint model `spec/survival_crafting.qnt` with witness `wit_crafted_and_smelted` and the mutants `spec/mutants/unclamped_damage.qnt` and `spec/mutants/duplicating_chest.qnt` (SC2-002, SC2-004..SC2-009, SC2-016).
- [x] 2.2 Write the MARS 1.0 ledger `obligations.mars` with Level 1, Level 2 and Level 3 obligations, Level 3 at status open (SC2-016).
- [ ] 2.3 Compile `spec/survival_crafting.ir.json` and pin its digest in `obligations.mars` (SC2-016).
- [ ] 2.4 Run the Level 1 gate through `libs/mars`: simulation with `inv_all`, witness reachability, `unclamped_damage.qnt` violates `inv_vitals_bounded`, `duplicating_chest.qnt` violates `inv_items_conserved`; record evidence (SC2-016).
- [ ] 2.5 Move each Level 3 obligation from status open only on `proved` evidence from task 3.2 (SC2-016).
- [ ] 2.6 Level 2 Veil 2.0 and Lean 4.35.0 proofs in `spec/lean/` over the IR; stays open for v2.0 release (SC2-016).

## 3. Shard `kernel` (owns `src/survival/kernel/`)
- [ ] 3.1 Implement `clamp_vital`, `apply_damage`, `apply_food`, `merge_stacks`, `split_stack`, `wear_tool`, `furnace_tick` and `transfer` as pure `Int` functions with no imports (SC2-002, SC2-005, SC2-006, SC2-008, SC2-009).
- [ ] 3.2 Add `moon prove` pre- and postconditions, including `0 <= result && result <= 20` for `clamp_vital` and `result.0 + result.1 == a + b && result.0 <= max` for `merge_stacks`; run `moon prove` in `bwrap` and write evidence (SC2-016).

## 4. Shard `survival` (owns `src/survival/moon.pkg` and the top-level files `src/survival/*.mbt`; excludes `src/survival/kernel/`)
- [ ] 4.1 `mode.mbt`: `GameMode`, difficulty and the rule table of SC2-001 (SC2-001).
- [ ] 4.2 `vitals.mbt`: hunger drain every 40 s (doubled when sprinting), regeneration at hunger 18 or more, starvation, oxygen 10 bubbles, fall damage, void and death drop requests, respawn at the Moonstone Shrine (SC2-002, SC2-003, SC2-004).
- [ ] 4.3 `items.mbt` and `inventory.mbt`: `ItemId` table, 36-slot inventory, pickup within 1.5 blocks, `Q` and `Ctrl+Q` drops, click, split and shift-move (SC2-005).
- [ ] 4.4 `containers.mbt`: `Map[BlockPos, Container]` with 27 slots, chest transfers, drop requests on chest break (SC2-006).
- [ ] 4.5 `recipes.mbt` and `crafting.mbt`: at least 24 shaped and shapeless recipes, 4 tool tiers, atomic craft, refusal without a free slot (SC2-007).
- [ ] 4.6 `furnace.mbt`: `Idle -> Burning -> Idle`, fuel table, smelting table, pause behaviour, saved progress (SC2-008).
- [ ] 4.7 `mining.mbt`: `BreakProgress`, 4 crack stages, tier-gated drops, 5 times slower under-tier breaks, durability wear (SC2-009).
- [ ] 4.8 `sky.mbt`: `tod` at 1/24000 per tick, 8 lunar phases, night brightness and hostile spawn multiplier (SC2-013).

## 5. Shard `worldgen` (owns `src/world/noise.mbt`, `src/world/worldgen.mbt`, `src/world/biomes.mbt`, `src/world/caves.mbt`, `src/world/ores.mbt`)
- [ ] 5.1 Move `World::generate` into `worldgen.mbt` and add the 3 biomes from temperature and moisture noise, Moonbirch Poisson-disc spacing, Silverpine snow above `y = 38` (SC2-010).
- [ ] 5.2 Cave worms with at least 2 surface mouths, ore bands for coal, iron, moonsteel and Tears Crystal (SC2-010).

## 6. Shard `world-core` (owns `src/world/moon.pkg`, `src/world/blocks.mbt`, `src/world/world.mbt`, `src/world/light.mbt`, `src/world/fluids.mbt`, `src/world/world_wbtest.mbt`)
- [ ] 6.1 Grow the block table from 13 to 32 IDs and add the per-chunk `meta` byte (SC2-011).
- [ ] 6.2 Move block light into the per-chunk `light` byte, add the 4-bit sky light channel, torches as light sources with light 14, local relight of the touched chunk and its neighbours (SC2-013).
- [ ] 6.3 Scheduled block-update queue with at most 512 updates per tick: water spreading 7 blocks, sand falling events, door toggles (SC2-011).
- [ ] 6.4 Extend `World::world_hash` to `meta` (SC2-010, SC2-014).

## 7. Shard `mesher-physics` (owns `src/mesher/`, `src/physics/`)
- [ ] 7.1 Grow the vertex stride from 10 to 11 floats with `sky_light`; add cross-quad and thin-box shapes and the `cutout` buffer (SC2-011, SC2-013).
- [ ] 7.2 Fall-distance tracking with reset in water, landing events, door collision from `meta`, removal of the arena clamp (SC2-003, SC2-004, SC2-011).

## 8. Shard `bridge` (owns `src/web/moon.pkg`, `src/web/bridge.mbt`, `src/web/bridge_wbtest.mbt`)
- [ ] 8.1 Confirm how the JS backend lowers `FixedArray[Float]` and request a `docs/TOOLCHAIN-FACTS.md` entry from `env-toolchain` (SC2-013).
- [ ] 8.2 Add the v2 `mc_*` exports of design section 3, keep the 12 v1 exports, and route drop and falling-block events to `src/entities` (SC2-001, SC2-004..SC2-009, SC2-011..SC2-013).

## 9. Shard `entities` (owns `src/entities/`)
- [ ] 9.1 Entity table with 64 mobs, 256 item entities and the falling block pool; item despawn after 5 minutes (SC2-004, SC2-011, SC2-012).
- [ ] 9.2 Moon-Wisp, Glow-Sheep, Umbra-Slime and Shadow-Stalker with AI states, spawning on light below 8 at night, sunrise burn, A* with 256 nodes in a 16-block radius (SC2-012, SC2-013).
- [ ] 9.3 Melee hits at 3 blocks: hand damage 1 plus 2 per sword tier, knockback 0.4 and 0.36, 500 ms invulnerability, loot tables (SC2-012).

## 10. Shard `persistence` (owns `src/web/save.mbt`, `src/web/save_wbtest.mbt`)
- [ ] 10.1 Write and read `selunecraft-save/2` with a sorted `voxel_delta`, under 2 KiB for a fresh world, rejecting other schemas (SC2-014).

## 11. Shard `web-client` (owns `web/index.html`, `web/styles.css`, `web/main.js`, `web/webgl.js`, `web/atlas.js`, `web/ui.js`, `web/smoke_test.py`)
- [ ] 11.1 The 9 render passes of design section 5 with 11-float vertices and `Float32Array` mesh upload (SC2-004, SC2-009, SC2-012, SC2-013).
- [ ] 11.2 HUD, inventory, crafting, chest, furnace, death, pause and settings screens; world-creation screen with 4 seed presets and mode choice; autosave every 60 s and on `visibilitychange`; export and import; `R` confirmation (SC2-001, SC2-004..SC2-008, SC2-014).
- [ ] 11.3 Headless smoke test covering the new exports and the mixer graph (SC2-014, SC2-015).

## 12. Shard `audio` (owns `audio-cue-sheet.json`, `web/audio.js`, `web/audio/`, `tools/generate_audio_elevenlabs.py`, `tools/validate_cue_sheet.py`)
- [x] 12.1 Write the 23-cue sheet `audio-cue-sheet.json`: 2 music beds, 3 ambience beds, 18 effects (SC2-015).
- [ ] 12.2 Generate the cues, normalise each to `target_lufs`, write `web/audio/manifest.json` (SC2-015).
- [ ] 12.3 Mixer graph with 3 buses, 800 Hz underwater low-pass, compressor, 4-second crossfade at dusk and dawn, HRTF panning, footsteps every 0.45 blocks (SC2-015).

## 13. Shard `acceptance` (non-implementation; owns `held_out_tests/`)
- [ ] 13.1 Write the 8 held-out suites `survival`, `inventory`, `crafting`, `mining`, `worldgen`, `entities`, `sky`, `persistence` against the public APIs (SC2-001..SC2-014).
- [ ] 13.2 Record a seeded night trace with `libs/sim` for `held_out_tests/entities` (SC2-012, SC2-013).

## 14. Shard `framework-ops` (owns `.selune/`, `shards/selunecraft-v2/`, `llm-wiki/wiki/entities/SeluneCraftV2.md`)
- [ ] 14.1 Write the `libs/policy` rules in `.selune/policy.json` that block every write to `held_out_tests/` and every write outside a cell's owned paths (SC2-016).
- [ ] 14.2 Write the per-task context specs in `.selune/tasks/` so `agentic context build` excludes `held_out_tests/` (SC2-016).
- [ ] 14.3 Run each shard task through `propose`, queue replay, `validate` in `bwrap`, evidence and `commit`; export OGS 1.1.0 and the graph manifest per accepted revision (SC2-016).
- [ ] 14.4 Start the stateless MCP server for non-CLI lanes and record its calls in the shard report (SC2-016).
- [ ] 14.5 After each wave, ingest reports with `libs/knowledge` and append the outcome entry to `llm-wiki/SIM.md` (SC2-016).
- [ ] 14.6 Release gate: all held-out suites `passed`, Level 1 gate `passed`, every Level 3 obligation `proved` (SC2-001..SC2-016).
