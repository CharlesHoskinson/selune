# Algebraic protocol vocabulary

## Purpose

Define checked MoonBit protocol descriptions and preserve their clause identities in EARS and bounded Quint projections. Exercise encryption admission and threshold signing recovery through the indicated profiles.

## ADDED Requirements

### Requirement: ALG-001 Checked composition boundaries

When elaborating a protocol term, Selûne SHALL resolve every primitive against the pinned profile and require compatible ordered ports at each sequential boundary.

#### Scenario: Checked composition boundaries

- **WHEN** a step changes role, suite or context without a declared conversion
- **THEN** elaboration rejects the mismatched boundary. A term with an explicit permitted conversion produces a checked description.

### Requirement: ALG-002 Explicit use policy

When validating port use, Selûne SHALL enforce its copy, discard and one-use policies on each modeled terminal path.

#### Scenario: Explicit use policy

- **WHEN** a term copies a one-use nonce or ends with an unconsumed authority
- **THEN** the checker rejects the term. Explicit transfer, consumption or authorized retirement preserves the rule.

### Requirement: ALG-003 Resolved effects for parallel work

When admitting parallel execution, the provider SHALL resolve resource identities and reject conflicting effects without a profile rule that authorizes their composition.

#### Scenario: Resolved effects for parallel work

- **WHEN** two effect labels refer to one physical nonce or the physical binding remains unresolved
- **THEN** the provider withholds parallel admission. A pair with known independent reservations remains eligible.

### Requirement: ALG-004 Bounded role projection

When projecting a bounded session, Selûne SHALL preserve the role, event, guard and allowed effects of each reachable local transition.

#### Scenario: Bounded role projection

- **WHEN** a global branch leads an uninformed role to different next steps or a loop bypasses a state or event boundary
- **THEN** projection rejects the description. An explicit branch notification or bounded transition produces locally consistent role steps.

### Requirement: ALG-005 Revision-bound requirements and model

When projecting a checked protocol, Selûne SHALL preserve clause IDs and bind the EARS and finite model artifacts to the same canonical description, registry and profile revision.

#### Scenario: Revision-bound requirements and model

- **WHEN** a guard declaration changes while its clause ID remains stable
- **THEN** the revision advances and stale projected evidence is rejected. An independent observation detects a projection that drops the affected guard.

### Requirement: ALG-006 Interpreted protocol semantics

When registering a protocol interpretation, Selûne SHALL bind its supported primitives and composition operators to typed state, result, failure, and effect contracts.

#### Scenario: Interpret the same checked term twice

- **WHEN** the reference evaluator and implementation execute a checked term under the same profile and inputs
- **THEN** compare the declared outputs, effects, and failure outcomes under the stated correspondence.

#### Scenario: Compose with a shared effect

- **WHEN** a rewrite or feedback rule would change the order or correlation of an admitted effect
- **THEN** require the applicable interpretation law and premises before accepting the rewrite. Report an unsupported interpretation if the law is unavailable.

### Requirement: ALG-007 Current-view admission

When admitting a prepared deterministic operation, Selûne SHALL validate its profile-bound journal or re-evaluate the operation in the authoritative view before publication.

#### Scenario: Change the view or deferred condition

- **WHEN** a recorded operation result changes or a deferred condition expires before admission
- **THEN** reject the stale prepared result. A successful authoritative re-evaluation may publish only its own validated result.
- Compare rejection state, outputs, and publication with the serial reference.

#### Scenario: Recover an uncertain provider effect

- **WHEN** a prepared operation records a native provider request and loses its acknowledgment
- **THEN** reconcile the original request under provider policy. Journal replay does not authorize a second provider effect.

### Requirement: ALG-008 Trace conformance

When checking a protocol trace, Selûne SHALL validate its initialization witness, typed transitions, and declared observations under the pinned model and trace profile.

#### Scenario: Check a valid execution and an altered output

- **WHEN** a bounded runtime trace contains the expected rule and input but an altered claimed output
- **THEN** accept the valid trace and reject the altered observation at the first divergent step.

#### Scenario: Check an unsupported or invented transition

- **WHEN** a trace presents an invalid root, mismatched rule, or unsupported event
- **THEN** report a scoped refutation when the verifier can rule out the transition. Report unsupported or insufficient evidence when the checker cannot decide it.

### Requirement: ALG-009 Claim-scoped observations

When checking a protocol claim, Selûne SHALL retain claim-relevant observations from accepted, rejected, and unresolved attempts under the declared disclosure policy.

#### Scenario: Observe a rejected operation

- **WHEN** an attempt performs a claim-relevant query before rejecting
- **THEN** preserve the permitted observation while the protected committed state stays unchanged.
- Check that restricted observer records do not expose private inputs or unapproved trace fields.

#### Scenario: Detect a correlation-only difference

- **WHEN** two admitted histories have the same per-step observations in isolation but different joint distributions
- **THEN** the history observer or negative control detects the difference. Equality of marginals grants no history-equivalence verdict.

### Requirement: ALG-010 Contextual replacement and security claims

When accepting a protocol replacement or security claim, Selûne SHALL bind the evidence to a named interpretation, admitted contexts, observations, assumptions, and equivalence or advantage bound.

