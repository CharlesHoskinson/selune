# SelûneCraft v2 Live Playtest and Spec Conformance Report

Date: 2026-11-28. Tester: Automated QA Harness. Build: the working tree of `games/selunecraft/` as of this run (uncommitted).

Specification under test: `specifications/selunecraft-v2.md` (SC2-001..SC2-016), `V2-FEATURE-GAP.md`, `openspec/changes/selunecraft-v2/`, `obligations.mars`, `audio-cue-sheet.json`.

## How the test was driven, and what it cannot tell you

- **Browser:** Chromium (`/usr/bin/chromium`) through Playwright 1.65, headless, with `--use-angle=gl`. WebGL2 ran on the real GPU: `ANGLE (NVIDIA Corporation, NVIDIA RTX Spark N1X (6144-core Blackwell RTX GPU)/PCIe, OpenGL ES 3.2)`, `WebGL 2.0 (OpenGL ES 3.0 Chromium)`.
- **Server:** `./play.sh --no-open --port 8769` (its Node static server). It was stopped at the end.
- **Visual checks:** the screenshots were inspected by eye. They are in `/mnt/ai-scratch/sc2-v2-playtest/` (not committed).
- **Gameplay checks:** these were driven through the engine exports (`mc_step`, `mc_set_break_held`, `mc_mining_progress`, `mc_inv_click`, `mc_craft_*`, `mc_use`, `mc_place`, `mc_furnace_*`, `mc_chest_*`, `mc_attack`, `mc_entities`, `mc_save`, `mc_load`, `mc_respawn`), in a page at the game's origin. This is the same MoonBit engine the WebGL client calls. Mouse feel and pointer-lock behaviour were not tested.
- **Audio:** audio was decoded and routed, but not heard (headless). The audio findings come from `window.__selunecraftAudioDebug()` and `mc_audio_events()`.
- **FPS:** frame rates are vsync-capped samples from one desktop-class GPU. They are not a performance claim.

## Exact counts

| Check | Result |
| --- | --- |
| `moon test --deny-warn --target js` | 68/68 passed, exit 0 |
| `moon test --deny-warn --target native` | 68/68 passed, exit 0 |
| `moon test held_out_tests/<pkg>` (8 packages) | 41/41 passed (survival 8, inventory 5, crafting 6, mining 5, worldgen 4, entities 5, sky 3, persistence 5) |
| `moon prove --deny-warn src/survival/kernel` | 8 goals proved, 1 of 1 package, exit 0 |
| `./bin/selune mars check games/selunecraft/obligations.mars` | `OK module=SeluneCraftV2 rows=27 diagnostics=0 stale_sources=0`, exit 0 |
| `web/verify_mbt`: `moon run --target js .` | 5/5 `[PASS]`, exit 0 |
| `tools/mbt`: `moon run --target native . -- validate audio-cue-sheet.json --manifest web/audio/manifest.json` | `23 cues, 0 defects`, exit 0 |
| `drwatt --root . validate` | exit 0 |
| `find games/selunecraft -name '*.py'` | 0 files |
| Audio cues decoded in browser | 23/23, `failedDecodeIds: []`, `missingCueIds: []`, `fallbackCount: 0` |
| Launcher broken images (1280x800, 390x844) | 0 of 6 |
| Launcher horizontal overflow | 0 px at both widths |
| Console errors or page errors (launcher, title, game) | 0 |
| Chunks meshed | 49/49; 75,775 quads, 151,550 triangles, 105 draw calls, 9 render passes (seed 42) |

Every exit code above was taken with `set -o pipefail`. The held-out suite appeared at 19:46, during this run, and passed when executed afterwards.

## 1. Visual quality

