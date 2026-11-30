# Crypto execution

## Purpose

Support independent cryptographic jobs, distributed protocol sessions, and ordered ledger transitions through their respective authority, ordering, and recovery contracts.

## ADDED Requirements

### Requirement: SCR-024 Ordered transaction authority

Given an ordered block and its expected parent, the coordinator SHALL select one canonical outcome per slot in block order.

#### Scenario: Receive results out of order

- **WHEN** later slots finish before the head slot, including repeated transaction bytes
- **THEN** compare the selected outcomes, receipts and state root with the serial fold over the same ordinals.

### Requirement: SCR-025 Typed stage boundaries

The execution API SHALL use package-abstract types to restrict construction of authoritative stage values.

#### Scenario: Cross a stage without validation

- **WHEN** an external package constructs a sealed block, passes a worker ticket to the writer or omits a protocol outcome variant
- **THEN** require the pinned MoonBit compiler to reject the program.
- Confirm that copying a handle type-checks. Validate authority and one-time consumption in the defining package's runtime registry.

### Requirement: SCR-026 Public precheck isolation

When a public precheck runs ahead of the cursor, it SHALL use only immutable inputs bound to the block profile and slot.

#### Scenario: Change a verification dependency

- **WHEN** an earlier slot rotates an account key or the block crosses a suite activation height
- **THEN** repeat the state-dependent authorization at the cursor and compare the selected result with the serial evaluator.
- Test wrong profile, verifier and parent identities. Use the serial path for state-dependent checks without a complete observation.

### Requirement: SCR-027 Snapshot dependency completeness

When an attempt is eligible for reuse, the host SHALL record versions for every permitted point input and potential write target.

#### Scenario: Create and delete an absent key

- **WHEN** a key is absent in the parent, created by an earlier slot and deleted before the candidate reaches the cursor
- **THEN** detect the changed absence version and make the attempt ineligible for reuse.
- Try a blind write, an undeclared output key and a rolling-root or range input. Verify rejection of undeclared writes and routing of global or range reads through the serial evaluator.

### Requirement: SCR-028 Ordered validation and fallback

If a ready attempt is absent, stale or ineligible at the cursor, then the coordinator SHALL evaluate that slot against the current staged prefix.

#### Scenario: Invalidate a speculative rejection

- **WHEN** an earlier slot supplies a key that was missing during speculation
- **THEN** discard the tentative error, run one authoritative inline evaluation and select its current outcome.
- Compare an independently reusable slot and a pair of colliding writes. Exercise the fallback with the worker pool saturated.

### Requirement: SCR-029 Gas and fault separation

When the coordinator selects an outcome, it SHALL charge its protocol gas once and apply the block cap to the ordered total.

#### Scenario: Retry across the gas boundary

- **WHEN** an attempt is discarded, a worker times out or a slot crosses the remaining block budget
- **THEN** compare the charge, canonical error and publication decision with the serial oracle.
- Test the exact gas boundary and one unit above. Include a transaction whose next VM charge exceeds the remaining block allowance but fits its own budget. Preserve the durable parent for an over-budget block. Classify wall-clock failures as operational events.

### Requirement: SCR-030 Bounded admission and drain

The scheduler SHALL enforce item, byte, snapshot and work limits through completion or confirmed worker quiescence.

#### Scenario: Cancel a saturated worker pool

- **WHEN** unequal-cost jobs fill the queue and the scheduler cancels a running job
- **THEN** hold each physical reservation until it is safe to reuse, enforce all limits and preserve the coordinator's reserved capacity.
- Saturate producer, per-peer, global and snapshot limits. Show head progress while future-slot work holds every speculative permit, under finite faults and a runnable coordinator.

### Requirement: SCR-031 Completion identity

If a reply fails to match a live ticket, then the coordinator SHALL discard it without changing consensus state or gas.

#### Scenario: Deliver an old result to a reused slot

- **WHEN** an old reply arrives after a replacement worker takes the same slot
- **THEN** preserve the new reservation, the cursor, the staged prefix and the ordered receipts.
- Repeat for duplicate results and a valid-looking payload with the wrong parent, profile, artifact, stage or attempt ID.

### Requirement: SCR-032 Atomic and idempotent publication

