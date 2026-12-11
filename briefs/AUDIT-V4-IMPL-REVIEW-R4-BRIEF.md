# Independent Cross-Family Implementation Audit Brief — Jenevelle v4 RC4 (`R4`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-04`).

## Role & Read-Only Scope
- You are the independent cross-family **Auditor** (`jenevelle-audit`, Codex `GPT-6.2-Sol xhigh`) conducting **Round 4 (`R4`)** software verification of **Jenevelle v4 Release Candidate 4 (`RC4`)** (3D animation WebGL2/WebGPU glTF library in MoonBit 1.0 RC1) after all 4 findings from your `IMPL-AUDIT-R3` report (`R3-H01`, `R3-H02`, `R3-H03`, `R3-M01`) were fixed by the owning engineering cells (`N09`, `N10`, plus `N01`/`N03` RC4 trace/decision SHA sync).
- **DO NOT MODIFY** any file inside `/home/charl/code/jenevelle-threejs/v4-integration/` or `/home/charl/code/selune/`. Write ONLY your Round 4 audit reports:
  1. `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R4.md`
  2. `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R4.json`
- Run heavy build or test commands inside `systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=2G -- ...` and direct temporary output to `/home/charl/.cache/ai-scratch/v4-audit-r4` (cleaning that scratch dir at end and reporting GiB freed).
- **Verification scope:** Use static source review plus the existing repository test and acceptance suites (`checks/requirement`, `durable_fs_store.mjs --self-test`, `test_compiled_browser_durable.mjs`, `test-browser-opfs-idb.mjs`, `run-case.mjs`, `moon test`, `moon prove`, `lake build`, `selune mars`). Do NOT author custom OS process or lock-race scripts.

## Candidate Under Audit (`RC4`)
- **Integration checkout:** `/home/charl/code/jenevelle-threejs/v4-integration`
- **Branch:** `jenevelle-v4-rc4` (from Selûne `v0.5.0` `88eef0a823407691c1a20fa551b6a4dfcdf6ca2b`; supersedes RC1 `ed8495c0`, RC2 `6faa625d`, RC3 `0fbc051a`)
- **Commit SHA:** `b293717f8aff26363f127119de67e349597f124a`
- **Tree SHA:** `8df7c34972fb64e36e3077615f60eacffb264426`
- **Summary Receipt:** `/home/charl/code/jenevelle-threejs/v4-integration/receipts/v4-coordinator-summary-rc4.json`
- **Warden Tick 6 Log:** `/home/charl/code/jenevelle-threejs/v4-integration/warden/WARDEN-LOG.md` (`sha256: cc0a4ad2e0b3fd6f3cda550f4c8038ace1f431668bdfd33fe3999704d36fad35`, `passed`, `0` CRITICAL, `0` HIGH, `0` MEDIUM in v4 RC4 scope)
- **Clean RC4 Verification Logs:**
  - `receipts/rc4-74req-sweep.log` (`sha256: 5f98e08dbd05e03d7ad83d703a90f713aff8a16aa5422dfba2f3e700938ba66f`, `74/74` passed)
  - `receipts/rc4-moonbit-formal-v3.log` (`sha256: 25554ad3f501464f1851d7086b93f66d4623098713df083ba982ded1c8ec7c10`, `GATE_BATTERY_RC=0`, all 8 `v4_*` + 3 JS bridges `js`/`native`/`wasm-gc`, 5 v3 carry-forward packages, dual-prelude `moon prove`, Lake `ProofAudit` `332/332`, MARS `--exercise --strict-mutants` & `--audit`)
- **Prior Audit Report:** `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R3.md` & `IMPL-AUDIT-R3.json`

## Round 3 Defect Closure Summary to Verify (All 4 Findings)
Please independently verify each fix via source review and existing repository suites, classify each as `CLOSED`, `PARTIAL`, or `OPEN`, and check for regressions:

1. **`R3-H01` (HIGH — Filesystem metadata lock serialization via kernel `flock(2)`):**
   - `tools/jenevelle-v4-blender/export/durable_fs_store.mjs`: replaced user-space `meta.lock` rename/unlink reclamation with kernel-released `flock(2)` (`/usr/bin/flock -x -w 10 meta/meta.lock node durable_fs_store.mjs --locked-op`). `meta/meta.lock` is permanent and never unlinked or renamed (`lock_inode_unchanged: true`).
   - Extended `durable_fs_store.mjs --self-test` and `openspec/changes/jenevelle-v4/checks/acceptance/asset-publication-and-round-trip` (`SWB4-242`, `SWB4-245`) with simultaneous 3-contender handoff cases alongside direct abrupt-termination recovery and `R2-C01` same-digest immutability.
