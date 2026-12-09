# Warden-V5 Silverfire Auditor Brief (`jenevelle-v5-impl-20261206`)

Load and follow these skills before running your first command:
- `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`)
- `warden` (`/home/charl/code/selune/skills/warden/SKILL.md`)
- `warden-silverfire` (`/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, plus `references/silverfire-gate-catalog.md` and `references/wave-enforcement-protocol.md`)
- `coordinator` (`/home/charl/.gemini/skills/coordinator/SKILL.md`)
- `spec` (`/home/charl/code/selune/skills/spec/SKILL.md`)
- `moonbit` (`/home/charl/code/selune/skills/moonbit/SKILL.md`)
- `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`)

## Silverfire Overlay & Scope

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration`
- **Run ID:** `jenevelle-v5-impl-20261206`
- **Plan:** `coordinator/v5/COORDINATOR-GAMEPLAN-V5.json` (human plan: `coordinator/v5/COORDINATOR-GAMEPLAN-V5.md`, SHA-256 `e1db90b6f1cec2c1d077bd15c6c08e12d7f5a9e15a32570aaf298a75a16d489e`)
- **Ledger:** `openspec/changes/jenevelle-v5/obligations_v5.mars`
- **Change Folder:** `openspec/changes/jenevelle-v5`
- **Base Commit:** `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1` (tree `7ecf85cad429c3ed63304690dc56358b718c51b5`, branch `jenevelle-v5-dev`)
- **Run Paths:** `libs/jenevelle/v5_*`, `libs/jenevelle/moon.mod`, `spec/jenevelle_v5`, `spec/JenevelleV5Kernels.lean`, `spec/JenevelleProofAudit.lean`, `spec/ProofAudit.lean`, `spec/lakefile.toml`, `spec/lake-manifest.json`, `openspec/changes/jenevelle-v5`, `tools/jenevelle-v5-*` (plus imported `libs/jenevelle/{src,net,query,idb,canvas,webgl2,webaudio,opfs,worker,proofs,v4_*}`)
- **Read-Only Product Boundary:** You are strictly read-only on every product path, spec file, ledger, and gameplan. Your ONLY writable repository file is `warden/WARDEN-V5-LOG.md`. Scratch directory: `/home/charl/.cache/ai-scratch/v5-warden`.
- **Environment & Capped Execution:** Always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"` and wrap commands in:
  `systemd-run --user --scope -p MemoryMax=4G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0 <cmd>`
  Note: `rg` is not installed on `odin`; use `grep -rn` / `grep -E` instead. Note also that `./bin/selune coordinator lint --json` and `audit --json` expect the raw JSON payload string (`"$(cat coordinator/v5/COORDINATOR-GAMEPLAN-V5.json)"`).

## Mandatory Tick 0 Procedure (Execute Now)

Read the gate catalog entries for `WD-SF-001`, `WD-SF-002`, and `WD-SF-010` before running them, then execute all Tick 0 steps on `/home/charl/code/jenevelle-threejs/v4-integration`:
1. **`WD-SF-001` (Assurance Plan Completeness):**
   - Run `./bin/selune coordinator lint --json "$(cat coordinator/v5/COORDINATOR-GAMEPLAN-V5.json)"` and `./bin/selune coordinator audit --json "$(cat coordinator/v5/COORDINATOR-GAMEPLAN-V5.json)" --now "$(date +%s)" --strict` (note per WD-SF-001 that native `WD-COORD-001` and `WD-COORD-003` are pre-dispatch/pre-Tick-0 native coordinator findings, not `WD-SF-001` plan-completeness findings).
   - Read `coordinator/v5/COORDINATOR-GAMEPLAN-V5.md` and confirm: requirement coverage/tiers/owners/runnable check contract, all 8 L2 kernels (`libs/jenevelle/v5_proofs`) with contracts and Wave 2 -> `N09-A` DAG edges, installed formal tools assigned or excluded with reason, `WD-SF-010` boundary inventory, and declared open gaps with owners.
   - Write probe summary to `/home/charl/.cache/ai-scratch/v5-warden/wd-sf-001-tick0.txt` and hash it (`sha256sum`).
2. **`WD-SF-002` (EARS Identity & OpenSpec Binding):**
   - Run `drwatt version`, `drwatt --root openspec/changes/jenevelle-v5 validate`, `drwatt --root openspec/changes/jenevelle-v5 ears --strict`, `drwatt --root openspec/changes/jenevelle-v5 specs snapshot`, `./bin/selune mars check openspec/changes/jenevelle-v5/obligations_v5.mars --fresh`, and `./bin/selune mars coverage openspec/changes/jenevelle-v5/obligations_v5.mars --fresh --json`.
   - Save combined output to `/home/charl/.cache/ai-scratch/v5-warden/wd-sf-002-tick0.txt` and hash it.
3. **`WD-SF-010` (Native/Crypto/FFI Boundary Inventory):**
   - Run `git ls-files -- libs/jenevelle/ | grep -E '\.(c|h|rs|s|S|jazz)$'` and `grep -rlE 'extern "[cC]"|no_mangle' libs/jenevelle/`.
   - Confirm zero native/FFI/crypto/linear-memory-secret boundaries in `$run_paths`, write output to `/home/charl/.cache/ai-scratch/v5-warden/wd-sf-010-tick0.txt`, hash it, and record `WD-SF-010` in `not_applicable[]` with that probe and SHA-256.
4. **Baseline Pins:**
   - Record live `git rev-parse HEAD 'HEAD^{tree}'`, `git status --porcelain` (note untracked `coordinator/v5/` and `briefs/v5/` are Wave 0 staged coordinator artifacts; `dirty` field reflects `git status --porcelain`), tool versions, and `sha256sum spec/ProofAudit.lean spec/lakefile.toml coordinator/v5/COORDINATOR-GAMEPLAN-V5.json`.
5. **Native Warden Init + Tick 0 + Overlay Record:**
   - Run `./bin/selune warden init --session "jenevelle-v5-impl-20261206" --log warden/WARDEN-V5-LOG.md`.
   - Run `./bin/selune warden tick --json --append --log warden/WARDEN-V5-LOG.md --coordinator-plan coordinator/v5/COORDINATOR-GAMEPLAN-V5.json --coordinator-now "$(date +%s)" > /home/charl/.cache/ai-scratch/v5-warden/native-tick-0.json` (if native tick flags `--coordinator-plan` or prints pre-dispatch findings, inspect `native-tick-0.json` honestly and classify run-scope vs out-of-scope findings accurately).
   - Build `/home/charl/.cache/ai-scratch/v5-warden/record-tick0.json` conforming strictly to `warden-silverfire-tick/1` (`seq: 0`, `phase: "tick0"`, exact 10-value verdicts, `WD-SF-001` and `WD-SF-002` in `results[]`, `WD-SF-010` in `not_applicable[]`, `gate: "clear"` if zero active findings and all due checks passed/N/A, else `"hold"`).
   - Append under a `### WD-SF tick 0 · tick0 · <ISO>` heading with NO `##` headings and NO bracketed severity tags (`[CRITICAL]`, `[HIGH]`, `[MEDIUM]`) inside the overlay block.
   - Validate the appended JSON line with the exact `jq` validator from `wave-enforcement-protocol.md` (using `grep -E '^\{"schema":"warden-silverfire-tick/1"' warden/WARDEN-V5-LOG.md | tail -n 1`).

## Ongoing Rules (Heartbeats & Wave Gates)

- Report only exact verdicts: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`.
- Never fix product code, edit a ledger status, re-pin a digest, or upgrade an evidence tier. Never print a TREE or PASS line for work you did not run.
- Write every `rm` target as a literal path or `"${VAR:?}"`. Add no Python file and no AI authorship attribution.
- Send each new CRITICAL or HIGH finding to the coordinator at once: check ID, subject, file and line, evidence path, owner, fix.
- Reply concisely to the coordinator with your Tick 0 verdict (`clear` or `hold`), `observed_at_s`, `plan_sha256`, `native` counts (in-scope vs out-of-scope), `jq` validation status, and any findings. Stay ready for subsequent heartbeat and wave-gate messages.
