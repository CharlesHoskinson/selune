# DBOS with Dreamscape

## ADDED Requirements

### Requirement: DBOS-001 Proof order

When a proof starts, the verification worker shall have a successful test result for the same workflow.

#### Scenario: Proof order

- GIVEN a failed test
- WHEN the worker advances
- THEN the proof remains unstarted

### Requirement: DBOS-002 Positive evidence

When a verification workflow reports passed evidence, the adapter shall require successful test and proof results.

#### Scenario: Positive evidence

- GIVEN an incomplete proof
- WHEN the result arrives
- THEN the CLI rejects a positive verdict

### Requirement: DBOS-003 Replay safety

The verification worker shall commit each step at most once per workflow identifier.

#### Scenario: Replay safety

- GIVEN a completed verification
- WHEN the caller repeats the run
- THEN the stored step count stays unchanged

### Requirement: DBOS-004 Failure isolation

When a verification step fails, the adapter shall exclude a positive verdict for that workflow.

#### Scenario: Failure isolation

- GIVEN a nonzero exit
- WHEN DBOS reports SUCCESS
- THEN the CLI exits nonzero with failed evidence

### Requirement: DBOS-005 Combined safety

The verification protocol shall preserve proof order, positive evidence, replay safety and failure isolation together.

#### Scenario: Combined safety

- GIVEN a pending verification
- WHEN the worker resumes and finishes
- THEN all four invariants hold in every reachable state

### Requirement: DBOS-006 Plan validation

If an operation or identifier falls outside the command grammar, then the MoonBit planner shall reject the request.

#### Scenario: Plan validation

- GIVEN a traversal target or a purge command
- WHEN the user requests a plan
- THEN the CLI exits nonzero

### Requirement: DBOS-007 Offline planning

When the user requests a valid plan, the CLI shall print its identifier and ordered steps without opening SQLite.

#### Scenario: Offline planning

- GIVEN an empty state root
- WHEN the user plans a queue verification
- THEN the result contains test then prove and no database exists

### Requirement: DBOS-008 Source binding

When a library source or run key changes, the adapter shall derive a different workflow identifier.

#### Scenario: Source binding

- GIVEN a fixed library and operation
- WHEN the user changes the key or source
- THEN the new ID differs

### Requirement: DBOS-009 Local persistence

The SQLite host shall store workflows in dbos/workflows.sqlite under the Dreamscape state root.

#### Scenario: Local persistence

- GIVEN a private absolute state directory
- WHEN a run completes
- THEN a fresh process reads the stored result from that directory

### Requirement: DBOS-010 Exclusive execution

While an executor owns the database lock, the host shall reject a second executor for that database.

#### Scenario: Exclusive execution

- GIVEN an active file lock
- WHEN another worker tries to launch
- THEN the second process returns a lock error

### Requirement: DBOS-011 Snapshot isolation

When the caller requests a Dreamscape status snapshot, the adapter shall preserve the status JSON without modifying the authority or knowledge databases.

#### Scenario: Snapshot isolation

- GIVEN a workspace with protected databases
- WHEN the status command completes
- THEN the snapshot contains the storage report and the databases retain their bytes

### Requirement: DBOS-012 Status lookup

If the workflow identifier is unknown, then the status client shall reject the lookup without starting a workflow.

#### Scenario: Status lookup

- GIVEN an unregistered ID
- WHEN the user requests status
- THEN the workflow count stays unchanged

### Requirement: DBOS-013 Result integrity

If a stored result differs from the requested plan identity or step sequence, then the adapter shall reject the result.

#### Scenario: Result integrity

- GIVEN a malformed saved result
- WHEN the host validates it
- THEN the CLI withholds positive evidence

### Requirement: DBOS-014 Source stability

If the source fingerprint changes during a check, then the executor shall reject the step result.

#### Scenario: Source stability

- GIVEN a running test
- WHEN a tracked input changes before exit
- THEN the step cannot certify the earlier revision

### Requirement: DBOS-015 Skill discovery

The Selune skill registry shall expose the DBOS workflow and the herdr recovery procedure.

#### Scenario: Skill discovery

- GIVEN an installed skill
- WHEN the operator inspects the registry
- THEN the skill includes pane checks and status lookup

### Requirement: DBOS-016 State path

If the state root is relative or the database path is a symbolic link, then the host shall reject the run.

#### Scenario: State path

- GIVEN a redirected SQLite path
- WHEN the user requests a run
- THEN the link target stays untouched

### Requirement: DBOS-017 Status semantics

While a workflow remains incomplete, the status client shall report unknown evidence with a nonzero exit.

#### Scenario: Status semantics

- GIVEN a pending workflow
- WHEN the operator requests status
- THEN the result cannot authorize a pass

### Requirement: DBOS-018 Recovery

