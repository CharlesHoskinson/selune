# Proof admission and cryptographic profiles

## ADDED Requirements

### Requirement SCR-013: Pinned Lean refinement

When Selûne claims Lean proof credit, the release gate SHALL require a kernel-audited refinement for the pinned implementation.

#### Scenario: Acceptance

- **GIVEN** exact symbols and implementation artifacts, an independent kernel re-check, a reviewed axiom allowlist and recorded translation assumptions
- **WHEN** the release gate verifies the candidate proof cone and implementation binding
- **THEN** only the exact audited refinement earns its declared credit

#### Scenario: Negative control

- **GIVEN** a stale code pin, unreviewed axiom, model-only theorem or vacuous premise
- **WHEN** the gate verifies the submitted result
- **THEN** the gate refuses implementation proof credit

### Requirement SCR-019: Bounded public verifier

When a verifier receives a proof, it SHALL enforce the registered proof profile and resource bounds before accepting it.

#### Scenario: Acceptance

- **GIVEN** a registered proof format with pinned parameters and input and work bounds
- **WHEN** a public verifier receives a valid proof inside the profile
- **THEN** it passes bounded framing before verification and returns the defined result

#### Scenario: Negative control

- **GIVEN** an unknown, oversized or malformed proof profile
- **WHEN** the verifier accepts input for processing
- **THEN** it returns the profile error before any over-budget operation

### Requirement SCR-020: Session-bound nonce

The threshold signer SHALL enforce session-bound single use of each signing nonce.

#### Scenario: Acceptance

- **GIVEN** a live threshold session keyed by transcript and participant identity
- **WHEN** the signer consumes its reserved nonce and completes the session operation
- **THEN** the reservation transitions to consumed once with the same session binding

#### Scenario: Negative control

- **GIVEN** a repeated or differently bound reservation
- **WHEN** the signer receives a second authorization request
- **THEN** it rejects the request and releases no second output

#### Scenario: Restart and rollback control

- **GIVEN** a test reservation and a signer restart or restoration from an earlier state
- **WHEN** the signer resumes and checks the reservation state
- **THEN** the prior reservation is voided and no signing output is released under it

### Requirement SCR-021: Authenticated suite policy

When peers negotiate a cryptographic suite, the protocol SHALL authenticate the negotiation and enforce its suite policy.

#### Scenario: Acceptance

- **GIVEN** peers with a common supported policy and authenticated transcript
- **WHEN** each peer finalizes negotiation
- **THEN** the agreed suite and roles match the authenticated policy selection

#### Scenario: Negative control

- **GIVEN** a changed suite identifier or unsupported policy version
- **WHEN** a peer validates the transcript
- **THEN** it aborts before enabling the suite
