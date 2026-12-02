# Primary Source 06 — Formosa `libjade`, `formosa-25519`, `libjbn`, and Idiomatic Multi-Limb ECC Patterns in Jasmin

## Provenance & Repositories Harvested (`gh` API, `2026-12-01`)

| Repository | Scope & Last Pushed | Key Harvested Artifacts |
|---|---|---|
| `formosa-crypto/formosa-libjade` | Unified Formosa verified crypto library (ML-KEM FIPS 203, ML-DSA FIPS 204, SHA-3/SHAKE FIPS 202; pushed `2026-11-25`) | `README.md`, `docs/assurance.md` (ProvSec lattice, validation, TCB), `src/Makefile`, `asm/*/*_sct.s` |
| `formosa-crypto/formosa-25519` | Formally verified Jasmin X25519 (`ref4`, `ref5`, and `mulx` ADX/BMI2; pushed `2026-10-07`) | `src/crypto_scalarmult/curve25519/amd64/mulx/{mul4,reduce4,sqr4,invert4}.jinc`, `common/64/add4.jinc`, `scalarmult.jazz`, `include/api.h`, EasyCrypt proofs |
| `formosa-crypto/libjbn` | Generic multi-limb BigNum & Montgomery prime-field library in Jasmin with EasyCrypt proofs (pushed `2026-11-22`) | `src/amd64/ref/{bn_mulxr@n,fp_mont@fp,fp_pm@fp}.jinc`, `examples/simple_tests/fp_ctx/fp_ctx_mulxr4.jazz`, `examples/schnorr-zk/src/{Makefile,schnorr_protocol.h}` |
| `MQuaresma/jasmin` (`cryptoline-mc`) & `fmlab-iis/cryptoline` | Jazzline CCS 2025 annotated Jasmin + CryptoLine (`Singular` + SMT) verification | `examples/openssl/x25519/x86_64/x25519_fe64_sqr.cl`, X25519 `mulx` Jazzline proofs |

*Search Honesty Note:* Direct GitHub searches across `formosa-crypto` and public repositories (`secp256k1 extension:jazz`, `p256 extension:jazz`, `jasmin ecdsa`) confirm that **no production Formosa `secp256k1` or `NIST P-256` ECDSA Jasmin library is published upstream yet**; `formosa-25519` covers Curve25519 (`2^255 - 19`), and `libjbn` provides generic parameterized `nlimbs=4` Montgomery (`fp_mont@fp.jinc`) and pseudo-Mersenne (`fp_pm@fp.jinc`) prime-field templates directly adaptable to `P-256` and `secp256k1`!

---

## 1. Idiomatic `x86-64` `4×64` Multi-Limb Patterns (`MULX` / `ADCX` / `ADOX`)

### 1.1 Dual-Carry-Chain Operand Scanning (`libjbn` `bn_mulxr@n.jinc` & `formosa-25519` `mul4.jinc`)
On modern Intel/AMD x86-64 (`BMI2` + `ADX`, verified available on `huginn`), two completely independent carry flags (`CF` via `#ADCX` and `OF` via `#ADOX`) plus flag-preserving `#MULX` allow interleaving low-half and high-half partial products with zero false carry dependencies:

```jasmin
// From formosa-crypto/libjbn (src/amd64/ref/bn_mulxr@n.jinc) — 4-limb register-resident row0:
#[safety = { requires = is_arr_init(b, 0, 8*nlimbs), ensures = is_arr_init(t, 0, 8*(nlimbs+1)) }]
inline fn __mulr_row0(reg u64 a, reg const ptr u64[nlimbs] b) -> reg u64[2*nlimbs] {
  inline int i;
  reg bool cf;
  reg u64 _zero lo;
  reg u64[2*nlimbs] t;

  _, cf, _, _, _, _zero = #set0();          // clears CF and materializes 0 via XOR
  t[1], t[0] = #MULX(a, b[0]);              // (hi, lo) = a * b[0], flags untouched
  for i = 1 to nlimbs {
    t[i + 1], lo = #MULX(a, b[i]);
    cf, t[i] = #ADCX(t[i], lo, cf);
  }
  cf, t[nlimbs] = #ADCX(t[nlimbs], _zero, cf); // cf == 0 invariant at row boundary
  return t;
}
```

