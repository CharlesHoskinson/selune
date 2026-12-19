# Jasmin lane and in-Jasmin rewrites

## ADDED Requirements

### Requirement: Q12-01 Carry named foreign contract on MoonBit FFI declaration

The MoonBit FFI declaration shall carry a named foreign contract.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A MoonBit module declares an external FFI function bound to a Jasmin symbol with a named foreign contract reference
- **WHEN** The FFI boundary checker inspects the MoonBit FFI declaration
- **THEN** The FFI boundary checker binds the declaration to its named foreign contract row

#### Scenario: Negative control

- **GIVEN** A MoonBit module declares an external FFI function without a named foreign contract
- **WHEN** The FFI boundary checker inspects the MoonBit FFI declaration
- **THEN** The FFI boundary checker rejects the declaration for missing a named foreign contract

### Requirement: Q12-02 Discharge foreign contract with same-tree EasyCrypt Receipt

The EasyCrypt Receipt on the same tree shall discharge each foreign contract.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Stage 5 produces a passed EasyCrypt Receipt bound to the exact repository tree digest of the foreign contract
- **WHEN** The release linker checks discharge for the foreign contract
- **THEN** The foreign contract transitions to a discharged L2 release obligation

#### Scenario: Negative control

- **GIVEN** An EasyCrypt Receipt was produced on a different repository tree digest from the linked foreign contract
- **WHEN** The release linker checks discharge for the foreign contract
- **THEN** The release linker rejects the stale Receipt and leaves the foreign contract undischarged

### Requirement: Q12-03 Reject foreign discharge on mismatched ABI or memory contracts

If ABI, representation, alias, memory, or result contracts mismatch the linked symbol, then the linker shall reject foreign contract discharge.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A foreign contract and its linked Jasmin symbol differ in ABI calling convention, data representation, pointer aliasing, memory region, or result contract
- **WHEN** The release linker validates the stage 5 foreign contract discharge
- **THEN** The release linker rejects the discharge with a contract-mismatch error

#### Scenario: Negative control

- **GIVEN** A foreign contract matches the linked Jasmin symbol on ABI, representation, alias, memory, and result contracts with a valid same-tree EasyCrypt Receipt
- **WHEN** The release linker validates the stage 5 foreign contract discharge
- **THEN** The release linker accepts the foreign contract discharge at level L2

### Requirement: Q12-04 Require EasyCrypt equivalence Receipt at rewrite Gate

The rewrite Gate shall accept a candidate only with an EasyCrypt equivalence Receipt through jasmin2ec against the frozen reference.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A rewritten .jazz candidate carries a passed EasyCrypt relational equivalence Receipt generated through jasmin2ec against the frozen reference .jazz along with all required observations
- **WHEN** The rewrite Gate evaluates the candidate
- **THEN** The rewrite Gate accepts the equivalence evidence at level L2

#### Scenario: Negative control

- **GIVEN** A rewritten .jazz candidate passes differential testing but lacks an EasyCrypt equivalence Receipt through jasmin2ec against the frozen reference
- **WHEN** The rewrite Gate evaluates the candidate
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-05 Require passed jasmin-ct doit Receipt

The rewrite Gate shall require a passed jasmin-ct --doit Receipt for each candidate.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate supplies a passed jasmin-ct --doit observation Receipt bound to the candidate digest
- **WHEN** The rewrite Gate checks constant-time observations
- **THEN** The rewrite Gate marks the jasmin-ct --doit requirement satisfied

#### Scenario: Negative control

- **GIVEN** A rewrite candidate supplies a failed jasmin-ct --doit Receipt
- **WHEN** The rewrite Gate checks constant-time observations
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-06 Require passed jasmin-ct sct Receipt

The rewrite Gate shall require a passed jasmin-ct --sct Receipt for each candidate.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate supplies a passed jasmin-ct --sct observation Receipt bound to the candidate digest
- **WHEN** The rewrite Gate checks speculative constant-time observations
- **THEN** The rewrite Gate marks the jasmin-ct --sct requirement satisfied

#### Scenario: Negative control

- **GIVEN** A rewrite candidate supplies a failed jasmin-ct --sct Receipt
- **WHEN** The rewrite Gate checks speculative constant-time observations
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-07 Require passed jasmin-checksafety Receipt

