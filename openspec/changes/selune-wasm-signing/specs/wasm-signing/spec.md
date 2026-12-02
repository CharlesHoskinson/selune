# Browser and WebAssembly Signing

## ADDED Requirements

This capability covers the opt-in signer for Selûne v0.3.1. Capitalized custody and posture names identify the types defined in [the design](../../design.md). A requirement is ready for release after its admission, verification and evidence gates pass.

### Requirement WASM-SIGN-001: Separate Signing Package
The release SHALL confine secp256k1 secret signing arithmetic to a dedicated linear-memory wasm worker and exclude its secret entry points from wasm-gc and js.

#### Scenario: Wasm target boundary
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** A native unit build and a linear-memory release build pass. Inspect candidate imports, exports and target artifacts. Expected-failure consumers cannot import secret signing on wasm-gc or js.

### Requirement WASM-SIGN-002: Existing Target Boundaries
The release SHALL preserve the existing native custody path and the verification-only behavior of the existing managed-target packages.

#### Scenario: Existing package regression
- **GIVEN** the existing native and managed build matrix
- **WHEN** the release builds the full target matrix
- **THEN** the native API and enforcement checks pass and matched managed packages expose no browser signer

### Requirement WASM-SIGN-003: P256 Private Key Generation
When the user enrolls a P-256 key, the signing worker SHALL generate an ECDSA key pair with a non-extractable private signing key.

#### Scenario: Opaque key generation
- **GIVEN** a secure signing worker and a user-approved enrollment
- **WHEN** the worker generates a P-256 key pair
- **THEN** the private key has sign usage, extractable is false and a private export request fails

### Requirement WASM-SIGN-004: P256 Opaque Persistence
When persisting a P-256 identity, the signer SHALL activate the non-extractable handle only after a fresh worker reopens and verifies its saved public identity.

#### Scenario: Persistent handle reload
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Commit the handle and public identity in one IndexedDB transaction. Reopen in a fresh worker and independently verify a challenge before journal activation. Reject private export, wrap, handle mismatch and missing journal state.

### Requirement WASM-SIGN-005: P256 Signing and Encoding
When the worker signs with WebCrypto P-256, it SHALL pass the canonical message preimage and validate, normalize and encode the 64-byte P1363 output in linear-memory wasm.

#### Scenario: Canonical P-256 signature
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Verify the canonical P1363 result, low-S policy and selected encoding against the stored key. Reject a raw-digest request at the P-256 entry point.

### Requirement WASM-SIGN-006: Typed Key Envelopes
When storing a secp256k1 key, the signer SHALL authenticate its versioned envelope context and enforce AES-GCM IV uniqueness under the wrapping key.

#### Scenario: Envelope record
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Alter the suite, vault or key identity, epoch, KDF or ciphertext and require refusal. Restore a previous journal counter and check that the separate salt and IV policy still applies.

### Requirement WASM-SIGN-007: WebAuthn PRF Unlock
When enrolling or unlocking a PRF slot, the signer SHALL require an authenticated assertion with user presence, user verification and exactly 32 PRF bytes from the bound credential.

#### Scenario: Credential-bound unlock
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Check challenge, RP ID hash, exact origin, expected framed top origin, signature and selected input. Reject wrong credentials, stale challenges, missing flags, absent or wrong-length PRF and envelope reopen failures.

### Requirement WASM-SIGN-008: Explicit Passphrase Unlock
Where the user enables passphrase recovery, the signer SHALL require explicit enrollment of a versioned, bounded wrap and separate approval of any managed input exception.

#### Scenario: Explicit local recovery choice
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Test wrong passphrases, modified authenticated metadata, excessive KDF parameters, an unapproved input exception and failed PRF. None may silently select another unlock method.

### Requirement WASM-SIGN-009: Envelope Validation
If the key envelope or unlock result fails validation, then the signer SHALL reject the attempt before signing.

#### Scenario: Reject corrupted envelope
- **GIVEN** an envelope with a wrong key identifier, tag, version or wrapping method
- **WHEN** the worker validates it
- **THEN** the worker returns the applicable typed failure and initiates no signing operation

### Requirement WASM-SIGN-010: Single Attempt Worker
When the signer accepts an approved attempt, it SHALL allocate a fresh dedicated signing worker for exactly one signature attempt.

#### Scenario: One-shot worker
- **GIVEN** one valid approved capability
- **WHEN** the signing origin dispatches it
- **THEN** a fresh worker accepts only that attempt and refuses a second request

