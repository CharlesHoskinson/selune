# Custody, multicore and browser polish

## ADDED Requirements

### Requirement: V032-H-027 Authenticated compaction recovery

When reopening after journal compaction leaves a superseded WAL, custody SHALL validate its authenticated relation to the replacement, accept a valid history crossing the 31-record boundary and reject any other history.

Evidence ceiling L0. C06-F1. libs/crypto_custody/journal.mbt:2676; libs/crypto_custody/file_sink_native.mbt:681,803.

#### Scenario: Acceptance

- **GIVEN** authenticated fixtures at 31, 32 and multiple compaction windows
- **WHEN** restart reads the latest and superseded WALs
- **THEN** a complete valid history reconstructs the same committed state across the >31 WAL compaction boundary

#### Scenario: Negative control

- **GIVEN** a fixture whose superseded WAL fails authentication or lineage validation
- **WHEN** custody opens the replacement and superseded history
- **THEN** custody fences the history and publishes no successful recovery or output

### Requirement: V032-H-028 Bounded custody hot path

While reserving or settling a native custody attempt, custody SHALL track rollback state with bounded per-attempt work and avoid unmanaged copies of authentication keys.

Evidence ceiling L0. C06-F2. libs/crypto_custody/journal.mbt:2118,2469; libs/crypto_ecdsa/sign.mbt:3745,3797.

#### Scenario: Acceptance

- **GIVEN** a long journal and a verified runtime allocation and operation inventory
- **WHEN** reserve, settle, fail and recover transactions execute
- **THEN** the hot path uses a bounded undo record and indexed lookup while preserving state and nonce semantics

#### Scenario: Negative control

- **GIVEN** the transaction cannot determine whether a durable operation committed
- **WHEN** the same acceptance check evaluates the control
- **THEN** an unresolved I/O fault fences the route and leaves no unauthenticated rollback path

### Requirement: V032-H-029 Provider WAL and directory identity

When the filesystem provider changes durable key state, it SHALL use the qualified WAL path and keep file operations bound to the locked directory identity.

Evidence ceiling L0. C06-F3/F5. libs/crypto_custody/provider.mbt:481; libs/crypto_custody/custody_fs_stub.c:345,378,884.

#### Scenario: Acceptance

- **GIVEN** a filesystem KeyProvider, stable lock and journal with provider mutations
- **WHEN** the provider persists changes and restarts after each relevant fault boundary
- **THEN** appends, compaction, locking and restart preserve named custody invariants

#### Scenario: Negative control

- **GIVEN** the lock-pinned directory no longer matches the operation target
- **WHEN** the same acceptance check evaluates the control
- **THEN** an ambiguous commit or directory-identity change returns the declared error or durable fence

### Requirement: V032-H-030 Storage-specific custody measurements

When reporting durable custody latency, the release SHALL record storage medium, filesystem and mount mode and compare only equivalent flush and anchor semantics.

Evidence ceiling L0. C06-F4. examples/oracles/ecdsa/bench/mbt/native_runner/main.mbt:182. Dual-slot anchors, io_uring and group commit are design follow-ups.

#### Scenario: Acceptance

- **GIVEN** separate RAM-backed and qualified physical storage benchmark runs
- **WHEN** the runner measures reserve-through-release custody requests
- **THEN** each receipt states system, storage, fixture shape, flush policy and observed distribution

#### Scenario: Negative control

- **GIVEN** one benchmark result omits the storage identity or uses weaker flush policy
- **WHEN** the same acceptance check evaluates the control
- **THEN** unidentified storage or weaker durability blocks the comparison

### Requirement: V032-H-031 JasminSf016 custody crash replay

When qualifying native durable signing, the release SHALL bind modeled one-use reservation, terminal flush and crash-fence checks to implementation fault-replay receipts for the exact candidate.

Evidence ceiling L0. C06-F6. openspec/changes/selune-jasmin-silverfire/obligations.mars:290; spec/CustodyWalAnchor.qnt.

#### Scenario: Acceptance

- **GIVEN** the pinned custody model and both native curve configurations
- **WHEN** model and implementation exercises cover reserve, sign, check, terminal flush, restart and compaction
- **THEN** the implementation receipt binds exact sources and artifacts and records the matched outcomes with test bounds

