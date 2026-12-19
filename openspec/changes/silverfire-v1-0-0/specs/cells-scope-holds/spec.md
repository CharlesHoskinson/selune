# Cells and scope holds

## ADDED Requirements

### Requirement: Q08-01 Unified Cell record fields

The Cell record shall hold one cell_id, one plan state, and one runtime state.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Cell record created for a scheduled work unit
- **WHEN** The cell schema validator inspects the record fields
- **THEN** The record holds exactly one cell_id, one plan state, and one runtime state as separate typed fields

#### Scenario: Negative control

- **GIVEN** A cell record missing either plan state or runtime state or splitting them across unjoined tables
- **WHEN** The cell schema validator inspects the record
- **THEN** The validator rejects the split or incomplete Cell record and reports failed

### Requirement: Q08-02 Total typed cell state map

The cell state model shall relate each plan state to its allowed runtime states through a total typed map.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** All five plan states and six runtime states in the cell state model
- **WHEN** The compiler type-checks the mapping and the model checker verifies deadlock freedom
- **THEN** Every plan state maps exhaustively to its allowed runtime states with zero unhandled variants

#### Scenario: Negative control

- **GIVEN** A cell state map omitting one plan state or permitting a disallowed runtime state pairing
- **WHEN** The compiler and model checker validate the state map
- **THEN** Exhaustiveness or invariant checking rejects the invalid state map

### Requirement: Q08-03 Cell closure requires approved audit

If a cell lacks an APPROVED audit, then the coordinator shall not close the cell.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A submitted cell whose runtime cleanup finished without an APPROVED audit record
- **WHEN** The coordinator evaluates a closure request for the cell
- **THEN** The coordinator refuses to close the cell regardless of runtime cleanup state

#### Scenario: Negative control

- **GIVEN** A cell carrying both an APPROVED audit record and a matching ReplayVerifier replay
- **WHEN** The coordinator evaluates a closure request for the cell
- **THEN** The audit gate passes and permits closure

### Requirement: Q08-04 Cell closure requires matching replay

If a cell lacks a matching replay through the ReplayVerifier, then the coordinator shall not close the cell.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A cell with an APPROVED audit whose ReplayVerifier replay diverges from the recorded agenda
- **WHEN** The coordinator evaluates a closure request for the cell
- **THEN** The coordinator refuses to close the cell regardless of runtime cleanup state

#### Scenario: Negative control

- **GIVEN** A cell with an APPROVED audit and a matching ReplayVerifier replay
- **WHEN** The coordinator evaluates a closure request for the cell
- **THEN** The coordinator closes the cell and sets its plan state to Done

### Requirement: Q08-05 Unified obligation and check namespace

The check registry shall mint MARS obligation ids and Warden check ids in one namespace.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A registry containing MARS obligation definitions, Warden check definitions, and alias rows
- **WHEN** The registry mints and resolves identifiers across both families
- **THEN** Every MARS obligation id and Warden check id resolves in one collision-free namespace

#### Scenario: Negative control

- **GIVEN** Two distinct definitions attempting to register identical ids across MARS and Warden
- **WHEN** The registry validates the definitions
- **THEN** The registry rejects the namespace collision and reports failed

### Requirement: Q08-06 Single severity per registered id

The check registry shall hold one severity per id.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A registered check identifier together with any legacy alias rows
- **WHEN** The registry validator inspects severity assignments
- **THEN** The identifier and every alias row resolve to exactly one severity

#### Scenario: Negative control

- **GIVEN** A registry entry assigning conflicting severities to the same check id or its alias
- **WHEN** The registry validator checks severity uniqueness
- **THEN** The validator rejects the conflicting severities and reports failed

### Requirement: Q08-07 Warden check scope classes

The Warden registry shall record a scope class of host, run, cell, or path for each check.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** All check definitions registered in the Warden registry
- **WHEN** The registry schema validator inspects check scope metadata
- **THEN** Every check declares exactly one scope class from host, run, cell, or path

#### Scenario: Negative control

- **GIVEN** A check definition omitting its scope class or using an unrecognized scope label
- **WHEN** The registry schema validator runs
- **THEN** The validator rejects the invalid check definition and reports failed

### Requirement: Q08-08 Ordered dispatch predicate precedence

When evaluating a candidate cell for dispatch, the coordinator shall test host STOP, then invalid arming, then global CRITICAL findings, then scoped holds.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A candidate cell evaluated under overlapping global and in-scope findings
- **WHEN** The coordinator runs the dispatch predicate
- **THEN** The coordinator tests host STOP, invalid arming, global CRITICAL findings, and scoped holds in strict order and applies the first deciding test

#### Scenario: Negative control

- **GIVEN** A dispatch evaluator testing scoped holds ahead of global CRITICAL findings or host STOP
- **WHEN** A scoped repair cell is evaluated while host STOP or a global CRITICAL finding is open
- **THEN** The reordered evaluator admits the cell illegally and fails conformance checking