2. **`R3-H02` (HIGH — Two-tab idempotent OPFS staging before strict IndexedDB CAS):**
   - `libs/jenevelle/v4_publish/browser_durable{,_js,_other}.mbt`: `browser_opfs_host_stage_immutable` serializes per-digest OPFS staging via W3C `navigator.locks.request("jenevelle-v4-opfs-stage:" + opfsDir + "/" + filename, ...)` (with graceful fallback), performs a verified SHA-256 readback fast path when the destination already matches, retries transient OPFS contention errors with backoff, and releases the Web Lock strictly before entering the `@idb.BrowserIndexedDb` `ThenStep` CAS transaction.
   - Verify via source review, `moon test` on `v4_publish`, `tools/jenevelle-v4-blender/export/test_compiled_browser_durable.mjs` (includes 6 consecutive two-tab same-digest races), and repeated runs of `tools/jenevelle-v4-browser-qa/test-browser-opfs-idb.mjs` (confirming `1` winner + `1` `CAS_CONFLICT`, zero `OPFS_WRITE_FAILED`).
3. **`R3-H03` (HIGH — WebGPU startup failure canvas replacement):**
   - `tools/jenevelle-v4-browser-qa/assets/shell-runtime.mjs`: added shared `resetGpuState()`, tracked `webgpuContextBound` immediately on `canvas.getContext("webgpu")`, and on any failure/exception after binding clears partially initialized WebGPU state, calls `unconfigure()`, and replaces the WebGPU-bound `<canvas>` via `replaceSceneCanvas()` before calling `initWebGLContext()`.
   - Extended `tools/jenevelle-v4-browser-qa/run-case.mjs` (`WEBGPU`) with a live Brave startup-exception-after-`getContext("webgpu")` check verifying the old `<canvas>` refuses `getContext("webgl2")`, a fresh `<canvas>` is swapped in, and live WebGL2 recovers rendering the solid skinned rig (alongside the existing post-`device.lost` recovery check).
   - `target/visual-qa/receipt.json` continues to record `host_native_webgpu_adapter_available: false` and `native_webgpu_device_evidence: "unknown"`.
4. **`R3-M01` (MEDIUM — Workbench artifact digest-to-receipt provenance binding):**
   - `tools/jenevelle-v4-browser-qa/common.mjs`: bound all 4 Workbench artifacts (`asymmetric_rig.glb`, `asymmetric_rig_meta.json`, `v4_runtime.wasm`, `v4_browser_bridge.mjs`) strictly to verified on-disk candidate receipts (`tools/jenevelle-v4-blender/export/receipt.json` and `libs/jenevelle/v4_browser/receipt.json`) AND exact 64-char SHA-256 matches (`unknown`/`Created` when receipt evidence is absent, unverified, or mismatched).
   - Added `/neg/unmatched-digest-operate` in `server.mjs` and verified it in `run-case.mjs` (`OPERATE`): present on-disk assets with mismatched receipt digests render `unknown` / `Created`, while positive `/operate` renders `asset-1..4` as `passed` / `Sealed`.
5. **RC4 Provenance Sync & Non-Regression Spot-Check:**
   - Verify RC4 `target/visual-qa/cdp-trace.json` (`3791ae0e3160598e3e1776585a215622573c150ec7cadcde4366bab8352edbef`) is pinned in `phase0-decision.json` (`613b99c84ae2c1917339a095b762a3d238c6441d4d642bd217ad722de96718a7`) and `phase0-bench-results.json` (`16750290...`), and `libs/jenevelle/v4_render/types.mbt` matches `phase0-decision.json` (`613b99c8...`); `SWB4-065` v4 loader closure is `16,237 B <= 16,384 B` (Brotli q11/w22).
   - Verify `HEAD` == `b293717f8aff26363f127119de67e349597f124a`, `HEAD^{tree}` == `8df7c34972fb64e36e3077615f60eacffb264426`, zero frozen diffs vs `88eef0a8`, `/home/charl/code/selune` 100% git-clean, `0` forbidden `.py`, `0` `moon.pkg.json`, `0` stale `v4_*` `.mbti`, `0` AI attribution, `74/74` requirements, and MoonBit/Veil/Lean/MARS non-regression.
   - Note: Warden Tick 6 carries forward the same non-blocking upstream-merge advisory (`WD-MARS-002` on shared `spec/ProofAudit.lean` affecting 4 unrelated upstream Selûne ledgers on upstream merge).

## Required Output Format
Write BOTH `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R4.md` and `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R4.json` with:
- `schema: "jenevelle-v4-impl-audit/1"`, `round: 4`, `candidate_commit`, `candidate_tree`, `verdict` (10-value vocabulary), `decision`: **`"ACCEPT"`** (if and only if `0` CRITICAL and `0` HIGH findings!) or **`"REQUEST_CHANGES"`** (as in R2/R3, do NOT fail `ACCEPT` solely for the 66 intentionally open L0/L2 implementation rows in `obligations_v4.mars` or the absence of a native host WebGPU adapter where honestly recorded as `unknown`).
- `prior_findings_disposition`: map of `R3-H01`, `R3-H02`, `R3-H03`, `R3-M01` -> `CLOSED` / `PARTIAL` / `OPEN` with exact independently verified evidence.
- `counts: { critical, high, medium, low }` and `findings: [...]` for any remaining or newly discovered issues.
- Reply concisely with your `decision`, finding counts, prior-finding disposition summary, and SHA-256 digests of `IMPL-AUDIT-R4.md` and `IMPL-AUDIT-R4.json`.
