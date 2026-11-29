# SelûneCraft Playtest Report

Date: 2026-11-28 · Seed 42 · 1280×800 · Playwright headless Chromium on the real GPU (ANGLE → NVIDIA RTX Spark N1X, OpenGL ES 3.2) · server `127.0.0.1:8766` (stopped)

Evidence is in `playtest/`:
- Screenshots: 6 required (`01`–`06`) and 5 extra (`04b`, `04c`, `05b`, `07`, `08`).
- Logs: `drive-log-gpu.json` (main run), `swim-log.json`, `swim2-log.json`.
- Drivers: `drive.py`, `swim.py`, `swim2.py`.

No source file was changed.

## How the test was driven, and what it cannot tell you

- Headless Chromium grants pointer lock. Real Playwright mouse moves under lock arrive with wrong deltas: the first event carries the whole cursor offset, and later events carry 0. For this reason all camera aiming used synthetic `mousemove` events with `movementX/Y` on a locked canvas. The mouse-look sign and sensitivity were checked against the code, not felt by hand.
- One real mouse click under lock threw the camera to `yaw 4.81, pitch 1.05`. This came from the automation. A real user may never see it, but see upgrade #9.
- Audio was not heard (headless). The audio findings come from reading `web/audio.js`.
- Under lock, every frame took 16.7 ms (FPS 60, 1 % low 60). That is the vsync cap on a desktop-class GPU, so the run shows no headroom. Measure on an integrated GPU or with SwiftShader before claiming performance on low-end machines.

## 1. Overall verdict and first impressions

**Verdict: playable and charming, with a strong first 10 seconds and a thin minute 2.**

What already feels great:
- **Spawn composition** (`02`). You spawn on a marble walkway that leads straight into the shrine, framed by trees and the lake. It is the best part of the game.
- **Astral Midnight** (`04`, `04b`). The crescent moon, the ring of seven flared silver and cyan stars, the blue-shifted ambient light and the cyan emissive shrine blocks look distinctive and on-theme.
- **Load and stability.** All 49 chunks were meshed in 1.0–1.5 s from page load. There were 0 console errors, 0 warnings and 0 page errors in all runs, and no WebGL warnings.
- **Input latency.** The player starts moving 21–30 ms after `W` goes down, which is 1–2 frames.
- **The core loop works.** Break, place and immediate re-mesh all worked (`03`). The hotbar works with keys `1`–`9` and the scroll wheel. The target readout (`Target: Tears Crystal (58, 19, 57)`) and the B/P counters update live.

What feels rough:
- **Movement is digital.** Velocity is set straight from the input with no acceleration or friction (`physics.mbt:263`). When `W` is released the player stops dead (measured glide: 0.000 blocks).
- **Nothing reacts.** Blocks break instantly with no crack stages, no particles and no held-item viewmodel. There is no view bobbing and no ambient sound.
- **The world is small and bounded.** It is 112 × 112 × 48, with an invisible wall at x/z = 1 and 111 (`physics.mbt` `ARENA_MIN/MAX`) and a fly ceiling at y = 46.2. In `06`, the terrain ends at a cliff into a sky-coloured void.
- **Starlight Glass is opaque** (`03`). It is not see-through.

## 2. Graphics, shaders and visual craft

| Area | Observed | Notes |
|---|---|---|
| Lighting | One ambient colour (day `1.02,1.00,0.97` → night `0.32,0.42,0.62`) × fixed face shade × AO (`webgl.js` FS) | The sun direction never lights anything, so noon and late afternoon look the same. There is no directional term. |
| Ambient occlusion | Per-vertex AO with quad flipping (`mesher.mbt:149`, `sample_corner_ao`) | Subtle but present under ledges and block stacks (`03`, `08`). Good. |
| Emissives | Lantern and Tears Crystal mix to `tex × 1.28 × pulse` | They glow on their own faces only. They do not light nearby blocks, and there is no bloom. In `04c` the grass next to a crystal stays night-dark. This is the biggest gap between the "silverfire" fantasy and what is on screen. |
| Water | Separate alpha pass (alpha 0.78), top surface lowered to 0.88, horizontal UV scroll | Reads well from above (`05`) and from below (`08`, where the water ceiling looks good). The UV scroll slides the whole texture sideways; there are no waves, no Fresnel and no specular sun glint. |
| Glass | Tile alpha 96/255, but drawn in the **solid pass with blending off** (`webgl.js:612`) and only leaves (tile 8) are alpha-tested (`webgl.js:308`) | **Bug:** glass draws as an opaque blue-grey slab (`03`). |
| Leaves | Alpha-tested cutout, `NEAREST` min filter, no mipmaps (`webgl.js:432`) | At mid distance, sky shows through the leaf holes as white speckle and shimmer (`05b`, `06`). |
| Sky | Full-screen sky triangle, sun disc and glow, moon crescent with 7 flare stars, hashed starfield | The sun and moon sit at about 71° elevation in both toggle states (`tod` 0.25/0.75 → `sunY = 1`, `sunZ = 0.34`, `webgl.js:575-581`). You must look almost straight up to see the moon, so it never shares a frame with the shrine. The starfield cells draw as small lilac rectangles of different sizes, which reads as confetti more than stars (`04`, `04b`). |
| Fog | Smoothstep 52 → 104 m, fog colour = clear colour | Blends cleanly into the horizon (`05`). Underwater fog is 6 → 28 m with a teal tint (`08`). |
| Selection box | 24-vertex `gl.LINES`, 1 px, aquamarine (`webgl.js:642`) | Hard to see on bright or cyan blocks (`03`: almost invisible on the Tears Crystal). WebGL ignores `lineWidth` > 1. |
| Shadows, clouds, particles | None | — |
| Underwater veil | `state.inWater` drives the veil and the underwater fog | **Bug:** `inWater` is true when the *feet* block is water (`physics.mbt:128-142`), so the underwater effects turn on while the camera is above the surface (`07`: eyeY 15.52 > surface 14.88, and the whole view is tinted). |

