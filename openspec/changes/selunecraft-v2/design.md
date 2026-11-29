# Design: SeluneCraft v2 Survival, Crafting, Mobs, Persistence, Audio and Verified Kernel

## 1. Module and Package Boundaries

The module stays `hoskinson/selunecraft` (`games/selunecraft/moon.mod`) with no external dependency beyond `moonbitlang/core`. v2 keeps the 4 v1 packages and adds 3 packages plus the held-out test packages.

| Package | Status | Contents | SC2 IDs |
| --- | --- | --- | --- |
| `src/world` | v1, extended | 32-ID block table (`blocks.mbt`), noise, seeded generator with biomes, caves and ore bands, per-chunk `meta` and `light` bytes, BFS block light (already in v1) plus the new sky light channel, scheduled block-update queue (water, sand, doors), `world_hash` over voxels and meta | 010, 011, 013 |
| `src/mesher` | v1, extended | face-culled AO mesher; adds cross-quad shapes (torches) and thin-box shapes (doors); stride grows from 10 to 11 floats | 011, 013 |
| `src/physics` | v1, extended | swept AABB, DDA raycast, `eye_in_water`, sprint and sneak (all in v1); adds fall-distance tracking, door collision from `meta`, removal of the `1.0..111.0` arena clamp | 003, 004, 011 |
| `src/survival/kernel` | new | pure `Int` functions with `moon prove` contracts: `clamp_vital`, `apply_damage`, `apply_food`, `merge_stacks`, `split_stack`, `wear_tool`, `furnace_tick`, `transfer` | 002, 005, 006, 008, 009, 016 |
| `src/survival` | new | `GameMode`, difficulty, vitals timers, oxygen, death, `ItemId` table, inventory, containers (`Map[BlockPos, Container]`), recipes (`recipes.mbt`), crafting, furnaces, `BreakProgress` mining, sky clock (`tod`, lunar phase) | 001 to 009, 013 |
| `src/entities` | new | fixed-capacity entity table, mob AI state machines, A* pathfinding, spawning from the seeded simulation RNG, melee combat, item entities, falling block entities | 004, 011, 012 |
| `src/web` | v1, extended | ESM bridge (`bridge.mbt`), save and load (`save.mbt`); the only package that wires all others | 014, all bridge surfaces |
| `held_out_tests/<suite>` | new | 8 black-box test packages: `survival`, `inventory`, `crafting`, `mining`, `worldgen`, `entities`, `sky`, `persistence` | 001 to 014 |

Rules:

- `src/survival/kernel` imports nothing, not even `moonbitlang/core` packages beyond the prelude, so `moon prove` sees only integer arithmetic.
- `src/mesher` and `src/physics` do not import `src/survival`. Per SC2-001 the renderer and physics do not branch on the game mode. Physics exposes facts (fall distance, eye-in-water, landing events). `src/survival` reads them and applies the rules.
- `src/survival` does not import `src/entities`. Survival returns drop requests (`Array[ItemDrop]`) from death, chest breaking and mining. `src/web` passes them to `src/entities`.
- `src/world` does not import `src/entities`. The block-update queue returns `FallingBlockSpawn` events that `src/web` passes to `src/entities`.
- No package imports `held_out_tests/*`. The held-out packages use only the public API (`pkg.generated.mbti`) of the package under test.
- SC2-015 has no held-out MoonBit package, because the mixer is JavaScript. Its acceptance runs the pure-MoonBit cue-sheet validator in `games/selunecraft/tools/mbt` (`moon run --target native . -- validate ...`) and the pure-MoonBit headless Chromium mixer-graph check in `games/selunecraft/web/verify_mbt`. This is a design decision of this change.

## 2. Import DAG

