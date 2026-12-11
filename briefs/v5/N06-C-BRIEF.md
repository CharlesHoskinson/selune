# Wave 3 Brief — `N06-C` (`worker-06`: Full Candidate Shaded Lookdev & Held RC4 Round-Trip Preservation)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files committed under `libs/`, `spec/`, `skills/`, or `tools/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. NEVER upgrade `unknown`, `unsupported`, `timeout`, or `cancelled` to `passed` or `proved`. Include `git_head`, `git_tree`, `working_tree_dirty`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed). Do NOT pin `obligations_v5.mars` in non-`N09` receipts.

## Exclusive Write Grant
- `libs/jenevelle/v5_lookdev`
- `tools/jenevelle-v5-lookdev`
- `receipts/jenevelle-v5/n06`

## Deliverables (`SWB5-068`, `SWB5-069`, `SWB5-070`, `SWB5-071` on Real Integrated Candidate)
1. Render the **real integrated Jenevelle v5 candidate** (`N10-B2` assembled runtime via read-only `tools/jenevelle-v5-qa/server.mjs` + `browser-harness.mjs`) across all 5 pinned lookdev fixtures & 12 required ROIs against the frozen `tools/jenevelle-v5-lookdev/frozen-envelope.json` (Blender 5.3.0 Cycles `B0`/`B1` + EEVEE `B0`/`B1` + Three.js `T0`/`T1` — NEVER re-tune or contaminate the frozen envelope!).
2. Run the production `libs/jenevelle/v5_lookdev` comparator (calling `v5_proofs::capture_identity_equal`) on every Jenevelle candidate capture pair (`SWB5-068`, `SWB5-069`, `SWB5-070`), recording exact linear RGB ROI metrics, DeltaE, SSIM, PSNR, and pass/fail against the frozen midpoint thresholds (plus negative controls: injected single-field identity mismatch & degraded candidate frame MUST fail!).
3. Execute the **held v4 RC4 animated asymmetric rig round-trip preservation check** (`SWB5-071`) through the v5 lookdev path, verifying exact RC4 acceptance preservation (`joint_pos_err <= 5.81e-7 m` / silhouette `IoU >= 0.98`, zero regression!).
4. Update `tools/jenevelle-v5-lookdev/run-lookdev-req.mjs` so ALL FOUR requirements `SWB5-068`, `SWB5-069`, `SWB5-070`, `SWB5-071` execute live positive + negative controls and settle honestly (`passed` exit `0` when all pass; if any ROI fails, report honestly and fix within grant or flag immediately!).
5. Confirm `0` `.py` files committed in repo, `0` `WD-ATTR-002` hits, `WD-SF-008` callsite intact, and write `receipts/jenevelle-v5/n06/wave3-receipt.json`. Clean `/home/charl/.cache/ai-scratch/v5-w3-n06`.
