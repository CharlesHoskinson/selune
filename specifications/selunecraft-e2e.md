# SeluneCraft End-to-End Validation Target Specification

This specification documents the **SeluneCraft** pure-MoonBit 3D browser voxel sandbox (`games/selunecraft/`), built as a live end-to-end demonstration and interactive performance benchmark for the Selune platform (`SC-001` through `SC-006`). Authoritative EARS statements and acceptance checks live in [`../requirements.json`](../requirements.json), and the OpenSpec change delta lives in [`../openspec/changes/selunecraft-e2e/`](../openspec/changes/selunecraft-e2e/).

## SC-001 Deterministic Voxel World Generation

`games/selunecraft/src/world` generates a deterministic `7 x 7` grid of `49` chunks (`16 x 48 x 16` = `12,288` voxels per chunk; `112 x 48 x 112` = `602,112` total voxels) using 13 block types (`0 = AIR` through `12 = BEDROCK`) and `WATER_LEVEL = 14`. Given identical `UInt64` seeds, `World::generate` produces identical `World::world_hash` digests, and boundary `set_block` calls propagate dirty flags to neighboring chunks so cross-chunk faces remesh accurately.

## SC-002 Face-Culled Chunk Mesher with Smooth AO

`games/selunecraft/src/mesher` compiles each dirty chunk into separate opaque `solid` and translucent `water` vertex buffers using a 9-float packed vertex stride (`[x, y, z, u, v, tile_id, face_shade, ao, emissive]`). Internal faces between opaque neighbors are culled, smooth 4-corner ambient occlusion levels (`0.45`, `0.65`, `0.82`, `1.0`) are computed per corner, and quad diagonals flip cleanly when corner AO values differ to prevent anisotropy artifacts.

## SC-003 Swept AABB Physics and 3D DDA Raycasting

`games/selunecraft/src/physics` resolves player motion per axis using swept AABB collision (`half_width = 0.3`, `height = 1.7`, `eye_height = 1.52`, `gravity = -22.0`, `jump = 8.2`, arena bounds `[1.0, 111.0]`) and performs exact Amanatides-Woo 3D DDA voxel raycasting up to `max_dist = 7.0` skipping `AIR` and `WATER`. `break_target` refuses to break unbreakable `BEDROCK` (`id = 12`), and `place_target` refuses to place solid blocks intersecting the player's own AABB.

## SC-004 MoonBit-to-JavaScript ESM Engine Bridge

`games/selunecraft/src/web` compiles to an ES module (`web/selunecraft_mbt.mjs`) exporting `mc_init`, `mc_step`, `mc_set_slot`, `mc_set_time`, `mc_break`, `mc_place`, `mc_dirty_count`, `mc_pop_chunk_mesh`, and `mc_bench_tick` for direct invocation by the WebGL2 browser shell.

## SC-005 Collapsible Real-Time Benchmark Drawer

The WebGL2 browser interface (`games/selunecraft/web/`) exposes a collapsible real-time benchmark drawer toggled via the `[B]` button or hotkey. Updated at `10 Hz` from a rolling `120`-frame ring buffer, it reports current FPS and 1% low FPS, frame time `p50`/`p95`/`p99` ms with a live `<canvas>` sparkline, MoonBit `mc_step` and `mc_pop_chunk_mesh` timings, meshed chunks out of `49`, rendered triangles and quads, face-culling ratio, WebGL2 draw calls, optional JS heap MB, and the verified Selune telemetry strip (`MoonBit 1.0 RC1`, `11.44M Veil States`, `18/18 Lean Proofs`, `10/10 moon prove`, `1M DST`).

## SC-006 Interactive MoonBit Micro-Benchmark Kernel

`mc_bench_tick(iterations)` executes a deterministic stress loop inside MoonBit combining `iterations` 3D DDA voxel raycasts, physics integration steps, and chunk remeshes, returning a compact JSON payload of exact completed raycasts, steps, remeshes, and quads so the benchmark drawer can time the call with `performance.now()` and display live ops/sec rates.