#### Scenario: Negative control

- **GIVEN** candidate replay omits one crash boundary even though the model passes
- **WHEN** the same acceptance check evaluates the control
- **THEN** a model-only receipt, untested persistence boundary or incorrect restart result leaves the existing implementation obligation open

Closure target. openspec/changes/selune-jasmin-silverfire/obligations.mars / JasminSf016. The owning change records closure after scoped evidence qualifies.

### Requirement: V032-H-032 MT-001 worker lifetime and isolation

When a native worker pool starts, the runtime SHALL verify parent identity at bootstrap, use an owned endpoint for lifetime supervision and confirm worker exit on teardown.

Evidence ceiling L0. M-01. libs/silverfire_mt/csrc/sfmt_pool.c:76,84; openspec/changes/selune-v030/verification/multicore/obligations.mars:190. Update original requirement and binding by approved change.

#### Scenario: Acceptance

- **GIVEN** a public-only worker and a qualified owned liveness endpoint
- **WHEN** the parent exits or closes the pool during a lifecycle test
- **THEN** the worker observes EOF and exits. The supervising harness accounts for every child and descriptor

#### Scenario: Negative control

- **GIVEN** an inherited endpoint, failed identity check or unconfirmed child exit
- **WHEN** startup or teardown validates the lifecycle result
- **THEN** the pool rejects startup or reports teardown failure and keeps resources fenced

Closure target. openspec/changes/selune-v030/verification/multicore/obligations.mars / Mt001PosixSpawnProcessIsolationImpl. The owning change records closure after scoped evidence qualifies.

### Requirement: V032-H-033 Multicore bounded and release-link checks

When qualifying the native verification pool, the release SHALL check bounded pool and Schnorr batch properties, exclude test-only command execution from the release TCB and attest the declared public table scope.

Evidence ceiling L2. M-02 through M-05. libs/silverfire_mt/csrc/sfmt_pool.c:426; libs/silverfire_mt/ops.mbt:35; libs/crypto_jasmin/csrc/sf_schnorr_batch_pub.c. Pool lifecycle runtime checks remain empirical.

#### Scenario: Acceptance

- **GIVEN** the qualified worker and parent link artifacts, exact and opt-in batch routes, and the declared public table inventory
- **WHEN** the release runs its bounded and lifecycle suites and verifies its link and handshake receipts
- **THEN** the result records exact/probabilistic and manifest scopes and distinguishes public-table identity from a limited vector digest

#### Scenario: Negative control

- **GIVEN** a candidate link lists a test-only command helper or mismatched table identity
- **WHEN** the same acceptance check evaluates the control
- **THEN** wrong artifact, test-only export, table digest drift or unmodeled pool property blocks the affected claim

### Requirement: V032-H-034 Multicore scheduling qualification

When changing multicore scheduling or IPC depth, the release SHALL preserve exact operation results and worker isolation while measuring scheduling changes under matched workload shapes.

Evidence ceiling L0. M-06 and depth-one IPC follow-up. libs/silverfire_mt/mt_native.mbt:1559; openspec/changes/selune-ecdsa/receipts/silverfire-mt-muninn-scaling.json.

#### Scenario: Acceptance

- **GIVEN** pinned grouped and distinct fixtures with explicit opcode and worker counts
- **WHEN** same-host release variants complete at supported counts and injected failures
- **THEN** receipts distinguish exact and opt-in probabilistic results and report observed latency and throughput

#### Scenario: Negative control

- **GIVEN** the scheduling candidate changes an exact result or cannot account for task completion
- **WHEN** the same acceptance check evaluates the control
- **THEN** an exact-result mismatch, lost outcome or teardown fault blocks the change

### Requirement: V032-H-035 Pinned browser worker closure

When a signing or P-256 enrollment worker starts under the hardened profile, the controller SHALL require its complete content-addressed dependency closure and refuse an unpinned worker URL.

Evidence ceiling L0. W-02 through W-04. bindings/wasm-signer/src/worker_controller.mjs:31,153,329,353; bindings/wasm-signer/src/signing_worker.mjs:26; bindings/wasm-signer/server/signer_server.mjs:24.

