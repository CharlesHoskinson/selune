# Scope of v1.0.0

## ADDED Requirements

### Requirement: Q14-01 Freeze Gate Reads Minimum Requirement Set

The freeze gate shall read the minimum requirement set from one file whose sha256 digest the run-open Receipt records.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A single minimum requirement set file on disk whose sha256 digest is recorded in the run-open Receipt
- **WHEN** The freeze gate starts release verification
- **THEN** The freeze gate loads the full list of public requirement identifiers from that single file and verifies its sha256 against the run-open Receipt

#### Scenario: Negative control

- **GIVEN** A run-open Receipt that omits the minimum requirement set sha256 or points to a missing file
- **WHEN** The freeze gate starts release verification
- **THEN** The freeze gate fails before accepting any freeze plan

### Requirement: Q14-02 Freeze Gate Rejects Unapproved Set Digest

The freeze gate shall reject any minimum requirement set whose sha256 digest differs from the council-approved digest.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A minimum requirement set file edited without a new council decision so its sha256 differs from the council-approved digest
- **WHEN** The freeze gate validates the minimum requirement set
- **THEN** The freeze gate rejects the file and refuses the freeze

#### Scenario: Negative control

- **GIVEN** A minimum requirement set file whose sha256 matches the council-approved digest recorded at run open
- **WHEN** The freeze gate validates the minimum requirement set
- **THEN** The digest check returns result passed

### Requirement: Q14-03 Freeze Gate Rejects Plan Omitting Id

The freeze gate shall reject any plan that omits an identifier from the minimum requirement set.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release plan missing one public requirement identifier from the council-approved minimum requirement set
- **WHEN** The freeze gate checks plan completeness
- **THEN** The freeze gate rejects the plan and reports the missing requirement identifier

#### Scenario: Negative control

- **GIVEN** A release plan that includes every identifier in the minimum requirement set plus two additional project requirement identifiers
- **WHEN** The freeze gate checks plan completeness
- **THEN** The freeze gate accepts the superset plan

### Requirement: Q14-04 Freeze Gate Fails On Missing Passed Receipt

While any identifier in the minimum requirement set has no check Receipt with result passed on the current tree, the freeze gate shall fail.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A current release tree where one identifier in the minimum requirement set has only a stale Receipt from an older tree or result failed
- **WHEN** The freeze gate evaluates check Receipts
- **THEN** The freeze gate returns result failed and names the unverified requirement identifier

#### Scenario: Negative control

- **GIVEN** A current release tree where every identifier in the minimum requirement set has a fresh check Receipt with result passed
- **WHEN** The freeze gate evaluates check Receipts
- **THEN** The minimum requirement set Receipt check returns result passed

### Requirement: Q14-05 Release Gate Refuses Credit For Disabled Path

The release gate shall not award discharge credit to any disabled path.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A build configuration where a verification or native path is disabled by flag or stub
- **WHEN** The release gate tallies discharged release obligations
- **THEN** The release gate awards zero credit to the disabled path and leaves its obligations unsatisfied

#### Scenario: Negative control

- **GIVEN** An enabled verification path producing verified Receipts on the current tree
- **WHEN** The release gate tallies discharged release obligations
- **THEN** The release gate credits the verified Receipts normally

### Requirement: Q14-06 Clean Install Build Of Pack And Example

The release build system shall build the crypto pack and the non-crypto example from a clean install.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A clean environment with the pinned toolchain and no pre-populated local build artifacts
- **WHEN** The release build system runs the v1.0.0 build
- **THEN** Both the crypto pack in Selune and the non-crypto example compile cleanly with result passed

#### Scenario: Negative control

- **GIVEN** A release package that depends on an uncommitted local cache artifact absent from a clean install
- **WHEN** The release build system runs from a clean install
- **THEN** The clean-install build returns result failed and blocks release

### Requirement: Q14-07 Crypto Pack Runs All Six Stages

