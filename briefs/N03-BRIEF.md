# Worker N03 (`worker-03`) Brief — Frame Staging & Render Backends (`SWB4-021..040`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_render`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/frame-staging-and-render-backends`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-03`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_bench/phase0-decision.json` (Phase 0 measured backend decision — consume explicitly!)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/frame-staging-and-render-backends/spec.md` (`SWB4-021`..`SWB4-040`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 13-26, 80-128)
- Read-only v3 reusable interfaces (DO NOT MODIFY frozen packages!):
  - `libs/jenevelle/wasm_bridge/arena/pkg.generated.mbti` (`StagingArena`)
  - `libs/jenevelle/worker/pkg.generated.mbti` (`WorkerPool`)
  - `libs/jenevelle/webgl2/pkg.generated.mbti` (`BrowserWebGL2Port`)
  - `libs/jenevelle/proofs/pkg.generated.mbti` (`v3_upload_fits`, `v3_worker_admit`)

## Deliverables
1. **Pure MoonBit package `libs/jenevelle/v4_render/`** (`moon.pkg` importing `hoskinson/jenevelle/proofs`, `hoskinson/jenevelle/wasm_bridge/arena`, `hoskinson/jenevelle/worker`, `hoskinson/jenevelle/webgl2`; `pkg.generated.mbti`; ZERO `.py`; passes `moon check --frozen --deny-warn` & `moon test --frozen --deny-warn` on `js`, `native`, `wasm-gc`):
   - `SWB4-021` Generated ABI admission: validate full manifest SHA-256 digest & ABI version before startup; refuse mismatch/tampered manifest.
   - `SWB4-022` Staged slice bounds: reuse `v3_upload_fits` + `StagingArena` with subtraction-from-capacity bounds & alignment check; reject overflow or misalignment (with mutant control!).
   - `SWB4-023` Frame upload batches: `FrameEnvelope { scene_revision, frame_index, renderer_gen, arena_gen, spans, draw_cmds }` validated atomically before dispatch; emits ONE host upload batch per uploaded frame (separately counting host boundary crossings vs destination writes); negative control catches per-object upload mutant!
   - `SWB4-024` Worker reply identity: `V4WorkerTicket { scene_revision, clip_id, artifact_digest, request_gen, world_epoch }` reusing `v3_worker_admit`; settle only exact active ticket; release leases by original ticket on stale/cancelled/timed-out replies.
   - `SWB4-025` Renderer fallback ordering: explicit ordered selection `WebGPU -> BrowserWebGL2Port -> StaticStepView`, with explicit backend availability states and negative controls.
   - `SWB4-026` GPU context recovery: on device/context loss, render static checkpoint, retire all previous renderer generation handles, preserve `(scene_revision, clip_id, timestamp, selected_object, camera_bookmark, visible_focus)` in TEA state, and restore matching snapshot on recovery with `Retry GPU Context` / `Continue in Step View` events.
   - `SWB4-027` Hidden page suspension: pause `requestAnimationFrame` scheduling and `WebAudioMixer` activity whenever document becomes hidden; resume cleanly on visible.
   - `SWB4-028` Reduced motion step mode: obey `prefers-reduced-motion: reduce` before starting render loop (Step mode, 0ms spatial transitions, no autoplay).
   - `SWB4-038` Arena ownership fencing: lease -> publish (immutable) -> consume/retire lifecycle; invalidate views on memory growth or generation increment; reject write-after-publish or double-retire.
   - `SWB4-039` Exact 10-value evidence badges: strict `EvidenceVerdict` enum with exact 10 values (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and canonical badge mapping; reject non-canonical strings.
   - `SWB4-040` Hidden GPU resource generation: reject any GPU resource handle carrying an earlier `renderer_gen` (context-loss retirement mutant!).
   - Export typed state events (`V4RuntimeEvent`) consumed by `N10` (`v4_browser`) for semantic status, focus, refusal, and suspension.
   - For browser-surface requirements `SWB4-029`..`SWB4-037`: implement pure MoonBit contract validators in `v4_render` AND invoke `N10`'s live browser case runner (`tools/jenevelle-v4-browser-qa/run-case.mjs`) in `checks/acceptance/frame-staging-and-render-backends` so EVERY requirement `SWB4-021`..`SWB4-040` executes real acceptance + negative controls!
2. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/frame-staging-and-render-backends`** (`chmod +x`):
   - Handles ALL 20 requirements `SWB4-021`..`SWB4-040`, executing real MoonBit tests/mutants + `N10` browser QA invocations for the exact requested ID, exiting `0` only on real pass.
3. **`libs/jenevelle/v4_render/receipt.json`** (L0 empirical receipt, exact verdicts, Phase 0 profile consumed, SHA-256 digests, and exported pure transition/predicate list for `N04`).
