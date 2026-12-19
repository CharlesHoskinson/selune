# Contract model

## ADDED Requirements

### Requirement: Q11-01 Require witness Receipt for assumed program-value propositions

The MARS checker shall require a witness Receipt for each assumed statement that states a proposition over program values.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An assumed MARS statement asserts a proposition over program values and attaches a Backend-checked witness Receipt
- **WHEN** The MARS checker checks the assumed statement
- **THEN** The MARS checker accepts the witness presence while keeping the assumption at L0

#### Scenario: Negative control

- **GIVEN** An assumed MARS statement asserts a proposition over program values without a witness Receipt
- **WHEN** The MARS checker checks the assumed statement
- **THEN** The MARS checker rejects the row for missing a required witness Receipt

### Requirement: Q11-02 Require witness Receipt for foreign contracts

The MARS checker shall require a witness Receipt for each foreign contract.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A foreign contract row includes a Backend-checked witness Receipt showing an input that meets the precondition
- **WHEN** The MARS checker checks the foreign contract row
- **THEN** The MARS checker verifies the witness Receipt requirement as satisfied

#### Scenario: Negative control

- **GIVEN** A foreign contract row omits its precondition witness Receipt
- **WHEN** The MARS checker checks the foreign contract row
- **THEN** The MARS checker rejects the foreign contract row for missing a witness Receipt

### Requirement: Q11-03 Require witness Receipt for proof-axiomatized items

The MARS checker shall require a witness Receipt for each proof_axiomatized item.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A proof_axiomatized item supplies a Backend-checked witness Receipt demonstrating that its stated proposition holds for a concrete value or state
- **WHEN** The MARS checker checks the proof_axiomatized item
- **THEN** The MARS checker accepts the witness requirement on the item

#### Scenario: Negative control

- **GIVEN** A proof_axiomatized item supplies no witness Receipt
- **WHEN** The MARS checker checks the proof_axiomatized item
- **THEN** The MARS checker rejects the item for lacking a required witness Receipt

### Requirement: Q11-04 Exempt trust-catalog flags and hardness or hardware assumptions

The MARS checker shall not require a witness Receipt for a trust-catalog flag row or a hardness or hardware TrustAssumption.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A module contains a LeanRuntime trust-catalog flag row and a cryptographic hardness or hardware TrustAssumption without witness Receipts
- **WHEN** The MARS checker checks witness coverage
- **THEN** The MARS checker accepts both rows without requesting witness Receipts and preserves them as named assumptions

#### Scenario: Negative control

- **GIVEN** A module contains an assumed proposition about program values misclassified as an exemption without a witness Receipt
- **WHEN** The MARS checker checks witness coverage
- **THEN** The MARS checker rejects the assumed program-value proposition for missing its witness Receipt

### Requirement: Q11-05 Record witness Receipt provenance

The witness Receipt shall record its provenance as prototype-runtime or formal-inhabitation.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A Backend produces a witness Receipt with provenance set to prototype-runtime or formal-inhabitation
- **WHEN** The MARS checker validates the witness Receipt schema
- **THEN** The MARS checker accepts the provenance field

#### Scenario: Negative control

- **GIVEN** A witness Receipt omits the provenance field or sets an unrecognized provenance value
- **WHEN** The MARS checker validates the witness Receipt schema
- **THEN** The MARS checker rejects the witness Receipt

### Requirement: Q11-06 Require joint witness for GIVEN premises

The MARS checker shall require one joint witness for the GIVEN premises of each row.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A row declares multiple GIVEN premises and attaches one joint witness Receipt demonstrating that all GIVEN premises hold together
- **WHEN** The MARS checker checks the row premises
- **THEN** The MARS checker accepts the joint witness requirement

#### Scenario: Negative control

- **GIVEN** A row declares mutually contradictory GIVEN premises with separate per-premise witnesses but no joint witness
- **WHEN** The MARS checker checks the row premises
- **THEN** The MARS checker rejects the row for lacking one joint witness

### Requirement: Q11-07 Follow plain USES and GIVEN and selected USES ANY edges

The release linker shall follow plain USES edges, GIVEN edges, and the selected member of each USES ANY group.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release target depends on a plain USES row, a valid non-refuted GIVEN premise row, and a discharged USES ANY group with one selected qualifying member
- **WHEN** The release linker computes the release dependency paths
- **THEN** The release linker traverses the plain USES edge, the GIVEN edge, and only the selected member of the USES ANY group while leaving L0 required observation rows outside Q11-09 path walks

#### Scenario: Negative control

- **GIVEN** A release target includes an unselected member in a discharged USES ANY group or references a computed refuted statement as a GIVEN premise
- **WHEN** The release linker computes the release dependency paths
- **THEN** The release linker skips the unselected member of the discharged group and rejects the computed refuted statement as an invalid GIVEN premise

