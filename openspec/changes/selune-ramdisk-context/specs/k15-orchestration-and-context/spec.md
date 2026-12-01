# K15 orchestration and context

## ADDED Requirements

### Requirement: SRC-044 Typed Source Bound Facts

When a K15 workflow assertion is ingested, Selûne SHALL record its type, authority and verified source identity before making it available as a fact.

#### Scenario: Authority and source validation

- **GIVEN** authenticated order-file, ruling, receipt and commit fixtures plus a workspace note that repeats a ruling
- **WHEN** the adapter imports each assertion
- **THEN** it binds each admitted fact to its verified source ID, revision and digest, and the note retains advisory provenance

#### Scenario: Disputed audit claims

- **GIVEN** contradictory asserted program counts, unbound findings, builder availability and unmeasured cost claims
- **WHEN** the lead requests the accepted state
- **THEN** counts use the declared verified evidence set, unsupported metrics remain unknown and conflicting assertions remain unresolved until an authorized resolution

### Requirement: SRC-045 Global Supersession Guard

When an authorized fact supersedes an earlier fact, Selûne SHALL mark the predecessor dead for current use and reject managed outputs that depend on dead facts.

#### Scenario: Superseded ruling everywhere

- **GIVEN** a historical ceremony assertion, its replacement under ruling 602 and managed handoff, brief and prompt fixtures citing the old assertion
- **WHEN** Selûne attempts to publish or dispatch each fixture
- **THEN** it rejects each dead fact citation and preserves the assertion only in explicitly historical views

#### Scenario: Chain integrity and prose ingress

- **GIVEN** an active fact, a stale writer and imported prose expressing a previously superseded claim without a fact ID
- **WHEN** the writer proposes an unauthorized replacement, a self-link or a cycle, and the prose is submitted as an operational instruction
- **THEN** checks refuse invalid supersession and unmanaged assertions before publication, and nonoperational prose remains advisory

### Requirement: SRC-046 Append Only Orchestration History

When a K15 workflow event is accepted, Selûne SHALL durably append it and regenerate current views from the ordered event stream.

#### Scenario: Replay and current counts

- **GIVEN** order, ruling, goal and workstream events plus conflicting legacy STATE and checklist counts
- **WHEN** Selûne replays the same durable prefix twice from an empty projection
- **THEN** STATE, goals, workstreams and handoff views have the same canonical bytes, and each count uses the same view and disposition rules

#### Scenario: Causal append and interruption

- **GIVEN** duplicate operation IDs, one changed payload under a reused ID and two writers at the same head
- **WHEN** publication races or stops between append and view materialization
- **THEN** retry acknowledges the same append once, rejects mismatches and regenerates complete views from the last committed head

### Requirement: SRC-047 Deterministic Handoff Query

When a lead requests a handoff, Selûne SHALL derive its complete operational roster by query from one durable K15 snapshot.

#### Scenario: Standing work survives omissions

- **GIVEN** open Preview work, an oracle workstream waiting on a ruling and Dr Watt registered as a standing gate
- **WHEN** the outgoing note and draft loop omit these entries
- **THEN** the handoff still includes all three, with each status and next action derived from durable state

#### Scenario: Exact operational fields

- **GIVEN** open goals, active and paused workstreams, pending owner questions, a ruling cursor and pane observations
- **WHEN** the lead requests the handoff at a pinned event head
- **THEN** it includes each goal's value, lane and next step, each workstream's owner and per-tick check, all open questions, all rulings after the cursor and the pane model, effort and pending-input roster

#### Scenario: Complete view above the model budget

- **GIVEN** a handoff larger than the available recall packet allocation
- **WHEN** the successor reads the snapshot
- **THEN** stable paged output preserves every row and the successor can verify the complete manifest before accepting the lead token

### Requirement: SRC-048 Handoff Parity and Epoch Transfer

When a successor prepares to take the lead token, Selûne SHALL verify identical outgoing and successor views before committing the next lead epoch.

#### Scenario: Bad fingerprint or missing newest ruling

