# Silverfire profiles at the Cardano boundary

The factory package supplies the operation, ABI and artifact qualification record. This capability binds those outputs to the pinned ledger and Plutus profiles. Check the same artifact receipts again at M6. Resolve operation IDs in the exact CFP-021 activation record.

## ADDED Requirements

### Requirement CL-REQ-040: CIP-49 Schnorr profile

When verifying CIP-49 Schnorr signatures, Silverfire shall enforce BIP-340 x-only key and signature rules with the pinned Plutus error semantics.

#### Scenario: Qualified case

- **GIVEN** pinned Plutus vectors including valid, mismatched and malformed Schnorr inputs and the existing ECDSA corpus
- **WHEN** the Silverfire adapter invokes the selected builtin
- **THEN** BIP-340 and typed error behavior match the pinned profile, and CIP-49 ECDSA remains stable

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an invalid x-only key or wrong signature length is treated as an ordinary mismatch
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

Factory dependency. Use the shared Silverfire operation and artifact qualification record for CL-REQ-040–049. Collect Cardano profile and integration receipts under these IDs.

### Requirement CL-REQ-041: BLS12-381 groups and hashing

When performing BLS12-381 operations, Silverfire shall implement the required G1 and G2 codecs, subgroup checks, group arithmetic and hash-to-curve.

#### Scenario: Qualified case

- **GIVEN** pinned G1/G2 codecs, subgroup policy, domain tags and group vectors
- **WHEN** the implementation executes the named operations
- **THEN** encodings, subgroup decisions, group outputs and hash-to-curve match the reference, with scoped arithmetic evidence

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a noncanonical or off-subgroup input is accepted contrary to the selected operation
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-042: BLS12-381 pairings and MSM

When computing BLS12-381 pairings or multi-scalar multiplication (MSM), Silverfire shall match the reference Miller loop, final exponentiation, pairing checks and MSM results.

#### Scenario: Qualified case

- **GIVEN** pinned pairing and MSM fixtures and an era activation inventory
- **WHEN** the implementation runs the named arithmetic and Plutus dispatch
- **THEN** Miller loop, final exponentiation, pairing check and MSM outcomes match, and builtin exposure follows the pin

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a pairing component or a pre-activation Plutus MSM route changes the result
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-043: Ledger hash profiles

When hashing ledger data or evaluating hash builtins, Silverfire shall return the reference BLAKE2b-224, BLAKE2b-256 and Keccak-256 digests.

#### Scenario: Qualified case

- **GIVEN** known-answer and boundary-size messages for the three ledger digest profiles
- **WHEN** the adapter hashes each message
- **THEN** both BLAKE2b lengths and Keccak-256 output bytes match the reference

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** truncated BLAKE2b-256 is substituted for BLAKE2b-224 or SHA3-256 for Keccak-256
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-044: Praos VRF profile

When proving or verifying Praos VRF outputs, Silverfire shall implement the Cardano `ECVRF-ED25519-SHA512-Elligator2` construction version, proof encoding and exact proof length fixed at M1 from the pinned Cardano base implementation and vectors.

#### Scenario: Qualified case

- **GIVEN** the M1 profile record derived from the pinned Cardano base implementation and vectors naming the ECVRF construction version, standard or batch-compatible selection, proof encoding and exact byte length
- **WHEN** the adapter verifies or generates under the declared test custody
- **THEN** construction version, proof encoding, exact proof length, verification and derived output agree with the reference and the scoped implementation proof applies

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an unpinned proof length, wrong construction version, mismatched domain, malformed proof or unsupported profile is accepted
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-045: Sum6 and Sum7 KES

When using Sum6 or Sum7 KES keys, Silverfire shall enforce the pinned period bounds and forward-secure key evolution.

#### Scenario: Qualified case

- **GIVEN** both pinned profiles, every boundary period and test vault state
- **WHEN** the keys evolve, sign, verify and retire
- **THEN** period acceptance and signatures match the profile and retired secret state is erased

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an exhausted or wrong-profile period signs or a retired key remains usable
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-046: Artifact-scoped CAG gates

The Silverfire release gate shall require evidence for all applicable gates `CAG-01..CAG-36` on the exact shipped artifacts.

#### Scenario: Qualified case

- **GIVEN** a candidate manifest and the applicability matrix for CAG-01 through CAG-36
- **WHEN** the release gate evaluates the evidence
- **THEN** each applicable gate has an admissible receipt bound to exact candidate artifacts and each exclusion has a rationale

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** one mandatory receipt is absent or belongs to another artifact
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

#### Scenario: Stale artifact blocks CAG claim

- **GIVEN** a complete CAG applicability map and a receipt bound to a different binary
- **WHEN** the release gate checks the artifact manifest
- **THEN** the gate blocks the dependent claim and records the stale receipt

### Requirement CL-REQ-047: Guarded native custody

Where a native cryptographic call handles secrets, Silverfire shall use a guarded custody arena whose pages no child process inherits and verified zeroization, qualified per advertised target or returning a typed unsupported result.

#### Scenario: Acceptance

- **GIVEN** a Linux native candidate, its guarded custody activation manifest and separate bounded safety and binary erasure receipts
- **WHEN** Cardano checks the Linux target and exercises inheritance and wipe controls on the actual execution path
- **THEN** the Linux target admits guarded custody and native-test observes the declared `MADV_DONTFORK` non-inheritance and verified zeroization outcomes

#### Scenario: Non-Linux target qualification or typed unsupported

- **GIVEN** an advertised non-Linux native target and its actual custody execution path
- **WHEN** Cardano evaluates custody eligibility for that target
- **THEN** the target either supplies equivalent process-inheritance prevention and verified wipe evidence for its actual execution path or returns a typed unsupported result

#### Scenario: Negative control

- **GIVEN** a failed guard setup, omitted wipe control, mismatched binary-erasure receipt or administrative backend substitution without actual-path evidence
- **WHEN** the integration gate compares the observed result and handoff digests
- **THEN** no qualification credit is granted, the unsafe custody route is unavailable and the dependent claim is blocked

### Requirement CL-REQ-048: Shipped constant-time scope

Where a shipped cryptographic path requires constant time, Silverfire shall provide implementation proofs, timing receipts and disassembly showing zero variable-time division.

#### Scenario: Acceptance

- **GIVEN** the candidate profile inventory and exact upstream qualification receipts for LLVM IR, linked binary and timing and disassembly
- **WHEN** the integration gate resolves every required operation and target to its artifact set
- **THEN** receipt bindings are complete. The owner checks llvm_ct_smt and binsec_rel separately, and the disassembly scope reports zero variable-time division

#### Scenario: Negative control

- **GIVEN** a stale artifact, missing lane, missed sensitive timing control or inconclusive admitted result
- **WHEN** the integration gate verifies the handoff
- **THEN** the dependent Cardano claim is blocked

### Requirement CL-REQ-049: Five-language operation parity

Where Silverfire exports a supported operation, its C11, C++20, Rust, TypeScript and Haskell interfaces shall preserve the same profile semantics.

#### Scenario: Qualified case

- **GIVEN** the C11, C++20, Rust, TypeScript and Haskell capability matrix and common fixtures
- **WHEN** each supported operation is invoked through every advertised binding
- **THEN** bytes, status, ownership and cancellation match the common versioned contract

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an unsupported profile falls through to an alternate implementation or a status is remapped
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit
