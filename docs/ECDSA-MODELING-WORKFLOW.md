# Modeling a cryptographic algorithm in Selûne: ECDSA on secp256k1 and P-256

Selûne treats a signature scheme as a set of claims, and every claim needs its own evidence. A passing test suite shows that some inputs produced some outputs. Correct arithmetic on every input needs a proof. A nonce that never repeats after a crash needs a model check. A clean timing trace needs a measurement on the shipped binary. The workflow below assigns that evidence before any production code exists.

ECDSA on `secp256k1` and `P-256` is the worked example. The sources are in `openspec/changes/selune-ecdsa/`. The interactive lab at `site/ecdsa-lab/` runs every stage on the pinned vectors.

## The six gates

Work moves through six gates in order: `G0 Pin`, `G1 Model`, `G2 Split`, `G3 Build`, `G4 Evidence` and `G5 Release`. A gate does not open until the gate before it is closed. Code starts at G3, after the algebra, the protocol and the evidence plan are fixed.

### G0 Pin: fix what the code must agree with

G0 pins every external fact by digest. Selûne does not read a constant from memory or from a library header.

The file `curve-params.json` holds the domain parameters of both curves: p, n, ⌊n/2⌋, a, b, the generator and the cofactor h = 1. It also holds every derived constant the code uses. These are `3b mod p` for the complete formulas, `2^256 mod p` and `2^256 mod n` for the reductions, the Montgomery constants for P-256, and the exponents p − 2, n − 2 and (p + 1)/4. A change to any of them changes the file digest, and the digest change invalidates every receipt built on the old file.

The oracle corpus `examples/oracles/ecdsa/frozen-corpus.json` holds 16 deterministic signatures, ten on `secp256k1` and six on `P-256`. Each row gives the private key, the message, the SHA-256 digest, both public key encodings, r, the raw RFC 6979 s, its low-S and high-S forms and the strict DER bytes. OpenSSL 3.6.5 and libgcrypt 1.12.4 sign each vector independently and agree on every (r, s). Nettle/Hogweed 4.0 verifies the `P-256` rows. The corpus file has SHA-256 `fa95f0a8e25e385b49aef8154c8e28345d0679aaae3f0459769c96e54965b4bd`.

The Wycheproof v1 files are pinned at commit `c0cfeee0654850a5f407628a00381e6e685227cd`. Five files carry 1,938 verification tests. Every test is `valid` or `invalid`, so the adjudication rule needs no judgment call.

G0 also writes the out-of-scope ledger. Public-key recovery, threshold ECDSA, constant-time signing on `wasm`, `wasm-gc` and `js`, hashes other than SHA-256 and caller-supplied nonces are outside the release. Each exclusion has an id, `OOS-01` to `OOS-05`, so a later request to add one is a visible change to the scope.

### G1 Model: state the algebra and the protocol

G1 writes the mathematics down in a form that a machine can check. It produces three things.

The first is a toy curve, `E(F_79): y² = x³ + 7`. The toy curve has the same shape as `secp256k1`, a prime group of order 67 and the generator G = (1, 18). It has 66 affine points plus the point at infinity 𝒪. That makes 4,489 ordered pairs, few enough to check every one. On the toy curve, branches that random tests on the real curves never hit fire on demand. For example, [17]G = (75, 41) has an x-coordinate above n, so r = 75 mod 67 = 8. A verifier that forgets to reduce x mod n rejects that signature. The toy vectors that exercise these branches are pinned next to the real-curve constants.

The second is the Lean statement of the algebra:

- **L1** states signing correctness over any prime-order group: if s = k⁻¹(z + r·d) and R = k·G, then (z·s⁻¹)·G + (r·s⁻¹)·(d·G) = k·G.
- **L2** states that the verification equation holds for (r, s) exactly when it holds for (r, −s mod n). The low-S admission rule 1 ≤ s ≤ ⌊n/2⌋ is a separate predicate.
- **L3** states unconditional completeness of the Renes–Costello–Batina formulas on every valid projective representative (excluding the degenerate origin (0, 0, 0)), covering P = Q, P = −Q and 𝒪, instantiated on the real `secp256k1` and `P-256` primes and curves in `spec/ecdsa_algebra_proofs.lean`.

