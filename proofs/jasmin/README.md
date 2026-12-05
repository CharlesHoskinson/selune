# EasyCrypt Proofs for Silverfire x86-64 Jasmin Kernels

This directory contains reproducible, axiom-free, `admit`-free EasyCrypt proofs covering all **35** exported x86-64 kernels across all **8** modules in `libs/crypto_jasmin/jazz/x86_64/` (`secp256k1_fp.jazz`, `secp256k1_fn.jazz`, `p256_fp_mont.jazz`, `p256_fn_mont.jazz`, `secp256k1_point_ct.jazz`, `p256_point_ct.jazz`, `secp256k1_point_pub.jazz`, and `p256_point_pub.jazz`):

1. **Field & scalar arithmetic (26 kernels, typing + lowering)**: verified at `--compile=typing` (`jasmin2ec --arch=x86-64 --compile=typing --array-model=warray --global-model=sign=unsigned`) and linked to `--compile=lowering` (`jasmin2ec --arch=x86-64 --compile=lowering --global-model=sign=unsigned`) by relational equivalence (`equiv` + `bypr`/`byequiv`/`byphoare`).
2. **Elliptic-curve point, signing, verification, and decompression (9 kernels, typing)**: verified at `--compile=typing` end-to-end against formalized secp256k1 and P-256 curve group laws (`EllipticCurve.ec`, `Secp256k1_curve.ec`, `P256_curve.ec`).

All **85** EasyCrypt theories (32 typing-extracted, 6 lowering-extracted, and 47 proof and supporting math modules) compile freshly with `easycrypt compile -no-eco` using `Z3` and `CVC5` only, with zero `admit`, zero `axiom`, zero `abort`, zero `pragma`, and zero compiler warnings. All 10 `*_low_proof.ec` lowering equivalence modules also prove with zero `smt()` calls.

## Quick Verification

From the repository root:

```bash
./proofs/jasmin/check.sh
```

Prerequisites: `jasminc` / `jasmin2ec` (`Jasmin Compiler 2026.09.0`), `easycrypt` (`2026.10`), `z3`, and `cvc5`. When those binaries are not already on `PATH` and `nix` is installed, the script enters a `nix shell` with those packages automatically. For custom installations where the Jasmin EasyCrypt library sits outside standard `../lib/easycrypt/jasmin` or `opam` paths, set `JASMIN_ECLIB=/path/to/easycrypt/jasmin`.

Verification script [`check.sh`](check.sh) performs four checks:

1. Verifies live `libs/crypto_jasmin/jazz/x86_64/*.jazz` and `libs/crypto_jasmin/gen/x86_64/*.s` SHA-256 digests against [`MANIFEST.txt`](MANIFEST.txt), regenerates all 8 `.s` files (`-arch x86-64 -stack-zero loopSCT -wall` for field and `*_point_ct` modules; `-arch x86-64 -wall` for `*_point_pub` modules, matching `libs/crypto_jasmin/Makefile` with `.note.GNU-stack` footer alignment), and confirms byte-for-byte identity (`cmp -s`).
2. Re-runs `jasmin2ec` at `--compile=typing` across all 8 modules and `--compile=lowering` across the 4 field/scalar modules into a temporary directory, and diffs the outputs against [`extracted/`](extracted/) (32 files) and [`extracted_lowering/`](extracted_lowering/) (6 files).
3. Verifies [`extracted/`](extracted/), [`extracted_lowering/`](extracted_lowering/), [`proofs/`](proofs/) (47 files), and the Jasmin EasyCrypt stdlib against [`MANIFEST.txt`](MANIFEST.txt), while auditing all 98 top-level lemmas and rejecting any `admit`, `axiom`, `abort`, or `pragma`.
4. Compiles all 85 theories freshly in topological order with `easycrypt compile -no-eco -p Z3 -p CVC5`, failing on any warning or non-zero exit.

To regenerate `extracted/`, `extracted_lowering/`, and `MANIFEST.txt` after updating Jasmin sources, run:

```bash
./proofs/jasmin/extract.sh
```

## Directory Layout

