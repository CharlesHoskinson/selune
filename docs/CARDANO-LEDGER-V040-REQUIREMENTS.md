# Cardano ledger requirements for v0.4.0 and later

This specification ships with Selûne v0.3.0. It defines the release gates for a production Cardano ledger built with Selûne and Silverfire.

## Release scope

Selûne v0.3.0 ships a demonstration Conway state transition system (STS) in `libs/cardano_ledger/`. It exercises `UTXO`, `UTXOW`, `CERTS`, `GOV`, `RATIFY`, `ENACT`, `EPOCH` and `BBODY`. It includes CIP-49 secp256k1 ECDSA verification, Safe Multicore prechecks through `selune_mcw` and a Haskell `ccall safe` CIP-49 binding. Its reported benchmark is 3,572 tx/s on 4,000-transaction fixtures. Benchmark verification requires a reproducible receipt with the host, worker count, workload and timed interval. [Conway workflow](CARDANO-CONWAY-WORKFLOW.md) · [Haskell binding](../bindings/haskell/src/Silverfire/Cardano/Cip49.hs)

The demonstration uses a metered script hook and domain-separated SHA-256 hashes for its internal transaction and script integrity identifiers. Its evidence covers the implemented rules, arithmetic kernels and bounded transition scenarios. The evidence lives in `spec/cardano_conway_proofs.lean`, `models/quint/cardano_conway.qnt`, `proofs/cardano/` and the Conway MARS module. [Demonstration codec](../libs/cardano_ledger/codec.mbt) · [Demonstration obligations](../openspec/changes/selune-cardano-ledger/obligations.mars)

The v0.4.0+ track targets production Conway and Dijkstra parity for the wire format, ledger transitions, epoch rewards, governance and Plutus evaluation. It includes Babbage wire compatibility and Babbage-to-Conway and Conway-to-Dijkstra boundary replay. The ledger consumes blocks and configuration from a Cardano node or fixtures. Peer networking, chain selection and block production are outside this specification. Praos cryptography supplies primitives for the node integration boundary.

A parity claim names the upstream pin, era, protocol version, network, supported targets and replay interval. Pin a nonempty scope per advertised claim at M1, require live interval evidence for every advertised live cell, and keep fixture-only Dijkstra evidence within its separately declared pre-activation scope. Dijkstra parity covers the rules and feature activation points in the selected Dijkstra baseline. The release records at M1 when each named network first has eligible Dijkstra blocks for testing and discloses any missing live eligibility.

## Requirement format and conformance contract

Each numbered item is a normative EARS statement. The identifier stays with the statement across revisions. `CL-REQ-019` remains reserved and unassigned. The binding records the canonical statement digest, upstream source, owning package and acceptance evidence. The traceability matrix assigns evidence owners and milestone gates.

A transition takes the era and protocol version, the pre-state, the signal and the applicable ledger environment. The environment includes network configuration, slot and epoch parameters, and the applicable protocol parameters. A successful transition returns the new state and any specified receipts. A rejected transition returns the corresponding typed predicate failures and retains the pre-state. Infrastructure failure is a separate outcome.

A reference result comes from the pinned upstream executable, specification or fixture identified in its receipt. State comparisons use the same pinned projection and byte encoding on both sides. A local state root is a reproducible commitment to that projection.

## 1. Upstream sources and conformance vectors

