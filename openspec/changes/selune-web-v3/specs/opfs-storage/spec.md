# OPFS and IndexedDB storage

The storage runtime picks one authority for each world. The application retains each edit until the authority acknowledges its revision.

## ADDED Requirements

### Requirement: SWB3-033 Canonical region codec

When a region file is encoded, the Jenevelle OPFS codec shall produce the versioned canonical chunk records.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-033 fixture
- **WHEN** the acceptance runner executes the case
  > Round-trip an existing RC10b `SCR3` region fixture (16-byte header, 1,024 slots times 24 bytes, records starting at byte 24,592) with signed keys, uint64 revisions, embedded coordinates, bounds checks, and payload digests.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The existing bytes decode exactly. The 24,588-byte canonical chunk remains distinct from the 24,604-byte worker envelope with an active residency.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-033 mutant
- **WHEN** the runner injects the defect
  > Pass a 24588-byte canonical record directly to the 24604-byte worker decoder.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-033
```

### Requirement: SWB3-034 Signed region addressing

When a chunk key is mapped to a region, the Jenevelle storage runtime shall use floor division for signed coordinates.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-034 fixture
- **WHEN** the acceptance runner executes the case
  > Exercise both signed extremes and boundaries around negative 32, zero and positive 32.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Region and local index match exact signed arithmetic for both axes. Local coordinates stay in 0 through 31.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-034 mutant
- **WHEN** the runner injects the defect
  > Use truncating division for negative keys.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-034
```

### Requirement: SWB3-035 Canonical lock key

When a writer opens a region transaction, the Jenevelle OPFS port shall use its canonical world and region lock key.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-035 fixture
- **WHEN** the acceptance runner executes the case
  > Open two tabs and two independent handles to the same world and region. Add a distinct-world and distinct-region control.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Only the same key serializes. Each lock name is injective over the admitted key domain.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-035 mutant
- **WHEN** the runner injects the defect
  > Key locks by per-handle identity or ambiguous string concatenation.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-035
```

### Requirement: SWB3-036 Precommit timeout abort

If an OPFS writer times out before commit, then the Jenevelle OPFS port shall abort its tentative write.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-036 fixture
- **WHEN** the acceptance runner executes the case
  > Hold the writer before close and exhaust its active budget. Resume the delayed callback after a newer successful write.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The old write never closes or publishes. The next writer can commit and the typed failure is timeout.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-036 mutant
- **WHEN** the runner injects the defect
  > Let precommit work close after its timeout and overwrite the new bytes.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-036
```

### Requirement: SWB3-037 Commit phase lock barrier

While an OPFS write is closing or its durable readback is unresolved, the Jenevelle OPFS port shall hold the region lock asynchronously without blocking the animation frame callback.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-037 fixture
- **WHEN** the acceptance runner executes the case
  > Gate revision 7 async main-thread `createWritable` close under `locks.request` in tab 1 while animation frames continue, let its original precommit deadline elapse and keep tab 2 eligible. Then settle close while holding fresh-handle readback (`FileSystemSyncAccessHandle` stays out of scope for v3.0).
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Tab 2 cannot enter during close or readback, and neither `close()` nor readback blocks the `requestAnimationFrame` callback (the frame owner yields and waits on a typed completion callback). When the lock is released, tab 2 can commit revision 8 and a fresh handle sees revision 8.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-037 mutant
- **WHEN** the runner injects the defect
  > Release on the old deadline and force revision 7 to publish after revision 8, release after close before verified readback, or run `close()` or readback synchronously inside the `rAF` callback.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-037
```

### Requirement: SWB3-038 Waiter queue timeout

If an OPFS lock waiter reaches its queue deadline, then the Jenevelle OPFS port shall cancel that waiter.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-038 fixture
- **WHEN** the acceptance runner executes the case
  > Hold the owner in Commit. Expire a waiter in the local queue and another waiter already queued for the browser Web Lock. Then admit a fresh waiter after release.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Both expired waiters report queue timeout without entering the critical section. The next eligible waiter can acquire and write.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-038 mutant
- **WHEN** the runner injects the defect
  > Keep an expired waiter in the local queue or omit cancellation of the pending browser lock request.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-038
```

### Requirement: SWB3-039 Durable readback

When OPFS commits a chunk write, the Jenevelle storage runtime shall acknowledge it only after verified durable readback.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-039 fixture
- **WHEN** the acceptance runner executes the case
  > Inject an uncertain close, a differing readback digest, and a succeeding close with a fresh-handle readback. Attempt a later write before and after serialized revalidation.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Durable acknowledgement includes exact world key, chunk key, revision and bytes. Failure retains pending work. A later writer waits for revalidation of uncertain publication.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-039 mutant
- **WHEN** the runner injects the defect
  > Acknowledge before close or skip readback identity. In a separate mutant write while the close outcome still needs serialized revalidation.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-039
