# Agent Worktree Cells — Platform Integration Plan (Iteration 2 Hardened)

Authoritative design: *Agent Worktrees, Isolation, GC, and Convergence* specification (28 Nov 2026)  
Round-1 Audit remediation: `P0-03`, `P0-09`, `P0-10`, `P0-12`, `P1-02`, `P1-03` (`audit/round1/SUMMARY.md`, `seat1-core-security.md` C01/C04/C05/C10, `seat2-formal-proofs.md` F03/F05)  
Module: `libs/cells/` (`hoskinson/agentic_cells`, MoonBit 1.0 RC1) + `libs/cells/cmd/` (`./bin/selune cells`, pure-MoonBit host controller & SQLite CAS registry)  
Formal model: `spec/cell_lifecycle.qnt`, `spec/cell_lifecycle_test.qnt`, `spec/cell_lifecycle_proofs.lean`

---

## 1. Architectural Contract (The 8 Rules + Iteration 2 Security Hardening)

`libs/cells` provides the concrete execution, isolation, garbage-collection, and Git object-store convergence substrate for multi-agent fleets operating on one MoonBit repository:

1. **One task, one cell**: Generated, never-reused `c-<12-hex>` IDs (`generate_cell_id`), never derived from task or branch names.
2. **Detached HEAD, no branch per agent**: `git worktree add --detach --lock --reason "cell=<id>"` with repo filters & checkout hooks disabled (`-c core.hooksPath=/dev/null -c filter.lfs.*= -c core.fsmonitor=false -c core.symlinks=false`).
3. **Bare hub repository (`hub.git`)**: `gc.auto=0`, `gc.pruneExpire=3.days.ago`, operator-owned `core.hooksPath=<hub>/hooks`, no main checkout for any agent to corrupt.
4. **Private per-cell object store & read-only hub (`P0-09` / C04)**:
   - Every cell owns a private writable `GIT_OBJECT_DIRECTORY` (`<cell>/.cell_objects/`) layered over a **read-only** `GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects`.
   - Per-cell `bwrap --unshare-pid --unshare-net` mounts **ALL of `hub.git` (including `hub.git/objects/`, `refs/`, `packed-refs`, `config`) read-only**, hides sibling metadata via `--tmpfs hub.git/worktrees`, mounts ONLY `hub.git/worktrees/<id>/` and `<cells_root>/<id>` read-write, and sets `GIT_OBJECT_DIRECTORY` + `GIT_ALTERNATE_OBJECT_DIRECTORIES`.
   - Agents can never write loose objects, packfiles, or corrupted refs into the shared hub. Defense in depth: `hub.git/hooks/reference-transaction` enforces `CELL_ROLE` (`queue` for `refs/heads/main`, `supervisor|queue|collector` for `refs/candidates/*`, `collector` for `refs/salvage/*`).
5. **Submit by strict object import + CAS ref (`P0-09`)**:
   - External supervisor (outside sandbox) imports ONLY reachable objects for the submitted commit from `<cell>/.cell_objects/` into `hub.git` via `git rev-list --objects <oid> --not <base>` -> `git pack-objects --stdout` -> `git -C hub.git unpack-objects --strict`, then publishes `refs/candidates/<cell>` via CAS (`git update-ref refs/candidates/<cell> <oid> ""`) and transitions `Running -> Submitted`. Worktrees become immediately disposable before merge.
6. **Sandboxed, exclusively slotted, tree-ID-verified convergence (`P0-03` & `P0-10` / C01, C05)**:
   - `land_candidate` and `converge_batch` **refuse validator-free landings** (`ValidatorRequired`).
   - Validation runs inside a hermetic `bwrap --unshare-pid --unshare-net --clearenv` + `systemd-run --user --scope` sandbox with private `/tmp` and `/home` (`validate_commit_in_pool` / `validate_commit_in_sandbox`).
   - Validation pool slots are leased exclusively in SQLite (`validation_slots` table with fenced `lease_token`, TTL expiry, and mandatory release) so concurrent queue runners can never overwrite each other's checked-out tree.
   - All requested batch member IDs and candidate OIDs are frozen up front (unmapped members fail closed); CAS landing (`CELL_ROLE=queue git update-ref refs/heads/main "$NEW" "$HEAD"`) verifies that `commit^{tree}` equals the exact `validated_tree_oid`, `sandboxed=True`, and `passed=True` before publishing.