The crypto pack release lane shall execute all six pipeline stages.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The v1.0.0 crypto pack in Selune with its release targets and toolchain lock
- **WHEN** The crypto pack release lane runs
- **THEN** Stages 1, 2, 3, 4a, 4b, 5, and 6 each complete and produce chained gate Receipts

#### Scenario: Negative control

- **GIVEN** A crypto pack release run that skips stage 4b or stage 6
- **WHEN** The release gate audits the crypto pack gate Receipts
- **THEN** The release gate rejects the incomplete stage chain

### Requirement: Q14-08 Non-Crypto Example Runs Stages 1 To 4

The non-crypto example lane shall execute stages 1 through 4 on a MoonBit target with zero crypto imports.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The v1.0.0 non-crypto MoonBit target whose manifest and source files import no crypto package
- **WHEN** The non-crypto example lane runs stages 1, 2, 3, 4a, and 4b
- **THEN** Stages 1 through 4 complete with chained gate Receipts and zero crypto imports

#### Scenario: Negative control

- **GIVEN** A non-crypto example target whose package manifest adds an import of a crypto module
- **WHEN** The non-crypto example lane validates target imports
- **THEN** The validation rejects the target for violating the zero-crypto-import rule

### Requirement: Q14-09 Non-Crypto Example Runs Stages 5 And 6

The non-crypto example lane shall execute stages 5 and 6 on one authored straight-line x86-64 .jazz kernel of at most 200 lines.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** The non-crypto example with one authored straight-line x86-64 .jazz kernel containing 200 lines or fewer and a fixed stage 6 benchmark budget
- **WHEN** The non-crypto example lane runs stages 5 and 6
- **THEN** Stage 5 lowers and verifies the x86-64 kernel and stage 6 completes its budgeted rewrite search with chained gate Receipts

#### Scenario: Negative control

- **GIVEN** A non-crypto example kernel exceeding 200 lines of .jazz source or omitting stage 5 or stage 6
- **WHEN** The release gate checks the non-crypto example scope
- **THEN** The release gate rejects the kernel for breaching the 200-line scope bound or missing stage Receipts

### Requirement: Q14-10 Non-Crypto Stage 5 EasyCrypt Spec

The non-crypto stage 5 kernel package shall provide an EasyCrypt functional specification.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** The authored x86-64 .jazz kernel of the non-crypto example in stage 5
- **WHEN** The stage 5 verifier inspects the kernel package and discharges its foreign contract
- **THEN** An EasyCrypt functional specification exists for the kernel and discharges the foreign contract with result proved

#### Scenario: Negative control

- **GIVEN** A non-crypto stage 5 kernel package that ships only .jazz code with no EasyCrypt functional specification
- **WHEN** The stage 5 gate inspects the kernel package
- **THEN** The stage 5 gate fails and blocks issuance of the stage 5 gate Receipt

### Requirement: Q14-11 Core Dependency Closure Rejects Crypto Edges

The release gate shall run a dependency-closure check finding zero core edges to any crypto or cardano package.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The dependency graph of all shipped core modules in v1.0.0
- **WHEN** The release gate runs the transitive dependency-closure check
- **THEN** Zero edges connect any core module to any crypto or cardano package and the check returns result passed

#### Scenario: Negative control

- **GIVEN** A core module that introduces a direct or transitive dependency on a crypto or cardano package
- **WHEN** The release gate runs the transitive dependency-closure check
- **THEN** The release gate reports the forbidden dependency edge and returns result failed

### Requirement: Q14-12 Frozen Build Of Every Shipped Package

The release build system shall compile each shipped package with --frozen on the pinned MoonBit toolchain.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The list of shipped v1.0.0 MoonBit packages and the pinned MoonBit toolchain from the lockfile
- **WHEN** The release build system builds each package
- **THEN** Every shipped package compiles with --frozen and emits a build Receipt recording the pinned toolchain digest

#### Scenario: Negative control

