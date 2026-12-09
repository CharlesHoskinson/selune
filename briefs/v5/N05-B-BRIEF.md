# Wave 2 Brief — `N05-B` (`worker-05`: HDR Render Target Pool, Two MSAA Resolves, SSAO, Linear Bloom & Tone Mapping)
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

- **Required `v5_proofs` symbols:** `graph_admissible`, `generation_equal` (called directly on production post-processing pass-graph admission and target-pool resize/device-generation publication!).
## Exclusive Write Grant
- `libs/jenevelle/v5_postfx`
- `tools/jenevelle-v5-qa/postfx`
- `openspec/changes/jenevelle-v5/checks/acceptance/hdr-post-processing-and-lookdev`
- `receipts/jenevelle-v5/n05`

## Spec Requirements Owned (`SWB5-061`..`SWB5-067`, `SWB5-072`)
Read `openspec/changes/jenevelle-v5/specs/hdr-post-processing-and-lookdev/spec.md` and `openspec/changes/jenevelle-v5/design.md` (HDR Post-Processing section) before coding.
1. Implement production HDR post-processing graph planner & CPU/shader pass kernels in `libs/jenevelle/v5_postfx/` against frozen `post-fixture-schema.json` (`85b93616...`) and `abi-descriptor.json` (`3478f464...`):
   - `SWB5-061`: Observed backend HDR format capability admission (`rgba16float`, `rg11b10ufloat` renderable/filterable/MSAA fallback chain; refuse unsupported profiles).
   - `SWB5-062`: Two-stage MSAA color resolve order: (1) opaque scene render -> opaque MSAA color resolve (`opaque_snapshot` for transmission unit 15) -> foreground transmissive/blended render -> (2) final MSAA color resolve BEFORE bloom/post sampling! Call `v5_proofs::graph_admissible` directly on admission.
   - `SWB5-063`: Post-graph hazard & missing-resolve refusal calling `v5_proofs::graph_admissible` (rejects read/write feedback on active attachment, unresolved MSAA input, incompatible producer formats, or cycles).
   - `SWB5-064`: Scene-linear HDR bloom filter (thresholding, separable/dual-Kawase downsample+upsample mip pyramid, strictly linear HDR before tone mapping; verify non-linear sRGB input mutant diverges).
   - `SWB5-065`: Pinned tone mapping operators (`None`/Linear, `Reinhard`, `Cineon`, `ACESFilmic`, `AgX`, `Neutral`/Khronos PBR Neutral) matching Three.js pinned curves with exposure control.
   - `SWB5-066`: Exactly-once linear->sRGB output color encoding (with explicit negative control detecting double-gamma or missing-gamma encoding).
   - `SWB5-067`: Optional pass degradation (`SSAO` separate opaque depth/normal replay on unit 15 in opaque variants only per `SPEC-R2-L01`, `FXAA`/`SMAA` post-AA) emitting explicit typed availability decisions (`enabled`, `degraded`, `disabled_unsupported`).
   - `SWB5-072`: Target pool lifecycle on resize / device generation change calling `v5_proofs::generation_equal` and `v5_proofs::graph_admissible` (atomic complete target-set swap; reject stale-generation targets).
2. Verify `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc`.
3. Write `receipts/jenevelle-v5/n05/wave2b-receipt.json` with SHA-256s, exact `v5_proofs::graph_admissible` & `v5_proofs::generation_equal` production call-site `file:line` locations, test counts, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n05`.
