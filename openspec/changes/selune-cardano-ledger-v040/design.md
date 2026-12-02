# Production Cardano ledger design

## Candidate and oracle identity

Create a conformance manifest for exact CDDL, Agda, node, Cardano base crypto, Plutus and conformance build inputs. Bind each entry to repository, full commit, resolved path and SHA-256. Record compiler and runner digests, generation commands, seeds, activated rules and fixture output digests. Regenerate derived fixtures from verified inputs. Escalate disagreements among pinned executable, formal and wire sources before accepting the affected scope.

Use the transition key `(era, protocol version, network configuration, slot, epoch, protocol parameters)` with a pre-state and signal. Return a committed post-state and receipts, a typed predicate failure with the unchanged pre-state, or a separate infrastructure outcome. Include the rule-order trace where the reference exposes failure precedence.

## Era baseline

| Era | Scope | Activation evidence |
| --- | --- | --- |
| Babbage | Wire compatibility and Babbage-to-Conway translation | M1 pins the wire era/version inventory and M5 qualifies the declared boundary. |
| Conway | Production rule parity and declared live replay cells | Pin commit, protocol version, network and contiguous eligible intervals at M1. |
| Dijkstra | Fixture-only pre-activation baseline initially | At M1 pin commit, version and feature activation map. Live parity requires an eligible interval and an accepted release claim. |

Return a typed unsupported outcome for a rule or script language outside the numbered scope. The M1 inventory must identify available vectors, missing eligible live cells and the owner of any source-rule ruling.

## Codec, state and CEK boundaries

The symbols below refer to repository commit b9f1905da7d28e076a98a0fca86a916474141c9c. Candidate receipt manifests bind current shipped symbols separately.

| Boundary | Existing repository anchor | Planned production contract |
| --- | --- | --- |
| Wire decoding and hashing | `libs/cardano_ledger/codec.mbt:349` `decode_cbor_exact` and `:700` `compute_tx_id` | Add era/version dispatch and a bounded decoder. Retain original body, datum, redeemer and auxiliary spans where the reference uses them. Emit upstream encoding for new objects. Qualify hash preimages as well as digests. |
| Serial rules | `libs/cardano_ledger/ledger.mbt:32` `apply_ledger`, `bbody_exec.mbt:232` `apply_bbody` and `ratify_enact_epoch.mbt:916` `apply_epoch` | Extend rule inventory and typed failures. Evaluate governance thresholds by exact rational comparison. Use widened checked arithmetic for pot conservation. |
| Rewards | `libs/cardano_ledger/kernels/conway_kernels.mbt` and `proofs/cardano/conway_kernels.mbt` | Store the active reward input identity, cursor and partial update. Restart from any fixture cursor. Apply the reference rounding and settlement exactly once. |
| Script evaluation | `libs/cardano_cek/flat_decode.mbt:707` `decode_flat_program_strict` and `machine.mbt:741` `eval_program_for_version` | Reuse the CEK package. Qualify context translation, ordered cost parameters, builtin activation, CPU and memory ExUnits and failure behavior. |
| Public worker boundary | `libs/cardano_ledger/conway_multicore.mbt:1292` `apply_bbody_multicore` and `libs/silverfire_mt/cmd/selune_mcw/main.mbt:38` | Version script jobs and reply frames with block and transaction position, script purpose, full input identity, version and budget. Require public-only inputs. |
| Reference projections | `libs/cardano_ledger/bbody_exec.mbt:21` `epoch_state_smt` | Define a versioned projection and exact key order, value and commitment encoding. Project both engines with the same code or independently verified equivalent encoders. |

Check input size, nesting, collection counts and work before allocation. Publish an envelope that admits every protocol-valid object in the claimed scope. Compare alternate accepted inputs with the same decoded value and distinct preimages. Check transaction, script data, auxiliary data and block-body hashes under the pinned rules. Keep decoder exhaustion distinct from a ledger predicate failure.

Test fee, deposit, withdrawal, mint, burn, collateral and Treasury settlement with reference state projections. Test both validity-tag mismatch directions. Apply only reference collateral changes on a permitted phase-2 failure. The governance test set covers Constitution and Guardrails, DRep dormancy and expiry, committee terms, abstention, quorum, pool votes, lineage, delay and pruning.

Workers may complete in any order. The serial coordinator owns commit and checks each verdict against the canonical pre-state. If a dependency changed, request serial evaluation. Discard a stale, duplicate, failed or cancelled reply. Keep worker infrastructure failures distinct from script failures. In fixture coverage use up to three worker slots, four transactions and 20 transitions. Run the completion-order commit, stale verdict, worker-fault-as-script-failure and duplicate commit mutants. Implementation replay covers worker counts 1 through 16. Require a manifest-defined deadline for cancellation and teardown. If exit is unconfirmed, fence resources and return infrastructure failure.

## Factory handoff for CL-REQ-040–049

Consume CFP-021 activation record factory-activation-manifest/v1 by operation ID, profile version and SHA-256 of its exact bytes. M4 binds candidate artifacts. M6 rebinds shipped artifacts and verifies every required receipt. Missing, stale or mismatched records block the dependent claim. This ID and receipt contract survives change archive moves.