- **GIVEN** A release build command that omits --frozen and mutates package lock state during compilation
- **WHEN** The release gate audits the build Receipts
- **THEN** The release gate rejects the build Receipt for missing --frozen enforcement

### Requirement: Q14-13 Release Gate Rejects Failed Frozen Build

When a shipped package fails its --frozen build, the release gate shall reject that package.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A shipped package whose --frozen build on the pinned MoonBit toolchain returns result failed
- **WHEN** The release gate evaluates package build Receipts
- **THEN** The release gate rejects the package and fails the release

#### Scenario: Negative control

- **GIVEN** A shipped package whose --frozen build succeeds with result passed on the pinned MoonBit toolchain
- **WHEN** The release gate evaluates package build Receipts
- **THEN** The release gate accepts the package build Receipt

### Requirement: Q14-14 Freeze Gate Requires Silverfire Mt Frozen Receipt

The freeze gate shall require a --frozen build Receipt with result passed on the pinned MoonBit toolchain for silverfire_mt.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A current tree carrying a --frozen build Receipt with result passed on the pinned MoonBit toolchain for silverfire_mt
- **WHEN** The freeze gate checks package build prerequisites
- **THEN** The silverfire_mt frozen-build prerequisite returns result passed

#### Scenario: Negative control

- **GIVEN** A current tree lacking a --frozen build Receipt for silverfire_mt or carrying result unknown or failed
- **WHEN** The freeze gate checks package build prerequisites
- **THEN** The freeze gate fails and blocks freeze

### Requirement: Q14-15 Freeze Gate Requires Silverfire Mt Web Frozen Receipt

The freeze gate shall require a --frozen build Receipt with result passed on the pinned MoonBit toolchain for silverfire_mt_web.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A current tree carrying a --frozen build Receipt with result passed on the pinned MoonBit toolchain for silverfire_mt_web
- **WHEN** The freeze gate checks package build prerequisites
- **THEN** The silverfire_mt_web frozen-build prerequisite returns result passed

#### Scenario: Negative control

- **GIVEN** A current tree lacking a --frozen build Receipt for silverfire_mt_web or carrying result unknown or failed
- **WHEN** The freeze gate checks package build prerequisites
- **THEN** The freeze gate fails and blocks freeze

### Requirement: Q14-16 Manual Generator Builds From Code And Receipts

The manual generator shall build the release manual from resolved source anchors and verified Receipts.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A current repository tree with source anchors and verified stage and check Receipts
- **WHEN** The manual generator runs
- **THEN** The generated manual binds every code fact to a source anchor and every count, verdict, and level to a verified Receipt

#### Scenario: Negative control

- **GIVEN** A manual build invocation supplied with hand-typed counts detached from any Receipt input
- **WHEN** The manual generator validates its inputs
- **THEN** The generator rejects the unbacked manual inputs

### Requirement: Q14-17 Release Gate Rejects Unresolved Manual Anchor

The release gate shall reject any manual code-fact statement whose source anchor fails to resolve.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A generated manual containing a code-fact statement pointing to a deleted file or missing symbol anchor
- **WHEN** The release gate audits manual anchors
- **THEN** The release gate rejects the manual and reports the broken source anchor

#### Scenario: Negative control

- **GIVEN** A generated manual where every code-fact statement points to an existing source anchor on the current tree
- **WHEN** The release gate audits manual anchors
- **THEN** The anchor resolution check returns result passed

### Requirement: Q14-18 Release Gate Rejects Unverified Manual Metric

The release gate shall reject any manual count, verdict, or level statement that has no verified Receipt.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A generated manual containing a requirement count, verdict, or evidence level supported only by a source anchor or plain prose without a verified Receipt
- **WHEN** The release gate audits manual metrics
- **THEN** The release gate rejects the manual and reports the unverified metric statement

#### Scenario: Negative control

- **GIVEN** A generated manual where every count, verdict, and level references a verified Receipt on the current tree
- **WHEN** The release gate audits manual metrics
- **THEN** The metric verification check returns result passed

