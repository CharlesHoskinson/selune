# Wave 3 Brief — `N09-C` (`worker-09`: Fresh Formal Chain Audit, Lean Trust Budget & 4 Upstream MARS Gates on Candidate)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files committed under `libs/`, `spec/`, `skills/`, or `tools/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. NEVER upgrade `unknown`, `unsupported`, `timeout`, or `cancelled` to `passed` or `proved`. Include `git_head`, `git_tree`, `working_tree_dirty`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed). Do NOT pin `obligations_v5.mars` in non-`N09` receipts.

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

## Deliverables (`WD-SF-005..009`, `WD-SF-011..015`, `SWB5-126`)
Run a 100% FRESH end-to-end formal verification pass on the assembled candidate tree (`N10-B2`):
1. **Dual-Prelude `moon prove` (`WD-SF-007`):** Re-run BOTH default prelude and `MOON_PROVE_PRELUDE_OVERRIDE=$HOME/.moon/lib/prelude_proof_machine_int` on `libs/jenevelle/v5_proofs` with `--frozen --deny-warn`, confirming `0` failures, `0` warnings, and matching reviewed goal-set mapping.
2. **Production Call-Site Replay (`WD-SF-008`):** Re-verify all 8 `v5_proofs` production call sites across the final assembled `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, `v5_render`, `v5_browser` packages (confirming `callsite-replay-receipt.json` hashes match current disk!).
3. **Isolated Lean Audit & Trust Budget (`WD-SF-011`, `WD-SF-012`, `WD-SF-014`):**
   - Run `(cd spec && lake build JenevelleProofAudit)` -> `132/132` theorems verified, `0 sorry`, axioms ONLY `[propext, Classical.choice, Quot.sound]`.
   - Run `(cd spec && lake build ProofAudit)` -> clean build.
   - Verify `sha256sum spec/ProofAudit.lean` == exact upstream `e5ff986eae4c95e1d1d60579d3e891014f73337b72a6f53bebadab6d51ad2ef7`!
4. **Fresh MARS Checks, Audit, Coverage, Status & 4 Upstream Ledgers (`SWB5-126`, `WD-SF-013`, `WD-SF-015`):**
   - `./bin/selune mars check openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --exercise --strict-mutants --format json` -> `ok: true`, `0` diagnostics, `0` stale, `25/25` strict mutants killed (`0` survivors).
   - `./bin/selune mars coverage openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --json` -> `62/62` covered, `0` uncovered, `0` stale.
   - `./bin/selune mars audit openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --format json` -> `ok: true`, all 32 model rows L3 `proved`, all 62 implementation rows honestly `open` (`role gap`), `0` `WD-MARS-003` violations!
   - `./bin/selune mars status openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --audit --json` -> save raw output to `receipts/jenevelle-v5/n09/mars-status-wave3.json`.
   - Run `bash tools/jenevelle-v5-qa/proofs/verify-swb5-126.sh` verifying ALL 4 upstream Selûne ledgers (`selune-ecdsa`, `selunecraft-v3`, `selune-wasm-signing`, `selune-cardano-ledger`) report `0` stale / `0` `WD-MARS-002`!
5. Confirm `0` `WD-ATTR-002` hits, write `receipts/jenevelle-v5/n09/wave3-receipt.json`, and clean `/home/charl/.cache/ai-scratch/v5-w3-n09`.
