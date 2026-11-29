# SelûneCraft — MoonBit 1.0 RC1 Browser Voxel Sandbox

**SelûneCraft** is a zero-dependency 3D Minecraft-style voxel sandbox whose entire world generator, chunk mesher (with face culling and 4-corner smooth ambient occlusion), swept AABB physics engine, and Amanatides–Woo 3D DDA voxel raycaster are written in **pure MoonBit 1.0 RC1** (`hoskinson/selunecraft`), paired with a raw **WebGL2** & **Web Audio API** browser host styled in Selûne's **Astral Midnight** design language (`DESIGN.md`).

## Quick Start

```bash
./play.sh
# Open http://127.0.0.1:8765/ in Chromium, Firefox, or Safari
```

Custom host/port:

```bash
PORT=9000 ./play.sh
```

## Architecture

| Layer | Location | Responsibility |
|---|---|---|
| Voxel World (`hoskinson/selunecraft/src/world`) | `src/world/` | `7×7` chunks (`112×48×112` = `602,112` voxels), deterministic terrain, sandy shores, lakes (`WATER_LEVEL = 14`), underground caverns, trees, and the House of the Moon marble shrine + glowing Tears of Selûne crystals near spawn |
| Chunk Mesher (`hoskinson/selunecraft/src/mesher`) | `src/mesher/` | Neighbor face culling, Minecraft 4-corner smooth AO with diagonal anisotropy flip, separate solid & translucent water passes, packed 9-float stride `[x,y,z,u,v,tile,shade,ao,emissive]` |
| Physics & Raycast (`hoskinson/selunecraft/src/physics`) | `src/physics/` | Per-axis swept AABB collision, gravity, swimming/buoyancy, creative flight, Amanatides–Woo 3D DDA voxel raycast, break/place with player-AABB overlap protection |
| Browser Bridge (`hoskinson/selunecraft/src/web`) | `src/web/` -> `web/selunecraft_mbt.mjs` | MoonBit 1.0 RC1 JS ESM & Wasm-GC build exposing `mc_init`, `mc_step`, `mc_set_slot`, `mc_set_time`, `mc_break`, `mc_place`, `mc_dirty_count`, `mc_pop_chunk_mesh`, `mc_bench_tick` |
| WebGL2 Browser Host | `web/{index.html,styles.css,atlas.js,webgl.js,audio.js,main.js}` | Procedural 64×64 pixel-art 16-tile atlas (`gl.NEAREST`), GLSL ES 3.00 chunk + sky dome shaders (Sun, Selûne Crescent Moon, Circle of Seven Silver Stars, fog, wireframe block highlight), procedural Web Audio synth, and collapsible Real-Time Benchmark & Telemetry drawer (`[B]`) |

## Controls

| Input | Action |
|---|---|
| `W A S D` / Arrow Keys | Move horizontally |
| `Mouse` (Pointer Lock or Click-Drag) | Look around |
| `Space` | Jump / Swim up / Fly up |
| `Shift` | Fly down |
| `Left Click` | Break targeted voxel |
| `Right Click` or `E` | Place selected hotbar voxel |
| `1`–`9` or Mouse Wheel | Select hotbar block (`Grass`, `Dirt`, `Stone`, `Moon Marble`, `Timber`, `Leaves`, `Starlight Glass`, `Silverfire Lantern`, `Tears Crystal`) |
| `F` | Toggle Creative Flight |
| `T` | Toggle Day ↔ Astral Midnight |
| `B` | Toggle Collapsible Real-Time Benchmark & Telemetry Drawer (live FPS/frame-time sparkline, MoonBit `mc_step`/mesher timings, culling ratio, interactive 2,000-iter MoonBit micro-benchmark) |
| `R` | Generate new random world seed |
| `M` | Mute / unmute procedural Web Audio synthesizer |
| `Esc` | Release cursor / pause overlay |

## Rebuilding MoonBit Targets

```bash
export PATH="$HOME/.moon/bin:$PATH"
moon test --target js --deny-warn
moon build --target js --release
moon build --target wasm-gc --release
```