The rewrite Gate shall require a passed jasmin-checksafety Receipt for each candidate.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate supplies a passed jasmin-checksafety observation Receipt bound to the candidate digest
- **WHEN** The rewrite Gate checks safety observations
- **THEN** The rewrite Gate marks the jasmin-checksafety requirement satisfied

#### Scenario: Negative control

- **GIVEN** A rewrite candidate supplies a failed or tool-error jasmin-checksafety Receipt
- **WHEN** The rewrite Gate checks safety observations
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-08 Require reference SLH operators in candidate

The rewrite Gate shall require each SLH operator of the reference in the candidate.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate preserves every speculative load hardening operator present in the frozen reference .jazz source
- **WHEN** The rewrite Gate checks SLH operator preservation
- **THEN** The rewrite Gate marks the SLH operator observation passed

#### Scenario: Negative control

- **GIVEN** A rewrite candidate drops an SLH operator present in the frozen reference .jazz source
- **WHEN** The rewrite Gate checks SLH operator preservation
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-09 Require reference stack-zero mode

The rewrite Gate shall require the -stack-zero mode of the reference.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate builds with the exact -stack-zero mode recorded for the frozen reference
- **WHEN** The rewrite Gate verifies stack-zero configuration
- **THEN** The rewrite Gate marks the -stack-zero observation passed

#### Scenario: Negative control

- **GIVEN** A rewrite candidate changes or omits the -stack-zero flag relative to the frozen reference
- **WHEN** The rewrite Gate verifies stack-zero configuration
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-10 Require passed binary erasure Receipt

The rewrite Gate shall require a passed binary erasure Receipt for each candidate.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate supplies a passed binary erasure Receipt confirming scratch-register and stack erasure on the compiled artifact
- **WHEN** The rewrite Gate checks erasure observations
- **THEN** The rewrite Gate marks the binary erasure requirement satisfied

#### Scenario: Negative control

- **GIVEN** A rewrite candidate leaves live secret data in scratch registers or stack slots and produces a failed binary erasure Receipt
- **WHEN** The rewrite Gate checks erasure observations
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-11 Require frozen reference compile flags

The rewrite Gate shall require the frozen compile flags of the reference for each candidate.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate compiles with the exact frozen compile flag vector recorded for the reference
- **WHEN** The rewrite Gate validates candidate compile flags
- **THEN** The rewrite Gate marks the compile-flags observation passed

#### Scenario: Negative control

- **GIVEN** A rewrite candidate injects an extra optimization flag or alters a frozen compile flag
- **WHEN** The rewrite Gate validates candidate compile flags
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-12 Require reproducible candidate build sha256

The rewrite Gate shall require two builds of each candidate in the identified build environment with the same artifact sha256.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Two independent builds of a rewrite candidate run in the identified build environment and produce identical artifact sha256 digests
- **WHEN** The rewrite Gate verifies build reproducibility
- **THEN** The rewrite Gate marks the reproducible-build observation passed

#### Scenario: Negative control

- **GIVEN** Two builds of a rewrite candidate in the identified build environment yield different artifact sha256 digests
- **WHEN** The rewrite Gate verifies build reproducibility
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-13 Reject candidate on missing observation Receipt

When any required observation Receipt is missing, the rewrite Gate shall reject the candidate with status NEEDS-RUN.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate carries an EasyCrypt equivalence Receipt but omits one required observation Receipt such as binary erasure
- **WHEN** The rewrite Gate evaluates the candidate
- **THEN** The rewrite Gate records NEEDS-RUN for the missing observation and rejects the candidate

#### Scenario: Negative control

- **GIVEN** A rewrite candidate supplies passed Receipts for every required observation and EasyCrypt equivalence
- **WHEN** The rewrite Gate evaluates the candidate
- **THEN** The rewrite Gate emits no NEEDS-RUN error and proceeds to acceptance

### Requirement: Q12-14 Require hardware differential test for new instructions

The rewrite Gate shall require a hardware differential test for each instruction that the reference does not use.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A rewrite candidate introduces an x86-64 instruction absent from the frozen reference and attaches a passed hardware differential test Receipt comparing the EasyCrypt model against CPU execution
- **WHEN** The rewrite Gate evaluates new-instruction coverage
- **THEN** The rewrite Gate marks the hardware differential test requirement satisfied