| Cardano scope | Operation or receipt ID | Qualification owner and local check |
| --- | --- | --- |
| CL-REQ-031/032 and witnesses | Ed25519.Verify | Factory CFP-007 supplies reusable profiles. Cardano owns pinned consensus vectors, witness semantics and builtin acceptance. |
| CL-REQ-040 and existing CIP-49 | Schnorr.BIP340.Verify, ECDSA.CIP49.Verify | Silverfire ECDSA and hardening own the primitive. Cardano checks x-only errors, statuses and existing ECDSA parity. |
| CL-REQ-041–042 | BLS12-381.G1G2, BLS12-381.PairingAndMSM | CFP-008 owns operation qualification. Cardano checks codecs, domain, subgroup and infinity policy and staged activation. A public MSM operation does not imply an activated builtin. |
| CL-REQ-031/043 | Hash.BLAKE2b224, Hash.BLAKE2b256, Hash.Keccak256, Hash.SHA2-256, Hash.SHA3-256, other pinned active hash IDs | Cardano owns preimages, output bytes, routing and activation. CFP-005 binds SHA-512, SHA-3 and SHAKE dependency records where used. |
| CL-REQ-044–045 | Praos.ECVRF, Praos.KES.Sum6Sum7 | Cardano owns exact Cardano base profiles and their qualification. The factory supplies reusable arithmetic and custody hooks. Check node-boundary profile bytes, period bounds and key-lifecycle receipts separately from block replay. |
| CL-REQ-046–048 | CAG.Applicability, Custody.GuardedNative, CT.QualifiedPaths | The implementation owner produces scoped native evidence. The factory exports applicable receipts. At M1 pin the CAG applicability map and cite the factory rule for every exclusion. At M6 verify shipped identity. |
| CL-REQ-049 | ABI.C11, ABI.CPP20, ABI.Rust, ABI.TypeScript, ABI.Haskell | The factory exports the versioned capability and receipt contract. Each binding reports a typed unsupported result for a profile it lacks. Cardano tests equal semantics where operations are supported. |

Existing entry points include `libs/crypto_ecdsa/schnorr.mbt:559` `verify_secp256k1_schnorr_cip49`, the builtin dispatcher at `libs/cardano_cek/builtins.mbt:1248` and digest helpers in `libs/cardano_cek/crypto_hashes.mbt:175` and `:276`. Existing symbols provide integration starting points. Profile support and release status come from the factory evidence. Use `bindings/haskell/src/Silverfire/Cardano/Cip49.hs` as an existing binding reference.

The handoff record contains the operation ID, profile and versions, API contract, target and binary identity, oracle digest, applicability rules and bound receipt IDs. Cardano owns the network activation mapping, typed failure behavior and end-to-end receipts. It does not mint a second qualification record for the same primitive implementation.

## Replay and assurance

Manifest each interval with start and end chain points, configuration and genesis identities, snapshot and block digests and reference executable identity. Compare byte-for-byte state projections after each accepted block. Compute the same UTxO commitment from both projections even when the upstream tool supplies only UTxO entries. Keep the first divergent signal, pre-state and both results. Supplement replay with negative vectors. Exercise restart and rollback on two branches. Pin the upstream snapshot exporter and its state serialization schema. Test projection sensitivity by perturbing each field in its serialized scope and rejecting a projection that omits a field.

Bind all requirement UIDs and exact statement digests in MARS. The draft marks each proof or run gate blocked pending candidate artifacts and acceptance evidence. Introduce implementation `code_pin` entries when exact production symbols exist. Pin the built artifact separately in the receipt manifest. Record each critical premise, its reachability witness and its decisive drop control. Validate live proof receipts through `./bin/selune formal verify --manifest <manifest> <receipt>`. Use `--replay` at M6 for every admitted L2 and L3 proof receipt through the formal bridge. Pin and rerun the declared tool for direct kernel receipts outside the bridge. An unavailable replay lane blocks its dependent claim. The current verifier entry point is `libs/formal_bridge/bundle.mbt:1784`.

| Maximum evidence level | Scoped artifacts |
| --- | --- |
| L0 | Differential, timing, ABI and runtime replay receipts for exact tests. |
| L1 | Bounded Quint invariants, reachability and mutant checks. |
| L2 | Assigned implementation lanes and direct MoonBit contracts. Native Jasmin and ARM64 hybrid claims remain capped here. |
| L3 | Exact kernel-checked theorem and witness scope, with axiom audit and zero `sorry`. Artifact-level proof credit needs its own checked refinement. A lane with extra axioms remains capped at L2 until its allowlist and exact dependency cone are reviewed. |

Assign `lean_bv_decide` to bit-vector identities, `llvm_ct_smt` to IR constant time, `cbmc` to bounded native safety, `binsec_rel` to binary relation checks, `cryptoline` to arithmetic refinement and `saw` to symbolic equivalence. Record assumptions and bounds. Supplement with Lean axiom audits, both direct MoonBit proof preludes and reachable Quint mutant failures. Bind NoSorry and NoCustomAxioms checks to exact admitted theorem identities and ProofAudit.lean or the approved pinned checker. Audit imported and local dependencies against the recorded lane allowlist. The default list is propext, Classical.choice and Quot.sound. A declaration ban alone does not verify imported axioms. The permanent boundaries `JasminSf023/024` and `WasmSign030/047/048/049` retain `NonUpgradableEvidence`. Before release verify the pinned inventory using CFP-022 and V032-H-046. Reject a changed boundary status, statement, owner, scope or admission rule and any native claim above L2.

Use the exact result vocabulary `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled` and `tool-error`. A proof gate requires `proved` and a run gate requires `passed` within the stated scope. A drop control or mutant is decisive only on disproved or counterexample at the named premise or invariant. Timeout, unknown, unsupported, cancelled and tool-error leave the gate open. Verify Warden and a pinned T3 review before release. Require two independent review families and reserve a disjoint family for blinded arbitration. A review family is an independent reviewer group with one declared lineage in the T3 policy. No review family may include an author of the reviewed artifact. Admit only authorized repeat-round findings and finish within the three-round cap. Keep deterministic hard blocks open until verified closure.
