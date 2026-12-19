# Sentence layer

## ADDED Requirements

### Requirement: Q03-01 Single Authoritative Identity Library

The shared MoonBit identity library shall serve as the sole implementation of requirement uid, slug and sha256-ears-utf8-v1 digest computation.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** MARS, the pinned validator and downstream tools reading requirement identity.
- **WHEN** Requirement uid, slug or sha256-ears-utf8-v1 digest is computed.
- **THEN** All tools obtain or verify identity values against the single MoonBit identity library with no authoritative Python implementation.

#### Scenario: Negative control

- **GIVEN** An independent prototype implementation computing a divergent slug or digest outside the shared MoonBit library.
- **WHEN** Identity governance checks audit tool authority.
- **THEN** The audit rejects the unauthorized identity implementation.

### Requirement: Q03-02 Published Digest Conformance Vectors

The shared MoonBit identity library shall publish uid, slug and sha256-ears-utf8-v1 digest conformance vectors.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Representative requirement sentences covering punctuation, whitespace and UTF-8 encoding.
- **WHEN** The identity library publishes its release package.
- **THEN** Machine-readable conformance vectors specify exact expected uid, slug and sha256-ears-utf8-v1 values.

#### Scenario: Negative control

- **GIVEN** An identity library release lacking published conformance vectors or omitting expected digest hashes.
- **WHEN** Downstream conformance suites execute.
- **THEN** Conformance verification fails.

### Requirement: Q03-03 Reader Conformance Gate Prior To Pinning

When pinning any reader of requirement identity, the toolchain lock process shall require passing evidence against the published conformance vectors.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A requirement identity reader passing every published uid, slug and sha256-ears-utf8-v1 conformance vector.
- **WHEN** The toolchain lock process updates the pin for that reader.
- **THEN** The lock process accepts and pins the verified reader.

#### Scenario: Negative control

- **GIVEN** A reader failing a published digest vector or lacking a vector verification Receipt.
- **WHEN** The toolchain lock process attempts to pin that reader.
- **THEN** The lock process rejects the unverified reader.

### Requirement: Q03-04 Exact Identity Sentence Copy In Spec

The spec generator shall copy the manifest identity sentence byte for byte as the first paragraph of every requirement in spec.md.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A requirement statement with lowercase shall in requirements.json.
- **WHEN** The spec generator emits the requirement block in spec.md.
- **THEN** The first paragraph of that requirement in spec.md matches the manifest statement byte for byte.

#### Scenario: Negative control

- **GIVEN** A generator that rewrites lowercase shall to uppercase or wraps whitespace differently in the first paragraph.
- **WHEN** The spec sync check compares spec.md against requirements.json.
- **THEN** Byte comparison fails.

### Requirement: Q03-05 Mandatory Priority Paragraph Generation

When generating spec.md for a mandatory priority requirement row, the spec generator shall emit the fixed mandatory priority paragraph immediately below the identity sentence.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A requirement row with mandatory priority and an identity sentence in requirements.json.
- **WHEN** The spec generator renders the requirement block in spec.md.
- **THEN** The generator writes the exact second paragraph "Priority MUST." immediately below the identity sentence.

#### Scenario: Negative control

- **GIVEN** A mandatory priority requirement rendered in spec.md without the exact "Priority MUST." paragraph.
- **WHEN** Strict OpenSpec and generator verification execute.
- **THEN** Validation fails.

### Requirement: Q03-06 Non Mandatory Priority Paragraph Generation

When generating spec.md for non-mandatory priority P, the spec generator shall emit the fixed priority paragraph below the identity sentence.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A requirement row with non-mandatory priority P such as SHOULD and an identity sentence in requirements.json.
- **WHEN** The spec generator renders the requirement block in spec.md.
- **THEN** The generator writes the exact second paragraph matching "Priority P. The check of this requirement MUST run." immediately below the identity sentence.

#### Scenario: Negative control

- **GIVEN** A non-mandatory priority requirement rendered without the "Priority P. The check of this requirement MUST run." second paragraph.
- **WHEN** Strict OpenSpec and generator verification execute.
- **THEN** Validation fails.

### Requirement: Q03-07 Exclude Priority Paragraph From Digest

The identity library shall exclude the trailing priority paragraph from the sha256-ears-utf8-v1 digest computation.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Two rendered requirements sharing an identical identity sentence with different trailing priority paragraphs.
- **WHEN** The identity library computes sha256-ears-utf8-v1 for each requirement.
- **THEN** Both compute the identical digest derived strictly from the identity sentence.

#### Scenario: Negative control

- **GIVEN** A digest implementation that includes the trailing priority paragraph in the hash input.
- **WHEN** Compared against published conformance vectors.
- **THEN** Digest verification fails.

