---
name: coordinator
description: Use for a spec-driven multi-cell build or an audit of its coordinator. Build a typed plan, verify ownership and dependencies, start the Warden before dispatch, and close each wave with checked receipts.
---

# Coordinator

Use this workflow when the task authorizes a multi-cell run. A single audit seat follows its brief and preserves the requested review boundary.

## 1. Before dispatch

1. Check disk space, inodes, RAM, and the host disk governor. Stop heavy work while the STOP flag exists.
2. Read the brief and required OpenSpec, EARS, MARS, or acceptance files. Put each requirement and acceptance check in the coverage matrix.
3. Inventory installed formal tools. Assign every tool in the formal inventory to a task with a control.
4. Copy [the gameplan template](assets/GAMEPLAN-TEMPLATE.md) and create its JSON companion using [the schema](assets/gameplan.schema.json). Run `coordinator init --run-id ID` when the native command is available. Fill the measured budget and task fields before lint.
5. Assign each writable path relative to one existing workspace root. Give shared manifests and integration paths one owner. Put frozen trees in `frozen_paths`.
6. Pin the JSON file with `sha256sum`. Run `scripts/gameplan_lint.sh GAMEPLAN.md gameplan.json` from the Selune root or set `COORDINATOR_BIN` to the standalone executable.
7. Require both Markdown and native lint for GATE-0. A `STATIC_ONLY` result covers Markdown and any companion metadata that the script can inspect. Run native lint separately before dispatch.

Use portable ASCII path components. The checker rejects root and parent traversal. It compares normalized path boundaries and folds ASCII case for collisions. Host preflight rejects symlinks in declared path components. Use the cell manager's real workspace and write lease to enforce each grant. Recheck paths at dispatch and before applying output. Stage work outside tree paths frozen for audit.

## 2. Start Warden and workers

Start the Warden and collect Baseline Tick 1 before Wave 1. Give the Warden an append-only log outside product write grants. Keep the Warden's `write_paths` empty.

Save the native tick report outside the checked tree, in the fleet run directory (`./bin/selune warden tick --json > "$RUN/warden/tick0.json"`, with `$RUN` outside the checkout; a report written inside it makes the tree dirty and lint refuses it). Store the baseline beside the companion as `tick0-receipt.json`. The receipt binds the bytes and verdict of that report:

```json
{
  "schema": "selune-coordinator-tick0/2",
  "run_id": "example-run",
  "warden_id": "warden",
  "observed_at_s": 1800000000,
  "ok": true,
  "warden_tick": {
    "path": "warden/tick0.json",
    "sha256": "<sha256 of the tick report bytes>",
    "gate_pass": true,
    "critical": 0,
    "high": 0,
    "scope": "all",
    "tree": "<git tree of the checked root>"
  }
}
```

Copy `gate_pass`, `critical`, `high` and `scope` from the report, never by hand. Lint recomputes the SHA-256, compares the verdict, requires a clean checkout (`host.dirty_count` 0), a report time within 15 minutes of `observed_at_s`, and re-derives `tree` from the report's `repo_root` and `host.git_head`. `ok` may be true only when the report has `gate_pass=true`. A red baseline is a finding to fix, not a fleet to arm. In a repository that is not Selûne, run the tick with `--scope project --root <repo>` so Selûne product checks do not block it; the receipt records the scope.

After a passing baseline, set `warden_armed_tick0` and record the receipt SHA-256. Refresh the plan pin and re-run lint. Keep the Warden's live activity and progress timestamp current.

Receipts with schema `selune-coordinator-tick0/1` (no Warden report) still pass lint with a `GAMEPLAN_LINT_WARN` line so armed fleets keep working, but they earn no gate credit. Set `GAMEPLAN_LINT_REQUIRE_TICK0_V2=1` to refuse them. Arm every new fleet with `/2`.

Use the [brief templates](assets/WORKER-BRIEF-TEMPLATE.md) and the fleet's brief linter. Every worker brief names `tokenoptimizer`, its write scope, memory cap, control, receipt path, and exact status vocabulary.

