# Receipt envelope

## ADDED Requirements

### Requirement: Q01-01 Versioned Receipt Schema

The evidence library shall emit every Receipt in the silverfire-evidence/2 schema.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A completed Backend execution ready for serialization by the evidence library.
- **WHEN** The evidence library emits the Receipt bytes.
- **THEN** The emitted Receipt declares schema silverfire-evidence/2 and conforms to that schema.

#### Scenario: Negative control

- **GIVEN** A Receipt payload declaring legacy schema v1 or omitting the schema version field.
- **WHEN** The schema validator inspects the Receipt payload.
- **THEN** The validator rejects the non-conforming Receipt.

### Requirement: Q01-02 Content Addressed Tool Output Attachments

The evidence library shall store tool output as sha256-addressed attachments.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Raw tool stdout and stderr logs produced during a Backend invocation.
- **WHEN** The evidence library stores the Receipt and its artifacts.
- **THEN** The library writes the tool output bytes under their sha256 digest and references that digest from the Receipt.

#### Scenario: Negative control

- **GIVEN** A stored attachment whose bytes are modified after creation so they no longer match the recorded sha256 digest.
- **WHEN** The evidence library or Gate verifies the attachment reference.
- **THEN** Digest verification fails and rejects the tampered attachment.

### Requirement: Q01-03 Core Execution Metadata Fields

The Receipt envelope shall record result, evidence_level, tree, dirty count, row, method, Backend, checker digest, ToolchainDigest and limits.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A completed Backend run against a known tree, row and pinned toolchain.
- **WHEN** The Receipt envelope is constructed.
- **THEN** All ten core fields are populated with typed values matching the execution.

#### Scenario: Negative control

- **GIVEN** A Receipt envelope missing ToolchainDigest or dirty count.
- **WHEN** The silverfire-evidence/2 schema validator checks the Receipt.
- **THEN** Validation fails with a missing required field error.

### Requirement: Q01-04 Provenance And Trust Metadata Fields

The Receipt envelope shall record reads with sha256, per-goal axioms, named assumptions, issuer, kind and provenance.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Backend run that hashes all read files and records goal axioms, named assumptions, issuer, kind and provenance.
- **WHEN** The Receipt envelope is serialized and validated.
- **THEN** All six trust and provenance fields validate cleanly with no boolean allow_assumptions flag.

#### Scenario: Negative control

- **GIVEN** A Receipt envelope omitting the reads array or using a boolean allow_assumptions flag instead of named assumptions.
- **WHEN** The schema validator inspects the Receipt.
- **THEN** Validation rejects the Receipt.

### Requirement: Q01-05 Optional Reference Subject And Extensions

The Receipt schema shall define an optional reference_subject field and typed extension slots.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A two-artifact equivalence Receipt populating reference_subject and a typed extension slot, plus a standard Receipt omitting reference_subject.
- **WHEN** The schema validator checks both Receipts against silverfire-evidence/2.
- **THEN** Both Receipts pass schema validation.

#### Scenario: Negative control

- **GIVEN** A Receipt containing an untyped extension blob or malformed reference_subject value.
- **WHEN** The schema validator checks the Receipt.
- **THEN** Schema validation rejects the Receipt.

### Requirement: Q01-06 Closed Receipt Kind Enumeration

The Receipt schema shall restrict the Receipt kind field to evidence, gate or run-open.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Three Receipts with kind set to evidence, gate and run-open respectively.
- **WHEN** The schema validator evaluates each Receipt.
- **THEN** All three Receipt kinds pass validation.

#### Scenario: Negative control

- **GIVEN** A Receipt carrying an unlisted kind value such as summary or waiver.
- **WHEN** The schema validator evaluates the Receipt.
- **THEN** Schema validation rejects the unknown kind value.

### Requirement: Q01-07 Gate Issuer Verification

When receiving a Receipt, the Gate shall verify the Receipt issuer prior to reading its payload.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A Receipt whose issuer matches the authorized role for its Receipt kind.
- **WHEN** The Gate ingests the Receipt.
- **THEN** The Gate verifies the issuer identity first and proceeds to read the verified Receipt.

#### Scenario: Negative control

- **GIVEN** A Receipt bearing a forged, absent or unauthorized issuer for its kind.
- **WHEN** The Gate ingests the Receipt.
- **THEN** The Gate rejects the Receipt without reading result or evidence_level.

### Requirement: Q01-08 Gate Digest Verification

When receiving a Receipt, the Gate shall verify all Receipt and attachment digests prior to reading its payload.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A Receipt whose envelope digest, read digests and attachment sha256 digests match stored bytes.
- **WHEN** The Gate ingests the Receipt.
- **THEN** Digest verification succeeds and allows payload consumption.

#### Scenario: Negative control

- **GIVEN** A Receipt whose envelope bytes or referenced attachment fail sha256 verification.
- **WHEN** The Gate ingests the Receipt.
- **THEN** The Gate rejects the Receipt without trusting any payload field.

### Requirement: Q01-09 Verified Receipt Source Of Truth

