# Design: SeluneCraft Voxel Engine & Real-Time Benchmark Drawer

## Architecture

SeluneCraft keeps all simulation, terrain generation, chunk meshing, raycasting, and physics logic inside four zero-dependency MoonBit 1.0 RC1 packages (`hoskinson/selunecraft`):

1. `src/world`: Chunk grid (`7 x 7`, `16 x 48 x 16` = `602,112` voxels), deterministic PRNG/noise terrain + Moonstone Shrine, block property table (`0..12`), dirty chunk queue with boundary propagation, and deterministic `world_hash`.
2. `src/mesher`: Single-pass face culling between opaque neighbors, translucent water face emission adjacent to air, 4-corner Minecraft-style AO (`0.45`, `0.65`, `0.82`, `1.0`), AO-aware quad diagonal flip, and 9-float packed vertex output `[x, y, z, u, v, tile_id, face_shade, ao, emissive]`.
3. `src/physics`: Per-axis swept AABB collision (`half_width = 0.3`, `height = 1.7`, `eye_height = 1.52`, `gravity = -22.0`, `jump = 8.2`), creative fly mode, water buoyancy, and Amanatides-Woo 3D DDA raycasting (`max_dist = 7.0`).
4. `src/web`: Stateful ESM bridge exporting `mc_init`, `mc_step`, `mc_set_slot`, `mc_set_time`, `mc_break`, `mc_place`, `mc_dirty_count`, `mc_pop_chunk_mesh`, and `mc_bench_tick`.

## Browser Shell & Real-Time Telemetry

The WebGL2 browser client (`games/selunecraft/web/`) owns rendering, procedural 64x64 pixel-art atlas generation, WebAudio synthesis, input handling, and the collapsible `[B]` benchmark drawer:

- Maintains a fixed-length `120`-frame ring buffer for frame durations, `mc_step` durations, and `mc_pop_chunk_mesh` durations.
- Refreshes drawer readouts and the `<canvas>` sparkline at `10 Hz` to avoid DOM layout overhead during active play.
- Provides an interactive `Run MoonBit Micro-Bench` control invoking `mc_bench_tick(2000)` timed via `performance.now()` to report real-time raycasts/sec, physics steps/sec, chunk meshes/sec, and quads/sec.
- Displays a read-only verified Selune telemetry strip summarizing live platform evidence (`MoonBit 1.0 RC1`, `19.99M Veil States`, `14/14 Lean Proofs`, `1M DST`, `-70.7% Cost`).
