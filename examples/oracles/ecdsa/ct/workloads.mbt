// Pre-generated symmetric fixed vs random high-Hamming-weight secret input pools
// and constant-time / clean-baseline / deliberately-leaky-positive-control workloads.
//
// Covers the full native ECDSA signing secret arithmetic path (secp256k1 & P-256):
// - Scalar base multiplication (`scalar_mul_base_ct_{secp256k1,p256}`)
// - Secret scalar inversion (`SecretScalar{Secp256k1,P256}::ct_inv`)
// - Secret signing `s = k^-1 * (z + r * d) mod n` (`SecretScalar{Secp256k1,P256}::ct_sign_s`)
// - Low-S normalization (`normalize_low_s_secp256k1`, `normalize_low_s_typed_p256`)
// - Projective-to-affine `Z^-1` on actual signing output `R = [k]G` (`to_affine`)
// - Prime-field inversion (`FpSecp256k1::inv_ct`, `FpP256::inv_ct`)
// - Pure-MoonBit RFC 6979 HMAC-SHA-256 nonce derivation (`SecretScalar*::derive_rfc6979_k`)
// - C guarded-arena RFC 6979 HMAC-DRBG (`mbcrypto_rfc6979_sha256_derive_k`)
// - Core CT primitives (`ct_lookup_u256`, `ct_lt_u256`, `reduce_u512_mod_p_secp256k1`)
//
// Both class 0 and class 1 pools are dynamically heap-allocated in period-4 balanced
// order (preventing compile-time constant folding into immortal .rodata singletons
// and equalizing 64-byte L1D cache-line alignment phases). No cherry-picked
// fixed-input evasions are used; every workload records its exact class 0 and
// class 1 definitions honestly in the emitted receipt.

///|
fn popcount_u64(v : UInt64) -> Int {
  let mut x = v
  let mut c = 0
  while x != 0UL {
    x = x & (x - 1UL)
    c = c + 1
  }
  c
}

///|
fn popcount_u256(u : @core.U256) -> Int {
  popcount_u64(u.l0) +
  popcount_u64(u.l1) +
  popcount_u64(u.l2) +
  popcount_u64(u.l3)
}

///|
/// Construct a genuine heap-allocated `U256` equal to `1` via runtime `black_box_u64`
/// so its MoonBit object header has normal mutable heap refcount (matching class 1).
fn heap_u256_one() -> @core.U256 {
  let one = black_box_u64(1UL)
  let zero = black_box_u64(0UL)
  @core.U256::from_limbs(one, zero, zero, zero)
}

///|
/// Construct a genuine heap-allocated `U256` equal to `0` via runtime `black_box_u64`.
fn heap_u256_zero() -> @core.U256 {
  let zero = black_box_u64(0UL)
  @core.U256::from_limbs(zero, zero, zero, zero)
}

///|
/// Clone a `U256` into a fresh runtime heap allocation so symmetric fixed/random
/// pools share identical mimalloc slab and 64-byte L1D cache-line split parity.
fn heap_clone_u256(u : @core.U256) -> @core.U256 {
  @core.U256::from_limbs(
    black_box_u64(u.l0),
    black_box_u64(u.l1),
    black_box_u64(u.l2),
    black_box_u64(u.l3),
  )
}

///|
/// Generate a random high-Hamming-weight (>= 120 set bits) 256-bit value
/// strictly in `[2, bound - 1]`.
fn gen_high_hw_u256_below(
  rng : SplitMix64,
  bound : @core.U256,
) -> @core.U256 {
  for _attempt = 0; _attempt < 10000; _attempt = _attempt + 1 {
    let l0 = rng.next_u64()
    let l1 = rng.next_u64()
    let l2 = rng.next_u64()
    let l3 = rng.next_u64()
    let cand = @core.U256::from_limbs(l0, l1, l2, l3)
    if @core.ct_lt_u256(cand, bound).to_bool() &&
      !@core.ct_is_zero_u256(cand).to_bool() &&
      cand != @core.U256::one() &&
      popcount_u256(cand) >= 120 {
      return cand
    }
  }
  @core.U256::from_limbs(
    black_box_u64(0xDEAD_BEEF_CAFE_BABEUL),
    black_box_u64(0xF0E1_D2C3_B4A5_9687UL),
    black_box_u64(0x7F6E_5D4C_3B2A_1908UL),
    black_box_u64(0x7FFF_FFFF_FFFF_FFFFUL),
  )
}

///|
/// Generate a random high-S scalar strictly in `(half_n, n - 1]` for
/// exercising the conditional negation path of `normalize_low_s_secp256k1`.
fn gen_high_s_secp256k1(rng : SplitMix64) -> @field.NonZeroScalarSecp256k1 {
  let n = @field.secp256k1_n()
  let half_n = @field.secp256k1_half_n()
  for _attempt = 0; _attempt < 10000; _attempt = _attempt + 1 {
    let l0 = rng.next_u64()
    let l1 = rng.next_u64()
    let l2 = rng.next_u64()
    let l3 = rng.next_u64() | 0x8000_0000_0000_0000UL
    let cand = @core.U256::from_limbs(l0, l1, l2, l3)
    if @core.ct_lt_u256(half_n, cand).to_bool() &&
      @core.ct_lt_u256(cand, n).to_bool() &&
      popcount_u256(cand) >= 120 {
      match @field.NonZeroScalarSecp256k1::from_u256_checked(cand) {
        Ok(s) => return s
        Err(_) => ()
      }
    }
  }
  match
    @field.NonZeroScalarSecp256k1::from_u256_checked(
      @core.U256::from_limbs(
        black_box_u64(0xBFD2_5E8C_D036_4140UL),
        black_box_u64(0xBAAE_DCE6_AF48_A03BUL),
        black_box_u64(0xFFFF_FFFF_FFFF_FFFEUL),
        black_box_u64(0xFFFF_FFFF_FFFF_FFFFUL),
      ),
    ) {
    Ok(s) => s
    Err(_) => abort("unreachable valid high-S secp256k1 fallback")
  }
}

///|
/// Generate a random high-S scalar strictly in `(half_n, n - 1]` for P-256
/// `normalize_low_s_typed_p256`.
fn gen_high_s_p256(rng : SplitMix64) -> @field.NonZeroScalarP256 {
  let n = @field.p256_n()
  let half_n = @field.p256_half_n()
  for _attempt = 0; _attempt < 10000; _attempt = _attempt + 1 {
    let l0 = rng.next_u64()
    let l1 = rng.next_u64()
    let l2 = rng.next_u64()
    let l3 = rng.next_u64() | 0x8000_0000_0000_0000UL
    let cand = @core.U256::from_limbs(l0, l1, l2, l3)
    if @core.ct_lt_u256(half_n, cand).to_bool() &&
      @core.ct_lt_u256(cand, n).to_bool() &&
      popcount_u256(cand) >= 120 {
      match @field.NonZeroScalarP256::from_u256_checked(cand) {
        Ok(s) => return s
        Err(_) => ()
      }
    }
  }
  match
    @field.NonZeroScalarP256::from_u256_checked(
      @core.U256::from_limbs(
        black_box_u64(0xF3B9_CAC2_FC63_2550UL),
        black_box_u64(0xBCE6_FAAD_A717_9E84UL),
        black_box_u64(0xFFFF_FFFF_FFFF_FFFFUL),
        black_box_u64(0xFFFF_FFFF_0000_0000UL),
      ),
    ) {
    Ok(s) => s
    Err(_) => abort("unreachable valid high-S P-256 fallback")
  }
}

///|
fn must_secret_secp256k1(b : Bytes) -> @field.SecretScalarSecp256k1 {
  match @field.SecretScalarSecp256k1::from_be_bytes(b) {
    Ok(k) => k
    Err(_) => abort("invalid secp256k1 secret scalar in CT harness")
  }
}

///|
fn must_secret_p256(b : Bytes) -> @field.SecretScalarP256 {
  match @field.SecretScalarP256::from_be_bytes(b) {
    Ok(k) => k
    Err(_) => abort("invalid P-256 secret scalar in CT harness")
  }
}

///|
fn must_fp_secp256k1(u : @core.U256) -> @field.FpSecp256k1 {
  match @field.FpSecp256k1::from_u256_checked(u) {
    Ok(x) => x
    Err(_) => abort("invalid FpSecp256k1 element in CT harness")
  }
}

///|
fn must_fp_p256(u : @core.U256) -> @field.FpP256 {
  match @field.FpP256::from_u256_checked(u) {
    Ok(x) => x
    Err(_) => abort("invalid FpP256 element in CT harness")
  }
}

