# SeluneCraft v2 Survival and Crafting Specification

This specification defines **SeluneCraft v2** (`games/selunecraft/`), the survival, crafting, mining, mobs, biomes, persistence, audio and formal-kernel release of the pure-MoonBit browser voxel game (`SC2-001` through `SC2-016`). v1 is specified in [`selunecraft-e2e.md`](selunecraft-e2e.md) (`SC-001` through `SC-006`), and v2 keeps every v1 requirement.

- Authoritative EARS statements and acceptance checks: [`../requirements.json`](../requirements.json).
- OpenSpec change package: [`../openspec/changes/selunecraft-v2/`](../openspec/changes/selunecraft-v2/).
- Feature gap analysis against Minecraft and the Selune framework coverage matrix: [`../games/selunecraft/V2-FEATURE-GAP.md`](../games/selunecraft/V2-FEATURE-GAP.md).
- Quint model: [`../games/selunecraft/spec/survival_crafting.qnt`](../games/selunecraft/spec/survival_crafting.qnt).
- MARS 1.0 obligation ledger: [`../games/selunecraft/obligations.mars`](../games/selunecraft/obligations.mars).
- Audio cue sheet: [`../games/selunecraft/audio-cue-sheet.json`](../games/selunecraft/audio-cue-sheet.json).

The acceptance checks of SC2-001 to SC2-015 run the held-out suite `games/selunecraft/held_out_tests/`, which does not exist before implementation starts. Those checks fail until the implementation lands. That is the intended state of this specification.

## Scope

v2 ships single-player survival and creative play in the existing `112 x 48 x 112` world. v3 is the roadmap for multiplayer networking, the Nether and End dimensions, Redstone circuits and infinite chunk streaming. v3 items have no requirement in this file.

## SC2-001 Survival and Creative Game Modes

> When the player creates a world with the Survival or Creative rule set, the SeluneCraft v2 game kernel shall apply the selected rule set's damage, hunger, block drop, item consumption, and flight rules until the world is closed.

v1 has one implicit mode: the player can fly (`F`), never takes damage and has an unlimited hotbar of 9 block types. v2 adds a `GameMode` enum (`Survival`, `Creative`) chosen on the world-creation screen and stored in the save file.

| Rule | Survival | Creative |
| --- | --- | --- |
| Damage (fall, drowning, void, mobs) | applied | ignored, except void below `y = -64` |
| Hunger drain | applied | off, hunger fixed at 20 |
| Block drops on break | tier-gated item entity | none |
| Placing consumes the item | yes | no |
| Flight | off | on (`F` double-tap) |
| Break time | hardness / tool speed | instant |

The mode is read only by `src/survival` rule functions. The renderer and physics do not branch on it.

## SC2-002 Bounded Health and Hunger

> The SeluneCraft v2 survival kernel shall keep player health and player hunger as integers within the closed range 0 to 20 after every damage, healing, eating, and starvation update.

Health and hunger are `Int` half-icon units (20 = 10 hearts, 20 = 10 drumsticks). Every update goes through one function, `@kernel.clamp_vital(v : Int) -> Int`, whose `moon prove` contract is `0 <= result && result <= 20`.

- Hunger drains by 1 every 40 seconds of activity (sprinting doubles the rate).
- With hunger at 18 or more, health regenerates 1 point every 4 seconds.
- With hunger at 0, the player takes 1 starvation damage every 4 seconds, down to 1 health in Moonmeadow difficulty and down to 0 in Astral difficulty.
- Food restores a fixed amount: Glow-Mutton 6, Moonberry 2, Baked Starroot 5.

The Quint model `games/selunecraft/spec/survival_crafting.qnt` checks the same bounds as `inv_vitals_bounded`.

## SC2-003 Oxygen and Fall Damage

> If the player's eye voxel stays in water for more than 10 seconds or the player lands after a fall of more than 3 blocks in Survival mode, then the SeluneCraft v2 survival kernel shall apply 2 health points of drowning damage per second after oxygen reaches 0 and 1 health point of fall damage per block fallen beyond 3 blocks.

