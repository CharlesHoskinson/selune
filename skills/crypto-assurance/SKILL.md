---
name: crypto-assurance
description: Use when designing, implementing, verifying, or auditing any cryptographic algorithm, signature scheme, curve arithmetic, hash or MAC primitive, custody engine, multicore batch verifier, or ledger protocol (ECDSA, Schnorr, Ed25519, BLS12-381, ZK/SNARKs, Cardano eras, Midnight). Enforces the 36-gate Cryptographic Hard-Gate Checklist (CAG-01 to CAG-36), the 3-layer Implementation-Verification Framework Ladder (MARS 1.0, Quint, Lean 4 bv_decide, moon prove, LLVM-IR CT, CBMC+Bitwuzla, BINSEC/Rel, CryptoLine, SAW, Wycheproof, dudect, ASan/UBSan, MADV_DONTFORK, nm), the non-upgradable L0-L3 evidence lattice, and pre-audit KG plus 3-family bounded-audit review.
---

# Cryptographic Algorithm & Protocol Assurance

This skill standardizes how cryptographic and ledger protocols achieve release-grade assurance across specification, optimized implementation, C TCB shims, and shipped binaries. It synthesizes the 36 primary-source hard gates in `docs/crypto-assurance/` and the implementation-verification architecture in `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md` into one reusable engineering workflow.

Every release claim must rest on mechanical evidence tied by live SHA-256 hashes to the exact source files and compiled binaries. Empirical measurements never masquerade as formal proofs, and formal models never hide unverified optimized code.

---

## 1. When to Load This Skill

Load this skill before writing the first line of code, before cutting a specification freeze, or before launching a multi-family security audit on any of the following targets:

- **Elliptic-curve and algebraic primitives:** secp256k1, NIST P-256, Curve25519/Ed25519, Schnorr/BIP-340, BLS12-381 pairings, multi-scalar multiplication, GLV endomorphisms, or polynomial commitments for ZK/SNARK systems.
- **Symmetric, hashing, and encoding surfaces:** SHA-2/SHA-3/BLAKE2/Poseidon, HMAC, HKDF, RFC 6979 deterministic nonces, ASN.1 DER (BIP-66), low-S non-malleability (BIP-146, CIP-49), IEEE P1363, SEC 1 point codecs, and canonical CBOR or binary transcripts.
- **Key custody, FFI, and multicore execution:** Durable signing journals, post-sign self-verification, guarded native secret arenas (`mmap`, `PROT_NONE`, `mlock`, `MADV_DONTFORK`, `MADV_DONTDUMP`, `explicit_bzero`), C ABI boundaries (`ffi/c/`, `libs/crypto_ffi/csrc/`), and isolated worker pools (`libs/silverfire_mt/`).
- **Ledger protocol rules:** Cardano era transitions, Midnight privacy circuits, threshold custody protocols, and consensus verification engines.

---

## 2. Stage 1 — Enforce the 36-Gate Hard-Gate Checklist (`CAG-01`..`CAG-36`)

Every cryptographic subsystem must satisfy all applicable gates in `docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md` and its machine-readable twin `docs/crypto-assurance/crypto-hard-gate-checklist.json` (33 `HardBlock` gates and 3 `Required` gates across 8 domains). A single failing or unverified `HardBlock` gate halts release unconditionally.