///|
fn must_nz_secp256k1(u : @core.U256) -> @field.NonZeroScalarSecp256k1 {
  match @field.NonZeroScalarSecp256k1::from_u256_checked(u) {
    Ok(s) => s
    Err(_) => abort("invalid NonZeroScalarSecp256k1 in CT harness")
  }
}

///|
fn must_nz_p256(u : @core.U256) -> @field.NonZeroScalarP256 {
  match @field.NonZeroScalarP256::from_u256_checked(u) {
    Ok(s) => s
    Err(_) => abort("invalid NonZeroScalarP256 in CT harness")
  }
}

///|
fn must_digest32(u : @core.U256) -> @ct.Digest32 {
  match @ct.Digest32::from_bytes(u.to_be_bytes()) {
    Some(d) => d
    None => abort("invalid Digest32 in CT harness")
  }
}

///|
/// Deliberately leaky secret-bit-branching scalar loop (POSITIVE CONTROL).
/// For every secret bit == 1, executes extra FpSecp256k1 multiplication work;
/// for bit == 0, skips the branch completely.
/// MUST trigger a strong timing leak (|t| > 10.0) between k = 1 and high-HW k.
pub fn leaky_secret_bit_branch_control(secret_k : @core.U256) -> UInt64 {
  let limbs : FixedArray[UInt64] = [
    secret_k.l0,
    secret_k.l1,
    secret_k.l2,
    secret_k.l3,
  ]
  let mut acc = @field.FpSecp256k1::from_u64(3UL)
  let step = @field.FpSecp256k1::from_u64(7UL)
  for limb_idx = 0; limb_idx < 4; limb_idx = limb_idx + 1 {
    let limb = limbs[limb_idx]
    for bit = 0; bit < 64; bit = bit + 1 {
      acc = acc.sqr()
      if ((limb >> bit) & 1UL) == 1UL {
        // Deliberate secret-dependent branch executing extra field work.
        acc = acc.mul(step).add(step)
      }
    }
  }
  let out = acc.to_u256()
  out.l0 ^ out.l3
}

///|
pub struct WorkloadSuiteResults {
  shipped_ct : Array[WorkloadMeasurement]
  clean_baseline : WorkloadMeasurement
  positive_control : WorkloadMeasurement
  positive_control_vartime_inv : WorkloadMeasurement
}

///|
/// Deliberate variable-time inversion positive control modeling audit mutant `10 M07`:
/// swaps constant-time `ct_inv` for public variable-time `NonZeroScalarSecp256k1::inv_public`
/// (binary extended GCD) on `k = 1` vs random high-Hamming-weight `k`, proving `dudect`
/// catches `|t| > 4.5` (typically `|t| >> 50`) cleanly.
pub fn run_vartime_inv_positive_control(
  warmup_samples : Int,
  measured_samples : Int,
  timer_step_ticks? : UInt64 = 0UL,
) -> WorkloadMeasurement {
  let pool_size = 64
  let rng = SplitMix64::new(0x1007_D0DE_C700_0007UL)
  let secp_n = @field.secp256k1_n()
  let init_nz = must_nz_secp256k1(heap_u256_one())
  let fixed_k_nz = FixedArray::make(pool_size, init_nz)
  let rand_k_nz = FixedArray::make(pool_size, init_nz)
  for i = 0; i < pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_k_nz[i] = must_nz_secp256k1(heap_u256_one())
      rand_k_nz[i] = must_nz_secp256k1(gen_high_hw_u256_below(rng, secp_n))
    } else {
      rand_k_nz[i] = must_nz_secp256k1(gen_high_hw_u256_below(rng, secp_n))
      fixed_k_nz[i] = must_nz_secp256k1(heap_u256_one())
    }
  }
  measure_workload_shared(
    "positive_control.m07_vartime_inv_public_on_secret_k",
    "positive_control",
    "fixed secret nonce k = 1 via NonZeroScalarSecp256k1::inv_public (1 GCD step)",
    "random high-Hamming-weight secret nonce k via NonZeroScalarSecp256k1::inv_public (~500 GCD steps)",
    warmup_samples,
    measured_samples,
    1,
    0x1111_2222_3333_4460UL,
    timer_step_ticks,
    fixed_k_nz,
    rand_k_nz,
    fn(k_nz) {
      let inv = k_nz.inv_public()
      let u = inv.to_u256()
      u.l0 ^ u.l3
    },
  )
}

///|
/// Dedicated SF-01 regression dudect workload for natural P-256 first-candidate
/// RFC 6979 rejection (`T >= n_p256` on first DRBG draw):
/// - Class A (accepted first candidate): `d = 0000...0001`, `digest = 0000...0002`,
///   `order = p256_n`, `retry_idx = 0`.
/// - Class B (natural rejected first candidate): `d = 0000...0001`,
///   `digest = 0000000000000000000000000000000000000000000000000000000094695db3`,
///   `order = p256_n`, `retry_idx = 0`.
pub fn run_sf01_p256_natural_reject_dudect(
  warmup_samples : Int,
  measured_samples : Int,
  timer_step_ticks? : UInt64 = 0UL,
) -> WorkloadMeasurement {
  let vault_pool_size = 16
  let p256_n_bytes = @field.p256_n().to_be_bytes()
  let alloc_vault_handle = fn(b : Bytes) -> UInt64 {
    let h = c_vault_alloc_secret(b)
    if h == 0UL {
      abort(
        "failed to allocate C guarded secret arena slot for SF-01 P-256 RFC 6979 CT workload",
      )
    }
    h
  }
  let mk_digest_a = fn() -> Bytes {
    @core.U256::from_limbs(
      black_box_u64(2UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
    ).to_be_bytes()
  }
  let mk_digest_b = fn() -> Bytes {
    @core.U256::from_limbs(
      black_box_u64(0x9469_5db3UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
    ).to_be_bytes()
  }
  let init_pair : (UInt64, Bytes) = (0UL, mk_digest_a())
  let pool_a = FixedArray::make(vault_pool_size, init_pair)
  let pool_b = FixedArray::make(vault_pool_size, init_pair)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      pool_a[i] = (
        alloc_vault_handle(heap_u256_one().to_be_bytes()),
        mk_digest_a(),
      )
      pool_b[i] = (
        alloc_vault_handle(heap_u256_one().to_be_bytes()),
        mk_digest_b(),
      )
    } else {
      pool_b[i] = (
        alloc_vault_handle(heap_u256_one().to_be_bytes()),
        mk_digest_b(),
      )
      pool_a[i] = (
        alloc_vault_handle(heap_u256_one().to_be_bytes()),
        mk_digest_a(),
      )
    }
  }
  let res = measure_workload_shared(
    "crypto_ffi.mbcrypto_rfc6979_sha256_derive_k[p256_sf01_natural_reject]",
    "shipped_ct",
    "SF-01 Class A (accepted first P-256 candidate): d=0000..0001, digest=0000..0002, order=p256_n, retry_idx=0",
    "SF-01 Class B (natural rejected first P-256 candidate): d=0000..0001, digest=0000..94695db3, order=p256_n, retry_idx=0",
    warmup_samples,
    measured_samples,
    1,
    0x1111_2222_3333_445FUL,
    timer_step_ticks,
    pool_a,
    pool_b,
    fn(pair) {
      let (d_handle, digest_bytes) = pair
      let kh = c_vault_derive_rfc6979_and_free(
        d_handle, digest_bytes, p256_n_bytes,
      )
      if kh == 0UL {
        abort(
          "C mbcrypto_rfc6979_sha256_derive_k[p256_sf01_natural_reject] failed in CT harness",
        )
      }
      kh
    },
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    let (ha, _) = pool_a[i]
    let (hb, _) = pool_b[i]
    ignore(c_vault_free_secret(ha))
    ignore(c_vault_free_secret(hb))
  }
  res
}

