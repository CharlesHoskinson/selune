# Spec Delta: SeluneCraft Real-Time Benchmark HUD

## Purpose
Collapsible real-time frame and engine telemetry drawer (`[B]`) plus interactive MoonBit micro-benchmark kernel (`mc_bench_tick`) for `games/selunecraft/`.

## ADDED Requirements

### Requirement: Collapsible real-time benchmark drawer (SC-005)
When the operator toggles the B benchmark hotkey or button, the SeluneCraft benchmark HUD SHALL display 10 Hz rolling 120-frame FPS, p50/p95/p99 frame time sparkline, MoonBit step and mesh timings, quad counts, culling ratio, draw calls, and verified Selune telemetry.

#### Scenario: Hotkey toggles drawer visibility without interrupting play
- **GIVEN** an active WebGL2 SeluneCraft session
- **WHEN** the operator presses the `B` key or clicks the `[B]` HUD button
- **THEN** the benchmark drawer toggles open or closed and updates rolling 120-frame metrics at 10 Hz

#### Scenario: Verified platform telemetry strip is shown
- **GIVEN** the benchmark drawer is expanded
- **WHEN** the operator inspects the drawer footer strip
- **THEN** the strip reports `MoonBit 1.0 RC1`, `19.99M Veil States`, `14/14 Lean Proofs`, `1M DST`, and `-70.7% Cost (M8)`

### Requirement: Interactive MoonBit micro-benchmark kernel (SC-006)
When invoked with a positive iteration count, the SeluneCraft micro-benchmark kernel SHALL execute deterministic raycasts, physics steps, and chunk remeshes in MoonBit and return exact operation and quad counts as JSON.

#### Scenario: Micro-benchmark executes deterministic workload
- **GIVEN** an initialized SeluneCraft world
- **WHEN** the benchmark drawer invokes `mc_bench_tick(2000)` timed with `performance.now()`
- **THEN** MoonBit returns a valid JSON report with exact `raycasts`, `steps`, `meshes`, and `quads` counts for computing live ops/sec
