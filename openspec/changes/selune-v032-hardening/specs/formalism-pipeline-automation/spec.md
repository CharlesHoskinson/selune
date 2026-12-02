# Formalism pipeline automation

## ADDED Requirements

### Requirement V032-H-039: Proof mirror auto-registration

When checking a proof-enabled module, Warden SHALL fail on a missing scope declaration or on a production mirror whose normalized body digest differs.

Evidence ceiling L0. REC-P0-01 and M-05. libs/warden/checks.mbt:4695; libs/cardano_ledger/kernels/moon.pkg.

#### Scenario: Acceptance

- **GIVEN** a parsed proof scope manifest and production mirror pairs
- **WHEN** WD-DRIFT-001 compares their normalized body digests
- **THEN** changing comments or insignificant whitespace keeps the digest stable and matching pairs pass

#### Scenario: Negative control

- **GIVEN** a missing declaration, unresolved mirror or semantic body-token edit
- **WHEN** WD-DRIFT-001 scans the change
- **THEN** the check fails and reports the source and mirror symbols

Normalization uses the parsed function body. Strip comments and source positions. Emit the ordered syntax tokens with length prefixes before hashing. Preserve literals, operators and identifiers. Reject parse failures and ambiguous symbols.

### Requirement V032-H-040: Manifest-driven negative invariants

When qualifying a cryptographic package, Warden SHALL enforce its versioned manifest for secret API exposure, error propagation, workspace residency, retry behavior and bounds-safe public types.

Evidence ceiling L0. REC-P0-02, Audit 01 item 5 and C03-R4. libs/warden/checks.mbt:4496,5235,5884,6272.

#### Scenario: Acceptance

- **GIVEN** a package manifest validated against docs/crypto-assurance/primitive-manifests/schema.json
- **WHEN** Warden checks registered package inventory and each manifest rule
- **THEN** all package paths and configured invariants are exercised

#### Scenario: Negative control

- **GIVEN** separate fixtures omit a primitive declaration, expose a secret, discard an error, move workspace state, bypass a retry rule or expose an unchecked public type
- **WHEN** Warden runs the matching gate for each fixture
- **THEN** the corresponding WD-API-001, WD-ERR-001, WD-ARENA-001, WD-CAG-006 or manifest/type guard rejects each defect

### Requirement V032-H-041: Bounded protocol controls

When a change affects stateful FFI, durable custody or worker ownership, the formal gate SHALL run its pinned safe model and demonstrate a deterministic control counterexample within five transitions with reachable action witnesses.

Evidence ceiling L1. REC-P0-03. spec/CustodyWalAnchor.qnt; spec/VaultSplitFfiProtocol.qnt; models/quint/silverfire_multicore.qnt. Sampling limits remain explicit.

#### Scenario: Acceptance

- **GIVEN** a pinned seed and a changed-path map for CustodyWalAnchor, VaultSplitFfiProtocol and silverfire_multicore with the shared safe/defective template
- **WHEN** the gate runs 2,000 traces of up to 20 transitions for each affected model plus deterministic controls
- **THEN** every declared action witness is reached and every defect control refutes its invariant within five transitions

#### Scenario: Negative control

- **GIVEN** an affected path lacks a model, witness, pinned seed or decisive control within five transitions
- **WHEN** the gate evaluates the model result
- **THEN** the gate rejects release and records the missing, failed or inconclusive check

### Requirement V032-H-042: Unified compiled CT checks

When qualifying a native secret path, the release SHALL apply a manifest-selected policy to GCC assembly, Clang assembly, LLVM IR and the exact linked disassembly with distinct stage results.

Evidence ceiling L2. REC-P0-04. libs/crypto_ffi/csrc/check_ct_asm.sh; libs/crypto_jasmin/csrc/verify_arm64_ct_asm.sh; libs/silverfire_ct/objdump_audit.mbt.

#### Scenario: Acceptance

- **GIVEN** the current manifest with per-symbol zero-branch or public-loop profiles and pinned compiler inputs
- **WHEN** the unified gate inspects the applicable artifacts and records their digests
- **THEN** the receipt maps each required property and symbol to its stage, binary and scope

#### Scenario: Negative control

- **GIVEN** the linked scan omits a required symbol or a compiled fixture violates its declared policy
- **WHEN** the same acceptance check evaluates the control
- **THEN** a forbidden branch, disallowed secret workspace allocation or missing symbol fails the applicable stage and aggregate gate

Trace. selune ct-gate runs all four declared lanes. A missing tool or result fails the gate.

#### Scenario: Missing stage