```
src/survival/kernel   (no imports)
src/world             -> moonbitlang/core
src/mesher            -> src/world
src/physics           -> src/world
src/survival          -> src/survival/kernel, src/world, src/physics
src/entities          -> src/world, src/physics, src/survival, src/survival/kernel
src/web               -> src/world, src/mesher, src/physics, src/survival, src/survival/kernel, src/entities
held_out_tests/survival     -> src/survival, src/survival/kernel, src/physics, src/world
held_out_tests/inventory    -> src/survival, src/survival/kernel
held_out_tests/crafting     -> src/survival, src/survival/kernel
held_out_tests/mining       -> src/survival, src/world, src/physics
held_out_tests/worldgen     -> src/world, src/physics
held_out_tests/entities     -> src/entities, src/survival, src/world
held_out_tests/sky          -> src/survival, src/world, src/mesher
held_out_tests/persistence  -> src/web, src/world
```

The graph is acyclic: every edge points from a later line to an earlier line. `libs/facts` extracts the edges from the `moon.pkg` files, and the validation step of `agentic validate` refuses a candidate whose fact set has an edge from `src/mesher` or `src/physics` to `src/survival`, or any edge into `held_out_tests/`.

## 3. Bridge Contract (`src/web` to `web/main.js`)

`src/web/moon.pkg` keeps `pkgtype(kind: "foreign_library")` and `link.js.format = "esm"`. The v1 surface stays unchanged: `mc_init`, `mc_step`, `mc_set_slot`, `mc_set_time`, `mc_break`, `mc_place`, `mc_dirty_count`, `mc_pop_chunk_mesh` and the bench functions `mc_bench_raycast`, `mc_bench_step`, `mc_bench_mesh`, `mc_bench_tick` (12 exports in the current source). In v2, `mc_break` starts a break instead of breaking instantly when the mode is Survival.

New exports. A JSON return is a compact object. An `Int` return is a status code: `1` or a positive value for success, `0` for refused, `-1` for no target.

| Export | Returns | Purpose | SC2 |
| --- | --- | --- | --- |
| `mc_new_world(seed_hi : Int, seed_lo : Int, mode : Int, difficulty : Int)` | JSON HUD | 64-bit seed as two 32-bit halves; `mode` 0 Survival, 1 Creative; `difficulty` 0 Moonmeadow, 1 Astral | 001, 010 |
| `mc_set_break_held(held : Bool)` | `Int` crack stage `0..4` | hold-to-break input | 009 |
| `mc_mining_progress()` | JSON `{pos, elapsed_ms, required_ms, stage}` | crack decal | 009 |
| `mc_use()` | `Int` block ID used | doors, chest, table, furnace | 006, 007, 008, 011 |
| `mc_attack()` | `Int` damage dealt | melee hit | 012 |
| `mc_inventory()` | JSON 36 slots plus cursor | inventory screen | 005 |
| `mc_inv_click(slot : Int, button : Int, shift : Bool)` | `Int` | pick up, place, split, shift-move | 005 |
| `mc_drop_selected(whole_stack : Bool)` | `Int` items dropped | `Q` and `Ctrl+Q` | 005 |
| `mc_craft_preview(grid_size : Int)` | JSON output or `""` | 2 for hand grid, 3 for table | 007 |
| `mc_craft_confirm(grid_size : Int)` | `Int` | atomic craft | 007 |
| `mc_chest_open(x : Int, y : Int, z : Int)` | JSON 27 slots | chest screen | 006 |
| `mc_chest_click(slot : Int, button : Int, shift : Bool)` | `Int` | chest transfers | 006 |
| `mc_furnace_state(x : Int, y : Int, z : Int)` | JSON `{input, fuel, output, burn_left_ms, progress_ms, state}` | furnace screen | 008 |
| `mc_furnace_click(slot : Int, button : Int, shift : Bool)` | `Int` | furnace slot transfers | 008 |
| `mc_close_container()` | `Unit` | closes chest, table or furnace | 006, 007, 008 |
| `mc_entities()` | `Float32Array` | entity instances, stride 8: `[kind, x, y, z, yaw, anim, health, flags]` | 012 |
| `mc_sky()` | JSON `{tod, lunar_phase, night_brightness, spawn_mult}` | sky pass, music crossfade | 013, 015 |
| `mc_audio_events()` | JSON array `[{cue, x, y, z}]` since last call | footsteps, mining, mobs | 015 |
| `mc_respawn()` | JSON HUD | Respawn button | 004 |
| `mc_save()` | JSON `selunecraft-save/2` | localStorage, export | 014 |
| `mc_load(save : String)` | `Int` world hash low 32 bits, or `0` for a rejected save | import, resume | 014 |
| `mc_pop_chunk_mesh_bin()` | `Int` chunk index or `-1` | binary mesh pop | 013 |
| `mc_mesh_buffer(kind : Int)` | `Float32Array` | `kind` 0 solid, 1 water, 2 glass, 3 cutout, for the last popped chunk | 011, 013 |

