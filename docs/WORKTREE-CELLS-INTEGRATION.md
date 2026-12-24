# Agent Worktree Cells — Platform Integration Guide

Module: `libs/cells/` (`hoskinson/agentic_cells`, MoonBit 1.0 RC3 `v1.0.0-rc3+59b6157b9`) + `libs/cells/cmd/` (`./bin/selune cells`, MoonBit host controller & SQLite CAS registry with thin POSIX/SQLite3 stub `cells_stub.c`, zero Python)
Formal models: [`spec/cell_lifecycle.qnt`](../spec/cell_lifecycle.qnt), [`spec/cell_lifecycle_test.qnt`](../spec/cell_lifecycle_test.qnt), [`spec/cell_lifecycle_proofs.lean`](../spec/cell_lifecycle_proofs.lean), [`spec/cell_lifecycle_gc_hardened_proofs.lean`](../spec/cell_lifecycle_gc_hardened_proofs.lean)
Implementation scope: Git bare-hub detached worktrees only (no Jujutsu backend or external worktree architecture paper exists in this repository).

---

## 1. Architectural Contract

`libs/cells` provides the concrete execution, isolation, garbage-collection, and Git object-store convergence substrate for multi-agent fleets operating on one repository:

1. **One task, one cell**: Generated, never-reused `c-<12-hex>` IDs (`generate_cell_id`), never derived from task or branch names. `create` records the real OS hostname (`gethostname()`, falling back to `HOSTNAME` or `"localhost"`).
2. **Detached HEAD, no branch per agent**: `git worktree add --detach --lock --reason "cell=<id>"` with repo filters and checkout hooks disabled (`-c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.symlinks=false -c filter.lfs.*=`).
3. **Bare hub repository (`hub.git`)**: `gc.auto=0`, `gc.pruneExpire=3.days.ago`, operator-owned `core.hooksPath=<hub>/hooks`, no main checkout for any agent to corrupt. `init-hub` refuses Git working trees and non-empty directories unless `--allow-nonempty` is passed.
4. **Private per-cell object store & read-only hub (`P0-09` / C04, Gaps 25, N4, L5)**:
   - Every cell owns a private writable `GIT_OBJECT_DIRECTORY` (`<cell>/.cell_objects/`) layered over a read-only `GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects`.
   - Cell and validation sandboxes share one canonical policy source of truth: `@cells.SandboxPolicy::default()` (`libs/cells/types.mbt`): `unshare_all=true`, `unshare_pid=true`, `unshare_net=true`, `hostname="cell-sandbox"` (`"cell-validator"` in validation slots), `memory_max_mb=4096` (`MemoryMax=4096M`), `memory_swap_max_mb=512` (`MemorySwapMax=512M`), `tasks_max=256` (`TasksMax=256`), `cpu_quota_pct=200` (`CPUQuota=200%`), `enable_rlimits=true`, `rlimit_nofile=1024`, `rlimit_fsize_mb=1024` (1 GiB), `rlimit_core_bytes=0`, `readonly_refs=true`, `hide_sibling_cells=true`, `hide_held_out_tests=true`.
   - Cell execution runs inside `systemd-run --user --scope` (`MemoryMax=4096M`, `MemorySwapMax=512M`, `TasksMax=256`, `CPUQuota=200%`) + `bwrap --unshare-all --unshare-net --die-with-parent --new-session --hostname cell-sandbox --clearenv --remount-ro /` (plus `--unshare-user --uid <worker_uid> --gid <worker_gid>` when userns is enabled) and `/usr/bin/prlimit` (`NOFILE=1024`, `FSIZE=1 GiB`, `CORE=0`, plus `AS=4096 MiB` fallback when cgroups are disabled).
   - All of `hub.git` (including `objects/`, `refs/`, `packed-refs`, `config`) is mounted read-only; sibling metadata is hidden via `--tmpfs hub.git/worktrees`; only `hub.git/worktrees/<id>/` and `<cells_root>/<id>` are mounted read-write.
   - **Held-out test isolation (Gap L5)**: When `<cell_path>/held_out_tests` exists and `hide_held_out_tests=true` (the default), agent cell sandboxes overlay `--tmpfs <cell_path>/held_out_tests` so agent processes see an empty directory and cannot read held-out tests. Validation sandboxes (`build_validation_sandbox_args` / `validate_commit_in_pool`) keep `held_out_tests/` readable so the validator can execute held-out verification.
   - Defense in depth: `hub.git/hooks/reference-transaction` enforces `CELL_ROLE` (`queue` for `refs/heads/main`, `supervisor|queue|collector` for `refs/candidates/*`, `collector` for `refs/salvage/*`).
