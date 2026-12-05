# Browser envelope and timing admission

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement SFC-008: In-Wasm DEK derivation

Where a browser profile supplies qualified raw WebAuthn PRF output, the signer SHALL derive the envelope DEK inside Wasm.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The selected route keeps the derived DEK in Wasm and reports the JavaScript raw PRF bridge as key-equivalent transit.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A wrong credential or a claim that the route removes key-equivalent JavaScript transit is rejected.

### Requirement SFC-009: Envelope route disclosure

When admitting a browser cleanup receipt, the verifier SHALL require route-specific disclosure of PRF, derived DEK, and scalar transit.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** A route-specific truth table reports raw PRF, derived DEK and scalar transit with the permanent erasure boundary.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A receipt hides raw PRF transit or attempts to narrow or close WasmSign048. The verifier rejects it.

### Requirement SFC-010: Authenticated envelope version floor

If an envelope version is below the authenticated WAL minimum, then the signer SHALL reject it before decryption.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The authenticated floor takes precedence even when migration consent is present.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A v1 replay after a committed upgrade produces zero decrypt calls.

### Requirement SFC-011: Exact Chromium build and scope admission

When admitting a scoped browser timing receipt, the release gate SHALL match its runtime and execution scope to the approved Chromium manifest.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The observed executable, build and isolated Dedicated Worker scope match independently approved pins.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A changed executable with the same version, page-thread run or permanent boundary upgrade claim leaves the run unmeasured.

### Requirement SFC-027: Explicit legacy migration consent

If a v1 envelope lacks explicit migration consent, then the signer SHALL reject it before decryption.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** An explicit migration request binds vault, key and epoch. Ordinary signing cannot enter the v1 opener.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** Missing consent, an old epoch or use of the default route produces zero legacy decrypt calls.

### Requirement SFC-028: Crash-atomic WAL migration model

While a migration commits across WAL A/B slots, the recovery model SHALL admit only the envelope authorized by the committed generation.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Finite crash-interleaving checks cover stage, publish, delete and repeated recovery. Postcommit states cannot admit v1.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A mutant publishes before staging or revives v1 after commit. The checker detects the invariant violation.

### Requirement SFC-029: Synchronous DEK bridge wiping

When WebCrypto returns a wrapped-envelope DEK, the unwrap function SHALL copy and zero-verify the JavaScript bridge before yielding.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The unwrap function owns the synchronous copy and finally block. It returns only route metadata after successful cleanup.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** An inserted await, a returned DEK buffer or an injected copy failure exercises the wipe-before-return gate.

### Requirement SFC-030: Calibrated browser leak control

When admitting a browser timing run, the release gate SHALL require detection of a preregistered minimal-leak control under the measured configuration.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The same harness, timer, runtime, sample counts and crop detect the registered minimum effect.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A gross control passes while the minimum control survives. The run remains unmeasured.

### Requirement SFC-037: Browser WAL legacy retirement

When recovery observes a committed upgrade, the browser signer SHALL retire legacy envelope references from both authenticated WAL slots.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Crash replay proves idempotent logical retirement. A valid committed v2 is usable and a corrupt or missing committed pair fences the vault.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** Crash after publish and before deletion, then replay the old envelope. The v1 opener remains unreachable.
