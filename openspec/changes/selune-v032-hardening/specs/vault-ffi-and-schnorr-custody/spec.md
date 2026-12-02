# Vault FFI and Schnorr custody

## ADDED Requirements

### Requirement V032-H-014: Native signing input and attempt binding

When a native FFI request reaches a signing boundary, the vault SHALL enforce live key and attempt binding, obtain signature inputs through the internally bound path and reject every request with verify_r_from_k = 0 or with the consistency check between r and the bound nonce skipped.

Evidence ceiling L0. C04-R01, C03-R4. libs/crypto_ffi/pkg.generated.mbti:200; libs/crypto_ffi/csrc/mbcrypto.c:4371,4451,5537,5575.

#### Scenario: Acceptance

- **GIVEN** a live key and a qualified current attempt through each production entry
- **WHEN** the caller requests a signature with the consistency check enabled
- **THEN** the vault validates the input binding before candidate production

#### Scenario: Negative control

- **GIVEN** a boundary conformance test requests a disabled or skipped consistency check
- **WHEN** the production entry evaluates the request
- **THEN** the vault rejects it with a typed status and emits no candidate signature

### Requirement V032-H-015: Guarded Schnorr custody

While a supported BIP-340 custody signing request is active, the signer SHALL keep key and nonce material in qualified guarded storage, honor one-use reservation and verify the candidate against the stored public key before release.

Evidence ceiling L0. C03-R3. libs/crypto_ecdsa/schnorr.mbt:603,771; libs/crypto_ecdsa/sign.mbt:3894. Existing raw signing and proposed custody APIs are distinct.

#### Scenario: Acceptance

- **GIVEN** a guarded BIP-340 key, journal and approved auxiliary randomness policy
- **WHEN** a caller requests a supported durable Schnorr signature
- **THEN** the custody route returns a conforming signature only after stored-P check and durable resolution

#### Scenario: Negative control

- **GIVEN** the guarded verifier reports a stored-P mismatch or the commit outcome is ambiguous
- **WHEN** the same acceptance check evaluates the control
- **THEN** a failed stored-P check or ambiguous durable result withholds the signature and fences the route

Trace. GuardedSecretVault owns the qualified BIP-340 custody path. The standalone raw API is a separate non-custody capability.

#### Scenario: Guarded and raw capability separation

- **GIVEN** separate guarded and raw BIP-340 exports and capability declarations
- **WHEN** the candidate classifies and runs both surfaces
- **THEN** the guarded export uses GuardedSecretVault and stored-P verification, and the raw export is labelled non-custody

#### Scenario: Raw route control

- **GIVEN** a guarded custody test route reaches a raw signing export or labels that export as guarded
- **WHEN** the manifest and dispatch checks run
- **THEN** qualification rejects the route or capability declaration before admission

### Requirement V032-H-016: Wipe verification and quarantine

When wipe readback or teardown fails, secret storage SHALL quarantine the affected allocation, invalidate its handle and propagate the failure to its owning boundary.

Evidence ceiling L0. C03-R5 and C04-R02. libs/crypto_ecdsa/sign.mbt:2156; libs/crypto_ffi/csrc/mbcrypto.c:1724,2751,4625,5888.

#### Scenario: Acceptance

- **GIVEN** general, HMAC, vault, nonce and scratch slots under controlled wipe and free fault fixtures
- **WHEN** the owner attempts close, revocation, rollback or terminal cleanup
- **THEN** successful wipes release eligible slots and the owner observes the final status

#### Scenario: Negative control

- **GIVEN** test-side wipe readback reports failure before reuse
- **WHEN** the same acceptance check evaluates the control
- **THEN** a failed readback leaves the allocation unavailable and its handle unusable

### Requirement V032-H-017: Guarded fallback and import residency

When production imports keys or executes a secret native fallback, Silverfire SHALL use qualified guarded secret workspaces and exclude test-only implementations from the production dispatch surface.

Evidence ceiling L2. C03-R6/R7 and C04-R03. libs/crypto_ecdsa/sign.mbt:2175,4197,4243,4456,4501; libs/crypto_ffi/csrc/mbcrypto.c:3990,5190.

#### Scenario: Acceptance

- **GIVEN** strict native custody and an approved software-only target
- **WHEN** the route imports a key or signs with hardware unavailable
- **THEN** the route confines qualified intermediates to inventoried storage with independently checked erase behavior on every covered exit