For subsequent rows (`k = 1..3`) and reduction (`formosa-25519/src/.../mulx/reduce4.jinc`):
```jasmin
// Interleaved ADOX (low-limb chain, OF) + ADCX (high-limb chain, CF):
( hi, lo ) = #MULX( _38, r[0] );
of, h[0]   = #ADOX( h[0], lo, of );
cf, h[1]   = #ADCX( h[1], hi, cf );
...
_, r[0]    = #ADCX( r[0], z, cf );
_, r[0]    = #ADOX( r[0], z, of );
```
- **Every row starts and ends with `cf = 0` and `of = 0`:** This invariant eliminates cross-row flag liveness (keeping register allocation clean) and directly feeds Jazzline/CryptoLine SMT assertions (`!cf && !of`).
- **Branchless carry folding (`add4.jinc` / `reduce4.jinc`):**
  ```jasmin
  _, z -= z - cf;   // SBB z, z  => z = cf ? 0xFFFF_FFFF_FFFF_FFFF : 0
  z &= 38;          // mask constant (for secp256k1: C = 0x1_0000_03D1)
  h[0] += z;
  ```
  Zero conditional jumps, 100% `DOIT`, and trivially discharges `jasmin-ct --doit`.

### 1.2 Generic Parameterized 4-Limb Montgomery Fields (`libjbn` `fp_mont@fp.jinc`)
`formosa-crypto/libjbn` emulates parametric modules using Jasmin namespaces (`fp_ctx_mulxr4.jazz`):
- Instantiates `param int nlimbs = 4;`, binds `MUL::` to `bn_mulxr@n.jinc` (register-resident `MULX`/`ADCX`/`ADOX` for `<= 6` limbs), and instantiates `FPM::` from `fp_mont@fp.jinc`.
- Stores packed Montgomery constants `(P || R - P)` and `-P^{-1} mod 2^64` (`CTX_U0`) in a read-only context array (`ctx`).
- **Direct adaptation for Selûne `NIST P-256` (`p = 2^256 - 2^224 + 2^192 + 2^96 - 1`):**
  - Because `p_256 mod 2^64 = 0xFFFF_FFFF_FFFF_FFFF`, the Montgomery inverse constant is **`-p_256^{-1} mod 2^64 = 1`**!!
  - That means each of the 4 CIOS/SOS Montgomery reduction iterations requires **ZERO multiply to compute `m_i = t_i * 1 mod 2^64 = t_i`**, and multiplying `m_i * p_256` exploits `p_256`'s sparse limbs (`[0xFFFF_FFFF_FFFF_FFFF, 0x0000_0000_FFFF_FFFF, 0, 0xFFFF_FFFF_0000_0001]`) — the exact reason OpenSSL `ecp_nistz256` runs `P-256` verify in `38 µs` and sign in `14.8 µs`!
- **Direct adaptation for Selûne `secp256k1` (`p = 2^256 - 2^32 - 977`):**
  - `2^256 ≡ c = 0x1_0000_03D1 (mod p)` (33-bit constant!). Folding the upper 4 limbs `r[0..3]` of a 512-bit product into the lower 4 limbs `h[0..3]` mirrors `formosa-25519`'s `__reduce4` (`_38` -> `0x1000003D1` in one 64-bit register!), costing just **4 `MULX` + 8 `ADCX`/`ADOX`** plus one final branchless `CMOV` conditional subtraction of `p` to guarantee canonical `[0, p-1]` (`CAG-03`).

---

## 2. ARMv8-A (`aarch64`) Multi-Limb Arithmetic Reality Check (`v2026.09.0`)

Because our source audit of `jasmin-lang/jasmin` `v2026.09.0` (`05-jasmin-2026-09-compiler-and-armv8a.md`) proved that **`-arch armv8a` currently omits `UMULH` and `SBC`/`SBCS`**:
1. **What works TODAY in stock `jasminc -arch armv8a`:**
   - Full 64-bit add-with-carry chains: `cf, h[0] = a[0] + b[0];` (`ADDS`) and `cf, h[i] += b[i] + cf;` (`ADCS`), final `_, h[3] += b[3] + cf;` (`ADC`), plus branchless `CSEL` (`r = alt if cf;`) and `MUL`/`MADD`/`MSUB` (`64×64 -> low 64`, `32×32 -> 64` widening when operands are `< 2^32`).
   - A `9×29` or `8×32` or `5×52` (split 26-bit halves) field kernel compiles cleanly in stock `jasminc -arch armv8a` with `MUL`/`MADD` + `ADDS`/`ADCS` + `CSEL`, passing `jasmin-ct --arch=armv8a --doit` and `-stack-zero loop`.