#### Scenario: Negative control

- **GIVEN** A rewrite candidate introduces an instruction absent from the frozen reference without a passed hardware differential test Receipt
- **WHEN** The rewrite Gate evaluates new-instruction coverage
- **THEN** The rewrite Gate rejects the candidate

### Requirement: Q12-15 Return only reproduced concrete counterexamples

The search service shall return only reproduced concrete inputs as counterexamples.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An L0 differential test finds a concrete input where the candidate output diverges from the reference and replays it reproducibly
- **WHEN** The search service packages feedback for the search agent
- **THEN** The search service returns that reproduced concrete input labeled as a counterexample

#### Scenario: Negative control

- **GIVEN** An abstract solver failure or irreproducible trace occurs without a concrete diverging input
- **WHEN** The search service packages feedback for the search agent
- **THEN** The search service refuses to label the failure as a counterexample

### Requirement: Q12-16 Keep failed proof goals as diagnostics

The search service shall keep failed proof goals as diagnostics.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An EasyCrypt equivalence proof attempt terminates with an unclosed subgoal
- **WHEN** The search service records feedback for the search agent
- **THEN** The search service classifies the failed proof goal as a diagnostic rather than a counterexample

#### Scenario: Negative control

- **GIVEN** An EasyCrypt equivalence proof fails on a tactic subgoal and the service tags the proof goal as a counterexample
- **WHEN** The search feedback schema validator checks the feedback payload
- **THEN** The validator rejects the misclassified payload with result failed

### Requirement: Q12-17 Keep checker cell read-only to search agent

The checker cell shall remain read-only to the search agent.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The rewrite harness mounts or isolates the checker cell directory as read-only for the search agent process
- **WHEN** The search agent executes rewrite iterations
- **THEN** The search agent reads checker feedback while write operations target only the candidate .jazz workspace

#### Scenario: Negative control

- **GIVEN** The search agent attempts to modify a checker script or reference proof inside the checker cell
- **WHEN** The runtime boundary enforces checker cell permissions
- **THEN** The operating system denies the write operation and leaves the checker cell unchanged

### Requirement: Q12-18 Verify frozen reference digests in checker cell

The checker cell shall verify the frozen reference digests.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** The checker cell holds pinned sha256 digests for the frozen reference .jazz file and EasyCrypt functional specification
- **WHEN** The checker cell starts a candidate verification run
- **THEN** The checker cell recomputes and verifies each frozen reference digest before running EasyCrypt

#### Scenario: Negative control

- **GIVEN** The frozen reference .jazz file is modified so its sha256 digest no longer matches the pinned digest
- **WHEN** The checker cell starts a candidate verification run
- **THEN** The checker cell aborts verification and reports result failed

### Requirement: Q12-19 Target x86-64 on pinned jasminc binary sha256

The v1.0.0 verified rewrite lane shall target x86-64 on jasminc 2026.09.1 identified by binary sha256.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The rewrite lane configuration selects x86-64 and a jasminc 2026.09.1 executable whose binary sha256 matches the pinned digest
- **WHEN** The rewrite lane initializes a search stage
- **THEN** The rewrite lane validates the architecture and binary sha256 pin and proceeds

#### Scenario: Negative control

- **GIVEN** A search stage selects AArch64, RV64, Thumb-2, or a jasminc binary whose sha256 differs from the pinned 2026.09.1 digest
- **WHEN** The rewrite lane initializes the search stage
- **THEN** The rewrite lane rejects the configuration and aborts before running search

### Requirement: Q12-20 Describe AArch64 Jasmin as at most L1 in crypto pack

The crypto pack shall describe AArch64 Jasmin as at most L1.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** The crypto domain pack declares AArch64 Jasmin gates and evidence kinds
- **WHEN** The pack loader validates the crypto pack AArch64 entries
- **THEN** Every AArch64 Jasmin entry carries a maximum assurance level of L1 and defines no rewrite lane

#### Scenario: Negative control

- **GIVEN** A crypto pack revision raises an AArch64 Jasmin gate or evidence kind to L2 or enables an AArch64 rewrite lane
- **WHEN** The pack conformance check validates the crypto pack
- **THEN** The conformance check rejects the AArch64 L2 claim with result failed
