# Shard Report: `worktree-cells` (Agent Worktree Cells — Iteration 2 Audit Hardened)

- **Worker**: `worktree-cells`
- **Date**: 2026-11-28 (Iteration 1 + Iteration 2 Astra Round-1 Audit Wave A Remediation)
- **Host**: `muninn` (Arch/Omarchy Linux 7.3 aarch64, NVIDIA RTX Spark N1x, 4 TB NVMe btrfs)
- **Authoritative Spec**: `/home/hoskinson/Downloads/Agent_Worktrees_Isolation_GC_Convergence (1).pdf` (all 18 pages)
- **Remediated Round-1 Findings**: `P0-03`, `P0-09`, `P0-10`, `P0-12`, `P1-02`, `P1-03` (`audit/round1/SUMMARY.md`, `seat1-core-security.md` C01/C04/C05/C10, `seat2-formal-proofs.md` F03/F05)

---

## 1. Iteration 2 Security & Formal Remediations (1:1 Audit Mapping)

| Audit ID | Finding | Remediation Implemented & Verified |
|---|---|---|
| **`P0-09` (C04)** | Shared RW `hub.git/objects/` allowed untrusted agents to inject corrupt/dangling Git objects or poison hub packfiles | Every cell now owns a private writable `GIT_OBJECT_DIRECTORY` (`<cell>/.cell_objects/`) layered over RO `GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects`; `bwrap` mounts **all of `hub.git` RO** (including `hub.git/objects/`); supervisor/collector strictly imports ONLY reachable objects via `git rev-list --objects OID --not BASE \| git pack-objects --stdout \| git -C hub.git unpack-objects --strict` before publishing `refs/candidates/<cell>` or `refs/salvage/<cell>`. Verified by Gate 2 + **Gate 10**. |
| **`P0-03` & `P0-10` (C01, C05)** | Unsandboxed validator execution, optional validator-free landings, unserialized validation slot reuse, and unverified tree-ID CAS | `land_candidate` and `converge_batch` now refuse empty `validator_cmd` (`ValidatorRequired`); validation executes strictly inside `bwrap --unshare-pid --unshare-net --clearenv` + `systemd-run --user --scope` (host canary env/fs stripped); validation pool slots are leased exclusively in SQLite (`validation_slots` table with fenced `lease_token` and TTL); unmapped batch members fail closed; CAS `git update-ref refs/heads/main` requires `commit^{tree} == validated_tree_oid`, `sandboxed=True`, and `passed=True`. Verified by Gate 6 + **Gate 11**. |
| **`P0-12` (F03)** | Boolean `procs_alive()` swallowed I/O/permission errors and treated missing worktree dir as dead processes | Replaced boolean check with 4-valued `CgroupObservation` (`absent \| empty \| populated \| observation_error`) across MoonBit (`libs/cells`) and Python (`cells_ctl.py`); permission/I/O errors or a hand-deleted dir with live processes NEVER confirm dead and block sealing/reclaim while retaining recoverable state (including Reconciliation Row 7). Verified by **Gate 12**. |
| **`P1-02` (C10)** | Collector signaled processes or mutated FS before fencing the cell lease in SQLite, allowing TOCTOU race with supervisor renewal or competing collectors, and ignored `worktree prune` / trash deletion failures | Added atomic `claim_for_reclaim` (SQLite CAS bumping `version` + `collector_fence` BEFORE any process signal or FS touch), strict fence checks in `seal`/`reclaim` rejecting stale renewals and competing collectors, durable `journal_ops` table for multi-step crash-restartable transitions, and checked `git worktree prune` + synchronous trash deletion before marking `reclaimed`. Verified by Gate 4, Gate 9, and **Gate 13**. |
| **`P1-03` & `P0-12` (F03, F05)** | Quint spec abstracted unmanaged worktrees as one boolean, omitted positive process observation, collector fencing, validation slot exclusivity, stale-head CAS mechanism, and split Git/SQLite/FS crash boundaries | Rewrote `spec/cell_lifecycle.qnt`, `spec/cell_lifecycle_test.qnt`, and `spec/cell_lifecycle_proofs.lean` with 5 constants (`MAX_CLOCK, CELLS, UNMANAGED_WT, LEASE_TTL, SALVAGE_TTL`), concrete `hostWts` map (`UNMANAGED_WT` with `hasMarker=false`), `ProcObs` + `hostMissingDirFault`, `collectorClaimFence`, exclusive `valSlotHolder`, observed `prepHead`/`validatedTree` + real racing-head `queueStaleCasRefused`, and 29 split crash-restartable actions. Verified across `quint test` (6/6), `quint run` (100k traces), Veil 2.0 MC (**7,287,947 states**), and Lean 4.35.0 `ProofAudit` (**11/11 proofs**). |

