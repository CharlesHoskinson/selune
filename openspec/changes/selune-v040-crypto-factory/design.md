# Crypto factory design

## Ownership and admission

A versioned primitive manifest defines the family, capabilities, parameters, nominal types, encoding and error profiles, public and secret targets, resource bounds, workspace classes and applicable release gates. It records scalar and vector dispatch, exact artifact inputs, and the owner for each applicable assumption. Enable a profile only when the verifier can connect its manifest, statement digest, code pins, tool versions, assumptions and receipts to one release candidate. Missing, stale, unsupported, timed-out and tool-error results preserve open scope.

Keep secret allocation ownership in the guarded boundary. Size the workspace from the profile and host lock budget. The initial proposed classes are 1 KiB, 8 KiB and 64 KiB payload classes, with page-rounded accounting and a quota check before use. Reject a profile on hosts where its required locking or inheritance controls cannot be demonstrated. Verify-only workers receive public inputs and link only public code. Compile-time target exclusions and an exact linked-symbol receipt enforce this boundary. Secret-state reuse requires verified erasure and an explicit status on the normal and error paths.

## Eight factory stages

| Stage | Required record and exit |
| --- | --- |
| 1. Layout and manifest | Separate portable arithmetic, native secret routes, proof kernels and optional linear-memory browser signing. Bind nominal types, profiles, workspace charges and public-worker exports to the manifest. The proposed init-primitive command emits the initial structure from a family profile. |
| 2. EARS and MARS | Give each statement a stable UID, canonical digest over the ASCII DrWatt domain drwatt:requirement-statement:v1, a zero byte and the exact statement UTF-8 bytes. Preserve Unicode composition and omit a trailing terminator. Record one primary evidence lane. Pin candidate files and symbols when they exist. Record assumptions, open gaps and permanent boundaries. Each admitted Lean premise has a witness and a decisive premise-drop control. |
| 3. Compiler contracts | Run applicable MoonBit goals under both default and machine-integer preludes. Require exact goal-set identity and native use of proof-enabled non-bitwise guards. A bitwise mirror earns only mirror credit and checked mapping credit. A compiler change requires fresh goal and layout evidence. |
| 4. Integration model | Model applicable session, FFI, custody and durability transitions. Check hardened invariants and sensitivity with isolated negative controls. Bounded state exploration records the bounds and keeps implementation claims open. |
| 5. Native boundary | Use guarded locked storage with verified erase and error handling. Check public-only link surfaces, pointer and arithmetic bounds with scoped CBMC, and compiler lowering under GCC, Clang, LLVM IR and linked disassembly. Detect a control scoped to each property. |
| 6. Timing | Measure ARM64 and x86-64 at idle and 16-worker load. Pin the source manifest and linked artifacts, test enabled and forced-fallback routes where present and include sensitive leakage controls. Require each admitted receipt to report an absolute Welch t statistic below 4.5 for every required workload. Record precise profiles. Require at least 10,000 retained samples per required timing workload and the sensitive control at the same count. |
| 7. Browser custody | Where required, qualify a dedicated linear-memory signer, target refusal for managed runtimes, isolated worker, pinned assets, explicit memory wipe and host readback, local conformance and desktop/physical handset coverage. Record host and rollback limits. |
| 8. Release provenance | Check clean build inputs and receipt binding, pin benchmark sources and active configuration, validate publication consumers, graph and documentation drift and Diátaxis placement. Run MARS freshness, release gates and Warden on the candidate. |

The reusable engine consumes family manifests. The Ed25519 and BLS12-381 rollout requires no family-specific changes to the Warden engine. Family rules specify canonical and admissible encodings by profile, torsion and subgroup policy, identity behavior per operation, and input limits. Lattice packs pin FIPS 203 or FIPS 204 parameter IDs, coefficient and NTT contracts, failure behavior, sampling policy and guarded scratch requirements. Attach measured and deductive claims to separate records.

## Benchmark identity

Run unblinded_kernel and blinded_hardened from the same frozen tree on ARM64 and x86-64. Record the operation and boundary, vectors and checksum, reference version, exact flags, host and CPU, active capabilities, raw sample and aggregation policy, median and p95. For libsecp256k1 record context randomization. For Silverfire record scalar and inversion blinding. Each engine's profile states what the blinding covers. Publish pairs only when the posture, nonce derivation and timed boundary match. Omit an engine from a mode if its matching posture is unattainable. Use the historical checksum 1305428567 only for the identical pinned corpus.