- Verification script `check.sh`: standalone verifier (Bash 4+, coreutils, and awk; zero Python).
- Extraction script `extract.sh`: re-extraction and manifest generation script.
- Checksum manifest `MANIFEST.txt`: tool versions and repo-relative SHA-256 digests for all 8 `.jazz`/`.s` pairs, extracted theories, proof modules, and Jasmin EasyCrypt stdlib files (`*.ec`).
- Typing extraction directory `extracted/` (32 files): generated `--compile=typing` EasyCrypt theories (`Array4.ec`, `Array5.ec`, `Array6.ec`, `Array8.ec`, `Array11.ec`, `Array12.ec`, `Array28.ec`, `Array32.ec`, `Array68.ec`, `Array96.ec`, `Array132.ec`, `Array257.ec`, `WArray32.ec`, `WArray40.ec`, `WArray48.ec`, `WArray64.ec`, `WArray88.ec`, `WArray96.ec`, `WArray224.ec`, `WArray256.ec`, `WArray264.ec`, `WArray514.ec`, `WArray544.ec`, `WArray768.ec`, `Secp256k1_fp.ec`, `Secp256k1_fn.ec`, `P256_fp_mont.ec`, `P256_fn_mont.ec`, `Secp256k1_point_ct.ec`, `P256_point_ct.ec`, `Secp256k1_point_pub.ec`, `P256_point_pub.ec`).
- Lowering extraction directory `extracted_lowering/` (6 files): generated `--compile=lowering` EasyCrypt theories for the field and scalar modules (`BArray32.ec`, `BArray40.ec`, `Secp256k1_fp_low.ec`, `Secp256k1_fn_low.ec`, `P256_fp_mont_low.ec`, `P256_fn_mont_low.ec`).
- Proof directory `proofs/` (47 files):
  - Shared word/lowering/number-theory base: `Common.ec`, `LoweringCommon.ec`, `Primes.ec`, `SafeGCDPoly.ec`, `SafeGCD.ec`, `SafeGCDWords.ec`, `SafeGCDVar.ec` (variable-time SafeGCD companion for public verification).
  - Field & scalar typing proofs: `Secp256k1_fp_proof.ec`, `Secp256k1_fn_proof.ec`, `P256_fp_mont_proof.ec`, `P256_fn_mont_proof.ec` (arithmetic and selection), `Secp256k1_fp_sqrt_proof.ec`, `P256_fp_sqrt_proof.ec` (square roots), and `Secp256k1_fp_inv_proof.ec`, `Secp256k1_fn_inv_proof.ec`, `P256_fp_inv_proof.ec`, `P256_fn_inv_proof.ec` (constant-time SafeGCD inversions).
  - Field & scalar lowering equivalence modules: `Secp256k1_fp_low_proof.ec`, `Secp256k1_fn_low_proof.ec`, `P256_fp_mont_low_proof.ec`, `P256_fn_mont_low_proof.ec`, `Secp256k1_fp_sqrt_low_proof.ec`, `P256_fp_sqrt_low_proof.ec`, `Secp256k1_fp_inv_low_proof.ec`, `Secp256k1_fn_inv_low_proof.ec`, `P256_fp_inv_low_proof.ec`, and `P256_fn_inv_low_proof.ec`.
  - Shared elliptic-curve & GLV/wNAF/Co-Z math: `EllipticCurve.ec`, `Secp256k1_curve.ec`, `P256_curve.ec`, `Secp256k1_glv.ec`, `P256_pub_math.ec`.
  - Constant-time point & signing proofs: `Secp256k1_point_ct_proof.ec`, `P256_point_ct_proof.ec`.
  - Public secp256k1 verification & decompression proofs: `Secp256k1_point_pub_field_proof.ec`, `Secp256k1_point_pub_inv_proof.ec`, `Secp256k1_point_pub_glv_proof.ec`, `Secp256k1_point_pub_jac_proof.ec`, `Secp256k1_point_pub_coz_proof.ec`, `Secp256k1_point_pub_lc_proof.ec`, `Secp256k1_point_pub_proof.ec`.
  - Public P-256 verification & decompression proofs: `P256_point_pub_field_proof.ec`, `P256_point_pub_inv_proof.ec`, `P256_point_pub_jac_proof.ec`, `P256_point_pub_coz_proof.ec`, `P256_point_pub_decompress_proof.ec`, `P256_point_pub_proof.ec`.