- **GIVEN** an invalid relay fingerprint or a supported newest ruling omitted by an older parser
- **WHEN** the successor compares snapshot and completeness identifiers
- **THEN** Selûne blocks transfer, reports the exact mismatch or unsupported input and preserves the current holder

#### Scenario: Compaction and competing transfer

- **GIVEN** a compacted successor with blurred paths, commit SHAs, pause reasons or owner questions
- **WHEN** the successor rebuilds the handoff by query and two transfers race or a new relevant event arrives
- **THEN** the rebuilt view uses the exact durable fields, and only a compare-and-swap on the verified current head and holder epoch may transfer authority

#### Scenario: Configured handoff threshold

- **GIVEN** ruling 596 in the imported K15 policy and trusted counters in that policy's token units
- **WHEN** the preparation and transfer thresholds are reached
- **THEN** the controller schedules the handoff at the configured preparation point and fences continued old-holder dispatch at the configured stop point

### Requirement: SRC-049 Restart Recovery and Off Host Export

When a K15 snapshot is requested for recovery, Selûne SHALL verify durable SSD history and export an allowlisted off-host bundle of paths, hashes and IDs.

#### Scenario: Verified restore after RAM loss

- **GIVEN** a verified off-host manifest, a lost scratch mount and accessible registered source artifacts
- **WHEN** a fresh host restores the workspace
- **THEN** it verifies the bundle and referenced hashes and reconstructs the same event head and canonical views

#### Scenario: Unavailable or unsafe restore

- **GIVEN** a missing source artifact, a corrupt envelope or a secret-bearing field in an export candidate
- **WHEN** the operator exports or restores
- **THEN** Selûne rejects the invalid bundle or reports an incomplete restore, and protected use of unverified context remains blocked

### Requirement: SRC-050 Versioned Delegation and Handoffs

When a lead delegates work, Selûne SHALL bind dispatch to a linted brief and verify declared output files before recording completion.

#### Scenario: Brief and channel contract

- **GIVEN** a scoped brief with pinned inputs, read or write mode, hard rules and declared output paths
- **WHEN** the broker dispatches one authorized lane or seat and later receives verified artifacts
- **THEN** it sends only the linted brief reference at dispatch and records output path, digest, counts and verdict for a hand-back of at most eight lines

#### Scenario: Output and completion identity

- **GIVEN** a report and DONE marker outside the declared output path or for an earlier dispatch
- **WHEN** the coordinator checks completion
- **THEN** it withholds completion and requests the artifact bound to the current dispatch ID and digest

### Requirement: SRC-051 Independent Review and Council Decisions

When a K15 review or council result would bind work, Selûne SHALL enforce the registered independence, voting and follow-up policy.

#### Scenario: Blind review and fix confirmation

- **GIVEN** review assignments across registered families and a proposed fix
- **WHEN** the review proceeds through collection, deduplication and merge
- **THEN** reviewer inputs stay isolated until submission, the merge cites primary evidence and a nonauthor confirms the fix independently

#### Scenario: Council quorum and numbers

- **GIVEN** independent JSON votes on one hashed prompt, a missing seat and an infrastructure launch failure
- **WHEN** the lead applies the K15 council policy
- **THEN** standard final quorum needs three agreeing seats across at least two families, infrastructure failure counts as no vote, and the selected value is the strictest that meets every recorded safety condition

#### Scenario: Standing cross family exception

- **GIVEN** an authenticated standing rule permitting a two-family 2–0 decision while a seat is unavailable
- **WHEN** the decision is proposed under that rule
- **THEN** its permitted actions stay reversible until the missing seat's dissent is reviewed, and its decision and follow-up remain traceable

### Requirement: SRC-052 Dr Watt Plan and Standing Gates

When a lead selects or accepts plan work, Selûne SHALL use the current Dr Watt dependency, check and trace records to enforce standing gates.

#### Scenario: Plan execution order

- **GIVEN** a Dr Watt plan with named sets, unmet dependencies, typed EARS identities and an acceptance check
- **WHEN** the lane executes the plan
- **THEN** it records the next eligible item, the pre-change failing check, the implementation trace and final check and verify results against the current tree