The `mc_step` HUD JSON gains `health`, `hunger`, `oxygen`, `mode`, `dead`, `deathCause`, `lunarPhase` and `breakStage`.

Mesh transfer: on the JS side the contract is a `Float32Array` per buffer, with no `JSON.parse` on the mesh path. On the MoonBit side the plan is a `FixedArray[Float]` return. How the JS backend lowers that type is not yet confirmed. Task 8.1 confirms it with the installed `moon` and records it in `docs/TOOLCHAIN-FACTS.md` before any client code depends on it. `mc_pop_chunk_mesh` (JSON) stays as the fallback.

Vertex stride: the current source packs 10 floats `[x, y, z, u, v, tile_id, face_shade, ao, emissive, block_light]` (`VERTEX_FLOATS = 10`). v2 adds `sky_light` as the 11th float: `[x, y, z, u, v, tile_id, face_shade, ao, emissive, block_light, sky_light]`. A quad is 6 vertices, so a quad is 66 floats. `block_light` and `sky_light` are in `0..15`.

## 4. Data Schemas

### Chunk

| Field | Type | Size | Meaning |
| --- | --- | --- | --- |
| `cx`, `cz` | `Int` | | chunk coordinates in the `7 x 7` grid |
| `blocks` | `FixedArray[Byte]` | 12,288 | block ID `0..31` |
| `meta` | `FixedArray[Byte]` | 12,288 | low nibble: water level (0 source, 1 to 7 flowing) or door bit 0 open and bit 1 upper half; high nibble: facing for torches, doors, furnaces and chests |
| `light` | `FixedArray[Byte]` | 12,288 | low nibble: block light `0..15`; high nibble: sky light `0..15` |
| `dirty` | `Bool` | | remesh flag |

v1 keeps block light in `World.block_light : FixedArray[Int]` (602,112 entries) and relights locally in `recompute_block_light_local`. v2 moves block light into the chunk `light` byte and keeps the local relight rule of SC2-013: a block edit relights only the touched chunk and its neighbour chunks. `World::world_hash` covers `blocks` and `meta`. Light is derived data and is not hashed or saved.

### Entity table (`src/entities`)

- Mob pool: capacity 64. A mob is `{kind, pos, vel, aabb, health, ai : Idle | Wander | Flee | Chase | Attack, invuln_ms, rng_stream}`.
- Item entity pool: capacity 256. An item entity is `{item : ItemId, count, durability, pos, vel, age_ms}`. It despawns at `age_ms >= 300000`.
- Falling block pool: a separate pool for SC2-011 gravity sand. SC2-011 gives no capacity. This design sets 64 and treats a full pool as a deferred update in the block-update queue.
- A full pool refuses the spawn (SC2-012 scenario). Slots are reused by index, so `mc_entities()` returns at most 64 + 256 + 64 instances.

### Inventory and containers (`src/survival`)

- `Inventory { slots : FixedArray[Slot] }` with 36 slots. Indexes `0..8` are the hotbar and `9..35` the backpack. `Slot = Empty | Stack(item : ItemId, count : Int, durability : Int)`.
- Maximum stack: 64 for blocks and materials, 1 for tools.
- `Container { slots : FixedArray[Slot] }` with 27 slots, stored in `Map[BlockPos, Container]`.
- `Furnace { input : Slot, fuel : Slot, output : Slot, burn_left_ms : Int, progress_ms : Int, state : Idle | Burning }`, stored in `Map[BlockPos, Furnace]`. One item takes 10,000 ms of burn time. Fuel burn times are wood log 15 s, planks 15 s, stick 5 s, coal 80 s.

### Save format `selunecraft-save/2`