#### Scenario: Negative control

- **GIVEN** software dispatch does not have a qualified guarded allocation
- **WHEN** the same acceptance check evaluates the control
- **THEN** missing workspace guarantees, test dispatch or import exposure prevents qualification

Trace. WD-CAG-006 covers the accelerated sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl path as well as baseline and fallback. Require a candidate guard inventory and a seeded omission control.

### Requirement V032-H-018: Keyed HMAC workspace

When software computes a guarded keyed HMAC, the FFI SHALL keep key-dependent HMAC intermediates and the software SHA schedule within the inventoried workspace.

Evidence ceiling L2. C04-R07. libs/crypto_ffi/csrc/mbcrypto.c:1506,1602,1657.

#### Scenario: Acceptance

- **GIVEN** a guarded key and both available SHA routes
- **WHEN** the FFI processes successful and aborted keyed requests
- **THEN** approved workspace inventory and wipe checks cover every measured route

#### Scenario: Negative control

- **GIVEN** the audited keyed software path records a secret intermediate outside the workspace
- **WHEN** the same acceptance check evaluates the control
- **THEN** an out-of-workspace allocation or readback error blocks qualification

### Requirement V032-H-019: Arena setup and host geometry

When opening guarded secret storage, the runtime SHALL require verified lifecycle-hook registration and sufficient lock capacity for the host page size before admitting secret operations.

Evidence ceiling L0. C04-R05. libs/crypto_ffi/csrc/mbcrypto.c:1159,1161,1203; libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c:144.

#### Scenario: Acceptance

- **GIVEN** the declared 4, 16 and 64 KiB page profiles with explicit lock limits
- **WHEN** the runtime sizes and opens the arena and registers lifecycle hooks
- **THEN** supported configurations satisfy measured mapping, lock and lifecycle policy

#### Scenario: Negative control

- **GIVEN** the host profile cannot meet lock requirements or a required registration reports failure
- **WHEN** the same acceptance check evaluates the control
- **THEN** failed hook registration, insufficient limit or unsupported layout refuses guarded signing

Trace. Qualify 4K/16K/64K host page geometry independently. A profile without a qualifying host or sufficient lock budget stays unavailable.

#### Scenario: Page and lock envelope

- **GIVEN** real test hosts for every claimed 4K/16K/64K page profile, with host RLIMIT_MEMLOCK and exact allocation geometry
- **WHEN** arena setup runs at the admitted budget and one allocation unit below its required budget
- **THEN** setup succeeds only when the complete locked geometry and lifecycle registration succeed. Without a qualified host the profile stays unavailable

### Requirement V032-H-020: Curve facade and stored-key check

When a durable ECDSA client uses either supported curve, the public facade SHALL expose equivalent custody operations and withhold signatures on stored-key self-verification failure.

Evidence ceiling L0. C03-R2, C03-R5 and facade asymmetry. libs/crypto_ecdsa/sign.mbt:3894; openspec/changes/selune-ecdsa/obligations.mars:178. A5 remains permanent.

#### Scenario: Acceptance

- **GIVEN** a matched P-256 and secp256k1 capability inventory and the stored-Q fault-control suite
- **WHEN** a client imports or recovers a key and completes or fails an attempt
- **THEN** qualified operations preserve per-curve status, parity and the recorded fence behavior

#### Scenario: Negative control

- **GIVEN** the stored-Q verifier reports a mismatch
- **WHEN** the same acceptance check evaluates the control
- **THEN** a stored-key check failure returns no signature and records unresolved status if persistence permits

### Requirement V032-H-021: Vault evidence binding

When distributing vault capability metadata, Silverfire SHALL bind each evidence record to the current compiler, code, link target and declared guard scope.

Evidence ceiling L0. C04-R06. libs/crypto_ffi/evidence-binding.json; libs/crypto_ffi/moon.pkg; libs/crypto_ffi/secret_arena.mbt:646.

#### Scenario: Acceptance

- **GIVEN** the C FFI evidence binding, compiler lock, fixtures and exact linked objects
- **WHEN** the release checks the binding and exported API inventory
- **THEN** every published evidence claim resolves to its actual scoped artifact

#### Scenario: Negative control

- **GIVEN** the evidence-binding input digest or compiler identity is stale
- **WHEN** the same acceptance check evaluates the control
- **THEN** a stale source digest or compiler label blocks publication