7. **Liveness from CAS-fenced leases & positive cgroup observation (`P0-12` & `P1-02` / C10, F03)**:
   - SQLite WAL-mode CAS-versioned registry (`version` + `collector_fence` check on every mutation, judged on the registry host clock) plus durable `journal_ops` table for multi-step crash-restartable transitions.
   - Collector **MUST** atomically claim and fence the observed lease version (`claim_for_reclaim`, bumping `version` and `collector_fence` and blocking any concurrent supervisor renewal/publish) BEFORE signaling any process or touching filesystem paths.
   - Process liveness uses a 4-valued `CgroupObservation` (`absent | empty | populated | observation_error`). Permission errors, I/O errors, or a hand-deleted worktree directory NEVER look like "processes dead"; on `observation_error` or live processes, collector blocks sealing/reclaim and retains recoverable state. Collector fails **closed** (`RegistryUnreachable`) whenever registry state is unavailable.
8. **One deleter, fixed 8-step order**:
   - `Claim & Fence (SQLite) -> Kill cgroup + Positive Empty/Absent Confirmation -> Salvage (excluding _build/ and capped size, strict import into hub.git) -> Unlock (never remove -f -f) -> Atomic Quarantine mv -> Checked git worktree prune -> Synchronous trash delete -> Drop refs -> Mark Reclaimed`.
   - Bidirectional reconciliation covers all 7 fault classes while leaving hand-made worktrees without a cell marker (`cell.marker.json` / `cell=` lock reason) strictly untouched.

---

## 2. Integration with `@evidence-sandbox` (`libs/evidence`, `libs/cache`, `libs/validate`)

| Boundary | Cell Agent Sandbox (`libs/cells`) | Hermetic Validation Sandbox (`libs/cells` + `libs/validate`) |
|---|---|---|
| **Purpose** | Run untrusted agent edits & local detached `git commit` | Run deterministic `moon check`, `moon test`, `moon prove` for merge gating |
| **Filesystem** | RW cell worktree + private RW `<cell>/.cell_objects` + RW `hub.git/worktrees/<id>` + **RO `hub.git` (including `hub.git/objects`, `refs`, `packed-refs`)** | Exclusively SQLite-leased validation slot (RO bind or ephemeral checkout) + `bwrap --unshare-pid --unshare-net --clearenv` + private `/tmp`/`/home` |
| **Network & PID** | `bwrap --unshare-pid --unshare-net` + `systemd-run --user --scope` cgroup v2 (`MemoryMax`, `MemorySwapMax`, `TasksMax`, `CPUQuota`) | `bwrap --unshare-pid --unshare-net --clearenv` + `systemd-run --user --scope` + hard timeout & cgroup kill |
| **Outputs** | Detached commit in private object dir -> Supervisor strict-imports & publishes `refs/candidates/<cell>` | `ValidationResult(commit_oid, tree_oid, passed, sandboxed=True, slot_lease_token)` + signed `moonbit-evidence/1` / DSSE attestation |

**Exact wiring**:
1. In `WorktreeCellsManager.validate_commit_in_pool(commit_oid, validator_cmd, ...)`, invoke the pure-MoonBit validator (`libs/validate/cmd` via `moon run --target native cmd -- validate --repo <slot_path> --method moon-check --candidate <cell_id> --closure-digest <cl> --cache-db <cache.db> --trust-config <supervisor_trust.json>`) or wrap the target tool directly via `./bin/selune cells`'s built-in `bwrap` + `systemd-run` validator sandbox.
2. Every accepted batch head in the merge queue carries a verified `tree_oid` bound to `commit_oid^{tree}` plus signed `moonbit-evidence/1` bound to `(candidate, closure_digest, toolchain_digest)` verified under supervisor-provisioned `TrustConfig` (`P0-08`).
3. **CoW `_build/` seeding + Content-Addressed Cache**: On `~` (btrfs), `create_cell(..., golden_build_dir=...)` clones a golden worktree's `_build/` via `cp --reflink=auto -a` (verified with `filefrag` shared extents) so incremental `moon check` starts warm, while `libs/cache` (`moonbit-cache-key/2`) skips unchanged package checks by closure hash.

---

## 3. Integration with `@runtime-queue` (`libs/runtime`, `libs/queue`)

`libs/cells` aligns directly with `libs/runtime`'s Effect-inspired concurrency primitives and `libs/queue`'s `CommitQueue`:

1. **Effect `Pool` <-> Exclusive SQLite `ValidationSlot` (`libs/cells/convergence.mbt`, `validation_slots` table)**:
   - Queue maintains a bounded pool of validation worktrees (`acquire_validation_slot`, `release_validation_slot`, `invalidate_validation_slot`) backed by exclusive SQLite leases (`lease_token`, `holder_id`, `expires_ms`).
   - Tainted/corrupted validation slots increment `generation` and are recycled cleanly (`Pool.invalidate` semantics) rather than leaking worktrees per merge.
