# ECDSA reference and refinement project

This separate Lean/Mathlib project is pinned to Lean 4.35.0 and Mathlib v4.35.0.
Run `lake build` in this directory. The branch-local `flake.nix` pins the
MoonBit 1.0 RC1 x86_64-linux toolchain and core for local comparisons; it does
not replace Lean's `lean-toolchain` pin. It is developed on
`fm/ecdsa-reference` so the security bug hunt can proceed independently.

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

The native field-crossing microbenchmark lives here while the executable Lean
ECDSA signer and verifier are still being built. Run it inside this project's
flake shell with `bash scripts/bench-toy79-crossing.sh`. It builds both native
executables, checks that each returns `227700000` for 7,900,000 conversions,
then takes 3 warmups and 25 wall-time samples with Hyperfine. This follows the
sample count in `examples/oracles/ecdsa/bench`; end-to-end ECDSA throughput
belongs in that existing suite once the Lean implementation can sign and
verify the same vectors. The two kernels do different surrounding work:
MoonBit constructs and checks an `Fp79` value on every iteration, while Lean
passes an already canonical `Nat` to `% 67`. The current measurement is a
development diagnostic, not a fair language or ECDSA throughput comparison.

A quieter rerun on a 13th Gen Intel Core i5-13400T returned matching checksums.
With 3 warmups and 25 samples, Lean native wall time had median 28.8 ms and
p95 33.7 ms (CPU median 28.7 ms); MoonBit native release had median 348.5 ms
and p95 353.9 ms (CPU median 347.8 ms). Host load was below 0.4 on 16 logical
CPUs and CPU pressure was zero before and after the run. These are still
preliminary because the kernel boundaries differ; match those boundaries
before drawing a performance conclusion. The earlier, busier run had medians
25.1 ms and 350.9 ms respectively.

## Mathematical structure

1. Coordinates lie in a field `Fp` (eventually `ZMod p`). Mathlib's
   `WeierstrassCurve.Affine.Point Fp` supplies the elliptic-curve abelian group.
2. ECDSA uses a prime-order subgroup with generator `G` and order `n`.
   Mathlib's `n`-torsion subgroup has a `ZMod n` module action. A concrete
   secp256k1 instantiation must prove the generator has the claimed order and
   that its coordinate curve has the pinned parameters.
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
| Base-field arithmetic | `Fe9` 9×29 limbs and secp256k1 folding | Existing `spec/silverfire_field_bv_proofs.lean` proves mathematical identities and bounds; implementation refinement open |
| Scalar arithmetic | 4×64 limbs and Montgomery multiplication | Existing field proof covers Montgomery identities; implementation refinement open |
| Point addition | Jacobian coordinates and complete RCB formulas | Existing `spec/ecdsa_algebra_proofs.lean` covers formulas; code refinement open |
| Base-point multiplication | constant-time comb | algorithm and table refinement open |
| Public verification combination | GLV and joint Straus/wNAF | decomposition and implementation refinement open |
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

The next executable layer should instantiate the reference on secp256k1,
emit canonical bytes for point and signature results, and compare identical
vectors against MoonBit on every supported target. Include zero, infinity,
noncanonical encodings, and `x >= n` crossings. Keep functional comparison
separate from throughput and latency measurements. Benchmark Lean native and
MoonBit native with identical inputs, warmup, build profile, and machine;
report medians and variance before selecting the next optimization.

## Security claims

Functional refinement can carry correctness and exact acceptance behavior.
Unforgeability additionally needs a security model for the hash, nonce, and
caller-controlled signing/verification interfaces. Key protection additionally
needs custody and side-channel arguments. Neither follows from this reference
equation alone.