---

## 2. Deliverables & Owned Artifacts

1. **MoonBit 1.0 RC1 Library (`libs/cells/`, `hoskinson/agentic_cells`)**:
   - `libs/cells/moon.mod`, `libs/cells/moon.pkg`, `libs/cells/pkg.generated.mbti`
   - `libs/cells/types.mbt`: 6-state `CellState`, 4-role `CellRole`, 4-valued `CgroupObservation`, `CellRecord` (with `collector_fence`, `objects_dir`, `proc_obs`), `ValidationSlotLease`, `ValidationResult`, `JournalOp`, `SandboxPolicy`, `HubConfig`, 8-step `ReclaimStep`, 7-row `ReconcileKind`, 4-tier `EvictionTier`, `CellError`, `AuditEntry`, Section 11 `MetricsSnapshot`.
   - `libs/cells/registry.mbt`: CAS-versioned `CellRegistry` with atomic `claim_for_reclaim` lease-version fencing, positive `CgroupObservation` sealing guard, exclusive `ValidationSlotLease` acquire/release, fail-closed `healthy` gate, opaque `c-<12-hex>` SHA-256 ID generator, non-symlink absolute path validator, admission control.
   - `libs/cells/collector.mbt`: Mark-and-sweep `compute_roots`, fenced 8-step `plan_reclaim` (blocks on `ObservationError`/`Populated`), bidirectional `reconcile` (all 7 rows of PDF p.12, strictly protecting unmanaged worktrees and retaining recoverable state on `ObservationError`), disk-pressure `plan_eviction` (quarantined -> sealed -> abandoned oldest-first -> debug holds; never evicts `Running`/`Created`), `collect_metrics`.
   - `libs/cells/convergence.mbt`: Object-store `ConvergenceQueue` (mandatory sandboxed validation, exact `tree_oid` CAS verification, unmapped-member fail-closed batching + binary bisection), `ValidationSlot` pool, `SupervisorMap`, `evaluate_ref_transaction` role matrix.
   - `libs/cells/commands.mbt`: Exact argv builders for detached locked worktrees (hooks/filters disabled), btrfs CoW `_build/` seeding, RO `hub.git` + private `GIT_OBJECT_DIRECTORY` `bwrap` sandbox, strict `pack-objects | unpack-objects --strict` importer, `bwrap --unshare-pid --unshare-net --clearenv` validator sandbox, `git merge-tree --write-tree`, CAS `git update-ref`, and operator-owned `reference-transaction` hook.
   - `libs/cells/cells_wbtest.mbt`: 9 unit/property test suites covering every Iteration 1 + Iteration 2 invariant and negative regression path.
2. **Executable Host Controller & Live Gate Verification Suite (`libs/cells/runner/`)**:
   - `libs/cells/runner/cells_ctl.py` (zero third-party deps): SQLite WAL-mode CAS-versioned registry (`cells`, `validation_slots`, `journal_ops`), bare hub initializer, private `.cell_objects/` + RO `hub.git` `bwrap` + `systemd-run` supervisor, strict object importer, mandatory sandboxed validator + exclusive slot lease + tree-ID CAS landing, positive `CgroupObservation` + atomic collector lease-version fencing + checked `git worktree prune` + synchronous trash deletion, 7-row reconciliation, disk-pressure eviction, and Section 11 JSON metrics CLI.
   - `libs/cells/runner/verify_gates.py`: 15 automated end-to-end live host verification tests (Appendix walk-through, btrfs CoW `_build/` seeding, all 9 PDF Acceptance Gates, plus 4 new Iteration-2 security regression Gates 10–13).
3. **Formal Quint Specification & Machine-Checked Lean 4.35.0 / Veil 2.0 Proof (`spec/`)**:
   - `spec/cell_lifecycle.qnt`: 5-constant parameterized `cell_lifecycle_param` (29 split actions, 10 safety invariants + `invAllSafety`, 11 witnesses) + concrete 3-cell `cell_lifecycle`.
   - `spec/cell_lifecycle_test.qnt`: 6 scenario/regression tests + bounded 2-cell `cell_lifecycle_mc` (`mcStateBound`) for exhaustive Veil explicit-state model checking.
   - `spec/cell_lifecycle_proofs.lean`: Complete 0-`sorry`, 0-warning, 0-SMT-trust Lean 4.35.0 + Veil 2.0 `#gen_steps` proof of ALL 11 obligations (`invNeverDeleteLiveLease`, `invNoDeleteBeforeSeal`, `invProcsDeadOnceSealed`, `invReclaimedClean`, `invUnmanagedUntouched`, `invSubmittedNeverLost`, `invMonotonicMainCas`, `invSubmittedHasCommit`, `invExclusiveValSlot`, `invFencedExcludesLiveLease`, `invAllSafety`).
