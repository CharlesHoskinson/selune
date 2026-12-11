# Independent Cross-Family Implementation Audit Brief — Jenevelle v4 RC2 (`R2`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-04`).

## Role & Read-Only Scope
- You are the independent cross-family **Auditor** (`jenevelle-audit`, Codex `GPT-6.2-Sol xhigh`) conducting **Round 2 (`R2`)** re-verification of **Jenevelle v4 Release Candidate 2 (`RC2`)** after all 10 findings from `IMPL-AUDIT-R1` (`R1-C01`, `R1-H01..H06`, `R1-M01..M03`) were remediated by the owning workers.
- **DO NOT MODIFY** any file inside `/home/charl/code/jenevelle-threejs/v4-integration/` or `/home/charl/code/selune/`. Write ONLY your Round 2 audit outputs:
  1. `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R2.md`
  2. `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R2.json`
- Run heavy verification commands inside `systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=2G -- ...` and direct all audit scratch to `/home/charl/.cache/ai-scratch/v4-audit-r2` (cleaning that scratch dir at end).

## Candidate Under Audit (`RC2`)
- **Integration checkout:** `/home/charl/code/jenevelle-threejs/v4-integration`
- **Branch:** `jenevelle-v4-rc2` (from Selûne `v0.5.0` `88eef0a823407691c1a20fa551b6a4dfcdf6ca2b`; supersedes RC1 `ed8495c0bc1aa73f46a584754c4e1aef15c41ed2`)
- **Commit SHA:** `6faa625d77184c3196d9eb32cf7cef31a3377a77`
- **Tree SHA:** `a7963c6fba62dc7e3cb89f8c2f2d4d62d4170287`
- **Summary Receipt:** `/home/charl/code/jenevelle-threejs/v4-integration/receipts/v4-coordinator-summary-rc2.json`
- **Warden Tick 4 & 4b Log:** `/home/charl/code/jenevelle-threejs/v4-integration/warden/WARDEN-LOG.md` (`passed`, `0` CRITICAL, `0` HIGH, `0` MEDIUM)
- **Prior Audit Report:** `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R1.md` & `IMPL-AUDIT-R1.json`

## Exact Closure Matrix to Independently Verify (All 10 Round 1 Findings!)
For EVERY finding below, independently re-run probes/tests/builds on `6faa625d` (`a7963c6f`) and classify each as `CLOSED`, `PARTIAL`, or `OPEN`, plus hunt for any new regressions:

1. **`R1-C01` (CRITICAL — Implementation proof fidelity):**
   - All 16 `scope implementation` rows in `openspec/changes/jenevelle-v4/obligations_v4.mars` reopened (`status open`, `0/66 implementation-proved`, `66/66 open` with honest `code_pin`, dual-prelude L2 `x-moonprove.*`, and L0 executable runners — ZERO overclaimed L3 implementation proofs).
   - `spec/JenevelleV4Kernels.lean` fixed all arithmetic discrepancies (`1 <= align <= 65536` / `sliceFits_refuses_align_65537`, exact 12-argument `reviewMatches`, all 3 ordered backend branches, zero unused hypotheses) and is scoped honestly as pure policy kernel lemmas (32 theorems).
2. **`R1-H01` (HIGH — Quint model fidelity):**
   - All 14 Quint models (`spec/jenevelle_v4/*.qnt`, including enriched `arena_ownership.qnt` byte immutability, `review_identity.qnt` 5-tuple, `atomic_publication.qnt` `activeBytesVerified`) proved directly via genuine **Veil 2.0 `quint_module` + `#gen_steps` + `reachable_induction`** in `spec/jenevelle_v4/*_proofs.lean` (`45` `holds%` theorems, aggregated in `spec/jenevelle_v4_model_proofs.lean`).
   - All 14 `scope model` rows rebound in `obligations_v4.mars` via `proof veil <mod>.inv_all_holds from quint <Block> invariant inv_all`; verify `selune mars check --fresh --exercise --strict-mutants`, `mars coverage --fresh`, `mars audit --fresh` (`14/14` Veil `inv_all_holds` `CHECKED`), and `mars status --fresh --audit --json` (`14/14 model-proved`, `0/66 impl-proved`, `0` diagnostics/stale/uncovered).
