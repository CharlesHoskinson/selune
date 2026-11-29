# Tasks: SeluneCraft E2E & Real-Time Benchmark HUD

## 1. Pure MoonBit Engine Packages
- [x] 1.1 Implement `games/selunecraft/src/world` deterministic 49-chunk terrain, block table, dirty propagation, and `world_wbtest.mbt` (`SC-001`).
- [x] 1.2 Implement `games/selunecraft/src/mesher` face-culled 9-float AO mesher with diagonal flip and `mesher_wbtest.mbt` (`SC-002`).
- [x] 1.3 Implement `games/selunecraft/src/physics` swept AABB collision, 3D DDA raycaster, break/place guards, and `physics_wbtest.mbt` (`SC-003`).
- [x] 1.4 Implement `games/selunecraft/src/web` 9-export ESM bridge including `mc_bench_tick(iterations)` and `bridge_wbtest.mbt` (`SC-004`, `SC-006`).

## 2. WebGL2 Client & Collapsible Benchmark Drawer
- [ ] 2.1 Wire `games/selunecraft/web/` WebGL2 renderer, procedural atlas, audio, and `[B]` collapsible benchmark drawer with 10 Hz 120-frame telemetry and interactive micro-bench button (`SC-005`).
- [ ] 2.2 Build `web/selunecraft_mbt.mjs` (`moon build --target js`) and run headless smoke test across init, step, mesh pop, break/place, and `mc_bench_tick`.

## 3. Formal Specification Traceability
- [x] 3.1 Register `SC-001`..`SC-006` in `requirements.json`, `specifications/selunecraft-e2e.md`, `openspec/changes/selunecraft-e2e/`, and `spec/SELUNE.mars`.
- [x] 3.2 Validate DrWatt, OpenSpec EARS strict lint, and MARS checker with zero errors.