Oxygen is 10 bubbles. It drains 1 bubble per second while the voxel at `floor(eyeY)` is `WATER`, and it refills at 5 bubbles per second in air. The current v1 build already computes `eye_in_water` in `src/physics/physics.mbt` for the underwater veil, fog and audio low-pass filter. v2 reuses that signal for oxygen, so all four effects agree.

Fall distance is the drop between the highest `y` since the player last stood on ground and the landing `y`. Landing in water resets it to 0. The damage is `max(0, floor(distance) - 3)`.

## SC2-004 Death and Respawn at the Moonstone Shrine

> If player health reaches 0 or the player falls below y = -16, then the SeluneCraft v2 survival kernel shall drop the backpack and hotbar contents as item entities at the death position and respawn the player at the Moonstone Shrine with 20 health, 20 hunger, and 10 oxygen.

v1 clamps the player to the arena `[1.0, 111.0]` and has no void or death. v2 removes the invisible wall at the world edge, adds a fog fade within 8 blocks of the edge, and treats `y < -16` as the void.

On death, every non-empty slot becomes one item entity with the same item kind and count, so the total item count is conserved across death (`inv_items_conserved` in the Quint model). Item entities despawn after 5 minutes. The respawn point is the top of the Moonstone Shrine plaza at `(56.5, spawn_height(56, 56) + 0.1, 56.5)`. A death screen shows the cause and a Respawn button.

## SC2-005 Backpack and Hotbar Inventory with Item Conservation

> The SeluneCraft v2 inventory shall hold 27 backpack slots and 9 hotbar slots with at most 64 items per stack and 1 item per tool stack, and conserve the total count of each item kind across every pickup, drop, split, merge, and slot move.

The inventory is 36 slots: indexes `0..8` are the hotbar and `9..35` are the backpack. A slot is `Empty` or `Stack(item : ItemId, count : Int, durability : Int)`. Tools have a maximum stack of 1. Blocks and materials have a maximum stack of 64.

- Walking within 1.5 blocks of an item entity picks it up into the first matching partial stack, then into the first empty slot. Leftover items stay in the world entity.
- `Q` drops one item from the selected slot. `Ctrl+Q` drops the whole stack.
- Left-click picks up or places a whole stack, right-click splits half or places one, and shift-click moves a stack between the hotbar and the backpack.

`@kernel.merge_stacks(a, b, max)` has the `moon prove` contract `result.0 + result.1 == a + b && result.0 <= max`.

## SC2-006 Moonstone Chest Storage

> When the player transfers items between the inventory and a Moonstone Chest, the SeluneCraft v2 container system shall move whole or partial stacks into the 27 chest slots without creating or destroying items and persist the chest contents with the chest block position.

The Moonstone Chest is a new placeable block (`BLOCK_CHEST`). Right-click opens the chest screen with the chest grid above the player inventory. Contents are stored in a `Map[BlockPos, Container]` in `src/survival`, are saved in the world delta, and are dropped as item entities when the chest is broken.

The chest uses the same stack operations as the inventory, so the item conservation proof for `merge_stacks` covers both. The Quint model checks `inv_chest_conserved` over `transfer_to_chest` and `transfer_from_chest`.

## SC2-007 Hand and Moonstone Crafting Table Recipes

> When the player confirms a recipe in the 2x2 hand grid or the 3x3 Moonstone Crafting Table, the SeluneCraft v2 crafting system shall consume exactly the recipe inputs and add exactly the recipe output in one atomic step, and refuse a craft whose output lacks a free inventory slot.

Recipes are data in `src/survival/recipes.mbt`: shaped recipes match a pattern after trimming empty rows and columns, and shapeless recipes match a multiset. The 2x2 grid is in the inventory screen. The 3x3 grid needs a placed Moonstone Crafting Table (`BLOCK_CRAFTING_TABLE`).

