# Wave 2 Brief — `N06-B` (`worker-06`: Lookdev Comparator, Profile Amendment & Frozen Blender/Three.js Reference Captures)
## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).
- Shared Wave 1 Frozen Digests:
  - `tools/jenevelle-v5-qa/shader/abi-descriptor.json`: `3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146`
  - `tools/jenevelle-v5-qa/shader/abi-vectors.json`: `48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c`
  - `libs/jenevelle/v5_proofs/pkg.generated.mbti`: `0795149d96ab5c1865920a390b8fe0e50dcb7f9a07bf3eff9d8108140120783e`
  - `libs/jenevelle/v5_proofs/v5_kernels.mbt`: `a32170c1102f9fd3c2c7a4246ee5654b16615bb585b623511ea40aa5d7eb0d19`
  - `tools/jenevelle-v5-qa/browser-harness.mjs`: `446365c984eae2098127ee0aba098a4bac893dbe01b8ef42f06320100b988fb1`
  - `tools/jenevelle-v5-qa/server.mjs`: `55d9818e248b6dcd3e40f6dc4f9f7b3d40d18ea44a8436c2d7ad70c23d2d3e4a`
  - `openspec/changes/jenevelle-v5/obligations_v5.mars`: `d8aa6286a496010edfc76dce5942f1bddcbc6ba7f1643501d692960ed88ffa60`

## Mandatory `WD-SF-008` Callable Kernel Rule
- Add `"hoskinson/jenevelle/v5_proofs"` to your package `moon.pkg` `import` block and **directly call** the assigned `v5_proofs::*` symbol(s) on the production admission/planning path.
- NEVER duplicate the kernel guard logic inline beside the proved function.
- Verify with `moon ide analyze` (0 unused warnings on the imported kernel) and document exact `file:line` production call sites plus a kernel-fault control plan in your receipt so `N09-B2` and `Warden-V5` can replay `WD-SF-008` directly.

- **Required `v5_proofs` symbol:** `capture_identity_equal` (called directly on production shaded capture pair identity admission in `libs/jenevelle/v5_lookdev/`!).
## Exclusive Write Grant
- `libs/jenevelle/v5_lookdev`
- `tools/jenevelle-v5-lookdev`
- `receipts/jenevelle-v5/n06`

## Spec Requirements Owned (`SWB5-068`..`SWB5-071`)
Read `openspec/changes/jenevelle-v5/specs/hdr-post-processing-and-lookdev/spec.md`, `openspec/changes/jenevelle-v5/design.md` (Lookdev Calibration section), and `tools/jenevelle-v5-lookdev/calibration-procedure.json` (`dc5dcd9c...`) before coding.
1. **Profile Amendment:** Pin the exact frozen Wave 1 schema digests from `N01-A` (`7794131c...`), `N03-A` (`aca5c473...`), `N04-A` (`b2693798...`), `N05-A` (`85b93616...`), and `N09-A` (`0795149d...`) into `tools/jenevelle-v5-lookdev/profile-amendment.json`.
2. **Production Lookdev Comparator (`libs/jenevelle/v5_lookdev/`):**
   - `SWB5-068`: Call `v5_proofs::capture_identity_equal` directly in the production capture-pair admission function (mapping the 14 normalized identity fields, canonical rational sample `num/den`, and color profile into `capture_identity_equal` — refuse any single-field mismatch!).
   - `SWB5-069`: Implement radiometric & perceptual comparison metrics (linear RGB ROI energy/mean/delta, CIE Lab / DeltaE / SSIM / PSNR per declared ROI across all 5 fixtures & 12 ROIs).
   - `SWB5-070`: Implement the exact 6-pair reference calibrator (`P` from clean reference pairs `T0/T1/B0/B1`, `N` from the 9 pinned `T0` single faults covering 100% of required ROIs per `SPEC-R2-M01`, midpoint threshold `(P+N)/2`, strict `P < N` unknown guard, zero candidate-frame contamination!).
   - `SWB5-071`: Wire v4 RC4 animated rig round-trip preservation checks (`5.81e-7 m` joint error / `>= 0.98` silhouette IoU contract hooks).
3. **Freeze Reference Captures & Tolerance Envelope (`tools/jenevelle-v5-lookdev/`):**
   - Use installed Blender (`blender --version`, expected 5.3.0) and pinned Three.js (`mrdoob/three.js` / existing `tools/jenevelle-v5-qa/` Playwright Chromium). Keep ZERO `.py` files committed in the repository (`WD-PY-001`): write any temporary Blender script inside `/home/charl/.cache/ai-scratch/v5-w2b-n06/` from a `.mjs` driver and delete scratch at end!
   - Capture real clean reference pairs (`B0` Cycles, `B1` EEVEE, `T0` Three.js, `T1` Three.js secondary) and the 9 pinned `T0` single-fault captures across all 5 lookdev fixtures, compute and freeze `tools/jenevelle-v5-lookdev/frozen-envelope.json` (with exact PNG SHA-256s, `P`, `N`, `P < N`, and midpoint thresholds) BEFORE any Jenevelle candidate comparison!
4. Verify `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc` + comparator self-tests.
5. Write `receipts/jenevelle-v5/n06/wave2b-receipt.json` with all SHA-256s, exact `v5_proofs::capture_identity_equal` production call-site `file:line`, frozen envelope metrics, and `0` `WD-ATTR-002` / `0` `.py` files in repo. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n06`.
