# Wave 2B2 Brief — `N01-B2` (`worker-01`: glTF Extension & Refusal Fixtures with Produced Shaders + Acceptance Runner)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `libs/jenevelle/v5_material`
- `tools/jenevelle-v5-qa/material`
- `openspec/changes/jenevelle-v5/checks/acceptance/pbr-materials-and-extensions`
- `receipts/jenevelle-v5/n01`

## Deliverables (`SWB5-001..003`, `SWB5-005..008`, `SWB5-010` + Delegation to `N02`/`N10`)
1. Run end-to-end glTF 2.0 material extension & refusal fixtures (`tools/jenevelle-v5-qa/material/`) coupled directly with `N02-B`'s produced `v5_shader` canonical binary packer and dual WGSL/GLSL shader generators (read-only import of `v5_shader`/`abi-descriptor.json` outputs). Verify every positive fixture (`metallicRoughness`, normal/tangent handedness, `KHR_texture_transform`, `clearcoat`, `transmission`/`volume`/`ior`, `specular`/`sheen`, `emissive_strength`) AND every malformed/unsupported `extensionsRequired` negative refusal (`SWB5-010`).
2. Wire `openspec/changes/jenevelle-v5/checks/acceptance/pbr-materials-and-extensions` so `bash openspec/changes/jenevelle-v5/checks/requirement pbr-materials-and-extensions SWB5-NNN` executes live positive + negative controls for `SWB5-001..003`, `SWB5-005..008`, `SWB5-010`, delegates `SWB5-004` to `N10`'s coverage/sidedness verifier, and delegates `SWB5-009`, `SWB5-011`, `SWB5-012` to `N02`'s shader/ABI verifier (reporting honest `passed` exit `0` only for actually passing integrated cases!).
3. Re-verify `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc`, and execute all 12 `SWB5-001..012` requirements via `checks/requirement`.
4. Write `receipts/jenevelle-v5/n01/wave2b2-receipt.json` with SHA-256 digests, requirement verdicts, `0` `WD-ATTR-002` hits, and clean `/home/charl/.cache/ai-scratch/v5-w2b2-n01`.
