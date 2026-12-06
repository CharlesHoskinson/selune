# Heartbeat and wave checklist

## Every five minutes

1. Check the host memory cap, disk and inode headroom, and STOP flag.
2. Compare the live process roster and queue to the snapshot. Backfill work with compatible grants when more than two workers are idle.
3. Check the coordinator heartbeat and worker progress clocks. A worker reaches the hang cutoff after 1,800 seconds without progress.
4. Revoke a hung worker's write lease before assigning its task again.
5. Check that source trees frozen for audit still match their digests.
6. Treat an unconfirmed worker state or unverifiable receipt as open evidence.

## Warden findings

| Finding | Condition to inspect |
| --- | --- |
| WD-COORD-001 | More than two idle workers and a task eligible for an idle worker. |
| WD-COORD-002 | Coordinator edits outside its scope or no viable fleet for ready work. |
| WD-COORD-003 | Missing Tick-0 digest, inactive Warden, or stale Warden progress. |
| WD-COORD-004 | Invalid paths, overlapping grants, frozen paths, or a task outside its worker grant. |
| WD-COORD-005 | Invalid identifiers, duplicate or dangling edges, cycle, wave inversion, or premature start. |
| WD-COORD-006 | Installed formal tools without scheduled tasks or task requirements absent from inventory. |
| WD-COORD-007 | Evidence upgrade, unsupported positive claim, or missing control for completed work. |
| WD-COORD-008 | Worker hang, future timestamps, or stale coordinator heartbeat. |

## Wave transition and hand-back

1. Validate the snapshot and read the Warden findings. Clear every critical and high finding before the next wave.
2. Hash each source and output. Verify the control result and the exact 10-value status from the original receipt.
3. Update the JSON and Markdown pin. Record blocked tasks and the specific unresolved dependencies.
4. Apply integration through its single owner when the target is available.
5. Run the final strict audit and repository release gates. Bind the independent cross-family review to the exact tree.
6. Remove your own non-deliverable scratch using a literal path or `"${VAR:?}"`. Record the space freed.
