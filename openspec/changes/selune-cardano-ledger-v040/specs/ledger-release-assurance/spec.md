# Proof and release assurance

At M1, bind requirements and assign gates. At M6, revalidate the candidate's receipts, fresh pins, controls, Warden and review outcome. Bounds, assumptions and result classes stay attached to their own evidence.

## ADDED Requirements

### Requirement CL-REQ-060: Stable EARS identity binding

The MARS 1.0 requirements ledger shall bind every EARS statement to a stable requirement UID and its canonical statement digest.

#### Scenario: Qualified case

- **GIVEN** the exact requirements register and covering MARS rows
- **WHEN** the checker resolves all named UIDs and digests
- **THEN** fresh coverage includes each source sentence exactly once with its expected UID and digest

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a statement changes without a matching canonical digest and covers update
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-061: Executable source pins

Where an obligation depends on executable code, its MARS row shall bind the shipped implementation through a fresh `code_pin`.

#### Scenario: Qualified case

- **GIVEN** a future candidate and each executable-dependent obligation
- **WHEN** the fresh audit resolves the declared symbol and source and receipt artifacts
- **THEN** the checked pins and build artifacts match the shipped implementation identity

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** the symbol, source bytes or built artifact changed after the pin was collected
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-062: Non-vacuity and premise controls

Where a proof depends on a critical premise, its MARS obligation shall require a non-vacuity witness and a decisive `drop` negative control.

#### Scenario: Qualified case

- **GIVEN** a theorem with a critical premise and planned fidelity-approved statement
- **WHEN** the kernel checks a reachable witness and the per-premise drop control
- **THEN** the witness satisfies all premises and removing the named premise decisively invalidates the scoped claim

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an impossible premise or a surviving drop control is submitted
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-063: Assigned implementation lanes

The implementation verification gate shall require the pinned proof lanes `lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline` and `saw` for their assigned obligations.

#### Scenario: Qualified case

- **GIVEN** a candidate with a pinned assignment for all six required implementation lanes
- **WHEN** the release gate evaluates the lane map
- **THEN** each assigned obligation has an admissible result and exact artifact and tool identities

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an assigned lane is missing or a timeout is presented as proof
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-064: Theorems, mutants and direct proofs

The formal verification gate shall require Lean 4 theorem checks, Quint invariant and mutant checks, and direct proofs of the shipped MoonBit kernels.

#### Scenario: Qualified case

- **GIVEN** pinned Lean statements, Quint invariants and mutant controls and direct MoonBit contracts
- **WHEN** the formal gate runs each independently
- **THEN** the Lean kernel checks the exact theorems, named mutants fail their intended invariant and both direct proof preludes pass

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a theorem has an unapproved axiom, an unreviewed compiler-trust dependency is credited at kernel level, a mutant survives or a mirror replaces the required shipped contract
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-065: Live proof receipt admission

When admitting an implementation proof receipt, the release gate shall verify its live artifacts and tool provenance through `./bin/selune formal`.

#### Scenario: Qualified case

- **GIVEN** a proof receipt, release manifest and live candidate artifacts
- **WHEN** the gate verifies the receipt with the manifest
- **THEN** the matching artifact, tool provenance, assumption and bound records are admitted

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** the manifest is absent or its digest, tool or artifact mismatches
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

#### Scenario: Permanent boundary control

- **GIVEN** the pinned CFP-022 and V032-H-046 baseline inventory and a candidate that narrows or promotes a protected boundary
- **WHEN** the live release verification gate compares the resolved products and receipt scope with the baseline
- **THEN** it refuses the candidate before the receipt can qualify Cardano. Native implementation claims remain at or below L2

### Requirement CL-REQ-066: Read-only Warden tick schedule

When a ledger engineering session starts, the engineering workflow shall initialize Selûne Warden and schedule read-only audit ticks every five minutes.

#### Scenario: Qualified case

- **GIVEN** a ledger engineering session and an initialized Warden session log
- **WHEN** two scheduled five-minute ticks execute
- **THEN** the read-only ticks report structured findings and HIGH or CRITICAL results reach the coordinator

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a required tick is absent or the read-only job writes candidate files
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-067: Bounded T3 candidate review

When a production release candidate enters review, the release gate shall apply three-family Tier `T3` bounded audit to the pinned candidate.

#### Scenario: Qualified case

- **GIVEN** a frozen candidate tree and T3 review policy
- **WHEN** the release gate evaluates the terminal review record
- **THEN** it verifies independent discovery and reserved arbitration, the three-round cap, and no open hard blocks

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** an unresolved deterministic hard block or changed tree is presented as accepted
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

A review family is an independent reviewer group with one declared lineage in the T3 policy. The audit assigns each participant to one family. No family may include an author of the reviewed artifact.