### Requirement WASM-SIGN-011: Secret Clearing and Teardown
When the worker ends a signing attempt normally, it SHALL verify the full cleared linear-memory range and each owned secret buffer before acknowledging cleanup.

#### Scenario: Cleanup before response
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Inspect in-module writes before full host wipe. Seed nonzero bytes in all declared ranges. Test omitted wipes, stale views, changed optimizer output and recoverable traps. Require full zero readback and no Wasm re-entry.

### Requirement WASM-SIGN-012: Fresh Entropy Gate
If fresh entropy is unavailable, short or all zero, then the signer SHALL reject the attempt without returning a signature.

#### Scenario: Entropy failure
- **GIVEN** a test randomness provider that fails or returns a short or all-zero block
- **WHEN** the worker requests a required entropy block
- **THEN** the worker aborts and releases no signature

### Requirement WASM-SIGN-013: Hedged ECDSA Nonce
When deriving a secp256k1 ECDSA nonce, the worker SHALL append 32 fresh bytes after the digest encoding in both initial HMAC updates of the pinned RFC 6979 section 3.6 variant.

#### Scenario: ECDSA hedging fixture
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Run deterministic Appendix A and named hedged vectors separately. Distinguish absent additional data from zero bytes in fixtures. Refuse unusable production entropy and exclude deterministic fixtures from the release.

### Requirement WASM-SIGN-014: Hedged Schnorr Nonce
When deriving a BIP-340 nonce, the worker SHALL use 32 fresh auxiliary bytes and select nonce parity from canonical affine Y using the original reduced nonce.

#### Scenario: BIP-340 auxiliary fixture
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Run independent auxiliary-input vectors and parity controls. Reject a zero reduced nonce. Detect selection using an unreduced scalar or an ECDSA low-S transform.

### Requirement WASM-SIGN-015: Scalar Blinding
When multiplying by a secret nonce, the worker SHALL process the unreduced sum of the nonce and a fresh nonzero blind times the subgroup order on the full fixed 384-bit schedule.

#### Scenario: Unreduced scalar scan
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Cover a 128-bit blind at both accepted endpoints, the largest widened scalar, leading zeros, wrong-width truncation and early reduction. Verify the point and BIP-340 parity.

### Requirement WASM-SIGN-016: Projective Blinding
When randomizing a valid homogeneous RCB point, the worker SHALL multiply all three coordinates by one uniformly rejection-sampled nonzero field element.

#### Scenario: Projective scale
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Cover infinity, inverse pairs, doubling, zero-factor rejection and projective equivalence. Inspect the emitted path for early normalization and incorrect mixed and Jacobian scaling.

### Requirement WASM-SIGN-017: Inversion Blinding
When computing a secp256k1 ECDSA signature scalar, the worker SHALL use independently sampled inversion and additive private-key masks in the shared equation.

#### Scenario: Blinded inversion
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Compare to an independent scalar equation. Reject b equal to zero and accept correctly sampled zero shares. Check that the artifact does not materialize unshared rd or the original inverse. Measure with a leaky control.

### Requirement WASM-SIGN-018: Verified Signature Release
When a signature candidate is available, the signer SHALL verify the final encoding against the saved public key and approved input before its cleanup, commit and release gates.

#### Scenario: Reject invalid result
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Inject wrong key, wrong digest, corrupt encoding and zero ECDSA components. Reject bad candidates and early release. Apply low-S only to ECDSA.

### Requirement WASM-SIGN-019: Exact Signing Profiles
When the signer accepts a signing profile, it SHALL bind the exact algorithm, encoding, key and transcript or authorized digest to the attempt.

#### Scenario: Exact Cardano digest profile
- **GIVEN** an approved secp256k1 CIP-49 capability and a 32-byte digest
- **WHEN** the worker signs
- **THEN** it uses that digest directly and returns a canonical 64-byte low-S signature for the registered compressed public key

### Requirement WASM-SIGN-020: Cross-Origin Request Checks
When receiving a signing message, the signer SHALL validate its exact origin, source window, schema, session, request identity and approved transcript binding before processing it.

#### Scenario: Origin or source substitution
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Reject sibling and opaque senders, navigated peers, malformed or replayed messages and transferred ports outside bootstrap. Reply only to the exact recipient origin.

### Requirement WASM-SIGN-021: User Approval Capability
When approving a signing request, the top-level signer SHALL bind one-use approval to the originating request, key epoch, profile and canonical input.

#### Scenario: Capability replay
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Require a fresh confirmation in the signer-owned top-level UI. Mutate the displayed operation, destination, key epoch, request ID and bound input after approval. No mismatch may use a key.

