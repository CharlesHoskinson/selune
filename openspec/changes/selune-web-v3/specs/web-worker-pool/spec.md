# Web Worker pool

The worker port coordinates bounded generation. The game retains responsibility for deterministic chunk contents and publication.

## ADDED Requirements

### Requirement: SWB3-048 Worker entry eligibility

When the world generator starts a worker, the Jenevelle worker port shall load its pinned versioned same-origin module.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-048 fixture
- **WHEN** the acceptance runner executes the case
  > Start both js and Wasm-GC worker flavors with an expected bundle digest and injected mismatches.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Only declared bootstrap imports execute. The invalid module fails in a typed startup path.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-048 mutant
- **WHEN** the runner injects the defect
  > Load an old unversioned module or dynamically evaluate worker code.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-048
```

### Requirement: SWB3-049 Worker dispatch cap

While chunk generation requests are outstanding, the Jenevelle worker pool shall limit posted requests to four.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-049 fixture
- **WHEN** the acceptance runner executes the case
  > Toggle seed 42 into v3 and work through all 289 chunks while recording pending, in-flight and completion counts (replacing the legacy `MAX_IN_FLIGHT = 4` queue in `main.js`).
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Peak outstanding is four. A responsive worker finishes 289 jobs with zero timeouts and zero synchronous generations.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-049 mutant
- **WHEN** the runner injects the defect
  > Post a fifth request to a healthy saturated worker.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-049
```

### Requirement: SWB3-050 Worker deadline settlement

If a worker request receives no reply within four thousand milliseconds, then the Jenevelle worker pool shall resolve it with a typed timeout.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-050 fixture
- **WHEN** the acceptance runner executes the case
  > Advance a monotonic fake clock to 3999 then 4000 ms. Deliver a late response and reuse its slot.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The request settles once at its deadline and releases capacity. Its late reply cannot affect the retry.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-050 mutant
- **WHEN** the runner injects the defect
  > Leave the request registered or complete the replacement from its late reply.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-050
```

### Requirement: SWB3-051 Consecutive timeout failure

When the worker reaches three consecutive request timeouts, the Jenevelle worker pool shall report that worker unavailable.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-051 fixture
- **WHEN** the acceptance runner executes the case
  > Run two timeouts, one valid reply, then three timeouts. Include load failure and runtime crash.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > A valid reply resets the count. On the third consecutive timeout the pool exposes unavailable, settles every outstanding request once, and terminates the worker before any respawn.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-051 mutant
- **WHEN** the runner injects the defect
  > Keep posting to a dead worker or count nonconsecutive timeouts together.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-051
```

### Requirement: SWB3-052 Worker identity fencing

If a generation reply has a mismatched world epoch, chunk key, residency, or request generation, then the Jenevelle worker pool shall discard that reply.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-052 fixture
- **WHEN** the acceptance runner executes the case
  > Interleave world switch, chunk eviction, reload, timeout retry and late worker replies.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Only the current composite identity can publish. Cancelled jobs release their own leases only.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-052 mutant
- **WHEN** the runner injects the defect
  > Compare only coordinates or accept an old request with the same residency.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-052
```

### Requirement: SWB3-053 Targeted generation recovery

When one generation request exhausts its retries, the Selunecraft streamer shall send only that live key to synchronous fallback.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-053 fixture
- **WHEN** the acceptance runner executes the case
  > Corrupt one chunk repeatedly while keeping the worker healthy for other keys. Then run a dead-worker case.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Exhaustion remains accounted until fallback. Healthy unrelated keys still run off-thread. Dead workers allow bounded general fallback.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-053 mutant
- **WHEN** the runner injects the defect
  > Enable sticky global synchronous fallback after one corrupt reply.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-053
```

### Requirement: SWB3-054 Worker packet admission

If a worker payload violates its declared chunk format or residency, then the Selunecraft chunk bridge shall report its actual recovery disposition.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-054 fixture
- **WHEN** the acceptance runner executes the case
  > Apply three bad payloads (including a 24,588-byte canonical chunk passed in place of a 24,604-byte worker envelope), a fourth exhausted one, and a corrupt duplicate for a loaded chunk.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Results are requeued, fallback, and ignored as applicable. No partial chunk becomes visible.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-054 mutant
- **WHEN** the runner injects the defect
  > Report requeued for a loaded duplicate or publish an incomplete payload.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-054
```

### Requirement: SWB3-055 Authoritative load before generation

When a live chunk request has an authoritative stored record, the Selunecraft streamer shall publish that record before considering seed generation.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-055 fixture
- **WHEN** the acceptance runner executes the case
  > Resume with a v3 edit, delayed storage reads and absent worker. Then test an explicit miss and read failure.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The verified record becomes live under current residency. Only an explicit missing record permits seed generation for an existing authority.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-055 mutant
- **WHEN** the runner injects the defect
  > Bypass storage on worker failure or consume canonical bytes as a worker envelope.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-055
```

### Requirement: SWB3-056 Deterministic chunk publication

When multiple chunks finish generation out of order, the Selunecraft streamer shall publish them through the bounded active-world completion queue.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-056 fixture
- **WHEN** the acceptance runner executes the case
  > Replay the same completion matrix on all three targets with reordered replies and overlapping edits.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The published key, revision and residency trace matches the declared deterministic policy. Active local edits survive hydration.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-056 mutant
- **WHEN** the runner injects the defect
  > Apply directly from a worker callback outside the owner queue.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-056
```

### Requirement: SWB3-057 Worker shutdown

When the application replaces a world, the Jenevelle worker port shall settle that world's outstanding requests without publication.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-057 fixture
- **WHEN** the acceptance runner executes the case
  > Switch worlds with active jobs, read callbacks, timers, stale packets and transfers.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Old timers and queue entries drain once. Transfer ownership stays valid until a terminal state.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-057 mutant
- **WHEN** the runner injects the defect
  > Publish an old reply during shutdown or retain its transferred buffer indefinitely.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-057
```
