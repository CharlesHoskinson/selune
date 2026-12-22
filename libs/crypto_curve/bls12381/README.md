# bls12381

Portable MoonBit arithmetic for the curve BLS12-381: the fields, the groups G1
and G2, hash to curve, the pairing, and multi-scalar multiplication. The
package has no native code and no dependency outside `moonbitlang/core`.

## Status

This package is a candidate. It does not change a MARS ledger, and it does not
claim a qualification.

- The requirement rows `ClReq041`, `ClReq042` and `CryptoFactory008` (CFP-008)
  own the qualification of BLS12-381. This package does not edit them.
- No factory receipt and no activation manifest exists for this package.
- The package does not activate a Plutus builtin.
- The arithmetic is variable-time. Do not use it with secret scalars.

## Evidence map

CFP-008 names the operations below and asks for a separate result for each.
Each row gives the tests that replay a reference for the operation, and the
tests that show a refusal or a difference (the control).

References:

- **Plutus corpus**: `IntersectMBO/plutus`, commit
  `0485f672f6de12df4132d87779671a37a87bc1b2`,
  `plutus-conformance/test-cases/uplc`. 153 cases use a `bls12_381` builtin.
  The corpus expects a failure in 28 of them. `corpus_vectors_wbtest.mbt` holds
  the cases. `corpus_wbtest.mbt` evaluates them against this package.
- **RFC 9380**: appendices J.9.1, J.10.1 and K.1.
- **Pairing draft**: `draft-irtf-cfrg-pairing-friendly-curves-11`, appendix B.
- **Model**: `BigInt` arithmetic or a slow textbook algorithm in the test
  files. A model is not an external reference.

| Operation | Public functions | Reference replayed | Control |
|---|---|---|---|
| G1 serialization | `g1_compress`, `g1_uncompress` | Plutus corpus: 1 `compress` case, 12 `uncompress` cases, 13 textual constants. Generator and infinity encodings in `group_wbtest.mbt`. | "g1: each refusal class of g1_uncompress": length, compression flag, infinity flags, `x >= p`, `x` not on the curve. |
| G2 serialization | `g2_compress`, `g2_uncompress` | The same counts for G2. | "g2: each refusal class of g2_uncompress". |
| G1 subgroup check | inside `g1_uncompress` | Plutus corpus: `uncompress` cases with a point outside G1. Model: "g1: the fast subgroup check equals the multiplication by r". | The curve point with `x = 5` is refused. "subgroup checks: the integer facts of the proofs". |
| G2 subgroup check | inside `g2_uncompress` | The same for G2. | "g2: each refusal class of g2_uncompress" (point on the curve and outside G2). |
| Group arithmetic | `g*_add`, `g*_neg`, `g*_equal`, `g*_scalar_mul`, `g*_zero`, `g*_generator` | Plutus corpus, for each group: 4 `add`, 3 `neg`, 2 `equal`, 13 `scalarMul` cases, and 6 arithmetic cases of `cardano-crypto-tests`. | "g1: group laws", "g2: group laws": unequal points are unequal. Model: "scalar multiplication equals the fixed-window multiplication". |
| Hash to curve | `g1_hash_to_group`, `g2_hash_to_group` | RFC 9380 J.9.1 and J.10.1 (5 messages each), K.1 for `expand_message_xmd`. Plutus corpus: 6 cases for each group. | "hash to group: tag length limit and exceptional inputs": a tag of 256 bytes is refused. |
| Miller loop | `miller_loop`, `ml_mul` | Pairing draft: the Miller loop output, raised to `3 (p^12 - 1) / r` by the model, equals the cube of the vector. Plutus corpus: 5 `millerLoop` cases. | The pairing of `[2]G1` differs from the vector and equals its square. Infinity inputs give 1. |
| Final exponentiation | inside `final_verify` | Model: "final exponentiation is the cube of the (p^12 - 1) / r power". Pairing draft: `final_exp(miller_loop(G1, G2))` equals the cube of the vector. | The result is not 1 and has order `r`. |
| Pairing check | `final_verify` | Plutus corpus: 6 pairing cases and 2 signature cases of `cardano-crypto-tests`. | "pairing: bilinear, non-degenerate, and final_verify separates": unequal pairings give `false`. |
| MSM | `g1_multi_scalar_mul`, `g2_multi_scalar_mul` | Plutus corpus: 24 `multiScalarMul` cases for each group. Model: "multi-scalar multiplication equals the sum of the products", for 0 to 70 terms. | "the bucket method with the edge scalars". The scalar bound `2^4095` belongs to the builtin, not to this package; "corpus: the scalar bound of multiScalarMul is 2^4095" records it. |

Infinity policy: the only accepted encoding of the point at infinity is the
flag byte `0xc0` followed by zero bytes. Each operation accepts the point at
infinity as an input.

## Results

Executed with `moon test --frozen --deny-warn -p hoskinson/agentic_crypto_curve/bls12381`
from `libs/crypto_curve`:

| Target | Result |
|---|---|
| `wasm-gc` | passed (46 tests) |
| `wasm` | passed (46 tests) |
| `js` | passed (46 tests) |
| `native` | passed (46 tests), debug and `--release`, x86-64 Linux |

## Generated files

- `fp_unrolled.mbt`: `moon run --target wasm-gc bls12381/cmd/gen_fp > bls12381/fp_unrolled.mbt`
  from `libs/crypto_curve`.
- `iso_consts.mbt`, `rfc9380_vectors_wbtest.mbt`, `corpus_vectors_wbtest.mbt`:
  data copied from the references by scripts that are not in this repository.
