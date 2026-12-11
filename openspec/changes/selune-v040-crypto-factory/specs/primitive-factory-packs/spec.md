# Primitive family packs and promotion

## ADDED Requirements

### Requirement: CFP-005 Primitive manifest and workspaces

When registering a primitive, the factory SHALL declare its nominal types, release profiles, qualified targets, workspace classes, trust boundaries and consumed hash or extendable-output profiles in its versioned primitive manifest.

#### Scenario: Acceptance

- **GIVEN** a primitive manifest with nominal types, release profiles, qualified targets, workspace classes and applicable dependency records
- **WHEN** the schema validator checks the complete declaration
- **THEN** all required fields are present and each declared SHA-512, SHA-3 or SHAKE dependency binds a profile, vectors and artifact digest where consumed

#### Scenario: Negative control

- **GIVEN** a registered pack omits a manifest field or leaves a consumed dependency unbound
- **WHEN** validation runs
- **THEN** the manifest is rejected

#### Scenario: Scaffold generation

- **GIVEN** a schema-valid family profile
- **WHEN** the planned init-primitive scaffold runs
- **THEN** generated paths and manifest fields match the declared inventory

### Requirement: CFP-006 Primitive qualification stages

Before activating a primitive profile, the release gate SHALL require recorded results for all applicable factory stages and a recorded rationale for every stage the applicability manifest marks inapplicable.

#### Scenario: Acceptance

- **GIVEN** an exact-shipment manifest with an eight-stage inventory
- **WHEN** the release gate verifies evidence, controls, scope and digest bindings
- **THEN** each applicable stage passes and every inapplicable stage records its profile rationale

#### Scenario: Negative control

- **GIVEN** a missing primary receipt, stale pin, omitted control or unsupported downgrade
- **WHEN** the gate reads the inventory
- **THEN** it leaves the profile disabled

The release gate uses the versioned applicability manifest approved by the primitive and release owners. It refuses unreviewed exclusions.

### Requirement: CFP-007 Ed25519 family pack

When qualifying an Ed25519 profile, the factory SHALL preserve the registered verification profile's acceptance set across its supported single and batch paths.

#### Scenario: Acceptance

- **GIVEN** three distinct registrations for strict RFC 8032, ZIP-215 and a Cardano consensus profile defined by pinned Cardano-owned vectors
- **WHEN** the factory checks scalar encoding, point decoding, small-order policy and every advertised single and batch path
- **THEN** each profile matches its own reference acceptance set and reports unsupported operations by profile

#### Scenario: Negative control

- **GIVEN** a torsion-component fixture where the proposed batch equation differs from the profile single-result conjunction
- **WHEN** the factory compares purported batch and exact profile results
- **THEN** the profile disables that batch route or supplies checked semantic equivalence and exact differential results across the declared scope

### Requirement: CFP-008 BLS12-381 family pack

When qualifying a BLS12-381 profile, the factory SHALL verify the result and input policy of each registered field, group, hash-to-curve, pairing and MSM operation.

#### Scenario: Acceptance

- **GIVEN** a consuming operation manifest registering G1 and G2 serialization and subgroup checks, group arithmetic, hash-to-curve, Miller loop, final exponentiation, pairing check and MSM separately
- **WHEN** the factory checks every declared operation against the pinned vectors and CL-REQ-041–042 handoff
- **THEN** each operation has its own result and profile identity, with no implied Plutus activation

#### Scenario: Negative control

- **GIVEN** a tested operation is omitted or its encoding, subgroup or infinity policy differs from the declared reference
- **WHEN** the release checks the family receipts
- **THEN** the release refuses the affected profile

### Requirement: CFP-009 ML-DSA family pack

When registering an ML-DSA pack, the factory SHALL record an inactive profile with its conformance, workspace and seeded-control acceptance policy until the activation gate admits that profile.

#### Scenario: Acceptance

- **GIVEN** a FIPS 204 parameter set with separate hedged or deterministic and pure or pre-hash profiles
- **WHEN** the release exercises the declared normative corpus, bounds and negative controls at the registered 16-worker load
- **THEN** the workspace class fits the parameter set within the host lock budget and the profile remains disabled until qualification

#### Scenario: Negative control

- **GIVEN** a mislabeled mode, an out-of-policy sampling result or an undersized guarded workspace
- **WHEN** the pack tests its conformance and control policies
- **THEN** the affected profile stays disabled and reports the failed gate

Activation criteria. When qualifying an ML-DSA profile, the factory must require parameter-specific conformance and a documented leakage policy for NTT arithmetic, sampling and rejection.

### Requirement: CFP-010 ML-KEM family pack

When registering an ML-KEM pack, the factory SHALL record an inactive profile with its conformance, workspace and seeded-control acceptance policy until the activation gate admits that profile.

#### Scenario: Acceptance

- **GIVEN** a FIPS 203 parameter set and its key and ciphertext input rules
- **WHEN** the release exercises the declared normative corpus, bounds and negative controls at the registered 16-worker load
- **THEN** the workspace class fits the parameter set within the host lock budget and the profile remains disabled until qualification

#### Scenario: Negative control

- **GIVEN** an invalid FIPS 203 key or ciphertext input, a synthetic secret-dependent division or variable-time reduction, or an undersized workspace
- **WHEN** the pack tests its conformance and control policies
- **THEN** the affected profile stays disabled and reports the failed gate

Activation criteria. When qualifying an ML-KEM profile, the factory must require parameter-specific conformance, bounded coefficient arithmetic and constant-time implicit rejection on the shipped decapsulation path.

### Requirement: CFP-021 Factory activation export

When exporting a primitive profile to an activation manifest, the factory SHALL bind its profile version, artifact hashes and qualification receipts to one release candidate.

#### Scenario: Acceptance

- **GIVEN** one qualified profile, exact artifact and receipt identities on one candidate
- **WHEN** the factory exports its handoff record
- **THEN** the activation record binds operation ID, profile, per-target artifact hashes, capabilities, applicability, and exact receipt digests

#### Scenario: Negative control

- **GIVEN** an unqualified profile, stale receipt pin or different candidate artifact
- **WHEN** the factory attempts export
- **THEN** the factory refuses to export that activation entry