1. **Domain 1 — Algebraic & Curve Soundness (`CAG-01`..`CAG-06`):** Pin rigid curve parameters, prove limb carry-chain no-overflow bounds, and enforce canonical field and wide `U512` reduction. Prove projective completeness across all exceptional cases (`P + O`, `P + P`, `P + (-P)`), reject twist and small-subgroup keys, and verify GLV Babai bounds, the `r + n < p` check, and `F_p` versus `F_n` type separation.
2. **Domain 2 — Encoding, Parsing & Malleability (`CAG-07`..`CAG-11`):** Enforce strict BIP-66 DER decoding, profile-exact low-S non-malleability (BIP-146, CIP-49), and strict SEC 1 public-key encodings rejecting infinity `0x00` and hybrid `0x06`/`0x07`. Reject trailing bytes, apply exact `bits2int` truncation, and adjudicate the full Project Wycheproof v1 corpus under documented `acceptable` rules.
3. **Domain 3 — Nonce, Signing & Fault Resistance (`CAG-12`..`CAG-16`):** Match RFC 6979 deterministic nonce derivation bit-for-bit, including zero-`r` and zero-`s` DRBG retries, and enforce durable one-use custody nonce journals with crash-unresolved retention and single-curve key binding. Mandate stored-`Q` post-sign `self_verify` (`CRYPTO-Q4`), gate prehashed signing behind an unforgeable capability, and eliminate Minerva or Hidden Number Problem nonce bias.
4. **Domain 4 — Constant-Time & Microarchitectural Side Channels (`CAG-17`..`CAG-21`):** Eliminate secret-dependent branches and secret-indexed table lookups, prove zero `udiv`/`sdiv`/`div`/`idiv` instructions in shipped disassembly, and protect masks with compiler barriers against `-O2`/`-O3` branch reintroduction. Pass `dudect` Welch's `|t| < 4.5` both idle and under 16-worker saturation alongside a leaky control exceeding `|t| > 10`, and report ARM64 `PSTATE.DIT`, x86_64 `DOITM`, and non-native limits honestly.
5. **Domain 5 — Secret Custody & Memory Hygiene (`CAG-22`..`CAG-25`):** Keep secret types opaque without `Show`, `Debug`, `Eq`, or serialization traits, and isolate native keys in page-aligned `mmap` arenas with `PROT_NONE` guard pages, `mlock`, `MADV_DONTFORK`, and `MADV_DONTDUMP`. Wipe secrets with `explicit_bzero` plus volatile readback verification, and disclose managed-GC heap limits honestly.
6. **Domain 6 — Safe Multicore & Isolation (`CAG-26`..`CAG-29`):** Launch native verify-only workers solely through `posix_spawn` and `exec` of a binary verified via `nm` to contain zero signing or secret symbols, forbidding raw `fork` without `exec` and C pthreads on non-atomic RC heaps. Enforce confirmed `waitpid` quiescence with fail-closed `WorkerLost` errors, and verify `W`-invariant canonical slot-order merges across `W = 1..16` and Web/Wasm runtimes.
7. **Domain 7 — Cross-Target Determinism & Differential Interop (`CAG-30`..`CAG-32`):** Require bit-identical digests across all four MoonBit targets (`native`, `wasm-gc`, `wasm`, `js`) and pass bidirectional cross-sign and N-by-M cross-verify suites against OpenSSL, `libgcrypt`, Nettle, and `node:crypto`. Verify native tests, disassembly, and CT receipts independently on both ARM64 (`aarch64`) and Intel `x86_64`.
8. **Domain 8 — Formal & Mechanical Assurance Traceability (`CAG-33`..`CAG-36`):** Pass dual-prelude `moon prove` contracts and compile Lean 4 proofs with zero `sorry`, zero custom axioms, and explicit witness plus hypothesis-drop theorems. Kill 100% of single-fault Quint mutants and pass `mars1` with live SHA-256 `code_pin`s on a non-upgradable evidence lattice.

Consult [`references/hard-gates-summary.md`](references/hard-gates-summary.md) for the complete 36-gate quick-reference table.

---

## 3. Stage 2 — Execute the Implementation-Verification Framework Ladder

Specification proofs alone leave optimized field arithmetic, C FFI shims, and compiled machine code exposed. Every cryptographic release must climb all three layers of the verification ladder and record receipts through `libs/formal_bridge/` (`selune.formal-bridge.v1`) and `mars1` implementation-proof lanes.

### Layer A — Specification and Protocol Model Layer