Keep arithmetic, guarded signing and durable custody intervals distinct. CFP-020 checks the linked production artifact for exclusion of every benchmark-only posture switch. Before enabling the optional blinded native profile, qualify entropy failures, workspace sizing, reference agreement, the four timing receipts and wipe behavior. The isolated Wasm design is an input to review. Its source evidence does not certify the native port.

Observe dispatch in the measured process. Hash all mapped cryptographic images and provider modules, or the static executable. Treat unknown dispatch as unqualified. Demonstrate sensitivity using a pinned fixture with a known alternative backend selected by a supported capability mask. Record actual dispatch only.

## Cardano integration contract

The factory exports factory-activation-manifest/v1 under CFP-021. The export can bind receipts from the owning implementation after verifying their candidate and profile identity. Cardano pins the operation IDs, profile versions, artifact digests and the digest of that record. Use one candidate manifest and one qualification receipt set. Cardano owns ledger and builtin behavior.

| Cardano scope | Shared operation or evidence | Implementation owner | Cardano acceptance |
| --- | --- | --- | --- |
| CL-REQ-031/032 witness and builtins | Ed25519.Verify | Factory CFP-007 for reusable implementation. Cardano owns the consensus profile and vectors. | Pin witness and Plutus semantics independently. |
| CL-REQ-040 and existing CIP-49 | Schnorr.BIP340.Verify and ECDSA.CIP49.Verify | Silverfire ECDSA and v0.3.2 hardening | Qualify builtin framing, statuses and unchanged ECDSA behavior. |
| CL-REQ-041–042 | BLS12-381 codecs, groups, hash-to-curve, pairings and MSM | Factory CFP-008 | Pin each operation allocation and activation. |
| CL-REQ-031/043 | BLAKE2b-224, BLAKE2b-256, Keccak-256, SHA2-256, SHA3-256 and other active digest builtins | Cardano owns ledger hash profiles and routing. Factory CFP-005 owns dependency declarations for reusable SHA-512, SHA-3 and SHAKE. | Bind exact preimages, outputs and builtin activation. |
| CL-REQ-044–045 | Praos ECVRF and Sum6/Sum7 KES | Cardano owns each exact profile and its qualification. Factory supplies reusable Ed25519 arithmetic and guarded custody hooks. | Pin encoding, allowable periods and target boundaries. |
| CL-REQ-046–049 | CAG, custody, CT and five-language capability receipts | Factory owns common manifest and receipts. Operating changes own implementation and ABI evidence. Cardano owns profile integration. | Refuse unmapped profiles. Test supported binding results and typed unsupported outcomes. |


## Supplementary evidence and carry-overs

REC-P2-01 extends the scoped analyzer inventory to full point loops. Keep the ARM64 C11 bounded safety backstop until the target toolchain can support the corresponding native analysis. REC-P2-02 checks the four native field kernels and the portable Fe9 multiplication path by proposition and compiler artifact. The checker must verify translation fidelity, architecture, secret/public classifications and side conditions before admitting a result. REC-P2-03 tracks pinned compiler preservation and separately evaluates a dedicated Wasm artifact against declared exports and host assumptions. A future compiler proof requires its own proposition. A successful linear-memory analysis covers the module scope only.

The release candidate tracks selune_commit_queue production refinement, three token_escrow journal obligations, two LedgerFlow machine-integer overflow goals (P0-16), measured live-fleet results, and independent sandbox and MCP conformance as OWED until their own acceptance criteria are met. Confirm the queue tag decision and escrow milestone with the owner. The deterministic virtual schedule receipt supports only its simulated workload. A benign lookup or isolation test retains its limited evidence scope. A carry-over release row closes when the refusal control passes and the candidate publishes the OWED record. Any later discharge uses a separate evidence row. ML-DSA and ML-KEM pack definitions can land disabled once their refusal controls pass. Activation still requires all applicable evidence.

## Baseline references

- Benchmark runner and native reference loop are in examples/oracles/ecdsa/bench/run_bench.mjs and c_bench.c. The current OpenSSL harness requests deterministic nonce generation at c_bench.c:350–359.
- Native secret ownership is in libs/crypto_ffi/csrc/mbcrypto.c. Existing linear-memory blinding and wiping are in libs/crypto_wasm_signer/blinding.mbt and wasm_export/export.mbt. Proof bridge admission and execution start in libs/formal_bridge/.
- Family acceptance uses docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md, the primitive factory roadmap in docs/silverfire-manual/manual/formalism-pipeline-recommendations.md and the v0.3.2 dependency package.
- The queue and escrow proof scope comes from mars-next/SUMMARY.md. The open decisions are recorded in llm-wiki/wiki/syntheses/OpenOwnerQuestions.md.