///|
/// Run the full empirical dudect timing suite covering every secret signing
/// arithmetic primitive (secp256k1 & P-256), projective `R.to_affine` `Z^-1`,
/// pure-MoonBit & C guarded-arena RFC 6979 HMAC-DRBG, clean baseline, and
/// deliberately leaky secret-bit-branching positive control.
pub fn run_full_ct_suite(
  warmup_samples : Int,
  measured_samples : Int,
  timer_step_ticks? : UInt64 = 0UL,
) -> WorkloadSuiteResults {
  let pool_size = 512
  let vault_pool_size = 16 // 16 * 2 = 32 live slots + 1 transient k slot <= MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS (64)
  let rng = SplitMix64::new(0x5E10_ECDA_C700_0001UL)

  let secp_n = @field.secp256k1_n()
  let secp_p = @field.secp256k1_p()
  let p256_n = @field.p256_n()
  let p256_p = @field.p256_p()

  // Fixed public signing context `(r, z, digest)` shared across class 0 & class 1
  // so only secret inputs `(k, d)` vary between classes.
  let pub_digest = must_digest32(
    @core.U256::from_limbs(
      black_box_u64(0x9A8B_7C6D_5E4F_3021UL),
      black_box_u64(0x1122_3344_5566_7788UL),
      black_box_u64(0xAABB_CCDD_EEFF_0011UL),
      black_box_u64(0x2468_ACE0_1357_9BDFUL),
    ),
  )
  let pub_digest_bytes = pub_digest.to_bytes()
  let pub_z_secp = @field.bits2int_mod_n_secp256k1(pub_digest)
  let pub_z_p256 = @field.bits2int_mod_n_p256(pub_digest)
  let pub_r_secp = must_nz_secp256k1(
    @core.U256::from_limbs(
      black_box_u64(0x59F2_815B_16F8_1798UL),
      black_box_u64(0x029B_FCDB_2DCE_28D9UL),
      black_box_u64(0x55A0_6295_CE87_0B07UL),
      black_box_u64(0x79BE_667E_F9DC_BBACUL),
    ),
  )
  let pub_r_p256 = must_nz_p256(
    @core.U256::from_limbs(
      black_box_u64(0xF4A1_3945_D898_C296UL),
      black_box_u64(0x7703_7D81_2DEB_33A0UL),
      black_box_u64(0xF8BC_E6E5_63A4_40F2UL),
      black_box_u64(0x6B17_D1F2_E12C_4247UL),
    ),
  )

  // Allocate symmetric pools in interleaved order with runtime heap objects
  // for BOTH class 0 (honest fixed k = 1 / x = 1 / s = 1 / d = 1) and
  // class 1 (random high-Hamming-weight secrets).
  let init_secp_k = must_secret_secp256k1(heap_u256_one().to_be_bytes())
  let init_p256_k = must_secret_p256(heap_u256_one().to_be_bytes())
  let init_fp_secp = must_fp_secp256k1(heap_u256_one())
  let init_fp_p256 = must_fp_p256(heap_u256_one())
  let init_nz_secp = must_nz_secp256k1(heap_u256_one())
  let init_nz_p256 = must_nz_p256(heap_u256_one())
  let init_u256 = heap_u256_one()
  let init_u512 : @core.U512 = { lo: heap_u256_one(), hi: heap_u256_zero() }
  let init_proj_secp = @curve.scalar_mul_base_ct_secp256k1(init_secp_k)
  let init_proj_p256 = @curve.scalar_mul_base_ct_p256(init_p256_k)

  let init_bytes32 = heap_u256_one().to_be_bytes()
  let fixed_secp_k = FixedArray::make(pool_size, init_secp_k)
  let fixed_secp_k_b = FixedArray::make(pool_size, init_secp_k)
  let rand_secp_k = FixedArray::make(pool_size, init_secp_k)
  let rand_secp_k_bytes : FixedArray[Bytes] = FixedArray::make(
    pool_size, init_bytes32,
  )

  let fixed_secp_sign = FixedArray::make(pool_size, (init_secp_k, init_secp_k))
  let rand_secp_sign = FixedArray::make(pool_size, (init_secp_k, init_secp_k))

  let fixed_p256_k = FixedArray::make(pool_size, init_p256_k)
  let rand_p256_k = FixedArray::make(pool_size, init_p256_k)
  let rand_p256_k_bytes : FixedArray[Bytes] = FixedArray::make(
    pool_size, init_bytes32,
  )

  let fixed_p256_sign = FixedArray::make(pool_size, (init_p256_k, init_p256_k))
  let rand_p256_sign = FixedArray::make(pool_size, (init_p256_k, init_p256_k))

  let fixed_proj_secp = FixedArray::make(pool_size, init_proj_secp)
  let rand_proj_secp = FixedArray::make(pool_size, init_proj_secp)

  let fixed_proj_p256 = FixedArray::make(pool_size, init_proj_p256)
  let rand_proj_p256 = FixedArray::make(pool_size, init_proj_p256)

  let fixed_fp_secp = FixedArray::make(pool_size, init_fp_secp)
  let rand_fp_secp = FixedArray::make(pool_size, init_fp_secp)

  let fixed_fp_p256 = FixedArray::make(pool_size, init_fp_p256)
  let rand_fp_p256 = FixedArray::make(pool_size, init_fp_p256)

  let fixed_low_s_secp = FixedArray::make(pool_size, init_nz_secp)
  let rand_high_s_secp = FixedArray::make(pool_size, init_nz_secp)

  let fixed_low_s_p256 = FixedArray::make(pool_size, init_nz_p256)
  let rand_high_s_p256 = FixedArray::make(pool_size, init_nz_p256)

  let fixed_u256 = FixedArray::make(pool_size, init_u256)
  let rand_u256 = FixedArray::make(pool_size, init_u256)

  let fixed_u512 : FixedArray[@core.U512] = FixedArray::make(
    pool_size, init_u512,
  )
  let rand_u512 : FixedArray[@core.U512] = FixedArray::make(
    pool_size, init_u512,
  )

  let fixed_idx = FixedArray::make(pool_size, 0U)
  let rand_idx = FixedArray::make(pool_size, 1U)

  // Interleaved heap allocation so class 0 and class 1 share identical allocator locality.
  for i = 0; i < pool_size; i = i + 1 {
    let f_u = heap_u256_one()
    let r_u = gen_high_hw_u256_below(rng, secp_n)
    let r_d_secp = gen_high_hw_u256_below(rng, secp_n)
    fixed_u256[i] = f_u
    rand_u256[i] = r_u

    let f_ks = must_secret_secp256k1(heap_u256_one().to_be_bytes())
    let r_u_bytes = r_u.to_be_bytes()
    rand_secp_k_bytes[i] = r_u_bytes
    let r_ks = must_secret_secp256k1(r_u_bytes)
    let f_ds = must_secret_secp256k1(heap_u256_one().to_be_bytes())
    let r_ds = must_secret_secp256k1(r_d_secp.to_be_bytes())
    fixed_secp_k[i] = f_ks
    fixed_secp_k_b[i] = must_secret_secp256k1(heap_u256_one().to_be_bytes())
    rand_secp_k[i] = r_ks
    fixed_secp_sign[i] = (f_ks, f_ds)
    rand_secp_sign[i] = (r_ks, r_ds)

    let r_p256 = gen_high_hw_u256_below(rng, p256_n)
    let r_d_p256 = gen_high_hw_u256_below(rng, p256_n)
    let f_kp = must_secret_p256(heap_u256_one().to_be_bytes())
    let r_p256_bytes = r_p256.to_be_bytes()
    rand_p256_k_bytes[i] = r_p256_bytes
    let r_kp = must_secret_p256(r_p256_bytes)
    let f_dp = must_secret_p256(heap_u256_one().to_be_bytes())
    let r_dp = must_secret_p256(r_d_p256.to_be_bytes())
    fixed_p256_k[i] = f_kp
    rand_p256_k[i] = r_kp
    fixed_p256_sign[i] = (f_kp, f_dp)
    rand_p256_sign[i] = (r_kp, r_dp)

    // Precompute actual signing projective outputs R = [k]G so `to_affine` times
    // projective Z^-1 directly on real signing points without biasing allocator order.
    if ((i >> 1) & 1) == 0 {
      fixed_proj_secp[i] = @curve.scalar_mul_base_ct_secp256k1(f_ks)
      rand_proj_secp[i] = @curve.scalar_mul_base_ct_secp256k1(r_ks)
      fixed_proj_p256[i] = @curve.scalar_mul_base_ct_p256(f_kp)
      rand_proj_p256[i] = @curve.scalar_mul_base_ct_p256(r_kp)
    } else {
      rand_proj_secp[i] = @curve.scalar_mul_base_ct_secp256k1(r_ks)
      fixed_proj_secp[i] = @curve.scalar_mul_base_ct_secp256k1(f_ks)
      rand_proj_p256[i] = @curve.scalar_mul_base_ct_p256(r_kp)
      fixed_proj_p256[i] = @curve.scalar_mul_base_ct_p256(f_kp)
    }

    // Honest fixed-vs-random classes (NO cherry-picked G.x or dense-low-S evasion!)
    fixed_fp_secp[i] = must_fp_secp256k1(heap_u256_one())
    rand_fp_secp[i] = must_fp_secp256k1(gen_high_hw_u256_below(rng, secp_p))

    fixed_fp_p256[i] = must_fp_p256(heap_u256_one())
    rand_fp_p256[i] = must_fp_p256(gen_high_hw_u256_below(rng, p256_p))

    fixed_low_s_secp[i] = must_nz_secp256k1(heap_u256_one())
    rand_high_s_secp[i] = gen_high_s_secp256k1(rng)

    fixed_low_s_p256[i] = must_nz_p256(heap_u256_one())
    rand_high_s_p256[i] = gen_high_s_p256(rng)

    fixed_u512[i] = { lo: heap_u256_one(), hi: heap_u256_zero() }
    let lo = @core.U256::from_limbs(
      rng.next_u64(),
      rng.next_u64(),
      rng.next_u64(),
      rng.next_u64(),
    )
    let hi = @core.U256::from_limbs(
      rng.next_u64(),
      rng.next_u64(),
      rng.next_u64(),
      rng.next_u64(),
    )
    rand_u512[i] = { lo, hi }

    fixed_idx[i] = black_box_u64(0UL).to_uint()
    rand_idx[i] = (1 + rng.next_bounded(15)).reinterpret_as_uint()
  }

  // Re-materialize U256, Fp, NonZeroScalar, and U512 pools in balanced period-4
  // order `(F,R), (F,R), (R,F), (R,F)` so heap objects hit all four 64-byte L1D
  // cache-line alignment phases with exact 25% parity for BOTH class 0 and class 1.
  let raw_fixed_u256 = fixed_u256
  let raw_rand_u256 = rand_u256
  let fixed_u256 = FixedArray::make(pool_size, init_u256)
  let rand_u256 = FixedArray::make(pool_size, init_u256)
  let fixed_secp_k_bal = FixedArray::make(pool_size, init_secp_k)
  let rand_secp_k_bal = FixedArray::make(pool_size, init_secp_k)
  let fixed_p256_k_bal = FixedArray::make(pool_size, init_p256_k)
  let rand_p256_k_bal = FixedArray::make(pool_size, init_p256_k)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_u256[i] = heap_clone_u256(raw_fixed_u256[i])
      rand_u256[i] = heap_clone_u256(raw_rand_u256[i])
      fixed_secp_k_bal[i] = must_secret_secp256k1(heap_u256_one().to_be_bytes())
      rand_secp_k_bal[i] = must_secret_secp256k1(rand_secp_k_bytes[i])
      fixed_p256_k_bal[i] = must_secret_p256(heap_u256_one().to_be_bytes())
      rand_p256_k_bal[i] = must_secret_p256(rand_p256_k_bytes[i])
    } else {
      rand_u256[i] = heap_clone_u256(raw_rand_u256[i])
      fixed_u256[i] = heap_clone_u256(raw_fixed_u256[i])
      rand_secp_k_bal[i] = must_secret_secp256k1(rand_secp_k_bytes[i])
      fixed_secp_k_bal[i] = must_secret_secp256k1(heap_u256_one().to_be_bytes())
      rand_p256_k_bal[i] = must_secret_p256(rand_p256_k_bytes[i])
      fixed_p256_k_bal[i] = must_secret_p256(heap_u256_one().to_be_bytes())
    }
  }
  let fixed_secp_k = fixed_secp_k_bal
  let rand_secp_k = rand_secp_k_bal
  let fixed_p256_k = fixed_p256_k_bal
  let rand_p256_k = rand_p256_k_bal

  let raw_fixed_fp_secp = fixed_fp_secp
  let raw_rand_fp_secp = rand_fp_secp
  let fixed_fp_secp = FixedArray::make(pool_size, init_fp_secp)
  let rand_fp_secp = FixedArray::make(pool_size, init_fp_secp)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_fp_secp[i] = must_fp_secp256k1(
        heap_clone_u256(raw_fixed_fp_secp[i].to_u256()),
      )
      rand_fp_secp[i] = must_fp_secp256k1(
        heap_clone_u256(raw_rand_fp_secp[i].to_u256()),
      )
    } else {
      rand_fp_secp[i] = must_fp_secp256k1(
        heap_clone_u256(raw_rand_fp_secp[i].to_u256()),
      )
      fixed_fp_secp[i] = must_fp_secp256k1(
        heap_clone_u256(raw_fixed_fp_secp[i].to_u256()),
      )
    }
  }

  let raw_fixed_fp_p256 = fixed_fp_p256
  let raw_rand_fp_p256 = rand_fp_p256
  let fixed_fp_p256 = FixedArray::make(pool_size, init_fp_p256)
  let rand_fp_p256 = FixedArray::make(pool_size, init_fp_p256)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_fp_p256[i] = must_fp_p256(
        heap_clone_u256(raw_fixed_fp_p256[i].to_u256()),
      )
      rand_fp_p256[i] = must_fp_p256(
        heap_clone_u256(raw_rand_fp_p256[i].to_u256()),
      )
    } else {
      rand_fp_p256[i] = must_fp_p256(
        heap_clone_u256(raw_rand_fp_p256[i].to_u256()),
      )
      fixed_fp_p256[i] = must_fp_p256(
        heap_clone_u256(raw_fixed_fp_p256[i].to_u256()),
      )
    }
  }

  let raw_fixed_low_s_secp = fixed_low_s_secp
  let raw_rand_high_s_secp = rand_high_s_secp
  let fixed_low_s_secp = FixedArray::make(pool_size, init_nz_secp)
  let rand_high_s_secp = FixedArray::make(pool_size, init_nz_secp)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_low_s_secp[i] = must_nz_secp256k1(
        heap_clone_u256(raw_fixed_low_s_secp[i].to_u256()),
      )
      rand_high_s_secp[i] = must_nz_secp256k1(
        heap_clone_u256(raw_rand_high_s_secp[i].to_u256()),
      )
    } else {
      rand_high_s_secp[i] = must_nz_secp256k1(
        heap_clone_u256(raw_rand_high_s_secp[i].to_u256()),
      )
      fixed_low_s_secp[i] = must_nz_secp256k1(
        heap_clone_u256(raw_fixed_low_s_secp[i].to_u256()),
      )
    }
  }

  let raw_fixed_low_s_p256 = fixed_low_s_p256
  let raw_rand_high_s_p256 = rand_high_s_p256
  let fixed_low_s_p256 = FixedArray::make(pool_size, init_nz_p256)
  let rand_high_s_p256 = FixedArray::make(pool_size, init_nz_p256)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_low_s_p256[i] = must_nz_p256(
        heap_clone_u256(raw_fixed_low_s_p256[i].to_u256()),
      )
      rand_high_s_p256[i] = must_nz_p256(
        heap_clone_u256(raw_rand_high_s_p256[i].to_u256()),
      )
    } else {
      rand_high_s_p256[i] = must_nz_p256(
        heap_clone_u256(raw_rand_high_s_p256[i].to_u256()),
      )
      fixed_low_s_p256[i] = must_nz_p256(
        heap_clone_u256(raw_fixed_low_s_p256[i].to_u256()),
      )
    }
  }

  let raw_fixed_u512 = fixed_u512
  let raw_rand_u512 = rand_u512
  let fixed_u512 : FixedArray[@core.U512] = FixedArray::make(
    pool_size, init_u512,
  )
  let rand_u512 : FixedArray[@core.U512] = FixedArray::make(
    pool_size, init_u512,
  )
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_u512[i] = {
        lo: heap_clone_u256(raw_fixed_u512[i].lo),
        hi: heap_clone_u256(raw_fixed_u512[i].hi),
      }
      rand_u512[i] = {
        lo: heap_clone_u256(raw_rand_u512[i].lo),
        hi: heap_clone_u256(raw_rand_u512[i].hi),
      }
    } else {
      rand_u512[i] = {
        lo: heap_clone_u256(raw_rand_u512[i].lo),
        hi: heap_clone_u256(raw_rand_u512[i].hi),
      }
      fixed_u512[i] = {
        lo: heap_clone_u256(raw_fixed_u512[i].lo),
        hi: heap_clone_u256(raw_fixed_u512[i].hi),
      }
    }
  }

  // 16-entry U256 table for ct_lookup_u256.
  let lookup_table = FixedArray::makei(16, fn(_) {
    @core.U256::from_limbs(
      rng.next_u64(),
      rng.next_u64(),
      rng.next_u64(),
      rng.next_u64(),
    )
  })

  let shipped : Array[WorkloadMeasurement] = []

  // 1. scalar_mul_base_ct_secp256k1
  shipped.push(
    measure_workload_shared(
      "crypto_curve.scalar_mul_base_ct_secp256k1",
      "shipped_ct",
      "fixed secret scalar k = 1",
      "random high-Hamming-weight scalar k in [2, n_secp256k1 - 1]",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4441UL,
      timer_step_ticks,
      fixed_secp_k,
      rand_secp_k,
      fn(k) {
        let p = @curve.scalar_mul_base_ct_secp256k1(k)
        p.is_identity_choice().to_u64()
      },
    ),
  )

  // 2. scalar_mul_base_ct_p256
  shipped.push(
    measure_workload_shared(
      "crypto_curve.scalar_mul_base_ct_p256",
      "shipped_ct",
      "fixed secret scalar k = 1",
      "random high-Hamming-weight scalar k in [2, n_p256 - 1]",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4442UL,
      timer_step_ticks,
      fixed_p256_k,
      rand_p256_k,
      fn(k) {
        let p = @curve.scalar_mul_base_ct_p256(k)
        p.is_identity_choice().to_u64()
      },
    ),
  )

  // 3. SecretScalarSecp256k1::ct_inv (Finding #10: secret k^-1 mod n)
  shipped.push(
    measure_workload_shared(
      "crypto_field.SecretScalarSecp256k1::ct_inv",
      "shipped_ct",
      "fixed secret nonce k = 1",
      "random high-Hamming-weight secret nonce k in [2, n_secp256k1 - 1]",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4451UL,
      timer_step_ticks,
      fixed_secp_k,
      rand_secp_k,
      fn(k) {
        let k_inv = k.ct_inv()
        k_inv.ct_eq(k).to_u64()
      },
    ),
  )

  // 4. SecretScalarSecp256k1::ct_sign_s (Finding #10: secret k^-1 * (z + r * d) mod n)
  shipped.push(
    measure_workload_shared(
      "crypto_field.SecretScalarSecp256k1::ct_sign_s",
      "shipped_ct",
      "fixed secret pair (k = 1, d = 1) with fixed public (r, z)",
      "random high-Hamming-weight secret pair (k, d) with fixed public (r, z)",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4452UL,
      timer_step_ticks,
      fixed_secp_sign,
      rand_secp_sign,
      fn(pair) {
        let (k, d) = pair
        match @field.SecretScalarSecp256k1::ct_sign_s(k, pub_r_secp, d, pub_z_secp) {
          Some(s) => {
            let u = s.to_u256()
            u.l0 ^ u.l3
          }
          None => 0UL
        }
      },
    ),
  )

  // 5. SecretScalarP256::ct_inv (Finding #10: P-256 secret k^-1 mod n)
  shipped.push(
    measure_workload_shared(
      "crypto_field.SecretScalarP256::ct_inv",
      "shipped_ct",
      "fixed secret nonce k = 1",
      "random high-Hamming-weight secret nonce k in [2, n_p256 - 1]",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4453UL,
      timer_step_ticks,
      fixed_p256_k,
      rand_p256_k,
      fn(k) {
        let k_inv = k.ct_inv()
        k_inv.ct_eq(k).to_u64()
      },
    ),
  )

  // 6. SecretScalarP256::ct_sign_s (Finding #10: P-256 secret k^-1 * (z + r * d) mod n)
  shipped.push(
    measure_workload_shared(
      "crypto_field.SecretScalarP256::ct_sign_s",
      "shipped_ct",
      "fixed secret pair (k = 1, d = 1) with fixed public (r, z)",
      "random high-Hamming-weight secret pair (k, d) with fixed public (r, z)",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4454UL,
      timer_step_ticks,
      fixed_p256_sign,
      rand_p256_sign,
      fn(pair) {
        let (k, d) = pair
        match @field.SecretScalarP256::ct_sign_s(k, pub_r_p256, d, pub_z_p256) {
          Some(s) => {
            let u = s.to_u256()
            u.l0 ^ u.l3
          }
          None => 0UL
        }
      },
    ),
  )

  // 7. ProjectivePointSecp256k1::to_affine on signing output R = [k]G (Finding #10: projective Z^-1)
  shipped.push(
    measure_workload_shared(
      "crypto_curve.ProjectivePointSecp256k1::to_affine",
      "shipped_ct",
      "projective signing output R = [1]G (secret Z coordinate from k = 1)",
      "projective signing output R = [k]G (secret Z coordinate from random high-HW k)",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4455UL,
      timer_step_ticks,
      fixed_proj_secp,
      rand_proj_secp,
      fn(pt) {
        match pt.to_affine() {
          Some(aff) => {
            let u = aff.x().to_u256()
            u.l0 ^ u.l3
          }
          None => 0UL
        }
      },
    ),
  )

  // 8. ProjectivePointP256::to_affine on signing output R = [k]G (Finding #10: P-256 projective Z^-1)
  shipped.push(
    measure_workload_shared(
      "crypto_curve.ProjectivePointP256::to_affine",
      "shipped_ct",
      "projective signing output R = [1]G (secret Z coordinate from k = 1)",
      "projective signing output R = [k]G (secret Z coordinate from random high-HW k)",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4456UL,
      timer_step_ticks,
      fixed_proj_p256,
      rand_proj_p256,
      fn(pt) {
        match pt.to_affine() {
          Some(aff) => {
            let u = aff.x().to_u256()
            u.l0 ^ u.l3
          }
          None => 0UL
        }
      },
    ),
  )

  // 9. FpSecp256k1::inv_ct (honest fixed x = 1 vs random high-HW x; no cherry-picked G.x evasion)
  shipped.push(
    measure_workload_shared(
      "crypto_field.FpSecp256k1::inv_ct",
      "shipped_ct",
      "fixed field element x = 1",
      "random high-Hamming-weight field element x in [2, p_secp256k1 - 1]",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4443UL,
      timer_step_ticks,
      fixed_fp_secp,
      rand_fp_secp,
      fn(x) {
        let inv = x.inv_ct()
        let u = inv.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 10. FpP256::inv_ct (Finding #10: P-256 base-field CT inverse)
  shipped.push(
    measure_workload_shared(
      "crypto_field.FpP256::inv_ct",
      "shipped_ct",
      "fixed field element x = 1",
      "random high-Hamming-weight field element x in [2, p_p256 - 1]",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4457UL,
      timer_step_ticks,
      fixed_fp_p256,
      rand_fp_p256,
      fn(x) {
        let inv = x.inv_ct()
        let u = inv.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 11. normalize_low_s_secp256k1 (honest fixed low-S s = 1 vs random high-S s > n/2)
  shipped.push(
    measure_workload_shared(
      "crypto_field.normalize_low_s_secp256k1",
      "shipped_ct",
      "fixed low-S scalar s = 1 (is_high = false)",
      "random high-S scalar s in (n_secp256k1/2, n_secp256k1 - 1] (is_high = true)",
      warmup_samples,
      measured_samples,
      64,
      0x1111_2222_3333_4444UL,
      timer_step_ticks,
      fixed_low_s_secp,
      rand_high_s_secp,
      fn(s) {
        let (norm, _flipped) = @field.normalize_low_s_secp256k1(s)
        let u = norm.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 12. normalize_low_s_typed_p256 (Finding #10: P-256 low-S normalization)
  shipped.push(
    measure_workload_shared(
      "crypto_field.normalize_low_s_typed_p256",
      "shipped_ct",
      "fixed low-S scalar s = 1 (is_high = false)",
      "random high-S scalar s in (n_p256/2, n_p256 - 1] (is_high = true)",
      warmup_samples,
      measured_samples,
      64,
      0x1111_2222_3333_4458UL,
      timer_step_ticks,
      fixed_low_s_p256,
      rand_high_s_p256,
      fn(s) {
        let (norm, _flipped) = @field.normalize_low_s_typed_p256(s)
        let u = norm.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 13. Pure-MoonBit RFC 6979 nonce derivation (secp256k1) (Finding #10)
  shipped.push(
    measure_workload_shared(
      "crypto_field.SecretScalarSecp256k1::derive_rfc6979_k",
      "shipped_ct",
      "fixed secret signing key d = 1 with fixed public digest",
      "random high-Hamming-weight secret key d in [2, n_secp256k1 - 1] with fixed public digest",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4459UL,
      timer_step_ticks,
      fixed_secp_k,
      rand_secp_k,
      fn(d) {
        match d.derive_rfc6979_k(pub_digest, retry_idx=0) {
          Ok(k_sec) => k_sec.ct_eq(d).to_u64()
          Err(_) => 2UL
        }
      },
    ),
  )

  // 14. Pure-MoonBit RFC 6979 nonce derivation (P-256) (Finding #10)
  shipped.push(
    measure_workload_shared(
      "crypto_field.SecretScalarP256::derive_rfc6979_k",
      "shipped_ct",
      "fixed secret signing key d = 1 with fixed public digest",
      "random high-Hamming-weight secret key d in [2, n_p256 - 1] with fixed public digest",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_445AUL,
      timer_step_ticks,
      fixed_p256_k,
      rand_p256_k,
      fn(d) {
        match d.derive_rfc6979_k(pub_digest, retry_idx=0) {
          Ok(k_sec) => k_sec.ct_eq(d).to_u64()
          Err(_) => 2UL
        }
      },
    ),
  )

  // 15 & 16. C guarded-arena RFC 6979 HMAC-DRBG (`mbcrypto_rfc6979_sha256_derive_k`)
  // Allocate symmetric 64+64 = 128 guarded arena slots (well below 256-slot cap) and
  // wipe-free all pool slots cleanly immediately after measurement.
  let secp_n_bytes = secp_n.to_be_bytes()
  let p256_n_bytes = p256_n.to_be_bytes()
  let alloc_vault_handle = fn(b : Bytes) -> UInt64 {
    let h = c_vault_alloc_secret(b)
    if h == 0UL {
      abort("failed to allocate C guarded secret arena slot for RFC 6979 CT workload")
    }
    h
  }
  let fixed_vault_secp = FixedArray::make(vault_pool_size, 0UL)
  let rand_vault_secp = FixedArray::make(vault_pool_size, 0UL)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_vault_secp[i] = alloc_vault_handle(heap_u256_one().to_be_bytes())
      rand_vault_secp[i] = alloc_vault_handle(rand_secp_k_bytes[i])
    } else {
      rand_vault_secp[i] = alloc_vault_handle(rand_secp_k_bytes[i])
      fixed_vault_secp[i] = alloc_vault_handle(heap_u256_one().to_be_bytes())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.mbcrypto_rfc6979_sha256_derive_k[secp256k1]",
      "shipped_ct",
      "fixed guarded-arena secret key d = 1 with fixed public digest",
      "random high-HW guarded-arena secret key d in [2, n_secp256k1 - 1] with fixed public digest",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_445BUL,
      timer_step_ticks,
      fixed_vault_secp,
      rand_vault_secp,
      fn(d_handle) {
        let kh = c_vault_derive_rfc6979_and_free(
          d_handle, pub_digest_bytes, secp_n_bytes,
        )
        if kh == 0UL {
          abort("C mbcrypto_rfc6979_sha256_derive_k[secp256k1] failed in CT harness")
        }
        kh
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(c_vault_free_secret(fixed_vault_secp[i]))
    ignore(c_vault_free_secret(rand_vault_secp[i]))
  }

  let fixed_vault_p256 = FixedArray::make(vault_pool_size, 0UL)
  let rand_vault_p256 = FixedArray::make(vault_pool_size, 0UL)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_vault_p256[i] = alloc_vault_handle(heap_u256_one().to_be_bytes())
      rand_vault_p256[i] = alloc_vault_handle(rand_p256_k_bytes[i])
    } else {
      rand_vault_p256[i] = alloc_vault_handle(rand_p256_k_bytes[i])
      fixed_vault_p256[i] = alloc_vault_handle(heap_u256_one().to_be_bytes())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.mbcrypto_rfc6979_sha256_derive_k[p256]",
      "shipped_ct",
      "fixed guarded-arena secret key d = 1 with fixed public digest",
      "random high-HW guarded-arena secret key d in [2, n_p256 - 1] with fixed public digest",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_445CUL,
      timer_step_ticks,
      fixed_vault_p256,
      rand_vault_p256,
      fn(d_handle) {
        let kh = c_vault_derive_rfc6979_and_free(
          d_handle, pub_digest_bytes, p256_n_bytes,
        )
        if kh == 0UL {
          abort("C mbcrypto_rfc6979_sha256_derive_k[p256] failed in CT harness")
        }
        kh
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(c_vault_free_secret(fixed_vault_p256[i]))
    ignore(c_vault_free_secret(rand_vault_p256[i]))
  }

  // 16a. SF-01 natural P-256 first-candidate rejection regression dudect
  shipped.push(
    run_sf01_p256_natural_reject_dudect(
      warmup_samples,
      measured_samples,
      timer_step_ticks~,
    ),
  )

  // 16b & 16c. C guarded-vault one-shot RFC 6979 + scalar signing (`sf_ecdsa_vault_sign_s_rfc6979_ct`)
  // Links and measures the real C vault signer in `MBCRYPTO_DOMAIN_ECDSA_VAULT` for both curves!
  // Each slot pairs `(d_handle, valid_r)` derived before timing so C04-R01 / SF-02 in-vault
  // `r == ([k]G).x mod n` verification succeeds cleanly on every measured sample.
  let _ = pub_r_secp
  let _ = pub_r_p256
  let alloc_ecdsa_vault_handle = fn(b : Bytes) -> UInt64 {
    let h = ecdsa_vault_alloc_secret(b)
    if h == 0UL {
      abort("failed to allocate ECDSA vault domain secret slot for sf_ecdsa_vault_sign_s_rfc6979_ct")
    }
    h
  }
  let fixed_ev_secp : FixedArray[(UInt64, Bytes)] = FixedArray::make(
    vault_pool_size,
    (0UL, Bytes::make(32, b'\x00')),
  )
  let rand_ev_secp : FixedArray[(UInt64, Bytes)] = FixedArray::make(
    vault_pool_size,
    (0UL, Bytes::make(32, b'\x00')),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      let hf = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
      fixed_ev_secp[i] = (hf, ecdsa_vault_derive_r_rfc6979(1, hf, pub_digest_bytes))
      let hr = alloc_ecdsa_vault_handle(rand_secp_k_bytes[i])
      rand_ev_secp[i] = (hr, ecdsa_vault_derive_r_rfc6979(1, hr, pub_digest_bytes))
    } else {
      let hr = alloc_ecdsa_vault_handle(rand_secp_k_bytes[i])
      rand_ev_secp[i] = (hr, ecdsa_vault_derive_r_rfc6979(1, hr, pub_digest_bytes))
      let hf = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
      fixed_ev_secp[i] = (hf, ecdsa_vault_derive_r_rfc6979(1, hf, pub_digest_bytes))
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_s_rfc6979_ct[secp256k1]",
      "shipped_ct",
      "fixed ECDSA-vault secret key d = 1 with matching public (r, digest)",
      "random high-HW ECDSA-vault secret key d in [2, n_secp256k1 - 1] with matching public (r, digest)",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_445DUL,
      timer_step_ticks,
      fixed_ev_secp,
      rand_ev_secp,
      fn(pair) {
        let (d_handle, r_bytes) = pair
        let acc = ecdsa_vault_sign_s_rfc6979_ct(
          1, d_handle, r_bytes, pub_digest_bytes, true,
        )
        if acc == 0UL {
          abort("sf_ecdsa_vault_sign_s_rfc6979_ct[secp256k1] failed in CT harness")
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(ecdsa_vault_free_secret(fixed_ev_secp[i].0))
    ignore(ecdsa_vault_free_secret(rand_ev_secp[i].0))
  }

  let fixed_ev_p256 : FixedArray[(UInt64, Bytes)] = FixedArray::make(
    vault_pool_size,
    (0UL, Bytes::make(32, b'\x00')),
  )
  let rand_ev_p256 : FixedArray[(UInt64, Bytes)] = FixedArray::make(
    vault_pool_size,
    (0UL, Bytes::make(32, b'\x00')),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      let hf = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
      fixed_ev_p256[i] = (hf, ecdsa_vault_derive_r_rfc6979(2, hf, pub_digest_bytes))
      let hr = alloc_ecdsa_vault_handle(rand_p256_k_bytes[i])
      rand_ev_p256[i] = (hr, ecdsa_vault_derive_r_rfc6979(2, hr, pub_digest_bytes))
    } else {
      let hr = alloc_ecdsa_vault_handle(rand_p256_k_bytes[i])
      rand_ev_p256[i] = (hr, ecdsa_vault_derive_r_rfc6979(2, hr, pub_digest_bytes))
      let hf = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
      fixed_ev_p256[i] = (hf, ecdsa_vault_derive_r_rfc6979(2, hf, pub_digest_bytes))
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_s_rfc6979_ct[p256]",
      "shipped_ct",
      "fixed ECDSA-vault secret key d = 1 with matching public (r, digest)",
      "random high-HW ECDSA-vault secret key d in [2, n_p256 - 1] with matching public (r, digest)",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_445EUL,
      timer_step_ticks,
      fixed_ev_p256,
      rand_ev_p256,
      fn(pair) {
        let (d_handle, r_bytes) = pair
        let acc = ecdsa_vault_sign_s_rfc6979_ct(
          2, d_handle, r_bytes, pub_digest_bytes, false,
        )
        if acc == 0UL {
          abort("sf_ecdsa_vault_sign_s_rfc6979_ct[p256] failed in CT harness")
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(ecdsa_vault_free_secret(fixed_ev_p256[i].0))
    ignore(ecdsa_vault_free_secret(rand_ev_p256[i].0))
  }

  // 16d, 16e & 16f. Actual shipped native accelerator route (`R1-H3` / `S:F-03`):
  // `sf_ecdsa_vault_sign_attempt_rfc6979_ct` -> `sfj_vault_sign_core_ct` ->
  // `sfj_{k1,p256}_sign_core_ct_{arm,x86}` inside the mlocked 512B guarded workspace!
  if !sfj_vault_ct_available() {
    abort(
      "sfj_vault_ct_available() != 1: shipped native accelerator CT route unavailable in CT harness",
    )
  }
  let fixed_att_secp = FixedArray::make(vault_pool_size, 0UL)
  let rand_att_secp = FixedArray::make(vault_pool_size, 0UL)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_att_secp[i] = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
      rand_att_secp[i] = alloc_ecdsa_vault_handle(rand_secp_k_bytes[i])
    } else {
      rand_att_secp[i] = alloc_ecdsa_vault_handle(rand_secp_k_bytes[i])
      fixed_att_secp[i] = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_attempt_rfc6979_ct[secp256k1]",
      "shipped_ct",
      "fixed ECDSA-vault secret key d = 1 via shipped native accelerator sfj_k1_sign_core_ct_{arm,x86}",
      "random high-HW ECDSA-vault secret key d in [2, n_secp256k1 - 1] via shipped native accelerator sfj_k1_sign_core_ct_{arm,x86}",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4461UL,
      timer_step_ticks,
      fixed_att_secp,
      rand_att_secp,
      fn(d_handle) {
        let acc = ecdsa_vault_sign_attempt_rfc6979_ct(
          1, d_handle, pub_digest_bytes, true,
        )
        if acc == 0UL {
          abort(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct[secp256k1] failed in CT harness",
          )
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(ecdsa_vault_free_secret(fixed_att_secp[i]))
    ignore(ecdsa_vault_free_secret(rand_att_secp[i]))
  }

  let fixed_att_p256 = FixedArray::make(vault_pool_size, 0UL)
  let rand_att_p256 = FixedArray::make(vault_pool_size, 0UL)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_att_p256[i] = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
      rand_att_p256[i] = alloc_ecdsa_vault_handle(rand_p256_k_bytes[i])
    } else {
      rand_att_p256[i] = alloc_ecdsa_vault_handle(rand_p256_k_bytes[i])
      fixed_att_p256[i] = alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_attempt_rfc6979_ct[p256]",
      "shipped_ct",
      "fixed ECDSA-vault secret key d = 1 via shipped native accelerator sfj_p256_sign_core_ct_{arm,x86}",
      "random high-HW ECDSA-vault secret key d in [2, n_p256 - 1] via shipped native accelerator sfj_p256_sign_core_ct_{arm,x86}",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4462UL,
      timer_step_ticks,
      fixed_att_p256,
      rand_att_p256,
      fn(d_handle) {
        let acc = ecdsa_vault_sign_attempt_rfc6979_ct(
          2, d_handle, pub_digest_bytes, false,
        )
        if acc == 0UL {
          abort(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct[p256] failed in CT harness",
          )
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(ecdsa_vault_free_secret(fixed_att_p256[i]))
    ignore(ecdsa_vault_free_secret(rand_att_p256[i]))
  }

  let mk_att_digest_a = fn() -> Bytes {
    @core.U256::from_limbs(
      black_box_u64(2UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
    ).to_be_bytes()
  }
  let mk_att_digest_b = fn() -> Bytes {
    @core.U256::from_limbs(
      black_box_u64(0x9469_5db3UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
      black_box_u64(0UL),
    ).to_be_bytes()
  }
  let init_att_pair : (UInt64, Bytes) = (0UL, mk_att_digest_a())
  let att_rej_a = FixedArray::make(vault_pool_size, init_att_pair)
  let att_rej_b = FixedArray::make(vault_pool_size, init_att_pair)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      att_rej_a[i] = (
        alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes()),
        mk_att_digest_a(),
      )
      att_rej_b[i] = (
        alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes()),
        mk_att_digest_b(),
      )
    } else {
      att_rej_b[i] = (
        alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes()),
        mk_att_digest_b(),
      )
      att_rej_a[i] = (
        alloc_ecdsa_vault_handle(heap_u256_one().to_be_bytes()),
        mk_att_digest_a(),
      )
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_attempt_rfc6979_ct[p256_sf01_natural_reject]",
      "shipped_ct",
      "SF-01 Class A (accepted first P-256 candidate) through shipped native accelerator sfj_p256_sign_core_ct_{arm,x86}",
      "SF-01 Class B (natural rejected first P-256 candidate) through shipped native accelerator sfj_p256_sign_core_ct_{arm,x86}",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4463UL,
      timer_step_ticks,
      att_rej_a,
      att_rej_b,
      fn(pair) {
        let (d_handle, digest_bytes) = pair
        let acc = ecdsa_vault_sign_attempt_rfc6979_ct(
          2, d_handle, digest_bytes, false,
        )
        if acc == 0UL {
          abort(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct[p256_sf01_natural_reject] failed in CT harness",
          )
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    let (ha, _) = att_rej_a[i]
    let (hb, _) = att_rej_b[i]
    ignore(ecdsa_vault_free_secret(ha))
    ignore(ecdsa_vault_free_secret(hb))
  }

  // 16g, 16h & 16i. Forced-fallback shipped production guarded route (F-03):
  // Disables native hardware acceleration in ct_sfj_dispatch.c so the single-call
  // accelerator fails closed with BACKEND_UNAVAILABLE, then executes the exact
  // shipped fallback path (mbcrypto_vault_handle_derive_rfc6979_k + pure-MoonBit CT
  // [k]G + bound single-use mbcrypto_vault_handle_sign_scalar_ct running pure C11 CT
  // sf_vault_scalar_mul_base_ct_sw + deterministic wipe/free) across secp256k1, P-256,
  // and P-256 SF-01 natural rejection!
  let alloc_typed_vault_handle = fn(curve_id : Int, b : Bytes) -> (UInt64, UInt64) {
    let pair = ecdsa_vault_handle_alloc(curve_id, b)
    if pair.0 == 0UL || pair.1 == 0UL {
      abort(
        "failed to allocate typed ECDSA vault handle for sf_ecdsa_vault_sign_attempt_fallback_ct",
      )
    }
    pair
  }
  let init_vh_pair : (UInt64, UInt64) = (0UL, 0UL)
  let fixed_fb_secp = FixedArray::make(vault_pool_size, init_vh_pair)
  let rand_fb_secp = FixedArray::make(vault_pool_size, init_vh_pair)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_fb_secp[i] = alloc_typed_vault_handle(1, heap_u256_one().to_be_bytes())
      rand_fb_secp[i] = alloc_typed_vault_handle(1, rand_secp_k_bytes[i])
    } else {
      rand_fb_secp[i] = alloc_typed_vault_handle(1, rand_secp_k_bytes[i])
      fixed_fb_secp[i] = alloc_typed_vault_handle(1, heap_u256_one().to_be_bytes())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_attempt_fallback_ct[secp256k1]",
      "shipped_ct",
      "fixed ECDSA-vault secret key d = 1 via accelerator-disabled production fallback (mbcrypto_vault_handle_derive_rfc6979_k + MoonBit CT [k]G + bound mbcrypto_vault_handle_sign_scalar_ct via pure C11 sf_vault_scalar_mul_base_ct_sw)",
      "random high-HW ECDSA-vault secret key d in [2, n_secp256k1 - 1] via accelerator-disabled production fallback",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4464UL,
      timer_step_ticks,
      fixed_fb_secp,
      rand_fb_secp,
      fn(pair) {
        let (d_tok, d_gen) = pair
        let acc = ecdsa_vault_sign_attempt_fallback_ct(
          1, d_tok, d_gen, pub_digest_bytes, true,
        )
        if acc == 0UL {
          abort(
            "sf_ecdsa_vault_sign_attempt_fallback_ct[secp256k1] failed in CT harness",
          )
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(ecdsa_vault_handle_free(1, fixed_fb_secp[i].0, fixed_fb_secp[i].1))
    ignore(ecdsa_vault_handle_free(1, rand_fb_secp[i].0, rand_fb_secp[i].1))
  }

  let fixed_fb_p256 = FixedArray::make(vault_pool_size, init_vh_pair)
  let rand_fb_p256 = FixedArray::make(vault_pool_size, init_vh_pair)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      fixed_fb_p256[i] = alloc_typed_vault_handle(2, heap_u256_one().to_be_bytes())
      rand_fb_p256[i] = alloc_typed_vault_handle(2, rand_p256_k_bytes[i])
    } else {
      rand_fb_p256[i] = alloc_typed_vault_handle(2, rand_p256_k_bytes[i])
      fixed_fb_p256[i] = alloc_typed_vault_handle(2, heap_u256_one().to_be_bytes())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_attempt_fallback_ct[p256]",
      "shipped_ct",
      "fixed ECDSA-vault secret key d = 1 via accelerator-disabled production fallback (mbcrypto_vault_handle_derive_rfc6979_k + MoonBit CT [k]G + bound mbcrypto_vault_handle_sign_scalar_ct via pure C11 sf_vault_scalar_mul_base_ct_sw)",
      "random high-HW ECDSA-vault secret key d in [2, n_p256 - 1] via accelerator-disabled production fallback",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4465UL,
      timer_step_ticks,
      fixed_fb_p256,
      rand_fb_p256,
      fn(pair) {
        let (d_tok, d_gen) = pair
        let acc = ecdsa_vault_sign_attempt_fallback_ct(
          2, d_tok, d_gen, pub_digest_bytes, false,
        )
        if acc == 0UL {
          abort(
            "sf_ecdsa_vault_sign_attempt_fallback_ct[p256] failed in CT harness",
          )
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    ignore(ecdsa_vault_handle_free(2, fixed_fb_p256[i].0, fixed_fb_p256[i].1))
    ignore(ecdsa_vault_handle_free(2, rand_fb_p256[i].0, rand_fb_p256[i].1))
  }

  let init_fb_rej_triple : (UInt64, UInt64, Bytes) = (0UL, 0UL, mk_att_digest_a())
  let fb_rej_a = FixedArray::make(vault_pool_size, init_fb_rej_triple)
  let fb_rej_b = FixedArray::make(vault_pool_size, init_fb_rej_triple)
  for i = 0; i < vault_pool_size; i = i + 1 {
    if (i & 1) == 0 {
      let pa = alloc_typed_vault_handle(2, heap_u256_one().to_be_bytes())
      let pb = alloc_typed_vault_handle(2, heap_u256_one().to_be_bytes())
      fb_rej_a[i] = (pa.0, pa.1, mk_att_digest_a())
      fb_rej_b[i] = (pb.0, pb.1, mk_att_digest_b())
    } else {
      let pb = alloc_typed_vault_handle(2, heap_u256_one().to_be_bytes())
      let pa = alloc_typed_vault_handle(2, heap_u256_one().to_be_bytes())
      fb_rej_b[i] = (pb.0, pb.1, mk_att_digest_b())
      fb_rej_a[i] = (pa.0, pa.1, mk_att_digest_a())
    }
  }
  shipped.push(
    measure_workload_shared(
      "crypto_ffi.sf_ecdsa_vault_sign_attempt_fallback_ct[p256_sf01_natural_reject]",
      "shipped_ct",
      "SF-01 Class A (accepted first P-256 candidate) through accelerator-disabled production fallback",
      "SF-01 Class B (natural rejected first P-256 candidate) through accelerator-disabled production fallback",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4466UL,
      timer_step_ticks,
      fb_rej_a,
      fb_rej_b,
      fn(triple) {
        let (d_tok, d_gen, digest_bytes) = triple
        let acc = ecdsa_vault_sign_attempt_fallback_ct(
          2, d_tok, d_gen, digest_bytes, false,
        )
        if acc == 0UL {
          abort(
            "sf_ecdsa_vault_sign_attempt_fallback_ct[p256_sf01_natural_reject] failed in CT harness",
          )
        }
        acc
      },
    ),
  )
  for i = 0; i < vault_pool_size; i = i + 1 {
    let (ta, ga, _) = fb_rej_a[i]
    let (tb, gb, _) = fb_rej_b[i]
    ignore(ecdsa_vault_handle_free(2, ta, ga))
    ignore(ecdsa_vault_handle_free(2, tb, gb))
  }

  // 17. crypto_core.ct_lookup_u256
  shipped.push(
    measure_workload_shared(
      "crypto_core.ct_lookup_u256",
      "shipped_ct",
      "fixed secret table index idx = 0",
      "random secret table index idx in 1..15 over 16-entry U256 table",
      warmup_samples,
      measured_samples,
      64,
      0x1111_2222_3333_4445UL,
      timer_step_ticks,
      fixed_idx,
      rand_idx,
      fn(idx) {
        let u = @core.ct_lookup_u256(lookup_table, idx)
        u.l0 ^ u.l3
      },
    ),
  )

  // 18. crypto_core.ct_lt_u256
  shipped.push(
    measure_workload_shared(
      "crypto_core.ct_lt_u256",
      "shipped_ct",
      "fixed scalar k = 1 compared against n_secp256k1",
      "random high-Hamming-weight scalar k in [2, n_secp256k1 - 1] compared against n_secp256k1",
      warmup_samples,
      measured_samples,
      128,
      0x1111_2222_3333_4446UL,
      timer_step_ticks,
      fixed_u256,
      rand_u256,
      fn(k) { @core.ct_lt_u256(k, secp_n).to_u64() },
    ),
  )

  // 19. crypto_field.reduce_u512_mod_p_secp256k1
  shipped.push(
    measure_workload_shared(
      "crypto_field.reduce_u512_mod_p_secp256k1",
      "shipped_ct",
      "fixed 512-bit integer u = 1",
      "random full-width 512-bit integer u",
      warmup_samples,
      measured_samples,
      32,
      0x1111_2222_3333_4447UL,
      timer_step_ticks,
      fixed_u512,
      rand_u512,
      fn(w) {
        let fp = @field.reduce_u512_mod_p_secp256k1(w)
        let u = fp.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // Clean baseline (identical fixed k=1 vs identical fixed k=1)
  let clean_baseline = measure_workload_shared(
    "clean_baseline.fixed_vs_fixed_scalar_mul_base_ct_secp256k1",
    "clean_baseline",
    "fixed secret scalar k = 1 (pool A)",
    "identical fixed secret scalar k = 1 (pool B)",
    warmup_samples,
    measured_samples,
    1,
    0x1111_2222_3333_4448UL,
    timer_step_ticks,
    fixed_secp_k,
    fixed_secp_k_b,
    fn(k) {
      let p = @curve.scalar_mul_base_ct_secp256k1(k)
      p.is_identity_choice().to_u64()
    },
  )

  // Deliberately leaky positive control (secret-bit-branching scalar loop)
  let positive_control = measure_workload_shared(
    "positive_control.leaky_secret_bit_branch_scalar_loop",
    "positive_control",
    "fixed scalar k = 1 (1 set bit -> 1 extra branch)",
    "random high-Hamming-weight scalar k (>= 120 set bits -> >= 120 extra branches)",
    warmup_samples,
    measured_samples,
    1,
    0x1111_2222_3333_4449UL,
    timer_step_ticks,
    fixed_u256,
    rand_u256,
    fn(k) { leaky_secret_bit_branch_control(k) },
  )

  // Deliberate variable-time inversion positive control (`10 M07`: inv_public vs inv_ct)
  let positive_control_vartime_inv = run_vartime_inv_positive_control(
    warmup_samples,
    measured_samples,
    timer_step_ticks~,
  )

  {
    shipped_ct: shipped,
    clean_baseline,
    positive_control,
    positive_control_vartime_inv,
  }
}