### Requirement WASM-SIGN-022: Signing Origin Policy
Where the deployment enables a cross-origin signing frame, it SHALL serve compatible frame and worker policies separately from the top-level signer policy.

#### Scenario: Dedicated signer deployment
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Observe served COOP, COEP, CORP, HTTP CSP and Origin-Agent-Cluster. Under an enforcing cross-origin parent, reject the frame with incompatible child COEP or frame CORP same-origin. Probe document and worker.

### Requirement WASM-SIGN-023: Isolation Posture Reporting
If the signer cannot establish the requested isolation posture, then it SHALL refuse that mode and report the observed capabilities.

#### Scenario: Static deployment fallback
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Remove worker isolation, ancestor delegation or required headers. A headerless static deployment reports public-client or demo posture and sends real signing to an admitted top-level origin.

### Requirement WASM-SIGN-024: Durable Reservation
When signing in persistent mode, the worker SHALL write and flush an authenticated reservation before allowing private key use.

#### Scenario: Reserve before use
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Interrupt each write and flush boundary. Test short IO, quota and omitted reservations. Show one derivation per retained reservation and rejection of duplicate requests.

### Requirement WASM-SIGN-025: Durable Finalization
When a persistent signature passes verification and cleanup readback, the worker SHALL flush its authenticated terminal record before allowing release.

#### Scenario: Flush before release
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Interrupt before cleanup, after readback and during terminal flush. The release gate requires verification, receipt, flush and worker termination in that order. Incomplete attempts return no signature.

### Requirement WASM-SIGN-026: Monotonic Recovery
If persistent recovery cannot establish an intact and unambiguous retained history, then the signer SHALL refuse persistent key use.

#### Scenario: Crash recovery
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Test torn or missing slots, conflicting generations, counter exhaustion and an unresolved reservation. Recover only a demonstrably unambiguous prior head. Keep an unresolved reservation consumed. Two restored valid old slots need separate freshness evidence.

### Requirement WASM-SIGN-027: Explicit Ephemeral Mode
Where the user explicitly selects ephemeral mode, the signer SHALL isolate that one-attempt session from persistent key identities and report its transient scope.

#### Scenario: Explicit ephemeral consent
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Deny OPFS, clear browser data and switch storage contexts. Persistent mode refuses and never switches automatically. An explicit ephemeral session never reads or writes durable keys, envelopes or counters.

### Requirement WASM-SIGN-028: Adversarial Verification Controls
The release SHALL require each designated negative control to fail its named check and each paired positive control to pass.

#### Scenario: Negative control matrix
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Test omitted wipe, lost reservation, early or unverified release, secret symbol exposure, changed origin, stale authorization, wrong width or parity and storage faults. A setup failure earns no control credit.

### Requirement WASM-SIGN-029: Artifact and Evidence Binding
The release SHALL bind each verification result to its source, shipped artifact, configuration, toolchain and evidence level.

#### Scenario: Exact evidence source
- **GIVEN** a completed conformance, model or proof run
- **WHEN** the release imports its result
- **THEN** the evidence identifies the property, source, binary or module, feature posture, configuration, toolchain and applicable bounds

### Requirement WASM-SIGN-030: Browser Trust Boundaries
The release SHALL report browser, operating-system, authenticator, randomness and storage assumptions as non-upgradable evidence boundaries.

#### Scenario: Trust disclosure
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Report capability, observed behavior and assumptions separately. Scoped measurements and algebraic results cannot certify the browser or native arena equivalence.

### Requirement WASM-SIGN-031: Scalar Blind Equality
The signing model SHALL establish that adding an integer multiple of the subgroup order to the nonce preserves its base-point multiplication.

#### Scenario: Scalar group equality
- **GIVEN** an additive group with n times G equal to zero
- **WHEN** a multiple of n is added to k
- **THEN** the blinded and original scalar products are equal

### Requirement WASM-SIGN-032: Projective Scale Equality
The signing model SHALL establish that homogeneous scaling by a nonzero field element preserves the affine point or the point at infinity.

#### Scenario: Projective equality
- **GIVEN** a valid projective triple and a nonzero homogeneous scale
- **WHEN** the triple is projected before and after scaling
- **THEN** the finite projections agree or both results are the same infinity point

### Requirement WASM-SIGN-033: Inverse Blind Equality
The signing model SHALL establish that the product of the blind and the inverse of the blinded nonzero nonce equals the original nonce inverse.

#### Scenario: Inverse field equality
- **GIVEN** a prime scalar field and nonzero nonce and blind
- **WHEN** the blinded product is inverted and multiplied by the blind
- **THEN** the product is nonzero and the inverse equals the original nonce inverse