L1 has a concrete witness at n = 67 and a premise-drop control: with s = 0 the hypotheses fail, and the check must refute the conclusion. L2 and L3 carry inhabited witnesses and premise-drop checks as well (ECDSA-023).

The third is the custody model, `models/quint/ecdsa_custody.qnt`. Signing is a protocol of eight steps: `authorize ; bind_transcript ; reserve ; derive_k ; sign_core ; self_verify ; record ; release`. The model has one physical key with two handle aliases, two curves, two digests, two epochs, two retry slots and crash points between the steps. It checks eight invariants. Each invariant has a mutant that must break it. Mutant M1, for example, drops the digest from the nonce reservation key. A second request with a different digest then finds the first reservation and signs with the same nonce.

### G2 Split: one claim, one lane of evidence

G2 gives every atomic claim exactly one primary lane. There are six lanes:

| Lane | Closes a claim about |
|---|---|
| `NonUpgradableEvidence` | hardness and idealization assumptions |
| `ct-receipt` | timing, branch and address leakage on one named native binary |
| `model-check` | the order of custody steps across retries, crashes and aliases |
| `moon-prove` | machine arithmetic and range guards inside shipped MoonBit symbols |
| `lean4` | algebraic identities over every group element or representative |
| `oracle-replay` | exact bytes in and verdicts out, on every target and against independent oracles |

The rule exists because one requirement can collect several `passed` receipts while none of them proves its postcondition. A timing pass says nothing about unforgeability. A bounded custody trace says nothing about limb arithmetic either. Each row in `obligations.mars` names its lane, its scope and a falsifier: a deliberate defect that the lane must catch. The falsifier for strict DER decoding is a lenient decoder, which must fail the Wycheproof corpus. The falsifier for complete addition sets `b3 = 7` in place of 21, which the 4,489-pair toy check must catch.

Five assumptions, with A2 split into A2 and A2b, sit under the whole construction, and no lane can raise them:

- **A1 (ECDLP).** Discrete logarithms are hard in the prime-order groups of both curves.
- **A2 (SHA-256 collision resistance).** No feasible search finds two inputs with the same SHA-256 digest, so a digest binds its input.
- **A2b (random-oracle and preimage model).** SHA-256 is modeled as a random oracle and resists preimage search where a proof binds a message digest.
- **A3 (HMAC-SHA-256 PRF).** HMAC-SHA-256 is a pseudorandom function, so RFC 6979 nonces are indistinguishable from random.
- **A4 (hardware timing boundary).** The CPU keeps the data-independent timing that its ISA advertises when the feature is present and enabled: `PSTATE.DIT` on ARM64 and DOITM on x86_64. Transient, speculative and physical side channels outside that ISA scope stay outside the evidence.
- **A5 (single-fault scope).** The step `self_verify` detects a fault that breaks the signature equation. It does not detect a valid signature made under a forced constant nonce or a repeated nonce. It also does not detect key exfiltration, a verdict oracle or two coordinated faults.

The ledger `obligations.mars` records these as `NonUpgradableEvidence`. A test, a model check or a proof never upgrades them.

Some claims are `unsupported`, and the ledger says so. Signing on `wasm`, `wasm-gc` and `js` is `unsupported` (failing closed with `ForbiddenCapability` via `target_ecdsa_capability`), because no target-specific constant-time evidence exists for those runtimes. Zeroization of secret values in MoonBit native heap buffers is `unsupported`, because the language has no wipe primitive with a compiler guarantee. Scoped C secret arenas in `libs/crypto_ffi/csrc/mbcrypto.c` wipe native C buffers via `explicit_bzero` and volatile readback checks, leaving only MoonBit-managed heap zeroization `unsupported`.

### The interrogation before the code

Between G0 and G3, three specialist roles question the specification: a formal-methods engineer, a cryptographer and an algebraist. Each question records the failure it guards against and the resolution that the code must follow. The full record is in `openspec/changes/selune-ecdsa/qa-3roles.md`. The questions change the design in concrete ways.

