# Wave 2B2 Brief — `N02-B2` (`worker-02`: GPU ABI Sentinels, Mixed Unit Packing & Independent Z/V Parity Mutants)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `libs/jenevelle/v5_shader`
- `tools/jenevelle-v5-qa/shader`
- `receipts/jenevelle-v5/n02`

## Deliverables (`SWB5-009`, `SWB5-011`, `SWB5-012`, `SWB5-121`, `SWB5-122`)
1. Run actual headless browser WebGL2 (and WebGPU where available) GPU ABI sentinel readback tests via shared `tools/jenevelle-v5-qa/browser-harness.mjs` & `server.mjs` (read-only!), verifying real compiled GLSL ES 3.00 & WGSL shaders read back the exact 256 B material record & 48 B UV table sentinels (`SWB5-011`, `SWB5-121`).
2. Verify mixed channel/unit packing across all 9 variants (`<= 16` fragment textures and `<= 16` samplers, including `SPEC-R2-L01` SSAO unit 15 in opaque variants vs opaque snapshot unit 15 in foreground transmissive variants) and verify `SWB5-009` unlit isolation, `SWB5-012` full-key binding cache hit/invalidation, and `SWB5-122` matched WGSL vs GLSL outputs with independent Z (`[0,1]` vs `[-1,1]`) and texture `V` flip fault mutants (mutants MUST fail!).
3. Provide an executable entry script (`tools/jenevelle-v5-qa/shader/run-shader-req.mjs` accepting `SWB5-009|011|012|121|122`) so `N01` and `N10` acceptance runners can invoke `N02`'s real positive+negative controls directly!
4. Re-verify `moon check`, `moon test`, `moon info` across `js`, `native`, `wasm-gc`, confirm `WD-SF-008` callsites (`align_up_checked`, `checked_record_offset`) intact, and write `receipts/jenevelle-v5/n02/wave2b2-receipt.json` (`0` `WD-ATTR-002` hits). Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n02`.
