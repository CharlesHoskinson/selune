# EasyCrypt Proofs for Silverfire x86-64 Jasmin Arithmetic Kernels

This directory contains reproducible, axiom-free, `admit`-free EasyCrypt proofs covering all **26** exported x86-64 field and scalar arithmetic kernels in `libs/crypto_jasmin/jazz/x86_64/` (`secp256k1_fp.jazz`, `secp256k1_fn.jazz`, `p256_fp_mont.jazz`, and `p256_fn_mont.jazz`) at two extraction levels produced by `jasmin2ec`:

1. **Typing extraction** (`jasmin2ec --arch=x86-64 --compile=typing --array-model=warray --global-model=sign=unsigned`)
2. **Lowering extraction** (`jasmin2ec --arch=x86-64 --compile=lowering --global-model=sign=unsigned`), linked to the typing proofs by relational equivalence (`equiv` + `bypr`/`byequiv`/`byphoare`).

All 42 EasyCrypt theories (10 typing-extracted, 6 lowering-extracted, and 26 proof and supporting math modules) compile freshly with `easycrypt compile -no-eco` using `Z3` and `CVC5` only, with zero `admit`, zero `axiom`, zero `abort`, zero `pragma`, and zero compiler warnings. All 10 `*_low_proof.ec` lowering equivalence modules also prove with zero `smt()` calls.

## Quick Verification

From the repository root:

```bash
./proofs/jasmin/check.sh
```

Prerequisites: `jasminc` / `jasmin2ec` (`Jasmin Compiler 2026.09.0`), `easycrypt` (`2026.10`), `z3`, and `cvc5`. When those binaries are not already on `PATH` and `nix` is installed, the script enters a `nix shell` with those packages automatically. For custom installations where the Jasmin EasyCrypt library sits outside standard `../lib/easycrypt/jasmin` or `opam` paths, set `JASMIN_ECLIB=/path/to/easycrypt/jasmin`.

Verification script [`check.sh`](check.sh) performs four checks:

1. Verifies live `libs/crypto_jasmin/jazz/x86_64/*.jazz` and `libs/crypto_jasmin/gen/x86_64/*.s` SHA-256 digests against [`MANIFEST.txt`](MANIFEST.txt), regenerates each `.s` file with `jasminc -arch x86-64 -stack-zero loopSCT -wall`, and confirms byte-for-byte identity (`cmp -s`).
2. Re-runs `jasmin2ec` at both `--compile=typing` and `--compile=lowering` into a temporary directory and diffs the output against [`extracted/`](extracted/) and [`extracted_lowering/`](extracted_lowering/).
3. Verifies [`extracted/`](extracted/), [`extracted_lowering/`](extracted_lowering/), [`proofs/`](proofs/), and the Jasmin EasyCrypt stdlib against [`MANIFEST.txt`](MANIFEST.txt), while auditing all 83 top-level lemmas and rejecting any `admit`, `axiom`, `abort`, or `pragma`.
4. Compiles all 42 theories freshly with `easycrypt compile -no-eco -p Z3 -p CVC5`, failing on any warning or non-zero exit.

To regenerate `extracted/`, `extracted_lowering/`, and `MANIFEST.txt` after updating Jasmin sources, run:

```bash
./proofs/jasmin/extract.sh
```

## Directory Layout