## Properties Established per Kernel

### Field and Scalar Arithmetic Kernels (`26` kernels, typing + lowering)

Each top-level theorem (`*_spec` and `*_low_spec`) assumes only `valid_ptr32` for the output and input pointers plus the kernel's input-domain bound below. Arbitrary pointer aliasing (`rp = ap`, `rp = bp`, `ap = bp`, or partial overlap) is permitted. Each proof establishes four properties:

1. **Deterministic termination** (`phoare [ ... ] = 1%r`).
2. **Exact functional specification** over Z (`+`, `-`, unary `-`, `*`, squaring, Montgomery multiplication/squaring with `R^{-1} mod P_256`, `to_mont` multiplication by `2^256 mod P_256`, `from_mont`, conditional 4-limb selection on `cond0 = W64.zero`, public square roots, and constant-time SafeGCD modular inverses):
   - Square roots `sfj_k1_fp_sqrt_pub` and `sfj_p256_fp_sqrt_pub` return `res` in `{W64.zero, W64.one}` with `res = W64.one <=> exists y, (y * y) %% M = a %% M`. When `res = W64.one`, the output satisfies `(out * out) %% M = a %% M`; when `res = W64.zero`, `out = 0` (in standard, non-Montgomery limbs).
   - Inversions `sfj_{k1,p256}_{fp,fn}_inv_ct` prove `out = 0` when `a %% M = 0` and `(out * a) %% M = 1` when `a %% M <> 0` (also operating on standard, non-Montgomery limbs).
3. **Canonical output range** `0 <= load4_val Glob.mem outp < M` (`M` in `{P_K1, N_K1, P_256, N_256}`; `cselect` proves exact four-limb equality `load4 Glob.mem outp = ...`, and `sfj_p256_fp_cselect` additionally proves `load4_val` equality).
4. **Memory frame preservation** outside the 32-byte output region:
   `forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 32) => Glob.mem.[j] = m0.[j]`.

#### Field & Scalar Input Preconditions

- **Full 256-bit input range `[0, 2^256)`** (no canonical input precondition required):
  - All 8 `secp256k1_fp` kernels (`sfj_k1_fp_{add,sub,neg,mul,sqr,cselect,inv_ct,sqrt_pub}`)
  - All 4 `secp256k1_fn` kernels (`sfj_k1_fn_{add,sub,mul,inv_ct}`)
  - Montgomery helpers, selection, and square root: `sfj_p256_fp_to_mont`, `sfj_p256_fp_from_mont`, `sfj_p256_fp_cselect`, and `sfj_p256_fp_sqrt_pub`
- **Canonical input range (`< P_256` or `< N_256`)** (documented preconditions explicitly assumed in the theorem hypotheses):
  - Field kernels `sfj_p256_fp_{add,sub,neg,mul_mont,sqr_mont,inv_ct}` and round-trip theorem `p256_fp_mont_roundtrip` (`< P_256`)
  - Scalar kernels `sfj_p256_fn_{add,sub,mul,inv_ct}` (`< N_256`)

### Point, Signing, Verification, and Decompression Kernels (`9` kernels, typing)

Each proof assumes valid non-wrapping pointer bounds and, where applicable, valid precomputed read-only generator/lookup tables (`valid_k1_comb_tbl`, `valid_p256_booth_tbl`, `valid_k1_pub_gtbl`, `valid_p256_pub_gtbl`):