### Requirement: Q14-19 Ledger Imports Versioned TrustCatalog By Digest

The obligation ledger validator shall require each ledger to import a versioned TrustCatalog by name and digest.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An obligation ledger declaring an import of a versioned TrustCatalog with both catalog name and sha256 digest
- **WHEN** The obligation ledger validator checks the ledger header
- **THEN** The validator resolves the catalog by name and digest and returns result passed

#### Scenario: Negative control

- **GIVEN** An obligation ledger referencing a TrustCatalog by name without a pinned digest or omitting the import
- **WHEN** The obligation ledger validator checks the ledger header
- **THEN** The validator rejects the ledger

### Requirement: Q14-20 Checker Rejects Inline TrustCatalog Copy

The obligation checker shall reject any inline copy of TrustCatalog rows in a ledger.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An obligation ledger that pastes TrustCatalog rows inline instead of importing the versioned TrustCatalog
- **WHEN** The obligation checker validates the ledger
- **THEN** The obligation checker rejects the ledger and reports the inline TrustCatalog violation

#### Scenario: Negative control

- **GIVEN** An obligation ledger containing only project obligations and an external versioned TrustCatalog import
- **WHEN** The obligation checker validates the ledger
- **THEN** The inline TrustCatalog check returns result passed

### Requirement: Q14-21 Checker Computes Coverage Per Row Case

The obligation checker shall compute discharge coverage per case of each obligation row.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An obligation row defining three named cases where proofs cover two cases and leave the third case open
- **WHEN** The obligation checker computes coverage for the row
- **THEN** The checker reports per-case coverage showing two cases covered and the third case uncovered, and marks the row incomplete

#### Scenario: Negative control

- **GIVEN** An obligation row with three named cases where all three cases have verified covering proofs
- **WHEN** The obligation checker computes coverage for the row
- **THEN** The checker reports full 3-of-3 per-case coverage

### Requirement: Q14-22 Covering Proof Credits Named Cases Only

The obligation checker shall credit a covering proof only for the row cases that the proof explicitly names.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An obligation row with cases A and B and a covering proof that explicitly names only case A
- **WHEN** The obligation checker assigns coverage credit
- **THEN** The checker credits case A and leaves case B uncovered

#### Scenario: Negative control

- **GIVEN** An obligation row with cases A and B and a covering proof naming only case A where a defective checker tries to credit the whole row
- **WHEN** The per-case coverage audit runs
- **THEN** The audit fails because unnamed case B received unauthorized credit

### Requirement: Q14-23 Generator Writes Change-Root Ledger Path

The ledger generator shall write each change ledger at openspec/changes/<change>/obligations.mars.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An OpenSpec change named sample-change with drafted obligation rows
- **WHEN** The ledger generator emits the change ledger
- **THEN** The generator writes the file at openspec/changes/sample-change/obligations.mars and writes no file under openspec/specs

#### Scenario: Negative control

- **GIVEN** A generator configuration that attempts to emit obligations.delta.mars or a ledger under openspec/specs
- **WHEN** The ledger generator validates its output path
- **THEN** The generator rejects the non-canonical output path

### Requirement: Q14-24 Spec Gate Rejects Legacy Ledger Layouts

The spec gate shall reject any ledger under openspec/specs and any obligations.delta.mars file.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A workspace containing either openspec/specs/sample/obligations.mars or an obligations.delta.mars file
- **WHEN** The spec gate checks ledger layout
- **THEN** The spec gate rejects the workspace and identifies the forbidden ledger path

#### Scenario: Negative control

- **GIVEN** A workspace placing every change ledger solely at openspec/changes/<change>/obligations.mars
- **WHEN** The spec gate checks ledger layout
- **THEN** The layout check returns result passed

### Requirement: Q14-25 Spec Gate Fixture Accepts Change-Root Ledger

