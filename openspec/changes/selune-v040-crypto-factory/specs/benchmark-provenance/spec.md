# Matched-blinding benchmark provenance

## ADDED Requirements

### Requirement CFP-001: Matched benchmark modes

When comparing signing performance, the benchmark runner SHALL pair rows only where the recorded blinding posture, nonce derivation and measurement boundary of both engines match in the registered mode.

#### Scenario: Acceptance

- **GIVEN** one pinned corpus and matching observed posture, nonce derivation and timed interval for both engines
- **WHEN** the runner executes each registered attainable comparison mode
- **THEN** each comparable pair records its checksum, warmup, sample count, median and p95

#### Scenario: Negative control

- **GIVEN** an engine has no attainable posture or uses a different timed interval or nonce derivation
- **WHEN** the runner prepares a matched table
- **THEN** the runner omits that pair from the mode and reports the reason

### Requirement CFP-002: Reference dispatch and library identity

When publishing an OpenSSL comparison, the receipt generator SHALL bind the observed provider modules, active backend and SHA-256 of every mapped cryptographic library image, or of the executable when statically linked, to the compared process.

#### Scenario: Acceptance

- **GIVEN** a pinned measured process with provider modules and all mapped library identities or the statically linked executable
- **WHEN** the runner captures capabilities, dispatch and digests
- **THEN** the receipt names the exact images, provider and observed backend or marks an unobservable dispatch without qualifying it

#### Scenario: Negative control

- **GIVEN** a target with a known distinct backend under a supported capability mask, or a changed image digest
- **WHEN** the observer checks the controlled configuration and binds the exact run
- **THEN** the dispatch control detects the backend change and a mismatched digest blocks a qualified comparison

### Requirement CFP-003: Blinded native custody qualification

Where a native signing profile enables blinding, the signer SHALL keep its secret state within the qualified guarded workspace and withhold the signature on entropy or wipe failure.

#### Scenario: Acceptance

- **GIVEN** an opt-in blinded native profile with declared workspace limits
- **WHEN** the signer obtains entropy and processes the pinned test cases
- **THEN** the result matches its reference and the expanded workspace passes bounds and wipe checks

#### Scenario: Negative control

- **GIVEN** a failed entropy request or wipe readback
- **WHEN** the signer attempts completion
- **THEN** it withholds output and fences the affected state

#### Scenario: Wipe failure after computation

- **GIVEN** a blinded candidate signature and a test-only failed workspace wipe readback
- **WHEN** the native wrapper settles the attempt
- **THEN** the wrapper withholds the signature and returns a typed status

### Requirement CFP-004: Blinded timing matrix

When enabling a candidate blinded profile or publishing hardened signing measurements, the release gate SHALL require an artifact-bound timing receipt for each registered architecture and load condition of that profile.

#### Scenario: Acceptance

- **GIVEN** the isolated candidate profile on ARM64 and x86-64 at idle and 16-worker load, with an approved sampling manifest
- **WHEN** the release evaluates the four receipts
- **THEN** each required workload has max abs(t) below 4.5 and at least the manifest minimum of 10,000 retained samples, and a sensitive control is detected inside the blinded path at the same count

#### Scenario: Negative control

- **GIVEN** a receipt is missing, stale, undersampled or its sensitive control survives
- **WHEN** the release evaluates activation or publication
- **THEN** the gate rejects activation and withholds the hardened claim

### Requirement CFP-020: Production benchmark switch isolation

The production signing artifact SHALL exclude every benchmark-only posture switch.

#### Scenario: Acceptance

- **GIVEN** an exact production linked artifact and a digest-pinned benchmark-only switch inventory
- **WHEN** the release checks linked symbols and configuration reachability
- **THEN** production signing contains no route to a benchmark-only posture switch

#### Scenario: Negative control

- **GIVEN** a test artifact links a benchmark-only posture switch or can select its configuration
- **WHEN** the release checks the linked-symbol and configuration receipt
- **THEN** the release rejects the artifact