#### Scenario: Add a distinguishing context

- **WHEN** a replacement agrees in the base observation but an admitted context distinguishes it
- **THEN** reject the contextual replacement under that claim. Recheck the evidence when the context or effect-composition law changes.

#### Scenario: Require the real-to-ideal argument

- **WHEN** a claim relies on secure emulation or transfers ideal-world privacy to the real system
- **THEN** require the stated adversary and simulator relation. For privacy transfer, also require the ideal privacy premise after regrading or a proof of the stated closure condition.
- Record functional conformance and cryptographic proof as separate evidence.

### Requirement: seal.admit Independent encryption admission

When admitting two encryption jobs in parallel, the provider SHALL reject joint admission if the jobs resolve to the same key and nonce pair.

#### Scenario: Independent encryption admission

- **WHEN** two encryption jobs use different aliases for the same physical key and nonce
- **THEN** the provider denies joint admission and admits a physically independent pair.
- Acceptance controls. The set of admitted jobs contains at most one owner of each physical key and nonce pair. Include two aliases for the same pair in the state space.

### Requirement: seal.reserve Encryption nonce history

When reserving a nonce for a new encryption request, the provider SHALL reject any key and nonce pair it has already reserved.

#### Scenario: Encryption nonce history

- **WHEN** a new request seeks a previously reserved nonce after restart or key reimport
- **THEN** the provider rejects the duplicate physical reservation before encryption.
- Acceptance controls. Distinct request IDs never acquire the same key and nonce pair. Preserve the reservation history across recovery and key reimport.

### Requirement: sign.bind Authenticated signing package

When processing a signing package, the signer SHALL authorize a share only after authenticating the current attempt and validating the package against the authorized message, roster and stored commitment.

#### Scenario: Authenticated signing package

- **WHEN** a delayed package from another attempt arrives with a valid message shape
- **THEN** the signer rejects it and publishes no share. A package for the current authorized attempt can progress.
- Acceptance controls. Every issued share has the attempt and exact package accepted by the corresponding signer. Include a delayed valid package from a different attempt.

### Requirement: sign.recover Unresolved signing recovery

While the outcome of an earlier signing request is unresolved, the provider SHALL keep its nonce reservation unavailable for new signing requests.

#### Scenario: Unresolved signing recovery

- **WHEN** the provider restarts before or after recording a signing result
- **THEN** no new request consumes an unresolved nonce. The recorded result can be recovered for the bound request.
- Acceptance controls. No new signing request consumes a reservation with an unresolved prior outcome. Include recovery before and after the durable result.

### Requirement: pilot.reserve Reject reused signing nonce identities

When allocating a nonce for a new attempt, the provider SHALL reject an identity it has already reserved.

Scope. This requirement applies to the bounded signing fixture.

#### Scenario: Reject reused signing nonce identities

- **WHEN** a different alias requests a physical nonce already pending or spent
- **THEN** the fixture rejects the reservation and accepts an unused physical nonce.
- Acceptance controls. Exercise guard `freshNonce` in the pinned signing fixture.

### Requirement: pilot.publish Reserve before commitment disclosure

When publishing a commitment, the signer SHALL have a durable nonce reservation for the attempt.

Scope. This requirement applies to the bounded signing fixture.

#### Scenario: Reserve before commitment disclosure

- **WHEN** a signer tries to publish a commitment before reservation or repeats publication
- **THEN** the fixture rejects both invalid phase transitions. A current reservation permits the first publication.
- Acceptance controls. Exercise guard `durableReservation` in the pinned signing fixture.

### Requirement: pilot.bind Require the bound signing package

When starting signing, the signer SHALL accept only a package bound to its expected context, route, round and commitment.

Scope. This requirement applies to the bounded signing fixture.

#### Scenario: Require the bound signing package

- **WHEN** a package changes the suite, session, attempt, route, round, transcript or commitment
- **THEN** the fixture rejects the package and preserves the original committed state.
- Acceptance controls. Exercise guard `boundPackage` in the pinned signing fixture.

### Requirement: pilot.finish Complete the exact request once

When completing signing, the provider SHALL mark the reservation spent for the bound request before releasing a share.

Scope. This requirement applies to the bounded signing fixture.

#### Scenario: Complete the exact request once

- **WHEN** the provider receives a different completion, a valid completion and a duplicate in order
- **THEN** the different completion fails. The valid request reaches spent before exposing the share reference. The duplicate performs no effect.
- Acceptance controls. Exercise guard `boundRequest` in the pinned signing fixture.

### Requirement: pilot.recover Restore a pending request from the journal

When recovering unresolved signing, the signer SHALL restore the original request and keep its nonce unavailable for any new signing request.

Scope. This requirement applies to the bounded signing fixture.

#### Scenario: Restore a pending request from the journal

- **WHEN** a simulated signer crash discards the live request handle before completion
- **THEN** the signer restores the original request from the journal. New admission for that nonce fails. Quint detects a mutation that reopens the nonce.
- Acceptance controls. Exercise guard `storedRequest` in the pinned signing fixture.