1. **MARS 1.0 Obligations (`mars1`):** Author requirements with live SHA-256 `code_pin` bindings, explicit `trust` assumptions (`A1`–`A5`), and machine-checked closure rules. Zero errors and zero warnings are mandatory.
2. **Quint State Machines + Deliberate Mutants:** Model custody journals, retry fences, crash recovery, and multicore pool lifecycles in Quint. Pair every clean model with deliberate single-fault mutants (such as `m1`..`m10` for custody and `MTM1`..`MTM6` for multicore) and require a 100% mutant kill rate.
3. **Lean 4 Kernel Proofs (`0 sorry`):** Prove algebraic soundness, curve completeness, low-S equivalence, and non-homomorphism in Lean 4. Audit `#print axioms` so only standard Lean core axioms appear, and pair every main theorem with a positive witness and a hypothesis-drop counterexample.
4. **Direct `moon prove` Contracts (Zero Mirrors):** Import proved MoonBit kernels directly into production packages whenever `moonc prove` supports the required operators (as in `libs/cardano_ledger` and `libs/ramdisk`). Eliminate parallel mirror files that risk silent drift; where `moonc prove` rejects unsigned bitwise operators (`moonbitlang/moonbit-docs#1384`), close the gap at Layer B using the emitted C, LLVM IR, and ELF artifacts.

### Layer B — Implementation Verification Layer ("The Other Half")

MoonBit's native backend emits readable C11 that compiles to LLVM IR (`clang -O2 -emit-llvm`) and ARM64 or `x86_64` ELF binaries. Apply five complementary engines to the shipped implementation artifacts, requiring a failing positive control (seeded bug or leaky branch) on every harness before accepting any pass receipt:

1. **Lean 4 `bv_decide`:** Discharge bitvector carry bounds, GLV Babai lattice inequalities (`|k1|, |k2| < 2^128`), and constant-time mask identities directly in Lean 4's kernel via CaDiCaL LRAT proofs, bypassing `moonc prove` issue `#1384` without leaving the Lean TCB.
2. **LLVM-IR Relational CT + Z3/cvc5 & Disassembly Gates:** Lower emitted C to LLVM IR (`clang -O2 -emit-llvm`) and verify zero secret-dependent conditional branches, zero secret-dependent `getelementptr` (GEP) memory indices, and zero variable-time division instructions (`udiv`, `sdiv`, `div`, `idiv`) in shipped machine disassembly.
3. **CBMC 6.11 + Bitwuzla 0.11 on C11 TCB Shims:** Verify `libs/crypto_ffi/csrc/mbcrypto.c`, `libs/silverfire_mt/csrc/sfmt_pool.c`, and any `ffi/c/` shim for memory safety, pointer bounds, signed overflow freedom, generation-tag fencing, and absence of use-after-free or double-free bugs (`--bitwuzla --bounds-check --pointer-check --signed-overflow-check --unwinding-assertions`).
4. **BINSEC/Rel 0.11 (`-sse -checkct` + `check secret erasure`):** Verify the compiled ARM64 and `x86_64` ELF binaries directly using `make_coredump.sh` snapshots. Prove both all-input control-flow and memory-address constant-time execution AND machine-code secret erasure (confirming the compiler did not dead-store-eliminate `explicit_bzero`).
5. **CryptoLine (`Singular` + `Bitwuzla`) and Galois SAW 1.6:** Discharge 256-bit modular multiplication, squaring, and Solinas carry chains (`fe9_secp_mul`, `fe9_p256_reduce_d17`) via Gröbner-basis ideal membership plus SMT range checks in CryptoLine, and check LLVM bitcode equivalence against Cryptol reference specs via SAW on `x86_64`.

### Layer C — Empirical, Runtime & Hardware Verification Layer

1. **Wycheproof v1 & Multi-Engine Interop:** Execute full C2SP/Google Project Wycheproof suites with audited `acceptable` adjudication (`CRYPTO-Q5`) plus bidirectional cross-sign and N-by-M cross-verify differentials against OpenSSL, `libgcrypt`, Nettle, and `node:crypto`.
2. **Dual-Architecture `dudect` Timing (`aarch64` + `x86_64`):** Run interleaved fixed-versus-random Welch's t-tests (`libs/silverfire_ct/`) both idle and under 16-worker multicore saturation (`|t| < 4.5`), paired with an intentionally leaky positive control that trips `|t| > 10` on the exact same timer and load.
3. **Sanitizers, Live `MADV_DONTFORK` Canary, and `nm` Worker Audits:** Compile and run all C harnesses under ASan and UBSan (plus TSan where applicable), and run the live `fork()` canary confirming `SIGSEGV` on reading `MADV_DONTFORK` secret pages and `PROT_NONE` guard pages. Verify `ffi/c/` ABI layout and symbol visibility, and audit `selune_mcw` with `nm` to prove zero signing or secret symbols exist in the worker binary.