## 3. Run waves

- Record task dependencies as DAG edges. An earlier wave number alone does not create a dependency.
- Start independent work as slots open. Rank ready tasks by Q1 defect, Q2 critical, Q3 formal QA, then Q4 feature.
- Keep at most two workers idle while eligible work and compatible write grants exist. Move overflow tasks into the queue.
- Run `coordinator backfill --json PLAN --now SEC` against a current snapshot. Treat its result as a proposal. Assign the worker through the cell manager and record the accepted state.
- At Tick 0, at every wave gate and on each heartbeat, run `scripts/fleet_live_check.sh --plan PLAN --tick LATEST_TICK.json --receipt tick0-receipt.json --root CHECKOUT --registry registry.db`. The native audit reads only the plan, so a plan can say `ok` while the Warden is red or every task waits on a blocked one. Any HIGH (`LIVE-GATE`, `LIVE-CLAIM`, `LIVE-BLOCKED`, `LIVE-TICK-STALE`, `LIVE-TICK-ROOT`, `LIVE-TICK0-LEGACY`, `LIVE-TICK0-BINDING`) holds dispatch. A legacy `/1` receipt therefore passes lint but holds the next wave until the fleet re-arms with `/2`. Report `LIVE-BLOCKED` to the owner with the blocking task id. `LIVE-BACKFILL` (medium) asks for a native `coordinator backfill` run. `LIVE-UNSUPERVISED` (medium) means workers run outside `cells run`, so their live state is unverified.
- Check progress every five minutes. Recover hung workers after 30 minutes of inactivity. Fence the old worker's writes before reassignment.
- Keep the coordinator in its declared scope. Assign product fixes to workers and use the single integration owner to land changes.
- At every wave boundary, follow [the heartbeat and exit checklist](references/checklist.md).

## 4. Evidence and completion

Keep L0 empirical, L1 bounded formal, L2 implementation deductive or binary, and L3 kernel proofs. Bind each receipt to the exact inputs and outputs. Record the passing control separately. Preserve the observed verdict when verification fails or is inconclusive.

Use `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. A task can enter `done` when its positive verdict and control are verified.

Run `coordinator audit --json PLAN --now SEC --strict` on the final snapshot. Check live process state, file writes, and receipt bytes independently of the snapshot. Run the repository release gates. Obtain the authorized independent cross-family audit on the exact tree.

The standalone MoonBit runner checks supplied snapshots and computes assignments. The installed host adapter must assemble live observations and enforce write leases; `scripts/fleet_live_check.sh` is the minimum live check, and a clean `coordinator audit` without it is not a fleet pass. The [checklist](references/checklist.md) maps these duties to Warden findings.

## 5. Formal verification artifacts

Selune backs the coordinator invariants across four machine-checked layers under `libs/coordinator/`:

- Layer L1 models wave transitions, Tick-0 Warden gating, backfill saturation, disjoint ownership, hang cutoff, and evidence monotonicity in `libs/coordinator/spec/coordinator.qnt` with compiled IR `libs/coordinator/spec/coordinator.ir.json` and three single-fault mutants in `libs/coordinator/spec/mutants/`.
- Layer L2 verifies nine implementation contracts under both default and machine-integer preludes in `libs/coordinator/proofs/coord_prove.mbt`, recorded in `libs/coordinator/proofs/moon-prove.receipt.txt`, with failing negative controls in `libs/coordinator_neg_control/broken_prove.mbt`.
- Layer L3 checks zero-`sorry`, standard-axiom kernel proofs in `libs/coordinator/lean/CoordinatorProofs.lean` paired with concrete counterexample witnesses in `libs/coordinator/lean/CoordinatorNegControl.lean`.
- Obligation ledger `libs/coordinator/obligations.mars` binds `COORD_001` through `COORD_008` across all layers.

Run these checks to verify the formal chain:

```bash
./bin/selune prove coordinator
./bin/selune mars check libs/coordinator/obligations.mars --fresh --exercise --strict-mutants
./bin/selune mars audit libs/coordinator/obligations.mars
```
