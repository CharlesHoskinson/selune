# ECDSA reference and refinement project

This separate Lean/Mathlib project is pinned to Lean `4.36.0` (`lean-toolchain`)
and Mathlib `v4.36.0`, matching [`toolchain.lock`](../../toolchain.lock).
Run `lake build` in this directory. The local [`flake.nix`](flake.nix) reads
[`toolchain.lock`](../../toolchain.lock) directly to pin the MoonBit 1.0 RC3
(`v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`) `x86_64-linux` toolchain and core
for local comparisons; outside Nix on Linux,
[`scripts/install-locked-tools.sh`](../../scripts/install-locked-tools.sh)
installs the locked MoonBit toolchain into a private prefix. Neither replaces
Lean's `lean-toolchain` pin. Originally developed on `fm/ecdsa-reference`, this
project stays separate from `spec/` so Lean/Mathlib reference work can proceed
independently.

For a local MoonBit field smoke test from the repository root, run
`nix develop ./formal/ecdsa_ref --command sh -c 'cd libs/crypto_field && moon test --frozen --deny-warn'`.
The initial run passed 24 of 24 tests. A cross-language differential runner
for the first crossing is available as
`bash formal/ecdsa_ref/scripts/diff-toy79-crossing.sh`; its initial run found
79 of 79 matching `Fp79 -> Fn67` outputs. The runner builds and executes the
standalone native Lean `crossing-oracle` binary. `NativeCrossing.lean` imports
no Mathlib code, so that binary builds without compiling Mathlib's C artifacts.
`ScalarCrossing.native_toy_eq_mathlib` proves that the native kernel's value
equals the Mathlib reference for every canonical `Fp79` coordinate.

The synthetic native microbenchmark lives here while the executable Lean ECDSA
signer and verifier are still being built. Run it inside this project's flake
shell with `bash scripts/bench-toy79-crossing.sh`. It builds both native
executables, checks that each returns `227700000` for 7,900,000 `UInt64 % 67`
operations, then takes 3 warmups and 25 wall-time samples with Hyperfine.
Both programs construct the same 79 inputs before their repeated loop, apply
the same unsigned remainder operation, and sum the results in `UInt64`. This
compares a matched synthetic operation. It does not exercise Silverfire's
field conversion or production ECDSA code. End-to-end ECDSA throughput belongs
in `examples/oracles/ecdsa/bench` once the Lean implementation can sign and
verify the same vectors.

On a 13th Gen Intel Core i5-13400T, the matched synthetic run returned matching
checksums. With 3 warmups and 25 samples, Lean native wall time had median
14.1 ms and p95 15.0 ms (CPU median 13.9 ms); MoonBit native release had median
11.1 ms and p95 12.8 ms (CPU median 10.9 ms). Earlier runs compared `Nat % 67`
with Silverfire's toy-field conversion and must not be used as language or
production ECDSA performance evidence.

### secp256k1 verification comparison

`NativeSecpVerify.lean` uses the pinned low-S secp256k1 vector from the existing
ECDSA suite. `bench-naive-secp256k1-verify.sh` compares its affine path using
extended Euclid against the repository's existing unbounded-`BigInt` textbook
MoonBit oracle in `examples/oracles/ecdsa/reference`. Both use binary
double-and-add and prepare the public key and signature before the repeated
loop. They accept the pinned signature and reject a modified digest. On the
i5-13400T, 10-verification batch wall medians were 387 ms for native Lean
(p95 397 ms) and 261 ms for native MoonBit (p95 269 ms), using 3 warmups and
25 samples. Their big-integer libraries and exact modular reductions differ,
so this is a close algorithmic comparison, not an isolated language cost.

`bench-secp256k1-core-verify.sh` checks and times all six native paths: Lean
affine, Jacobian, joint, and GLV, plus the naive MoonBit oracle and optimized
Silverfire MoonBit core verifier.
The Jacobian path avoids field inversion during point multiplication. An
20-verification run measured Lean affine with Fermat inversions at
1,644 ms (p95 1,710 ms) and Lean Jacobian at 57.0 ms (p95 61.3 ms), across
25 samples after 3 warmups. This is a within-Lean
optimisation result. Silverfire's production path uses additional field,
scalar, and point optimisations and is not part of that timing comparison.

On the local i5-13400T, matched 25-run comparisons of 20 pinned core
verifications on the merged upstream base measured these mean wall times:

| Native path | Mean wall time per 20 verifications |
| --- | ---: |
| Naive Lean affine, extended Euclid inverse | 765.6 ms |
| Naive MoonBit unbounded `BigInt` oracle | 438.1 ms |
| Lean Jacobian, `Nat.powMod` inverse | 55.9 ms |
| Optimized Silverfire MoonBit core verifier | 4.2 ms |

