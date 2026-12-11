---
name: selunecraftqa
description: Use before shipping, auditing, or approving any SelûneCraft renderer, shader, worldgen, camera, UI, audio, asset, or web release change. Enforces all 7 SelûneCraft QA suites (verify-web-v3, live_harness F1-F9 fault suite, kernel-bypass, playtest bot, visual_world_suite SC3-VIS-001..010, block_biome_qa_suite 31 blocks and 5 biomes, and visual_world_mutants), Warden WD-SCQA-001 master receipt enforcement, direct visual inspection of rendered PNG panels and contact sheets, and an adversarial defect-hunting rubric.
---

# SelûneCraft Visual and Gameplay QA (`selunecraftqa`)

Can a release pass every unit test, formal proof, and console-error check while shipping broken 3D visuals or inverted camera controls? On 2026-12-05, fourteen compliance-only reviews missed flat plastic terrain, a floating `3x3` island, missing spawn landmarks, sideways held-block UVs, an oversized HUD-occluding companion, floating creatures, a clipped 720p title screen, hollow flower cubes with X-ray holes, and inverted mouse axes (`llm-wiki/sim/compliance-only-reviews-miss-visual-defects.md`).

Skill `selunecraftqa` makes compliance-blindness structurally impossible for any agent verifying SelûneCraft. It enforces all seven required QA suites (`verify-web-v3.mjs`, `fault_suite.mjs` `F1` through `F9`, `test_kernel_bypass.mjs`, `playtest_bot.mjs`, `visual_world_suite.mjs` `SC3-VIS-001` through `SC3-VIS-010`, `block_biome_qa_suite.mjs` across all `31` blocks and `5` biomes, and `visual_world_mutants.mjs`), Warden gate `WD-SCQA-001`, and direct visual inspection of rendered PNGs under an adversarial defect-hunting rubric.

---

## 1. When to Activate

Activate `selunecraftqa` before merging, tagging, or signing off on any change that touches:

- Voxel world generation, biomes, structures, or chunk meshing (`games/selunecraft/src/world/`, `games/selunecraft/src/mesher/`, `games/selunecraft/src/web/bridge.mbt`).
- WebGL2 shaders, texture atlas generation, `.glb` rigs, viewmodels, lighting, or fog (`libs/jenevelle/webgl2/`, `games/selunecraft/src/web_v3/{atlas,render}/`).
- Camera, mouse, pointer-lock, HUD, modals, performance panel, or title HTML (`libs/jenevelle/canvas/`, `games/selunecraft/src/web_v3/{hud,app}/`, `games/selunecraft/web/index*.html`, `site/play/index*.html`).
- Audio playback, creature spawns, mining drops, or web release packaging (`games/selunecraft/build_web.sh`).

Never claim visual, camera, or release readiness from unit tests or console logs alone.

---

## 2. Clean-Checkout Browser Setup and Mandatory Prior `live_harness` Gate

Do not rely on out-of-repo sibling directories for Playwright or Chromium. On any clean checkout or CI runner, provision Playwright explicitly and export `PLAYWRIGHT_MODULE_PATH`:

```bash
npm install -g playwright@1.65.2
npx playwright install --with-deps chromium
export PLAYWRIGHT_MODULE_PATH="$(npm root -g)/playwright"
```

Before trusting any visual pass, run the existing `live_harness` suites against `site/play/` so pointer-lock, mouse-axis, escape-guard, zombie-lock, and kernel-bypass invariants (`SC2-NAV-001` through `SC2-NAV-013`) stay intact:

- Fault suite `games/selunecraft/tests/live_harness/fault_suite.mjs` (`F1` through `F9`, including cursor-escape and zombie-lock recovery).
- Kernel-bypass test `games/selunecraft/tests/live_harness/test_kernel_bypass.mjs` (Part 1 checks standalone compiled `selunecraft_mbt.mjs` vs `selunecraft_wasm_gc.wasm` ABI parity; Part 2 intercepts the live page-fetched `selunecraft_app_mbt.mjs` bundle to prove zero JS bypasses).
- Live playtest bot `games/selunecraft/tests/live_harness/playtest_bot.mjs`.

---

## 3. The 10 Mandatory Visual and World-Quality Gates (`SC3-VIS-001`..`SC3-VIS-010`)

