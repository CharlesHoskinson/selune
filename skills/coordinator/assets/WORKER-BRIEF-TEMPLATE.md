# Worker and Warden briefs

Run the fleet's brief linter outside the MoonBit target repo. Require `briefs_missing_rules=0`.

## Worker brief

```text
Load and follow tokenoptimizer. Read targeted source windows.
Follow the WSL or Omarchy host rules for this machine.

Run ID: <run>
Task and requirement IDs: <ids>
Cell and write grant: <id and exact paths>
Read-only inputs: <exact paths and line numbers>
Dependencies and receipts: <ids, digests>
Frozen tree or artifact: <exact digest or none>
Deliverables: <output paths>
Positive control: <known-good witness and exact negative input>
Coverage: <target, workload and assertion>
Memory cap command:
systemd-run --user --scope -p MemoryMax=<cap>G -p MemorySwapMax=2G -- <command>

Write only within the active grant. Stop and report blocked work to the coordinator.
Write every rm target as a literal path or "${VAR:?}".
Record the command, input/output SHA-256 digests, control outcome, and exit code.
Use the 10-value verdict: proved, passed, failed, disproved, counterexample,
timeout, unknown, unsupported, cancelled, tool-error.
Record the observed evidence tier. Report tool failures as observed.
Do not commit or push without authorization. Use zero AI authorship attribution.

Receipt: <path>
Hand-back: verdict, unresolved findings, receipt path and digest, scratch freed.
```

## Warden brief

```text
Load tokenoptimizer and apply the host disk and memory rules.
Read the gameplan and its exact companion digest.
Your only write destination is <append-only Warden log>.
Use a memory cap, for example:
systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- <command>
Use literal rm paths or "${VAR:?}" if temporary files need cleanup.

Record Baseline Tick 1 before Wave 1. Require a positive control.
Report the run ID, Warden ID, timestamp, verdict and host measurements.
Check live worker states, progress, write grants, frozen paths, and receipts.
Evaluate WD-COORD-001 through WD-COORD-008 on the observed snapshot.
Use the 10-value verdict: proved, passed, failed, disproved, counterexample,
timeout, unknown, unsupported, cancelled, tool-error.
At any critical or high finding, tell the coordinator the exact blocker.
Hand-back: findings with file:line, receipt paths, digests, scratch freed.
```
