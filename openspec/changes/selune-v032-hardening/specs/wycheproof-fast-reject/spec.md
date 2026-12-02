# Wycheproof fast rejection

## ADDED Requirements

### Requirement V032-H-009: Compound-invalid error precedence

When a wire verification input violates multiple checks, Silverfire SHALL return the typed error and C ABI status of the first failing check in the digest-pinned precedence matrix.

Evidence ceiling L0. C02-F01/F02 and C03-R8. libs/crypto_ecdsa/verify.mbt:853,912,952; libs/crypto_ecdsa/verify_native.mbt:55,97.

#### Scenario: Acceptance

- **GIVEN** a matrix at receipts/verification-precedence-v032.json derived from the current public typed and C ABI results
- **WHEN** the candidate verifies compound-invalid fixtures for every API, target and profile row
- **THEN** each first failure and C ABI result matches the pinned baseline

#### Scenario: Negative control

- **GIVEN** a fixture whose key and signature both fail and an implementation that changes their precedence
- **WHEN** the candidate result is compared with the matrix
- **THEN** the changed result blocks the patch release

### Requirement V032-H-010: Early parser and native terminal statuses

When the digest-pinned precedence matrix decides a wire verification result before key use, Silverfire SHALL skip public-key decompression and portable re-verification.

Evidence ceiling L0. C02-F01/F02 and C03-R8. libs/crypto_ecdsa/verify_native.mbt:55,97; libs/crypto_curve/fast_secp256k1_native.mbt:134; libs/crypto_curve/fast_p256_native.mbt:110.

#### Scenario: Acceptance

- **GIVEN** the pinned precedence matrix marks an input decided before key use
- **WHEN** the candidate verifies the input with stage counters
- **THEN** both decompression and portable re-verification counts are zero

#### Scenario: Negative control

- **GIVEN** a test build performs decompression or fallback after a terminal result, or skips a required key-first check
- **WHEN** the precedence and stage-counter controls run
- **THEN** the controls reject the build for extra work or changed public error precedence

#### Scenario: Native status dispatch

- **GIVEN** a digest-pinned terminal native result or an ambiguous native result under the existing four-code internal ABI
- **WHEN** the verifier dispatches each result
- **THEN** a terminal result returns immediately and an ambiguous result takes at most the single matrix-specified fallback

### Requirement V032-H-011: Shared DER framing kernel

When parsing DER signatures, Silverfire SHALL use the shared proof-enabled framing kernel and apply each profile's scalar-range, encoding and low-S policy at its defined boundary.

Evidence ceiling L2. C02-F03. libs/crypto_ecdsa/verify.mbt:762,813; libs/crypto_codec/ecdsa_sig.mbt:108.

#### Scenario: Acceptance

- **GIVEN** the existing DER vectors, Bitcoin profile vectors and fixed-width raw controls
- **WHEN** both DER routes run through their framing and profile checks
- **THEN** the shared parser handles framing and the selected profile determines range, padding and low-S behavior

#### Scenario: Negative control

- **GIVEN** a DER integer has an encoding disallowed by the selected profile
- **WHEN** the same acceptance check evaluates the control
- **THEN** a malformed integer or wrong-profile encoding is rejected with its approved status

### Requirement V032-H-012: Public curve evidence and table errors

When qualifying public curve optimizations, Silverfire SHALL check exceptional group cases, scalar decomposition bounds and precomputation construction against their declared independent reference and fail on a rejected table write.

Evidence ceiling L0. C02-F04/F05. libs/crypto_curve/fast_secp256k1.mbt:724; libs/crypto_curve/fast_p256.mbt:637; libs/crypto_jasmin/csrc/sf_schnorr_batch_pub.c:1290.

#### Scenario: Acceptance

- **GIVEN** portable and native public routes with pinned exceptional points and table bounds fixtures
- **WHEN** the release compares public group results and initializes the precomputation tables
- **THEN** all compared results match and documentation reports the actual window and table cardinality

#### Scenario: Negative control

- **GIVEN** a public precomputation initialization reports a failed bounded write
- **WHEN** the same acceptance check evaluates the control
- **THEN** a table write or invalid input fault returns an error and leaves the table unavailable

### Requirement V032-H-013: Invalid-input benchmark

When reporting a verification speed change, the release SHALL publish valid-only, invalid-only and full-corpus timings against a pinned baseline with unchanged per-vector results.

Evidence ceiling L0. Audit 02 section 3. openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json.

#### Scenario: Acceptance

- **GIVEN** matching hosts, compilers, workload order and separately pinned corpus slices
- **WHEN** the benchmark measures both builds with the same settings
- **THEN** the receipt identifies tested operations, sample counts, medians, tails and stage call counts

#### Scenario: Negative control

- **GIVEN** the candidate returns a different per-vector result or benchmarks a mismatched corpus
- **WHEN** the same acceptance check evaluates the control
- **THEN** a result mismatch or incomparable workload blocks a comparative claim