Texture atlas: the procedural 16×16 tiles are readable and have character. The best tiles are the shrine marble with the crescent and plus rune, the lantern frame and the crystal. Grass sides, dirt and sand are clean. The stone and sand floors are too uniform at the lake bottom (`07`).

## 3. Gameplay feel, physics and controls

Measured live:
- Walk speed is 5.4 b/s and fly speed is 11 b/s (`physics.mbt` constants). Peak jump height is **1.46 blocks**, which clears a 1-block ledge with a small margin and feels right.
- Gravity is −22 and jump velocity is 8.2. Swim-up gives a bob between 14.6 and 15.07 at the surface. Pressing **W + Space** at a 1-block bank climbs out of the water (log `exit_attempt`). There is no exit trap.
- Reach is 7.0 blocks for both break and place (`raycast.mbt:158,199`).
- Placing a block into your own feet is refused (`place_into_feet.placed_delta = 0`). This is good.
- Fly mode works. The world clamp at x = 1.0 is silent: the player stops in mid-air with no feedback (`fly_past_edge`).

Feel issues:
1. There is no acceleration or friction (instant start and instant stop) and no air control model. Ground, air and water feel the same in the horizontal plane.
2. There is no auto-step. Every 1-block rise needs a jump. In one run, holding `S` from the walkway back to the plaza (y 18 → 19) caught on the ledge and moved only 0.4 blocks.
3. There is no sprint, no sneak (edge guard) and no FOV kick.
4. **Pointer-lock / drag fallback.** An unlocked left mousedown always starts a drag *and* asks for the lock again (`main.js:463-485`). It never breaks a block. Headless Chromium grants the lock at once, so a pure drag path could not be isolated; the click re-locked the canvas and did not break (`unlocked_click.broken_delta = 0`). On a browser that refuses the lock (some iframes, Safari settings), **left-click break cannot be reached**.
5. **`R` makes a new world with no confirmation** (`main.js:541`), and `R` sits next to `E` (place). One slip throws away all edits.
6. The hotbar works, but its label only changes text. There is no item-name fade, no held-block viewmodel and no block preview at the target face.
7. Breaking is instant with no hardness, crack overlay or cooldown. Holding the button does not repeat.

## 4. World generation and landmarks

- **Silhouette** (`05`, `05b`): gentle rolling hills, wide sand beaches and shallow lakes. Heights are clamped to 5–34, and the macro noise × 21 never makes cliffs, mountains or overhangs. Everything reads as one temperate biome.
- **Biomes:** there is only one, with grass, sand near water, and a single tree species (oak-like, trunk 4–6, rounded canopy).
- **Trees:** placed on a 6-block grid with ±1 jitter (`world.mbt:478`). From the air the rows are visible (`05b`, `06`).
- **Lakes:** the scenic lake basin is hard-coded at (40, 64) for every seed (`world.mbt:187`). Water is at most 2–3 blocks deep. The deepest open water found near the centre (40, 70) has its floor at y = 12 under a surface at 14.88.
- **Caves:** 3D fbm caves are carved only at `y ≤ h-4` and `y ≤ 18` (`world.mbt:427`), so they can never open to the surface. They were not seen in play. A player will not find them without digging blindly. This is a finding in its own right.
- **Moonstone Shrine** (`02`, `04`): this is the strongest asset. It has white marble pillars with crescent runes, a glass roof, a central crystal and lantern column, a reflecting pool, flanking crystals and stepped approaches. Two critiques: (a) at 6–7 blocks tall it is dwarfed by trees from the air (`05b`); (b) it has no interior or reward, so you walk in and nothing happens.
- **Chunk streaming:** all 49 chunks load before play. Streaming is spawn-first (`world.mbt:483-497`). There is no streaming at runtime, and the edge is a hard void (`06`, bottom right).