### Requirement: Q03-08 Reject Overlong New Requirement Text

When generated requirement text including its trailing priority paragraph exceeds 500 characters for a new row, the spec generator shall reject the row without waiver.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A new requirement whose generated text including the trailing priority paragraph measures exactly 500 characters.
- **WHEN** The spec generator runs.
- **THEN** Generation succeeds and passes strict OpenSpec length validation.

#### Scenario: Negative control

- **GIVEN** A new requirement whose generated text including the trailing priority paragraph measures 501 characters.
- **WHEN** The spec generator runs even with a waiver requested.
- **THEN** The generator rejects the overlong row with no waiver permitted.

### Requirement: Q03-09 Migrate Overlong Legacy Requirements With Aliases

When a legacy requirement exceeds 500 characters, the migration workflow shall split the requirement into compliant new rows with alias records mapping the old uid.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A legacy requirement exceeding 500 characters.
- **WHEN** A migration change replaces it with multiple compliant rows within 500 characters.
- **THEN** Each new row receives a fresh uid and the migration records an alias mapping the old uid to the new uids.

#### Scenario: Negative control

- **GIVEN** A migration change that leaves a legacy row over 500 characters or retires its old uid without recording an alias.
- **WHEN** The migration validator checks the change.
- **THEN** Validation rejects the change.

### Requirement: Q03-10 Runner Fields Outside Requirement Identity

The requirement schema shall classify check and timeout as runner fields outside requirement identity computation.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A requirement whose check command or timeout changes while its identity sentence stays constant.
- **WHEN** The identity library recomputes uid and sha256-ears-utf8-v1.
- **THEN** Both uid and digest remain identical.

#### Scenario: Negative control

- **GIVEN** An identity routine that hashes check or timeout fields into the digest.
- **WHEN** The timeout value changes from 10 to 30 seconds.
- **THEN** The digest drifts and fails the identity invariance check.

### Requirement: Q03-11 Spec Gate Rejects Statement Drift

When the first paragraph of a requirement in spec.md differs from its manifest statement, the spec gate shall fail.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A spec.md file whose first requirement paragraphs match requirements.json byte for byte.
- **WHEN** The spec gate runs the sync check.
- **THEN** The sync check passes.

#### Scenario: Negative control

- **GIVEN** A manual edit modifying one word in a spec.md first paragraph without updating requirements.json.
- **WHEN** The spec gate runs the sync check.
- **THEN** The spec gate fails and identifies the drifted requirement.

### Requirement: Q03-12 Spec Gate Rejects Unresolved Anchor

When any requirement specification anchor fails to resolve to a heading in its target Markdown file, the spec gate shall fail.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A manifest where every specification link resolves to an existing Markdown file and heading anchor.
- **WHEN** The spec gate checks anchor resolution.
- **THEN** Anchor resolution passes.

#### Scenario: Negative control

- **GIVEN** A requirement pointing to a renamed or missing heading anchor in spec.md.
- **WHEN** The spec gate checks anchor resolution.
- **THEN** The spec gate fails with an unresolved anchor error.

### Requirement: Q03-13 Spec Gate Enforces Strict OpenSpec

When strict OpenSpec validation exits with an error, the spec gate shall fail.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A specification tree that passes strict OpenSpec validation with zero defects.
- **WHEN** The spec gate executes the OpenSpec step.
- **THEN** The OpenSpec check passes.

#### Scenario: Negative control

- **GIVEN** A spec.md file containing a strict OpenSpec structure or length violation.
- **WHEN** The spec gate executes the OpenSpec step.
- **THEN** The spec gate fails and blocks progression.

### Requirement: Q03-14 Spec Gate Enforces Pinned Validator Receipt

When the pinned validator fails or lacks a passing current Receipt, the spec gate shall fail closed.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A vetted pinned validator backed by a current passing Receipt on the active tree.
- **WHEN** The spec gate evaluates validator status.
- **THEN** The validator check passes.

#### Scenario: Negative control

- **GIVEN** A pinned validator that failed vetting, reports NEEDS-RUN, or lacks a passing Receipt.
- **WHEN** The spec gate runs.
- **THEN** The spec gate fails closed without falling back to the unvetted Python prototype.

### Requirement: Q03-15 Pin Validator Engine Binary Digest

The toolchain lock shall pin the validator engine binary by its sha256 digest rather than a wrapper or launcher script.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A toolchain lock entry storing the sha256 digest of the compiled validator engine executable.
- **WHEN** The lock verifier hashes the engine binary.
- **THEN** The digest matches and verification succeeds.

#### Scenario: Negative control

- **GIVEN** A toolchain lock entry hashing a wrapper launcher script while the underlying engine binary changes.
- **WHEN** The lock verifier audits the pin target.
- **THEN** The verifier rejects the launcher pin.