### Requirement WASM-SIGN-034: Artifact Memory Inspection
The release SHALL inspect the shipped wasm and trusted worker glue for the declared memory, cleanup, bounds and leakage properties.

#### Scenario: Artifact guard inspection
- **GIVEN** the named signing profile and the applicable release fixtures
- **WHEN** the check runs the normal and failure paths
- **THEN** Reject shared or growing memory, missing wipes, disabled readback and secret-bearing unapproved imports. Pin artifact and compiler identities. A surrogate IR proof covers only its declared correspondence.

### Requirement WASM-SIGN-035: Local Execution Only
The signer SHALL complete enrollment, unlock, custody and signing with local browser facilities and without a signing or custody service.

#### Scenario: Offline local operation
- **GIVEN** all enrolled assets are available and the origin denies outbound requests
- **WHEN** the user unlocks and signs locally
- **THEN** the browser completes signing without a remote service or cross-origin secret transfer

### Requirement WASM-SIGN-036: Storage and Quota Failure
If a storage lock, write, integrity check or flush fails, then the signer SHALL return a typed error without releasing the signature.

#### Scenario: Storage fault injection
- **GIVEN** an attempt with a short write, full storage, lock conflict, corrupt record or failed flush
- **WHEN** the worker reaches the affected storage step
- **THEN** the worker fails closed, preserves the prior valid history where possible and releases no signature

### Requirement WASM-SIGN-037: Nonce and Component Rejection
If a nonce, ECDSA signature component or blinding factor is zero or invalid, then the signer SHALL reject the attempt before release.

#### Scenario: Zero component or factor
- **GIVEN** a zero nonce, an out-of-range scalar or an invalid component
- **WHEN** the worker derives or validates signing values
- **THEN** the worker rejects the attempt and releases no signature

### Requirement WASM-SIGN-038: Existing Key and Permission Fence
If the requested key, its epoch or its permission no longer matches the approved request, then the signer SHALL reject the attempt before signing.

#### Scenario: Epoch or permission race
- **GIVEN** an approved request for one key generation
- **WHEN** the key or its approval changes before the worker passes the signing fence
- **THEN** the worker rejects the stale request and releases no signature
### Requirement WASM-SIGN-039: Context Capability Report
When opening a signer context, the signer SHALL report its observed origin, isolation, storage and unlock capabilities.

#### Scenario: Verify context capability report
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Compare correctly served top-level, delegated frame with incomplete ancestor policy, partition mismatch and headerless static context. Check document and worker security and isolation independently. Check persistence in the active bucket.

### Requirement WASM-SIGN-040: Authorized Frame Ancestors
When serving the request frame, the signer SHALL restrict all ancestors to the approved origins through its HTTP content policy.

#### Scenario: Verify authorized frame ancestors
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Reject an unlisted direct parent and an unlisted intermediate ancestor. Check actual HTTP responses, redirects and cache entries.

### Requirement WASM-SIGN-041: Framed Credential Delegation
When qualifying framed credential creation, the signer SHALL require explicit creation, signer-owned transient activation and effective creation permission.

#### Scenario: Verify framed credential delegation
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Run create and get permission independently. Require a real frame gesture. Reject host-only messages, expired activation, conditional creation and denied or unsupported framed enrollment.

### Requirement WASM-SIGN-042: Top Level Approval Handoff
When the delegated path is unavailable, the signer SHALL require a top-level ceremony with renewed approval and an opener-independent public handoff.

#### Scenario: Verify top level approval handoff
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Test opener severance, blocked popup with direct navigation, missing topOrigin and a different vault bucket. Reject implicit key replacement, weaker unlock and any secret-bearing handoff.

### Requirement WASM-SIGN-043: Secret Buffer Ownership
When a browser API returns secret bytes, the signer SHALL confine them to inventoried mutable buffers inside the signer boundary.

#### Scenario: Verify secret buffer ownership
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Inspect PRF output in the Window and decrypted scalar output in the worker. Reject strings, uncontrolled clones, readable secret logs and secret transfers to the dApp. Verify each owned clear.

### Requirement WASM-SIGN-044: Interrupted Worker Fence
If the worker dies before acknowledging cleanup, then the signer SHALL withhold the signature and fence the interrupted attempt.

#### Scenario: Verify interrupted worker fence
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Kill the worker before and during the in-module wipe, host wipe and readback. Termination reports neither a cleanup receipt nor a signature. The next attempt cannot reuse the retained reservation.