1. **Deterministic termination** (`phoare [ ... ] = 1%r`).
2. **Constant-time scalar multiplication (`sfj_{k1,p256}_scalar_mul_base_ct_x86`)**: exact equality with mathematical curve scalar multiplication (`K1.ec_mul (load4_val m0 kp) B` over any base point `B` of order `N_K1` on secp256k1 via complete RCB + comb scan, and `P256.ec_mul (load4_val m0 kp) P` via Booth-signed comb scan + complete RCB on P-256), canonical `[0, P)` output coordinates, infinity-case behavior, and strict output frame preservation.
3. **Constant-time ECDSA signing (`sfj_{k1,p256}_sign_core_ct_x86`)**: returns `W64.zero` iff `valid_sig` holds (`0 < out_r < N`, `0 < out_s < N`, `out_r = x(k*G) mod N`, and `(kc * out_s) mod N = (zc + out_r * dc) mod N`), returns `W64.of_int 2` with zeroed `(r, s)` otherwise, preserves memory outside the outputs, and includes end-to-end verification-consistency theorems (`sfj_{k1,p256}_sign_core_ecdsa_verify_spec`) showing any generated signature satisfies `u1*G + u2*Q <> ECInf` and `(u1*G + u2*Q).x mod N = r`.
4. **Public ECDSA & BIP-340 signature verification (`sfj_k1_verify_ecdsa_x86`, `sfj_k1_verify_bip340_x86`, `sfj_p256_verify_x86`)**: total `Glob.mem = m0` read-only preservation and exact boolean decision (`res = W64.zero` iff the signature is mathematically valid, `res = W64.one` otherwise; on P-256, `pub_sfj_p256_verify_x86_bad_header_spec` additionally proves return code `W64.of_int 3` on null pointers or invalid ABI/suite header words). Covers GLV scalar decomposition + Shamir Strauss-wNAF + Co-Z ladder precomputation + variable-time SafeGCD on secp256k1, and signed `(w=13, w=5)` wNAF encoding + Co-Z ladder precomputation + variable-time SafeGCD + modular `x mod n` comparison (`r` or `r + n`) on P-256.
5. **Public compressed point decompression (`sfj_k1_pub_decompress_x86`, `sfj_p256_pub_decompress_x86`)**: returns `W64.zero` iff a curve point with the requested x-coordinate and y-parity exists, writing canonical curve coordinates with matching parity while preserving all memory outside the 64-byte output buffer; returns `W64.one` with zeroed output (secp256k1) or unchanged memory (P-256) when invalid (plus `W64.of_int 3` on null pointers in `pub_sfj_p256_pub_decompress_x86_null_spec`).

## Theorem Inventory

### `secp256k1_fp` (`Secp256k1_fp_proof.ec`, `Secp256k1_fp_sqrt_proof.ec`, `Secp256k1_fp_inv_proof.ec`, and `*_low_proof.ec`)

- Kernel `sfj_k1_fp_add`: `sfj_k1_fp_add_spec`, `sfj_k1_fp_add_low_equiv`, `sfj_k1_fp_add_low_spec`
- Kernel `sfj_k1_fp_sub`: `sfj_k1_fp_sub_spec`, `sfj_k1_fp_sub_low_equiv`, `sfj_k1_fp_sub_low_spec`
- Kernel `sfj_k1_fp_neg`: `sfj_k1_fp_neg_spec`, `sfj_k1_fp_neg_low_equiv`, `sfj_k1_fp_neg_low_spec`
- Kernel `sfj_k1_fp_cselect`: `sfj_k1_fp_cselect_spec`, `sfj_k1_fp_cselect_low_equiv`, `sfj_k1_fp_cselect_low_spec`
- Kernel `sfj_k1_fp_mul`: `sfj_k1_fp_mul_spec`, `sfj_k1_fp_mul_low_equiv`, `sfj_k1_fp_mul_low_spec`
- Kernel `sfj_k1_fp_sqr`: `sfj_k1_fp_sqr_spec`, `sfj_k1_fp_sqr_low_equiv`, `sfj_k1_fp_sqr_low_spec`
- Kernel `sfj_k1_fp_inv_ct`: `sfj_k1_fp_inv_ct_spec`, `sfj_k1_fp_inv_ct_low_equiv`, `sfj_k1_fp_inv_ct_low_spec`
- Kernel `sfj_k1_fp_sqrt_pub`: `sfj_k1_fp_sqrt_pub_spec`, `sfj_k1_fp_sqrt_pub_low_equiv`, `sfj_k1_fp_sqrt_pub_low_spec`
- Relational equivalence: `sfj_k1_fp_sqr_eq_mul` and `sfj_k1_fp_sqr_eq_mul_low` (`sfj_k1_fp_sqr(rp, ap)` produces the same `Glob.mem` as `sfj_k1_fp_mul(rp, ap, ap)`)

### `secp256k1_fn` (`Secp256k1_fn_proof.ec`, `Secp256k1_fn_inv_proof.ec`, and `*_low_proof.ec`)