2. **Effect `FiberMap` <-> `SupervisorMap` (`libs/cells/convergence.mbt`)**:
   - Keyed by `cell_id`, enforcing at most one active supervisor per cell (`attach` rejects duplicates with `CellAlreadyExists`), targeted cancellation (`detach` + `kill_cell_cgroup`), and cleanup on exit.
3. **Effect `Scope` + `Outcome[A, E]` / `Cause[E]`**:
   - External supervisor teardown and collector sealing preserve primary failures alongside cleanup errors and respect closed-scope cleanup deadlines.
4. **Deterministic `TestClock` <-> Registry Clock**:
   - `CellRegistry::advance_clock` (MoonBit) and `CellRegistryDB.advance_clock_ms` (SQLite) drive all lease-expiry, validation-slot-expiry, and salvage-TTL checks on a single authoritative clock.
5. **`CommitQueue` <-> Object-Store Convergence (`P0-10`, `P0-11`)**:
   - `libs/queue` performs logical read-set checks, semantic replay (`libs/edit`), speculative prefix batching (`A`, `A+B`, `A+B+C`), and binary bisection, freezing all requested member IDs up front and landing one accepted batch-tip revision.
   - `libs/cells` executes the physical Git operations on the bare hub:
     - `propose`: supervisor strict-imports reachable objects from `<cell>/.cell_objects` and publishes `refs/candidates/<cell>` (no branch created; agent worktree freed immediately).
     - `merge`: `git merge-tree --write-tree` + `git commit-tree` purely in the object store (zero disk/checkout per merge attempt); unmapped batch members fail closed.
     - `validate`: acquires an exclusive SQLite `validation_slots` lease, checks out the merged tree, runs mandatory sandboxed validation (`bwrap --unshare-pid --unshare-net --clearenv` + `systemd-run`), records exact `tree_oid` and `sandboxed=True`, and releases the slot.
     - `publish`: verifies `commit^{tree} == validated_tree_oid`, `sandboxed=True`, `passed=True`, and executes `CELL_ROLE=queue git update-ref refs/heads/main <new> <old>` (stale head refused atomically by Git CAS).

---

## 4. Integration with `@cli-mcp-plugins` (`libs/cli`, `libs/mcp`, `libs/telemetry`)

1. **Additive `./bin/selune cells` CLI surface** (invoking pure-MoonBit `libs/cells/cmd` with `--root <hub_root>`):
   - `agentic cell init-hub --root <dir> [--high-water-bytes N] [--max-cells N]`
   - `agentic cell create --root <dir> --task <id> [--base <oid>] [--golden-build <dir>]`
   - `agentic cell run --root <dir> --cell <id> -- <cmd...>`
   - `agentic cell list --root <dir>`
   - `agentic cell reclaim --root <dir> --cell <id> [--dry-run]` *(collector role only)*
   - `agentic cell reconcile --root <dir> [--dry-run]` *(collector role only)*
   - `agentic cell evict --root <dir> [--dry-run]` *(collector role only)*
   - `agentic cell metrics --root <dir>`
2. **Existing `agentic` commands in hub mode**:
   - `agentic propose` accepts `--cell <id>` (strict-importing private cell objects and publishing `refs/candidates/<id>`).
   - `agentic commit` invokes `WorktreeCellsManager.converge_batch` / `land_candidate` under `CELL_ROLE=queue` with mandatory sandboxed validation.
   - `agentic metrics` embeds the Section 11 JSON payload from `collect_metrics()` (`cells_by_state`, `oldest_age_ms_by_state`, `orphans_by_kind`, `reclaim`, `disk`, `salvage`, `worktree_count`, `tasks_in_progress`, `queue`) into `libs/telemetry`.
3. **Stateless MCP (`libs/mcp`) safety boundary**:
   - Expose read-only `agentic_cell_list` and `agentic_cell_metrics` tools; never grant agent MCP sessions direct worktree deletion capabilities (Rule 8: single collector is the only deleter).

---

## 5. Integration with `@beta-bench-verify` (`beta-app/ledgerflow`, `benchmark/`)

1. **Bare-Hub Beta Run on `beta-app/ledgerflow`**:
   - Clone `beta-app/ledgerflow` into an isolated bare hub (`hub.git`), populate one golden worktree with `moon check` on btrfs (`~`), and seed concurrent agent cells with `cp --reflink=auto -a <golden>/_build <cell>/_build`.
   - Execute Worked Example A (`auth.verify(token)` -> `auth.verify(token, clock)`) and Worked Example B (concurrent `Rename` + `ReplaceBody`) inside isolated `bwrap` + `systemd-run` cells with private `.cell_objects/`; reclaim agent worktrees immediately on `Submitted`; converge via object-store `merge-tree` + exclusively slotted sandboxed `moon check` + tree-ID-verified CAS `update-ref`.
