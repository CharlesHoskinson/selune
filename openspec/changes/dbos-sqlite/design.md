# Boundaries

The MoonBit CLI validates operation names, targets and keys and selects the ordered steps. A Go host uses the official DBOS SQLite driver. Plan, run and status share the planner. Status uses a client without launching recovery. The executor takes a per-file lock and DBOS records completed steps. A crash can repeat an unfinished process. Only the committed output is unique.

Use ASCII letters, digits, underscores and hyphens for keys and library names. Reject leading hyphens and names over 96 code units. Test takes a library with a moon.mod. Verify supports dbos, queue, coordinator and ramdisk. Dreamscape exposes status only. The default state directory is ~/.local/share/dreamscape. An absolute DREAMSCAPE_STATE_DIR overrides it. Keep the DBOS file separate from workspace databases.

Identity includes HEAD, library and CLI edits, toolchain.lock edits, operation, target and key. Use a fresh key after environment or external input changes. The fingerprint is a boundary check, not an immutable checkout. A trusted local account owns the directory. SQLite and DBOS provide transaction durability. The model abstracts a committed step as one transition. Kernel proofs do not cover the SDK, OS, SQLite, child processes or the contents of a test suite.

## Lead agenda

An operator supplies a trusted local agenda directory through SELUNE_AGENDA_DIR. The worker reloads agenda.json and follows the lead log. Only the configured Claude pane receives notifications. Each item has a durable workflow and a five minute check. The scheduler journals UTC minute slots and uses a deterministic workflow ID per slot. Logs from panes and channels are observations. Only the owner's actionable predicates and explicit replay files supply executable commands.

Dreamscape owns dbos/agenda.sqlite and dbos/agenda-state.sqlite. Import only delivery keys, cursors, reminder baselines and prior replay identifiers. Never open the original journal with the new SDK. Wait for active replays before either switch. The legacy state can receive updated offsets and sent keys during rollback. The beta database remains available for review.

An uncertain send stays reserved and generates an owner alert. Confirm the pane history before reconciling its key. No process can guarantee an exactly-once external prompt across an acknowledgement loss. The delivery model assumes a single writer and manual resolution of uncertain sends. CPU and GPU work use separate DBOS queues. A command interrupted before commit can repeat. Only enqueue restartable commands.

## Proof and recovery checks

A UTC minute enters the MoonBit slot selector. Watch and tick are disjoint. The scheduler records the slot after DBOS accepts the work. An open item rechecks its configured predicate even after the first actionable notice. Its sent record suppresses repeat actionable notices while the reminder clock continues. Each replay result now includes the exact log path for that command.

The protocol and implementation proofs meet in spec/DbosRefinement.lean. A reserved key maps to sending until acknowledged. The committed step prefix determines the remaining calls after a restart. The audit also compares the compiled planner to Lean and checks the reviewed production files. See AUDIT.md for the assumptions and test boundaries.