#### Scenario: Omitted standing gate

- **GIVEN** a cut request without a current oracle or Dr Watt verification result for its required set
- **WHEN** the lead proposes approval
- **THEN** the gate reports blocked even when a loop prompt or handwritten checklist omits that set

### Requirement: SRC-053 Durable Pane Identity and Input Admission

When a prompt or token transfer targets a pane, Selûne SHALL validate its live identity and pending-input state before dispatch.

#### Scenario: Occupied owner input

- **GIVEN** a pane with unsent owner text, an open dialog or an unknown input state
- **WHEN** a prompt or token-pass message is proposed
- **THEN** dispatch blocks without changing the pane buffer, and the pending state is available in the durable roster

#### Scenario: Name loss and stale screen

- **GIVEN** a removed pane alias, reused session name or old swarm board in the visible screen
- **WHEN** the broker refreshes herdr identity and state for the target
- **THEN** it verifies the registered pane and session incarnation, reports unknown or changed state and withholds dispatch until it has a current typed observation

### Requirement: SRC-054 Partial Pane Batch Reconciliation

When a batch pane operation is rejected, interrupted or partly applied, Selûne SHALL reconcile each target with observed effects before retry or completion.

#### Scenario: Late approval rejection

- **GIVEN** a six-target start request with some starts observed before cancellation and one startup input dialog
- **WHEN** the dispatcher receives the rejection
- **THEN** it stops future starts, records actual per-pane outcomes and reconciles unknown ones without treating the batch as entirely rejected

#### Scenario: Idempotent recovery

- **GIVEN** an interrupted batch with duplicate requests and a surviving started pane
- **WHEN** the supervisor retries an authorized unresolved target
- **THEN** stable per-target operation IDs prevent duplicate starts and preserve the already observed states

### Requirement: SRC-055 Model Effort and Quota Control

When a session starts, resumes, resets or changes accounts, Selûne SHALL compare observed model and effort with the authorized profile before protected dispatch.

#### Scenario: Footer drift and fallback

- **GIVEN** a pinned high-effort worker session whose footer indicates a downgraded fallback, a lower effort or an unknown model
- **WHEN** a resumed, reset or account-switched session requests work
- **THEN** the broker blocks dispatch and withholds acceptance of mismatched output until an authorized profile is observed

#### Scenario: Quota and recovery

- **GIVEN** a quota exhausted worker and a quota display without an authenticated reset result
- **WHEN** the coordinator schedules the next tick
- **THEN** it records the block, confirms capacity after reset or an authorized same-model account move, and checks the footer again before redispatch

#### Scenario: Audited reassignment

- **GIVEN** repeated worker nonprogress and a registered policy authorizing a fallback seat to take over with independent audit
- **WHEN** the authorized lead reassigns the work
- **THEN** it creates a distinct dispatch with the approved profile, retains dissent and requires independent audit of the replacement result

### Requirement: SRC-056 Swarm Liveness and Measured Progress

When the coordinator reports progress, Selûne SHALL verify worker activity, DONE artifacts and measured rates from the current dispatch.

#### Scenario: Idle is not completion

- **GIVEN** an idle coordinator while workers still run and a stale DONE file from a prior dispatch
- **WHEN** completion is evaluated
- **THEN** it remains open until current DONE artifacts and their declared outputs verify

#### Scenario: Parked work and reporting

- **GIVEN** unblocked work, more than two parked workers, a missed five-minute heartbeat or a worker unchanged for 30 minutes
- **WHEN** the supervisor evaluates the tick
- **THEN** it records and applies the authorized reassignment or redispatch action, and estimates use recorded work and review durations or a typed insufficient-data result

### Requirement: SRC-057 Trusted Launch and Main Checkout Protection

When Dreamscape launches a managed worker, Selûne SHALL validate its approved workspace, checkout and execution mode before starting the process.

#### Scenario: Main checkout and stop hooks

- **GIVEN** an agent or read-only seat assigned a path that resolves to the main checkout and a cwd-sensitive stop hook
- **WHEN** launch or a managed directory change is requested
- **THEN** it refuses that path and uses only an approved isolated checkout whose hooks and scope match the assignment