### Requirement WASM-SIGN-045: Authenticated Vault Lock
When updating a persistent vault, the worker SHALL hold an exclusive vault Web Lock through validated A/B slot writes, flush and handle close.

#### Scenario: Verify authenticated vault lock
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Race two tabs and two workers in one bucket. Test lock timeout, conflicting sync access, partial writes, asynchronous completion, corrupt authenticated tags and quota failure.

### Requirement WASM-SIGN-046: P256 Revocation Ordering
When revoking a persistent P-256 identity, the signer SHALL flush journal revocation before deleting the IndexedDB private handle.

#### Scenario: Verify p256 revocation ordering
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Interrupt before and after journal revocation. A revoked identity rejects signing even if an opaque handle survives. A partial enrollment never activates.

### Requirement WASM-SIGN-047: Process Placement Boundary
When reporting an isolation posture, the signer SHALL classify operating-system process placement as a non-upgradable boundary.

#### Scenario: Verify process placement boundary
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** A passing header and API probe alone cannot attest separate OS processes. Only report an observed placement for its exact browser build and configuration.

### Requirement WASM-SIGN-048: Erasure Boundary
When reporting cleanup, the signer SHALL limit the erasure claim to observed linear memory and verified application-owned buffers.

#### Scenario: Verify erasure boundary
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Confirm that identical passing receipts give no claim about runtime copies, registers, spills, prior backing pages, swap or crash dumps.

### Requirement WASM-SIGN-049: Whole Store Freshness Boundary
When reporting durable recovery, the signer SHALL classify whole-store rollback freshness as a non-upgradable boundary.

#### Scenario: Verify whole store freshness boundary
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Restore both older authenticated slots and their bucket metadata. The signer reports local retained consistency only, unless an independent freshness authority supplies a trusted bound.

### Requirement WASM-SIGN-050: Masked ECDSA Equation
The signing model SHALL establish that the independently masked ECDSA scalar equation equals the unmasked signature scalar over the prime-order field.

#### Scenario: Verify masked ecdsa equation
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Check a valid nonzero nonce and inversion mask, including legal zero share values. Show that dropping the inverse domain or the share equality changes the result or invalidates the invertibility conclusion.

### Requirement WASM-SIGN-051: Scoped Browser Timing
When admitting a browser timing receipt, the release SHALL bind it to its exact artifact, runtime and workload with a detectable leaky control.

#### Scenario: Verify scoped browser timing
- **GIVEN** a matching clean fixture and its declared negative controls
- **WHEN** the candidate exercises the specified boundary
- **THEN** Reject an undetected control and changed runtime or artifact. Timing observations remain scoped to the measured workload, leakage model and browser configuration.

## Research acceptance coverage

The listed requirements supply the acceptance checks for each research case.

| Research case | Requirement IDs |
| --- | --- |
| 1 | WASM-SIGN-001, WASM-SIGN-002, WASM-SIGN-010, WASM-SIGN-034 |
| 2 | WASM-SIGN-022, WASM-SIGN-023, WASM-SIGN-039 |
| 3 | WASM-SIGN-022, WASM-SIGN-040 |
| 4 | WASM-SIGN-020 |
| 5 | WASM-SIGN-021, WASM-SIGN-038 |
| 6 | WASM-SIGN-041 |
| 7 | WASM-SIGN-042 |
| 8 | WASM-SIGN-007, WASM-SIGN-009 |
| 9 | WASM-SIGN-003, WASM-SIGN-004, WASM-SIGN-046 |
| 10 | WASM-SIGN-005, WASM-SIGN-019 |
| 11 | WASM-SIGN-008 |
| 12 | WASM-SIGN-006, WASM-SIGN-009 |
| 13 | WASM-SIGN-043 |
| 14 | WASM-SIGN-012, WASM-SIGN-013, WASM-SIGN-014 |
| 15 | WASM-SIGN-014, WASM-SIGN-015, WASM-SIGN-031 |
| 16 | WASM-SIGN-016, WASM-SIGN-032 |
| 17 | WASM-SIGN-017, WASM-SIGN-033, WASM-SIGN-050, WASM-SIGN-051 |
| 18 | WASM-SIGN-018, WASM-SIGN-037 |
| 19 | WASM-SIGN-011, WASM-SIGN-034 |
| 20 | WASM-SIGN-044 |
| 21 | WASM-SIGN-036, WASM-SIGN-045 |
| 22 | WASM-SIGN-024, WASM-SIGN-025 |
| 23 | WASM-SIGN-026, WASM-SIGN-049 |
| 24 | WASM-SIGN-027 |