Each path accepted the pinned vector and rejected the modified digest. These
are process-level batch timings for core verification;
they exclude DER parsing and compressed-key decoding in the repeated loop.
Lean's affine/Jacobian reference, naive MoonBit, and Silverfire use different
big-integer and scalar-multiplication algorithms, so the result is a workload
comparison rather than an isolated language comparison. The 15-run matched
before/after check for replacing the Lean reference's local modular-power loop
with Lean's proved `Nat.powMod` measured 59.3 ms versus 56.4 ms for the same
20-verification Jacobian batch, a modest local improvement.

The proved joint scalar loop scans the bits of `u₁` and `u₂` together, sharing
accumulator doublings and precomputing `G + Q`. A separate matched 25-run
comparison of 20 pinned verifications measured 55.2 ms for the two-loop Lean
Jacobian path and 35.8 ms for the joint loop (1.54× faster). These are local
process-level timings, not a claim about Silverfire's production speed.

The four-way GLV Lean path splits each verifier scalar into two signed
components. Its verifier theorem proves the same Mathlib point check when
the public key has order dividing `n` and satisfies the GLV endomorphism
relation. Those premises are proved for keys generated by `G`; proving them
for every bounded, on-curve key remains open. A later matched 25-run batch
of 20 pinned verifications measured 55.4 ms for Lean Jacobian, 36.3 ms for
Lean joint, and 27.7 ms for Lean GLV. The same session measured 6.9 ms for
the optimized MoonBit core. A fresh six-path run on the curated PR branch,
using 3 warmups and 25 timed process runs for 20 pinned core verifications,
measured:

| Native executable path | Mean wall time per 20 verifications |
| --- | ---: |
| Naive MoonBit `BigInt` oracle | 441.7 ms |
| Lean affine | 234.1 ms |
| Lean Jacobian | 56.0 ms |
| Lean joint loop | 36.2 ms |
| Lean four-way GLV | 26.3 ms |
| Optimized Silverfire MoonBit core verifier | 4.9 ms |

These are process-level timings for different implementations, with no
production MoonBit refinement claim. Lean GLV was about 8.9 times faster than
Lean affine and 2.1 times faster than Lean Jacobian; optimized MoonBit was about
5.4 times faster than Lean GLV. The repeated loops exclude DER parsing
and compressed-key decoding.

`EcdsaRef/Jacobian.lean` proves that the generic-field Jacobian doubling and
distinct-x addition formulas normalize to the affine tangent and secant
formulas, including independently scaled inputs. `EcdsaRef/MathlibBridge.lean`
uses Mathlib's existing Jacobian-to-affine additive equivalence, defines a
coordinate abstraction for finite points and infinity, and proves that the
reference affine secant and tangent formulas match Mathlib point addition.
It proves native Jacobian doubling and every addition branch map to the
Mathlib group operations. `EcdsaRef/Primality.lean` checks recursive Lucas
certificates proving both pinned secp256k1 moduli prime. Its modular witness
checks use `native_decide` (see "Trust base" below). `EcdsaRef/NativeBridge.lean` proves that the executable's modular
subtraction and Jacobian double/add coordinates cast to those field
polynomials. It also covers zero, same-point, and opposite-point branches of
the native point operations. `EcdsaRef/DoubleAndAdd.lean` proves the generic
group invariant preserved by each binary scalar-multiplication step and the
correctness of a recursive mathematical model of the entire loop. The native
Jacobian scalar loop now uses structural recursion, and `NativeBridge` proves
that it refines scalar multiplication under a valid-point invariant and an
abstraction map preserving point addition and doubling. The concrete
canonical-coordinate invariant is proved for native addition, doubling, and
the full scalar loop when the input point coordinates are below `p`.
The projective curve equation is proved for generic polynomial doubling and
addition and for every branch of the native secp256k1 point operations. The
pinned generator satisfies it, and the full native scalar loop preserves it.
The concrete abstraction from native coordinates to Mathlib's secp256k1
point group covers doubling, every addition branch, and the entire native
scalar loop for valid points. `EcdsaRef/InverseBridge.lean` proves that the
executable's modular inverse returns the field inverse for nonzero inputs.
`AffineBridge.verify_eq_mathematical` proves that the executable affine
verifier's Boolean result equals the Mathlib ECDSA point check for every
canonical, on-curve public key and every digest with the pinned signature.
Its addition proof covers infinity, inverse points, doubling, and distinct
points; its recursive scalar loop preserves the group-law invariant.
`MathlibBridge.verifyJacobian_eq_mathematical` proves that the executable
Jacobian verifier's Boolean result equals the Mathlib ECDSA point check for a
bounded, on-curve public key and the reference's fixed signature constants.
`MathlibBridge.verifyJointJacobian_eq_mathematical` proves the same result for
the executable joint loop; `verifyJointJacobian_eq_verifyJacobian` proves the
two Lean verifier paths agree for all bounded, on-curve public keys and digests.
`GLVVerifier.verifyJointGlv_eq_mathematical` proves exact GLV acceptance under
its explicit key premises. `verifyJointGlv_eq_verifyJointJacobian_of_generated`
proves agreement for generated public keys.
`AlgebraicECDSA.lean` directly applies Charles Hoskinson's abstract
`ecdsa_sign_verify_correct` theorem from `spec/ecdsa_algebra_proofs.lean` to
Mathlib's `ZMod n`, then maps the result to secp256k1 curve points using the
proved `n • G = 0` fact. It defines general-signature joint Jacobian and GLV
verifier cores and proves their exact Mathlib point checks for in-range low-S
signatures and valid generated public keys. Their fixed-vector instances equal
the existing executable verifiers by definition. Composing these refinements
with Charles's theorem proves acceptance when the signing premises hold.
For the pinned signature, `verifyAffine_iff_accepts`,
`verifyJacobian_iff_accepts`, `verifyJointJacobian_iff_accepts`, and
`verifyJointGlv_iff_accepts` state that each executable verifier returns true
exactly when the algebraic acceptance predicate holds, assuming a valid public
key generated from the base point; the digest is arbitrary.
A general executable signer and unforgeability proof remain future work.
This is a **correctness refinement of the Lean reference**. It does not yet
prove equivalence to Silverfire's MoonBit implementation, SEC1/DER parsing,
signing, or the full public verification profile.