#### Scenario: Headless trust failure

- **GIVEN** an authorized one-shot seat and a CLI launch refusal in an untrusted directory
- **WHEN** the outcome reaches the coordinator
- **THEN** it records an infrastructure failure without an output or vote, and can retry in the authorized trusted execution mode

### Requirement: SRC-058 Git and Disk Resource Admission

When a worktree, Git process or build requests resources, Selûne SHALL enforce host disk and memory policy under a bounded scope.

#### Scenario: Metadata exhaustion controls

- **GIVEN** a disk-governor STOP flag, unsafe btrfs metadata headroom or a new worktree beyond the configured inventory threshold of 20 in the K15 profile
- **WHEN** a heavy allocation is proposed
- **THEN** it enforces the configured stop and capacity decisions, reports the worktree count and uses the shared build target for admitted builds

#### Scenario: Lazy fetch and process pressure

- **GIVEN** a Git job that would perform lazy fetch or exceed the task or memory budget
- **WHEN** the supervisor prepares or runs the command
- **THEN** it rejects partial or lazy-fetch behavior and contains admitted Git work in a capped process scope

### Requirement: SRC-059 Referenced Artifact Retention

When a branch, worktree, graph or bound file is moved or removed, Selûne SHALL verify its live references and publish only an authorized audited change.

#### Scenario: Pinned branch and bound file

- **GIVEN** a dependency-pinned fork ref, a private unrecovered ref, a valid cell lease and a file used by an external job body
- **WHEN** cleanup inventories branches, worktrees and files
- **THEN** it lists the dependencies, retains every protected item and refuses any deletion whose reference set is unknown

#### Scenario: Audited graph relocation

- **GIVEN** a graph snapshot referenced by a cut and a lead stop or transfer fence
- **WHEN** a proposed relocation or cleanup changes its catalog path
- **THEN** it preserves the registered digest and prior identity, requires the authorized review and publishes the new reference atomically after the fence permits it

#### Scenario: Eligible branch retirement

- **GIVEN** retired merged lane branches and branches whose merge or remote provenance cannot be verified
- **WHEN** the owner or authorized lane applies an approved cleanup plan
- **THEN** only eligible branches retire, private and pinned refs remain reachable, and results record the local and remote outcomes

### Requirement: SRC-060 Tree Epoch and Time Bound Receipts

When a receipt is offered for acceptance, Selûne SHALL verify its tree, ruling epoch, trusted time, job identity and actual execution evidence.

#### Scenario: Missing or fabricated execution evidence

- **GIVEN** a job with a missing TREE line, a synthesized DEV stamp or a copied PASS line with no runner observation
- **WHEN** the gate evaluates the receipt
- **THEN** it rejects the claim and keeps the gate unpassed even if the job exit code is zero

#### Scenario: Latest result and replay

- **GIVEN** an earlier GREEN, a later RED and a replay of the earlier receipt for the same gate scope
- **WHEN** Selûne derives the current verdict
- **THEN** the RED remains current, and a pending newer run or a conflicting receipt at the current position blocks acceptance

#### Scenario: Wrong tree epoch or time

- **GIVEN** a receipt from another tree, an old ruling epoch or outside the authorized time window
- **WHEN** a lead evaluates the current cut
- **THEN** the result remains historical and cannot satisfy the current gate

### Requirement: SRC-061 Exact Acceptance Check Integrity

When a plan check reports a result, Selûne SHALL verify its pinned inputs, actual assertions, covered scope and result classification.

#### Scenario: Missing refs and presence-only checks

- **GIVEN** a missing repository ref, a missing required file and a check that asserts only that a test file exists
- **WHEN** a gate evaluates each case
- **THEN** each case fails closed with its specific missing-input or unexecuted-assertion reason

#### Scenario: Directory coverage and status counts

- **GIVEN** a PY2MBT fixture that omits its required scan root and a table with PASS, FAIL and unknown rows
- **WHEN** the checks and settlement view run
- **THEN** the scan fails its expected-input assertion and only verified eligible PASS rows count as settled

