# Wave 2B2 Brief — `N06-B2` (`worker-06`: Replay Frozen Reference Pairs, Declared Single Faults & Comparator Controls)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `libs/jenevelle/v5_lookdev`
- `tools/jenevelle-v5-lookdev`
- `receipts/jenevelle-v5/n06`

## Deliverables (`SWB5-068`..`SWB5-071` Comparator Replay)
1. Replay the frozen reference pairs (`B0`/`B1`/`T0`/`T1`) and all 9 pinned `T0` single faults against `tools/jenevelle-v5-lookdev/frozen-envelope.json` using the production `libs/jenevelle/v5_lookdev/` comparator (calling `v5_proofs::capture_identity_equal`), proving:
   - All clean reference pairs pass within frozen `P` bounds (`P < N` strictly holds on every ROI!).
   - Every single-field identity mismatch (`14` fields) is refused (`SWB5-068`).
   - Every one of the 9 declared `T0` single faults violates its assigned ROI midpoint threshold (`SPEC-R2-M01`, `0` unmapped ROIs, `0` false passes!).
   - Candidate-contamination negative control (`SWB5-070`) is refused.
2. Provide an executable entry script `tools/jenevelle-v5-lookdev/run-lookdev-req.mjs` (accepting `SWB5-068|069|070|071`) so `N05`'s `hdr-post-processing-and-lookdev` runner can delegate cleanly (`SWB5-068`, `SWB5-070` `passed` exit `0`; `SWB5-069`, `SWB5-071` honestly `unknown` exit `69` until Wave 3 `N06-C` candidate lookdev & RC4 round-trip execute!).
3. Re-verify `moon check`, `moon test`, `moon info` across `js`, `native`, `wasm-gc`, confirm `WD-SF-008` callsite (`capture_identity_equal`) intact, `0` `.py` files committed in repo, `0` `WD-ATTR-002` hits, and write `receipts/jenevelle-v5/n06/wave2b2-receipt.json`. Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n06`.
