## ADDED Requirements

### Requirement: SWB-012 Atomic double-buffered storage port with rollback

When a `StoragePort` commit stages into a unique per-write buffer key with an `expected_rev` compare-and-swap check and fails due to quota exhaustion, security denial, index write error, read corruption, revision conflict, or revision exhaustion, Selûne Web SHALL keep the previously committed buffer and revision readable without data loss.

#### Scenario: Fault injection across quota, security, race, corruption, and revision exhaustion preserves prior commit
- **GIVEN** a `StoragePort` holding a committed payload at revision `1`.
- **WHEN** commits with `expected_rev = 1` fail with `QuotaExceeded`, `SecurityDenied`, index write failure, `RaceConflict` (stale `expected_rev`), or revision exhaustion (`active_rev == 1_000_000`), or a read encounters `ReadCorrupt`.
- **THEN** every failed write returns `committed = false` with its typed fault, `ReadCorrupt` never reports write success, and reading the record preserves the intact revision `1` payload.

### Requirement: SWB-013 Deterministic time, animation frame, and file ports

When a test replaces browser clock, animation frame, media query, or file ports with deterministic mock implementations, Selûne Web SHALL advance frames and resolve reads identically across `native`, `js`, and `wasm-gc`.

#### Scenario: Deterministic frame ordering, cancellation, media query changes, and file failures
- **GIVEN** components subscribed to `Clock`, `AnimationFrames` (with two callbacks registered at the same timestamp and one cancelled before firing), `MediaQuery`, and `FilePort` mounted on deterministic mocks.
- **WHEN** the test advances three 16 ms frames, toggles a media query match, and reads one valid file plus one missing/denied file across `native`, `js`, and `wasm-gc`.
- **THEN** all three targets deliver bit-equal timestamps in deterministic FIFO order, omit cancelled callbacks, emit identical media-query transitions, return identical typed file errors (`NotFound`, `PermissionDenied`), and produce identical model hashes.

### Requirement: SWB-014 Muted and autoplay-safe audio port

While browser audio is muted or before any `AudioContext` gesture unlock, Selûne Web SHALL still dispatch structured audio cue events to caption subscribers without starting Web Audio playback.

#### Scenario: Directional caption delivery and gesture-unlock failure safety
- **GIVEN** `AudioPort` initialized in muted state with a live caption subscriber attached and no user audio gesture, plus a rejected `AudioContext.resume()` unlock attempt.
- **WHEN** the application emits a directional warning cue (`id`, `caption`, `direction = Left`) and later attempts an unlock that rejects.
- **THEN** the caption subscriber receives the exact structured payload including `id`, `caption`, and `direction` while `AudioContext` remains unstarted, and the failed unlock returns a typed error without throwing or disrupting subsequent caption delivery.

### Requirement: SWB-019 Concurrent cross-tab storage publication

When two browser tabs concurrently commit different payloads to the same `StoragePort` record from the same `expected_rev`, Selûne Web SHALL isolate writers via unique per-write staging keys under a shared Web Lock or transactional backend so at most one commit succeeds, readers always observe a complete committed revision and payload pair, and terminating either writer before index publication preserves the prior committed record.

#### Scenario: Two-tab racing commits and mid-stage writer crash
- **GIVEN** two cooperating browser tabs (or two concurrent writer sessions) both reading committed revision `1` (`payload_1`) of the same record key.
- **WHEN** Tab A and Tab B concurrently stage different payloads (`payload_A` and `payload_B`) under unique per-write buffer keys with `expected_rev = 1` inside a shared Web Lock (or transactional IndexedDB store), and separately when a writer crashes after staging but before index publication.
- **THEN** at most one racing commit advances the index to revision `2` while the loser fails with `RaceConflict` without altering the winner's bytes, any concurrent reader observes a complete `(rev, payload)` pair, and a mid-stage crash leaves revision `1` intact.

#### Scenario: Unavailable cross-tab synchronization fails closed before mutation
- **GIVEN** an environment where neither Web Locks (`navigator.locks`) nor a transactional storage backend is available for multi-writer publication.
- **WHEN** an application attempts a cross-tab `StoragePort` commit.
- **THEN** `StoragePort` returns a typed `UnsupportedConcurrency` error before staging or mutating any storage key.

### Requirement: SWB-020 Storage capability and single-read integrity

When `StoragePort` reads a record or probes multi-writer publication capability, Selûne Web SHALL execute a single tagged storage read distinguishing absent, empty string, security denial, quota exhaustion, unsupported concurrency, and read corruption, validate payload checksums, and fall back to the intact backup slot while reporting the corruption fault.

#### Scenario: Single tagged read distinguishes empty string, absence, and security denial
- **GIVEN** a storage backend containing key `"empty"` stored as `""`, absent key `"missing"`, and a storage area raising `SecurityError`.
- **WHEN** `StoragePort` performs a single tagged read on each case.
- **THEN** `"empty"` returns `Found("")`, `"missing"` returns `Absent` (with zero TOCTOU second read), and the denied backend returns `Err(SecurityDenied)`.

#### Scenario: Checksum failure falls back to backup slot and reports corruption
- **GIVEN** a `StoragePort` whose active slot at revision `2` has corrupted bytes failing checksum verification while its previous committed backup slot at revision `1` remains valid.
- **WHEN** a reader loads the record.
- **THEN** `StoragePort` detects the checksum mismatch, returns the intact revision `1` backup payload alongside an explicit `ReadCorrupt` diagnostic, and does not silently treat corruption as an absent record or successful write.