The refinement map preserves point addition and doubling on valid native
Jacobians. It is an operation-preserving abstraction to the elliptic-curve
point group: multiple raw coordinate triples can denote the same point.
Mathlib's Jacobian-to-affine map is an additive equivalence. We do not claim
that the raw native triples form a proved group or that this coordinate
representation change is an isogeny between different curves.

## Mathematical structure

1. Coordinates lie in a field `Fp` (eventually `ZMod p`). Mathlib already
   supplies Jacobian and affine elliptic-curve point groups and an additive
   equivalence between them. The native Jacobian double/add/scalar loop now
   refines this group; primality of `p` is proved locally.
2. ECDSA uses a prime-order subgroup with generator `G` and order `n`.
   Mathlib's `n`-torsion subgroup has a `ZMod n` module action. A concrete
   `GLVPoint.generator_nsmul_order` proves `n • G = 0`; primality of `n` and
   the generator's coordinate curve equation are also proved locally. The
   statement that every on-curve point belongs to this subgroup remains open.
3. Scalars `d`, `k`, `z`, `r`, and `s` live modulo `n`. The point x-coordinate
   lives modulo `p`; `coordToScalar` names the crossing `x mod n`.
4. `sign`, `verificationPoint`, and `verify` are the simple reference equations.
   `verificationPoint_sign` and `verify_sign` prove honest-signing correctness
   under their stated nonzero and coordinate premises.

## Refinement ladder

Each rung should state an abstraction map, a value-equivalence theorem, and
its range and overflow premises. A proof about mathematical values does not
by itself establish equivalence with MoonBit machine code or constant-time
behavior.

| Rung | Optimized code | Current proof state |
| --- | --- | --- |
| Coordinate `x mod n` | `crypto_field::fp_to_fn_secp256k1`, one subtraction | `ScalarCrossing.subtractOnce_eq_reference` and canonical range proved in Lean; MoonBit limb bridge open |
| Base-field arithmetic | `Fe9` 9×29 limbs and secp256k1 folding | `FixedField9Bounds` proves the experimental Lean reducer, addition, subtraction, and multiplication refine modular arithmetic; squaring and production MoonBit refinement remain open |
| Scalar arithmetic | 4×64 limbs and Montgomery multiplication | Existing field proof covers Montgomery identities; implementation refinement open |
| Point addition | Jacobian coordinates and complete RCB formulas | Existing `spec/ecdsa_algebra_proofs.lean` covers formulas; code refinement open |
| Base-point multiplication | constant-time comb | algorithm and table refinement open |
| Public verification combination | GLV and joint Straus/wNAF | Lean joint proved for bounded on-curve keys; Lean GLV proved for generated keys; production MoonBit refinement open |
| Final `r` check | inversion-free projective x comparison | `ProjectiveX` proves the field equality and two-candidate modular split; code refinement open |

## Differential oracle and speed

`ToyOracle.lean` now runs the reference on the small curve over `ZMod 17`.
Mathlib computes `3G` with x-coordinate 10 and the known example signature
`(6,3)` for `d=3`, `k=2`, `z=7`; verification returns true. This is an
executable smoke example, not yet an end-to-end proof of the concrete curve
order or a differential test of MoonBit.

