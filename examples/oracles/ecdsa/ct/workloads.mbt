// Pre-generated symmetric fixed (k = 1) vs random high-Hamming-weight secret input pools
// and constant-time / clean-baseline / deliberately-leaky-positive-control workloads.
// Both class 0 and class 1 pools are dynamically heap-allocated in interleaved order
// (preventing compile-time constant folding into immortal .rodata singletons whose
// MoonBit refcount headers skip RC increment/decrement instructions).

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
/// Construct a genuine heap-allocated fixed non-identity secp256k1 field element
/// (`G.x`, dense Hamming weight) via runtime `black_box_u64` for fixed-vs-random
/// `inv_ct` timing (avoids the degenerate `1^k = 1` all-zero-limb Cortex-X925
/// silent-store artifact where 8/9 limbs stay `0` across all 270 squarings).
fn heap_u256_fixed_gx() -> @core.U256 {
  @core.U256::from_limbs(
    black_box_u64(0x59F2_815B_16F8_1798UL),
    black_box_u64(0x029B_FCDB_2DCE_28D9UL),
    black_box_u64(0x55A0_6295_CE87_0B07UL),
    black_box_u64(0x79BE_667E_F9DC_BBACUL),
  )
}

///|
/// Construct a genuine heap-allocated fixed low-S scalar strictly in `(1, n/2)`
/// (`is_high = false`, dense Hamming weight) for `normalize_low_s_secp256k1`.
fn heap_u256_fixed_low_s() -> @core.U256 {
  @core.U256::from_limbs(
    black_box_u64(0x59F2_815B_16F8_1798UL),
    black_box_u64(0x029B_FCDB_2DCE_28D9UL),
    black_box_u64(0x55A0_6295_CE87_0B07UL),
    black_box_u64(0x39BE_667E_F9DC_BBACUL),
  )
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
    Err(_) => abort("unreachable valid high-S fallback")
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
fn must_nz_secp256k1(u : @core.U256) -> @field.NonZeroScalarSecp256k1 {
  match @field.NonZeroScalarSecp256k1::from_u256_checked(u) {
    Ok(s) => s
    Err(_) => abort("invalid NonZeroScalarSecp256k1 in CT harness")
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
}

///|
/// Run the full empirical dudect timing suite on shipped ECDSA CT primitives,
/// the clean identical-distribution baseline, and the deliberately leaky
/// secret-bit-branching positive control.
pub fn run_full_ct_suite(
  warmup_samples : Int,
  measured_samples : Int,
) -> WorkloadSuiteResults {
  let pool_size = 512
  let rng = SplitMix64::new(0x5E10_ECDA_C700_0001UL)

  let secp_n = @field.secp256k1_n()
  let secp_p = @field.secp256k1_p()
  let p256_n = @field.p256_n()

  // Allocate symmetric pools in interleaved order with runtime heap objects
  // for BOTH class 0 (fixed k = 1) and class 1 (random high-HW secrets).
  let init_secp_k = must_secret_secp256k1(heap_u256_one().to_be_bytes())
  let init_p256_k = must_secret_p256(heap_u256_one().to_be_bytes())
  let init_fp = must_fp_secp256k1(heap_u256_one())
  let init_nz = must_nz_secp256k1(heap_u256_one())
  let init_u256 = heap_u256_one()
  let init_u512 : @core.U512 = { lo: heap_u256_one(), hi: heap_u256_zero() }

  let fixed_secp_k = FixedArray::make(pool_size, init_secp_k)
  let fixed_secp_k_b = FixedArray::make(pool_size, init_secp_k)
  let rand_secp_k = FixedArray::make(pool_size, init_secp_k)

  let fixed_p256_k = FixedArray::make(pool_size, init_p256_k)
  let rand_p256_k = FixedArray::make(pool_size, init_p256_k)

  let fixed_fp = FixedArray::make(pool_size, init_fp)
  let rand_fp = FixedArray::make(pool_size, init_fp)

  let fixed_low_s = FixedArray::make(pool_size, init_nz)
  let rand_high_s = FixedArray::make(pool_size, init_nz)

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
    fixed_u256[i] = f_u
    rand_u256[i] = r_u

    fixed_secp_k[i] = must_secret_secp256k1(heap_u256_one().to_be_bytes())
    fixed_secp_k_b[i] = must_secret_secp256k1(heap_u256_one().to_be_bytes())
    rand_secp_k[i] = must_secret_secp256k1(r_u.to_be_bytes())

    fixed_p256_k[i] = must_secret_p256(heap_u256_one().to_be_bytes())
    let r_p256 = gen_high_hw_u256_below(rng, p256_n)
    rand_p256_k[i] = must_secret_p256(r_p256.to_be_bytes())

    fixed_fp[i] = must_fp_secp256k1(heap_u256_fixed_gx())
    rand_fp[i] = must_fp_secp256k1(gen_high_hw_u256_below(rng, secp_p))

    fixed_low_s[i] = must_nz_secp256k1(heap_u256_fixed_low_s())
    rand_high_s[i] = gen_high_s_secp256k1(rng)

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

  // Re-materialize U256, U512, Fp, and NonZeroScalar pools in balanced period-4
  // order `(F,R), (F,R), (R,F), (R,F)` via `((i >> 1) & 1) == 0` so 48-byte
  // heap allocations hit all four `{0,1,2,3} mod 4` 64-byte L1D cache-line
  // alignment phases with exact 25% parity for BOTH class 0 and class 1.
  let raw_fixed_u256 = fixed_u256
  let raw_rand_u256 = rand_u256
  let fixed_u256 = FixedArray::make(pool_size, init_u256)
  let rand_u256 = FixedArray::make(pool_size, init_u256)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_u256[i] = heap_clone_u256(raw_fixed_u256[i])
      rand_u256[i] = heap_clone_u256(raw_rand_u256[i])
    } else {
      rand_u256[i] = heap_clone_u256(raw_rand_u256[i])
      fixed_u256[i] = heap_clone_u256(raw_fixed_u256[i])
    }
  }
  let raw_fixed_fp = fixed_fp
  let raw_rand_fp = rand_fp
  let fixed_fp = FixedArray::make(pool_size, init_fp)
  let rand_fp = FixedArray::make(pool_size, init_fp)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_fp[i] = must_fp_secp256k1(heap_clone_u256(raw_fixed_fp[i].to_u256()))
      rand_fp[i] = must_fp_secp256k1(heap_clone_u256(raw_rand_fp[i].to_u256()))
    } else {
      rand_fp[i] = must_fp_secp256k1(heap_clone_u256(raw_rand_fp[i].to_u256()))
      fixed_fp[i] = must_fp_secp256k1(heap_clone_u256(raw_fixed_fp[i].to_u256()))
    }
  }
  let raw_fixed_low_s = fixed_low_s
  let raw_rand_high_s = rand_high_s
  let fixed_low_s = FixedArray::make(pool_size, init_nz)
  let rand_high_s = FixedArray::make(pool_size, init_nz)
  for i = 0; i < pool_size; i = i + 1 {
    if ((i >> 1) & 1) == 0 {
      fixed_low_s[i] = must_nz_secp256k1(
        heap_clone_u256(raw_fixed_low_s[i].to_u256()),
      )
      rand_high_s[i] = must_nz_secp256k1(
        heap_clone_u256(raw_rand_high_s[i].to_u256()),
      )
    } else {
      rand_high_s[i] = must_nz_secp256k1(
        heap_clone_u256(raw_rand_high_s[i].to_u256()),
      )
      fixed_low_s[i] = must_nz_secp256k1(
        heap_clone_u256(raw_fixed_low_s[i].to_u256()),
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

  // 1. scalar_mul_base_ct_secp256k1 (fixed k=1 vs random high-HW k)
  shipped.push(
    measure_workload_shared(
      "crypto_curve.scalar_mul_base_ct_secp256k1",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4441UL,
      fixed_secp_k,
      rand_secp_k,
      fn(k) {
        let p = @curve.scalar_mul_base_ct_secp256k1(k)
        p.is_identity_choice().to_u64()
      },
    ),
  )

  // 2. scalar_mul_base_ct_p256 (fixed k=1 vs random high-HW k)
  shipped.push(
    measure_workload_shared(
      "crypto_curve.scalar_mul_base_ct_p256",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4442UL,
      fixed_p256_k,
      rand_p256_k,
      fn(k) {
        let p = @curve.scalar_mul_base_ct_p256(k)
        p.is_identity_choice().to_u64()
      },
    ),
  )

  // 3. FpSecp256k1::inv_ct (fixed x=1 vs random high-HW x)
  shipped.push(
    measure_workload_shared(
      "crypto_field.FpSecp256k1::inv_ct",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      1,
      0x1111_2222_3333_4443UL,
      fixed_fp,
      rand_fp,
      fn(x) {
        let inv = x.inv_ct()
        let u = inv.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 4. normalize_low_s_secp256k1 (fixed low-S s=1 vs random high-S s > n/2)
  shipped.push(
    measure_workload_shared(
      "crypto_field.normalize_low_s_secp256k1",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      64,
      0x1111_2222_3333_4444UL,
      fixed_low_s,
      rand_high_s,
      fn(s) {
        let (norm, _flipped) = @field.normalize_low_s_secp256k1(s)
        let u = norm.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 5. crypto_core.ct_lookup_u256 (CRYPTO-Q2: fixed idx=0 vs random idx 1..15)
  shipped.push(
    measure_workload_shared(
      "crypto_core.ct_lookup_u256",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      64,
      0x1111_2222_3333_4445UL,
      fixed_idx,
      rand_idx,
      fn(idx) {
        let u = @core.ct_lookup_u256(lookup_table, idx)
        u.l0 ^ u.l3
      },
    ),
  )

  // 6. crypto_core.ct_lt_u256 (CRYPTO-Q2: k < n compare, fixed k=1 vs random high-HW k)
  shipped.push(
    measure_workload_shared(
      "crypto_core.ct_lt_u256",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      128,
      0x1111_2222_3333_4446UL,
      fixed_u256,
      rand_u256,
      fn(k) { @core.ct_lt_u256(k, secp_n).to_u64() },
    ),
  )

  // 7. crypto_field.reduce_u512_mod_p_secp256k1 (CRYPTO-Q2: U512 reduction)
  shipped.push(
    measure_workload_shared(
      "crypto_field.reduce_u512_mod_p_secp256k1",
      "shipped_ct",
      warmup_samples,
      measured_samples,
      32,
      0x1111_2222_3333_4447UL,
      fixed_u512,
      rand_u512,
      fn(w) {
        let fp = @field.reduce_u512_mod_p_secp256k1(w)
        let u = fp.to_u256()
        u.l0 ^ u.l3
      },
    ),
  )

  // 8. Clean baseline (identical fixed k=1 vs identical fixed k=1)
  let clean_baseline = measure_workload_shared(
    "clean_baseline.fixed_vs_fixed_scalar_mul_base_ct_secp256k1",
    "clean_baseline",
    warmup_samples,
    measured_samples,
    1,
    0x1111_2222_3333_4448UL,
    fixed_secp_k,
    fixed_secp_k_b,
    fn(k) {
      let p = @curve.scalar_mul_base_ct_secp256k1(k)
      p.is_identity_choice().to_u64()
    },
  )

  // 9. Deliberately leaky positive control (secret-bit-branching scalar loop)
  let positive_control = measure_workload_shared(
    "positive_control.leaky_secret_bit_branch_scalar_loop",
    "positive_control",
    warmup_samples,
    measured_samples,
    1,
    0x1111_2222_3333_4449UL,
    fixed_u256,
    rand_u256,
    fn(k) { leaky_secret_bit_branch_control(k) },
  )

  { shipped_ct: shipped, clean_baseline, positive_control }
}