### Requirement: Q11-08 Follow all members of undischarged USES ANY groups

The release linker shall follow every member of a USES ANY group that has no qualifying member.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release target depends on a USES ANY group containing three members where none qualifies as satisfied
- **WHEN** The release linker traverses the release paths
- **THEN** The release linker follows all three members of the undischarged USES ANY group

#### Scenario: Negative control

- **GIVEN** A release target depends on a USES ANY group where one member qualifies as selected and another member fails
- **WHEN** The release linker traverses the release paths
- **THEN** The release linker follows only the selected qualifying member and does not treat the group as undischarged

### Requirement: Q11-09 Return failed for failed release target or active path

When a release target, plain USES edge, GIVEN edge, or selected USES ANY member reaches a failed row, the linker shall return failed.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Either the release target row itself has result failed as a 0-hop release path or a plain USES edge, GIVEN edge, or selected USES ANY member leads to a failed row
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker emits result failed rather than unknown

#### Scenario: Negative control

- **GIVEN** The release target row and all active plain USES, GIVEN, and selected USES ANY paths succeed while either an unselected member of a discharged USES ANY group fails, or a mixed undischarged USES ANY group has one failed member and one owed member, and L0 required observation rows remain outside Q11-09 traversal
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker does not emit result failed under this rule

### Requirement: Q11-10 Return failed when all undischarged USES ANY members fail

When every member of an undischarged USES ANY group reaches a failed row, the release linker shall give result failed.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An undischarged USES ANY group on a release path has two members and both members lead to failed rows
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker emits result failed

#### Scenario: Negative control

- **GIVEN** An undischarged USES ANY group on a release path has one member reaching a failed row and another member reaching an owed row with no other failed rule applying
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker does not trigger the all-members-failed rule and yields result unknown

### Requirement: Q11-11 Return unknown for unsatisfied release obligation without failure

When a release path reaches an unsatisfied release obligation and no failed rule applies, the release linker shall give result unknown.

Priority MUST.

Evidence ceiling L3.

Council erratum E5.

#### Scenario: Acceptance

- **GIVEN** A release path reaches an owed unsatisfied release obligation, or an undischarged USES ANY group has one failed member and one owed member, and no failed rule (Q11-09 or Q11-10) applies
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker emits result unknown

#### Scenario: Negative control

- **GIVEN** A release path reaches an unsatisfied release obligation alongside either a failed row on an active plain USES or GIVEN edge or an undischarged USES ANY group whose members all fail
- **WHEN** The release linker computes the release verdict
- **THEN** The failed rule takes precedence and the release linker emits result failed instead of unknown

### Requirement: Q11-12 Return unknown for unsatisfied unlisted GIVEN premise without failure

When a GIVEN premise is neither satisfied nor a listed named assumption and no failed rule applies, the release linker shall give result unknown.

Priority MUST.

Evidence ceiling L3.

Council erratum E4.

#### Scenario: Acceptance

- **GIVEN** A valid non-refuted GIVEN premise on a release path is owed, is not a listed named assumption on the link Receipt, and no failed rule applies while L0 required observation rows remain outside Q11-09 traversal
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker emits result unknown

#### Scenario: Negative control

- **GIVEN** A GIVEN premise has result failed or attempts to reference a computed refuted statement
- **WHEN** The release linker computes the release verdict
- **THEN** The release linker does not return unknown and instead emits result failed or rejects the computed refuted GIVEN premise

### Requirement: Q11-13 List paths reaching unsatisfied release obligations in link Receipt

The link Receipt shall list each release path that reaches an unsatisfied release obligation.

Priority MUST.

Evidence ceiling L3.

Council erratum E5.

#### Scenario: Acceptance

- **GIVEN** Two distinct release paths reach unsatisfied release obligations during linking
- **WHEN** The release linker emits the link Receipt
- **THEN** The link Receipt records both full paths reaching the unsatisfied release obligations

#### Scenario: Negative control

- **GIVEN** A link Receipt omits one of two paths that reach unsatisfied release obligations
- **WHEN** The Receipt completeness check validates the link Receipt
- **THEN** The Receipt completeness check rejects the incomplete link Receipt with result failed

### Requirement: Q11-14 List leftover premises and assumptions in link Receipt

The link Receipt shall list the leftover premises and assumptions.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release target relies on named TrustAssumptions and one owed GIVEN premise along its release paths
- **WHEN** The release linker emits the link Receipt
- **THEN** The link Receipt enumerates every leftover premise and every active named assumption

#### Scenario: Negative control

- **GIVEN** A release target relies on a named TrustAssumption that is omitted from the link Receipt assumption list
- **WHEN** The release linker validates the link Receipt
- **THEN** The release linker rejects the omission and does not treat the unlisted assumption as discharged

