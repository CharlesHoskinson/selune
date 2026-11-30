# Selûne v0.3.0 implementation and verification tasks

## 1. Interfaces and evidence inputs

- [x] 1.1 Pin the provider, certificate, wire, codec, suite, and evidence interfaces. Record the supported target matrix.
- [x] 1.2 Assign shared manifest ownership. Publish contract fixtures before implementation packages depend on them.
- [x] 1.3 Bind each Dreamscape and vocabulary clause to its OpenSpec source and separate MARS obligations. Keep outstanding evidence open.
- [x] 1.4 Rebind the crypto obligations to the release source. Confirm exact statement equivalence with the existing MARS source clauses.

## 2. Dreamscape X.509 authority

- [x] 2.1 Implement the Master bootstrap and vault signer boundary. Verify one durable fingerprint under competing initialization and restart.
- [x] 2.2 Implement strict DER validation, chain and role checks, attenuation, and per-seat enrollment. Reject broader child authority and hostile inputs.
- [x] 2.3 Bind requests to possession, peer, challenge, target, and canonical arguments. Test approval consumption and retry reconciliation.
- [x] 2.4 Implement monotonic revocation, issuer recovery, and trust rotation. Test races at the publication boundary.

## 3. Dreamscape tenant runtime and migration

- [x] 3.1 Implement tenant-scoped effects, graph generations, pinned readers, resource ceilings, and verified SSD fallback.
- [x] 3.2 Implement leaf-bound leases, holder transfer, writer fencing, and scoped audit receipt lookup.
- [x] 3.3 Implement native bootstrap, genesis, and wire-version negotiation. Exercise the six-seat and ten-reader field fixtures.
- [x] 3.4 Verify a shadow migration of all four legacy workspace fixtures. Test every cutover boundary and denial of legacy mutations after activation.
- [x] 3.5 Model admission, revocation, publication, fencing, and recovery in Quint. Add crash, cross-UID isolation, and locked-vault integration tests.

## 4. Cryptographic foundation and execution

- [x] 4.1 Implement portable scalar kernels, canonical codecs, bounded native views, and typed providers. Validate four-target reference vectors.
- [x] 4.2 Implement metered Wasm validation and authenticated state publication. Check gas, traps, and exact commit outputs against the reference.
- [x] 4.3 Implement independent jobs and distributed session adapters. Run the encrypted-artifact and two-session acceptance scenarios.
- [x] 4.4 Implement ordered execution, ticket fencing, and worker budgets. Compare UTXO and account profiles with their serial references.
- [x] 4.5 Add deterministic fault replay and per-goal proof receipts. Reject stale receipts, empty goal inventories, and failed proof dependencies.

## 5. Algebraic protocol vocabulary

- [x] 5.1 Implement checked composition, explicit use policy, primitive registry resolution, and resolved effect admission.
- [x] 5.2 Implement bounded role projection and revision binding for EARS and Quint outputs. Check mismatched context and uncommunicated choice.
- [x] 5.3 Run the threshold-signing fixture with journal-only recovery. Require counterexamples for all three supported mutations.
- [x] 5.4 Reuse the checker for the encrypted-envelope scenario. Check alias contention, restart, and key reimport against the provider contract.
- [x] 5.5 Define the operational interpretation and current-view admission checks for each supported profile. Compare the evaluator, replay, and authoritative admission results.
- [x] 5.6 Qualify a rooted trace checker with independent output checks. Exercise invalid roots, altered outcomes, unsupported steps, and the first divergent event.
- [x] 5.7 Pin each claim's observation policy and context. Exercise non-commuting effects, failed-attempt observations, and correlation-only differences. Bind any replacement claim to its separate proof obligations.

## 6. Integrated release acceptance

- [x] 6.1 Check that old-holder work cannot publish after transfer while in-flight provider work remains charged until resolution.
- [x] 6.2 Check that each tenant observes a single graph generation under concurrent publication and mount loss.
- [ ] 6.3 Run native and cross-target admission checks on the exact candidate. Record release evidence and each open obligation.