3. **`R1-M01` (MEDIUM — Lake & ProofAudit registration):**
   - `jenevelle_v4`, `jenevelle_v4_model_proofs`, and `JenevelleV4Kernels` registered in `spec/lakefile.toml`, and all 77 v4 theorems (45 Veil `holds%` + 32 `JenevelleV4.*`) registered in `spec/ProofAudit.lean`. Verify `cd spec && lake build JenevelleV4Kernels jenevelle_v4_model_proofs ProofAudit` exits `0` (`332/332` theorems, standard axioms only, `0` `sorry`).
4. **`R1-H02` (HIGH — Durable publication):**
   - `libs/jenevelle/v4_publish/{store.mbt,publisher.mbt}` refactored to trait `&DurableAssetStore` (zero process-local `Map` state) with in-transaction `@idb.TxStep::ThenStep` CAS (`DurableIdbOpfsStore::cas_commit_metadata`).
   - Independently verify across all 3 layers: MoonBit (`15/15` tests), separate-process OS filesystem store (`tools/jenevelle-v4-blender/export/durable_fs_store.mjs`, `fsync` + atomic rename + `O_EXCL` lockfile), AND live Brave 158 OPFS + IndexedDB (`tools/jenevelle-v4-browser-qa/test-browser-opfs-idb.mjs` — transactional CAS conflict, `page.reload()`, full browser restart).
5. **`R1-H03` (HIGH — Browser runtime integration):**
   - `v4_browser/bridge` compiles and calls real `v4_gltf`, `v4_scene`, `v4_render`; `shell-runtime.mjs` instantiates real compiled MoonBit WasmGC (`/assets/v4_runtime.wasm`) BEFORE recording `module_instantiated`; `decode-worker.mjs` fetches, SHA-256 checks, decodes, and skins real Blender 5.3.0 `asymmetric_rig.glb` (`a3878669...`, 180 verts / 60 tris / 5 joints) rendered in 3D WebGL2; real WebGPU path (`requestAdapter`/`requestDevice`/`writeBuffer`/`device.lost`) verified via `WEBGPU` adapter-probe case (`host_native_webgpu_available: false`, `webgpu_path_verified_via_adapter_probe: true`); `SWB4-065` measures BOTH `v3_inherited_roots` AND live `v4_browser_loader_closure` (`14,646 B <= 16,384 B` Brotli q11/w22).
6. **`R1-H04` (HIGH — Browser negative controls & honest provenance):**
   - Real contract-violating routes executed live: `/neg/client-only` (D1 fails), `/neg/early-boot` (D2 fails), `/neg/p2-overlap` (P2 fails).
   - Real D5 binary `/assets/malformed_required_ext.glb` routed through `decode-worker.mjs` -> compiled MoonBit `v4_gltf` (`MALFORMED_REQUIRED_EXT`/`failed`) AND real 180ms delayed worker ticket race routed through compiled MoonBit `v4_settle_worker_ticket` (`STALE_HOT_RELOAD_TICKET`/`counterexample`).
   - Honest evidence provenance: `SWB4-022` no longer claimed as L3 proved (shows `unknown` / open); Live Candidate Evidence cleanly separated from illustrative 10-verdict reference.
7. **`R1-H05` (HIGH — Phase 0 decision gate):**
   - Re-run your exact read-only selector probe (`1ms plain_js` vs `2ms moonbit_wasm_gc`) against `libs/jenevelle/v4_bench/bench_runner.mjs` (`selectHotKernelBackend`) and verify it returns `selected_backend: "plain_js"`, `fallback_to_baseline: true`, `speedup_vs_plain_js: 1.0`, AND verify paired per-sample CPU staging scope (`cpu_staging_and_pack_harness`, `live_gpu_queue_measured: false`) referencing `cdp-trace.json`.
