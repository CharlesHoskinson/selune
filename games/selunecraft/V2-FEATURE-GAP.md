# SelûneCraft v2 Feature Gap Analysis and Selûne Framework Coverage Matrix

> **Status note (2026-12-23, `28fdeb4c`):** This historical v1-to-v2 planning document is preserved verbatim below. SelûneCraft now ships the v3 pure-MoonBit web architecture on MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`); see [`../../docs/SELUNECRAFT-V3-RELEASE-NOTES.md`](../../docs/SELUNECRAFT-V3-RELEASE-NOTES.md) and [`README.md`](README.md) for current architecture and RC3 browser receipts.

This file compares SelûneCraft v1 with Minecraft (Java Edition) and maps each gap to a v2 requirement in [`../../specifications/selunecraft-v2.md`](../../specifications/selunecraft-v2.md) (`SC2-001` to `SC2-016`). Section 10 maps every Selûne framework library to the v2 step that exercises it.

## Introduction

SelûneCraft v1 is a browser voxel sandbox. It is written in pure MoonBit 1.0 RC1 (`moonbitlang/core` only) with a raw WebGL2 renderer in `web/`. The world is 49 chunks (7 x 7 chunks of 16 x 48 x 16), so `112 x 48 x 112` = 602,112 voxels. It has 13 block IDs (`0 AIR` to `12 BEDROCK`, `src/world/blocks.mbt`). It is a creative-only sandbox: the player cannot take damage, has no inventory, and has an unlimited 9-slot hotbar of block types (`GAME-CONTRACT.md`, Package 2B).

There are two v1 evidence sources, and they do not describe the same build:

- `PLAYTEST-REPORT.md` (2026-11-28, seed 42) measured the build before the polish lane.
- The current source in `src/` and `web/` includes the polish lane. That lane fixed some playtest findings (eye-in-water test, BFS block light, glass pass, sprint, auto-step, `R` confirmation, Esc pause, 3 cave mouths, ridged terrain).

When the two disagree, the v1 column cites the current source and names the playtest finding it replaces.

How to read the matrix:

- **Minecraft (Java baseline)**: the behaviour of the reference game, in general terms. It is not a number-for-number target.
- **SelûneCraft v1**: what v1 does now, with a file or playtest citation. "absent" means v1 has no such feature.
- **SelûneCraft v2 target**: the behaviour that the v2 specification requires. The numbers come from `selunecraft-v2.md`.
- **Requirement**: the `SC2-xxx` ID that owns the feature. "none" means no v2 requirement covers it.
- **Scope**: `v2` (ships in v2) or `v3` (roadmap, no v2 requirement).

## 1. Game Modes & Core Survival Loop

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Game modes | Survival, Creative, Adventure, Spectator, Hardcore | absent. One implicit creative mode; `?mode=fly` only starts the player in flight (`web/main.js:113-114`) | `GameMode` enum `Survival` and `Creative`, chosen at world creation and saved | SC2-001 | v2 |
| Adventure, Spectator, Hardcore | yes | absent | not planned | none | v3 |
| Mode rules isolation | rules per mode | absent | only `src/survival` rule functions read the mode; renderer and physics do not branch on it | SC2-001 | v2 |
| Flight | Creative only, double-tap jump | `F` toggles flight in any state (`GAME-CONTRACT.md`, `step_player` fly mode) | Creative only, `F` double-tap; off in Survival | SC2-001 | v2 |
| Health | 20 points (10 hearts) | absent. `Player` has no health field (`GAME-CONTRACT.md`, Package 2B) | `Int` health in 0..20, every update through `@kernel.clamp_vital` | SC2-002 | v2 |
| Hunger | 20 points, saturation, exhaustion | absent | `Int` hunger in 0..20; drain 1 per 40 s of activity, doubled while sprinting | SC2-002 | v2 |
| Natural regeneration | regenerates at high hunger | absent | at hunger 18 or more, 1 health every 4 s | SC2-002 | v2 |
| Starvation | damage at hunger 0 | absent | 1 damage every 4 s at hunger 0; stops at 1 health (Moonmeadow difficulty) or 0 (Astral difficulty) | SC2-002 | v2 |
| Food values | per food item | absent | Glow-Mutton 6, Moonberry 2, Baked Starroot 5 | SC2-002 | v2 |
| Saturation | hidden second hunger bar | absent | not planned | none | v3 |
| Oxygen | 10 bubbles (300 ticks), drowning damage | absent. v1 has an eye-in-water test (`src/physics/physics.mbt:74,108`) for visuals only | 10 bubbles; drain 1/s while `floor(eyeY)` is `WATER`, refill 5/s in air; 2 damage/s at 0 | SC2-003 | v2 |
| Eye-in-water signal | camera test | playtest P0 item 2: veil used the feet block. Current source adds `eye_in_water` (`physics.mbt:74`) | the eye test drives oxygen, veil, fog and the audio low-pass filter | SC2-003 | v2 |
| Fall damage | 1 per block beyond 3 | absent | `max(0, floor(distance) - 3)`; landing in water resets distance to 0 | SC2-003 | v2 |
| Void | death below the world | absent. Player is clamped to `ARENA_MIN 1.0` and `ARENA_MAX 111.0` (`physics.mbt:53,56`) | invisible wall removed, edge fog fade within 8 blocks, void at `y < -16` (Creative: below `y = -64`) | SC2-004 | v2 |
| Death and item drop | drops inventory, respawn screen | absent | every non-empty slot becomes one item entity at the death position; death screen with cause and Respawn | SC2-004 | v2 |
| Respawn point | bed or world spawn | absent | top of the Moonstone Shrine plaza `(56.5, spawn_height(56, 56) + 0.1, 56.5)` with 20 health, 20 hunger, 10 oxygen | SC2-004 | v2 |
| Experience and levels | XP orbs, levels | absent | not planned | none | v3 |
| Beds and sleeping | skip night, set spawn | absent | not planned | none | v3 |

## 2. Inventory, Stacking & Containers

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Hotbar | 9 slots of items | 9 fixed block types, unlimited count: `[1, 2, 3, 8, 6, 7, 9, 10, 11]` (`GAME-CONTRACT.md`, `hotbar_block`) | slots `0..8` of a 36-slot inventory, real item counts | SC2-005 | v2 |
| Backpack | 27 slots | absent | slots `9..35` | SC2-005 | v2 |
| Slot model | item, count, damage, NBT | absent | `Empty` or `Stack(item : ItemId, count : Int, durability : Int)` | SC2-005 | v2 |
| Stack limits | 64 for most items, 1 for tools | absent | 64 for blocks and materials, 1 for tools | SC2-005 | v2 |
| Item conservation | implicit | absent | total count of each item kind is conserved over pickup, drop, split, merge and move; `merge_stacks` contract `result.0 + result.1 == a + b && result.0 <= max` | SC2-005, SC2-016 | v2 |
| Item pickup | walk over item entity | absent | within 1.5 blocks: first matching partial stack, then first empty slot; leftovers stay in the world | SC2-005 | v2 |
| Item drop | `Q` one, `Ctrl+Q` stack | absent | `Q` drops one, `Ctrl+Q` drops the stack | SC2-005 | v2 |
| Slot interaction | left, right, shift click | absent | left-click whole stack, right-click split half or place one, shift-click hotbar to backpack | SC2-005 | v2 |
| Item entity lifetime | 5 minutes | absent | despawn after 5 minutes | SC2-004 | v2 |
| Chest | 27 slots, double chest 54 | absent | Moonstone Chest (`BLOCK_CHEST`), 27 slots, `Map[BlockPos, Container]` in `src/survival`, saved in the world delta, contents dropped on break | SC2-006 | v2 |
| Chest conservation | implicit | absent | same stack operations as the inventory; Quint `inv_chest_conserved` | SC2-006, SC2-016 | v2 |
| Double chest, shulker box, ender chest, hopper | yes | absent | not planned | none | v3 |
| Armor and offhand slots | 4 armor, 1 offhand | absent | not planned | none | v3 |

## 3. Crafting, Smelting & Progression

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Hand crafting | 2x2 grid in the inventory | absent | 2x2 grid in the inventory screen | SC2-007 | v2 |
| Table crafting | 3x3 crafting table | absent | 3x3 grid at a placed Moonstone Crafting Table (`BLOCK_CRAFTING_TABLE`) | SC2-007 | v2 |
| Recipe model | shaped and shapeless, data-driven | absent | data in `src/survival/recipes.mbt`; shaped after trimming empty rows and columns, shapeless by multiset | SC2-007 | v2 |
| Atomic craft | consume inputs, give output | absent | consume exactly the inputs and add exactly the output in one step; refuse when no free slot | SC2-007 | v2 |
| Recipe count | hundreds | absent | at least 24: planks, sticks, crafting table, furnace, chest, torches, doors, and pickaxe, axe, shovel, sword for each of 4 tiers | SC2-007 | v2 |
| Recipe book UI | yes | absent | recipe book data exists; a browsable book UI is not required | SC2-007 | v2 |
| Tool tiers | Wood, Stone, Iron, Diamond, Netherite (plus Gold) | absent | 1 Wood (speed 2, durability 60), 2 Stone (4, 132), 3 Moonsteel (6, 251), 4 Silverfire (9, 1562) | SC2-007 | v2 |
| Furnace | input, fuel, output; 10 s per item | absent | Silverfire Furnace (`BLOCK_FURNACE`); `Idle -> Burning -> Idle`; 1 item per 10 s of burn; stops at a full 64-item output | SC2-008 | v2 |
| Fuel burn times | per fuel | absent | wood log 15 s, planks 15 s, stick 5 s, coal 80 s | SC2-008 | v2 |
| Smelting table | ores, sand, food | absent | raw iron to iron ingot, raw moonsteel to moonsteel ingot, iron ingot plus Tears Crystal shard to silverfire ingot (input slot used twice), sand to glass, cobblestone to stone, raw Glow-Mutton to Glow-Mutton | SC2-008 | v2 |
| Furnace persistence | runs while chunk loaded | absent | runs while its chunk is loaded and the game is not paused; progress saved | SC2-008, SC2-014 | v2 |
| Furnace kernel | none | absent | `furnace_tick` with `moon prove` contract; Quint `inv_furnace_bounded` | SC2-008, SC2-016 | v2 |
| Blast furnace, smoker, anvil, smithing table, brewing | yes | absent | not planned | none | v3 |
| Enchanting | enchanting table, books, lapis | absent | not planned | none | v3 |

## 4. Mining Hardness, Tool Tiers & Block Break Stages

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Break model | hold to break, time from hardness and tool | instant break on click; holding does not repeat (`PLAYTEST-REPORT.md` section 3 item 7; `mc_break` in `src/web/bridge.mbt:325`) | hold-to-break; required time = hardness / held tool speed | SC2-009 | v2 |
| Break progress state | per player | absent | `BreakProgress { pos, elapsed_ms, required_ms }` in `src/survival`; moving the crosshair off the block resets it | SC2-009 | v2 |
| Crack overlay | 10 stages | absent | 4 crack stages at 25 %, 50 %, 75 %, 100 %, drawn as atlas-tile decals on the target face | SC2-009 | v2 |
| Break particles | yes | present: 12-cube particle burst (`web/webgl.js:12`) | kept | SC2-009 (kept v1 behaviour) | v2 |
| Unbreakable blocks | bedrock | `block_is_breakable` excludes `BEDROCK` and `WATER` (`src/world/blocks.mbt:106-107`) | kept | SC2-009 | v2 |
| Block drops | per block loot table | absent. The broken block goes nowhere; the hotbar is unlimited | Stone to Cobblestone, Grass to Dirt, Coal ore to Coal, Iron ore to Raw Iron, Moonsteel ore to Raw Moonsteel, Tears Crystal to 1-3 Tears Shards, Leaves to a 5 % Moonberry chance, Glass to nothing | SC2-009 | v2 |
| Tier gating | wrong tier: slow, no drop | absent | 5 times as long and no drop when the block needs a higher tier | SC2-009 | v2 |
| Tool durability | -1 per block | absent | exactly -1 per broken block, never increases except through a crafted repair; tool removed at 0; `wear_tool` kernel; Quint `inv_durability_monotone` | SC2-009, SC2-016 | v2 |
| Placing consumes items | Survival only | absent. Placing never consumes (`mc_place`, `bridge.mbt:332`) | Survival consumes one item; Creative does not | SC2-001 | v2 |
| Silk Touch, Fortune, Efficiency | enchantments | absent | not planned | none | v3 |

## 5. World Generation, Biomes, Caves, Ores & Dynamic Blocks

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Determinism | same seed gives same world | `World::generate(seed : UInt64)` and `World::world_hash` (`GAME-CONTRACT.md`, Package 1) | identical voxels for identical 64-bit seeds; `world_hash` covers biomes and ores | SC2-010 | v2 |
| Biomes | dozens, climate noise | one temperate biome (`PLAYTEST-REPORT.md` section 4). Current source adds ridged relief (`src/world/world.mbt:512-543`) but no biome selection | Moonmeadow (height 12-24), Silverpine Highlands (20-46, snow above y = 38), Starlight Canyon (6-40, ridged) from 2D temperature and moisture noise | SC2-010 | v2 |
| Trees | per-biome species | one oak-like species on a 6-block grid with jitter (`PLAYTEST-REPORT.md` section 4) | Moonbirch with Poisson-disc spacing, tall Silverpine conifers, glowing cacti in the canyon | SC2-010 | v2 |
| Caves | carvers, noise caves, mouths | playtest: caves never reach the surface. Current source carves 3 hillside cave mouths (`world.mbt:569-626`) | 3D noise worms with at least 2 cave mouths per world | SC2-010 | v2 |
| Ores | coal, iron, gold, diamond and more, by depth | absent. No ore block IDs (`blocks.mbt:31-67`) | coal y 5-40, iron y 4-28, moonsteel y 2-14, Tears Crystal y 1-10 in clusters of 1-4 | SC2-010 | v2 |
| World size | infinite horizontal, y -64..320 | fixed `112 x 48 x 112`, 49 chunks, all loaded before play (`GAME-CONTRACT.md`) | unchanged in v2 | SC2-010 | v2 |
| Infinite chunk streaming | yes | absent | not in v2 | none | v3 |
| Block table size | about 1000 blocks | 13 IDs (`blocks.mbt:31-67`) | 32 IDs | SC2-011 | v2 |
| Flowing water | source plus 7 flowing levels | absent. Water is a static block (`BLOCK_WATER = 5`) | level nibble 0 = source, 1-7 flowing; spreads up to 7 blocks; at most 512 block updates per tick | SC2-011 | v2 |
| Lava | yes | absent | not planned | none | v3 |
| Gravity blocks | sand, gravel | absent | sand and Starlight sand fall 1 voxel per 50 ms tick as falling block entities | SC2-011 | v2 |
| Torches | light 14, face attached | absent | Torch, light 14, attaches to a face, cross-quad mesh | SC2-011 | v2 |
| Doors | 2 tall, open and closed | absent | Moonwood Door, 2 blocks tall, collision only when closed, thin-box mesh | SC2-011 | v2 |
| Glass translucency | translucent | playtest P0 item 1: drawn opaque. Current source has a separate glass pass (`web/webgl.js:385`, `u_passMode` 2) | kept | SC2-011 (kept v1 behaviour) | v2 |
| Structures and villages | villages, strongholds, temples | Moonstone Shrine only (`PLAYTEST-REPORT.md` section 4) | Moonstone Shrine kept as the respawn point | SC2-004 | v2 |
| Villages and generated structures | yes | absent | not planned | none | v3 |
| Nether and End dimensions | yes | absent | not planned | none | v3 |

## 6. Living Entities, AI & Combat

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Entity system | many entity types | absent. Only the `Player` struct exists (`GAME-CONTRACT.md`, Package 2B) | new package `src/entities`; fixed table of at most 64 mobs and 256 item entities | SC2-012 | v2 |
| Passive mobs | cows, sheep, pigs and more | absent | Moon-Wisp (floats, health 4, drops 1 Wisp Dust), Glow-Sheep (health 8, drops 1-2 raw Glow-Mutton and 1 Glow Wool) on lit grass | SC2-012 | v2 |
| Hostile mobs | zombies, skeletons, creepers, slimes and more | absent | Umbra-Slime (hops, splits once, health 8, attack 2, 1-2 Umbra Gel), Shadow-Stalker (pathfinds, health 20, attack 4, 0-2 Shade Bone); spawn at night on blocks with light below 8 | SC2-012 | v2 |
| Mob AI | goal selectors, pathfinding | absent | state machine `Idle`, `Wander`, `Flee`, `Chase`, `Attack`; A* over a 16-block radius, 256 nodes per mob per tick | SC2-012 | v2 |
| Sunlight burn | undead burn in daylight | absent | hostile mobs burn away at sunrise unless shaded | SC2-012 | v2 |
| Melee combat | damage, knockback, i-frames | absent | range 3 blocks; hand damage 1, +2 per sword tier; knockback 0.4 horizontal, 0.36 vertical; 500 ms invulnerability | SC2-012 | v2 |
| Spawn determinism | not deterministic | absent | spawns use the seeded RNG of the simulation step so `libs/sim` can replay a night | SC2-012 | v2 |
| Ranged combat, shields, armor | yes | absent | not planned | none | v3 |
| Breeding, taming, villagers, trading | yes | absent | not planned | none | v3 |
| Bosses (Ender Dragon, Wither) | yes | absent | not planned | none | v3 |

## 7. Dynamic Day/Night Cycle & Lunar Phases

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Day length | 20 minutes (24000 ticks) | toggle between noon (`tod 0.25`) and Astral Midnight (`tod 0.75`) through `mc_set_time` (`bridge.mbt:318`); `?tod=` also has a dusk preset (`web/main.js:108-112`) | continuous `tod` at 1/24000 per tick, 20 real minutes per day | SC2-013 | v2 |
| Moon phases | 8 phases, affect slime spawns | one fixed crescent moon (`PLAYTEST-REPORT.md` section 2, Sky) | 8 Selûne lunar phases, +1 each midnight, from New Moon (night brightness 0.15, hostile spawn x1.5) to Full Selûne (0.45, x0.5) | SC2-013 | v2 |
| Block light | 0-15 flood fill | playtest P0 item 3: emissives lit only their own faces. Current source has BFS `block_light` 0..15 (`src/world/world.mbt:11-37`) | 4-bit BFS from torches, lanterns and Tears Crystal from 15, -1 per voxel, in `src/world/light.mbt` | SC2-013 | v2 |
| Sky light | 0-15 channel | absent. One ambient colour by time (`PLAYTEST-REPORT.md` section 2, Lighting) | second 4-bit sky light channel | SC2-013 | v2 |
| Relight scope | per section | current source relights on edit (`world.mbt`) | only the touched chunk and its neighbours | SC2-013 | v2 |
| Vertex light attribute | per vertex | current source already packs 10 floats per vertex with a block light float (`src/mesher/mesher.mbt:2,335`) | 11-float stride: adds a `sky_light` float | SC2-013 | v2 |
| Weather (rain, snow, thunder) | yes | absent | not planned | none | v3 |
| Shadows and clouds | clouds; shadows in shader packs | absent (`PLAYTEST-REPORT.md` section 2) | not required | none | v3 |

## 8. Persistence & World Management

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Save format | Anvil region files, NBT | absent. No save; seed comes from `?seed=` (default 42, `web/main.js:106-107`); no `localStorage` use in `web/*.js` | JSON `selunecraft-save/2`: `{schema, seed, mode, tod, lunar_phase, player, inventory, containers, furnaces, entities, voxel_delta}` | SC2-014 | v2 |
| Delta encoding | full chunks | absent | `voxel_delta` is a sorted array of `[index, id, meta]` relative to `World::generate(seed)`; an unedited world saves in under 2 KiB | SC2-014 | v2 |
| Round-trip determinism | not guaranteed | absent | loading the delta onto the same seed reproduces an identical `world_hash` | SC2-014 | v2 |
| Autosave | every 5 minutes | absent | every 60 s and on `visibilitychange` | SC2-014 | v2 |
| Export and import | copy the world folder | absent | download and upload `.selunecraft.json` | SC2-014 | v2 |
| World creation screen | seed, mode, options | launcher with URL parameters `?seed=&tod=&mode=&bench=&autostart=` (`web/main.js:7,101`) | 4 seed presets (Shrine Vista, Highland Ridge, Canyon Depths, Random) and a mode choice | SC2-014 | v2 |
| Pause menu and settings | full options screen | Esc pause overlay with mouse sensitivity and invert Y (`web/main.js:196-198,857`) | Resume, Settings (sensitivity, invert Y, field of view, render distance, master, music, ambience, effects volume), Save, Quit to Title | SC2-014 | v2 |
| World reset key | none | playtest section 3 item 5: `R` reset with no confirmation. Current source has a 2-second confirmation toast (`web/main.js:200-201`) | `R` never regenerates without confirmation | SC2-014 | v2 |
| Multiple named worlds | yes | absent | not required | none | v3 |
| Inventory and crafting UI | inventory, table, furnace, chest screens | absent | inventory screen with the 2x2 grid, crafting table, furnace and chest screens | SC2-005 to SC2-008 | v2 |
| Multiplayer server and networking | yes | absent | not planned | none | v3 |

## 9. Studio Audio Engineering (ElevenLabs SFX v3 + Music v2.5)

v1 audio is procedural Web Audio in `web/audio.js`. It uses noise buffers and oscillators and loads no sample files (`web/audio.js` header). The current source plays break, place, splash, land, step, slot tick and a day/night chime (`audio.js:218-309`). It also has a wind bed and a two-oscillator shrine hum (`audio.js:89-136`) and a master low-pass filter for underwater. The playtest (section 5) found no ambient bed and no low-pass filter; those findings describe the build before the polish lane.

v2 replaces this with sample playback from the cue sheet `games/selunecraft/audio-cue-sheet.json`. The cue sheet has 23 cues:

- 2 music beds, `music_day_meadow.mp3` and `music_astral_midnight.mp3`, through `POST /v1/music`, model `music_v2_5`, `force_instrumental: true`, `30000` ms.
- 3 looping ambience beds, `amb_wind_meadow`, `amb_cave_depths` and `amb_shrine_hum`, through `POST /v1/sound-generation`, model `eleven_text_to_sound_v3`, `loop: true`.
- 18 one-shot SFX, `step_grass`, `step_stone`, `step_sand`, `step_water`, `mine_stone`, `mine_wood`, `mine_crystal`, `place_block`, `craft_anvil`, `smelt_fire`, `splash_water`, `hurt_impact`, `eat_food`, `mob_slime`, `mob_stalker`, `shrine_chime`, `ui_click` and `chest_open`, through `POST /v1/sound-generation`, model `eleven_text_to_sound_v3`.

The brief asked for "18-22 cues" and "15 SFX", but it named 18 SFX. v2 ships all 23 named cues, because the game code refers to each file by name. `games/selunecraft/tools/generate_audio_elevenlabs.py` reads the cue sheet, normalises each file to its `target_lufs` and writes `web/audio/manifest.json`.

| Feature | Minecraft (Java baseline) | SelûneCraft v1 (evidence) | SelûneCraft v2 target | Requirement | Scope |
| --- | --- | --- | --- | --- | --- |
| Sound source | recorded samples | procedural noise and oscillators, no files (`web/audio.js`) | 23 ElevenLabs cues from `audio-cue-sheet.json` | SC2-015 | v2 |
| Music | C418 and later tracks, played at random | absent | 2 instrumental beds (day, midnight), 4 s crossfade at dusk and dawn | SC2-015 | v2 |
| Ambience | cave ambience, biome sounds | procedural wind bed and shrine hum (`audio.js:89-136`) | `amb_wind_meadow`, `amb_cave_depths`, `amb_shrine_hum` loops | SC2-015 | v2 |
| Footsteps | per block material | one procedural step, throttled (`audio.js:285`) | `step_grass`, `step_stone`, `step_sand` or `step_water` from the block under the feet, every 0.45 blocks, playback rate 0.92-1.08 | SC2-015 | v2 |
| Mining and placing | per material | procedural break filtered per block family, place (`audio.js:218,247`) | `mine_stone`, `mine_wood`, `mine_crystal`, `place_block` | SC2-015 | v2 |
| Crafting, smelting, containers | yes | absent | `craft_anvil`, `smelt_fire`, `chest_open` | SC2-015 | v2 |
| Damage, eating, water | yes | procedural splash and land (`audio.js:260,278`) | `hurt_impact`, `eat_food`, `splash_water` | SC2-015 | v2 |
| Mob sounds | per mob | absent | `mob_slime`, `mob_stalker` | SC2-015 | v2 |
| UI and shrine | click sounds | procedural slot tick and day/night chime (`audio.js:304,309`) | `ui_click`, `shrine_chime` | SC2-015 | v2 |
| Buses and volume | master, music, blocks, hostile and more | one master gain (`audio.js` `_buildMasterBus`) | music, ambience and SFX buses, each cue at its `target_lufs` | SC2-015 | v2 |
| Positional audio | 3D attenuation | absent (`PLAYTEST-REPORT.md` section 5) | `PannerNode` for each spatial cue, panned by listener position | SC2-015 | v2 |
| Underwater filter | muffled underwater | master low-pass from the eye signal (`audio.js` `_buildMasterBus`) | `BiquadFilter` low-pass at 800 Hz while the eye is in water, after the buses | SC2-015 | v2 |
| Mixer chain | engine internal | `source -> masterFilter -> masterGain` | `source -> (PannerNode) -> bus gain -> low-pass -> DynamicsCompressor -> master gain -> destination` | SC2-015 | v2 |

## 10. Formal & Selûne Framework Coverage Matrix

This matrix maps each Selûne library to one concrete step of the v2 implementation. v2 artifacts referred to here:

- `src/survival/kernel/`: pure integer arithmetic with `moon prove` contracts: `clamp_vital`, `apply_damage`, `apply_food`, `merge_stacks`, `split_stack`, `wear_tool`, `furnace_tick`, `transfer`.
- `src/survival/`: game modes, vitals, inventory, containers, recipes, furnace, break progress.
- `src/entities/`: mob and item entity table, AI, spawning, combat.
- `held_out_tests/`: immutable acceptance suite with packages `survival`, `inventory`, `crafting`, `mining`, `worldgen`, `entities`, `sky`, `persistence`.
- `spec/survival_crafting.qnt`: Quint model with invariants `inv_items_conserved`, `inv_vitals_bounded`, `inv_durability_monotone`, `inv_chest_conserved`, `inv_furnace_bounded`, `inv_capacity`, `inv_all`; witness `wit_crafted_and_smelted`; mutants `spec/mutants/duplicating_chest.qnt` and `spec/mutants/unclamped_damage.qnt`.
- `obligations.mars`: MARS 1.0 obligation ledger (Level 1 Quint, Level 2 Veil/Lean, Level 3 `moon prove`).
- `llm-wiki/` and `SIM.md`: project knowledge base and self-improvement memory.

| Library | Capability | v2 package or artifact that exercises it | Concrete step in the v2 implementation | Evidence it produces | Status before implementation |
| --- | --- | --- | --- | --- | --- |
| `libs/toolchain` | toolchain pin and digest (`toolchain.lock`, `ToolchainDigest`) | whole `games/selunecraft` module | pin MoonBit 1.0 RC1, Quint 0.35.0 and Lean 4.35.0 before the first lane; record the digest in every evidence record | `tc:sha256:` digest in each evidence record | not yet exercised |
| `libs/syntax` | MoonBit parser and syntax queries | `src/survival/`, `src/survival/kernel/`, `src/entities/` | parse each new package to find `moon prove` contract sites and public functions | parser-extracted symbol tables | not yet exercised |
| `libs/identity` | `LogicalDefId`, `InterfaceDigest`, `BodyDigest`, `ClosureDigest` | the 8 kernel functions in `src/survival/kernel/` | give each kernel function a stable ID and closure digest so MARS obligations bind to exact definitions | `def:` IDs and `cl:sha256:` digests | not yet exercised |
| `libs/facts` | `moonbit-source-facts/1` store, 8 provenance classes | `src/survival/`, `src/entities/`, `obligations.mars` | load definitions, `CALLS`, `SPECIFIED_BY` (SC2 IDs) and `CREATES_OBLIGATION` edges into the fact store | fact snapshot with provenance per fact | not yet exercised |
| `libs/export` | OGS 1.1.0 ontology export (also Cypher, SCIP) | fact store of the v2 module | export the v2 fact graph as OGS 1.1.0 for review | OGS 1.1.0 document | not yet exercised |
| `libs/edit` | structured `EditOp` plans with a read set | every implementation lane | submit each change as an `EditPlan { base, operations, read_set }` (for example `ReplaceBody` on `merge_stacks`) instead of free text edits | edit plan and op log | not yet exercised |
| `libs/evidence` | `moonbit-evidence/1` records, 10-value status vocabulary | `held_out_tests/`, Quint runs, `moon prove` runs | write one record per test run, Quint simulation, mutant run and proof attempt, bound to the candidate closure | evidence records with status `passed`, `failed`, `proved`, `counterexample` and so on | not yet exercised |
| `libs/cache` | evidence cache keyed by closure digest | kernel and `held_out_tests/` | reuse a test or proof result when the closure digest of the kernel function did not change | cache hits and misses per candidate | not yet exercised |
| `libs/validate` | `bwrap` sandbox validation | `held_out_tests/`, `moon test`, `quint run` | run the held-out suite and the Quint checks in a `bwrap` sandbox with no write access to the suite | sandboxed run results with exit codes | not yet exercised |
| `libs/queue` | speculative read-set merge and replay | parallel lanes for `src/survival/`, `src/entities/`, `src/world/` | merge candidates whose read sets match the head; replay a candidate whose read set went stale (for example two lanes editing `blocks.mbt` for 32 block IDs) | commit or replay decisions under the 5 commit invariants | not yet exercised |
| `libs/cells` | isolated worktree cells | each implementation lane | give each lane its own worktree cell; collect and converge the cells into one candidate | cell registry and convergence records | not yet exercised |
| `libs/sim` | deterministic seeded simulation (PRNG, ITF traces) | `src/entities/` spawning, `src/world/` generation, furnace ticks | replay a full night of mob spawns from one seed; compare generator output for identical seeds; replay Quint ITF traces against the kernel | replay traces and metrics; equal `world_hash` values | not yet exercised |
| `libs/policy` | `held_out_tests` weakening guard | `held_out_tests/` | refuse any candidate that edits, deletes or weakens a file under `held_out_tests/` (`is_held_out_path`) | policy verdict per candidate | not yet exercised |
| `libs/context` | bounded `moonbit-context-pack/1` packs | every lane brief | build one pack per lane task (for example SC2-009 mining) with dependencies, tests and obligations, and exclude `held_out_tests/` | `ctx:sha256:` pack IDs with limits and exclusions | not yet exercised |
| `libs/knowledge`, `llm-wiki/`, `SIM.md` | knowledge layer, wiki pages, self-improvement memory | `llm-wiki/` and `SIM.md` | ingest the v2 spec and this file into the wiki; log root causes and predicted and observed outcomes in `SIM.md` after each lane | wiki pages, log entries, SIM records | not yet exercised |
| `libs/mars` | MARS 1.0 checker and emitter; Quint 0.35.0 (Level 1); Veil 2.0 and Lean 4.35.0 (Level 2); `moon prove` (Level 3) | `obligations.mars`, `spec/survival_crafting.qnt`, `spec/mutants/`, `src/survival/kernel/` | check the ledger with `mars1 check`; run Quint simulation with `wit_crafted_and_smelted`; run both mutants and expect violations; discharge the 8 kernel obligations with `moon prove`; attempt Level 2 inductive proofs over `survival_crafting.ir.json` | MARS check result, Quint results, mutant counterexamples, `moon prove` results | spec only |
| `libs/cli` | `agentic` CLI (`context build`, `propose`, `validate`, `commit`, `evidence` and others) | lane workflow | drive each lane through `agentic context build`, `agentic propose`, `agentic validate`, `agentic commit` | CLI transcripts and returned IDs | not yet exercised |
| `libs/mcp` | stateless MCP 2026-07-28 tool catalog | lane workflow for non-CLI agents | expose the same `agentic` operations to model lanes through stateless MCP calls | MCP request and response logs | not yet exercised |

## v2 Shipped Scope

All v2 items fit in pure MoonBit 1.0 RC1 with `moonbitlang/core`, a WebGL2 renderer and Web Audio in the browser.

- Survival and Creative modes with separate damage, hunger, drop, consumption and flight rules (SC2-001).
- Health and hunger in 0..20, regeneration, starvation and 3 food items (SC2-002).
- Oxygen of 10 bubbles from the eye test, drowning, fall damage beyond 3 blocks (SC2-003).
- Void below `y = -16`, death with item drops, respawn at the Moonstone Shrine (SC2-004).
- 36-slot inventory (9 hotbar, 27 backpack), stack 64, tools stack 1, pickup and drop (SC2-005).
- Moonstone Chest with 27 slots, saved per block position (SC2-006).
- 2x2 and 3x3 crafting, at least 24 recipes, 4 tool tiers (SC2-007).
- Silverfire Furnace with fuel times and the smelting table (SC2-008).
- Hold-to-break mining, 4 crack stages, tier-gated drops, durability (SC2-009).
- 3 biomes, cave mouths and 4 ore bands in the fixed `112 x 48 x 112` world (SC2-010).
- Flowing water, gravity sand, torches, doors and the 3 functional blocks; 32 block IDs (SC2-011).
- 4 mobs, AI state machine, A* pathfinding, melee combat and loot (SC2-012).
- 20-minute day, 8 lunar phases, block light and sky light (SC2-013).
- `selunecraft-save/2` delta saves to `localStorage` and files, seed presets, pause and settings menu (SC2-014).
- 23 ElevenLabs cues through a 3-bus mixer with panning, crossfade and an underwater low-pass (SC2-015).
- Verified kernel, Quint model with 2 mutants, MARS ledger, and every Selûne library exercised (SC2-016).

## v3 Roadmap

These items have no v2 requirement.

- Multiplayer networking (server, client prediction, sync of world and entities).
- Nether and End dimensions, portals, bosses.
- Redstone circuits and powered blocks.
- Infinite chunk streaming beyond the fixed 49-chunk world, and the taller Minecraft height range.
- Enchanting, anvils, brewing, smithing.
- Villages, villagers, trading and other generated structures.
- Armor, shields, ranged weapons, offhand slot.
- Experience, saturation, beds and sleeping.
- Lava, weather, clouds and shadows.
- Breeding and taming.
- Adventure, Spectator and Hardcore modes; multiple named worlds.

## Honesty notes

- Nothing in v2 is implemented yet. `src/survival/`, `src/survival/kernel/`, `src/entities/` and `held_out_tests/` do not exist. `audio-cue-sheet.json` exists and lists the 23 cue IDs above, but no audio file has been generated. `obligations.mars` was not present in `games/selunecraft/` when this file was written.
- The acceptance checks of SC2-001 to SC2-015 run the held-out suite. They fail until the suite and the code land. That is the intended state.
- Level 2 (Veil 2.0 and Lean 4.35.0 inductive proofs of the model invariants) is open. Level 3 (`moon prove` for the 8 kernel functions) is open. No row in section 10 has produced evidence yet.
- Some v1 cells cite the current source, which includes polish-lane fixes that the playtest did not measure (eye-in-water, block light, glass pass, cave mouths, `R` confirmation, Esc pause, procedural ambience). Those fixes have no playtest evidence yet.
- SC2-008 furnace conservation is checked as part of `inv_items_conserved`, and the furnace slot and timer ranges as `inv_furnace_bounded` in `spec/survival_crafting.qnt`.