4. **Integration Plan**:
   - `docs/WORKTREE-CELLS-INTEGRATION.md`: Updated with all Iteration 2 security boundaries and formal verification numbers.

---

## 3. Build, Test, Live Gate & Formal Verification Results (Iteration 2)

### 3.1 MoonBit 1.0 RC1 (`libs/cells`)
Commands:
```bash
export PATH="$HOME/.moon/bin:$PATH" LC_ALL=C TZ=UTC
cd ~/moonbit-agentic-platform/libs/cells
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -c \
  'moon check --frozen --deny-warn && moon test --frozen && moon test --frozen --target native && moon test --frozen --target js && moon info --frozen'
```
- `moon check --frozen --deny-warn`: **0 errors, 0 warnings**
- `moon test --frozen` (`wasm`): **9/9 PASS**
- `moon test --frozen --target native`: **9/9 PASS**
- `moon test --frozen --target js`: **9/9 PASS**
- `moon info --frozen`: deterministic `libs/cells/pkg.generated.mbti` updated

### 3.2 All 15 Live Host Verification Suites (`verify_gates.py`)
Command:
```bash
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- \
  python3 ~/moonbit-agentic-platform/libs/cells/runner/verify_gates.py
```
**Result: 15/15 PASS (0 failed) in 30.777s total**:

| Suite Item | Result | Wall Time | Key Verified Measurements |
|---|---|---|---|
| Appendix Walk-Through (pp.16–17) | **PASS** | 0.864s | Locked `remove --force` refused; `c1` landed after reclaim; `c2` landed; `c3` conflict (exit 1); stale `update-ref` refused; salvage recovered modified+untracked; `gc --prune=now` kept live detached commit and collected after reclaim |
| Btrfs CoW `_build/` Seeding (`~`) | **PASS** | 0.579s | `cp --reflink=auto -a` verified shared physical extents via `filefrag -v`; cold check 56ms vs warm seeded check 54ms |
| **Gate 1**: 1,000 Concurrent Cells | **PASS** | 3.154s | **1,000/1,000** detached locked cells (with private `.cell_objects/`) created concurrently in **2.861s (349.5 cells/sec)**, **0 failures**, **0 shared branches** |
| **Gate 2**: Sandbox & Hook Isolation | **PASS** | 0.352s | Inside `bwrap`+cgroup with **RO `hub.git/objects/`**: private-object `git commit` OK; commit absent from `hub.git` before import; `hub.git/objects` write EROFS; `update-ref main`, `git branch`, sibling dir, `git gc`, and network blocked; `reference-transaction` hook vetoed `agent`+`supervisor`, allowed `queue` |
| **Gate 3**: Registry, Leases & Supervisor `SIGKILL` | **PASS** | 2.090s | External supervisor `SIGKILL`ed mid-run -> fail-closed verified when registry unhealthy -> late renewal refused -> lease expired cleanly on registry clock & reclaimed |
| **Gate 4**: 8-Step Reclaim & Idempotency | **PASS** | 0.273s | 4 live PIDs (incl. daemonized `setsid sleep`) -> **0 PIDs** via `cgroup.kill`; dry-run non-destructive; dir/metadata/lock gone; idempotent on 3x repeat |
| **Gate 5**: 7-Row Reconciliation | **PASS** | 5.290s | All 7 PDF p.12 rows injected simultaneously; all fault rows repaired in **1 pass**; Row 2 hand-made worktree **100% untouched** |
| **Gate 6**: Object-Store Convergence & CAS | **PASS** | 1.756s | **0 agent worktrees alive** before landing; batch `[c1,c2,c3,c4]` converged via `git merge-tree --write-tree` + exclusively slotted sandboxed `moon check` -> 2 landed, 1 textual conflict, 1 bisected failure; stale CAS refused by Git |
| **Gate 7**: Salvage & Retention Expiry | **PASS** | 0.279s | Modified + untracked recovered from `refs/salvage/<cell>`; `_build/` excluded; oversized file capped; unrecoverable after TTL expiry + `git gc --prune=now` |
| **Gate 8**: Admission & Eviction Order | **PASS** | 0.322s | Admission rejected above high-water; exact eviction order `["quarantined", "sealed", "abandoned"]`; **running cell untouched**; admission restored |
| **Gate 9**: Randomized Fault Campaign | **PASS** | 4.792s | 36 tasks, 23 submitted, **24 injected chaos faults** (4 agent crashes, 9 supervisor kills, 6 mid-reclaim crashes, 2 registry outages, 2 stray dirs, 1 hand delete): **0 lost submitted work**, **0 orphans remaining** |
| **Gate 10 (`P0-09`)**: Private Objects & Strict Import | **PASS** | 0.213s | Direct tamper into `hub.git/objects` blocked (`EROFS`); agent commit provably absent from `hub.git` before import; strict `pack-objects \| unpack-objects --strict` import verified |
| **Gate 11 (`P0-03`/`P0-10`)**: Sandboxed Validation, Exclusive Slot & Tree CAS | **PASS** | 0.431s | Validator-free landing refused (`ValidatorRequired`); `bwrap --clearenv` stripped host canary secret; exclusive SQLite validation slot lock enforced; forged/mismatched `tree_oid` refused at CAS |
| **Gate 12 (`P0-12`)**: Positive Cgroup Obs & I/O Error Safety | **PASS** | 10.205s | Injected cgroup I/O error blocked reclaim; missing worktree dir with live processes retained (not sealed); Reconciliation Row 7 I/O error retained `Running`; once healed, positive confirmation reclaimed cleanly |
| **Gate 13 (`P1-02`)**: Collector Fencing & Durable Journal | **PASS** | 0.176s | Atomic `claim_for_reclaim` rejected concurrent/stale supervisor renewal; competing collector CAS rejected; wrong `collector_fence` seal rejected; `journal_ops` durable transition completed cleanly |

