# Worker N01 (`worker-01`) Brief — Phase 0 Benchmarks & `runtime-performance` (`SWB4-061..068`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_bench`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/runtime-performance`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-01`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/runtime-performance/spec.md` (`SWB4-061`..`SWB4-068`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 1-60, 129-145)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/tasks.md` (Phase 0)

## Deliverables (Phase 0 — Highest Priority: Unblocks N02 & N03!)
1. **MoonBit package `libs/jenevelle/v4_bench/`** (`moon.pkg`, pure MoonBit kernels, `pkg.generated.mbti`, unit tests passing on `js`, `native`, `wasm-gc`, AND `wasm` targets with `--frozen --deny-warn`):
   - Implement the **4 pinned workloads** in MoonBit AND reference plain JS (`libs/jenevelle/v4_bench/bench_runner.mjs`):
     1. `W1`: 10,000-node hierarchy transform propagation (`10k` parent-before-child mat4 updates)
     2. `W2`: 100 skinned rigs (joint palette composition with inverse bind matrices)
     3. `W3`: `64^3` deterministic voxel chunk mesher (packed vertex/index output)
     4. `W4`: 100,000 fixed-step particle updates (deterministic PRNG seed + packed float buffer)
   - Implement canonical deterministic output comparator (hash + pinned float tolerance) verifying plain JS oracle == MoonBit JS == MoonBit WasmGC == MoonBit linear Wasm (`--target wasm`), PLUS a negative-control divergence fixture that MUST fail comparison!
   - Measure for each workload & target: compute ms (warmup + p50/p95/p99), packing cost, JS heap allocations, host boundary crossing count, bytes transferred, upload staging cost, and full-frame cost.
   - Implement **GPU staging feasibility probe (`SWB4-067`)**: directly probe whether pinned MoonBit WasmGC arrays expose host-visible linear typed byte views (measure actual `wasm-gc` export behavior vs linear `wasm` memory `WebAssembly.Memory.buffer` vs JS `Float32Array` transfer-backed packet and SharedArrayBuffer COOP/COEP isolation guard), recording an honest empirical verdict!
   - Measure **release loader closure (`SWB4-065`)**: verify Brotli quality 11 window 22 distinct-module accounting against the `16,384` byte limit (with positive + oversized negative control).
   - Emit frozen **`libs/jenevelle/v4_bench/phase0-decision.json`** selecting the measured byte producer, transport (`transfer-backed` default, `shared` only under COOP/COEP), and execution target per hot kernel — falling back to baseline if evidence is insufficient (`SWB4-062`, `SWB4-066`).
2. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/runtime-performance`** (`chmod +x`):
   - Handles `SWB4-061`, `SWB4-062`, `SWB4-063`, `SWB4-064`, `SWB4-065`, `SWB4-066`, `SWB4-067`, `SWB4-068`.
   - For `SWB4-061`, `062`, `063`, `065`, `066`, `067`: runs real benchmarks/comparators/probes + negative controls and verifies receipts.
   - For `SWB4-064` (browser CDP trace) and `SWB4-068` (browser review matrix D1-D5/P1-P3): invokes `/home/charl/code/jenevelle-threejs/v4-integration/tools/jenevelle-v4-browser-qa/run-cdp-trace.mjs` and `run-matrix.mjs` (produced by `N10`) and verifies their measured receipts when present (failing honestly with non-zero exit if `N10`'s browser QA artifacts are missing — never faking pass!).
3. **`libs/jenevelle/v4_bench/receipt.json`** (evidence tier `L0`, honest 10-value verdicts, raw commands, SHA-256 digests).

Remember: complete Phase 0 workloads + `phase0-decision.json` cleanly and report back immediately so the Coordinator can unblock `N02` and `N03`!
