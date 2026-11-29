# Change: SeluneCraft Pure-MoonBit 3D Voxel Sandbox & Real-Time Benchmark HUD

## Why

To validate the Selune MoonBit 1.0 RC1 platform end-to-end on a rich, multi-package, interactive workload beyond backend accounting services, we build **SeluneCraft**: a 3D browser voxel sandbox written in pure MoonBit (`src/world`, `src/mesher`, `src/physics`, `src/web`) paired with a lightweight WebGL2 renderer and a collapsible real-time benchmark drawer.

## What Changes

- **Voxel Engine (`games/selunecraft/src/{world,mesher,physics,web}`)**:
  - Deterministic `7 x 7` (`49` chunks, `602,112` voxels) terrain, water, trees, and Moonstone Shrine generator.
  - Pure MoonBit face-culled chunk mesher emitting 9-float packed vertices with 4-corner smooth ambient occlusion and diagonal flip.
  - Per-axis swept AABB player physics and Amanatides-Woo 3D DDA voxel raycasting (`max_dist = 7.0`) with bedrock protection and self-overlap placement guard.
  - JavaScript ESM bridge exporting 9 functions including `mc_bench_tick(iterations)` for deterministic in-engine micro-benchmarking.
- **Real-Time Benchmark HUD (`games/selunecraft/web/`)**:
  - Collapsible benchmark drawer (`[B]` button and hotkey) updated at `10 Hz` from a `120`-frame rolling ring buffer, displaying FPS, 1% low, `p50`/`p95`/`p99` ms, `<canvas>` sparkline, MoonBit timings, culling ratio, interactive micro-benchmark results, and verified Selune telemetry.

## Impact

- Affected specs: `specs/voxel-engine/spec.md`, `specs/realtime-bench-hud/spec.md`.
- Traceability: Maps 1:1 to DrWatt requirements `SC-001` through `SC-006` in `requirements.json` and MARS obligations `SC_001` through `SC_006` in `spec/SELUNE.mars`.