- Kernel `sfj_k1_fn_add`: `sfj_k1_fn_add_spec`, `sfj_k1_fn_add_low_equiv`, `sfj_k1_fn_add_low_spec`
- Kernel `sfj_k1_fn_sub`: `sfj_k1_fn_sub_spec`, `sfj_k1_fn_sub_low_equiv`, `sfj_k1_fn_sub_low_spec`
- Kernel `sfj_k1_fn_mul`: `sfj_k1_fn_mul_spec`, `sfj_k1_fn_mul_low_equiv`, `sfj_k1_fn_mul_low_spec`
- Kernel `sfj_k1_fn_inv_ct`: `sfj_k1_fn_inv_ct_spec`, `sfj_k1_fn_inv_ct_low_equiv`, `sfj_k1_fn_inv_ct_low_spec`

### `p256_fp_mont` (`P256_fp_mont_proof.ec`, `P256_fp_sqrt_proof.ec`, `P256_fp_inv_proof.ec`, and `*_low_proof.ec`)

- Kernel `sfj_p256_fp_to_mont`: `sfj_p256_fp_to_mont_spec`, `sfj_p256_fp_to_mont_low_equiv`, `sfj_p256_fp_to_mont_low_spec`
- Kernel `sfj_p256_fp_from_mont`: `sfj_p256_fp_from_mont_spec`, `sfj_p256_fp_from_mont_low_equiv`, `sfj_p256_fp_from_mont_low_spec`
- Kernel `sfj_p256_fp_mul_mont`: `sfj_p256_fp_mul_mont_spec`, `sfj_p256_fp_mul_mont_low_equiv`, `sfj_p256_fp_mul_mont_low_spec`
- Kernel `sfj_p256_fp_sqr_mont`: `sfj_p256_fp_sqr_mont_spec`, `sfj_p256_fp_sqr_mont_low_equiv`, `sfj_p256_fp_sqr_mont_low_spec`
- Kernel `sfj_p256_fp_add`: `sfj_p256_fp_add_spec`, `sfj_p256_fp_add_low_equiv`, `sfj_p256_fp_add_low_spec`
- Kernel `sfj_p256_fp_sub`: `sfj_p256_fp_sub_spec`, `sfj_p256_fp_sub_low_equiv`, `sfj_p256_fp_sub_low_spec`
- Kernel `sfj_p256_fp_neg`: `sfj_p256_fp_neg_spec`, `sfj_p256_fp_neg_low_equiv`, `sfj_p256_fp_neg_low_spec`
- Kernel `sfj_p256_fp_cselect`: `sfj_p256_fp_cselect_spec`, `sfj_p256_fp_cselect_low_equiv`, `sfj_p256_fp_cselect_low_spec`
- Kernel `sfj_p256_fp_inv_ct`: `sfj_p256_fp_inv_ct_spec`, `sfj_p256_fp_inv_ct_low_equiv`, `sfj_p256_fp_inv_ct_low_spec`
- Kernel `sfj_p256_fp_sqrt_pub`: `sfj_p256_fp_sqrt_pub_spec`, `sfj_p256_fp_sqrt_pub_low_equiv`, `sfj_p256_fp_sqrt_pub_low_spec`
- Round-trip theorem: `p256_fp_mont_roundtrip` (`P256RoundTrip.roundtrip`), `p256_fp_mont_roundtrip_low_equiv`, and `p256_fp_mont_roundtrip_low` (`P256RoundTripLow.roundtrip`)

### `p256_fn_mont` (`P256_fn_mont_proof.ec`, `P256_fn_inv_proof.ec`, and `*_low_proof.ec`)

- Kernel `sfj_p256_fn_add`: `sfj_p256_fn_add_spec`, `sfj_p256_fn_add_low_equiv`, `sfj_p256_fn_add_low_spec`
- Kernel `sfj_p256_fn_sub`: `sfj_p256_fn_sub_spec`, `sfj_p256_fn_sub_low_equiv`, `sfj_p256_fn_sub_low_spec`
- Kernel `sfj_p256_fn_mul`: `sfj_p256_fn_mul_spec`, `sfj_p256_fn_mul_low_equiv`, `sfj_p256_fn_mul_low_spec` (verifies standard `(a * b) mod N_256` output computed via internal `R^2` multiplication and two Montgomery reductions)
- Kernel `sfj_p256_fn_inv_ct`: `sfj_p256_fn_inv_ct_spec`, `sfj_p256_fn_inv_ct_low_equiv`, `sfj_p256_fn_inv_ct_low_spec`