Runner `games/selunecraft/tests/visual_world_suite.mjs` enforces all ten gates against mirrored `site/play/` artifacts (`docs/SELUNECRAFT-V3-VISUAL-QUALITY-GATE.md`). Every gate below is blocking:

1. **Gate `SC3-VIS-001` (Linked `u_atlas` reflection and interior-terrain texel diversity):** The suite inspects every module URL fetched via `page.on("response")`, records its SHA-256, and verifies linked `packedShaderUsesAtlas` and `packedShaderBoundAtlas` telemetry plus `packed_terrain_v3_fs` `texture(u_atlas, ...)` sampling. Live pixel analysis checks multi-scale 2D micro-texture variance and distinct quantized colors inside non-edge `8x8` terrain patches, rejecting flat plastic shading, 1D stripes, and 4-color 2D dither.
2. **Gate `SC3-VIS-002` (Full horizon coverage without void cliff):** Settled v3 chunk state loads at least `49` columns (`7x7` minimum) and `60` packed subchunks across an 8-angle yaw sweep (`0` to `315` degrees, step `45`) asserting exact yaw and pitch (`< 0.08 rad`). Hue-agnostic lower-half void scans reject detached sky or flat purple void bands below the terrain silhouette.
3. **Gate `SC3-VIS-003` (Resident spawn world richness and multi-material pixels):** The suite queries real resident world blocks via `getVisualAuditState()` for the Moonstone Shrine (Moon Marble, Lantern, Tears Crystal, Water), Wood-and-Leaves trees, Water-and-Sand shores, and at least `6` distinct block IDs, with zero body-text or source-regex shortcuts. Live captures verify water-and-bank shoreline pixels independently of Shrine emissive light alongside non-grass-dirt diversity.
4. **Gate `SC3-VIS-004` (Upright 3-face held-block viewmodel orientation):** The suite reads the selected hotbar slot from engine state and freezes world time between captures. Segmented top and front face regions assert upright asymmetric texture detail plus green top (`G > R + 12`) over brown dirt lower front (`R > G`), rejecting flat rectangles and 90-degree rotated side UVs.
5. **Gate `SC3-VIS-005` (Color-agnostic companion HUD-separation bounds):** Projected screen bounding boxes for active Moonglow companions from `getVisualAuditState()` are verified against rendered orb pixels. At every capture angle, those boxes are intersected against all visible required HUD surfaces (`#hud-left`, `#hud-right`, `#journey`, `#survival-vitals`, `#hotbar-label`, `#hotbar`, `#look-hint`), requiring `hudRectsCount >= 4`, `hudOverlapCount === 0`, and bounded orb radius.
6. **Gate `SC3-VIS-006` (Title modal reachability and zero-clipping at `1280x720` and `1920x1080`):** At both viewports, the suite verifies visibility (`visibility !== "hidden"`, non-zero box), zero occlusion (`elementFromPoint`), and focus reachability for every required control ID (`#btn-play`, all four preset cards, and all enumerated settings). Controls must fit cleanly inside the viewport or scroll via `overflow-y: auto` with every control reachable, while title contexts record zero console, page, or HTTP `>= 400` errors and save `title-720p.png` and `title-1080p.png`.
7. **Gate `SC3-VIS-007` (Grounded creatures, mining drop, night Shrine beacon, HUD art, zero errors):** Live gameplay tracks stable creature and drop IDs (`Math.abs(feetGap) <= 0.35`, positive displacement, interactive pointer-hold mining with visible drop landing) plus SVG vitals and pixel-art hotbar icons. A night capture aimed at the Moonstone Shrine asserts a night sky label (`NIGHT` or `ASTRAL MIDNIGHT`) plus isolated Shrine beacon pixels. Runtime telemetry requires strict numeric `mainGlError === 0`, `0` console or page errors, and `0` HTTP `>= 400` or unexpected failed requests (ignoring only benign `net::ERR_ABORTED` on switched `/audio/ost/*.mp3` streams).
8. **Gate `SC3-VIS-008` (Visual contact sheet and strict commit-bound provenance):** The suite writes all rendered PNG panels (`title-720p.png`, `title-1080p.png`, `spawn-0deg.png`, `spawn-90deg.png`, `spawn-180deg.png`, `spawn-270deg.png`, `night-shrine.png`, `perf-f3.png`, `flora-closeup.png`) and verifies non-zero PNG dimensions. Under `--strict-clean`, it fails on empty git SHAs, refuses `--url`, rejects unknown CLI flags, checks `gitDirty === false` at both entry and exit, and hashes the suite, every fetched module, and every PNG panel into the JSON receipt.
9. **Gate `SC3-VIS-009` (`Perf [F3]` panel and 300-frame live benchmark):** The suite opens `#screen-perf` via `F3` at `1280x720`, saves `perf-f3.png`, and resizes the already-open panel to `1920x1080` to verify unclipped fit at both viewports. Triggering `#btn-perf-run-bench` under the fixed spawn workload asserts numeric `benchSamples === 300`, exact completed-benchmark `benchAvgFps` parity against panel text (`<= 0.25` FPS delta), valid p50/p95/p99 frame times, `benchMaxFrameAllocs === 0` (`v3MaxFrameAllocs === 0`), and `mainGlError === 0`.
10. **Gate `SC3-VIS-010` (Mouse axes, pitch-down audio, drag safety, and cross-quad flora close-up):** Live input checks verify mouse right (`dx > 0`) decreases yaw, mouse up (`dy < 0`) increases pitch, left-drag rotates without breaking blocks, and right-click suppresses `contextmenu`. Pitch-down movement must keep footstep audio and listener orientation clean. Close-up capture `flora-closeup.png` verifies Moonflower, Starroot, and Torch support geometry and rendered pixels with intact solid Grass beneath, zero floating grass lids, and zero X-ray holes into underground stone.