#### Scenario: Safe golden fixtures

- **GIVEN** a clearance golden test that would request live authorization or an output with real-world effect
- **WHEN** the synthetic test profile validates its capabilities
- **THEN** it refuses that path before test execution, and approved synthetic fixtures can run without live authority or credentials

### Requirement: SRC-062 Oracle Cut Coverage

When an oracle gate targets a cut, Selûne SHALL verify the full pinned module set against available immutable inputs before accepting the gate.

#### Scenario: Zero or incomplete comparison

- **GIVEN** ten required modules, missing pinned commits, a run that compares zero modules and separate drifted inputs
- **WHEN** the cut's oracle gate runs
- **THEN** no partial or empty comparison can pass, and the gate identifies unresolved pins, untested modules or observed drift

#### Scenario: Full cut oracle result

- **GIVEN** all exact cut pins and the expected oracle module manifest
- **WHEN** the registered comparison completes for every module
- **THEN** the resulting receipt names the tested set, cut tree and ruling epoch and can enter the normal acceptance check

### Requirement: SRC-063 Preview Signing Authority Isolation

When a Preview execution requests live signing capability, Selûne SHALL require the registered audited execution identity and keep signing material outside Dreamscape.

#### Scenario: Unregistered execution

- **GIVEN** a synthetic signer capability, an unreviewed executable or ref and an audited submit identity
- **WHEN** the unreviewed caller requests Preview execution or declares access based on a graph edge
- **THEN** the authority service denies it before any signing effect, and the graph remains advisory

#### Scenario: Audited binding changes

- **GIVEN** an audited execution bound to an exact tree, executable identity, ruling epoch and active permit
- **WHEN** the executable or tree changes
- **THEN** the earlier authorization remains invalid for the new execution, and admission requires fresh verified evidence

### Requirement: SRC-064 Preview Attempt and Spend Bounds

When a Preview operation requests admission, Selûne SHALL enforce both its authorized attempt limit and cumulative spend limit before effects.

#### Scenario: Attempts or spend exceed authorization

- **GIVEN** a synthetic clearance authorizing one attempt and a bounded DUST amount
- **WHEN** two operations compete, a request inflates the attempt allowance or the proposed spend exceeds the remaining cap
- **THEN** admission uses the trusted clearance, reserves both limits atomically and rejects any request beyond either limit

#### Scenario: Uncertain execution outcome

- **GIVEN** an admitted operation with a reserved amount and an interrupted result
- **WHEN** a retry is proposed
- **THEN** the service retains the reservation or records authoritative settlement before admitting further spend and never treats uncertainty as unused clearance

### Requirement: SRC-065 Tree Versioned Large Graph Projection

When a K15 graph snapshot is admitted, Selûne SHALL verify full provenance and partition its projection by source tree within the RAM cap.

#### Scenario: Cut and post-cut coexistence

- **GIVEN** distinct cut and post-cut snapshots with roughly 80,000 nodes each and their own `PROVENANCE.json` records
- **WHEN** both are registered and queried
- **THEN** each keeps its repo, revision, tree SHA, selector globs, tool versions, digests and counts and returns only its own tree's graph

#### Scenario: Bounded paged projection and legacy staleness

- **GIVEN** a graph too large for the hot per-workspace RAM cap and a legacy cache bound to an older branch
- **WHEN** the reader requests the current tree
- **THEN** bounded selective pages remain within the RAM budget and exact-tree SSD reads or an explicit unavailable result replace the stale graph

### Requirement: SRC-066 Versioned K15 YAML Ontology Import

When a K15 ontology is imported, Selûne SHALL validate its declared versioned schema and provenance before publishing advisory definitions.

#### Scenario: Supported K15 schema

- **GIVEN** a signed or otherwise verified source manifest for `ontology-v2.yaml` version 2.6.0
- **WHEN** the importer validates its supported definitions
- **THEN** it preserves the version, IDs, aliases, inheritance, typed properties and relation signatures and exposes the definitions in the appropriate tree view

#### Scenario: Unsupported or unsafe YAML