### Non-Upgradable Evidence Lattice (`L0`–`L3`) & Trust Boundaries (`A1`–`A5`)

Never promote lower-tier evidence into a higher closure rank:

| Rank | Closure Tag | Qualifying Artifacts | Promotion Rule |
|---|---|---|---|
| **L0 — Empirical** | `open` (`evidence`) | Unit tests, Wycheproof, multi-engine interop, ASan/UBSan, statistical `dudect` | Never satisfies `L1`, `L2`, or `L3`. |
| **L1 — Bounded Formal** | `bounded-verified` | Quint simulation, CBMC with finite unwind `k`, bounded BINSEC traces | Never promotes to `L2` without passing unwinding assertions or exhaustive exploration. |
| **L2 — Implementation Deductive / Binary Exhaustive** | `implementation-verified(<lane>)` | Direct `moon prove`, CryptoLine, SAW, exhaustive BINSEC/Rel, Frama-C WP, total CBMC | Requires live `code_pin` SHA-256, `ExternalProofReceipt`, and passing positive control. |
| **L3 — Kernel-Audited Proof** | `model-proved` / `implementation-proved` | Lean 4 kernel proofs (`ProofAudit`, `bv_decide`, `0 sorry`) and Veil | Highest rank; independent of external SMT/CAS TCBs. |

Explicit trust boundaries (`A1` ECDLP, `A2`/`A2b` SHA-256 CR/RO, `A3` HMAC-SHA256 PRF, `A4` Hardware Microarchitectural DIT/DOITM, `A5` Single-Fault Post-Sign Self-Verify vs. constant-`k`) remain explicitly documented on every release receipt and are never silently discharged.

---

## 4. Stage 3 — Pre-Audit Knowledge Graph + 3-Family `bounded-audit` Protocol

Before declaring any cryptographic implementation ready for release, execute a structured adversarial audit:

1. **Build the Pre-Audit Knowledge Graph & Ontology:** Index the protocol's source modules, C TCB shims, proofs, Quint models, MARS obligations, and `CAG-01`..`CAG-36` gates into a persistent knowledge graph (`graphify` / Dreamscape KG) with zero dangling edges so auditors trace symbol-to-gate-to-receipt dependencies without blind file dumps.
2. **Assemble Three Strictly Disjoint Auditor Families:** Dispatch parallel read-only audit lanes using three strictly disjoint model families (verified live via `bounded-audit`) plus a fourth disjoint blinded tie-breaker arbiter when round caps or disagreements trigger under the `bounded-audit` skill.
3. **Arm Every Auditor with the 72 Adversarial Attack Prompts:** Pass `docs/crypto-assurance/crypto-hard-gate-checklist.json` directly into each audit brief. Require auditors to attack concrete targets: maximal unnormalized limb inputs, `r + n < p` field-crossing forgeries, GLV Babai boundary scalars, BER/high-S/hybrid-SEC1 mutations, `CRYPTO-Q4` fault controls, `-O2`/`-O3` disassembly branch/division scans, `MADV_DONTFORK` child reads, `SIGKILL` mid-batch worker kills, and model-code mirror drift.
4. **Enforce Bounded Termination & Hard-Block Non-Waivability:** Classify cryptographic releases as Tier `T3` under `bounded-audit`. Every confirmed `HardBlock` finding requires a code or proof fix plus a regression test or killed mutant before re-audit; prose justifications cannot close deterministic failures.

---

## 5. Stage 4 — Algebraic Skeleton, Classical Diagram & Release-Gate Checklist

Every cryptographic release binds its algebraic skeleton (`docs/ALGEBRAIC-CRYPTO-SKELETON.md`), classical diagram verification (`skills/halmos/SKILL.md`), `libs/formal_bridge/` proof receipts, and `Warden` checklist, encapsulation, receipt, and ABI guards (`WD-CAG-001`..`WD-CAG-004`, `WD-RCPT-001`, `WD-ABI-001`) together before tagging or exporting public artifacts:

### Algebraic Skeleton & Classical Diagram Release Check