### Requirement: Q11-15 Record weakest level on each release path

The link Receipt shall record the weakest level on each release path.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release target has one path with all L3 rows and a second path traversing an L3 caller and a discharged L2 foreign contract
- **WHEN** The release linker emits the link Receipt
- **THEN** The link Receipt records L3 as the weakest level on the first path and L2 as the weakest level on the second path

#### Scenario: Negative control

- **GIVEN** A link Receipt reports L3 as the weakest level on a path that traverses a discharged L2 foreign contract
- **WHEN** The link Receipt validator checks path levels
- **THEN** The link Receipt validator rejects the link Receipt with result failed

### Requirement: Q11-16 Preserve caller level across discharged foreign contracts

The release linker shall not lower a caller level because of a discharged foreign contract.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** An L3 caller invokes a discharged foreign contract row whose own level is L2
- **WHEN** The release linker links the release target
- **THEN** The caller retains level L3 while the link Receipt weakest-level field records L2 on the path

#### Scenario: Negative control

- **GIVEN** A linker implementation caps an L3 caller down to L2 solely because it calls a discharged L2 foreign contract
- **WHEN** The contract-model conformance test checks caller level preservation
- **THEN** The conformance test detects the unintended caller downgrade and reports result failed

### Requirement: Q11-17 Reject contract-digest changes

The proof gate shall reject a contract-digest change in v1.0.0.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A symbol carries a contract digest that differs from the expected digest in the release target contract digest list
- **WHEN** The proof gate checks the symbol Receipt
- **THEN** The proof gate raises ContractDigestMismatch and rejects the Receipt

#### Scenario: Negative control

- **GIVEN** A symbol carries a contract digest identical to its entry in the expected contract digest list
- **WHEN** The proof gate checks the symbol Receipt
- **THEN** The proof gate accepts the matching contract digest

### Requirement: Q11-18 Require non-empty expected contract digest list

The proof gate shall require a non-empty expected contract digest list for each release target.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A release target supplies a non-empty expected contract digest list covering its contract symbols
- **WHEN** The proof gate validates the release target inputs
- **THEN** The proof gate runs contract-digest comparison against the supplied list

#### Scenario: Negative control

- **GIVEN** A release target supplies an empty expected contract digest list
- **WHEN** The proof gate validates the release target inputs
- **THEN** The proof gate rejects the release target with ContractDigestMismatch

### Requirement: Q11-19 Run planted-fault matrix in continuous integration

The continuous integration runner shall run the planted-fault matrix.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A repository change triggers the continuous integration workflow
- **WHEN** The continuous integration runner executes the verification pipeline
- **THEN** The continuous integration runner executes every entry of the planted-fault matrix and checks each guard outcome

#### Scenario: Negative control

- **GIVEN** A planted fault in the matrix passes undetected through the checker or proof gate
- **WHEN** The continuous integration runner evaluates the planted-fault matrix
- **THEN** The continuous integration runner reports result failed for the unguarded fault

### Requirement: Q11-20 Run forged-and-honest verifier suites in continuous integration

The continuous integration runner shall run the forged-and-honest verifier suites.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The test corpus contains paired forged and honest Receipt fixtures for every verifier boundary
- **WHEN** The continuous integration runner executes the forged-and-honest verifier suites
- **THEN** The verifier accepts every honest fixture and rejects every forged fixture

#### Scenario: Negative control

- **GIVEN** A forged Receipt fixture passes verification in the forged-and-honest suite
- **WHEN** The continuous integration runner evaluates the suite
- **THEN** The continuous integration runner reports result failed

### Requirement: Q11-21 Run cached-against-fresh oracle in continuous integration

The continuous integration runner shall run the cached-against-fresh oracle.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A release target runs with warm cached Receipts and also replays from a clean cache
- **WHEN** The continuous integration runner compares cached and fresh oracle outputs
- **THEN** The cached and fresh verdicts match identically across all checked obligations

#### Scenario: Negative control

- **GIVEN** A warm cache returns passed for a modified proof target that fails under a fresh clean-cache replay
- **WHEN** The continuous integration runner executes the cached-against-fresh oracle
- **THEN** The continuous integration runner detects the divergence and reports result failed

### Requirement: Q11-22 Reject unguarded planted faults in continuous integration

If a planted fault has no matching guard in expected.tsv, then the continuous integration runner shall reject the run with result failed.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A planted fault entry exists in the fault matrix without a matching guard row in expected.tsv
- **WHEN** The continuous integration runner checks the matrix against expected.tsv
- **THEN** The continuous integration runner rejects the run and reports result failed

#### Scenario: Negative control

- **GIVEN** Every planted fault entry in the matrix maps to an active matching guard row in expected.tsv
- **WHEN** The continuous integration runner checks the matrix against expected.tsv
- **THEN** The guard coverage check passes