- **CL-REQ-001.** The conformance tool shall pin the Babbage, Conway and Dijkstra CDDL files and their resolved inputs from `IntersectMBO/cardano-ledger`.
- **CL-REQ-002.** The conformance tool shall pin the Conway and Dijkstra Agda specifications, imports and compiler version from `IntersectMBO/formal-ledger-specifications`.
- **CL-REQ-003.** The conformance tool shall pin the `cardano-ledger-conformance` source, runner build inputs, and vector corpus or deterministic vector generator.
- **CL-REQ-004.** The conformance tool shall verify each pinned file against a manifest that records its repository, full commit ID, path and SHA-256 digest.
- **CL-REQ-005.** If an input is missing or its digest differs, then the conformance tool shall fail before generating fixtures or running parity checks.
- **CL-REQ-006.** When an upstream pin changes, the conformance tool shall regenerate derived inputs directly from the verified sources and report semantic differences.
- **CL-REQ-007.** The conformance tool shall pin the Plutus, node, Cardano base cryptography and native library sources consumed by any parity check.
- **CL-REQ-008.** If pinned executable, formal and wire sources disagree, then the conformance tool shall block the affected scope until a recorded ruling names the governing source.
- **CL-REQ-009.** If a consumed factory receipt is missing, stale or mismatched, then the release gate shall block each dependent Cardano claim.

Record the generator version, command, seeds, dependencies and generated SHA-256 digests. Compare regenerated bytes in CI. Record the rule or version range governed by each entry. Include pinned `cardano-node`, Cardano base crypto, upstream Plutus and native library releases in the same manifest. Block the affected scope whenever pinned executable, formal and wire sources disagree until a recorded ruling names the governing source. Resolve factory handoff receipts by pinned operation ID, profile version and exact manifest digest, and block every dependent Cardano claim whenever a consumed receipt is missing, stale or mismatched.