The v2 recipe book has at least 24 recipes, including planks, sticks, the crafting table, the furnace, the chest, torches, doors, and pickaxe, axe, shovel and sword for each of the 4 tool tiers (Wood, Stone, Moonsteel, Silverfire).

Tool tiers:

| Tier | Material | Speed | Durability | Mines |
| --- | --- | --- | --- | --- |
| 1 Wood | planks | 2 | 60 | stone, coal ore |
| 2 Stone | cobblestone | 4 | 132 | iron ore |
| 3 Moonsteel | moonsteel ingot | 6 | 251 | moonsteel ore, Tears Crystal |
| 4 Silverfire | silverfire ingot | 9 | 1562 | all breakable blocks |

## SC2-008 Silverfire Furnace Smelting

> While a Silverfire Furnace holds fuel and a smeltable input, the SeluneCraft v2 furnace system shall burn fuel and convert 1 input item into 1 output item after each 10 seconds of burn time, and stop smelting at a full 64-item output slot.

The furnace (`BLOCK_FURNACE`) has an input slot, a fuel slot and an output slot. Its state machine is `Idle -> Burning -> Idle`. Fuel burn times: Wood log 15 s, planks 15 s, stick 5 s, coal 80 s. Smelting table: raw iron to iron ingot, raw moonsteel to moonsteel ingot, iron ingot plus Tears Crystal shard to silverfire ingot (two-input recipe uses the input slot twice in sequence), sand to glass, cobblestone to stone, raw Glow-Mutton to Glow-Mutton.

The furnace keeps running while its chunk is loaded and not while the game is paused. Its progress is saved. The Quint model checks furnace item conservation as part of `inv_items_conserved` and the slot and timer ranges as `inv_furnace_bounded`.

## SC2-009 Hold-to-Break Mining with Tool Tiers and Durability

> While the player holds the break input on a breakable block, the SeluneCraft v2 mining system shall advance break progress through 4 crack stages over the block hardness divided by the held tool speed, then drop the tier-gated item for that block and decrease the held tool durability by 1.

v1 breaks every block instantly on click (`PLAYTEST-REPORT.md` item 7). v2 keeps a `BreakProgress { pos, elapsed_ms, required_ms }` in `src/survival`. Moving the crosshair off the block resets it. The 4 crack stages are atlas tiles drawn as a decal over the target face at 25 %, 50 %, 75 % and 100 %.

Drops: Stone to Cobblestone, Grass to Dirt, Coal ore to Coal, Iron ore to Raw Iron, Moonsteel ore to Raw Moonsteel, Tears Crystal to 1-3 Tears Shards, Leaves to a 5 % Moonberry chance, Glass to nothing. A block that needs a higher tier than the held tool takes 5 times as long and drops nothing.

Durability decreases by exactly 1 per broken block and never increases except through a crafted repair. A tool with 0 durability is removed from its slot. The Quint model checks `inv_durability_monotone`.

## SC2-010 Biomes, Caves and Ore Veins

> When generating a world from a 64-bit seed, the SeluneCraft v2 world generator shall produce identical voxels for identical seeds with Moonmeadow, Silverpine Highlands, and Starlight Canyon biomes, surface cave entrances, and coal, iron, moonsteel, and Tears Crystal ore veins at fixed depth bands.

Biomes are chosen from 2D temperature and moisture noise:

| Biome | Surface | Height range | Trees |
| --- | --- | --- | --- |
| Moonmeadow | grass, flowers, sand shores | 12 to 24 | birch-like Moonbirch, Poisson-disc spacing |
| Silverpine Highlands | grass, stone outcrops, snow caps above y = 38 | 20 to 46 | tall Silverpine conifers |
| Starlight Canyon | red-violet sandstone strata | 6 to 40 with ridged noise | none, glowing cacti |