### Requirement: Q08-09 Host STOP denies all dispatch

While host STOP exists, the coordinator shall not dispatch any cell.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An active host STOP file and any candidate cell including a designated repair cell
- **WHEN** The coordinator evaluates dispatch for the candidate cell
- **THEN** The coordinator denies dispatch so disk cleanup happens outside the cell model

#### Scenario: Negative control

- **GIVEN** A host without a host STOP file, with valid arming and no open findings
- **WHEN** The coordinator evaluates dispatch test one for a ready cell
- **THEN** Test one does not block dispatch of the ready cell

### Requirement: Q08-10 Invalid arming denies all dispatch

While arming is invalid, the coordinator shall not dispatch any cell.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A run missing a live Warden or missing a Tick-0 Receipt accepted by native lint
- **WHEN** The coordinator evaluates dispatch for any candidate cell including a designated repair cell
- **THEN** The coordinator denies dispatch for every cell

#### Scenario: Negative control

- **GIVEN** A run with a live Warden and a Tick-0 Receipt whose bytes and tree native lint accepts
- **WHEN** The coordinator evaluates dispatch test two for a ready cell
- **THEN** Test two does not block dispatch of the ready cell

### Requirement: Q08-11 Global CRITICAL single repair dispatch

When dispatch reaches test 3 under a global CRITICAL finding, the coordinator shall allow only one designated repair cell under a ruling Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Dispatch reaches test 3 (no host STOP and valid arming) with an open global CRITICAL finding and an unexpired ruling Receipt naming one designated repair cell, its owned paths, the tree, and the finding id
- **WHEN** The coordinator evaluates dispatch for the designated repair cell and for other cells
- **THEN** The coordinator admits at most the one designated repair cell and denies every other cell including any second concurrent repair cell

#### Scenario: Negative control

- **GIVEN** An open global CRITICAL finding with one repair cell already running, a candidate cell lacking a valid ruling Receipt, or host STOP or invalid arming active ahead of test 3
- **WHEN** The coordinator evaluates dispatch for the candidate cell
- **THEN** The coordinator denies dispatch of the second cell, any cell without a ruling Receipt, and any cell blocked by test 1 or test 2

### Requirement: Q08-12 Scoped finding holds non-repair cells

When dispatch reaches test 4 under an in-scope non-global CRITICAL or HIGH finding, the coordinator shall hold affected non-repair cells.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Dispatch reaches test 4 (no host STOP, valid arming, and no open global CRITICAL finding) with an open in-scope non-global CRITICAL or HIGH finding whose paths intersect a non-repair cell owned path set
- **WHEN** The coordinator evaluates dispatch for that affected non-repair cell
- **THEN** The coordinator holds dispatch of the affected non-repair cell

#### Scenario: Negative control

- **GIVEN** Dispatch reaches test 4 with an open in-scope non-global CRITICAL or HIGH finding whose paths do not intersect an unrelated cell owned path set
- **WHEN** The coordinator evaluates dispatch for the unaffected cell
- **THEN** The coordinator allows dispatch of the unaffected cell

### Requirement: Q08-13 Scoped hold allows designated repair

When dispatch reaches test 4 under a scoped hold, the coordinator shall allow dispatch of a cell designated as repair for that finding.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Dispatch reaches test 4 (no host STOP, valid arming, and no open global CRITICAL finding) under an active scoped hold for an in-scope non-global CRITICAL or HIGH finding, with a cell whose repair_for field names that finding id
- **WHEN** The coordinator evaluates dispatch for that designated repair cell
- **THEN** The coordinator allows dispatch of the designated repair cell

#### Scenario: Higher-priority denials override scoped repair

- **GIVEN** A cell designated as repair for an active scoped hold while host STOP exists (test 1), arming is invalid (test 2), or an open global CRITICAL finding exists without a test 3 global ruling Receipt
- **WHEN** The coordinator runs the ordered dispatch predicate
- **THEN** The higher-priority test denies dispatch before test 4 is reached

#### Scenario: Negative control

- **GIVEN** Dispatch reaches test 4 under an active scoped hold with an affected cell whose repair_for field is empty or names a different finding id
- **WHEN** The coordinator evaluates dispatch for that non-repair cell
- **THEN** The coordinator denies dispatch under test 4

### Requirement: Q08-14 Clearing requires fresh verified tick

If no fresh verified tick finishes without reporting the open finding, then the coordinator shall not clear the stop or hold.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An active stop or hold with only ticks predating the fix or a fresh tick still reporting the finding
- **WHEN** The coordinator evaluates clearing of the stop or hold
- **THEN** The coordinator retains the stop or hold and refuses to clear it

#### Scenario: Negative control