When a sealed block is published, the writer SHALL bind its durable state, root, receipt commitment, block identity and cursor to one atomic transaction.

#### Scenario: Restart after an ambiguous commit

- **WHEN** the node crashes immediately before or after the storage acknowledgment and the same block is resubmitted
- **THEN** recover the old or complete new state and resolve the retry from the durable block identity without a second application.
- Exercise stale-parent rejection, cancellation of a pending commit and concurrent snapshot readers. Distinguish an active transaction after `SQLITE_BUSY`, a lost success acknowledgment and a sync error. Inject actual process loss at the adapter boundary.

### Requirement: SCR-033 Schedule-independent conformance

Given the same ordered block, parent and profile, every supported worker schedule SHALL match the serial reference observables.

#### Scenario: Replay distinct schedules

- **WHEN** the serial, parallel-precheck and speculative executors run with different worker counts and injected faults
- **THEN** compare exact accepted or rejected status, ordered result bytes, gas, receipts and root.
- Save the inputs and ordered scheduler decisions. Replay each failing schedule individually and compare its first divergent event.

### Requirement: SCR-034 Speculation admission

Where speculative execution is enabled, the release gate SHALL require schedule parity, resource bounds and a measured benefit on the supported workload.

#### Scenario: Compare conflicting and independent batches

- **WHEN** a proposed speculative profile runs independent, mixed and hot-key blocks
- **THEN** report throughput, tail latency, memory high-water, fallback fraction and redundant work against the serial and precheck baselines.
- Record the policy threshold and corpus before measurement. Use the ordered baseline when the profile fails the gate.

### Requirement: SCR-035 Secret-provider isolation

While native signing is enabled, the node SHALL isolate its provider capacity and one-use operations from public worker retries and scheduling.

#### Scenario: Saturate public work during a signing retry

- **WHEN** public validation saturates its queue while a signing operation times out or a key rotates
- **THEN** preserve provider capacity and resolve the existing intent under its key epoch before granting another one-use operation.
- Admit co-location profiles only after the supported hardware and provider pass concurrent leakage and availability checks.
- Preserve an unknown device outcome across restart. Require exclusive authority per signing share and epoch. Exercise clones of a restored signer with distinct request IDs before enabling threshold operations.

### Requirement: SCR-036 Independent cryptographic jobs

When an application submits an independent cryptographic job, the framework SHALL execute it under the selected provider's key, nonce and resource contract.

#### Scenario: Seal and recover an encrypted artifact

- **WHEN** concurrent recipients use the artifact registry and a worker restarts during encryption
- **THEN** verify successful opening for authorized recipients, deterministic rejection of altered envelopes and nonce uniqueness over each encryption key's lifetime.
- Exercise AEAD, recipient key wrapping, release signatures and ciphertext commitments. Bind the suite, recipient envelopes and ciphertext commitment to the signed release. Test cancellation, restart, key reimport, bad contexts and wrong recipient keys. Compare deterministic results across worker counts. Run the fixture as a standalone application.

### Requirement: SCR-037 Distributed protocol sessions

When processing a step, the session adapter SHALL bind it to the suite, session, round, role and transcript under the profile's recovery policy.

#### Scenario: Restart a threshold signing session

- **WHEN** a participant restarts after releasing a nonce commitment and a delayed request or reply arrives
- **THEN** reject cross-session or stale work and preserve the one-use state required by the pinned protocol.
- Run two concurrent sessions under a named threshold or MPC profile. Inject delay, duplicate messages and allowed dropout. Check the protocol's permitted outcomes. Exercise an uncertain provider dispatch and keep new work within the same resource envelope.

### Requirement: SCR-038 Ordered ledger profiles

Given a ledger profile and an ordered block, the framework SHALL use the profile's deterministic transition and ordered publication contract.

#### Scenario: Exercise two ledger profiles through the shared executor

- **WHEN** UTXO and account profiles each run independent, conflicting and dependent transactions under different worker schedules
- **THEN** compare each profile's ordered receipts, gas and authenticated state with its own serial reference.
- Add the second profile through the profile interface and fixtures. Use the same worker coordinator, replay and evidence interfaces. Exercise a late worker reply and an ambiguous commit.
