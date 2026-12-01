# Dreamscape X.509 certificate authority

## Purpose

Establish Dreamscape tenant and session authority through a pinned X.509 Master, delegated issuers, proof of possession, and revocation. Preserve the vault custody boundary for signing keys.

## ADDED Requirements

### Requirement: DMT-001 Owner-authorized Master CA bootstrap

When an authorized owner first activates an instance, Dreamscape SHALL pin one self-signed Master certificate and its ownership policy.

#### Scenario: Owner-authorized Master CA bootstrap

- **WHEN** two authorized initializations race and a crash interrupts publication after key creation
- **THEN** recovery pins one Master fingerprint and one ownership policy. An unregistered peer gains no authority.
- Acceptance controls. Race two initializations. Crash after key creation and before anchor publication. Recover one fingerprint without granting an unregistered peer ownership.

### Requirement: DMT-002 Master signer isolation

While Dreamscape verifies requests, it SHALL have no access to the Master signing key or signer authorization.

#### Scenario: Master signer isolation

- **WHEN** the isolated Dreamscape service verifies requests with the vault locked
- **THEN** verification uses the pinned public anchor. The service and agent principals have no Master signing capability.
- Acceptance controls. Run the runtime under its service identity. Verify with the anchor while the vault is locked. Demonstrate that an agent or runtime identity cannot request a Master signature.

### Requirement: DMT-003 Team CA approval quorum

When a protected Team CA action requests approval, the signer SHALL require the configured number of distinct approvals.

#### Scenario: Team CA approval quorum

- **WHEN** the signer receives single-owner and fleet approval sets for protected actions
- **THEN** a valid set reaches the configured quorum. Duplicate, expired and wrong-intent approvals cannot satisfy that quorum.
- Acceptance controls. Test single-owner mode at one and a fleet threshold at M. Reject duplicate, expired and wrong-intent approvals.

### Requirement: DMT-004 Pinned certificate chain and DER validation

When Dreamscape accepts a certificate chain, it SHALL validate the pinned anchor, DER profile and allowed role order.

#### Scenario: Pinned certificate chain and DER validation

- **WHEN** the service validates each supported chain and receives an altered chain or encoding
- **THEN** only the pinned anchor, accepted DER profile and permitted role order pass.
- Acceptance controls. Accept both permitted chain shapes. Reject noncanonical DER, wrong issuer, duplicate critical extensions, wrong EKU and excess CA depth.

### Requirement: DMT-005 Child certificate attenuation

When an issuer certifies a child, it SHALL restrict the child's namespaces, operations, validity and quotas to the issuer's effective authority.

#### Scenario: Child certificate attenuation

- **WHEN** a correctly signed child exceeds a parent namespace, operation, validity interval or quota
- **THEN** issuance and verification reject the broader authority.
- Acceptance controls. Reject a correctly signed child with a broader tenant prefix, rule, action, quota or time window.

### Requirement: DMT-006 One-use session enrollment

When a launcher starts a session, the issuer SHALL bind enrollment to a one-use launch intent and a proven session public key.

#### Scenario: One-use session enrollment

- **WHEN** two sessions enroll and one launch intent is replayed or bound to another key
- **THEN** each valid session has its own admitted key. Reused, mismatched and revoked intents are denied.
- Acceptance controls. Enroll two new sessions independently without owner tokens. Reject reused tickets, different public keys and a revoked parent launch.

### Requirement: DMT-007 Request proof of possession

When a request reaches the service, it SHALL validate proof of possession against its peer, challenge, concrete target and canonical arguments.

#### Scenario: Request proof of possession

- **WHEN** a signed field, peer, launch or connection changes
- **THEN** the service denies the affected request before an effect.
- Acceptance controls. Change one signed field at a time. Reject a request from the wrong peer or launch. Reject a request on a different connection.

### Requirement: DMT-008 Durable mutation retry

When a mutation retries after interruption, Dreamscape SHALL resolve the request against its durable receipt or publication intent.

#### Scenario: Durable mutation retry

- **WHEN** the service restarts at each write boundary and receives the same request again
- **THEN** the request produces at most one durable effect. An unresolved result remains uncertain.
- Acceptance controls. Restart at each write boundary. Repeat the same request and prove at most one effect. Return uncertainty when evidence cannot establish the outcome.

### Requirement: DMT-009 Exact owner approval

When an operation requires owner approval, Dreamscape SHALL consume one valid approval of the live reviewed plan before publication.

#### Scenario: Exact owner approval

- **WHEN** the live plan, requester or target changes, or two requests race on one approval
- **THEN** only one request can consume the matching approval and publish.
- Acceptance controls. Reject a changed plan, target revision or requesting leaf. Race two requests against one approval.

### Requirement: DMT-014 Revocation at publication

When a revocation is durably recorded, Dreamscape SHALL deny affected sessions and issuer chains at the next publication boundary.

#### Scenario: Revocation at publication

- **WHEN** revocation races a publication and the service restarts
- **THEN** a revoked session or chain cannot publish after the revocation boundary.
- Acceptance controls. Interleave revocation and flush on both sides of the guard. Restart and reject revoked credentials without relying on expiry.

### Requirement: DMT-015 Monotonic revocation view

When a verifier updates its revocation view, it SHALL enforce issuer sequence and the protected high-water record.

#### Scenario: Monotonic revocation view

- **WHEN** an older, reordered or incomplete revocation update is replayed
- **THEN** the verifier preserves the protected high-water mark and the affected denials.
- Acceptance controls. Reject old or reordered batches, omissions that would restore a denial, and a restored lower control epoch.

### Requirement: DMT-019 Trust anchor rotation and recovery

When an owner rotates or recovers a trust anchor, Dreamscape SHALL enforce the authorized transition and increasing trust epoch.

#### Scenario: Trust anchor rotation and recovery

- **WHEN** the owner rotates or recovers an anchor, or an untrusted request supplies a new root
- **THEN** only the authorized transition advances the trust epoch. An unpinned root gains no authority.
- Acceptance controls. Test overlap, retirement, backup restore and lost-key recovery. Reject a request chain carrying its own unpinned root.

### Requirement: DMT-023 Per-seat coordinator certificates

When a coordinator launches a seat, its Tenant-tier Coordinator CA SHALL issue one short-lived leaf limited to the approved seat profile.

#### Scenario: Per-seat coordinator certificates

- **WHEN** an approved coordinator starts the six-seat fixture
- **THEN** each seat receives its own short-lived scoped credential and lease. The Master signer stays outside the batch.
- Acceptance controls. Launch PFM Coordinator-B seats M1–M6 under a pathLen=0 issuer with the PFM Name Constraints. Verify six distinct keys, certificates, leases and delivery digests. Capture each exit status and packet digest before the seat starts. Require zero Master sign calls during the batch. Deny seat checkpoint, fence, ingest, handoff, transfer and issuance.

### Requirement: DMT-030 Native vault-backed CLI

When an owner initializes a CA or an agent enrolls, Dreamscape SHALL complete the CLI flow through native MoonBit and the selected vault signer.

#### Scenario: Native vault-backed CLI

- **WHEN** a host without Python runs owner setup and session enrollment, including a locked vault case
- **THEN** the native CLI operates through the selected vault signer. Service state retains no private signing material.
- Acceptance controls. Execute init, bootstrap, seat issuance, transfer and renewal on a host without Python. Confirm there is no owner-ack JSON, external signing script or private key in service state. Test a locked vault and representative provider adapters.