Source paths for pin selection. [Babbage CDDL](https://github.com/IntersectMBO/cardano-ledger/tree/master/eras/babbage/impl/cddl/data) · [Conway CDDL](https://github.com/IntersectMBO/cardano-ledger/tree/master/eras/conway/impl/cddl/data) · [Dijkstra CDDL](https://github.com/IntersectMBO/cardano-ledger/tree/master/eras/dijkstra/impl/cddl/data) · [Agda ledger rules](https://github.com/IntersectMBO/formal-ledger-specifications/tree/master/src/Ledger) · [Conformance package](https://github.com/IntersectMBO/cardano-ledger/tree/master/libs/cardano-ledger-conformance)

## 2. Babbage, Conway, and Dijkstra CBOR

- **CL-REQ-010.** When decoding a wire object, the codec shall enforce the pinned CDDL and decoder rules for its era and protocol version.
- **CL-REQ-011.** When reading a set or an indefinite-length item, the codec shall apply the pinned rules for tag `258`, lengths, duplicates and termination.
- **CL-REQ-012.** When accepting a wire object, the codec shall retain the original byte spans required by ledger hash preimages.
- **CL-REQ-013.** When deriving a transaction ID, the codec shall compute BLAKE2b-256 over the corresponding original transaction body bytes.
- **CL-REQ-014.** When deriving `script_data_hash`, the codec shall reproduce the pinned preimage for redeemers, datums and the applicable language views.
- **CL-REQ-015.** When encoding newly constructed objects, the codec shall emit the pinned era's reference encoding.
- **CL-REQ-016.** If decoding fails or exceeds a configured resource limit, then the codec shall return a typed error before exposing a partial object.
- **CL-REQ-017.** The conformance runner shall compare acceptance, output bytes and hash preimages against upstream across every supported era and version branch.
- **CL-REQ-018.** The codec shall accept every object that is valid under the pinned protocol limits of the claimed scope.

Apply RFC 8949 syntax and the pinned ledger's acceptance policy. Check duplicate map keys and set entries under the applicable rules. Cover historical tag and length forms, illegal breaks, invalid lengths, truncated inputs and trailing bytes. Verify limits before allocation, including input size, nesting depth, collection size and work. Publish the decoder envelope and test each limit at its boundary and one unit beyond. The production envelope shall admit every protocol-valid object in the claimed scope. Report local resource exhaustion separately from an upstream predicate failure.

Retain the original datum and redeemer encoding where the upstream rule uses it. Generate language-view bytes from the pinned cost-model parameters and version-specific encoding rules. Test accepted alternate encodings with identical decoded values and distinct hash preimages. Include the pinned rules for auxiliary data, native and Plutus script hashes, and block-body commitments in the comparison. [RFC 8949](https://www.rfc-editor.org/rfc/rfc8949.html)

## 3. Ledger transitions and rewards

- **CL-REQ-020.** When a slot advances, the ledger shall execute `TICK`, `NEWEPOCH` and `EPOCH` in the order specified by the active era.
- **CL-REQ-021.** When the active era updates stake snapshots, the ledger shall derive and rotate `Mark`, `Set` and `Go` from the specified ledger state.
- **CL-REQ-022.** When a reward update is due, `RUPD` shall compute the pinned pool and member rewards, pot transfers and rounding.
- **CL-REQ-023.** While a reward computation is in progress, the `PULSER` shall resume from its persisted cursor and produce the reference reward update.
- **CL-REQ-024.** The ledger shall conserve lovelace across Treasury, Reserves, Fees, Deposits, UTxO, Rewards and every other lovelace pot in the active era.
- **CL-REQ-025.** When applying a transaction, the ledger shall execute the active `LEDGER`, `UTXOW`, `UTXO`, `CERTS` and `GOV` predicates in reference order.
- **CL-REQ-026.** When `UTXOS` settles a phase-2 result, the ledger shall enforce validity-tag agreement and commit exactly the reference state changes.
- **CL-REQ-027.** When ratification runs, `RATIFY` shall apply the active proposal ordering, lineage, thresholds, voting eligibility and delaying-action rules.
- **CL-REQ-028.** When a governance action enters, expires or takes effect, the ledger shall apply the reference `GOV`, `RATIFY` and `ENACT` effects.
- **CL-REQ-029.** When crossing an era boundary, the ledger shall execute every active era translation in the pinned rule set.
- **CL-REQ-068.** When applying a block, the ledger shall execute every active block predicate in the pinned rule set.

Test skipped slots, empty epochs, snapshot rotation, pool retirement, reward eligibility, and exact fee and deposit settlement. Cover reward partitions, rounding residues and unregistered reward accounts. Restart the pulser from every cursor in the boundary fixtures. Compare the final reward update across pulse sizes and reference completion. Check conservation with widened arithmetic at transaction, block and epoch boundaries. Include any separate donation pot, with the applicable transfer to Treasury counted once.

Cover certificates, withdrawals, multi-asset mint and burn, reference inputs, collateral limits, total collateral and collateral return indexing. On a permitted phase-2 failure, compare the collateral-only changes and untouched spend, certificate and governance state. Test failed phase-1 predicates, both validity-tag mismatch directions and script budget exhaustion. Compare transaction order, block limits, rollback and error precedence.

Governance fixtures cover the Constitution and its Guardrails script, DRep expiry and dormancy, Constitutional Committee terms and quorum, and stake pool operator votes. Cover abstention, no-confidence treatment, threshold arithmetic, proposal pruning and deposit refunds. Derive Dijkstra additions and activation conditions from the pinned rule inventory. [Conway rules](https://github.com/IntersectMBO/cardano-ledger/tree/master/eras/conway/impl/src/Cardano/Ledger/Conway/Rules) · [Dijkstra rules](https://github.com/IntersectMBO/cardano-ledger/tree/master/eras/dijkstra/impl/src/Cardano/Ledger/Dijkstra/Rules)

## 4. Plutus V1, V2, and V3

- **CL-REQ-030.** When loading a Plutus program, the pure-MoonBit parser shall decode its Flat-encoded Untyped Plutus Core (UPLC) under the active version rules.
- **CL-REQ-031.** When evaluating UPLC, the pure-MoonBit CEK machine shall reproduce the reference result, failure and execution units for Plutus V1, V2 and V3.
- **CL-REQ-032.** When a script purpose requires a context, the ledger shall translate inputs into the exact `ScriptContext` representation for the selected Plutus version.
- **CL-REQ-033.** When selecting a cost model, the evaluator shall use the parameter ordering and builtin semantics active at the transaction's protocol version.
- **CL-REQ-034.** While evaluating CEK steps and builtins, the evaluator shall enforce the reference CPU and memory ExUnits accounting and exhaustion rules.
- **CL-REQ-035.** When executing phase 2 in parallel, the ledger shall send immutable, versioned script jobs to isolated `selune_mcw` workers.
- **CL-REQ-036.** When committing a parallel result, the ledger shall reproduce the serial state and receipt bytes in canonical ledger order.
- **CL-REQ-037.** If worker execution fails, is cancelled or returns a stale verdict, then the ledger shall discard that verdict and leave the canonical pre-state unchanged.
- **CL-REQ-038.** The conformance runner shall compare serialized contexts, evaluator outcomes and ExUnits against pinned upstream Plutus for each active language and protocol version.
- **CL-REQ-039.** If a worker verdict is discarded, then the ledger shall preserve the canonical pre-state, obtain that verdict by serial evaluation when the caller still authorizes the work, return a typed cancellation when the caller withdraws the work, and shall not treat a worker fault as a script failure.

CEK refers to the control, environment and continuation of the evaluator. Compare parser rejection, script-purpose tags, argument order and arity, language-specific translation errors, builtin activation, and exact CPU and memory boundary cases. Compare both the transaction and block execution limits where applicable. [Upstream Plutus](https://github.com/IntersectMBO/plutus)

Bind each worker job and verdict to the block and transaction position, script purpose, complete input digest, version and budget. Recheck inputs against the canonical transaction pre-state. When a worker verdict is discarded, leave the canonical pre-state unchanged; limit mandatory serial recovery to work the caller still authorizes, return a typed cancellation on withdrawn work, and keep worker infrastructure faults distinct from phase-2 script failures. Account for outputs or governance state created by earlier transactions in the block. Test worker loss, cancellation, duplicate verdicts and out-of-order completion. Enforce worker lifetime through EOF on an owned endpoint, parent-identity verification and confirmed teardown within a manifest-defined deadline rather than thread-scoped `PR_SET_PDEATHSIG`. A retry starts from the same committed state.

## 5. Silverfire cryptographic primitives and integration

- **CL-REQ-040.** When verifying CIP-49 Schnorr signatures, Silverfire shall enforce BIP-340 x-only key and signature rules with the pinned Plutus error semantics.
- **CL-REQ-041.** When performing BLS12-381 operations, Silverfire shall implement the required G1 and G2 codecs, subgroup checks, group arithmetic and hash-to-curve.
- **CL-REQ-042.** When computing BLS12-381 pairings or multi-scalar multiplication (MSM), Silverfire shall match the reference Miller loop, final exponentiation, pairing checks and MSM results.
- **CL-REQ-043.** When hashing ledger data or evaluating hash builtins, Silverfire shall return the reference BLAKE2b-224, BLAKE2b-256 and Keccak-256 digests.
- **CL-REQ-044.** When proving or verifying Praos VRF outputs, Silverfire shall implement the Cardano `ECVRF-ED25519-SHA512-Elligator2` construction version, proof encoding and exact proof length fixed at M1 from the pinned Cardano base implementation and vectors.
- **CL-REQ-045.** When using Sum6 or Sum7 KES keys, Silverfire shall enforce the pinned period bounds and forward-secure key evolution.
- **CL-REQ-046.** The Silverfire release gate shall require evidence for all applicable gates `CAG-01..CAG-36` on the exact shipped artifacts.
- **CL-REQ-047.** Where a native cryptographic call handles secrets, Silverfire shall use a guarded custody arena whose pages no child process inherits and verified zeroization, qualified per advertised target or returning a typed unsupported result.
- **CL-REQ-048.** Where a shipped cryptographic path requires constant time, Silverfire shall provide implementation proofs, timing receipts and disassembly showing zero variable-time division.
- **CL-REQ-049.** Where Silverfire exports a supported operation, its C11, C++20, Rust, TypeScript and Haskell interfaces shall preserve the same profile semantics.

Test Schnorr success, signature mismatch, malformed length and invalid x-only keys against the pinned builtin. Preserve existing CIP-49 ECDSA behavior. For BLS12-381, cover noncanonical encodings, subgroup rejection, infinity as specified per operation and domain separation. Keep MSM available as a Silverfire primitive. Expose it through Plutus only at an activation point present in the pinned ledger and cost model. [CIP-49](https://github.com/cardano-foundation/CIPs/tree/master/CIP-0049) · [CIP-381](https://github.com/cardano-foundation/CIPs/tree/master/CIP-0381) · [MSM proposal](https://github.com/cardano-foundation/CIPs/tree/master/CIP-0133)

Read the pinned Cardano base VRF implementation and vectors at M1 before assigning a numeric proof length or choosing standard versus batch-compatible profiles, and match the pinned proof encoding, domain separation and output derivation. Pin the KES construction, operational period count and wire encoding for each supported profile. Test evolution, signing, verification and the final period. Zeroize superseded keys and temporary secret state on normal and error paths. Keep Linux `MADV_DONTFORK` verification on Linux targets; require equivalent process-inheritance and wipe evidence for the actual execution path on any other advertised target, or return a typed unsupported result. Administrative substitution of a backend grants no qualification credit. Map `CAG-01..CAG-36` applicability against the checklist at M1 and verify shipped artifacts at M6. [Cardano base crypto](https://github.com/IntersectMBO/cardano-base) · [Crypto hard-gate checklist](crypto-assurance/crypto-hard-gate-checklist.json)

Run `dudect` on native aarch64 and x86_64, both idle and under 16-worker load. Use the checklist limits and a sensitive positive control. Bind LLVM-IR constant-time evidence and Lean 4 `bv_decide` results to implementation artifacts through `libs/formal_bridge`. Compare architecture-specific disassembly on secret-processing paths. Record the supported capability and custody limits for each target.

Test ABI versions, byte layouts, ownership, status mapping and cancellation across all five language interfaces. Exercise verification through Safe Multicore `selune_mcw` with public inputs and no custody privileges. Compare worker counts 1 through 16 against serial outcomes. Require confirmed worker exit before releasing shared job resources.

## 6. Differential conformance and node replay

- **CL-REQ-050.** The differential runner shall run the pinned `cardano-ledger-conformance` suite and record the upstream outcome and local outcome for each vector.
- **CL-REQ-051.** When importing a node snapshot, the replay runner shall verify network, genesis, chain point, era, snapshot digest and reference tool identity.
- **CL-REQ-052.** Where an eligible live interval exists for a network and era cell in the nonempty M1 scope, the replay runner shall process pinned `cardano-node` snapshots and contiguous block ranges from preview, preprod and mainnet and record any fixture-only or missing live eligibility at M1.
- **CL-REQ-053.** After each accepted replay block, the replay runner shall compare UTxO roots, reward pots, governance state and the remaining ledger state byte for byte.
- **CL-REQ-054.** When a conformance vector is rejected, the differential runner shall compare typed predicate constructors, nesting, order and canonical payload bytes against upstream.
- **CL-REQ-055.** When replay resumes or rolls back, the replay runner shall reproduce the reference chain point and state for the selected branch.
- **CL-REQ-056.** If a difference occurs, then the differential runner shall retain the first divergent signal, pre-state, expected result and actual result.
- **CL-REQ-057.** When a production parity claim is evaluated, the release gate shall require complete coverage of its pinned era, version, network and target matrix.
- **CL-REQ-058.** The release gate shall evaluate a nonempty parity matrix pinned at M1 per advertised claim, fail any advertised era, version, network or target that has no admissible cell, require live interval evidence for each advertised live cell, and admit fixture-only Dijkstra evidence only within its separately declared pre-activation scope.
- **CL-REQ-059.** The replay runner shall define its state projection over the consensus ledger state fields admitted by the pinned upstream serializer, ensure that a change to any field in that scope changes the projected bytes, record each excluded derived, index or cache field with its rationale, and pass field-sensitivity controls before any byte-parity claim.

Manifest each interval with its start and end chain points, reference build and configuration digests, snapshot digest and block data digests. Pin a nonempty scope per advertised claim at M1 so an eligibility qualifier cannot admit an empty claim. Select intervals that exercise epoch transitions, governance transitions and era boundaries available on each network. Require live interval evidence for every advertised live network and era cell, disclose missing live eligibility at M1, and confine fixture-only Dijkstra evidence to its separately declared pre-activation scope. [Cardano node](https://github.com/IntersectMBO/cardano-node)

Define a versioned projection over the consensus ledger state fields admitted by the pinned upstream serializer for both engines. Require every field in that scope to affect the projected bytes, record derived, index or cache fields excluded from the projection with their rationale, and pass field-sensitivity controls before any byte-parity claim. Compute the UTxO root with the same key order, value bytes and commitment algorithm on both sides. Export the upstream UTxO to compute its root when the node supplies no native root. Compare full state projections at snapshot, restart and rollback boundaries. Supplement valid-chain replay with invalid transactions and blocks from the pinned suite and targeted fixtures. Infrastructure errors remain typed and separate from predicate failures.

## 7. Formal assurance and release governance

- **CL-REQ-060.** The MARS 1.0 requirements ledger shall bind every EARS statement to a stable requirement UID and its canonical statement digest.
- **CL-REQ-061.** Where an obligation depends on executable code, its MARS row shall bind the shipped implementation through a fresh `code_pin`.
- **CL-REQ-062.** Where a proof depends on a critical premise, its MARS obligation shall require a non-vacuity witness and a decisive `drop` negative control.
- **CL-REQ-063.** The implementation verification gate shall require the pinned proof lanes `lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline` and `saw` for their assigned obligations.
- **CL-REQ-064.** The formal verification gate shall require Lean 4 theorem checks, Quint invariant and mutant checks, and direct proofs of the shipped MoonBit kernels.
- **CL-REQ-065.** When admitting an implementation proof receipt, the release gate shall verify its live artifacts and tool provenance through `./bin/selune formal`.
- **CL-REQ-066.** When a ledger engineering session starts, the engineering workflow shall initialize Selûne Warden and schedule read-only audit ticks every five minutes.
- **CL-REQ-067.** When a production release candidate enters review, the release gate shall apply three-family Tier `T3` bounded audit to the pinned candidate.

Store EARS clauses in the v0.4.0 requirements registry with stable UIDs. Use `covers` with the `sha256-ears-utf8-v1` digest. Pin the code symbol, source digest and separately the build artifacts used by each proof. Run `./bin/selune mars check <module> --fresh` and the fresh MARS audit and coverage checks. Require complete coverage and zero stale bindings.

Assign one primary evidence lane per obligation. Use `lean_bv_decide` for bit-vector identities and `llvm_ct_smt` for LLVM-IR constant-time checks. Use `cbmc` for native safety and bounded execution, and `binsec_rel` for relational binary checks. Use `cryptoline` for arithmetic refinement and `saw` for symbolic implementation equivalence.

Verify receipts with `./bin/selune formal verify --manifest <manifest> <receipt>`, which refuses to run without a manifest. Add `--replay` only to re-execute the proofs live. Record the artifact, toolchain, property, assumptions and bounds. Check direct `moon prove` contracts under the default and machine-int preludes. Retain the executable MARS axiom-declaration ban, require a pinned Lean 4 theorem-cone audit against the recorded lane allowlist (`propext`, `Classical.choice`, `Quot.sound`) with zero `sorry`, and review compiler-trust dependencies separately before assigning kernel-level credit. Require each declared Quint mutant to fail its named invariant with a reachable witness.

Use the evidence vocabulary `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled` and `tool-error`. Admit `proved` for proof gates and `passed` for run gates within their declared scope. Keep bounded, empirical, deductive and kernel-checked evidence at their recorded levels. Record assumptions and any scope they exclude.

Run `./bin/selune warden init` and schedule `./bin/selune warden tick --json`. Escalate every `CRITICAL` or `HIGH` finding. Require `./bin/selune warden gate` to pass before freezing the candidate. [Warden package](../libs/warden/) · [Formal bridge](../libs/formal_bridge/)

Pin the candidate tree, diff digest, audit policy and gate receipts. Use two independent review families and reserve a third disjoint family for blinded arbitration. Use the default three-round Tier `T3` cap. After discovery, admit only verified fix failures, fix-hunk regressions and late findings with a verified machine reproducer. Deduplicate finding roots under the protocol. At the cap, use the single permitted arbitration and any authorized receipt-only recheck. Close deterministic hard blocks with verified fixes before release. [Bounded audit protocol](audit-governance/BOUNDED-AUDIT-PROTOCOL.md)

## Traceability matrix

Package and proof paths in the matrix are release targets. Paths introduced by this track are marked **planned**. The planned MARS module is `openspec/changes/selune-cardano-ledger-v040/obligations.mars`. All groups bind their evidence there.

| Requirement IDs | MoonBit package paths | Proof or reference artifacts | Objective gate |
| --- | --- | --- | --- |
| CL-REQ-001–009 | `libs/cardano_ledger/conformance` **planned** | Upstream CDDL, Agda, Plutus, node, Cardano base crypto, native library and conformance manifests, CFP-021 factory handoff manifest, MARS source rows | M1. Verify every manifest entry, reproduce derived fixtures byte for byte, reject altered artifacts and block unresolved source disagreements. M4/M6 blocks claims on missing, stale or mismatched factory receipts. |
| CL-REQ-010–018 | `libs/cardano_ledger/wire` **planned**, `libs/crypto_codec` | `proofs/cardano/wire_kernels.mbt` **planned**, upstream wire vectors | M2. Match every wire fixture and hash preimage. Accept every object valid under pinned protocol limits and pass all resource limit cases. |
| CL-REQ-020–029, CL-REQ-068 | `libs/cardano_ledger`, `libs/cardano_ledger/kernels`, `libs/cardano_ledger/rewards` **planned** | `spec/cardano_conway_proofs.lean`, `spec/cardano_ledger_v040_proofs.lean` **planned**, `proofs/cardano/conway_kernels.mbt`, `proofs/cardano/reward_kernels.mbt` **planned**, `models/quint/cardano_ledger_v040.qnt` **planned** | M3. Match reference transitions, era translations, block predicates and complete rewards with supplied phase-2 verdicts. M5 verifies integrated phase 2. |
| CL-REQ-030–039 | `libs/cardano_ledger/uplc` **planned**, `libs/cardano_ledger`, `libs/silverfire_mt/cmd/selune_mcw` | `proofs/cardano/uplc_budget_kernels.mbt` **planned**, `models/quint/cardano_ledger_v040.qnt` **planned**, upstream Plutus vectors | M4. Match contexts, evaluator outputs, and ExUnits. Match serial receipts under all worker schedules, recover authorized work serially, return typed cancellation on withdrawn work and preserve canonical pre-state. |
| CL-REQ-040–049 | `libs/crypto_ecdsa/schnorr`, `libs/crypto_curve/bls12381`, `libs/crypto_execution/praos` **planned**. Existing `libs/crypto_ecdsa`, `libs/crypto_codec`, `libs/crypto_field`, `libs/crypto_custody`, `libs/crypto_ffi`, and `libs/silverfire_mt`. | `spec/silverfire_field_bv_proofs.lean`, `spec/silverfire_cardano_primitives_proofs.lean` **planned**, formal bridge and CAG receipts | M4. Pass primitive and ABI parity, target-qualified custody and constant-time checks with M1-pinned Praos VRF profiles. M6 verifies CAG evidence for the release artifacts. |
| CL-REQ-050–059 | `libs/cardano_ledger/conformance` and `libs/cardano_ledger/replay` **planned**, `libs/crypto_store` | `proofs/cardano/replay_projection_kernels.mbt` **planned**, reference node snapshot and block manifests, field-sensitivity and coverage receipts | M5. Pass field-sensitivity projection controls and match every result in the nonempty M1 parity matrix with zero unresolved differences. |
| CL-REQ-060–067 | `libs/mars`, `libs/formal_bridge`, `libs/warden`, `libs/policy` | v0.4.0 MARS module, `spec/ProofAudit.lean`, `models/quint/`, `proofs/cardano/`, `libs/policy/proofs/audit_termination_proofs.mbt` | M1 binds requirements and defines evidence policies. M6 requires fresh receipts, complete coverage, and a closed T3 gate. |

## Milestones

### M1 — Pin the specification and conformance oracle

Freeze the upstream source manifest (including Plutus, node, Cardano base crypto and native libraries), era and version inventory, nonempty parity matrix, Praos ECVRF construction version and proof length from pinned Cardano base sources, Dijkstra pre-activation scope, vector generation procedure and requirement UIDs. Establish the release evidence policy before implementation.

Exit when all manifest digests verify, repeat generation yields the same bytes, a changed input fails verification and unresolved source disagreements block the affected scope. Every requirement has a source or engineering rationale, an owning package and a declared evidence gate.

### M2 — Replace the showcase wire format

Implement era dispatch, wire typing, canonical output, raw-span hashing, protocol-valid decoder envelopes and decoder resource limits.

Exit when Babbage, Conway and Dijkstra wire vectors match the reference. Every supported encoding, protocol-valid envelope and rejection branch has coverage. The size, nesting and work limit tests pass without partial results.

### M3 — Complete the serial ledger and epoch engine

Implement the pinned transitions, era translations (`CL-REQ-029`), block predicates (`CL-REQ-068`), snapshots, pulser, reward settlement and governance. Exercise the phase-2 settlement boundary with reference verdicts.

Exit when serial STS fixtures match the reference state and predicate failures. Conservation and threshold proofs pass. Every pulser restart fixture produces the expected rewards, and every declared transition mutant fails its invariant.

### M4 — Integrate Plutus, Silverfire, and Safe Multicore

Deliver the pure-MoonBit CEK machine, versioned contexts and costs, and the Silverfire primitives. Route phase-2 checks through the isolated worker path with serial recovery for authorized work and typed cancellation for withdrawn work.

Exit when V1, V2 and V3 fixtures match the reference contexts, outcomes and budgets. The five interfaces pass conformance. Serial and parallel runs produce identical state and receipt bytes under the required worker schedules and injected failures, leaving canonical pre-state unchanged on discards and cancellations. Primitive, target-qualified custody and constant-time checks pass, and missing, stale or mismatched factory receipts block dependent claims.

### M5 — Demonstrate differential and live replay parity

Run the pinned conformance suite and replay the manifest intervals from preview, preprod and mainnet for every eligible live cell in the nonempty M1 scope. Exercise checkpoint restart, fork rollback, field-sensitive state projection controls and every era boundary in the release claim.

Exit when field-sensitivity controls pass, every required cell in the nonempty M1 parity matrix has an admissible receipt and zero differences, live cells have live interval evidence, and fixture-only Dijkstra evidence stays within its separately declared pre-activation scope. Bit-identical state projections and invalid-vector predicate failures are part of the result. Record the claimed intervals and the tested activation boundaries.

### M6 — Freeze the release candidate

Pin the candidate tree, dependencies, binaries and replay inputs. Verify all formal, cryptographic, conformance, Warden and audit receipts against that candidate before the release freeze.

Exit when every required gate records `proved` or `passed` as applicable. The MARS module has complete fresh coverage, every mandatory negative control is decisive and all applicable CAG gates pass. Warden passes and the three-family Tier `T3` audit reaches an accepted terminal state with zero open hard blocks.

```mermaid
flowchart LR
    M1["M1 Pin sources and vectors"] --> M2["M2 Cardano wire codec"]
    M2 --> M3["M3 Serial STS and rewards"]
    M2 --> M4["M4 Plutus and Silverfire"]
    M3 --> M5["M5 Differential and node replay"]
    M4 --> M5
    M5 --> M6["M6 Audit and release freeze"]
```