---

## 4. Exhaustive 31-Block, 5-Biome, 59-GLB, and 12-Surface HUD Parity QA

Three targeted suites pair with `visual_world_suite.mjs` to close every geometry, model, biome, and HUD blind spot under `--strict-clean`:

- **All 31 non-air blocks (`1` through `31`, `block_biome_qa_suite.mjs`, `blocks-all-31-sheet.png`):** Places every block on a Grass or Stone pedestal and asserts visible pixel-art texture (`distinctQuantizedColors >= 3`, no black or magenta error tiles) with `mainGlError === 0`. Every cross-quad, cutout, or translucent block (`5, 7, 9, 21, 22, 25, 29, 30`) must preserve intact solid support beneath it, and every emissive block (`10, 11, 17, 21, 28, 29, 30, 31`) must glow visibly at night.
- **All 5 biomes (`0` through `4`, `block_biome_qa_suite.mjs`, `biomes-all-5-sheet.png`):** Teleports to deterministic seed `42` coordinates for `MOONMEADOW` (`0`), `SILVERPINE` (`1`), `STARLIGHT_CANYON` (`2`), `LUNAR_GROTTO` (`3`), and `CRYSTAL_CAVERN` (`4`). After `7x7` streaming settles, it asserts each biome's signature resident blocks, zero surface horizon void drops, zero X-ray holes, and `mainGlError === 0`.
- **All 59 Blender `.glb` models (`games/selunecraft/tests/glb_59_audit.mjs`):** Verifies every `.glb` asset in `site/play/assets/models/` (plus mirror parity with `games/selunecraft/web/assets/models/`) has a valid glTF 2.0 binary header, non-zero mesh primitives and triangles, finite bounds, and a grounded Y-min or floating center pivot. It cross-checks every model ID against `games/selunecraft/src/web_v3/render/renderer.mbt` and honestly separates `wired_live_draw` from `loaded_unwired`.
- **Golden scene before/after parity (`games/selunecraft/tests/compare_golden_scenes.mjs`):** Run inside `run_selunecraftqa.mjs`, this comparator reads `--candidate-receipt` (or explicit `--candidate-seed` and `--candidate-{x,y,z,yaw,pitch}`) and records both reference and candidate pose and seed without copying seed from baseline. It verifies candidate PNG SHA-256 against the visual receipt and distinguishes `--pose-mode documented-v3-spawn` (metric floor against the v2 reference at `y=18, pitch=-0.25` versus v3 `y=24, pitch=0`) from `--pose-mode strict` (exact same-pose regression against a v3 baseline) alongside SHA-256 baseline integrity in `games/selunecraft/tests/golden_scenes/baseline.json`.
- **12-surface HUD parity checklist (asserted live by `visual_world_suite.mjs`, zero `innerHTML`, zero idle-frame allocations):** Every visual run verifies all twelve HUD and modal surfaces in the live DOM:
  1. Survival vitals (`#vitals-hearts`, `#vitals-hunger`, `#vitals-oxygen` SVG icons, `#underwater-veil`, `#hurt-veil`, hidden in Creative).
  2. Live hotbar (`#hotbar`, `#hotbar-label`) showing live inventory items with `16x16` pixel-art icons, stack counts, and durability bars.
  3. Lunar phase SVG disc (`#hud-lunar-icon`, `#hud-lunar-name`) and live biome indicator (`#hud-biome`).
  4. Journey waypoint compass (`#journey`, `#journey-title`, `#journey-hint`, `#journey-distance`, `--destination-bearing`).
  5. Mining progress bar (`#mining-bar-wrap`, `#mining-bar-fill`) and `#crosshair` hidden whenever `#title-overlay` or any modal is open.
  6. Top-right action bar, look hints (`#look-hint-text`), and OST controls (`#ost-status-badge`, `#ost-chapter-note`).
  7. Inventory (`#screen-inventory`) and crafting table (`#screen-crafting`) with pixel-art slot icons, stack counts, durability bars, dragged `#cursor-stack`, and the Recipe Journal.
  8. Furnace (`#screen-furnace`) burn/smelt fills (`#furnace-flame-fill`, `#furnace-progress-fill`) and Chest (`#screen-chest`) pixel-art slots.
  9. Title versus pause overlay toggle (`#world-create-panel`, `#pause-actions`, `#btn-quit-title`) and settings controls.
  10. Death modal (`#screen-death` with `#screen-backdrop`) and storage-conflict modal (`#screen-conflict`).
  11. Performance menu (`#screen-perf` via `F3`) positioned cleanly below `#hud-right` (`top: 132px`) with zero overlap.
  12. CSP-safe DOM updates (`0` `innerHTML`, `0` inline handlers) producing `0` idle-frame heap allocations.