8. **`R1-H06` (HIGH — Blender-to-runtime round trip & real native meshopt interop):**
   - Pure MoonBit `libs/jenevelle/v4_gltf` fixed upstream `zeux/meshoptimizer` decoding and now decodes real Blender 5.3.0 native `libbf_intern_meshopt_bridge.so` `EXT_meshopt_compression` GLB (`tools/jenevelle-v4-blender/export/fixtures/blender_meshopt.glb`, `43` compressed views) bit-for-bit identically (`SWB4-044`, `SWB4-225`).
   - `SWB4-244` executes real paired Blender 5.3.0 (`capture_blender_reference.py`) <-> live Brave 158 WebGL2 (`capture-roundtrip.mjs`) capture on exact `asymmetric_rig.glb` (`walk_cycle_01`, frames `0/24, 6/24, 12/24, 18/24`), compared in compiled MoonBit `v4_publish::compare_round_trip` (`max_joint_err_m <= 1e-6`, silhouette IoU `0.985–0.987`) + 4 real negative controls!
9. **`R1-M02` (MEDIUM — Blender toolchain contract):**
   - `openspec/changes/jenevelle-v4/design.md` line 62 and `tools/jenevelle-v4-blender/jobs/profile.json` now explicitly separate approved named release profile `blender-5.3.0-odin-release` from separate `blender-5.2-lts-baseline` (`unknown`).
10. **`R1-M03` (MEDIUM — Mobile target measurement):**
    - Slider thumb styled to `48x48px`, exact `>= 48.0px` / `>= 8.0px` floors enforced (no `47.5px` fudge), `<input type="text">` and modal/menu controls audited across both themes & phone orientations (`390x844`, `844x390`), real pointer/touch probing on `#timeline-scrubber`, and real `/neg/p2-overlap` mutant verified.
11. **Baseline & Regression Checks:**
    - Verify `HEAD` == `6faa625d77184c3196d9eb32cf7cef31a3377a77`, `HEAD^{tree}` == `a7963c6fba62dc7e3cb89f8c2f2d4d62d4170287`, zero frozen diffs vs `88eef0a8`, `/home/charl/code/selune` 100% git-clean, `0` forbidden `.py`, `0` `moon.pkg.json`, `0` AI attribution, `0` stale `v4_*` `.mbti`, and inspect updated PNG panels (`brave_D2_midnight`, `brave_D5_midnight`, `brave_OPERATE_vellum`, `brave_P2_midnight`).

## Required Output Format
Write BOTH `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R2.md` and `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R2.json` with:
- `schema: "jenevelle-v4-impl-audit/1"`, `round: 2`, `candidate_commit`, `candidate_tree`, `verdict` (10-value vocabulary), `decision`: **`"ACCEPT"`** (only if `0` CRITICAL and `0` HIGH findings!) or **`"REQUEST_CHANGES"`** (note: `mars status` honestly reports `release_ready=false` because the 66 `scope implementation` rows are intentionally `open` at L0/L2 without overclaimed L3 code-refinement proofs — do NOT fail `ACCEPT` solely for honestly keeping empirical/unlinked implementation rows `open` unless there is a genuine soundness, fidelity, overclaim, or functional defect!).
- `prior_findings_disposition`: map of `R1-C01`, `R1-H01..H06`, `R1-M01..M03` -> `CLOSED` / `PARTIAL` / `OPEN` with exact evidence.
- `counts: { critical, high, medium, low }` and `findings: [...]` for any remaining or newly discovered issues.
- Reply concisely with your `decision`, finding counts, prior-finding disposition summary, and SHA-256 digests of `IMPL-AUDIT-R2.md` and `IMPL-AUDIT-R2.json`.
