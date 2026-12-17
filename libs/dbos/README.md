# Selune DBOS 0.1.0

This release adds durable library tests, test-then-proof checks, and Dreamscape status snapshots. MoonBit plans each workflow. A native Go host runs the official DBOS SDK against SQLite. The optional agenda worker monitors herdr panes and channels, sends reminders and runs restartable gate replays.

## Start from a Selune checkout

Use the pinned MoonBit toolchain, Go 1.26 or newer, a native C compiler, Git and SQLite. The first build needs module access. Start from the repository root. On fleet hosts use the memory scope described in the [DBOS skill](../../skills/dbos/SKILL.md).

```bash
./bin/selune dbos plan verify dbos trial_1
./bin/selune dbos run verify dbos trial_1
./bin/selune dbos status WORKFLOW_ID
```

Use the full ID printed by plan for status. The same source revision and run key recover a stored workflow. A new key requests new evidence. Check the process exit code and the evidence field. A workflow can finish successfully while a test fails.

The default state directory is `~/.local/share/dreamscape/dbos`. Set `DREAMSCAPE_STATE_DIR` to an absolute Dreamscape root to override it. Keep the SQLite files on persistent local storage. The workflow journal is separate from the agenda journal and the delivery ledger.

## Agenda upgrades

Building the adapter does not start the service. The worker requires Linux, systemd, herdr and a trusted agenda configuration. It executes the operator's local predicates and replay commands. Keep the worker and its native planner together. Never run a second worker against the same journal.

Before upgrading a stopped beta, retain a backup, inspect `dbos agenda deliveries` and review the skill's recovery procedure. Only explicit pre-input failures are eligible for retry. Missing history cannot establish non-delivery. The separate operator confirmation command requires positive evidence. History from before the introduction of delivery markers requires manual review.

A confirmed prefix of watch batches advances the durable channel offsets. Later messages can still be delivered behind a held batch. Unavailable panes wait. Three delivery failures trigger a workspace notification with a fifteen-minute cooldown. A disconnected workspace can miss the notice, so retain the service journal and owner alert file.

## Checks

See [the implementation audit](../../openspec/changes/dbos-sqlite/AUDIT.md) for the test commands, source bindings and proof boundaries. The initial release targets a single local executor. An interrupted external command can run again before its output commits. Choose restartable commands.