### `secp256k1_point_ct` (`Secp256k1_point_ct_proof.ec`)

- Kernel `sfj_k1_scalar_mul_base_ct_x86`: `sfj_k1_scalar_mul_base_ct_x86_spec`, `sfj_k1_scalar_mul_base_ct_x86_G_spec`
- Kernel `sfj_k1_sign_core_ct_x86`: `sfj_k1_sign_core_ct_x86_spec`, `sfj_k1_sign_core_ecdsa_verify_spec`

### `p256_point_ct` (`P256_point_ct_proof.ec`)

- Kernel `sfj_p256_scalar_mul_base_ct_x86`: `sfj_p256_scalar_mul_base_ct_x86_spec`, `sfj_p256_scalar_mul_base_ct_x86_G_spec`
- Kernel `sfj_p256_sign_core_ct_x86`: `sfj_p256_sign_core_ct_x86_spec`, `sfj_p256_sign_core_ecdsa_verify_spec`

### `secp256k1_point_pub` (`Secp256k1_point_pub_*.ec`)

- Kernel `sfj_k1_verify_ecdsa_x86`: `sfj_k1_verify_ecdsa_x86_spec`
- Kernel `sfj_k1_verify_bip340_x86`: `sfj_k1_verify_bip340_x86_spec`
- Kernel `sfj_k1_pub_decompress_x86`: `sfj_k1_pub_decompress_x86_spec`

### `p256_point_pub` (`P256_point_pub_*.ec`)

- Kernel `sfj_p256_pub_decompress_x86`: `pub_sfj_p256_pub_decompress_x86_spec`, `pub_sfj_p256_pub_decompress_x86_null_spec`
- Kernel `sfj_p256_verify_x86`: `pub_sfj_p256_verify_x86_spec`, `pub_sfj_p256_verify_x86_bad_header_spec`

## Relationship to Existing Selûne Audits and Scope Boundaries

- Lean audit file `spec/JasminSilverfireProofAudit.lean` establishes standalone mathematical identities, SafeGCD step-count bounds, ABI byte offsets, and retry-window facts in Lean 4 without compiler refinement to `.jazz` or `.s` code (explicitly noted as an `L2` model boundary in that file). Directory `proofs/jasmin/` closes that functional refinement link for all 35 exported x86-64 kernels across all 8 `libs/crypto_jasmin/jazz/x86_64/*.jazz` modules, proving prime certificates, SafeGCD 590-divstep termination (`safegcd_590_terminates`), GLV/Co-Z/wNAF scalar-multiplication invariants, ECDSA/BIP-340 verification, and point decompression inside EasyCrypt.
- **Trusted Computing Base (TCB):** EasyCrypt (`2026.10`) kernel, `Z3` (`5.4.1`), `CVC5` (`1.4.2`), Jasmin `eclib` (`JModel_x86` / `JMemory` / `JArray`), and `jasmin2ec` (`2026.09.0`).
- **Scope exclusions:**
  - Extraction level for point kernels: all 26 field and scalar kernels are proved at both `--compile=typing` and `--compile=lowering`; the 9 point, signing, verification, and decompression kernels (`secp256k1_point_{ct,pub}.jazz` and `p256_point_{ct,pub}.jazz`) are proved at `--compile=typing` only (lowering equivalence transfer for point kernels is future work).
  - ARMv8-A kernels under `libs/crypto_jasmin/jazz/aarch64/` are out of scope here.
  - Compiler pass verification: lowering passes on point modules and post-lowering passes (register allocation, `-stack-zero loopSCT`, assembly emission) rely on the Jasmin `2026.09.0` Coq-verified compiler (`jasminc`), cross-checked via bit-identical `.s` reproduction in `check.sh`.
  - Timing side channels: constant-time, speculative constant-time, and hardware timing properties are out of scope here and checked separately by `jasmin-ct` in `libs/crypto_jasmin/Makefile`.