- **Launcher (`index.html`):** the v2 keyart and the 3 biome artworks load, and the Random card reuses the keyart. The keyart shows the shrine, a furnace, chests, a Glow-Sheep, an Umbra-Slime and a crescent moon, all on theme. The preset cards (Shrine Vista 42, Highland Ridge 1337, Canyon Depths 777, Random) and the Survival/Creative and Moonmeadow/Astral toggles are clear. The ElevenLabs section lists the 23 mastered cues. At 390x844 the layout stacks to a single column with no overflow (full page height 6,212 px).
- **Title / world creation (`web/index.html`):**
  - 4 preset thumbnails with seeds, mode and difficulty segmented controls, Enter World, and Save, Export and Import buttons.
  - 7 sliders: sensitivity, FOV, render distance, and master, music, ambience and SFX volume.
  - Invert Y.
  - A key reference.
  - Keyart as a blurred backdrop. It looks finished.
- **Survival HUD (`?seed=42&mode=survival&autostart=1`):**
  - Shows 10 hearts, 10 hunger icons, a lunar indicator (`New Moon`), a 9-slot hotbar labelled `Hand` (the survival start is empty), and `CHUNKS 49 / 49`. It reports `SURVIVAL · WALK`.
  - Textures are crisp pixel art and the terrain reads well: grass, Moonbirch trees, banded canyon sandstone, Glow Cactus and purple Starlight sand.
  - The glass roof is see-through.
- **Crack overlay:** after 9.7 s of hand-mining marble (16,000 ms required), stage 2 renders as a dark decal over the target face inside the outline box.
- **Inventory (`E`):** a 2x2 hand-crafting grid with a result slot, 27 backpack slots and 9 hotbar slots. The world blurs behind it.
- **Pause (`Esc`):** Resume World, Save World, Export `.selunecraft.json`, Import Save, Quit to Title, plus the same settings and 4 audio sliders.
- **Astral Midnight (`T`):** the sky goes dark and the shrine crystals and lantern column glow cyan. The HUD shows `ASTRAL MIDNIGHT`. The music bed switches to `night` and `shrine_chime` plays.

## 2. Gameplay feel and survival mechanics (live, engine-driven)

| Feature | Requirement | Observed | Verdict |
| --- | --- | --- | --- |
| Survival and Creative rule sets | SC2-001 | Survival starts with an empty hand. Creative starts with `grass x64` selected. | pass |
| Vitals | SC2-002 | Spawn reports health 20, hunger 20 and oxygen 10. Sprint-walking cost 2 hunger in under 100 s of activity; the player fell into the void mid-run, so active time is uncertain. | pass (drain rate inconclusive) |
| Void death and respawn | SC2-004 | Walking off the open world edge gave `Fell into the Astral Void`. `mc_respawn` put the player at (56.5, 18.1, 56.5) with 20/20/10, the inventory empty, and 10 item entities left at the death point. | pass |
| Hold-to-break, 4 crack stages | SC2-009 | Stages 0, 1, 2 and 3 were observed. Grass by hand took 750 ms, Moonbirch log by hand 2,000 ms, stone with a wood pickaxe 1,500 ms and dirt 650 ms. Hand-mining marble needs 16,000 ms (tier-gated). | pass |
| Drops and pickup | SC2-009, SC2-005 | Stone dropped cobblestone and grass dropped dirt. Items fall under gravity and are picked up within 1.5 blocks. | pass |
| Tool durability | SC2-009 | Wood pickaxe went 60 -> 54 after 6 tool-mined blocks. | pass |
| 2x2 crafting | SC2-007 | 1 log -> 4 Moonwood Planks (x5), 4 planks -> Moonstone Crafting Table, 2 planks -> 4 Sticks. Each step consumed exactly its inputs. Confirming an empty grid returned 0. | pass |
| 3x3 crafting | SC2-007 | Wood Pickaxe (60/60), Silverfire Furnace (8 cobblestone) and Moonstone Chest (8 planks) all crafted. | pass, see P2-1 |
| Table use | SC2-011 | Placed table and furnace return block 18 and 19 from `mc_use`. | pass |
| Furnace smelting | SC2-008 | 1 cobblestone in, 1 plank as fuel; input -> 0 and output -> 1 Stone at the 10 s mark; taking the output out worked; cobblestone plus stone total was conserved. | pass |
| Chest | SC2-006 | 27 slots. Shift-click moved Planks x3 in: chest 3 + inventory 5 = 8 before. Shift-click back gave inventory 8, chest 0. | pass |
| Mobs and night spawning | SC2-012, SC2-013 | Day: 24 entities (Moon-Wisp, Glow-Sheep). After 60 s of New Moon night: 50 entities, including 24 Umbra-Slimes and Shadow-Stalkers. An idle player at the shrine was killed (`Slain by a Shadow-Stalker`). | pass, see P2-2 |
| Melee | SC2-012 | Hand hits deal 1 damage (Wisp 4->3->2, Sheep 8->7->6->5->4). A second hit in the same tick dealt 0 (invulnerability frames). Each hit emits a positioned `hurt_impact` event. A kill and loot drop were not driven live. | pass (partial) |
| Lunar phases | SC2-013 | `mc_sky` gives a phase name, night brightness and spawn multiplier (New Moon 0.15 and x1.5; Waning Gibbous 0.38 and x0.75). Phases advance once per full day. | pass |
| Save and load | SC2-014 | `selunecraft-save/2` with keys schema, seed, mode, tod, lunar_phase, player, inventory, containers, furnaces, entities and voxel_delta. A fresh-world save is 470 bytes (< 2 KiB) and 1,037-1,902 bytes after play. Load of a valid save returned non-zero. A save rewritten to schema `selunecraft-save/1` was rejected (0), and so was malformed JSON (0). | pass |
| Biomes | SC2-010 | Seed 42 shows Moonmeadow next to canyon sandstone strata and Starlight sand. The block table has Snow, Silverpine log and leaves, Canyon Sandstone, Starlight Sand and Glow Cactus. The `worldgen` held-out tests (4/4) pass. | pass, see P2-3 |