- **GIVEN** a declared symbol and tool manifest for selune ct-gate
- **WHEN** a qualification fixture omits a tool, skips a declared stage or returns nonzero
- **THEN** the command fails closed and emits no passing gate receipt

### Requirement V032-H-043: Pre-cut benchmark provenance

When cutting a release candidate, the benchmark gate SHALL require clean execution-tree identity, pinned executable inputs and library digests, compiler and linker flags, and explicit dispatch and blinding posture.

Evidence ceiling L0. REC-P0-05. examples/oracles/ecdsa/bench/c_bench.c; examples/oracles/ecdsa/bench/run_bench.mjs. v0.4.0 owns matched blinding experiments.

#### Scenario: Acceptance

- **GIVEN** matched benchmark configuration and the current candidate manifest
- **WHEN** the runner emits canonical scalar, scaling, CT and browser artifact references
- **THEN** each comparable row identifies its exact workload and known provenance plus any unavailable probe

#### Scenario: Negative control

- **GIVEN** the candidate provenance lacks a required artifact or falsely asserts backend identity
- **WHEN** the same acceptance check evaluates the control
- **THEN** a dirty tree, missing required artifact or claimed active backend without observation invalidates the affected publication

Trace. WD-BENCH-001 enforces receipt provenance together with H-044 fanout checks.

WD-BENCH-001 requires declared build, library, flags, hardware and executable identities on every receipt. A missing mandatory probe blocks the cut. A scope-specific optional observation may be unavailable only when predeclared and excluded from any dependent claim.

### Requirement V032-H-044: Receipt-derived values and digests

When publishing release evidence, the release gate SHALL compare tagged metrics and receipt digests in every declared consumer with the canonical artifact-derived lock.

Evidence ceiling L0. REC-P0-05. libs/warden/checks.mbt:3424; libs/silverfire_cat/errors_evidence.mbt; libs/silverfire_cat/presets.mbt.

#### Scenario: Acceptance

- **GIVEN** the canonical receipt lock and its named Markdown, site and ledger consumers
- **WHEN** the check resolves published metrics and digests against the measured artifacts
- **THEN** every value and digest is current and the lower median is visibly identified in each pair

#### Scenario: Negative control

- **GIVEN** a tagged benchmark median or consumed receipt digest differs from the metric lock
- **WHEN** the same acceptance check evaluates the control
- **THEN** a stale value, stale digest, missing consumer or denominator mismatch blocks publication

### Requirement V032-H-045: Release graph and documentation integrity

When assembling a release, Warden SHALL check tracked document links, graph and ontology coverage, source freshness and the Diátaxis rules for published manuals.

Evidence ceiling L0. REC-P0-06. docs/architecture/selune-ontology.json; docs/diataxis-framework/DIATAXIS-RUBRIC.md; docs/silverfire-manual/README.md.

#### Scenario: Acceptance

- **GIVEN** the frozen tree, graph revision, ontology inputs, documented size budgets and verified doc inventory
- **WHEN** release checks resolve paths and headings and verify index and package coverage
- **THEN** every published target is tracked, every in-scope package is represented and the graph is current for the latest structural change

#### Scenario: Negative control

- **GIVEN** the published catalog references an ignored chapter or unresolved fragment
- **WHEN** the same acceptance check evaluates the control
- **THEN** an ignored target, missing package, broken fragment or stale graph blocks the release gate

#### Scenario: Freshness and size limits

- **GIVEN** the release tree, latest structural source commit and generated graph inventory
- **WHEN** the gate checks generated sources and tracked outputs
- **THEN** every referenced package and document resolves, the graph identifies the latest structural input, and total tracked graph output is at most 15 MiB

### Requirement V032-H-046: Evidence ceiling and permanent scope

When a release evidence ledger changes, the release gate SHALL reject changes to the status, scope or owner of a permanent NonUpgradableEvidence row and reject native implementation claims above L2.

Evidence ceiling L0. A1–A5, JasminSf023/024 and WasmSign030/047/048/049. Keep separate aspirational L3 mathematical rows independent.

#### Scenario: Acceptance

- **GIVEN** an approved baseline inventory with exact row, owner, status, scope, admission policy and digest for every permanent boundary
- **WHEN** the release gate compares the resolved candidate ledger with the SHA-256-pinned inventory
- **THEN** every permanent row matches and every native implementation claim is at or below L2

#### Scenario: Negative control

- **GIVEN** a candidate changes or omits a permanent row or raises a native implementation ceiling
- **WHEN** the release gate compares it with the pinned inventory
- **THEN** the gate refuses candidate admission