```json
{
  "schema": "selunecraft-save/2",
  "seed": "20261128",
  "mode": "survival",
  "tod": 0.31,
  "lunar_phase": 3,
  "player": {"x": 56.5, "y": 20.1, "z": 56.5, "yaw": 0.0, "pitch": 0.0, "health": 20, "hunger": 20, "oxygen": 10, "difficulty": "moonmeadow"},
  "inventory": [[0, "stone_pickaxe", 1, 131]],
  "containers": [[[40, 20, 41], [[0, "raw_iron", 12, 0]]]],
  "furnaces": [[[42, 20, 41], {"input": null, "fuel": null, "output": null, "burn_left_ms": 0, "progress_ms": 0}]],
  "entities": [["glow_sheep", 60.2, 19.0, 58.7, 8]],
  "voxel_delta": [[12, 0, 0], [450, 3, 0]]
}
```

- `seed` is a decimal string, because a JSON number cannot hold every 64-bit value.
- `voxel_delta` is sorted by index and holds `[index, id, meta]` triples relative to `World::generate(seed)`. A fresh world saves in under 2 KiB.
- `mc_load` rejects a save whose `schema` is not `selunecraft-save/2`.
- Autosave writes localStorage every 60 seconds and on `visibilitychange`. Export downloads `<name>.selunecraft.json`.

## 5. WebGL2 Render Passes (`web/webgl.js`)

1. Sky: gradient dome from `tod`, sun, the Selune moon sprite for the current lunar phase, stars scaled by `night_brightness`.
2. Opaque chunks: `solid` buffers, depth write on, back-face culling.
3. Cutout chunks: `cutout` buffers (leaves, torches, doors) with alpha test, depth write on.
4. Entities: instanced boxes from `mc_entities()` mob instances. A red tint shows while `invuln_ms > 0`.
5. Item entities and falling blocks: instanced small cubes with a bob animation.
6. Overlay: block highlight and the crack decal for stage `1..4` with polygon offset.
7. Glass: `glass` buffers, blended, chunks sorted back to front.
8. Water: `water` buffers, blended, plus the underwater veil while `eye_in_water` is true.
9. HUD and screens: DOM over the canvas for hearts, hunger, oxygen bubbles, hotbar, inventory, crafting, chest, furnace, death, pause and settings screens.

Fragment light: `albedo * face_shade * ao * max(block_light / 15, (sky_light / 15) * daylight)`, plus the emissive term. `daylight` comes from `tod` and drops to the phase `night_brightness` (0.15 at New Moon, 0.45 at Full Selune) at night. Fog fades in within 8 blocks of the world edge (SC2-004).

## 6. Web Audio Mixer Graph (`web/audio.js`)

```
source -> [PannerNode if cue.spatial] -> bus gain (music | ambience | sfx)
       -> underwater BiquadFilter (lowpass, 800 Hz while the eye is in water)
       -> DynamicsCompressor -> master gain -> destination
```

- Each cue's gain is set from its `target_lufs` in `web/audio/manifest.json`, which `games/selunecraft/tools/mbt` (`moon run --target native . -- generate`) writes from `audio-cue-sheet.json`.
- 23 cues: 2 music beds (`music_v2_5`, `force_instrumental: true`, 30,000 ms), 3 looping ambience beds and 18 one-shot effects (`eleven_text_to_sound_v3`).
- The day and midnight beds crossfade over 4 seconds at dusk and dawn with `linearRampToValueAtTime`.
- The PannerNode uses `HRTF` and listener position and orientation from the camera in `mc_step`.
- Footsteps: `step_grass`, `step_stone`, `step_sand` or `step_water` from the block under the feet, every 0.45 blocks walked, playback rate random in `0.92..1.08`.
- Settings bind master, music, ambience and effects volume to the 4 gain nodes.

## 7. Selune Framework Execution Plan

Every implementation task in `tasks.md` runs through the `agentic` CLI (`libs/cli`). The table names how each library in the Mission list takes part.

