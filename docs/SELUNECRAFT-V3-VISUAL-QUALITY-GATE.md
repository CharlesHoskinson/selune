# SelûneCraft v3 Visual and World Quality Gate

Can an automated compliance suite report green while the live 3D game looks broken or turns backward? On 2026-12-05, fourteen compliance-focused audits passed unit tests, formal proofs, zero-allocation counters, and console-error checks on `site/play/`, yet live browser inspection exposed severe rendering, worldgen, and input defects. World rendering shipped flat-color plastic terrain with no `u_atlas` sampling, a floating `3x3` chunk island cutting off at `18` subchunks, barren spawn hills missing the Moonstone Shrine, trees, and water, and hollow flower cubes punching X-ray holes into underground stone. Viewmodel, input, and UI paths also shipped sideways held-block UVs, an oversized Moonglow cube occluding the top-right HUD, floating multiplied creatures, inverted mouse axes, and a clipped `1280x720` title modal.

This document defines the permanent visual, input, and world-quality gate for SelûneCraft v3. Every release candidate, GitHub Actions CI run (`.github/workflows/ci.yml`), Warden gate (`WD-SCQA-001`), and architecture review council must pass all seven SelûneCraft QA suites below and complete a direct visual inspection of all rendered PNG panels and contact sheets before claiming readiness.

## 1. Mandatory Prior `live_harness` Navigation Gate

Before trusting any visual pass, run the existing `live_harness` suites against `site/play/` so mouse axes, pointer-lock policy, escape guards, zombie-lock demotion, and kernel-bypass checks (`SC2-NAV-001` through `SC2-NAV-013`) never regress:

- Fault suite `games/selunecraft/tests/live_harness/fault_suite.mjs` (`F1` through `F9`).
- Kernel-bypass test `games/selunecraft/tests/live_harness/test_kernel_bypass.mjs` (Part 1 compares standalone compiled `selunecraft_mbt.mjs` vs `selunecraft_wasm_gc.wasm` ABI parity; Part 2 intercepts the live page-fetched `selunecraft_app_mbt.mjs` bundle).
- Live playtest bot `games/selunecraft/tests/live_harness/playtest_bot.mjs`.

## 2. Mandatory Visual and World Quality Gates (`SC3-VIS-001` to `SC3-VIS-010`)

Runner `games/selunecraft/tests/visual_world_suite.mjs` executes all ten deterministic gates against `site/play/` in headless Chromium using `PLAYWRIGHT_MODULE_PATH` with zero out-of-repo fallbacks.