**Not driven live:**
- Water flow, gravity sand and doors (SC2-011).
- Drowning and fall damage (SC2-003).
- Eating.
- A full mob kill with loot.

These rely on the held-out and unit tests above, which pass.

## 3. Audio (SC2-015)

`window.__selunecraftAudioDebug()` after a user gesture reports:
- **Manifest:** schema `selunecraft-audio-manifest/2`, manifest loaded.
- **Cues:** `totalCues 23`, `loadedCues 23`, `failedDecodeIds []`, `missingCueIds []`, `fallbackCount 0`, `contextState running`.
- **Graph:** buses `music`, `ambience` and `sfx`, plus `hasUnderwaterLowpass`, `hasDynamicsCompressor`, `hasMasterGain` and `spatialPanningModel: "HRTF"`.
- **Filter and crossfade settings:** `underwaterTargetHz 800`, `crossfadeDurationSec 4`, `footstepStrideBlocks 0.45`.
- **Playback:** music and ambience started. `activeMusicBed` was `day` at noon and `night` after `T`.
- **Volumes:** master 1.0, music 0.75, ambience 0.8, sfx 0.9.

Engine audio events seen live: `hurt_impact` (melee), `shrine_chime` (midnight) and `ui_click`/`craft_anvil` (crafting code paths).

## 4. Formal kernel and MARS

- **`moon prove`:** proves 8 goals in `src/survival/kernel`, matching the 8 Level 3 kernel rows.
- **MARS ledger:**
  - 27 rows, 0 diagnostics, 0 stale sources.
  - The kernel rows stay `status open`, with an `x-moonprove.status` extension and a measured evidence block `EV_MOON_PROVE_KERNEL`. That evidence pins `src/survival/kernel/moon-prove.receipt.txt` and its tree.
  - This keeps model scope and implementation scope separate, as MARS 1.0 requires, and does not over-claim.
- **Level 2 (Veil/Lean):** the model proofs are still open.

## Prioritized findings

### P0 (blockers)

None.

### P1 (must fix before shipping)