### 3.3 Formal Verification (`spec/cell_lifecycle.qnt`, `cell_lifecycle_test.qnt`, `cell_lifecycle_proofs.lean`)

| Method / Backend | Evidence Tier | Command | Result |
|---|---|---|---|
| `quint typecheck` (`0.35.0`) | syntax/type | `quint typecheck cell_lifecycle.qnt && quint typecheck cell_lifecycle_test.qnt` | **PASS** (0 errors) |
| `quint test` | `tested` | `quint test cell_lifecycle_test.qnt` | **6/6 PASS** (310ms — incl. `obsErrorAndMissingDirBlockSealTest`, `collectorFenceAndFailClosedTest`, `unmanagedHumanWorktreeUntouchedTest`, `exclusiveSlotAndStaleCasRaceTest`) |
| `quint run` (100k samples, max-steps 80) | `tested` | `quint run cell_lifecycle.qnt --main=cell_lifecycle --invariant=invAllSafety --max-samples=100000 --max-steps=80` (+ 11 witnesses) | **0 violations** (20.077s, 4,981 traces/sec; 10/11 witnesses reached in random simulation + `witStaleCasRefused` reached deterministically in `exclusiveSlotAndStaleCasRaceTest`) |
| **Veil 2.0 Compiled Explicit-State MC** | **`checked`** | `quint verify cell_lifecycle_test.qnt --backend veil --main cell_lifecycle_mc --state-constraints mcStateBound --invariants invAllSafety` (8 GiB cap) | **7,287,947 states explored, 0 violations** (39.02s) |
| **Lean 4.35.0 + Veil 2.0 `ProofAudit.lean`** | **`proved`** | `quint verify cell_lifecycle.qnt --backend veil --main cell_lifecycle_param --proofs cell_lifecycle_proofs.lean --invariants invNeverDeleteLiveLease invNoDeleteBeforeSeal invProcsDeadOnceSealed invReclaimedClean invUnmanagedUntouched invSubmittedNeverLost invMonotonicMainCas invSubmittedHasCommit invExclusiveValSlot invFencedExcludesLiveLease invAllSafety` | **11/11 PROVED** (`[ok] Every proof checks`, **13.66s**, **0 errors, 0 warnings, 0 `sorry`, 0 SMT trust**, standard 3 axioms `[propext, Classical.choice, Quot.sound]`, unbounded 5 constants & unbounded steps!) |

---

## 4. Open Risks & Hygiene

- **Open Risks**:
  - Temporary `/mnt/ai-scratch` is `tmpfs` (no reflinks), so production fleets seeking CoW `_build/` seeding must place the cells volume on btrfs/XFS/APFS (as verified in `btrfs_cow_seeding`).
  - Submodules inside worktrees remain intentionally out of scope (PDF Sec 4 p.5).
  - Real `agentic cell` CLI subcommand dispatch in `libs/cli` and `sandbox_runner.py` pool plug-in remain specified in `docs/WORKTREE-CELLS-INTEGRATION.md` (not edited directly to respect exclusive shard ownership).
- **Disk & Scratch Hygiene**:
  - All temporary verification labs under `/mnt/ai-scratch/mbt-work/worktree-cells/` and `/home/hoskinson/.cache/worktree-cells-cow-lab/` cleaned; zero lingering `cell-*.scope` cgroups or orphan worktrees.