When the spec-gate fixture validates a change-root ledger at openspec/changes/<change>/obligations.mars, the spec gate shall accept that ledger.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The spec-gate fixture workspace containing a valid ledger at openspec/changes/demo/obligations.mars
- **WHEN** The spec-gate fixture runs the spec gate
- **THEN** The spec gate accepts the change-root ledger with result passed

#### Scenario: Negative control

- **GIVEN** The same fixture workspace after adding a stray obligations.delta.mars beside the change-root ledger
- **WHEN** The spec-gate fixture runs the spec gate
- **THEN** The spec gate rejects the workspace with result failed

### Requirement: Q14-26 Spec Gate Fixture Rejects Specs-Dir Ledger

When the spec-gate fixture validates a ledger under openspec/specs, the spec gate shall reject that ledger.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The spec-gate fixture workspace placing a ledger at openspec/specs/demo/obligations.mars
- **WHEN** The spec-gate fixture runs the spec gate
- **THEN** The spec gate rejects the ledger with result failed

#### Scenario: Negative control

- **GIVEN** A defective spec gate that permits ledgers inside openspec/specs
- **WHEN** The spec-gate fixture runs on openspec/specs/demo/obligations.mars
- **THEN** The fixture fails because the forbidden layout was not rejected

### Requirement: Q14-27 Interop Spec States Change-Root Layout

The interoperability specification shall state openspec/changes/<change>/obligations.mars as the canonical change-root ledger layout.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The published interoperability specification document in the v1.0.0 repository
- **WHEN** The spec conformance check inspects the ledger layout section
- **THEN** The document specifies openspec/changes/<change>/obligations.mars as the canonical layout and removes capability-directory delta ledgers

#### Scenario: Negative control

- **GIVEN** An outdated interoperability specification that prescribes openspec/specs/<cap>/obligations.mars with obligations.delta.mars
- **WHEN** The spec conformance check inspects the ledger layout section
- **THEN** The conformance check returns result failed

### Requirement: Q14-28 Moon Prove Runner Reports Bool Lowering Error

When moon prove hits a Bool-lowering type error, the moon-prove runner shall report result tool-error.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A MoonBit proof goal that triggers the Bool-lowering type error on the pinned moon prove binary
- **WHEN** The moon-prove runner executes the proof goal
- **THEN** The runner records result tool-error in the Receipt and never emits proved or passed

#### Scenario: Negative control

- **GIVEN** A runner wrapper that maps a Bool-lowering type error or empty prover exit to passed or proved
- **WHEN** The containment audit runs on the Bool-lowering error output
- **THEN** The audit fails because the defect produced an illegal positive result word

### Requirement: Q14-29 Bool Lowering Containment Fixture

The moon-prove containment fixture shall verify result tool-error on the pinned moon prove Bool-lowering defect.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The pinned moon prove toolchain and the Bool-lowering containment fixture source
- **WHEN** The test harness runs the containment fixture
- **THEN** The fixture triggers the Bool-lowering defect, observes result tool-error from the runner, and confirms neither proved nor passed appears

#### Scenario: Negative control

- **GIVEN** A fixture run where the runner reports proved, passed, or silently skips the Bool-lowering goal
- **WHEN** The test harness evaluates the containment fixture
- **THEN** The containment fixture fails

### Requirement: Q14-30 Toolchain Lock Pins Prelude By Digest

The toolchain lock shall pin the moon prove machine-integer prelude file by sha256 digest.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The v1.0.0 toolchain lockfile and the moon prove machine-integer prelude file on disk
- **WHEN** The toolchain lock validator verifies the prelude pin
- **THEN** The prelude file sha256 matches the pinned sha256 digest in the toolchain lockfile

#### Scenario: Negative control

- **GIVEN** A modified moon prove machine-integer prelude file whose sha256 differs from the toolchain lockfile entry
- **WHEN** The toolchain lock validator verifies the prelude pin
- **THEN** The validator rejects the prelude mismatch and blocks moon prove execution
