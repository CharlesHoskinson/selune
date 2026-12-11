# Wave 2 Brief — `N09-B` (`worker-09`: Dual-Prelude ABI Re-check, Genuine Veil 2.0 Proofs & Isolated `JenevelleProofAudit.lean`)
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

- Extra Skills: `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/.gemini/skills/lean4/SKILL.md`, `/home/charl/.gemini/skills/formal-swarm/SKILL.md`, `/home/charl/.gemini/skills/quint-lang/SKILL.md`.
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

## Scope (`SWB5-126` + All 25 Veil Model Proofs + Isolated Lean Audit Target)
Read `openspec/changes/jenevelle-v5/design.md` (Formal Methods & Isolated Proof Audit sections), `spec/jenevelle_v4/*_proofs.lean` (for exact Veil 2.0 `quint_module`/`#gen_steps`/`reachable_induction` idioms), `spec/ProofAudit.lean`, and `spec/lakefile.toml`.
1. **Re-check `v5_proofs` against frozen `N02-A` ABI (`3478f464...` & `48a3db5e...`):**
   - Confirm all 8 kernels (`align_up_checked`, `checked_record_offset`, `owns_disjoint_slice`, `fits_byte_budget`, `graph_admissible`, `capture_identity_equal`, `generation_equal`, `can_attach_evidence`) match the frozen N02-A alignment/stride/record/unit constants (`256`, `48`, `14`, `672`, `16`, etc.) and rerun BOTH `moon prove` preludes (`default` and `MOON_PROVE_PRELUDE_OVERRIDE=$HOME/.moon/lib/prelude_proof_machine_int`) with zero warnings and explicit reviewed goal-set mapping! Preserve public API signatures in `pkg.generated.mbti` so Wave 2 consumers do not break.
2. **Author Genuine Veil 2.0 Proofs for ALL 9 Quint Modules (`spec/jenevelle_v5/<module>/<module>_proofs.lean`):**
   - Per `WD-SF-011` and `WD-SF-012`: EVERY module MUST bind its pinned compiled IR via Veil 2.0 `quint_module` + `#gen_steps` and prove its exact `holds% <invariant>` theorems for ALL **25 atomic invariants** (plus the 7 `inv_all` conjunctions) using `reachable_induction`!
   - ZERO `sorry`, ZERO custom axioms, ZERO `native_decide` / `bv_decide` in credited L3 proofs — ONLY standard axioms (`propext`, `Classical.choice`, `Quot.sound`)!
3. **Author `spec/JenevelleV5Kernels.lean` & Dedicated `spec/JenevelleProofAudit.lean` + Restore Upstream `spec/ProofAudit.lean` (`SWB5-126`, `WD-SF-014`):**
   - Create `spec/JenevelleV5Kernels.lean` with Lean kernel-specification theorems corresponding to the 8 `v5_proofs` policy contracts (zero `sorry`, standard axioms only).
   - Create dedicated `spec/JenevelleProofAudit.lean` registering **BOTH** all RC4 Jenevelle v4 registrations (migrated cleanly out of `spec/ProofAudit.lean`) **AND** all v5 Veil/kernel registrations (matching `spec/EcdsaProofAudit.lean` and `spec/ProofAudit.lean` structure)!
   - Register dedicated Lake target `JenevelleProofAudit` in `spec/lakefile.toml` (keeping all existing targets intact).
   - **Restore `spec/ProofAudit.lean` to exact upstream Selûne commit `88eef0a8`** (verify exact SHA-256 `e5ff986eae4c95e1d1d60579d3e891014f73337b72a6f53bebadab6d51ad2ef7`!).
   - Build `(cd spec && lake build JenevelleProofAudit)` AND `(cd spec && lake build ProofAudit)` under `MemoryMax=5G` — BOTH MUST succeed with `0` errors, `0` `sorry`, standard axioms only!
   - Verify all 4 upstream Selûne ledgers (`selune-ecdsa`, `selunecraft-v3`, `selune-wasm-signing`, `selune-cardano-ledger`) via `./bin/selune mars check <ledger> --fresh` -> **0 stale sources / 0 `WD-MARS-002`**!
   - Keep `obligations_v5.mars` 100% consistent (bind Veil `proofs` paths & `lean-import JenevelleProofAudit` once `lake build JenevelleProofAudit` succeeds; keep all 62 `scope implementation` rows strictly `status open` per `WD-SF-013`). Note: full production call-site verification (`WD-SF-008`) & final MARS binding run in `N09-B2`.
4. Write `receipts/jenevelle-v5/n09/wave2b-receipt.json` with all SHA-256s, `lake build` logs, upstream 4-ledger check results, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n09`.