The cryptographer asks what the nonce reservation key protects. RFC 6979 makes k a function of the key and the digest. If one private scalar is loaded on both curves, both curves derive the same k for most digests. Two signatures then give two linear equations in (k, d) modulo two different orders, which is enough for lattice key recovery. The resolution binds every key handle to one curve. The reservation key becomes `(curve_id, profile_id, physical_key_id, key_epoch, digest_mod_n, retry_idx)`.

The cryptographer also asks what `self_verify` checks against. If it recomputes Q from d, a fault that flips a bit of d produces a signature that verifies against the wrong Q, and the signer releases it. Testing which Q ± [2ⁱ]G verifies the signature then reveals bit i of d. The resolution verifies against the stored public key, bound at key creation, and against an independent copy of the digest.

The algebraist asks where the complete formulas stop being complete. Mixed addition takes an affine operand, and an affine point cannot represent 𝒪. A fixed-window ladder that uses mixed addition for a zero digit returns a wrong point for some scalars. The resolution uses a projective table that starts at 0·G = (0 : 1 : 0), with full complete addition for every digit.

The formal-methods engineer asks which shipped symbols carry the arithmetic proofs. A proof about a reference sibling does not constrain a production caller that runs a different function. The resolution puts `moon prove` contracts on the shipped shift-and-mask limb kernels themselves. The contracts hold under both the `default` and `--machine-int` preludes.

### G3 Build: code against the resolutions

G3 writes the MoonBit code. Every function has a counterpart in the resolutions.

The arithmetic layer has distinct types for base-field elements, scalars and non-zero scalars, so code cannot mix them. Secret scalars live in opaque types without `Debug`, `Eq` or hex output. Every reducer accepts any 512-bit input. The `secp256k1` field reducer folds three times with the 33-bit constant `0x1000003D1` and subtracts p once. The scalar reducer folds three times with a 129-bit constant and subtracts n twice. The curve `P-256` keeps its Montgomery form inside private types and converts only at constructors and serialization.

Inversion uses fixed addition chains for p − 2 and n − 2. A test replays each chain through an unbounded interpreter and compares the exponent with the pinned constant. Projective-to-affine conversion checks Z ≠ 0 before it takes any inverse, so 𝒪 can never come out as (0, 0).

Each profile names its curve, encoding, hash framing, low-S policy and zero-component policy. The profile `Secp256k1Cip49` follows Cardano CIP-49. It takes a 33-byte compressed key, a 32-byte prehashed digest and a 64-byte `r || s`. It returns `Valid`, `InvalidSignature` (Plutus `False`) or `MalformedInputError` (a Plutus builtin error). CIP-49 classifies a component `r` or `s` at or above the group order `n` as malformed input, which is a Plutus evaluation error. The libsecp256k1 decoder `secp256k1_ecdsa_signature_parse_compact` rejects that overflow, and the Plutus Core builtin specification `builtins3.tex` requires both components to lie between 0 and `n - 1`. A zero component decodes and verifies to `False`, and a high `s` also returns `False`. The profile `Secp256k1BitcoinDer` enforces BIP-66 DER and BIP-146 low-S. BIP-146 is relay policy, not Bitcoin consensus, and the profile documentation says so. The profile `P256FipsCustody` accepts high-S on verify, as FIPS 186-5 and ACVP require. It aborts signing on r = 0 or s = 0 without releasing anything.

Verification is a pure function with no I/O and no custody dependency. The same code runs on `native`, `wasm`, `wasm-gc` and `js`. Signing runs only on `native`, through `crypto_custody` handles, and the private key never crosses the node boundary.

### G4 Evidence: run every lane

G4 runs the lanes that G2 assigned, and each lane writes a receipt bound to the exact tree.