- **GIVEN** unknown schema fields that affect semantics, unresolved types, a cyclic hierarchy or unsupported YAML tags or expansions
- **WHEN** import validation runs
- **THEN** it rejects the candidate as a whole and keeps the previous verified ontology without executing YAML or fetching schema dependencies

### Requirement: SRC-067 Event Derived K15 Instance Queries

When a K15 ledger event changes instance state, Selûne SHALL update the cited graph views from verified events at the corresponding tree and event head.

#### Scenario: Settlement lineage

- **GIVEN** events for a program call, proof artifact, Preview transaction, readback, key identifier, manifest, contract instance and receipt
- **WHEN** a settled-program query runs after the complete verified event chain commits
- **THEN** it returns the program with its public key IDs, contract instance and verified receipt and binds each result to the matching tree and head

#### Scenario: Incomplete, red or stale instance state

- **GIVEN** an older instance projection, an unverified readback, a later RED, an oracle verdict and an active goal update
- **WHEN** the next tick reads the new ledger head
- **THEN** it processes the verified updates together or reports the projection stale, and it excludes incomplete or failed chains from the settled result

### Requirement: SRC-068 Agent Neutral Zero Secret CLI

When a managed client calls the orchestration CLI, Selûne SHALL apply one typed contract and reject secret-bearing fields before effects or output.

#### Scenario: Equivalent client contracts

- **GIVEN** authorized Claude, Codex, agy, Grok and Muse adapters with the same workspace and typed request
- **WHEN** they query or propose the same action
- **THEN** they get identical schema, status and reference semantics without inheriting authority from the client name

#### Scenario: Secret denial without retention

- **GIVEN** synthetic secret placeholders in denied fields, unknown formats or unapproved nested references
- **WHEN** the CLI handles the requests
- **THEN** it rejects them before persistence, export or dispatch and returns a bounded diagnostic without the supplied values in logs, errors or receipts

### Requirement: SRC-069 Deterministic K15 Migration Import

When a K15 migration preview is requested, Selûne SHALL import declared legacy inputs into a reproducible staged event view with verified source bindings.

#### Scenario: Complete legacy source set

- **GIVEN** pinned RULINGS.md, sf ledger, GOALS.tsv, WORKSTREAMS.tsv, order files, Dr Watt index, graph provenance and ontology, wiki index and eligible memory facts
- **WHEN** the same import runs twice in preview mode
- **THEN** source order, event IDs, conflict reports and view digests agree, and legacy state remains unchanged

#### Scenario: Seeded supersession and conflict

- **GIVEN** the historical assertions and rulings 596, 598, 599, 602 and 603–609 with their authenticated source records
- **WHEN** the import applies the migration rules
- **THEN** authorized supersession and handoff policy take effect, ruling 602 retires the ceremony assertion, and unresolved or unsupported records block cutover

### Requirement: SRC-070 Migration Parity and Scratch Cutover

When a K15 migration is proposed for activation, Selûne SHALL require owner approval, verified handoff parity and explicit scratch recovery policy.

#### Scenario: Handoff difference classification

- **GIVEN** a generated handoff and legacy TOP-LEAD-HANDOFF.md with a missing workstream and a stale assertion
- **WHEN** the parity check compares both at a pinned cursor
- **THEN** it distinguishes missing authoritative coverage from stale legacy text, and blocks cutover until each difference has an approved resolution

#### Scenario: Successor from Dreamscape alone

- **GIVEN** a fresh successor and the accepted durable import with legacy notes excluded from the successor environment
- **WHEN** the Dr Watt WORKFLOW check reconstructs the handoff
- **THEN** goals, workstreams, questions and rulings equal the outgoing view, and cutover requires the owner-approved scope and matching verification

#### Scenario: Scratch switch and restart

- **GIVEN** an approved scratch cutover for TMPDIR, caches and linked worktrees
- **WHEN** the registered environment is switched and a restart destroys the old RAM state
- **THEN** durable commits, events and verified checkpoints remain available, unacknowledged RAM edits are identified as volatile, and scratch-only state never satisfies handoff parity