| Gate ID | Scope | Pass Condition | Defect Prevented |
| --- | --- | --- | --- |
| `SC3-VIS-001` | Linked `u_atlas` reflection and interior texel diversity | Inspects fetched module URLs via `page.on("response")`, checks live linked `packedShaderUsesAtlas` and `packedShaderBoundAtlas` plus `packed_terrain_v3_fs`, and asserts multi-scale 2D micro-texture variance inside non-edge `8x8` terrain patches. | Flat plastic terrain, unused-bundle checks, 1D stripes, or 4-color dither. |
| `SC3-VIS-002` | Full horizon coverage and exact camera angles | Settled v3 state loads at least `49` columns (`7x7`) and `60` packed subchunks across an 8-angle yaw sweep (`0` to `315` degrees, `< 0.08 rad`), with hue-agnostic lower-half void scans. | Tiny `3x3` floating islands, purple/non-blue lower void, or unverified angles. |
| `SC3-VIS-003` | Resident spawn richness and water shoreline pixels | Queries real resident blocks via `getVisualAuditState()` (Shrine Marble, Lantern, Tears Crystal, Water; Wood and Leaves trees; Water and Sand shores; `>= 6` block IDs) and confirms shoreline water pixels separately from Shrine emissive light. | Barren hills masked by HUD captions, source regexes, or emissive-for-water substitution. |
| `SC3-VIS-004` | Upright 3-face held-block orientation | Verifies selected hotbar slot from state, freezes time between captures, and checks segmented top and front face regions for upright asymmetric texture plus green top (`G > R + 12`) over brown lower front (`R > G`). | Rotated, sideways, upside-down, or flat rectangle viewmodel UVs. |
| `SC3-VIS-005` | Color-agnostic companion HUD separation | Intersects projected companion screen boxes from `getVisualAuditState()` (corroborated against rendered orb pixels) against all visible required HUD surfaces per angle (`#hud-left`, `#hud-right`, `#journey`, `#survival-vitals`, `#hotbar-label`, `#hotbar`, `#look-hint`, `hudRectsCount >= 4`, `hudOverlapCount === 0`). | Oversized or off-hue companions occluding HUD controls. |
| `SC3-VIS-006` | Title screen reachability at `1280x720` and `1920x1080` | Checks visibility, non-zero size, `elementFromPoint` occlusion, and focus reachability for every required control ID (`#btn-play`, four presets, all enumerated settings), fitting cleanly or scrolling via `overflow-y: auto`, saving `title-720p.png` and `title-1080p.png`. | Clipped, missing, invisible, or occluded title controls at 720p or 1080p. |
| `SC3-VIS-007` | Grounded creatures, mining drop, night Shrine beacon, HUD art, zero errors | Tracks stable creature and drop IDs (`Math.abs(feetGap) <= 0.35`, positive displacement, interactive pointer-hold mining), SVG vitals and pixel-art hotbar icons, night Shrine view (`NIGHT` or `ASTRAL MIDNIGHT` plus beacon pixels), direct `mainGlError === 0`, and zero console, page, or HTTP `>= 400` errors. | Floating creatures, invisible drops, missing beacons, or silent GL errors. |
| `SC3-VIS-008` | Contact sheet and strict commit-bound provenance | Saves and validates dimensions for all 9 PNG panels, checks non-empty git SHAs and clean tree at entry and exit, refuses `--url` under `--strict-clean`, rejects unknown flags, and hashes suite, fetched modules, and PNGs. | Stale screenshots, dirty receipts, or unpinned remote captures. |
| `SC3-VIS-009` | `Perf [F3]` panel and 300-frame live benchmark | Opens `#screen-perf` via `F3` at `1280x720`, saves `perf-f3.png`, resizes the open panel to `1920x1080` to verify fit at both viewports, runs `#btn-perf-run-bench`, and asserts numeric `benchSamples === 300`, exact completed-benchmark `benchAvgFps` parity (`<= 0.25` FPS vs panel text), valid p50/p95/p99 frame times, `benchMaxFrameAllocs === 0` (`v3MaxFrameAllocs === 0`), and `mainGlError === 0`. | Unmeasured frame pacing, clipped F3 panel, or rolling-ring vs benchmark FPS mismatch. |
| `SC3-VIS-010` | Mouse axes, pitch-down audio, drag safety, and cross-quad flora close-up | Verifies mouse right decreases yaw, mouse up increases pitch, pitch-down footstep audio stays clean, left-drag does not break blocks, right-click suppresses `contextmenu`, and `flora-closeup.png` confirms crossed alpha-cutout flora over intact solid Grass. | Inverted mouse axes, pitch-down audio drops, broken drag-look, or flora X-ray holes. |

## 3. Exhaustive 31-Block and 5-Biome Live QA (`block_biome_qa_suite.mjs`)

Suite `games/selunecraft/tests/block_biome_qa_suite.mjs` (paired with pure-MoonBit structural tests in `games/selunecraft/src/world/sc3_block_biome_qa_wbtest.mbt`) tests every shipping block and biome in live WebGL2 under `--strict-clean`:

- **All 31 non-air blocks (`1` through `31`, `blocks-all-31-sheet.png`):** Places each block on a Grass or Stone pedestal and asserts multi-tone pixel-art texture (`distinctQuantizedColors >= 3`) with `mainGlError === 0`. Every cross-quad, cutout, or translucent block (`5, 7, 9, 21, 22, 25, 29, 30`) must keep solid support intact beneath it, and every emissive block (`10, 11, 17, 21, 28, 29, 30, 31`) must glow visibly at night.
- **All 5 biomes (`0` through `4`, `biomes-all-5-sheet.png`):** Teleports to deterministic seed `42` coordinates for `MOONMEADOW` (`0`), `SILVERPINE` (`1`), `STARLIGHT_CANYON` (`2`), `LUNAR_GROTTO` (`3`), and `CRYSTAL_CAVERN` (`4`). After `7x7` streaming settles, it asserts each biome's signature resident blocks, zero surface horizon void drops, zero X-ray holes, and `mainGlError === 0`.

## 4. Mandatory Controls (`C.1`..`C.4`), Targeted Mutants, and Warden `WD-SCQA-001`

Four structural controls (`C.1` through `C.4`) prevent compliance-only review blind spots across every release and audit:

1. **Control `C.1` (Golden scene comparison modes):** Distinguish `--pose-mode documented-v3-spawn` (documented-v3-spawn metric floor against the v2 reference at `y=18, pitch=-0.25` vs v3 `y=24, pitch=0`) from `--pose-mode strict` (strict same-pose regression against a v3 baseline). Reviewers must open both rendered frames directly.
2. **Control `C.2` (No weak witnesses and approved baseline in repo):** Close no requirement on a witness weaker than its acceptance text. Whenever visual parity against an approved scene is claimed, the approved reference scene (`games/selunecraft/tests/golden_scenes/` or pinned reference metrics and SHA-256 hashes) must exist in the repository.
3. **Control `C.3` (Actual fetched module URL assertion):** Every browser test (`visual_world_suite.mjs`, `block_biome_qa_suite.mjs`, `fault_suite.mjs`, `test_kernel_bypass.mjs`, `playtest_bot.mjs`) must inspect actually fetched module URLs (`page.on("response")` or CDP response tracking) and fail if `selunecraft_app_mbt.mjs` was not fetched.
4. **Control `C.4` (Mandatory reviewer frame opening):** Council and QA reviewers must open all nine PNG panels (`title-720p.png`, `title-1080p.png`, `spawn-0deg.png`, `spawn-90deg.png`, `spawn-180deg.png`, `spawn-270deg.png`, `night-shrine.png`, `perf-f3.png`, `flora-closeup.png`) plus both stitched contact sheets (`blocks-all-31-sheet.png`, `biomes-all-5-sheet.png`) for the exact `HEAD^{tree}` under review. Never approve from receipts alone.

Suite `games/selunecraft/tests/visual_world_mutants.mjs` pairs **10 synthetic evaluator negative-control fixtures** (`M01` through `M10`) with **6 live browser controls** (`--live`, `L01` through `L06`) to prove both threshold logic and live production wiring reject injected defects. Controls `L01`, `L02`, and `L04` toggle `setQaFaultMask` renderer flags, `L06` edits live voxels through `setBlockForQa`, `L03` removes a required title control in the live DOM, and `L05` edits the benchmark result text. Store temporary run artifacts and PNG captures in the gitignored directory `target/visual-qa/`.

Warden rule `WD-SCQA-001` (`HIGH`, blocking `./bin/selune warden gate`) validates the canonical master receipt at `games/selunecraft/spec/receipts/selunecraftqa-latest.json` and all nine committed child JSON receipts under `games/selunecraft/spec/receipts/children/*.json` generated by `games/selunecraft/tests/run_selunecraftqa.mjs`. The check recomputes `receiptSelfSha256` and verifies `ok: true`, `strictClean: true`, `gitDirty: false`, `blocksTested: 31`, `biomesTested: 5`, `mutantsKilled >= 10`, and `liveMutantsKilled >= 6`. It unconditionally hashes all nine committed child JSON receipts on disk for exact SHA-256 and `servedAppSha256` agreement on every checkout and CI run. It also checks live on-disk SHA-256 digests of all ten QA scripts, `.github/workflows/ci.yml` invoking `run_selunecraftqa.mjs --strict-clean`, and five pinned git inputs (`games/selunecraft` excluding `games/selunecraft/spec/receipts/`, `site/play`, `libs/jenevelle`, `site/assets`, and `scripts/verify-web-v3.mjs`). Any edit under those five inputs turns `./bin/selune warden gate` red until the full orchestrator re-runs cleanly on the committed tree.

## 5. Standard Execution and CI Enforcement

GitHub Actions workflow `.github/workflows/ci.yml` installs pinned `playwright@1.65.2` and executes `node games/selunecraft/tests/run_selunecraftqa.mjs --strict-clean --no-write-canonical --artifacts-dir target/visual-qa/ci-run` immediately after `./bin/selune verify-site` inside job `sim-mcp-wiki-site` (a required input to `release-gate-summary`). Run the same orchestrator locally inside a memory-capped scope after `./games/selunecraft/build_web.sh --frozen`:

```bash
mkdir -p target/visual-qa/local-run
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  node games/selunecraft/tests/run_selunecraftqa.mjs \
    --strict-clean \
    --artifacts-dir target/visual-qa/local-run \
    --out games/selunecraft/spec/receipts/selunecraftqa-latest.json
```

Release and council checklists enforce four binding conditions:

1. All seven suites (`verify-web-v3`, `fault_suite`, `test_kernel_bypass`, `playtest_bot`, `visual_world_suite`, `block_biome_qa_suite`, and `visual_world_mutants`) exit `0` with `gitDirty: false`.
2. Canonical receipt `games/selunecraft/spec/receipts/selunecraftqa-latest.json` matches live `HEAD` subtree hashes and passes `./bin/selune warden gate` (`0` `WD-SCQA-001` findings).
3. All nine PNG panels plus `blocks-all-31-sheet.png` and `biomes-all-5-sheet.png` are directly inspected with zero flat terrain, zero void cliffs, zero floating creatures, zero HUD occlusion, zero clipped controls, and zero flora X-ray holes.
4. Any visual regression discovered during inspection adds a targeted mutant to `visual_world_mutants.mjs` and updates `llm-wiki/SIM.md` before re-running the gate.
