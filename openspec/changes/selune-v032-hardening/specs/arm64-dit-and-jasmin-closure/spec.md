# ARM64 DIT and Jasmin closure

## ADDED Requirements

### Requirement: V032-H-022 ARM64 DIT ownership

When qualifying the ARM64 accelerated signing route, Silverfire SHALL enter one verified DIT scope at the outer signing frame, hold it for the full declared secret region and restore the caller's prior DIT state on every exit.

Evidence ceiling L2. F-J03. libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c:144,172,222,253. A4 hardware timing remains permanent.

#### Scenario: Acceptance

- **GIVEN** an eligible HWCAP_DIT host with the qualified entry and exit map
- **WHEN** successful and unsuccessful signing calls run
- **THEN** one outer guard reads back bit 24 before secret work, holds it across the declared region and restores the prior state

#### Scenario: Negative control

- **GIVEN** a qualified test build introduces a nested DIT guard or omits readback or restoration
- **WHEN** the linked instruction and lifecycle checks run
- **THEN** the checks block the accelerated route

### Requirement: V032-H-023 Generated manifest and build flags

When regenerating the native manifest, the release SHALL pin all transitive build inputs, confirm the shipped link closure and run the declared ARM64 and x86-64 safety checks with complete scoped flags.

Evidence ceiling L0. F-J01/F02/F04/F05/F06/F07. libs/crypto_jasmin/gen/JASMIN-MANIFEST.json:362,454; libs/crypto_jasmin/Makefile:200,293; openspec/changes/selune-jasmin-silverfire/specs/jasmin-silverfire/spec.md:37.

#### Scenario: Acceptance

- **GIVEN** the live Makefile, all generated assembly, C sources, target link maps and safety options
- **WHEN** the canonical checks regenerate their receipts and metadata
- **THEN** hashes, P-256 point checks and separated CBMC populations match the corresponding measured artifacts

#### Scenario: Negative control

- **GIVEN** the manifest omits a safety flag or contains a stale build-input digest
- **WHEN** the same acceptance check evaluates the control
- **THEN** a changed included file, missing safety flag, omitted export or undocumented target scope blocks the gate

#### Scenario: Transitive input drift

- **GIVEN** the native manifest pins JASMIN-MANIFEST.json input provenance including the Makefile entry at baseline line 362
- **WHEN** a qualification test supplies a different transitive build input
- **THEN** the manifest check fails before qualification. Link closure and architecture-specific safety flags are verified separately

### Requirement: V032-H-024 JasminSf002 cross-host reproducibility

When both qualification hosts rebuild from identical pinned inputs, the build SHALL produce byte-identical output for every declared Jasmin assembly target.

Evidence ceiling L0. REC-P1-01. openspec/changes/selune-jasmin-silverfire/obligations.mars:61; libs/crypto_jasmin/gen/JASMIN-MANIFEST.json:276,394.

#### Scenario: Acceptance

- **GIVEN** identically pinned inputs and the frozen nine-target manifest including the public P-256 target
- **WHEN** ARM64 and x86-64 independently rebuild the targets
- **THEN** all nine raw assembly digests match. At least 10,000 P-256 differential cases pass and the matched x86-64 median is checked against 29.09 µs in ecdsa-benchmarks-huginn.json

#### Scenario: Negative control

- **GIVEN** an omitted target, a host exception or a normalized-only match
- **WHEN** the release verifies the raw complete manifest
- **THEN** JasminSf002 stays open and the existing scoped exception remains recorded

Closure target. openspec/changes/selune-jasmin-silverfire/obligations.mars / JasminSf002. The owning change records closure after scoped evidence qualifies.

### Requirement: V032-H-025 JasminSf018 linked relational checks

When admitting a native release candidate under the scoped relational gate, the release SHALL require passing control-flow, address and erasure results bound to the shipped linked artifacts and reject unsupported, timeout and unknown outcomes.

Evidence ceiling L2. REC-P1-02 and C04-R04. openspec/changes/selune-jasmin-silverfire/obligations.mars:325. Static scans and empirical timing retain their independent scopes.

#### Scenario: Acceptance

- **GIVEN** the two architecture ELFs, exact linked maps, analyzer input classes and covered exits
- **WHEN** the qualified relational lane checks the declared properties and records its assumptions and bounds
- **THEN** the receipt binds both input classes and all covered exits to exact binaries and code pins

#### Scenario: Negative control

- **GIVEN** one analyzer path is unmodeled or is bound to a different ELF
- **WHEN** the same acceptance check evaluates the control
- **THEN** a stale ELF, unresolved call, unsupported instruction, missing exit or failed negative control leaves the existing obligation open

#### Scenario: Linked receipt completeness

- **GIVEN** both declared input classes and exact linked release ELF digests
- **WHEN** the gate verifies relational results and named controls
- **THEN** every covered target and exit has a passing scope receipt. Unsupported instructions, timeout, unknown, missing paths and stale receipts fail admission

Closure target. openspec/changes/selune-jasmin-silverfire/obligations.mars / JasminSf018. The owning change records closure after scoped evidence qualifies.

### Requirement: V032-H-026 ARM64 performance attribution

When reporting a latency change from DIT scope consolidation, the benchmark SHALL isolate the scope change under matching build, dispatch and workload conditions.

Evidence ceiling L0. F-J03 and C03-R1. examples/oracles/ecdsa/bench/run_bench.mjs; matched blinding belongs to v0.4.0.

#### Scenario: Acceptance

- **GIVEN** paired same-host candidates and pinned guard and signing workloads
- **WHEN** the runner measures both variants and records the actual dispatch and barrier inventory
- **THEN** the report publishes observed distributions and scope results without assigning unmeasured costs

#### Scenario: Negative control

- **GIVEN** the paired measurements cannot establish matching dispatch or both guard results
- **WHEN** the same acceptance check evaluates the control
- **THEN** unknown dispatch or a guard regression rejects attribution and candidate admission