1. **Executable 5-Bone Algebraic Vector Gate:** Run automated test vectors exercising all five bones from `docs/ALGEBRAIC-CRYPTO-SKELETON.md`. Cover disjoint prime fields (`𝔽ₚ ≠ 𝔽ₙ`, non-additive crossing `(78, 1)` on `E(𝔽₇₉)`), the affine equalizer `E_aff(𝔽ₚ)` plus projective commuting square (`π ∘ RCB_add = (+) ∘ (π × π)`), fail-closed `struct`/`enum` products and coproducts (`EcdsaVerifyOutcome = 1 + String`), the split low-$S$ quotient section (`q ∘ j = id_Q`, `j ∘ q = norm_s`), and substructural linear nonce rails banning `Δ` on `k`.
2. **Classical `tikz-cd` / Mac Lane Diagram & Pre-PNG Gate:** Require an algebraist review of every universal diagram's hypotheses (`s ≠ 0`, `Q = [d]G`, `y² ∘ m = (x³ + ax + b) ∘ m`, invertible `c₁ ≠ c₂` on forking pullbacks) and exact `(β)`/`(η)`/`(Eq)`/`(Univ)` tags. Verify exact repo types versus schematic shorthand, object versus element separation, and single-source SVG/MathML/reading-guide parity. Inspect Vellum (classic LaTeX paper) and Midnight 2× screenshots at desktop (`960px`) and narrow (`420px`) widths confirming zero cropped or `...`-ellipsized labels BEFORE exporting standalone PNG galleries.
3. **Permanent Warden Cryptographic Guards:** Run `./bin/selune warden tick --json` and confirm zero `WD-CAG-001`..`WD-CAG-003` checklist findings (36/36 `CAG-01`..`CAG-36` intact), zero `WD-CAG-004` public raw-`FixedArray` / unchecked `.unsafe_get`/`.unsafe_set` crypto API leaks, zero `WD-RCPT-001` broken receipts, and zero `WD-ABI-001` 6-surface Silverfire ABI parity drifts.

### Release-Gate Exit Checks

Confirm all six exit checks before marking a cryptographic milestone complete:

- **Zero-Python Repo Hygiene:** Verify zero `.py` files exist inside production MoonBit libraries, `skills/crypto-assurance/`, or `docs/crypto-assurance/`.
- **Live Hash & Receipt Integrity:** Re-run `sha256sum -c` on source manifests, `jq` validation on checklist and receipt JSON files, `./bin/selune mbti-refresh --dry-run`, `./bin/selune hygiene` (`./bin/selune warden gate` + MARS + wiki/SIM), and `mars1 check --fresh` + `mars1 audit` against the clean git tree.
- **Dual-Host Parity:** Confirm native tests, zero-division disassembly checks, and `dudect` CT receipts pass independently on both `aarch64` and `x86_64` with `host_arch` recorded honestly.
- **Honest Hardware & GC Caveats:** State live `PSTATE.DIT` and x86 `DOITM` availability truthfully, mark non-native (`wasm`, `wasm-gc`, `js`) signing as `Unsupported` for CT claims, and disclose managed-GC heap limitations explicitly.
- **Zero Mirror Drift:** Confirm every proved kernel is either directly imported by production code or verified at the emitted C/LLVM/ELF level via Layer B `libs/formal_bridge/` receipts.
- **Clean Scratch & Zero AI Attribution:** Delete all temporary scratch under `/mnt/ai-scratch/` using literal paths and confirm zero AI authorship attribution appears in any file or commit.

---

## Reference Material

- Consult [`references/hard-gates-summary.md`](references/hard-gates-summary.md) for the compact quick-reference matrix of `CAG-01`..`CAG-36`, the non-upgradable lattice `L0`–`L3`, trust boundaries `A1`–`A5`, and primary-source pointers.
- Consult [`references/toolchain-recipes.md`](references/toolchain-recipes.md) for copy-paste zero-Python commands covering `libs/formal_bridge/`, `mars1`, Lean 4 `bv_decide`, LLVM-IR CT, CBMC+Bitwuzla, BINSEC/Rel, CryptoLine, SAW, `libs/silverfire_ct/`, `libs/silverfire_mt/`, `MADV_DONTFORK` canaries, and `ffi/c/` ABI checks.
