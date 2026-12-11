# Wave 2B2 Brief — `N09-B2` (`worker-09`: Bind Veil Proofs in MARS & Verify All `WD-SF-008` Production Call Sites)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Extra Skills
- `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/.gemini/skills/lean4/SKILL.md`, `/home/charl/.gemini/skills/formal-swarm/SKILL.md`, `/home/charl/.gemini/skills/quint-lang/SKILL.md`.

## Exclusive Write Grant
- `libs/jenevelle/v5_proofs`
- `spec/jenevelle_v5`
- `spec/JenevelleV5Kernels.lean`
- `spec/JenevelleProofAudit.lean`
- `spec/ProofAudit.lean`
- `spec/lakefile.toml`
- `spec/lake-manifest.json`
- `openspec/changes/jenevelle-v5/obligations_v5.mars`
- `tools/jenevelle-v5-qa/proofs`
- `receipts/jenevelle-v5/n09`

## Deliverables (`WD-SF-007`, `WD-SF-008`, `WD-SF-009`, `WD-SF-011`, `WD-SF-012`, `WD-SF-013`, `WD-SF-014`)
1. **Verify ALL 8 `v5_proofs` Production Call Sites (`WD-SF-008` Replay Receipt!):**
   - For EVERY ONE of the 8 kernels in `libs/jenevelle/v5_proofs/v5_kernels.mbt` (`align_up_checked`, `checked_record_offset`, `owns_disjoint_slice`, `fits_byte_budget`, `graph_admissible`, `capture_identity_equal`, `generation_equal`, `can_attach_evidence`):
     - Hash `v5_kernels.mbt` & `pkg.generated.mbti`.
     - Run `moon ide find-references --json --loc FILE:LINE:COL` (and confirm `moon.pkg` imports + `moon ide analyze` 0 unused warnings) across `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, `v5_render`, `v5_browser`.
     - Execute the **Step 5 kernel-fault control** in a disposable scratch copy under `/home/charl/.cache/ai-scratch/v5-w2b2-n09/`: flip EACH of the 8 kernels one by one and confirm production package tests FAIL (`exit != 0`) for EVERY kernel!
   - Record the complete structured `WD-SF-008` replay evidence at `receipts/jenevelle-v5/n09/callsite-replay-receipt.json`.
2. **Bind ALL 25 Veil Model Proofs (+ 7 Conjunctions) in `openspec/changes/jenevelle-v5/obligations_v5.mars`:**
   - Pin all 9 `proofs "../../../spec/jenevelle_v5/<m>/<m>_proofs.lean" sha256 "..."` lines, `lean-import JenevelleProofAudit from "../../../spec/JenevelleProofAudit.lean" sha256 "..."`, `policy NoSorry`, `policy NoCustomAxioms`, `trust LeanRuntime` (matching `obligations_v4.mars`), and `proof veil` + `witness` + `drop` clauses on all 25 atomic model rows (+ 7 conjunctions) so ALL `32` `scope model` rows pass `./bin/selune mars audit openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --format json` at **L3 `proved`**!
   - **CRITICAL (`WD-SF-013` / `WD-SF-015`):** Keep ALL `62` `scope implementation` rows honestly `status open` (`role gap`) — NEVER close an implementation row with a model proof! Pin `x-moonprove` evidence blocks honestly for the 8 dual-prelude L2 kernels.
3. **Full Formal Chain Verification (`MemoryMax=5G`):**
   - `moon prove` default & `prelude_proof_machine_int` on `libs/jenevelle/v5_proofs` (0 failures, reviewed mapping).
   - `(cd spec && lake build JenevelleProofAudit)` AND `(cd spec && lake build ProofAudit)` (0 `sorry`, standard axioms only, `spec/ProofAudit.lean` exact upstream `e5ff986e...`).
   - `./bin/selune mars check openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --exercise --strict-mutants --format json` -> `ok: true`, `0` diagnostics, `0` survivors.
   - `./bin/selune mars audit openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --format json` -> `ok: true`, `0` audit errors, `0` `WD-MARS-003` violations!
   - `./bin/selune mars status openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --audit --json` -> save raw JSON to `receipts/jenevelle-v5/n09/mars-status-wave2b2.json`.
   - `./bin/selune mars check <upstream> --fresh` across all 4 upstream Selûne ledgers (`selune-ecdsa`, `selunecraft-v3`, `selune-wasm-signing`, `selune-cardano-ledger`) -> `0` stale!
   - Provide executable `tools/jenevelle-v5-qa/proofs/verify-swb5-126.sh` so `N10` can delegate `SWB5-126` cleanly.
4. Write `receipts/jenevelle-v5/n09/wave2b2-receipt.json` with all SHA-256s, `0` `WD-ATTR-002` hits, and clean `/home/charl/.cache/ai-scratch/v5-w2b2-n09`.