#### Scenario: Acceptance

- **GIVEN** signing and enrollment modules with their declared worker asset manifest
- **WHEN** a browser creates a qualified worker and reads its closure
- **THEN** all executable dependencies resolve to pinned assets and worker identifiers follow the documented randomness policy

#### Scenario: Negative control

- **GIVEN** one enrollment import falls outside its pinned closure
- **WHEN** the same acceptance check evaluates the control
- **THEN** a missing import, failed pin or fallback URL refuses to start a qualified attempt

Trace. Include p256_enrollment_worker.mjs and its imports in the digest-pinned worker closure.

### Requirement: V032-H-036 Browser envelope and wipe scope

When unwrapping a persistent secp256k1 key, the hardened signer SHALL confine plaintext key material to the qualified Wasm memory boundary and finish authenticated unwrap before any signing use.

Evidence ceiling L0. W-01 and status/warm-up follow-ups. bindings/wasm-signer/src/signing_core.mjs:296; bindings/wasm-signer/src/types.mjs:209; bindings/wasm-signer/src/ecdsa_worker_verifier.mjs:31. Host behavior remains outside the module scope.

#### Scenario: Acceptance

- **GIVEN** the admitted envelope policy, pinned linear-memory Wasm and browser service boundary
- **WHEN** the worker authenticates and unwraps an envelope and completes or aborts a request
- **THEN** the scoped inventory identifies memory ranges, the output gate and observed wipe result

#### Scenario: Negative control

- **GIVEN** authentication or the required wipe check reports failure
- **WHEN** the same acceptance check evaluates the control
- **THEN** failed authentication, incorrect status routing or wipe verification withholds output and applies the declared fence

WasmSign030/047/048/049 remain permanent. This row has no closure or narrowing effect on those host boundaries.

### Requirement: V032-H-037 WasmSign051 scoped timing validation

When admitting a browser timing record, the release SHALL bind the measurement to the exact Wasm and worker digests, browser profile, workload, sampling policy and detected control.

Evidence ceiling L0. openspec/changes/selune-wasm-signing/obligations.mars:983; bindings/wasm-signer/test/scoped_timing.mjs. Timing is empirical.

#### Scenario: Acceptance

- **GIVEN** the declared browser and hardware matrix with a pinned Wasm module and worker
- **WHEN** the scoped harness measures target and positive leakage control under the recorded policy
- **THEN** the empirical receipt reports exact identities, raw and cropped counts, threshold and both outcomes

#### Scenario: Negative control

- **GIVEN** the profiling control is missed or the receipt names the wrong worker digest
- **WHEN** the same acceptance check evaluates the control
- **THEN** a missed control, unstable run or missing identity leaves the existing empirical obligation open

Closure target. openspec/changes/selune-wasm-signing/obligations.mars / WasmSign051ScopedBrowserTiming. The owning change records closure after scoped evidence qualifies.

### Requirement: V032-H-038 Reachability and physical authentication scope

When qualifying a hardened browser profile, the release SHALL verify scoped Wasm instruction reachability, demonstrate the selected deployment can exercise required physical authentication controls and synchronize receipt-derived metadata.

Evidence ceiling L0. Audit 08 sections 4.2–4.3. bindings/wasm-signer/scripts/sync_wasm.mjs:7; openspec/changes/selune-wasm-signing/design.md:93. Physical and browser observations remain L0.

#### Scenario: Acceptance

- **GIVEN** the declared Wasm entry-point graph, exact build and supported physical WebAuthn PRF route
- **WHEN** the release runs instruction reachability and live enrollment, reopen and posture checks
- **THEN** only qualified profiles are admitted and profile receipts separate physical, simulated and unsupported paths

#### Scenario: Negative control

- **GIVEN** the deployment receipt omits a required physical PRF exercise or a needed Wasm graph edge
- **WHEN** the same acceptance check evaluates the control
- **THEN** unknown reachability, an unqualified PRF route or stale profile metadata blocks the corresponding release claim

WasmSign030/047/048/049 remain permanent. This row has no closure or narrowing effect on those host boundaries.