- **GIVEN** An active stop or hold followed by a fresh verified tick started post-fix whose bytes, tree, and ToolchainDigest verify and that no longer reports the finding
- **WHEN** The coordinator processes the fresh verified tick
- **THEN** The coordinator clears the stop or hold

### Requirement: Q08-15 Same-tree clearing of stops and holds

The coordinator shall not require a new tree to clear a stop or hold.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** An open stop or hold resolved by host disk cleanup, re-arming, or agenda repair on the same Git tree
- **WHEN** A fresh verified tick completes on that same tree without reporting the finding
- **THEN** The coordinator clears the stop or hold without demanding a new tree

#### Scenario: Negative control

- **GIVEN** A coordinator variant that rejects clearing whenever the fresh verified tick tree matches the prior tree
- **WHEN** A same-tree fresh verified tick reports host STOP absent
- **THEN** The variant stays blocked and fails the same-tree clearing check

### Requirement: Q08-16 Invalid arming clearing criteria

If a new Tick-0 Receipt that native lint accepts with a live Warden is absent, then the coordinator shall not clear invalid arming.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A run under invalid arming where either no live Warden exists or native lint rejects the proposed Tick-0 Receipt
- **WHEN** The coordinator evaluates clearing invalid arming
- **THEN** The coordinator keeps invalid arming active and refuses to clear it

#### Scenario: Negative control

- **GIVEN** A run under invalid arming where a live Warden operates and the master coordinator issues a new Tick-0 Receipt that native lint accepts
- **WHEN** The coordinator processes the re-arming receipt
- **THEN** The coordinator clears invalid arming

### Requirement: Q08-17 Fixture denies dispatch under host STOP

While host STOP exists alongside a valid repair ruling, the coordinator fixture shall deny dispatch.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A coordinator test fixture configured with both an active host STOP file and a valid unexpired repair ruling Receipt
- **WHEN** The fixture invokes dispatch for the named repair cell
- **THEN** The coordinator denies dispatch and the fixture reports passed

#### Scenario: Negative control

- **GIVEN** A mutated dispatch kernel allowing a repair ruling Receipt to override host STOP
- **WHEN** The coordinator fixture runs against the mutated kernel
- **THEN** The fixture detects the illegal admission and reports failed

### Requirement: Q08-18 Fixture denies repair under invalid arming

While arming is invalid, the coordinator fixture shall deny dispatch of a repair cell.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A coordinator test fixture configured with invalid arming and a designated repair cell carrying a ruling Receipt
- **WHEN** The fixture evaluates dispatch for the repair cell
- **THEN** The coordinator denies dispatch and the fixture reports passed

#### Scenario: Negative control

- **GIVEN** A mutated dispatch kernel admitting a repair cell during invalid arming
- **WHEN** The coordinator fixture executes against the mutated kernel
- **THEN** The fixture catches the unauthorized dispatch and reports failed

### Requirement: Q08-19 Fixture clears global stop on same tree

When a fresh verified tick completes on the same tree without reporting the fault, the coordinator fixture shall clear a global stop.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A coordinator test fixture with an open global stop and a fresh verified tick on the same tree reporting zero matching findings
- **WHEN** The fixture delivers the fresh verified tick to the coordinator
- **THEN** The coordinator clears the global stop on the same tree and the fixture reports passed

#### Scenario: Negative control

- **GIVEN** A coordinator fixture receiving a stale tick or a same-tree tick that still reports the global finding
- **WHEN** The fixture runs the clearing step
- **THEN** The global stop remains active and does not clear

### Requirement: Q08-20 Warden sets finding run scope flag

The Warden shall set in_run_scope on each finding.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A Warden tick evaluating checks against a run with configured owned paths
- **WHEN** The Warden emits a WardenFinding
- **THEN** The finding includes an explicit in_run_scope field populated by the Warden

#### Scenario: Negative control

- **GIVEN** A serialized WardenFinding omitting the in_run_scope field
- **WHEN** The finding schema validator inspects the tick output
- **THEN** The validator rejects the finding for missing scope metadata and reports failed

### Requirement: Q08-21 Unknown scope defaults to in scope

The coordinator shall treat unknown scope as in scope.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A CRITICAL or HIGH finding whose scope value is unknown
- **WHEN** The coordinator classifies the finding for dispatch gating
- **THEN** The coordinator treats the finding as in scope and applies dispatch hold rules

#### Scenario: Negative control

- **GIVEN** A coordinator variant classifying an unknown-scope CRITICAL finding as out of scope
- **WHEN** The dispatch gate evaluates affected non-repair cells
- **THEN** The variant admits affected cells and fails the fail-closed scope test

### Requirement: Q08-22 Merge hold for out-of-scope findings