| Library | How v2 exercises it |
| --- | --- |
| `libs/toolchain` | Each cell records the `ToolchainDigest` (`tc:sha256:<hex>`) of `toolchain.lock`. Evidence from a different digest is not reused. |
| `libs/syntax` | Parses every `.mbt` file of `games/selunecraft/src/` and `held_out_tests/` to produce symbol and expression handles for `EditOp` targets. |
| `libs/identity` | Assigns `LogicalDefId` (`def:<pkg>/<kind>/<stable-id>`), `InterfaceDigest`, `BodyDigest` and `ClosureDigest` to each definition, for example `def:src/survival/kernel/fn/merge_stacks`. |
| `libs/facts` | Extracts `moonbit-source-facts/1` entities and `DEPENDS_ON`, `CALLS`, `SPECIFIED_BY`, `CREATES_OBLIGATION` and `CHECKED_BY` relations; the DAG check of section 2 queries these facts. |
| `libs/export` | Exports the fact graph as OGS 1.1.0 with a `moonbit-graph-manifest/1` manifest per accepted revision. |
| `libs/edit` | Each lane submits an `EditPlan { base, operations, read_set }` with the 7 `EditOp` forms (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`). |
| `libs/cells` | Each shard of `tasks.md` runs in its own worktree cell. A cell writes only its owned paths. |
| `libs/context` | Each task gets a `moonbit-context-pack/1` from `agentic context build --task <spec> --revision <rev>`. The pack lists `held_out_tests/` under `excluded`. Lanes widen it with `agentic context expand`. |
| `libs/policy` | Rejects any plan that touches `games/selunecraft/held_out_tests/`, `obligations.mars` status lines outside the formal shard, or a path outside the cell's owned set. |
| `libs/queue` | `agentic propose --base <rev> --plan <file>` queues a candidate. Merge replays the read set against the head: a candidate whose `ReadEntry.seen` digest no longer matches is re-based and replayed, never merged blind (commit invariant 2). |
| `libs/validate` | `agentic validate --candidate <id>` runs `moon check`, `moon test` (unit and held-out suites) and `moon prove` for the kernel inside `bwrap`, with no network and a read-only source tree. |
| `libs/evidence` | Each validation writes a `moonbit-evidence/1` record with one of the 10 statuses (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`). `agentic commit --candidate <id>` needs evidence for that candidate's exact closure (commit invariant 3). |
| `libs/cache` | Keys results by `ClosureDigest` and `ToolchainDigest`, so an edit in `src/entities` does not rerun `held_out_tests/inventory`. |
| `libs/sim` | Replays seeded nights: a fixed seed, `tod` from 0.5 to 1.0 and a fixed input trace give identical mob spawns, A* paths and damage. The trace and its digest go into `held_out_tests/entities` and the evidence record. |
| `libs/mars` | Checks `games/selunecraft/obligations.mars` (MARS 1.0, `module SeluneCraftV2 version 2.0.0`) with the native checker and runs the Level 1 Quint gate on `games/selunecraft/spec/survival_crafting.qnt`, its witness and its 2 mutants. Level 3 obligations move from status open only on `proved` evidence from `moon prove`. Level 2 (Veil 2.0 and Lean 4.35.0 over `survival_crafting.ir.json`) stays open in v2.0. |
| `libs/knowledge` | Ingests the v2 design, the shard reports and the audit results into `llm-wiki/`, and appends root causes, edits, predicted and observed outcomes to `llm-wiki/SIM.md` after each wave. |
| `libs/mcp` | A stateless MCP server (protocol 2026-07-28) exposes `context build`, `find`, `deps`, `impact`, `evidence` and `status` to non-CLI lanes. No state is kept between calls. |
| `libs/cli` | The `agentic` CLI is the only path from a lane to the repository: `context build`, `context expand`, `find`, `deps`, `dependents`, `impact`, `evidence`, `propose`, `validate`, `status`, `commit`, `revert`. |

Per-task flow: `context build` (pack per task) -> cell edits -> `propose` (EditPlan) -> policy check -> queue replay against head -> `validate` in `bwrap` -> evidence record -> `commit` -> facts, export and cache update -> knowledge ingest. A rejected or cancelled candidate never publishes (commit invariant 5).
