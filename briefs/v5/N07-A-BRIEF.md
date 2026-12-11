# Wave 1 Worker Brief — `N07-A` (`worker-07`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n07` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n07"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-07` ONLY)
- `libs/jenevelle/v5_webgpu_hw/`
- `tools/jenevelle-v5-hardware/`
- `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline`
- `receipts/jenevelle-v5/n07/`

Read `openspec/changes/jenevelle-v5/design.md` (Browser startup and qualifications lines 178–185) and `openspec/changes/jenevelle-v5/specs/native-webgpu-hardware-pipeline/spec.md` (`SWB5-081..088`).

### Deliverables (`N07-A`)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_webgpu_hw/` (`moon.pkg`, `types.mbt`, `qualification.mbt`, `v5_webgpu_hw_wbtest.mbt`) freezing:
   - `HardwareEvidenceClass` (`HardwareWebGpu`, `SoftwareWebGpu`, `WebGl2Fallback`, `InconclusiveUnknown`, `Unsupported`), `AdapterObservation` storing all 4 browser `adapter.info` fields (`vendor`, `architecture`, `device`, `description`) verbatim (empty `device`/`description` valid per `FABLE-C01`!), `HostGraphicsRecord` (GPU model, driver, graphics backend), `DeviceGenerationHandle`, and `RecoverySnapshot` (scene, clip, rational time, bone, camera, focus).
   - Pure qualification classifier enforcing all 4 conditions (`non-null adapter && isFallbackAdapter == false`, nonempty `vendor` & `architecture`, real `GPUDevice` native WGSL submission + readback, and corroborated `HostGraphicsRecord`) plus software-renderer rejection (`SwiftShader`/`llvmpipe`/`WARP` -> `SoftwareWebGpu` even if `isFallbackAdapter == false`).
2. Create `tools/jenevelle-v5-hardware/qualification-schema.json` pinning positive (corroborated NVIDIA Blackwell / Apple Metal-3 shapes with empty `device`/`description`) and negative (uncorroborated, empty vendor/arch, SwiftShader, normalized-empty-field) fixture vectors.
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n07/wave1-receipt.json` with exact SHA-256 digests, test counts, positive + negative control summary, and `verdict: "passed"`, `evidence_tier: "L0"`.