The coordinator shall hold merge of named paths for an out-of-scope CRITICAL or HIGH finding.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An open out-of-scope CRITICAL or HIGH finding listing affected repository paths
- **WHEN** The coordinator evaluates a merge touching those named paths
- **THEN** The coordinator holds merge of the named paths while unrelated in-scope cells remain dispatchable

#### Scenario: Negative control

- **GIVEN** An open out-of-scope CRITICAL finding naming a path and a merge touching that path without a fix or ruling Receipt
- **WHEN** The merge gate evaluates the merge
- **THEN** The merge gate refuses the merge and reports failed

### Requirement: Q08-23 Merge hold release conditions

If neither a fix nor an expiring ruling Receipt bound to the tree exists, then the coordinator shall not release the merge hold.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An active merge hold with no fix and either an expired ruling Receipt or a ruling Receipt tied to another tree
- **WHEN** The coordinator evaluates release of the merge hold
- **THEN** The coordinator keeps the merge hold active and refuses release

#### Scenario: Negative control

- **GIVEN** An active merge hold accompanied by a fix verified by a fresh tick or an unexpired ruling Receipt bound to the current tree
- **WHEN** The coordinator evaluates release of the merge hold
- **THEN** The coordinator releases the merge hold

### Requirement: Q08-24 Native lint Tick-0 Receipt check

The native lint checker shall verify the Tick-0 Receipt bytes and tree.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A Tick-0 Receipt file whose raw bytes and recorded tree match the current repository tree
- **WHEN** The native lint checker validates Tick-0 arming evidence
- **THEN** The native lint checker verifies the receipt bytes and tree and reports passed

#### Scenario: Negative control

- **GIVEN** A Tick-0 Receipt with altered bytes or a mismatched tree hash
- **WHEN** The native lint checker validates Tick-0 arming evidence
- **THEN** The native lint checker rejects the Tick-0 Receipt and reports failed

### Requirement: Q08-25 Native lint Int64 epoch timestamp check

The native lint checker shall verify that all time fields use Int64 epoch seconds.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A gameplan and receipt bundle encoding every timestamp as Int64 epoch seconds
- **WHEN** The native lint checker validates all time fields
- **THEN** The native lint checker confirms Int64 epoch seconds encoding and reports passed

#### Scenario: Negative control

- **GIVEN** A gameplan or receipt encoding a time field as a formatted date string or floating-point number
- **WHEN** The native lint checker validates all time fields
- **THEN** The native lint checker rejects the invalid time field and reports failed

### Requirement: Q08-26 Native lint acyclic blocker graph

The native lint checker shall verify that the blocker graph contains no cycles.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A coordinator gameplan whose cell blocker graph forms a directed acyclic graph
- **WHEN** The native lint checker inspects the blocker graph
- **THEN** The native lint checker verifies acyclicity and reports passed

#### Scenario: Negative control

- **GIVEN** A coordinator gameplan where cell one blocks cell two and cell two blocks cell one
- **WHEN** The native lint checker inspects the blocker graph
- **THEN** The native lint checker detects the blocker cycle and reports failed

### Requirement: Q08-27 Coordinator authoritative internal clock

The coordinator shall take time from its own clock rather than from a caller value.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A coordinator checking ruling Receipt expiry and tick freshness during dispatch
- **WHEN** The coordinator reads current epoch time
- **THEN** The coordinator obtains Int64 epoch seconds solely from its own clock

#### Scenario: Negative control

- **GIVEN** A caller supplying a backdated timestamp to extend an expired ruling Receipt
- **WHEN** The coordinator evaluates ruling Receipt expiry
- **THEN** The coordinator ignores the caller timestamp, uses its own clock, and rejects the expired ruling Receipt

### Requirement: Q08-28 Native lint rejects self-blocking holds

The native lint checker shall reject a hold whose only repair depends on held work.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A gameplan whose sole designated repair cell for a hold depends on a cell blocked by that hold
- **WHEN** The native lint checker validates hold repair reachability
- **THEN** The native lint checker detects the repair deadlock and rejects the plan

#### Scenario: Negative control

- **GIVEN** A gameplan whose designated repair cell for a hold has zero dependencies on held work
- **WHEN** The native lint checker validates hold repair reachability
- **THEN** The native lint checker confirms repair reachability and reports passed

### Requirement: Q08-29 Production code calls proved kernels

The production coordinator code shall call the proved kernels that the plan cites.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A production coordinator build linked with a plan citing proved dispatch and hold kernels
- **WHEN** The call-graph audit inspects production dispatch and hold decision entry points
- **THEN** Every production decision path invokes the exact proved kernels cited by the plan

#### Scenario: Negative control

- **GIVEN** A production coordinator dispatch path executing an inline duplicate predicate instead of calling the cited proved kernel
- **WHEN** The call-graph audit checks kernel bindings
- **THEN** The audit detects the bypassed proved kernel and reports failed