Caves combine 3D noise worms with at least 2 cave mouths per world that break the surface. Ore bands by `y`: coal 5 to 40, iron 4 to 28, moonsteel 2 to 14, Tears Crystal 1 to 10 in clusters of 1 to 4. The world size stays `112 x 48 x 112` (49 chunks) for v2; v3 adds streaming. `World::world_hash` covers all voxels, so the SC-001 determinism test extends to biomes and ores.

## SC2-011 Flowing Water, Gravity Sand and Functional Blocks

> The SeluneCraft v2 block simulation shall spread flowing water up to 7 blocks horizontally from each source block, drop each unsupported sand block by 1 voxel per 50 ms simulation tick, and toggle placed doors between open and closed states on use.

Water gets a level nibble (0 = source, 1 to 7 = flowing). A scheduled-update queue processes at most 512 block updates per tick so a large flood cannot stall a frame. Sand and the new Starlight sand are gravity blocks: an unsupported block becomes a falling block entity and lands as a block.

New placeable functional blocks: Torch (light 14, attaches to a face), Moonwood Door (2 blocks tall, open and closed states, collision only when closed), Moonstone Crafting Table (SC2-007), Silverfire Furnace (SC2-008) and Moonstone Chest (SC2-006). The block table grows from 13 to 32 IDs. The mesher adds cross-quad and thin-box shapes for torches and doors.

## SC2-012 Passive and Hostile Mobs with Melee Combat

> The SeluneCraft v2 entity system shall spawn Moon-Wisp and Glow-Sheep passive mobs on lit grass, spawn Umbra-Slime and Shadow-Stalker hostile mobs at night on blocks with light level below 8, and resolve each melee hit with damage, knockback, 500 ms invulnerability frames, and defined loot drops.

Entities live in a new package `src/entities` with a fixed-capacity entity table (at most 64 mobs and 256 item entities). Each mob has a position, velocity, AABB, health and an AI state machine (`Idle`, `Wander`, `Flee`, `Chase`, `Attack`).

| Mob | Kind | Health | Attack | Drops |
| --- | --- | --- | --- | --- |
| Moon-Wisp | passive, floats | 4 | none | 1 Wisp Dust |
| Glow-Sheep | passive | 8 | none | 1-2 raw Glow-Mutton, 1 Glow Wool |
| Umbra-Slime | hostile, hops, splits once | 8 | 2 | 1-2 Umbra Gel |
| Shadow-Stalker | hostile, pathfinds | 20 | 4 | 0-2 Shade Bone |

Melee hit range is 3 blocks. The base hand damage is 1, and each sword tier adds 2. Knockback is 0.4 blocks horizontally plus 0.36 vertically. Hostile mobs burn away at sunrise unless shaded. Pathfinding is A* over a 16-block radius with a node budget of 256 per mob per tick. Spawning uses the seeded RNG from the simulation step, so `libs/sim` can replay a night.

## SC2-013 Day and Night Cycle, Lunar Phases and Block Light

> The SeluneCraft v2 sky system shall advance a continuous 20-minute day and night cycle through 8 Selune lunar phases that scale night brightness and hostile spawn rate, and propagate block light from torches, lanterns, and Tears Crystal from level 15 down by 1 per voxel.

v1 toggles between noon and Astral Midnight (`mc_set_time`). v2 advances `tod` continuously at 1/24000 per tick (20 real minutes per day) and advances the lunar phase by 1 each midnight. The 8 phases run from New Moon (night brightness 0.15, hostile spawn x1.5) to Full Selune (night brightness 0.45, hostile spawn x0.5).

The current v1 build already has BFS block light (0 to 15) from Lantern and Tears Crystal with local relighting (`src/world/world.mbt`, `recompute_block_light_local`) and a 10-float vertex stride with a light attribute (`src/mesher/mesher.mbt`). v2 adds the Torch as a light source (level 14), a second 4-bit sky light channel that follows the day and night cycle and the lunar phase, and an 11th vertex float (`sky_light`), so the packed vertex stride becomes 11 floats.

## SC2-014 Deterministic World Save, Load and Settings