At the initial release baseline, the prover `moon prove` checked 31 standalone crypto mirror and kernel goals in `proofs/crypto`, covering the limb kernels, range predicates, low-S selection, DER length guards, table bounds and the retry ceiling under both preludes. Quint (`0.35.0`) checks the custody invariants and confirms that each mutant breaks its invariant. At that same baseline, Lean `4.35.0` checked L1 to L3 in `spec/ecdsa_algebra_proofs.lean` (including unconditional RCB completeness excluding (0, 0, 0) and real `secp256k1` and `P-256` curve and prime instantiations among 128 audited declarations in `ProofAudit.lean`) with zero `sorry` and standard axioms only. The formal bridge command `./bin/selune formal verify --manifest libs/formal_bridge/fixtures/release-manifest.json --replay openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` replays the Lean proofs and checks the `production_sources` SHA-256 digests of `fe9.mbt`, `mont.mbt`, `verify.mbt`, `sign.mbt` and `mbcrypto.c` alongside the pinned fixtures.

**Live RC3 toolchain pins:** Current [`toolchain.lock`](../toolchain.lock) pins MoonBit `v1.0.0-rc3+59b6157b9` (`moon 0.1.20261218`), `lean 4.36.0` (matching `spec/lean-toolchain`), `quint 0.35.0`, `z3 5.5.0`, `cvc5 1.5.0`, `cbmc 6.11.0`, and `bitwuzla 0.11.1`. On Linux, [`scripts/install-locked-tools.sh`](../scripts/install-locked-tools.sh) installs the locked `moonbit`, `z3`, `cvc5`, and `clang` binaries into a private prefix. RC3 `moon prove` receipts for both `default-unbounded` and `machine-int` preludes live in `openspec/changes/selune-ecdsa/receipts/rc3/` (recorded on `moonc v1.0.0-rc3+59b6157b9` with `z3 5.5.0; cvc5 1.5.0`), while earlier RC1 and Lean `4.35.0` receipts in `openspec/changes/selune-ecdsa/receipts/` remain historical records.

Oracle replay runs the frozen corpus and the Wycheproof files on all four targets. It compares the canonical result digests byte for byte. The adjudication rule maps each Wycheproof file to a profile. The `secp256k1` P1363 file serves two profiles. The profile `Secp256k1P1363` expects `valid`. The profile `Secp256k1Cip49` expects `valid` with s ≤ ⌊n/2⌋, so the high-S valid vectors flip to `InvalidSignature(HighSRejected)`.

The oracles disagree with the strict profiles in a measured way. OpenSSL accepts all ten high-S `secp256k1` signatures and all six high-S `P-256` signatures. Nettle accepts all six high-S `P-256` signatures. Selûne under `StrictLowS` rejects every one. The oracles serve as references. Their leniency is recorded and the strict profile stands.

The constant-time lane produces a `ConstantTimeEvidenceReceipt` for the native signing symbols on the attested CPU. The receipt binds the source digest, build flags, toolchain, target and binary digest. It records a branch and address trace, an operand-instruction audit and a fixed-versus-random timing test. The gate needs at least 10,000 samples and a clean |t| below 4.500. A deliberately leaky, branch-based control must reach |t| ≥ 4.500 on the same harness. If the leaky control passes, the harness cannot see leaks, and the gate refuses the receipt. Branch-free source on its own is `StaticSourceOnly` and never passes. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

Fault injection tests `self_verify` with four mutants. A flipped limb of [k]G is withheld. A flipped bit of d with the stored Q is withheld. The same flip with a recomputed Q is released, which shows why the stored key matters. A forced constant k is released too, which is the residue that assumption A5 names.

### G5 Release: receipts and demonstrations

G5 binds the receipts to the clean release tree and publishes the lab. The lab shows each stage on live data. It plots the toy curve and runs both addition rules step by step. It derives an RFC 6979 nonce and checks every value against the corpus. It recovers a private key from two signatures that share a nonce, and it forges a prehashed signature without any key.

That last demonstration carries a warning for Cardano script authors. Under `Prehashed32` the verifier sees only a 32-byte number. Anyone can pick a and b and set R = [a]G + [b]Q, r = x_R mod n, s = r·b⁻¹ and z = a·s. The triple (z, r, s) then verifies under Q. A Plutus script must pass `sha2_256(tx_payload)` to `verifyEcdsaSecp256k1Signature`. It must never pass a 32-byte value that the other party chose.