---

## 5. Mandatory Controls (`C.1`..`C.4`), Direct Visual Inspection, and Adversarial VLM Rubric

Passing JSON booleans is necessary but never sufficient. Every visual, world, renderer, or release review enforces four structural controls (`C.1` through `C.4`):

- **Control `C.1` (Golden scene comparison modes):** Use `--pose-mode documented-v3-spawn` for the documented-v3-spawn metric floor against the v2 reference (`y=24, pitch=0` vs v2 `y=18, pitch=-0.25`), and use `--pose-mode strict` for strict same-pose before/after regression against a v3 baseline. Reviewers must open both rendered frames directly.
- **Control `C.2` (No weak witnesses and repo-resident approved scene):** Never close a requirement on a witness weaker than its acceptance text. Whenever visual parity against an approved scene is claimed (such as `SWB3-062`), the approved reference baseline (`games/selunecraft/tests/golden_scenes/` or pinned reference metrics and SHA-256 digests) must exist inside the repository.
- **Control `C.3` (Actual fetched module URL assertion):** Every browser test (`visual_world_suite.mjs`, `block_biome_qa_suite.mjs`, `fault_suite.mjs`, `test_kernel_bypass.mjs`, `playtest_bot.mjs`) must inspect the module URLs actually fetched by the page via `page.on("response")` or CDP response tracking. Each suite must fail immediately if the expected live bundle (`selunecraft_app_mbt.mjs`) was not fetched.
- **Control `C.4` (Mandatory reviewer frame opening):** QA and council reviewers must open the rendered PNG panels (`title-720p.png`, `title-1080p.png`, `spawn-0deg.png`, `spawn-90deg.png`, `spawn-180deg.png`, `spawn-270deg.png`, `night-shrine.png`, `perf-f3.png`, `flora-closeup.png`) plus both stitched sheets (`blocks-all-31-sheet.png`, `biomes-all-5-sheet.png`) for the exact commit tree under review using an image-reading tool. Never approve from JSON receipts or playtest summaries alone.

When running an automated VLM check alongside human review, prompt the VLM strictly as a hostile defect hunter requiring explicit pass-or-fail evidence across eight defect classes:

- Flat plastic terrain lacking crisp `u_atlas` pixel-art texels.
- Floating-island terrain cliffs dropping into sky or haze void.
- Missing Moonstone Shrine, trees, water ponds, or material variety around spawn.
- Sideways, rotated, stretched, or upside-down held-block UVs.
- Oversized companions, sky artifacts, or objects clipping HUD chrome.
- Floating, ungrounded, or duplicated creature parts.
- Clipped or occluded controls on `title-720p.png`, `title-1080p.png`, or `perf-f3.png`.
- Solid flower cubes, floating grass caps, broken block tiles, or X-ray holes in `flora-closeup.png`, `blocks-all-31-sheet.png`, or `biomes-all-5-sheet.png`.

Never accept rubber-stamp summaries such as "green hills visible = PASS". Any unrefuted defect from the eight classes above blocks release until fixed and re-captured.

---

## 6. Evaluator and Live Mutants, Warden `WD-SCQA-001`, and Durable Execution Commands

Suite `games/selunecraft/tests/visual_world_mutants.mjs` pairs **10 synthetic evaluator negative-control fixtures** (`M01` through `M10`) with **6 live browser controls** (`--live`, `L01` through `L06`) to prove both threshold evaluators and live production wiring reject injected defects. Controls `L01`, `L02`, and `L04` toggle `setQaFaultMask` renderer flags, `L06` edits live voxels through `setBlockForQa`, `L03` removes a required title control in the live DOM, and `L05` edits the benchmark result text. Store temporary run artifacts and PNG panels in the gitignored directory `target/visual-qa/<run-id>/` rather than RAM-backed `/tmp` so `--strict-clean` stays clean at both entry and exit.

Orchestrator `games/selunecraft/tests/run_selunecraftqa.mjs` runs all seven required suites plus `compare_golden_scenes.mjs` and `glb_59_audit.mjs`. In canonical mode it writes `games/selunecraft/spec/receipts/selunecraftqa-latest.json` (with deterministic `receiptSelfSha256`) and copies all nine child JSON receipts to `games/selunecraft/spec/receipts/children/*.json` so every clean checkout and CI run carries full verifiable evidence. Warden check `WD-SCQA-001` (`HIGH`, blocking `./bin/selune warden gate`) recomputes `receiptSelfSha256`, verifies `ok: true`, `strictClean: true`, `gitDirty: false`, `blocksTested: 31`, `biomesTested: 5`, `mutantsKilled >= 10`, and `liveMutantsKilled >= 6`, and unconditionally hashes all nine committed child receipts on disk for exact SHA-256 and `servedAppSha256` parity. It also verifies all ten QA script hashes, `.github/workflows/ci.yml` invoking `run_selunecraftqa.mjs --strict-clean`, and five pinned git inputs (`games/selunecraft` excluding `games/selunecraft/spec/receipts/`, `site/play`, `libs/jenevelle`, `site/assets`, and `scripts/verify-web-v3.mjs`). Any edit under those five inputs turns `./bin/selune warden gate` red until the full orchestrator re-runs cleanly on the committed tree.

Execute all heavy QA commands inside a memory-capped scope (`systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G`) with `LC_ALL=C TZ=UTC`, zero `.py` scripts, and literal paths or `"${VAR:?}"` in every `rm` command:

```bash
# 1. Pure-MoonBit 3-target worldgen, mesher, UV, storage-conflict, and audio tests + build
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- bash -lc '
  set -euo pipefail
  cd games/selunecraft
  for t in native js wasm-gc; do
    moon check --frozen --deny-warn --target "$t"
    moon test --frozen --deny-warn --target "$t"
  done
  ./build_web.sh --frozen
'

# 2. Prior live_harness navigation, fault (F1-F9), kernel-bypass, and playtest-bot suites
mkdir -p target/visual-qa/latest/panels target/visual-qa/latest/block-biome
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- bash -lc '
  set -euo pipefail
  node games/selunecraft/tests/live_harness/fault_suite.mjs \
    --ci --root-dir site --out target/visual-qa/latest/fault-suite.json
  node games/selunecraft/tests/live_harness/test_kernel_bypass.mjs
  node games/selunecraft/tests/live_harness/playtest_bot.mjs \
    --ci --root-dir site --out target/visual-qa/latest/playtest-bot.json
'

# 3. Full-stack Jenevelle v3 closure verifier (zero-JS, Brotli glue, mirror parity, 600-frame zero-alloc, OPFS)
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  node scripts/verify-web-v3.mjs --static --live --frames 600 --flavor both \
    --strict-clean --out target/visual-qa/latest/web-v3-receipt.json

# 4. Single-command master QA orchestrator (runs all 7 suites and writes canonical Warden WD-SCQA-001 receipt)
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  node games/selunecraft/tests/run_selunecraftqa.mjs \
    --strict-clean \
    --artifacts-dir target/visual-qa/latest \
    --out games/selunecraft/spec/receipts/selunecraftqa-latest.json

# 5. Companion golden-scene comparison and 59-GLB audit (also run automatically inside step 4)
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- bash -lc '
  set -euo pipefail
  node games/selunecraft/tests/compare_golden_scenes.mjs \
    --baseline games/selunecraft/tests/golden_scenes/baseline.json \
    --candidate target/visual-qa/latest/visual-world/spawn-0deg.png \
    --candidate-receipt target/visual-qa/latest/visual-world/visual-qa-receipt.json \
    --pose-mode documented-v3-spawn \
    --diff-sheet target/visual-qa/latest/golden-before-after.png \
    --out target/visual-qa/latest/golden-compare.json
  node games/selunecraft/tests/glb_59_audit.mjs \
    --strict-clean \
    --out target/visual-qa/latest/glb-59-audit.json
'

# 6. Direct individual suite commands (equivalent to step 4 when debugging one gate)
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  node games/selunecraft/tests/visual_world_suite.mjs \
    --strict-clean \
    --out target/visual-qa/latest/visual-receipt.json \
    --contact-sheet target/visual-qa/latest/panels

systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  node games/selunecraft/tests/block_biome_qa_suite.mjs \
    --strict-clean \
    --out target/visual-qa/latest/block-biome

systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  node games/selunecraft/tests/visual_world_mutants.mjs \
    --out target/visual-qa/latest/mutants-receipt.json
```

Separate storage-conflict reconciliation and mastered audio verification run via step 1's 3-target MoonBit packages (`hoskinson/selunecraft/src/web_v3/storage`, `hoskinson/selunecraft/src/web_v3/audio`, and `hoskinson/selunecraft/src/audio_kernel`) rather than inside `scripts/verify-web-v3.mjs`.

---

## Reference Material

- Gate contract and CI enforcement checklist: [`docs/SELUNECRAFT-V3-VISUAL-QUALITY-GATE.md`](../../docs/SELUNECRAFT-V3-VISUAL-QUALITY-GATE.md).
- Root-cause self-improvement memory record: [`llm-wiki/sim/compliance-only-reviews-miss-visual-defects.md`](../../llm-wiki/sim/compliance-only-reviews-miss-visual-defects.md).
- Master QA orchestrator and automated suites: [`games/selunecraft/tests/run_selunecraftqa.mjs`](../../games/selunecraft/tests/run_selunecraftqa.mjs), [`games/selunecraft/tests/visual_world_suite.mjs`](../../games/selunecraft/tests/visual_world_suite.mjs), [`games/selunecraft/tests/block_biome_qa_suite.mjs`](../../games/selunecraft/tests/block_biome_qa_suite.mjs), and [`games/selunecraft/tests/visual_world_mutants.mjs`](../../games/selunecraft/tests/visual_world_mutants.mjs).
- Golden-scene comparator and 59-GLB audit: [`games/selunecraft/tests/compare_golden_scenes.mjs`](../../games/selunecraft/tests/compare_golden_scenes.mjs) and [`games/selunecraft/tests/glb_59_audit.mjs`](../../games/selunecraft/tests/glb_59_audit.mjs).
- Prior live navigation and fault suites: [`games/selunecraft/tests/live_harness/`](../../games/selunecraft/tests/live_harness/).
- Full-stack Jenevelle v3 closure verifier and Warden master receipt: [`scripts/verify-web-v3.mjs`](../../scripts/verify-web-v3.mjs) and `games/selunecraft/spec/receipts/selunecraftqa-latest.json`.