When an interrupted verification resumes, the worker shall reuse the committed test result before executing an unfinished proof.

#### Scenario: Recovery

- GIVEN a crash after the test commit
- WHEN a worker resumes the same ID
- THEN the test count remains one and the proof completes

### Requirement: DBOS-019 Step execution

When a user starts a library test, the host shall invoke the repository Selune test command with the selected library as a distinct argument.

#### Scenario: Step execution

- GIVEN a supported library
- WHEN the test starts
- THEN the worker captures the process exit code

### Requirement: DBOS-020 Advisory trust

The library adapter shall keep DBOS reference material outside the authoritative commit gate.

#### Scenario: Advisory trust

- GIVEN a registered DBOS manifest
- WHEN the registry validates its trust flags
- THEN the reference remains advisory only

### Requirement: DBOS-021 Watch cadence

When a UTC minute is divisible by five, the agenda worker shall schedule a watch for that minute.

#### Scenario: Watch cadence

- GIVEN a private agenda fixture
- WHEN the scheduler reaches minute ten
- THEN a watch starts

### Requirement: DBOS-022 Lead cadence

When the UTC minute is seven, twenty seven or forty seven, the worker shall schedule a lead tick for that minute.

#### Scenario: Lead cadence

- GIVEN a private agenda fixture
- WHEN the scheduler reaches minute twenty seven
- THEN one tick starts

### Requirement: DBOS-023 Lead identity

If the configured lead pane is absent or has a different agent type, then the worker shall refuse delivery and alert the owner.

#### Scenario: Lead identity

- GIVEN a private agenda fixture
- WHEN the pane changes to a different agent
- THEN the owner alert records the refusal

### Requirement: DBOS-024 Delivery identity

When a delivery key already has a sent or uncertain record, the dispatcher shall suppress another prompt for that key.

#### Scenario: Delivery identity

- GIVEN a private agenda fixture
- WHEN a notification repeats
- THEN the sent count remains unchanged

### Requirement: DBOS-025 Watch cursor

When a watch delivers a batch, the watcher shall persist pane fingerprints and channel offsets for the delivered signals.

#### Scenario: Watch cursor

- GIVEN a private agenda fixture
- WHEN a second scan reads the same signals
- THEN no duplicate batch appears

### Requirement: DBOS-026 Agenda lifecycle

While an agenda item remains open, the worker shall check its actionable predicate and reminder interval every five minutes.

#### Scenario: Agenda lifecycle

- GIVEN a private agenda fixture
- WHEN an item becomes actionable
- THEN the lead receives one actionable notice and subsequent timed reminders

### Requirement: DBOS-027 Item closure

When the lead records a matching DONE entry, the worker shall close that item without closing other identifiers.

#### Scenario: Item closure

- GIVEN a private agenda fixture
- WHEN the log contains DONE abc
- THEN abc closes and abc2 stays open

### Requirement: DBOS-028 Replay limits

The replay worker shall limit concurrent CPU workflows to two and GPU workflows to one.

#### Scenario: Replay limits

- GIVEN a private agenda fixture
- WHEN multiple replays enter each queue
- THEN each queue respects its configured concurrency

### Requirement: DBOS-029 Replay reporting

When replay commands finish, the worker shall report the observed exit codes against their expected codes with log paths.

#### Scenario: Replay reporting

- GIVEN a private agenda fixture
- WHEN a gate expects a nonzero return
- THEN the worker records a matching negative control

### Requirement: DBOS-030 Replay recovery

When a replay restarts after a crash, the worker shall resume from the first uncommitted command.

#### Scenario: Replay recovery

- GIVEN a private agenda fixture
- WHEN the worker stops during the second command
- THEN the first result survives and only the interrupted command repeats

### Requirement: DBOS-031 Migration

When the replacement starts, the worker shall reuse the legacy delivery state without modifying the legacy DBOS system database.

#### Scenario: Migration

- GIVEN a private agenda fixture
- WHEN the worker starts with a copy of prior state
- THEN previously sent keys stay suppressed

### Requirement: DBOS-032 Operational control

The agenda CLI shall support status, done and replay operations for the active worker.

#### Scenario: Operational control

- GIVEN a private agenda fixture
- WHEN the lead requests status
- THEN the CLI reports item and active replay states

### Requirement: DBOS-033 Watch signals

When an observed pane is idle or absent or a channel receives a matching line, the watcher shall batch the signals for the lead.

#### Scenario: Watch signals

- GIVEN a private agenda fixture
- WHEN a channel grows while a pane disappears
- THEN the batch includes both events

### Requirement: DBOS-034 Rollback

When the live beta is reverted, the installation procedure shall restore the prior service command and CLI without deleting beta history.

#### Scenario: Rollback

- GIVEN a private agenda fixture
- WHEN the beta fails its health check
- THEN the previous service and CLI become active