## 5. Audio and game juice (from code; not heard)

- `audio.js` makes procedural noise bursts for break (filtered per block family), place, footsteps (throttled to 340 ms, or 420 ms in water), slot tick, and a two-tone day/night chime. The palette is sensible and cheap.
- Missing: there is no ambient bed (day wind or birds, night shimmer or crickets), no shrine hum near emissives, no water-entry splash, no landing thud, no music sting on first sight of the shrine, and no use of stereo panning or `PannerNode` for positional sources.
- Juice that is missing: block-break particles, crack stages, view bobbing, landing camera dip, held-item sway, hit flash on the target face, and a placement "pop" scale.
- Underwater: there is a CSS veil and a fog change (`08` looks good once the camera is really submerged), but no low-pass filter on audio.

## 6. Real-time benchmark drawer and HUD

Final-run numbers (`06`): FPS 60/60, frame p50/p95/p99 16.7/16.7/16.8 ms, `mc_step` 0.10/0.20 ms, chunk mesh 5.80/5.90 ms, 121,170 triangles / 60,585 quads, culling 98.40 %, 69 draw calls, heap 9.5 MB. Micro-bench: 2.80 ms, which works out to 714,286 raycasts/s and 714,286 steps/s.

What works: the drawer is compact, opens without hiding the crosshair, releases pointer lock so you can click the button, uses one monospace grid, and updates the sparkline live.