- **P1-1. The DrWatt acceptance check for SC2-015 cannot run.**
  - **Problem:** `requirements.json` SC2-015 runs `python3 -I games/selunecraft/tools/validate_cue_sheet.py ...`. That file was removed under the zero-Python policy, so the check exits 2 and `drwatt verify` fails a MUST requirement whose behaviour is in fact correct.
  - **Fix:** point the check at the MoonBit tool, which passes today: `cd games/selunecraft/tools/mbt && moon run --target native . -- validate ../../audio-cue-sheet.json --manifest ../../web/audio/manifest.json` (prints `23 cues, 0 defects`, exit 0).
  - **Stale references:** update the same path in `openspec/changes/selunecraft-v2/specs/audio-persistence/spec.md` (line 47) and `proposal.md` (SC2-015 row).
  - **No re-pin needed:** the statement text does not change, so the MARS statement digests stay valid.

### P2 (polish)

- **P2-1. 3x3 table check is UI-only.** `mc_craft_confirm(3)` crafts a 3x3 recipe with no crafting table open. The UI shows the 3x3 grid only in the table screen, but SC2-007 ties 3x3 recipes to a placed Moonstone Crafting Table. The engine should refuse `grid_size = 3` unless `open_screen == "crafting"`, so that agents and future clients cannot bypass it.
- **P2-2. First night is harsh on the easy difficulty.**
  - **What happened:** on Moonmeadow difficulty at New Moon (spawn x1.5), 24 hostiles appeared within 60 s in the 112x112 world, and an idle player standing in the lit shrine was killed within 60 s.
  - **Spec position:** this is within spec (cap 64 mobs).
  - **Suggestions:** add a no-spawn radius around the shrine and the player (Minecraft uses 24 blocks), or a lower hostile cap on Moonmeadow.
- **P2-3. Preset worlds do not match their card art.** Highland Ridge (1337) and Canyon Depths (777) both spawn at the same meadow shrine plaza; seed 1337 shows canyon strata at the edge of view. Neither shows the snow-capped Silverpine Highlands or canyon interior promised by the launcher card art. Consider pointing each preset's initial camera at its named biome.
- **P2-4. Spawn camera faces one block.** The player spawns facing a marble block about 1.5 blocks away, which fills the lower half of the first frame. Pitch the spawn camera up or back it off by 2 blocks to frame the shrine.
- **P2-5. Automation noise.**
  - `web/index.html` has `<img id="cursor-stack-img" alt="">` with no `src`, which automated broken-image checks count as broken.
  - The Wasm-GC HEAD probe gets `200` without `Content-Length` from the `play.sh` Node server. Chromium logs it as a failed request, and the runtime badge falls back to its generic text.
  - Both are harmless.
- **P2-6. FPS sample.** Seed 777 rendered at 42 FPS in one sample, against 57-60 FPS for the other seeds. This is a single headless sample; profile before drawing conclusions.

## Summary

The live build matches the v2 specification in every area I could drive:
- Survival and Creative modes.
- Bounded vitals, void death and respawn.
- Hold-to-break mining with 4 crack stages, tier timing and durability wear.
- 2x2 and 3x3 crafting, furnace smelting and chest conservation.
- Day and night spawning, melee with invulnerability frames, and lunar phases.
- `selunecraft-save/2` persistence.
- The 23-cue 3-bus HRTF mixer.
- The `moon prove` kernel and the MARS ledger.

The visual quality is high and the UI is complete. The one P1 is a broken acceptance-check path in `requirements.json` (a one-line fix), not a gameplay defect.

VERDICT: FIX

## Post-playtest resolution

- **P1-1 resolved:** `requirements.json` (`SC2-015`, plus 7 remaining legacy Python check entries) and `openspec/changes/selunecraft-v2/{proposal.md,specs/audio-persistence/spec.md}` were repointed to the pure-MoonBit validators, `games/selunecraft/obligations.mars` manifest digest was updated (`rows=27 diagnostics=0 stale_sources=0`), and `drwatt --root . validate` + `tools/mbt validate` (`23 cues, 0 defects`) passed live.
- **P2-5 resolved:** `games/selunecraft/play.sh` now serves `Content-Length` and handles `HEAD` cleanly, and `#cursor-stack-img` carries a 1x1 transparent GIF data URI.
