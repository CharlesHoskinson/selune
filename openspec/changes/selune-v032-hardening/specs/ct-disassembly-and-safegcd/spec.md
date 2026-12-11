# CT disassembly and SafeGCD

## ADDED Requirements

### Requirement: V032-H-001 Exact disassembly symbol identity

When scanning a linked release binary, the CT scanner SHALL resolve every required Fe9 small-multiplication export to its own audited symbol and apply that symbol's declared instruction policy.

Evidence ceiling L2. Audit 01 items 1 and 5. libs/silverfire_ct/objdump_audit.mbt:179,207,606.

#### Scenario: Acceptance

- **GIVEN** the linked Fe9 symbol inventory and the exact-build disassembly
- **WHEN** the scanner evaluates the general, bounded and CT small-multiplication symbols
- **THEN** the policy-selected bounded and CT symbols appear independently with instruction counts and the general symbol follows its declared policy

#### Scenario: Negative control

- **GIVEN** the emitted symbol map resolves two required functions to the same unapproved span
- **WHEN** the same acceptance check evaluates the control
- **THEN** an ambiguous, suppressed or missing symbol forces rejection

Trace. Resolve fe9__secp__mul__small by complete symbol name. Reject prefix shadowing of any required bounded or CT export.

### Requirement: V032-H-002 SafeGCD30 compiled coverage

When qualifying native SafeGCD30, Silverfire SHALL inspect the compiled update, normalization and inversion routines against per-symbol branch and division policies.

Evidence ceiling L2. Audit 01 items 2–3. libs/crypto_field/safegcd30.mbt:295,408,536,629.

#### Scenario: Acceptance

- **GIVEN** both supported native linked binaries and each symbol's declared public-loop policy
- **WHEN** the scanner resolves the four SafeGCD30 functions, including inlined bodies where applicable
- **THEN** the receipt maps every function to compiled ranges and reports the predicate and result for each range

#### Scenario: Negative control

- **GIVEN** one SafeGCD30 function is omitted from the compiled range manifest
- **WHEN** the same acceptance check evaluates the control
- **THEN** an absent, unbound or disallowed compiled path blocks admission

### Requirement: V032-H-003 SafeGCD30 mathematical bounds

When claiming a SafeGCD30 mathematical result, the assurance ledger SHALL bind its limb bounds and convergence claims to separate kernel-checked propositions with explicit domain and schedule assumptions.

Evidence ceiling L3. Audit 01 item 3. Current implementation replay and timing evidence remains L0. Distinguish any mathematical convergence bound from the executed round schedule.

#### Scenario: Acceptance

- **GIVEN** the exact supported moduli, input domain and executed divstep schedule
- **WHEN** the proof kernel checks the named propositions, their witnesses and premise-drop controls
- **THEN** limb bounds and convergence appear as exact model statements scoped to their proved domains

#### Scenario: Negative control

- **GIVEN** the theorem omits a domain hypothesis or substitutes a shorter schedule
- **WHEN** the same acceptance check evaluates the control
- **THEN** a reduced schedule or an omitted required premise prevents credit for the original claim

### Requirement: V032-H-004 Mandatory symbol families

When admitting an ECDSA or shipped-signer CT receipt, the gate SHALL enforce the selected profile's required symbol families on the measured binary.

Evidence ceiling L2. Audit 01 item 5. libs/silverfire_ct/receipt.mbt:242,365.

#### Scenario: Acceptance

- **GIVEN** the release target, its receipt profile and the full linked report
- **WHEN** the release gate admits the report
- **THEN** the report contains a checked result for every required family and target policy

#### Scenario: Negative control

- **GIVEN** the linked report omits one required family while other entries pass
- **WHEN** the same acceptance check evaluates the control
- **THEN** removing a required family makes admission fail even if all reported symbols pass

### Requirement: V032-H-005 Retry schedule wiring

When native or portable RFC 6979 signing starts an attempt, the signer SHALL enforce the shared retry bounds and fixed-window candidate selection for the declared curve.

Evidence ceiling L0. Audit 01 item 5 and C03-R4. libs/crypto_field/secret_rfc6979.mbt:274; libs/crypto_ffi/csrc/mbcrypto.c:5249.

#### Scenario: Acceptance

- **GIVEN** the supported curve profiles, endpoint retry indices and a pinned candidate with a rejected first draw
- **WHEN** the matching software paths execute the attempt
- **THEN** both paths apply the shared retry contract and preserve deterministic signing results

#### Scenario: Negative control

- **GIVEN** a retry index above the supported maximum reaches the signing admission fixture
- **WHEN** the same acceptance check evaluates the control
- **THEN** an out-of-range index or mutated short circuit fails the applicable gate

### Requirement: V032-H-006 Receipt artifact I/O

When the CT runner creates a subprocess or receipt, it SHALL prevent unintended descriptor inheritance and publish the receipt by exclusive temporary creation and atomic replacement.

Evidence ceiling L0. Audit 01 item 7. libs/silverfire_ct/native_runner/ct_timer.c:565,658.

#### Scenario: Acceptance

- **GIVEN** a runner under its declared filesystem and process policy
- **WHEN** a measured subprocess starts and the report is finalized
- **THEN** only deliberately inherited descriptors remain eligible and the final receipt becomes visible after successful publication

#### Scenario: Negative control

- **GIVEN** the controlled publication fixture reports an existing temporary name or failed write
- **WHEN** the same acceptance check evaluates the control
- **THEN** a colliding temporary name or failed write prevents publication and surfaces an error

### Requirement: V032-H-007 Field evidence and utility contracts

When publishing field assurance metadata, Silverfire SHALL derive proof and scan counts from the pinned receipts and identify the actual inversion, SHA-256 and wipe routes for each target.

Evidence ceiling L0. Audit 01 items 6–7. openspec/changes/selune-ecdsa/obligations.mars:513,1030,1273,1478; libs/crypto_codec/moon.pkg:14,32.

#### Scenario: Acceptance

- **GIVEN** the adapter manifests and proof, oracle and CT receipts
- **WHEN** the release renders the field evidence catalog
- **THEN** the rendered claims identify actual scopes and label managed wipes as best-effort

#### Scenario: Negative control

- **GIVEN** the release metadata carries a superseded scan count or mismatched inversion label
- **WHEN** the same acceptance check evaluates the control
- **THEN** a stale count, historical Fermat label for SafeGCD30, or unqualified portable-only hash claim fails the catalog check

### Requirement: V032-H-008 Codec utility contracts

When decoding a supported textual or SEC 1 input, the codec SHALL apply the entry point's documented case policy and reuse validated immutable curve parameters.

Evidence ceiling L0. Audit 01 item 7. libs/crypto_codec/sec1_pubkey.mbt:105; libs/crypto_codec/utf8_strict.mbt:250; libs/crypto_core/u256.mbt:459.

#### Scenario: Acceptance

- **GIVEN** all documented case variants for each textual decoder and boundary-point vectors
- **WHEN** the codec decodes inputs and repeats SEC 1 classification
- **THEN** each entry point preserves its documented result and parameter initialization is independent of the request count

#### Scenario: Negative control

- **GIVEN** a malformed point or disallowed case variant enters the corresponding decoder
- **WHEN** the same acceptance check evaluates the control
- **THEN** wrong-case inputs covered by the restrictive profile or invalid points return their documented statuses