5. **Submit by strict object import + CAS ref (`P0-09`)**:
   - External supervisor (outside sandbox, verified by `verify_supervisor_boundary`) imports only reachable objects for the submitted commit from `<cell>/.cell_objects/` into `hub.git` via `git rev-list --objects <oid> --not <base>` -> `git pack-objects --stdout` -> `git -C hub.git unpack-objects --strict`, publishes `refs/candidates/<cell>` via CAS (`git update-ref refs/candidates/<cell> <oid> ""`), and transitions `Running -> Submitted`.
6. **Sandboxed, exclusively slotted, tree-ID-verified convergence (`P0-03`, `P0-10`, Gaps 22–23)**:
   - `land` (`land_candidate`) and `land-batch` (`converge_batch`) refuse validator-free landings (`ValidationRequired`).
   - Validation runs on an exclusively SQLite-leased `validation_slots` worktree inside `systemd-run --user --scope` + `bwrap --unshare-all --unshare-net --die-with-parent --new-session --hostname cell-validator --clearenv --remount-ro /` + `/usr/bin/prlimit` (audited by `@cells.verify_sandbox_argv_hermetic`), or optionally delegated to `libs/validate/cmd job` via `--use-validate-runner` (`SELUNE_VALIDATE_BIN`).
   - `land-batch` freezes the ordered `(candidate_id, commit_sha)` pairs up front into `frozen_batch_receipt` (unmapped members fail closed), performs checkout-free `git merge-tree --write-tree` + `git commit-tree`, bisects validation failures, verifies `commit^{tree} == validated_tree_oid`, `sandboxed=true`, and `passed=true`, and publishes via CAS (`CELL_ROLE=queue git update-ref refs/heads/main <new> <old>`).
   - On an unresolvable merge conflict, passing `--recreate-on-conflict` to `land` or `land-batch` creates a fresh detached locked cell from the updated target HEAD (`recreate_cell` / `recreated_cells`) without mutating the conflicted cell.