```

### Requirement: SWB3-040 Stale revision refusal

If a chunk write has a revision below the durable revision, then the Jenevelle store shall reject that write as stale.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-040 fixture
- **WHEN** the acceptance runner executes the case
  > Commit revision 7, then submit revisions 1 and 8 to the same chunk.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Revision 1 leaves durable bytes unchanged and reports revision 7. Revision 8 can commit.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-040 mutant
- **WHEN** the runner injects the defect
  > Overwrite revision 7 with delayed revision 1.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-040
```

### Requirement: SWB3-041 Same revision equality

When a write repeats the durable revision, the Jenevelle store shall classify it by exact payload equality.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-041 fixture
- **WHEN** the acceptance runner executes the case
  > Submit equal and unequal payloads at revision 7 on different handles.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Equal bytes yield idempotent acknowledgement. Unequal bytes yield a conflict with the durable revision intact.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-041 mutant
- **WHEN** the runner injects the defect
  > Treat a conflicting payload at the same revision as idempotent.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-041
```

### Requirement: SWB3-042 Pending edit recovery

If a chunk write fails or conflicts, then the Selunecraft edit controller shall retain the current edit for retry.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-042 fixture
- **WHEN** the acceptance runner executes the case
  > Prime revision 7, inject stale, conflict, quota and close faults, and concurrently replace the pending edit.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Only the current edit can be cleared by its matching acknowledgement. Retry uses the durable revision and session fence. A same-revision conflict requires explicit reconciliation before retry.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-042 mutant
- **WHEN** the runner injects the defect
  > Drop a same-revision conflict or clear a newer edit on old completion.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-042
```

### Requirement: SWB3-043 Preopen edit queue

While the authoritative store is opening, the Selunecraft edit controller shall retain pending edits for that world epoch.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-043 fixture
- **WHEN** the acceptance runner executes the case
  > Delay store opening and edit one chunk twice. Switch worlds during a separate delayed open.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The current edit flushes after open. The stale world never writes into the replacement store.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-043 mutant
- **WHEN** the runner injects the defect
  > Discard the pending set on successful open or carry it into another world.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-043
```

### Requirement: SWB3-044 Authoritative store selection

If a world creation probe rejects OPFS and validates IndexedDB, then the Jenevelle storage runtime shall persist IndexedDB as the authority for that world.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-044 fixture
- **WHEN** the acceptance runner executes the case
  > Force OPFS capability denial with a successful IndexedDB write and readback. Reopen with OPFS restored. Then deny both backends for a different new world.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The first world records IndexedDB once and reopens through IndexedDB. The original OPFS world keeps its store. The world with two failed probes is visibly unsaved and has no authority record.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-044 mutant
- **WHEN** the runner injects the defect
  > Silently switch a world’s authority after creation or record IndexedDB after its creation probe fails.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-044
```

### Requirement: SWB3-045 Unavailable recorded authority

If the recorded world store is unavailable on reopen, then the Selunecraft save controller shall refuse writable access to that world.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-045 fixture
- **WHEN** the acceptance runner executes the case
  > Make the recorded OPFS or IndexedDB store unavailable after creating durable edits.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The controller provides a typed unavailable state and does not create a substitute authoritative world.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-045 mutant
- **WHEN** the runner injects the defect
  > Start writable seed terrain under a different storage backend.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-045
```

### Requirement: SWB3-046 Dirty residency gate

While a chunk edit lacks a matching durable acknowledgement, the Selunecraft streamer shall retain that chunk state.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-046 fixture
- **WHEN** the acceptance runner executes the case
  > Exceed the distance threshold with revision 8 dirty and revision 7 acknowledged. Then acknowledge revision 8.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > Revision 7 cannot permit eviction. Once revision 8 is durable, eligible clean state can evict.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-046 mutant
- **WHEN** the runner injects the defect
  > Evict on any write completion or on mesh dirty drain.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-046
```

### Requirement: SWB3-047 Unsaved world indicator

While an edit remains pending after a write failure, the Selunecraft interface shall show the unsaved world indicator.

#### Scenario: Acceptance

- **GIVEN** the pinned, target-specific SWB3-047 fixture
- **WHEN** the acceptance runner executes the case
  > Inject write refusal, stale acknowledgement, then successful retry of the current edit.
- **THEN** the runner compares the typed output and recorded effects with the fixture
  > The warning remains visible until all current edits are durable. Menu navigation keeps the warning.

#### Scenario: Negative control

- **GIVEN** the same fixture and the SWB3-047 mutant
- **WHEN** the runner injects the defect
  > Clear the warning at write start or on an older acknowledgement.
- **THEN** that case rejects the mutant for the changed observable outcome

Acceptance command from the reviewed repository root.

```sh
node scripts/verify-web-v3.mjs --requirement SWB3-047
```
