---
name: bootstrap
description: Set up a ready Selune multi-cell work environment in one call. Loads tokenoptimizer, moonbit, coordinator, and warden, checks RC3 dependencies, verifies the 16 GiB Dreamscape ramdisk and SQLite DBs, and provisions 10 cells.
---

# Bootstrap

Take a fresh session to a verified multi-cell work environment with one call: `bootstrap [target] ["goal"]`. Load static skills first to preserve prompt caches, run deterministic shell checks next, stop on the first blocking failure, and print one compact ready report with safe teardown.

Read references on demand at each phase:
- [Checks, dependencies, and gaps](references/checks-and-gaps.md)
- [SQLite databases and Dreamscape](references/databases.md)
- [Trust boundaries and host rules](references/trust-boundaries.md)
- [Ready report form](references/ready-report.md)

## Invocation grammar

- Calling `bootstrap` with no arguments resolves the target from the current git root or an active resumable run under `$WORK_ROOT/runs`, or asks once for a target. Never auto-select an exclusive peer worktree (such as `/mnt/d/Developer-Source/selune-rc3`) unless named explicitly. Zero-argument mode provisions up to `10` cells and stops in `dispatch=hold`.
- Calling `bootstrap <target>` targets that path or URL, provisions up to `10` cells, and holds dispatch until a goal is given.
- Calling `bootstrap [target] "<goal>"` runs every phase, lints `gameplan.json` with disjoint `write_paths`, arms Tick 0, and dispatches workers in staggered waves.

Host defaults live in `hosts/odin.conf` (`/mnt/d` work root, `16` GiB Dreamscape target, RAM scratch, `10` cells max). Re-running reconciles against `$CELLS_ROOT/registry.db` and creates only the shortfall.

## Phase 0. Load skills first (fixed order)

Load skills before volatile probes so the session prefix stays cacheable:

1. **Lead loads:** `tokenoptimizer`, `moonbit`, `coordinator`, and `warden` (add `dbos` or `spec` only when needed).
2. **Cell workers load:** `tokenoptimizer` and `moonbit` only, plus task brief paths. Workers never load `coordinator` or `warden`.
3. **Skip** skills already in context and record loaded skill digests in `$RUN/bootstrap-state.json`.

## Phase 1. Host, storage, and dependency preflight

Run the deterministic entrypoint (read-only `plan` mode writes zero persistent bytes to `/`):

```bash
selune-bootstrap plan --target "${TARGET:-$PWD}" --cells 10 --ramdisk-gib 16
```

Blocking gates (full matrix in `references/checks-and-gaps.md`):
- **Governor and volumes:** `disk-governor/STOP` must be absent (re-checked before hub init, batch create, and each wave). Require `/` >= `50` GiB (`no-root-write` below `100` GiB) and `mountpoint -q /mnt/d` with >= `100` GiB free.
- **RAM scratch:** create `0700` non-symlink scratch under `/mnt/ai-scratch/tmp/<run-id>` (when live and under 80%) or `/tmp/bootstrap-tmp/<run-id>`, and export `TMPDIR` and `SQLITE_TMPDIR`.
- **RC3 toolchain and Tier 1:** set `SELUNE_OFFLINE=1` and verify `toolchain.lock` (`moonc` and `moon` inside `$MOON_HOME`), `doctor --strict-tier 1 --json` (`tier0` and `tier1` ready), core Tier 1 binaries, and `tokenoptimizer` `checks.py`. Treat `setup-vendor --verify-only` as on-demand.
- **Tier 2 and DBOS:** probe `quint`, `lean`, `z3`, `cvc5`, `drwatt`, `jasminc`, `easycrypt`, and `go` from an empty temp dir with `GOTOOLCHAIN=local`. Missing tools return `unsupported` and block only goals that declare them.

## Phase 2. Dreamscape 16 GiB ramdisk and SQLite databases

Run `scripts/db_preflight.sh` (or `selune-bootstrap up`) to check the ramdisk and probe all three SQLite families read-only (`mode=ro`, `PRAGMA quick_check`, nonzero tables; `--deep` adds `integrity_check` and `foreign_key_check`):

1. **Dreamscape 16 GiB ramdisk:** require kernel `findmnt` (`tmpfs`, `noswap`, `16G`), distinct device ID, writability, and occupancy under 80%. When unmounted, run `dreamscape setup --size-gib 16 --mount /mnt/ai-scratch --dry-run --json` (keep stdout and stderr separate), record `unsupported`, print the owner mount command, and use `/tmp/bootstrap-tmp/<run-id>` for ordinary scratch only. Never call `sudo` unasked or hydrate DBs into `/tmp`.
2. **Dreamscape workspaces:** probe `~/.local/share/dreamscape/workspaces/<ws>/{authority,kg}.sqlite`. Skip legacy writes if `format_version.v030.marker` is active or unreadable. Hydrate only the active workspace when `/mnt/ai-scratch` is live `noswap` tmpfs and cutover is inactive, then issue one lead recall lease (`--budget 8192`).
3. **DBOS (observe-only):** record `agenda-dbos.service` state and probe existing `dbos/*.sqlite` files read-only without creating files or touching the service.
4. **Cells (`$CELLS_ROOT/registry.db`):** probe on resume and verify after provisioning with `fleet_live_check.sh --registry`.

## Phase 3. Target prep, Warden Tick 0, and 10 cells

Finish target clone and adapter detection before Tick 0 so the checkout stays clean (`host.dirty_count == 0`):

1. **Warden Tick 0:** run `warden init`, `warden tick --root "$TARGET" --scope "$WSCOPE" --json --append`, and `warden gate` inside `MemoryMax=8G`, then write `tick0-receipt.json` (`selune-coordinator-tick0/2`). Only on a green baseline, arm the 5-minute `systemd-run --user` timer.
2. **Admission:** under `SandboxPolicy::default()` (`4096` MiB, `CPUQuota=200%`), compute `PROVISION_MAX` (`10` on Odin) and `HOT_WORKERS` (reserving unfilled ramdisk, `12` GiB RAM, and one CPU slot).
3. **Provision 10 cells (only after green Warden Tick 0):** run `scripts/launch_cells.sh` (`init-hub`, `CELL_ROLE=queue` seed, `create-batch --count "$CELLS"`, `registry.db` probe, and Cell 1 canary via `cells run --no-submit --moon-home "$MOON_HOME"`). Provisioning holds whenever Warden Tick 0 failed or was skipped, and `launch_cells.sh` keeps `dispatch=hold` until manual lead dispatch.
4. **Manual lead dispatch (goal present and `HOT_WORKERS > 0`):** author `GAMEPLAN.md` and `gameplan.json` with disjoint `write_paths`, then pass `coordinator lint --plan-only`, `gameplan_lint.sh`, live `coordinator lint` with Tick-0 JSON, `warden tick --coordinator-plan`, and `fleet_live_check.sh`. Dispatch workers as in-session subagents or `herdr-lanes` (never extra herdr tabs) using shared-prefix `tokenoptimizer` briefs in staggered waves (`1`, `3`, remaining).

## Phase 4. Ready report and journaled teardown

Print one compact report matching [ready-report.md](references/ready-report.md) using only the 10-word evidence vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

Run teardown only from the run journal (`--dry-run` default; `--apply` refuses dirty or unlanded cells):

```bash
selune-bootstrap teardown --run "$RUN"
selune-bootstrap teardown --run "$RUN" --apply
```