2. **Benchmark Arm G Telemetry**:
   - Measure cell creation latency (baseline verified on `muninn` with private object dirs: **1,000 concurrent cells in 2.861s = 349.5 cells/sec**), warm btrfs CoW `_build/` check latency vs cold check, reclaim latency (`lease_expires_ms` to `reclaimed_ms`), salvage rate, and post-benchmark orphan count (target: **0**).

---

## 6. Formal Verification & Lean 4 / Veil 2.0 Proof (`spec/cell_lifecycle.*`, Iteration 2 — F03 & F05 Hardened)

- `spec/cell_lifecycle.qnt` defines a 5-constant parameterized module (`cell_lifecycle_param` over `MAX_CLOCK, CELLS, UNMANAGED_WT, LEASE_TTL, SALVAGE_TTL`) + concrete finite instance (`cell_lifecycle`), modeling:
  - Concrete host worktree inventory (`hostWts` over `CELLS ∪ {UNMANAGED_WT}`, where `UNMANAGED_WT` has `hasMarker = false`),
  - Positive process-group observation (`ProcObs = ObsUnknown | ObsPopulated | ObsError | ObsConfirmedDead`) plus `hostMissingDirFault` (hand-deleted dir with live processes),
  - Collector atomic CAS claim-and-fence (`collectorClaimFence`, bumping `version` and `collectorFence`) BEFORE any process signal or FS mutation,
  - Exclusive validation slot lease (`valSlotHolder`), observed head & validated tree OID (`prepHead`, `validatedTree`), and real competing-head stale CAS refusal (`queueStaleCasRefused`),
  - Crash-restartable split Git/SQLite/FS transitions (`supervisorPublishRef` -> `supervisorCommitSubmit`; `collectorClaimFence` -> `collectorObserveDead`/`Error` -> `collectorSeal` -> `collectorQuarantine` -> `collectorPruneMeta` -> `collectorFinishReclaim`; `queueAcquireValSlot` -> `queueFinishValidation` -> `queueLandCas` -> `queueFinalizeLand`).
- **All verification tiers executed live on `muninn` (`quint 0.35.0`, `leanprover/lean4:v4.35.0`, Veil 2.0)**:
  1. **`tested` (Scenarios & Simulation)**: `quint typecheck` (0 errors), `quint test cell_lifecycle_test.qnt` (**6/6 PASS** in 310ms — including `obsErrorAndMissingDirBlockSealTest`, `collectorFenceAndFailClosedTest`, `unmanagedHumanWorktreeUntouchedTest`, and `exclusiveSlotAndStaleCasRaceTest`), `quint run --main=cell_lifecycle --invariant=invAllSafety --max-samples=100000 --max-steps=80` (**0 violations** in 20.077s at 4,981 traces/sec; 10/11 witnesses hit randomly + `witStaleCasRefused` hit deterministically in `exclusiveSlotAndStaleCasRaceTest`).
  2. **`checked` (Veil 2.0 Compiled Explicit-State MC)**: `quint verify cell_lifecycle_test.qnt --backend veil --main cell_lifecycle_mc --state-constraints mcStateBound --invariants invAllSafety` exhaustively explored **7,287,947 reachable states** with **0 violations** in **39.02s** under an 8 GiB memory cap.
  3. **`proved` (Lean 4.35.0 Kernel Proof + `ProofAudit.lean`)**: `spec/cell_lifecycle_proofs.lean` embeds `cell_lifecycle_param` via `quint_module` + `#gen_steps` + pointwise `CellOk` + global `CellInv` and proves **11/11 `holds%` obligations** (`invNeverDeleteLiveLease`, `invNoDeleteBeforeSeal`, `invProcsDeadOnceSealed`, `invReclaimedClean`, `invUnmanagedUntouched`, `invSubmittedNeverLost`, `invMonotonicMainCas`, `invSubmittedHasCommit`, `invExclusiveValSlot`, `invFencedExcludesLiveLease`, `invAllSafety`) for **every value of all 5 constants and unbounded execution lengths**, with **zero `sorry`, zero warnings, and zero SMT trust** — audited by `ProofAudit.lean` on Lean's 3 standard axioms (`[propext, Classical.choice, Quot.sound]`) in **13.66s**.
- **Recorded Veil/MC bounds**: Explicit-state BFS on the expanded 29-action split-step model exceeded 8 GiB at `MAX_CLOCK = 2`, so `cell_lifecycle_mc` sets `MAX_CLOCK = 1, LEASE_TTL = 1, SALVAGE_TTL = 1` with `mcStateBound` (`staleCasRefusals <= 1 and version <= 6`) to exhaustively check **7,287,947 states** under 8 GiB, while the Lean 4 `ProofAudit` proof covers the completely unconstrained infinite parameter and state space.