7. **UID-bound supervisor leases & positive cgroup observation (`P0-12`, `P1-02`, Gap 81)**:
   - SQLite WAL-mode CAS-versioned registry (`version` + `collector_fence`) plus durable `journal_ops` table.
   - `renew-lease` (`renew_cell_lease` and `CellRegistryDB::renew_lease`) enforces the real OS supervisor UID (`getuid()` / `geteuid()` against the hub's recorded `supervisor_uid`, rejecting `CELL_ROLE=agent` and unsafe hub/registry ownership via `verify_supervisor_boundary`).
   - Collector atomically claims and fences the observed lease version (`claim_for_reclaim`) before signaling processes or touching filesystem paths.
   - Process liveness uses 4-valued `CgroupObservation` (`ConfirmedAbsent | ConfirmedEmpty | Populated(n) | ObservationError(detail)`). `ObservationError` and live processes fail closed and retain recoverable state.
8. **Single deleter, exact per-command GC & reclaim order (Gaps 24 & 80)**:
   - **Starting-cell protection** lives in `reconcile` Row 7 (`@proofs.can_mark_stale_running` using `startup_grace_ms` and `cgroup_observed`) and in `run_supervised_cell` keeping the cell in `created` until the cgroup is positively observed — not in `reclaim` step 1.
   - **Mark-phase root set (`@cells.compute_roots` wired into `reconcile`)**: `reconcile` retains cells covered by active leases, active retention/debug holds, and waiting queued candidates (`queue_entries.status='pending'`), and protects `refs/heads/main` and waiting `refs/candidates/<cell>` refs; expired unheld or already-landed non-waiting worktrees are reclaimed.
   - **`reclaim` exact sequence (`reclaim_cell`)**:
     - Step 0: Atomic SQLite CAS `claim_for_reclaim` (sets `collector_owner`, bumps monotonic `collector_fence` and `version`, writes `journal_ops` phase `claimed`). Dry runs plan steps via `@cells.plan_reclaim`.
     - Step 1: Verify collector ownership, kill cgroup, and positively confirm `ConfirmedAbsent` or `ConfirmedEmpty`.
     - Step 2: Salvage unsubmitted changes (excluding `_build`, `target`, `.cell_tmp`, `.cell_home`, `.cell_objects`, `.mooncakes`, capped at `max_salvage_bytes`), recover any pre-crash `refs/salvage/<cell>`, and CAS-seal (`sealed`).
     - Step 3: Deliberate `git worktree unlock` (never `git worktree remove -f -f`).
     - Step 4: Atomic quarantine rename into `cells/.trash/<cell>.<pid>.<realtime_ns>`.
     - Step 5: Checked `git worktree prune`.
     - Step 6: Synchronous trash deletion (including any prior `<cell>.*` leftovers).
     - Step 7: Drop `refs/candidates/<cell>` **only** when `--drop-candidate-ref` is passed (`verify_and_cas_land` deletes landed candidate refs on `land`/`land-batch`, `reconcile` Row 6 deletes orphan candidate refs past `candidate_orphan_grace_ms`, and `expire_salvage_refs` deletes expired `refs/salvage/*`).
     - Step 8: CAS-mark `reclaimed` in SQLite and close journal (`completed`). Step 8 does **not** run reconciliation; `reconcile` is an explicit separate command.
   - **Bidirectional reconciliation (`reconcile`)** handles all 7 fault classes while leaving unmanaged worktrees without a cell marker (`cell.marker.json` / `cell=` lock reason) untouched.

---

## 2. Sandbox & `libs/validate` Integration (Gaps 25, 82, N4, L5)

| Boundary | Cell Agent Sandbox (`libs/cells`) | Hermetic Validation Sandbox (`libs/cells` + optional `libs/validate/cmd`) |
|---|---|---|
| **Purpose** | Run untrusted agent edits & local detached `git commit` | Run deterministic `moon check`, `moon test`, `moon prove`, or custom validators for merge gating |
| **Filesystem** | RW cell worktree + private RW `<cell>/.cell_objects` + RW `hub.git/worktrees/<id>` + RO `hub.git` + `--tmpfs hub.git/worktrees` + `--tmpfs <cell>/held_out_tests` (when present) + `--remount-ro /` | Exclusively SQLite-leased validation slot (`validation_slots`, with `held_out_tests/` readable) + RO `hub.git` + `--tmpfs hub.git/worktrees` + `--remount-ro /` + private `/tmp` (or ephemeral overlay via `libs/validate/cmd job --overlay-candidate`) |
| **Namespaces & Caps** | Unified `SandboxPolicy::default()`: `bwrap --unshare-all --unshare-net --die-with-parent --new-session --hostname cell-sandbox --clearenv` (+ optional `--unshare-user --uid/--gid`) + `systemd-run --user --scope` (`MemoryMax=4096M`, `MemorySwapMax=512M`, `TasksMax=256`, `CPUQuota=200%`) + `/usr/bin/prlimit` (`NOFILE=1024`, `FSIZE=1 GiB`, `CORE=0`, `AS=4096 MiB` fallback) | Unified `SandboxPolicy::default()` (`hostname="cell-validator"`, `hide_held_out_tests=false`): `bwrap --unshare-all --unshare-net --die-with-parent --new-session --hostname cell-validator --clearenv` + `systemd-run --user --scope` (`MemoryMax=4096M`, `MemorySwapMax=512M`, `TasksMax=256`, `CPUQuota=200%`) + `/usr/bin/prlimit` (or `libs/validate/cmd job` via `--use-validate-runner`) |
| **Outputs** | Detached commit in `.cell_objects` -> supervisor strict-imports & publishes `refs/candidates/<cell>` | `HostValidationReceipt(commit_oid, tree_oid, member_cells, member_commits, passed, sandboxed=true, slot_id, lease_token, receipt_digest)` |

- **CoW `_build/` seeding (Gap 82)**: Copy-on-write reflink seeding (`cp --reflink=auto -a` of `_build/` and `.mooncakes/` when present) runs **only** when `--golden-build <DIR>` is passed to `./bin/selune cells create`. Without `--golden-build`, `create` creates a clean worktree without CoW seeding.
- **Delegated `libs/validate` runner**: Passing `--use-validate-runner` on `land` or `land-batch` delegates execution inside the leased validation slot to the native `libs/validate/cmd` binary (`job --candidate-dir <slot_path> --overlay-candidate ...`, located via `SELUNE_VALIDATE_BIN` or `libs/validate/_build/native/{release,debug}/build/hoskinson/agentic_validate/cmd/cmd.exe`).

---

## 3. Pure Model vs SQLite/Host Controller Wiring (Gap 83)

`libs/cells` (`hoskinson/agentic_cells`) defines pure, WASM-testable specifications and command builders; `libs/cells/cmd/` (`./bin/selune cells`) wires them onto SQLite WAL persistence and Linux host primitives:

| Component | Status in `libs/cells/cmd/` | Exact Role |
|---|---|---|
| `build_worktree_add_args`, `build_cow_seed_args`, `build_publish_candidate_args`, `build_merge_tree_args`, `build_cas_land_args`, `reference_transaction_hook_script` | **Directly wired** | Produces exact Git/cp argv arrays and the hub `reference-transaction` hook script |
| `build_sandbox_exec_args`, `build_validation_sandbox_args`, `build_validate_cli_job_args`, `verify_sandbox_argv_hermetic`, `cell_cgroup_unit` | **Directly wired** | Builds and audits `--unshare-all` + `prlimit` + `systemd-run` sandboxes for cells and validation slots |
| `validate_cell_path` | **Directly wired** | Validates cell paths against symlink/traversal escapes |
| `compute_roots` | **Directly wired** | Mark-phase root set in `WorktreeCellsManager::reconcile` (live leases, holds, waiting candidates, main history) |
| `plan_reclaim` | **Directly wired** | Plans and validates reclaim steps in `WorktreeCellsManager::reclaim_cell` |
| `plan_eviction` | **Directly wired** | Computes tiered disk-pressure eviction order in `WorktreeCellsManager::evict_under_pressure` |
| `can_run_prune_now` | **Directly wired** | Guards `WorktreeCellsManager::run_hub_gc(prune_now=true)` alongside atomic SQLite check |
| `collect_metrics` | **Directly wired** | Computes Section 11 cell counts, ages, worktree count, and queue/disk stats in `WorktreeCellsManager::collect_metrics_json` |
| `is_owned_by_active_other_collector`, `needs_collector_takeover` | **Directly wired** | Multi-collector lease ownership and takeover decisions in `WorktreeCellsManager::reconcile` |
| `SupervisorMap` | **Directly wired** | Guards in-process per-cell supervisor attachment/detachment in `WorktreeCellsManager::run_supervised_cell` |
| `@proofs.{can_reclaim_cell, next_collector_fence, can_mark_stale_running, can_quarantine_row3_dir, can_run_prune_now}` | **Directly wired** | Proved decision kernels called across `db.mbt` and `manager.mbt` |
| `CellRegistry` | **Mirrored from SQLite** | In-memory reference state machine; `build_model_registry` mirrors `CellRegistryDB` rows into `@cells.CellRegistry` before invoking shared pure helpers |
| `ConvergenceQueue`, pure `reconcile(HostInventory)` | **In-memory reference models** | Pure-MoonBit reference algorithms; `libs/cells/cmd/` runs the equivalent SQLite+Git host implementations (`converge_batch`, `WorktreeCellsManager::reconcile`) |

---

## 4. Actual `./bin/selune cells` CLI Surface (Gap 32)

All cell operations run through `./bin/selune cells` (`libs/cells/cmd/main.mbt`). Neither `libs/cli` (`agentic`) nor `libs/mcp` exposes cell subcommands or `agentic_cell_*` MCP tools (preserving Rule 8: no agent MCP session can delete worktrees).

```text
Usage: ./bin/selune cells --root <ROOT> <subcommand> [options]

Subcommands:
  init-hub [--high-water-bytes N] [--max-cells N] [--allow-nonempty] [--author-name <NAME>] [--author-email <EMAIL>]
  create --task <TASK> [--base <REF>] [--golden-build <DIR>] [--lease-ms N]
  create-batch --base <REF> --prefix <PREFIX> --count <N> [--golden-build <DIR>] [--lease-ms N]
  run --cell <ID> [--no-submit] [--renew-interval-ms N] [--lease-ms N] [--timeout-ms N] [--tasks-max N] [--moon-home DIR] [--elan-home DIR] [--ro-bind PATH]... -- <CMD...>
  submit --cell <ID> [--reason <STR>]
  abandon --cell <ID> [--reason <STR>]
  renew-lease --cell <ID> [--ttl-ms N]
  land --cell <ID> [--recreate-on-conflict] [--use-validate-runner] [--allow-mbti-theirs] [--timeout-ms N] [--tasks-max N] [--elan-home DIR] [--ro-bind PATH]... --validator <CMD...>
  land-batch (--cells <ID1,ID2,...> | --cell <ID>...) [--recreate-on-conflict] [--use-validate-runner] [--allow-mbti-theirs] [--timeout-ms N] [--tasks-max N] [--elan-home DIR] [--ro-bind PATH]... --validator <CMD...>
  reclaim --cell <ID> [--dry-run] [--reason <STR>] [--takeover] [--drop-candidate-ref]
  reconcile [--dry-run]
  evict [--dry-run]
  gc [--prune-now]
  metrics
  list [--state <STATE>]
  verify-gates
  test-conformance [--spec <PATH>]
  test-gc-regressions

Limits (run, land, land-batch):
  --timeout-ms N   positive integer in [1000, 1800000] (default: 120000)
  --tasks-max N    positive integer in [64, 2048] (default: 256)
```

Notes:
- `--root <ROOT>` may appear before or after the subcommand; standalone verification commands (`verify-gates`, `test-conformance`, `test-gc-regressions`) do not require `--root`.
- `land-batch` accepts `--cells id1,id2,...` and/or repeated `--cell id`, invokes `WorktreeCellsManager::converge_batch`, and prints JSON including `frozen_batch_receipt` (`[{"candidate_id","commit_sha"},...]`), `head`, `landed`, `conflicts`, `validation_failed`, `receipts`, and (when `--recreate-on-conflict` is set and conflicts occur) `recreated_cells`.

---

## 5. Multi-Cell Session Bootstrap & Offline DBOS Planning

- **One-call environment bootstrap ([`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md))**: Invoke `bootstrap [target] ["goal"]` to load `tokenoptimizer`, `moonbit`, `coordinator`, and `warden` in fixed cache-preserving order, verify MoonBit 1.0 RC3 dependencies with `./bin/selune doctor --strict-tier 1 --json`, inspect the 16 GiB Dreamscape ramdisk and all three SQLite database families read-only (Dreamscape workspaces with v0.3 cutover guard, observe-only DBOS SQLite files, and `$CELLS_ROOT/registry.db`), run Warden Tick 0, provision up to 10 worktree cells (`init-hub`, `create-batch`, Cell 1 canary), and run journaled teardown (`selune-bootstrap teardown --run "$RUN" [--apply]`).
- **Offline DBOS planning (`./bin/selune dbos plan`)**: Run `./bin/selune dbos plan KIND SUITE REVISION RUN_ID` to print a deterministic offline workflow plan without starting workers (supports `test LIB`, `verify dbos|queue|coordinator|ramdisk`, and `dreamscape status`).

---

## 6. Verification & Formal Models

- **Pure library unit tests (WASM & Native)**: `(cd libs/cells && moon test --deny-warn --target wasm)` and `(cd libs/cells && moon test --deny-warn --target native)` cover registry CAS transitions, GC root sets (`compute_roots`), `plan_reclaim`, `plan_eviction`, `can_run_prune_now`, sandbox hermeticity (`--unshare-all`, `prlimit`, `--remount-ro /`), UID-bound `renew-lease`, `land-batch`, `--recreate-on-conflict`, real OS hostname resolution, and live Opus 01b GC regression gates.
- **Full host verification suite**: `./bin/selune cells verify-gates` runs the live host gate suite (Appendix walkthrough, btrfs CoW seeding, 1,000-cell benchmark, sandbox isolation & hooks, supervisor SIGKILL, reclaim idempotency, 7-row reconciliation, object-store batch convergence & CAS, salvage & retention, eviction order, fault campaign, private objects & userns UID boundary, validation slot locks, positive cgroup observation, collector fencing, and GC regressions).
- **Quint & Lean specifications**: [`spec/cell_lifecycle.qnt`](../spec/cell_lifecycle.qnt), [`spec/cell_lifecycle_test.qnt`](../spec/cell_lifecycle_test.qnt), [`spec/cell_lifecycle_proofs.lean`](../spec/cell_lifecycle_proofs.lean), and [`spec/cell_lifecycle_gc_hardened_proofs.lean`](../spec/cell_lifecycle_gc_hardened_proofs.lean) formalize the cell lifecycle state machine; `./bin/selune cells test-conformance` replays live controller traces against `spec/cell_lifecycle.qnt`.