Problems:
1. **The micro-bench throughput figures are not independent.** Raycasts/s, Steps/s and chunks/s all divide the *same* total `dtMs` (`main.js:279-284`), so Raycasts/s always equals Steps/s. It runs once per click and varied 2.8–7.1 ms across runs. Time each phase separately inside `mc_bench_tick` and report the median of N runs.
2. **The sparkline is flat at the vsync cap**, so it shows nothing. Plot CPU frame time (JS work per frame), not the time between rAF calls, and auto-scale the y axis.
3. **"Chunk mesh" includes JSON stringify and parse.** Mesh transfer is a JSON string of floats (`bridge.mbt:335-366`, `main.js:219`). About 6 ms per chunk is mostly serialization. Split it into "mesh" vs "transfer + parse".
4. **The footer strip carries project claims** (`19.99M Veil States · 14/14 Lean Proofs · 1M DST · -70.7% Cost (M8)`, `index.html:108`). These have nothing to do with the game, and the drawer gives no source for them. Move them to an About panel or link to the evidence.
5. Metrics worth adding: GPU frame time (`EXT_disjoint_timer_query_webgl2`), the backend in use (the shipped bundle is **JS ESM only**; `web/` has no `.wasm`, so the title's "Wasm-GC" claim is not what runs), bytes uploaded per remesh, remesh latency from break to visible, dirty-queue depth, and the draw distance or fog distance.
6. HUD: the top-right panel is wide with right-aligned pills that wrap to 2 rows. A long target string wraps badly (`Target: Silverfire Lantern (56, 19, 61)` pushes `B:1 P:3` onto 2 lines). The `⟳` seed glyph rendered as `0` in this Chromium font set. There is no `@media` rule, so the HUD does not adapt to small screens. The left HUD repeats FPS and chunks from the drawer; consider a minimal mode.

## 7. Top 10 ranked upgrades

| # | Pri | Upgrade | Target files | Acceptance check |
|---|---|---|---|---|
| 1 | P0 | **Make glass translucent.** Move `BLOCK_GLASS` faces to the translucent pass (a third `glass` buffer next to `water`), or alpha-test it like leaves. Sort the translucent chunks back to front. | `src/mesher/mesher.mbt` (`mesh_chunk`, `should_emit_face`), `src/web/bridge.mbt` (`mc_pop_chunk_mesh`), `web/webgl.js` (`uploadChunkMesh`, render passes ~605-665) | The grass behind a placed glass block is visible in a repeat of shot `03`. |
| 2 | P0 | **Drive underwater effects from the eye, not the feet.** Add `eyeInWater` (water block at `floor(eyeY)`) to state and use it for the veil, fog and sky tint. Keep `inWater` for physics. | `src/physics/physics.mbt:128-142,242,331`, `src/web/bridge.mbt` (state JSON), `web/webgl.js:587`, `web/main.js` (`updateTelemetryPanel` veil toggle) | In the `07` position (eyeY 15.52), no veil; at eyeY < 14.88, veil on. |
| 3 | P0 | **Emissive light propagation.** BFS block light (0–15) from Lantern and Tears Crystal in MoonBit, stored per voxel, baked into a new vertex attribute, and blended with ambient in the FS. Re-light the touched chunks on break and place. | `src/world/world.mbt` (light array + BFS), `src/mesher/mesher.mbt` (`push_vertex` gets a 10th float), `web/webgl.js` (stride 10, FS lighting) | At night, the grass beside a crystal is lit cyan in a repeat of `04c`. |
| 4 | P1 | **Movement feel.** Ground acceleration and friction (e.g. accel 50, friction 12), lower air control, auto-step ≤ 0.6 block when grounded, sprint (`Ctrl`) at 1.3× with FOV kick, and sneak edge guard. | `src/physics/physics.mbt` (`step_player` 228-332, `move_axis_x/z`), `web/main.js` (`stepSimulation`) | Glide after release ≈ 0.3–0.6 blocks; walking from the walkway back onto the plaza needs no jump. |
| 5 | P1 | **Break feedback and juice.** Hold-to-break with per-block hardness and 4 crack stages (overlay tiles in the atlas), a 12-cube particle burst in the block colour, a placement pop, view bob plus landing dip, and a held-block viewmodel at bottom right. | `web/atlas.js` (crack tiles), `web/webgl.js` (particle VBO + viewmodel pass), `web/main.js` (hold timer), `src/physics/raycast.mbt` (`break_target` progress API) | Breaking stone takes about 0.6 s with visible stages and particles. |
| 6 | P1 | **Mipmaps and selection box.** Build the atlas with a 1-texel gutter per tile, `generateMipmap` + `NEAREST_MIPMAP_LINEAR`, and `textureGrad`/clamped UVs to stop bleeding. Replace the 1 px `LINES` box with a quad-based 2-px outline plus a faint face highlight. | `web/atlas.js` (`buildAtlasPixels` padding), `web/webgl.js:432-433,642` and `WIRE_VS/FS` | No leaf speckle at 30 m in `05b`; the outline is visible on the crystal in `03`. |
| 7 | P1 | **Sky composition and stars.** Put midnight `tod` at a moon elevation of about 35–45°, facing the shrine axis (+z), so the moon frames the shrine from spawn. Draw stars as round, gamma-correct point sprites with magnitude falloff and a horizon fade. Add a simple scrolling 2D cloud layer. | `web/webgl.js` (sun/moon dir 575-581, sky FS 187-235), `web/main.js:248` (`toggleDayNight` targets) | The midnight shot from spawn at pitch 0.2 shows the shrine and the moon together. |
| 8 | P1 | **Terrain variety.** Add a ridged or mountain noise band, 2 biomes (birch/meadow, pine/stone hills) keyed on temperature and moisture, seed-dependent lake placement, and 2–3 cave mouths per world that break the surface. Use Poisson-disc spacing for trees instead of the 6-block grid. | `src/world/world.mbt` (`terrain_height` 174-219, cave carve 427, tree loop 452-480), `src/world/noise.mbt` | From the `05` viewpoint: a height range ≥ 25, at least one cave entrance in view, and no visible tree rows. |
| 9 | P2 | **Input robustness.** Clamp `movementX/Y` spikes (drop the first event after lock and any \|Δ\| > 200). In unlocked mode, left-click without drag (< 4 px of movement) breaks the block. Ask for confirmation on `R` (or move it to the title screen only). Add a pause menu on `Esc` with sensitivity and an invert-Y option. | `web/main.js` (mousedown 463-485, mousemove 491-505, keydown 513-550) | A click while unlocked breaks the block; `R` asks first. |
| 10 | P2 | **Faster mesh transfer and an honest bench.** Return mesh data as a typed `Float32Array` (or a shared buffer view) instead of JSON. Time raycast, AABB and mesh separately in `mc_bench_tick` and report the median of 5 runs. Plot CPU frame time. Show the backend in use (JS or Wasm-GC) and ship the Wasm-GC build if the title claims it. Move the project claims out of the drawer footer. Add a chill ambient day/night audio bed. | `src/web/bridge.mbt` (335-366, `mc_bench_tick` 370+), `web/main.js` (219, 272-292, `drawSparkline`), `web/index.html:108`, `web/audio.js` | Chunk mesh plus transfer < 2 ms; Raycasts/s ≠ Steps/s; the drawer shows the backend. |

Not ranked, but cheap: a soft fade at the world edge (fog density rises within 8 blocks of the clamp) instead of a void cliff, and a fly ceiling at WORLD_H + 16 with a fade-out.