- Verification script `check.sh`: standalone verifier (Bash 4+, coreutils, and awk; zero Python).
- Extraction script `extract.sh`: re-extraction and manifest generation script.
- Checksum manifest `MANIFEST.txt`: tool versions and repo-relative SHA-256 digests for `.jazz`, `.s`, extracted theories, proofs, and Jasmin EasyCrypt stdlib files (`*.ec`).
- Typing extraction directory `extracted/`: generated `--compile=typing` EasyCrypt theories (`Array4.ec`, `Array5.ec`, `Array8.ec`, `WArray32.ec`, `WArray40.ec`, `WArray64.ec`, `Secp256k1_fp.ec`, `Secp256k1_fn.ec`, `P256_fp_mont.ec`, `P256_fn_mont.ec`).
- Lowering extraction directory `extracted_lowering/`: generated `--compile=lowering` EasyCrypt theories (`BArray32.ec`, `BArray40.ec`, `Secp256k1_fp_low.ec`, `Secp256k1_fn_low.ec`, `P256_fp_mont_low.ec`, `P256_fn_mont_low.ec`).
- Proof directory `proofs/`:
  - Theory `Common.ec`: 64-bit radix (`W = 2^64`), little-endian 4/5/8-limb valuations (`val4`, `val5`, `val8`, `load4`, `load4_val`, `store4`), non-wrapping 32-byte pointer validity `valid_ptr32 p := W64.to_uint p + 32 <= W`, carry/borrow/schoolbook row lemmas, and memory frame lemmas.
  - Theory `LoweringCommon.ec`: x86-64 lowered primitive lemmas (`MOV_64`, `CMOVcc_64`, `NOT_64`, `NEG_64`, `AND_64`, `OR_64`, `XOR_64`, `DEC_64`, `IMULr_64`, `TEST_64`, `CMP_64`, `ADD_64`, `ADC_64`, `SUB_64`, `SBB_64`, `SHL_64`, `SHR_64`, `SAR_64`, `SHRD_64`, `ADCX_64`, `set0_64`) and terminating `hint simplify` rules.
  - Math theory `Primes.ec`: axiom-free Pocklington and Morrison primality certificates establishing `prime P_K1_val`, `prime N_K1_val`, `prime P_256_val`, and `prime N_256_val`, plus quadratic-residue completeness (`sqrt_mod_3mod4_complete`) for `p mod 4 = 3`.
  - Termination theory `SafeGCDPoly.ec`: axiom-free Bernstein-Yang SafeGCD 590-divstep termination proof (`safegcd_590_terminates`) via a parameterized convex-hull polyhedral invariant (`M = 9`, `b = 1351/1000`).
  - Algebraic theory `SafeGCD.ec`: pure-integer SafeGCD matrix transition invariants, signed 5x62-bit limb representation (`B62 = 2^62`), signed 128-bit multiply-accumulate (`sg_madd`), and arithmetic shift right by 62 (`sg_asr62`).
  - Word theory `SafeGCDWords.ec`: machine-word 64-bit divsteps (`sg59_divsteps` semantics), 5x62-bit unpack and pack refinements, and final normalization lemmas.
  - Typing proof modules: `Secp256k1_fp_proof.ec`, `Secp256k1_fn_proof.ec`, `P256_fp_mont_proof.ec`, `P256_fn_mont_proof.ec` (arithmetic and selection), `Secp256k1_fp_sqrt_proof.ec`, `P256_fp_sqrt_proof.ec` (square roots), and `Secp256k1_fp_inv_proof.ec`, `Secp256k1_fn_inv_proof.ec`, `P256_fp_inv_proof.ec`, `P256_fn_inv_proof.ec` (SafeGCD inversions).
  - Lowering equivalence and spec-transfer modules: `Secp256k1_fp_low_proof.ec`, `Secp256k1_fn_low_proof.ec`, `P256_fp_mont_low_proof.ec`, `P256_fn_mont_low_proof.ec`, `Secp256k1_fp_sqrt_low_proof.ec`, `P256_fp_sqrt_low_proof.ec`, `Secp256k1_fp_inv_low_proof.ec`, `Secp256k1_fn_inv_low_proof.ec`, `P256_fp_inv_low_proof.ec`, and `P256_fn_inv_low_proof.ec`.

## Properties Established per Kernel

Each top-level theorem (`*_spec` and `*_low_spec`) assumes only `valid_ptr32` for the output and input pointers plus the kernel's input-domain bound below. Arbitrary pointer aliasing (such as `rp = ap`, `rp = bp`, `ap = bp`, or partial overlap) is permitted. Each proof establishes four properties:

1. **Deterministic termination** (`phoare [ ... ] = 1%r`).
2. **Exact functional specification** over Z (`+`, `-`, unary `-`, `*`, squaring, Montgomery multiplication/squaring with `R^{-1} mod P_256`, `to_mont` multiplication by `2^256 mod P_256`, `from_mont`, conditional 4-limb selection on `cond0 = W64.zero`, public square roots, and constant-time SafeGCD modular inverses):
   - Square roots `sfj_k1_fp_sqrt_pub` and `sfj_p256_fp_sqrt_pub` return `res` in `{W64.zero, W64.one}` with `res = W64.one <=> exists y, (y * y) %% M = a %% M`. When `res = W64.one`, the output satisfies `(out * out) %% M = a %% M`; when `res = W64.zero`, `out = 0` (in standard, non-Montgomery limbs).
   - Inversions `sfj_{k1,p256}_{fp,fn}_inv_ct` prove `out = 0` when `a %% M = 0` and `(out * a) %% M = 1` when `a %% M <> 0` (also operating on standard, non-Montgomery limbs).
3. **Canonical output range** `0 <= load4_val Glob.mem outp < M` (`M` in `{P_K1, N_K1, P_256, N_256}`; `cselect` proves exact four-limb equality `load4 Glob.mem outp = ...`, and `sfj_p256_fp_cselect` additionally proves `load4_val` equality).
4. **Memory frame preservation** outside the 32-byte output region:
   `forall j, !(W64.to_uint outp <= j < W64.to_uint outp + 32) => Glob.mem.[j] = m0.[j]`.

### Input Preconditions by Kernel

- **Full 256-bit input range `[0, 2^256)`** (no canonical input precondition required):
  - All 8 `secp256k1_fp` kernels (`sfj_k1_fp_{add,sub,neg,mul,sqr,cselect,inv_ct,sqrt_pub}`)
  - All 4 `secp256k1_fn` kernels (`sfj_k1_fn_{add,sub,mul,inv_ct}`)
  - Montgomery helpers, selection, and square root: `sfj_p256_fp_to_mont`, `sfj_p256_fp_from_mont`, `sfj_p256_fp_cselect`, and `sfj_p256_fp_sqrt_pub`
- **Canonical input range (`< P_256` or `< N_256`)** (documented preconditions explicitly assumed in the theorem hypotheses):
  - Field kernels `sfj_p256_fp_{add,sub,neg,mul_mont,sqr_mont,inv_ct}` and round-trip theorem `p256_fp_mont_roundtrip` (`< P_256`)
  - Scalar kernels `sfj_p256_fn_{add,sub,mul,inv_ct}` (`< N_256`)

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

## Relationship to Existing Selûne Audits and Scope Boundaries

- Lean audit file `spec/JasminSilverfireProofAudit.lean` establishes standalone mathematical identities, SafeGCD step-count bounds, ABI byte offsets, and retry-window facts in Lean 4 without compiler refinement to `.jazz` or `.s` code (explicitly noted as an `L2` model boundary in that file). Directory `proofs/jasmin/` closes that functional refinement link for all 26 exported x86-64 field and scalar arithmetic kernels in `secp256k1_{fp,fn}.jazz` and `p256_{fp,fn}_mont.jazz` at both `--compile=typing` and `--compile=lowering`, including proving prime certificates and the 590-divstep SafeGCD termination theorem (`safegcd_590_terminates`) inside EasyCrypt.
- **Trusted Computing Base (TCB):** EasyCrypt (`2026.10`) kernel, `Z3` (`5.4.1`), `CVC5` (`1.4.2`), Jasmin `eclib` (`JModel_x86` / `JMemory` / `JArray`), and `jasmin2ec` (`2026.09.0`).
- **Scope exclusions (field and scalar arithmetic only):**
  - Point, signing, and verification modules (`secp256k1_point_{ct,pub}.jazz`, `p256_point_{ct,pub}.jazz`), ECDSA/BIP-340 logic, and ARMv8-A kernels under `libs/crypto_jasmin/jazz/aarch64/` are out of scope here.
  - Compiler pass verification: post-lowering passes (register allocation, `-stack-zero loopSCT`, assembly emission) are below `jasmin2ec --compile=lowering` and rely on the Jasmin `2026.09.0` Coq-verified compiler (`jasminc`), cross-checked via bit-identical `.s` reproduction in `check.sh`.
  - Timing side channels: constant-time, speculative constant-time, and hardware timing properties are out of scope here and checked separately by `jasmin-ct` in `libs/crypto_jasmin/Makefile`.
