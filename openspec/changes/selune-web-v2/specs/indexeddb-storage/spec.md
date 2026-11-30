# IndexedDB storage

## ADDED Requirements

### Requirement: SWB2-024 Typed IndexedDB Schema Upgrades

When IndexedDbPort opens a database at a newer supported schema version, Selûne Web SHALL run ordered typed migrations in the versionchange transaction, close superseded connections and surface blocked or cancelled opens without publishing a partial upgrade.

#### Scenario: Migration and rollback

- **GIVEN** fixtures from every supported prior version and a migration fault
- **WHEN** each upgrade runs and the fault is triggered separately
- **THEN** successful migrations commit each declared store and index, and the failed upgrade leaves its prior version and data readable

#### Scenario: Blocked and cancelled open

- **GIVEN** another tab holds an old connection open
- **WHEN** an upgrade reports blocked, the caller cancels, and the other tab eventually closes
- **THEN** the caller receives the blocked state and terminal cancellation, and any late success connection closes without reaching the caller

#### Scenario: Successful versionchange

- **GIVEN** a tab holding a superseded connection that handles versionchange
- **WHEN** a second tab requests an upgrade
- **THEN** the first stops admission and closes its connection, and exactly one success publishes the committed new version

### Requirement: SWB2-025 Atomic Multi Store Transactions

When a typed transaction spans IndexedDB stores, Selûne Web SHALL execute its closed request plan in one transaction with no foreign async waits and publish results only after the transaction completes.

#### Scenario: Dependent requests and commit

- **GIVEN** a plan reads a key from one store and writes records in two stores using the result
- **WHEN** the native request callbacks complete and the transaction commits
- **THEN** dependent requests are queued inside their IndexedDB handlers and pages observe one committed result after complete

#### Scenario: Abort even after request success

- **GIVEN** the first write succeeds and a subsequent request or commit fails
- **WHEN** the IndexedDB transaction aborts
- **THEN** neither store exposes the proposed writes and no success or commit notification is published

#### Scenario: Foreign work boundary

- **GIVEN** a plan that needs a network call, timer, storage estimate, hash or lock acquisition
- **WHEN** the caller constructs the transaction
- **THEN** the operation is outside the closed plan and must finish before opening or after completing the transaction

### Requirement: SWB2-026 Typed Indexed Range Queries

When a caller requests a typed store or index range, Selûne Web SHALL apply its open or closed bounds and cursor direction and return a bounded ordered page with continuation scoped to its index and query.

#### Scenario: Range and continuation

- **GIVEN** rows with duplicate secondary index keys at inclusive and exclusive endpoints
- **WHEN** the client reads two pages in ascending and descending order
- **THEN** each page follows IndexedDB index-key and primary-key order, no row repeats on unchanged data, and a mismatched continuation is rejected

#### Scenario: Empty range

- **GIVEN** an index range that contains no matching keys
- **WHEN** the caller requests its first page with a positive limit
- **THEN** the port returns an empty page and no continuation

### Requirement: SWB2-027 Offline Binary Storage and Quota

When an application stores offline binary data, Selûne Web SHALL support IndexedDB Blob and Uint8Array round trips above five megabytes, expose estimate and persistence outcomes and report quota failure without publishing partial writes.

#### Scenario: Offline reload

- **GIVEN** a secure origin with sufficient quota and committed 8 MiB Blob and 8 MiB Uint8Array fixtures
- **WHEN** the browser reloads offline and reads both values
- **THEN** lengths and checksums match and no network retrieval is needed

#### Scenario: Quota and persistence

- **GIVEN** a denied persistence request and an injected write or commit quota failure
- **WHEN** the application requests persistence, inspects estimate and writes a record
- **THEN** denial and estimate availability have typed outcomes and the failed transaction preserves prior committed data

### Requirement: SWB2-028 Cross Tab Revisions and Locks

When a cross-tab storage change commits, Selûne Web SHALL publish a revision or epoch invalidation after completion, reconcile missed notices from durable state and use Web Locks for operations that require exclusive host-level coordination.

#### Scenario: Missed notifications

- **GIVEN** two tabs with a dropped or duplicated BroadcastChannel notice
- **WHEN** the writer commits and the reader resumes
- **THEN** the reader reconciles the durable revision, sees the commit and ignores duplicate or older notices

#### Scenario: Lock boundary

- **GIVEN** two tabs competing for an exclusive operation or a host without Web Locks
- **WHEN** each tab starts the operation
- **THEN** the lock is acquired before a transaction opens, concurrent holders are excluded, and an unavailable lock yields a typed outcome

#### Scenario: Revision exhaustion

- **GIVEN** a database with a revision at its supported integer limit
- **WHEN** the storage adapter attempts a write
- **THEN** the revision never wraps and the adapter atomically commits an authorized new epoch or fails without publishing changes

### Requirement: SWB2-029 Checksummed Backup and Atomic Restore

When a caller imports an IndexedDB backup, Selûne Web SHALL validate the versioned canonical encoding and SHA-256 checksum before writes and replace the data through one bounded transaction that checks the expected live revision.

#### Scenario: Verified round trip

- **GIVEN** an exported snapshot with multiple stores and binary values
- **WHEN** the caller imports it into a compatible database
- **THEN** every record is restored and one committed revision is published

#### Scenario: Bad or interrupted restore

- **GIVEN** an invalid checksum, unsupported schema, changed live revision or an injected quota or commit fault
- **WHEN** each import runs
- **THEN** the caller receives a typed error and the previous dataset stays readable

### Requirement: SWB2-030 Deterministic IndexedDB Mock

When a test uses MockIndexedDbPort, Selûne Web SHALL reproduce typed transaction, upgrade, quota, range and cross-tab outcomes through fault scripts and deterministic scheduling on native, js and wasm-gc.

#### Scenario: Fault transcripts

- **GIVEN** the same fixtures and schedules for blocked upgrade, abort, quota, range ordering and dropped notices on all three targets
- **WHEN** the scenario runs with no browser storage
- **THEN** the typed state and event traces match, and failure leaves previously committed data intact

#### Scenario: Mock client isolation

- **GIVEN** two clients with an outstanding write and an injected dropped notification
- **WHEN** one reads before commit and both reconcile after commit
- **THEN** the first read returns committed data only and both clients converge on the durable revision