The Gate shall read result and evidence_level solely from verified Receipt bytes.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Verified Receipt bytes recording result proved and evidence_level L2 alongside conflicting unstructured log text.
- **WHEN** The Gate evaluates the claim.
- **THEN** The Gate extracts proved and L2 exclusively from the verified Receipt bytes.

#### Scenario: Negative control

- **GIVEN** An unverified prose log claiming proved at L3 with no matching verified Receipt bytes.
- **WHEN** The Gate evaluates the claim.
- **THEN** The Gate ignores the prose text and refuses to accept an unverified result.

### Requirement: Q01-10 Closed Ten Word Result Set

When a Receipt carries a result word outside the ten evidence words, the Gate shall reject the Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Receipt whose result field is one of proved, passed, failed, disproved, counterexample, timeout, unknown, unsupported, cancelled or tool-error.
- **WHEN** The Gate validates the result word.
- **THEN** The Gate accepts the result word as valid in the envelope.

#### Scenario: Negative control

- **GIVEN** A Receipt whose result field contains NEEDS-RUN, skipped or ok.
- **WHEN** The Gate validates the result word.
- **THEN** The Gate rejects the Receipt.

### Requirement: Q01-11 TrustCatalog Axiom And Assumption Enforcement

When a Receipt lists an axiom or named assumption absent from the TrustCatalog entry for that goal, the Gate shall reject the Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Receipt whose per-goal axioms and named assumptions are all explicitly listed in the TrustCatalog for that goal.
- **WHEN** The Gate checks trust entries.
- **THEN** The Gate accepts the Receipt trust declaration.

#### Scenario: Negative control

- **GIVEN** A Receipt listing a custom axiom or named assumption missing from the TrustCatalog for that goal.
- **WHEN** The Gate checks trust entries.
- **THEN** The Gate rejects the Receipt.

### Requirement: Q01-12 Reject Evidence Receipt As Gate Verdict

When a lane presents an evidence Receipt in place of a gate Receipt, the stage Gate shall reject the Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A coordinator-issued gate Receipt binding replayed evidence digests and replay logs.
- **WHEN** The stage Gate verifies the submitted Receipt kind and issuer.
- **THEN** The stage Gate accepts the gate Receipt.

#### Scenario: Negative control

- **GIVEN** A lane-issued Receipt with kind evidence presented where a stage gate Receipt is required.
- **WHEN** The stage Gate verifies the Receipt kind.
- **THEN** The stage Gate rejects the evidence Receipt as a non-verdict submission.

### Requirement: Q01-13 Coordinator Replay Prior To Gate Issuance

The master coordinator shall require a matching ReplayVerifier replay on the same tree and ToolchainDigest for every gate Receipt.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** An evidence Receipt whose ReplayVerifier replay on the identical tree and ToolchainDigest reproduces the identical result word and evidence level.
- **WHEN** The master coordinator closes the stage gate.
- **THEN** The master coordinator issues a gate Receipt binding sorted evidence digests, replay log digest, audit approval and parent gate Receipt.

#### Scenario: Negative control

- **GIVEN** An evidence Receipt whose replay produces a different result word, different level, or executes on a different tree or ToolchainDigest.
- **WHEN** The master coordinator evaluates gate closure.
- **THEN** The master coordinator refuses to issue a gate Receipt.

### Requirement: Q01-14 Single Parent Gate Receipt Chain

The gate Receipt schema shall require every gate Receipt to reference exactly one parent gate Receipt or the run-open Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A pipeline run starting with one parentless run-open Receipt followed by stage gate Receipts each naming one immediate predecessor.
- **WHEN** The Gate validates the parent chain.
- **THEN** Every gate Receipt resolves to a unique parent gate Receipt or the run-open root Receipt.

#### Scenario: Negative control

- **GIVEN** A gate Receipt with zero parents, two parents, or a parent digest pointing to an evidence Receipt.
- **WHEN** The Gate validates the parent chain.
- **THEN** The Gate rejects the malformed parent link.

### Requirement: Q01-15 Cache Invalidation On Changed Read

When any file in a Receipt read set changes its sha256 digest, the Receipt cache shall invalidate the cached Receipt.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A cached Receipt recording sha256 digests for all read files where one file changes content on disk.
- **WHEN** The Receipt cache performs a lookup.
- **THEN** The cache invalidates the stale entry and returns a cache miss.

#### Scenario: Negative control

- **GIVEN** A modified read input file whose sha256 differs from the cached Receipt read set.
- **WHEN** A defective cache serves the cached Receipt as a hit.
- **THEN** Cache freshness verification fails and rejects the hit.

### Requirement: Q01-16 Cache Invalidation On Incomplete Read Set

When a Receipt read set omits any input required for its check, the Receipt cache shall invalidate the cached Receipt.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A cached Receipt whose read set omits a transitive or declared input file.
- **WHEN** The Receipt cache checks read-set completeness.
- **THEN** The cache invalidates the entry and forces re-execution.

#### Scenario: Negative control

- **GIVEN** A cached Receipt carrying an empty or truncated read set for a check with real file inputs.
- **WHEN** A lookup attempts to reuse the cached entry.
- **THEN** Completeness verification rejects the cached Receipt.