### Requirement: Q11-23 Reject proof module imports in statement modules

The MARS checker shall reject a statement module that imports a proof module.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A statement module declares an import edge pointing to a proof module
- **WHEN** The MARS checker checks module import boundaries
- **THEN** The MARS checker rejects the statement module with a module-isolation error

#### Scenario: Negative control

- **GIVEN** A proof module imports a statement module while the statement module imports only other statement modules
- **WHEN** The MARS checker checks module import boundaries
- **THEN** The MARS checker accepts the module import graph

### Requirement: Q11-24 Maintain append-only SoundnessRecord

The repository shall maintain an append-only SoundnessRecord with kinds F, S, N, and Q.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A new soundness finding of kind F, S, N, or Q with the reviewer model family is appended to the SoundnessRecord
- **WHEN** The SoundnessRecord validator inspects commit history and record schema
- **THEN** The validator confirms all prior entries remain intact and the new entry carries a valid kind and reviewer model family

#### Scenario: Negative control

- **GIVEN** A commit deletes or rewrites a historical SoundnessRecord entry or inserts an unknown kind code
- **WHEN** The SoundnessRecord validator inspects the repository history
- **THEN** The validator rejects the change with result failed

### Requirement: Q11-25 Block release Gate on open Backend soundness fault

When a Backend used by a release target has an open soundness fault, the release Gate shall block the release.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** The SoundnessRecord lists an open soundness fault for a Backend invoked by the release target
- **WHEN** The release Gate evaluates release eligibility
- **THEN** The release Gate blocks the release and cites the open Backend soundness fault

#### Scenario: Negative control

- **GIVEN** The SoundnessRecord lists an open soundness fault only for a Backend unused by the release target while all used Backends have zero open faults
- **WHEN** The release Gate evaluates release eligibility
- **THEN** The release Gate does not block the release on the unused Backend fault

### Requirement: Q11-26 Fixture for failed GIVEN premise precedence

When a GIVEN premise on a release path has result failed, the release linker shall give result failed rather than unknown.

Priority MUST.

Evidence ceiling L0.

Council erratum E4.

#### Scenario: Acceptance

- **GIVEN** A conformance fixture graph contains a release target with a GIVEN premise whose Receipt carries result failed alongside an owed sibling obligation
- **WHEN** The release linker evaluates the fixture graph
- **THEN** The release linker returns result failed rather than unknown

#### Scenario: Negative control

- **GIVEN** A buggy linker evaluates the unknown rule before checking failed GIVEN premises on the same fixture graph
- **WHEN** The erratum E4 conformance test inspects the linker verdict
- **THEN** The conformance test detects the masked failure and reports result failed

### Requirement: Q11-27 Fixture for owed GIVEN premise returning unknown

When a GIVEN premise on a release path is owed and no failed rule applies, the release linker shall give result unknown.

Priority MUST.

Evidence ceiling L0.

Council erratum E4.

#### Scenario: Acceptance

- **GIVEN** A conformance fixture graph contains a release target with an owed GIVEN premise that is not a listed named assumption and has zero failed rows on any active path
- **WHEN** The release linker evaluates the fixture graph
- **THEN** The release linker returns result unknown and lists the owed premise on the link Receipt

#### Scenario: Negative control

- **GIVEN** A linker returns passed or failed for an owed unlisted GIVEN premise when no failed rule applies
- **WHEN** The erratum E4 conformance test inspects the linker verdict
- **THEN** The conformance test rejects the erroneous verdict with result failed

### Requirement: Q11-28 Fixture for authorized listed named assumption

When a GIVEN premise is a listed authorized named assumption, the linker shall not return failed or unknown solely because of that premise.

Priority MUST.

Evidence ceiling L0.

Council erratum E4.

#### Scenario: All other obligations satisfied

- **GIVEN** A conformance fixture graph contains a release target whose GIVEN premise is an authorized named assumption listed on the link Receipt, all other release obligations are satisfied, and no failed rule applies
- **WHEN** The release linker evaluates the fixture graph
- **THEN** The release linker does not return failed or unknown for that premise and records the named assumption on the link Receipt

#### Scenario: Mixed fixture with separate owed obligation returns unknown

- **GIVEN** A conformance fixture graph contains a release target with one authorized named assumption listed on the link Receipt as a GIVEN premise and a separate owed release obligation, with zero failed rows on any active path
- **WHEN** The release linker evaluates the fixture graph
- **THEN** The release linker exempts the listed named assumption and returns result unknown because of the separate owed release obligation

#### Scenario: Negative control

- **GIVEN** The all-satisfied fixture graph removes the named assumption from the link Receipt authorized list while no failed rule applies
- **WHEN** The release linker evaluates the modified fixture graph
- **THEN** The release linker treats the premise as unlisted and returns result unknown