2. **What requires either an upstream Jasmin PR or C11 `__uint128_t` + CryptoLine/BINSEC on ARM64:**
   - True **`4×64` AArch64 `MUL` + `UMULH` + `ADDS` + `ADCS` + `SUBS` + `SBCS`** (which is required to match `libsecp256k1` `18.6 µs` and OpenSSL `ecp_nistz256-armv8` `38.2 µs` on `muninn`) requires `UMULH` and `SBCS`.
   - **Recommended Selûne Dual-Track for `ARMv8-A`:**
     - **Immediate:** Keep a stock `jasminc -arch armv8a` `ADD`/`ADCS`/`CSEL` + `MADD` kernel to exercise the Coq-verified ARMv8-A pipeline, AND evaluate a clean C11 `__uint128_t` 4×64 kernel (compiled with `clang -O2` to exact `MUL`/`UMULH`/`ADDS`/`ADCS`/`SBCS`/`CSEL`, verified via `check_ct_asm.sh` + CryptoLine + `BINSEC/Rel` + `CBMC` + `dudect`) OR patch/upstream `UMULH`/`SBC`/`SBCS` (~100 lines of Coq) into Jasmin `armv8a` so both architectures get true `4×64` Coq-compiled assembly!

---

## 3. C ABI Wrappers, Stack Zeroization, and Makefile Integration

### 3.1 Clean C Header Wrapping (`formosa-25519` & `libjbn` Pattern)
Both `formosa-25519` (`include/api.h`) and `libjbn` (`schnorr_protocol.h`) expose Jasmin `export fn` symbols as plain `extern` C functions operating on fixed-size `uint64_t *` / `uint8_t *` caller buffers (zero dynamic allocation, matching `libs/crypto_ffi/csrc/mbcrypto.h`):

```c
/* Minimal C ABI contract for Selune Jasmin field kernels (SysV AMD64 & AAPCS64) */
extern void sf_secp256k1_fe_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sf_secp256k1_fe_sqr(uint64_t out[4], const uint64_t a[4]);
extern void sf_p256_mont_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sf_p256_mont_sqr(uint64_t out[4], const uint64_t a[4]);
```

### 3.2 Canonical Build & Verification Invocation (`libjade` + `libjbn` Makefile Pattern)
```makefile
# Compile Jasmin -> .s with stack zeroization, namespace includes, and assembler-local .L labels
JASMINC ?= jasminc
JASMIN_CT ?= jasmin-ct
JASMIN_SAFETY ?= jasmin-checksafety

# x86-64 (full CT + DOIT + SCT + safety + loopSCT stack zeroization):
$(JASMIN_CT) --arch=x86-64 --doit --sct -I Selune=$(SRCDIR) kernel_x86_64.jazz
$(JASMIN_SAFETY) --arch=x86-64 -I Selune=$(SRCDIR) --param "sf_p256_mont_mul>out,a,b;" kernel_x86_64.jazz
$(JASMINC) -arch x86-64 -stack-zero loopSCT -lazy-regalloc -I Selune=$(SRCDIR) kernel_x86_64.jazz -o kernel_x86_64.s

# ARMv8-A (CT + DIT + loop stack zeroization; safety/SCT verified externally via CryptoLine + BINSEC/Rel):
$(JASMIN_CT) --arch=armv8a --doit -I Selune=$(SRCDIR) kernel_armv8a.jazz
$(JASMINC) -arch armv8a -stack-zero loop -lazy-regalloc -I Selune=$(SRCDIR) kernel_armv8a.jazz -o kernel_armv8a.s
```

- **Assembling & Linking into `libs/crypto_ffi/csrc/libmbcrypto.a`:**
  Assemble `.s -> .o` with `clang -c` (with `.note.GNU-stack` non-executable stack check) and link directly into `libmbcrypto.a` / `libmbcrypto.so`, eliminating any C-compiler optimization pass over secret arithmetic (`CAG-18`, `CAG-19`)!
- **Libjade Assurance Alignment (`docs/assurance.md`):**
  Every `libjade` artifact pairs: (1) KAT + Valgrind memcheck (`L0`), (2) `jasmin-ct --doit --sct` + `-stack-zero` (`L2`), (3) EasyCrypt / Jazzline functional correctness + safety (`L2`/`L3`), and (4) explicit TCB disclosure (never claiming CT preservation is proved in the current Rocq compiler cone). Selûne extends this with `CBMC + Bitwuzla` on the C shim, `BINSEC/Rel` on the final ELF binary, dual-host `dudect` (including pre-mined SF-01 boundary fixtures), `Tribble` fuzzing, and `MARS 1.0` SHA-256 `code_pin` receipts (`CAG-01`..`CAG-36`).