`Toy79Oracle.lean` uses Selûne's existing `Fp79`/`Fn67` test curve. Its pinned
`d=23`, `k=10`, `z=7` vector produces `(r,s)=(26,27)` and verifies. This
matches the existing Lean algebraic witness; MoonBit already exercises the
same `Fp79`/`Fn67` field crossing. A MoonBit ECDSA toy-curve counterpart and
an ECDSA-level cross-language comparison remain open.

Run `nix develop . --command bash scripts/check-core-differential.sh` from this
directory to compare the Lean affine reference and MoonBit core verifier under
strict low-S policy. It checks 100 cases from ten frozen secp256k1 signing
vectors: each valid signature, its high-S form, zero/one digests, zero or
out-of-range `r` and `s`, the opposite compressed public key, and an
out-of-range public-key coordinate. Both implementations must match the
expected verdict for every case. This checks core verification, not DER/SEC1
profile parsing or signing; it is a differential test, not a proof of the
MoonBit implementation. Broader generated signatures, infinity results, and
`x >= n` crossings remain useful future cases.

The joint scalar loop and generated-key GLV path are executable, proved
refinements. The fastest native path also uses the two-candidate projective
`r` check from `ProjectiveX.lean` to avoid the final field inversion. Its
end-to-end refinement proof remains open. Further point and field optimizations
need the same pinned core workload before attributing a speedup.

## Trust base

Most proofs here are checked by the Lean kernel alone. The exceptions use
`native_decide`, which evaluates a decision procedure with compiled code. On
the pinned Lean (v4.36.0), each `native_decide` call adds private auxiliary
axioms named `<theorem>._native.native_decide.ax_*`, each stating
`decide P = true`. `#print axioms` lists these axioms, not
`Lean.ofReduceBool`. A theorem that depends on them trusts the Lean compiler
and its runtime, not only the kernel. MARS rejects `_native.native_decide.*`
axioms (`libs/mars/lean/MarsAudit.lean`), so these theorems cannot be bound as
MARS implementation rows.

The `native_decide` proofs are in three files. 29 theorems call it and
generate 168 auxiliary axioms:

- `EcdsaRef/Primality.lean` (40 calls, 20 theorems): the modular witness
  checks of the Lucas certificates for `secp256k1_p_prime` and
  `secp256k1_n_prime`.
- `EcdsaRef/GLV.lean` (13 calls, 8 theorems): the GLV constants
  (`secp256k1_beta_cube`, `secp256k1_lambda_cube` and their nontriviality)
  and the GLV image of the generator.
- `EcdsaRef/GLVPoint.lean` (1 call): `(jacobianMul n generator).z = 0` in
  `generator_nsmul_order`.

Because the primality of `p` and `n` supplies the field instances, 173
theorems depend on these axioms. These include every headline
result: `AffineBridge.verify_eq_mathematical`,
`MathlibBridge.verifyJacobian_eq_mathematical`,
`MathlibBridge.verifyJointJacobian_eq_mathematical`,
`MathlibBridge.verifyJointJacobian_eq_verifyJacobian`,
`GLVVerifier.verifyJointGlv_eq_mathematical`,
`GLVVerifier.verifyJointGlv_eq_verifyJointJacobian_of_generated`,
`GLVPoint.generator_nsmul_order`, `Primality.secp256k1_p_prime`,
`Primality.secp256k1_n_prime`, the `AlgebraicECDSA` theorems
`verifyAffine_iff_accepts`, `verifyJacobian_iff_accepts`,
`verifyJointJacobian_iff_accepts`, `verifyJointGlv_iff_accepts` and the
general `verify*For_eq_mathematical` and `verify*For_iff_acceptsProfile`
theorems.

`EcdsaRef/AxiomAudit.lean` is a default build target. It checks every theorem
in this package and fails `lake build` when:

- a theorem uses an axiom other than `propext`, `Classical.choice`,
  `Quot.sound` and the accepted `native_decide` axioms;
- an axiom named like a `native_decide` axiom is not private, does not state
  `decide P = true`, is not in the module of its owner, or has an owner that
  is not in `nativeDecideOwners`, or an owner's axiom count differs from the
  listed one;
- a theorem outside `nativeTrustAllowlist` (the 173 theorems above) uses the
  accepted axioms, or a listed theorem is missing, is not a theorem, or no
  longer uses them;
- a declaration in `headlineTheorems` is missing or is not a theorem.

Replacing the `native_decide` checks with kernel-checked proofs (for example
`Nat.powMod` lemmas closed by `decide +kernel`) would remove this trust base;
it is not done yet.

## Security claims

Functional refinement can carry correctness and exact acceptance behavior.
Unforgeability additionally needs a security model for the hash, nonce, and
caller-controlled signing/verification interfaces. Key protection additionally
needs custody and side-channel arguments. Neither follows from this reference
equation alone.

Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.
