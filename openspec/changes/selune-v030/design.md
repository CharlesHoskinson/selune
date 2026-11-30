# Selûne v0.3.0 integration design

## Authority boundaries

Dreamscape resolves a tenant, workspace, and principal from validated authority. A session leaf binds a public key, namespace, operations, and limits. The daemon verifies the request's proof of possession against the peer, challenge, target, and canonical arguments. The commit guard rechecks current revocation, holder epoch, approval, and resource limits before publication. The Master signer stays outside the runtime service. [X.509 authority and request profiles](references/SOL-MULTITENANT-CA-DESIGN.md#2-certificate-and-request-wire-profiles)

The crypto provider owns key-use policy, the physical identity of a key or nonce, and the durable result of a request. A Dreamscape leaf lets its holder request an authorized Dreamscape effect. The crypto provider checks its own key and operation contract before executing that effect. The issuer and provider use separate policy and authority types. Share the pinned Ed25519 verification and canonical-byte contracts where they meet the X.509 profile. Keep strict DER chain, extension, role, and validity checks in the Dreamscape PKI profile. [Crypto foundation](specs/crypto-foundation/spec.md), [Dreamscape certificate authority](specs/dreamscape-certificate-authority/spec.md)

Certificates, leases, request digests, and provider requests have separate identities. A request already dispatched to a provider can remain uncertain after timeout or holder transfer. Reserve the original provider resources until the outcome is known or the recovery policy resolves it. The publication guard fences the old holder even while that work drains. A replacement writer obtains fresh delivery authority through recall and reconciles the original intent before publication. [Dreamscape tenant runtime](specs/dreamscape-tenant-runtime/spec.md)

## Protocol description and projections

Represent ordered boundaries and primitive declarations in MoonBit. Give each port a type, suite, domain, role, context, and use policy. `Seq` connects matching ordered boundaries. `Tensor` preserves component boundaries and exposes concurrent work for admission. Permit explicit copy and discard only under the port policy. Track one-use authority by identity through transfer, consumption, or retirement.

An elaborated description binds the exact primitive registry and selected profile. Resolve declared effects to physical resources before authorizing parallel execution. The provider checks aliasing, reservations, and conflicts under the live resource policy. The same resource identity follows a reimported key across handles and restarts.

A bounded session has declared roles, events, guards, effects, and terminal states. A participant that must react to a choice receives the choice before it acts. Recurrence crosses a modeled event or state boundary. Exact ports and named state transitions supply reviewable input for EARS and a finite Quint projection.

Bind each projection to a canonical description revision and its stable clause IDs. The prototype shares phase and guard declarations. MoonBit and Quint evaluate their predicates in their own state representations. Define independent observations for replay and negative controls. Record the adversary, setup, observed interface, and bound with each cryptographic security claim. [Vocabulary and academic attribution](../../../notes/12-protocol-vocabulary.md), [Prototype evidence](../../../out/category-protocols/pilot/README.md)

Give each profile an operational interpretation for the checked syntax. Define state, typed results, failure behavior, and effect laws. Require a correspondence statement for each evaluator or implementation. A rewrite that changes feedback, effect ordering, or correlation needs the law and assumptions of that interpretation.

Use separate evaluation and admission steps. Evaluation records a profile-bound journal and provisional result. Admission accepts the journal only after checking its recorded operations and deferred conditions in the authoritative view. It can also re-evaluate in that view. Provider effects stay bound to the original request and its own uncertainty policy.

Check a runtime or simulation trace from an authorized initial state or a verified checkpoint derived from it. Validate rule, input, state, and declared output. Report the first refuted step, or identify the unsupported condition that prevents a decision. A claim of completeness names the decidable fragment and the premises that make its step checker complete.

Keep a claim's allowed observations distinct from the durable commit journal. A failed attempt can still have an observable trace. Preserve the disclosure policy across whole histories and consider correlation between steps. Resource replacement uses its named contextual relation. Secure emulation adds a real-to-ideal simulator argument. Relational privacy transfer also checks the ideal privacy premise under regrading or the applicable closure premise. [Agda, ContractDSL, and Leios lineage](references/AGDA-CONTRACTDSL-LEIOS.md)

## Execution and release profiles

Independent jobs own their provider resource limits and outcomes. The encrypted-artifact registry exercises AEAD, recipient wrapping, release signing, and ciphertext commitments. Its provider tests include simultaneous aliases and a previously reserved nonce after key reimport.

Distributed sessions own authenticated route, transcript, and attempt state. Two concurrent sessions exercise delayed messages, participant restart, allowed dropout, and an uncertain provider result. The bounded signing prototype supplies fixtures for journal-based recovery and exact completion binding. Release acceptance uses authenticated transport and a real provider journal.

Ordered ledger transitions follow the input block order. Public preparation can run on bounded workers. The coordinator selects the authoritative outcome and charge at the cursor. The writer publishes the state, root, receipt commitment, and cursor atomically. Qualify UTXO and account profiles against their own serial references. Admit speculative execution after schedule parity, bounded resource use, and a measured workload benefit. [Three execution contracts](specs/crypto-execution/spec.md)

## Tenant format cutover

Prepare a verified shadow import of the v0.2.0 authority and map existing workspace IDs to `tenant:default`. Preserve workspace identity, graph contents, K15 anchors, staging registrations, and checkpoint history. Establish fresh brokers, issuer credentials, and session state. Activate the new durable format through one atomic pointer. After cutover, the X.509 profile governs mutations. The explicit v0.2.0 inspection mode is read-only.

Publish a successful graph update and its verified projection through one active generation. Pin each reader to one committed revision. If the registered RAM mount disappears after publication, serve that committed generation from SSD. Count pinned generations against tenant limits. [Migration and field-grounded acceptance](references/SOL-MULTITENANT-CA-DESIGN.md#5-ears-requirements-and-acceptance), [Field observations](references/FIELD-OBSERVATIONS-20261129.md)

## Evidence and source ownership

The integration owner pins provider interfaces, schema and resource limits before the implementation teams write shared artifacts. Each requirement ID identifies one statement in the delta. The release ledger binds those statements by UUID and exact EARS digest. It retains the original implementation row names for the v0.3.0 crypto clauses. [Release MARS ledger](MARS.md)

Keep model and implementation claims in distinct MARS rows. Bind native artifact, compiler, tool, and fixture evidence to the exact candidate. The finite ledger and signing results cover their respective fixtures. Production transport, native secret handling, crash durability, and cross-UID effects require production-path evidence. [Current crypto ledger](../../../mars/selune_crypto.mars), [Proof and cutover plan](references/SOL-MULTITENANT-CA-DESIGN.md#6-primitives-proof-obligations-and-delivery)