> When the player saves a world, the SeluneCraft v2 persistence system shall write a versioned JSON delta of changed voxels, inventory, containers, entities, time, and seed to localStorage and to an exportable file, so that loading the delta onto the same seed reproduces an identical world hash.

The save format is `selunecraft-save/2`: `{schema, seed, mode, tod, lunar_phase, player, inventory, containers, furnaces, entities, voxel_delta}`. `voxel_delta` is a sorted array of `[index, id, meta]` triples relative to `World::generate(seed)`, so a fresh world with no edits saves in under 2 KiB.

Autosave runs every 60 seconds and on `visibilitychange`. Export downloads a `.selunecraft.json` file, and import reads one. The world-creation screen offers 4 seed presets (Shrine Vista, Highland Ridge, Canyon Depths, Random) and a mode choice. `Esc` opens a pause menu with Resume, Settings (mouse sensitivity, invert Y, field of view, render distance, master, music, ambience and effects volume), Save and Quit to Title. `R` no longer regenerates the world without confirmation.

## SC2-015 ElevenLabs Studio Audio Cue Sheet and Mixer

> The SeluneCraft v2 audio mixer shall play the 23 cues of audio-cue-sheet.json through separate music, ambience, and effects buses at each cue's target loudness, crossfade the day and midnight music beds over 4 seconds at dusk and dawn, and pan each spatial cue by listener position.

The cue sheet `games/selunecraft/audio-cue-sheet.json` has 23 cues: 2 instrumental music beds from ElevenLabs Music v2.5 (`POST /v1/music`, `music_v2_5`, `force_instrumental: true`, `30000` ms), 3 looping ambience beds and 18 one-shot effects from ElevenLabs SFX v3 (`POST /v1/sound-generation`, `eleven_text_to_sound_v3`). `games/selunecraft/tools/generate_audio_elevenlabs.py` reads it, normalises each file to its `target_lufs` and writes `web/audio/manifest.json`.

The brief asked for 18 to 22 cues and for 15 effects, but it also named 18 effects. This specification ships all 23 named cues, because the game code refers to each file by name.

Mixer graph in `web/audio.js`: `source -> (PannerNode if spatial) -> bus gain (music, ambience, sfx) -> underwater BiquadFilter low-pass (cutoff 800 Hz while the eye is in water) -> DynamicsCompressor -> master gain -> destination`. Footsteps choose `step_grass`, `step_stone`, `step_sand` or `step_water` from the block under the feet and play every 0.45 blocks walked, with random playback rate 0.92 to 1.08.

## SC2-016 Verified Survival Kernel and Selune Framework Coverage

> The SeluneCraft v2 survival kernel shall pass Quint simulation of survival_crafting.qnt with no invariant violation, cause each of the 2 declared mutants to violate its expected invariants, and discharge each open MARS 1.0 implementation obligation with moon prove before the release gate accepts the kernel.

The kernel `games/selunecraft/src/survival/kernel/` holds the pure integer arithmetic that the rest of `src/survival` calls: `clamp_vital`, `apply_damage`, `apply_food`, `merge_stacks`, `split_stack`, `wear_tool`, `furnace_tick` and `transfer`. Each function carries `moon prove` pre- and postconditions. The MARS ledger `games/selunecraft/obligations.mars` lists them as Level 3 implementation obligations with `status open` until `moon prove` discharges them.

Level 1 is Quint simulation of `games/selunecraft/spec/survival_crafting.qnt` with the witness `wit_crafted_and_smelted` and the two mutants in `games/selunecraft/spec/mutants/`. Level 2 is a Veil 2.0 and Lean 4.35.0 inductive proof of each model invariant over the compiled IR `survival_crafting.ir.json`. Level 2 is open in v2.0 of this specification.

The Selune framework coverage matrix in `games/selunecraft/V2-FEATURE-GAP.md` section 10 maps every platform library to the v2 package or workflow step that exercises it. The held-out acceptance suite in `games/selunecraft/held_out_tests/` is immutable to implementation lanes and is guarded by `libs/policy`.
