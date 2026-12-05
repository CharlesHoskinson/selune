// Statistical RFC 6979 nonce-distribution check (`C9` / `CAG-16` HNP/Minerva guard).
//
// Generates >= 1,000 real RFC 6979 signatures on BOTH secp256k1 and P-256 via the
// production MoonBit signing pipeline (`derive_rfc6979_k` -> `scalar_mul_base_ct`
// -> `to_affine` -> `ct_sign_s`), recovers the exact ephemeral nonce
// `k = s^-1 * (z + r * d) mod n` from each produced `(r, s)` signature, cross-checks
// every nonce byte-for-byte against C `mbcrypto_rfc6979_sha256_derive_k`, and checks:
// 1. 100% distinctness (0 duplicate nonces),
// 2. Total 256-bit balance (|z| < 4.5),
// 3. MSB (bit 255) balance (|z| < 4.5, Minerva/HNP leading-zero guard),
// 4. Leading-zero-byte count (`k[0] == 0x00`),
// 5. Top-nibble (`k[0] >> 4`) chi-squared (16 bins, df=15, chi2 < 40.0),
// 6. All-nibble chi-squared across all 64 nibbles/nonce (16 bins, df=15, chi2 < 40.0).

///|
pub struct CurveNonceDistReport {
  curve : String
  sample_count : Int
  distinct_count : Int
  c_oracle_mismatches : Int
  total_bits : Int64
  total_ones : Int64
  bit_balance_abs_z_milli : Int64
  msb_ones : Int
  msb_abs_z_milli : Int64
  leading_zero_byte_count : Int
  top_nibble_chi2_milli : Int64
  all_nibble_chi2_milli : Int64
  passed : Bool
}

///|
pub struct NonceDistributionSuiteReport {
  secp256k1 : CurveNonceDistReport
  p256 : CurveNonceDistReport
  passed : Bool
}

///|
fn nd_hex_nibble(b : Byte) -> Int {
  let c = b.to_int()
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 97 && c <= 102 {
    c - 87
  } else if c >= 65 && c <= 70 {
    c - 55
  } else {
    -1
  }
}

///|
fn nd_hex_to_bytes32(hex : String) -> Bytes {
  let raw = @utf8.encode(hex)
  if raw.length() != 64 {
    abort("expected 64-hex SHA-256 digest in nonce_dist")
  }
  let out : Array[Byte] = Array(capacity=32)
  for i = 0; i < 32; i = i + 1 {
    let hi = nd_hex_nibble(raw[i * 2])
    let lo = nd_hex_nibble(raw[i * 2 + 1])
    if hi < 0 || lo < 0 {
      abort("invalid hex digit in nonce_dist")
    }
    out.push(((hi << 4) | lo).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn nd_digest_for_index(curve : String, idx : Int) -> (@ct.Digest32, Bytes) {
  let label = "selune-cag16-rfc6979-nonce-dist:" + curve + ":" + idx.to_string()
  let hex = match sha256_bytes_hex(@utf8.encode(label)) {
    Some(h) => h
    None => abort("sha256 failed in nonce_dist")
  }
  let b = nd_hex_to_bytes32(hex)
  let d = match @ct.Digest32::from_bytes(b) {
    Some(v) => v
    None => abort("Digest32::from_bytes failed in nonce_dist")
  }
  (d, b)
}

///|
fn nd_popcount_byte(b : Byte) -> Int {
  let mut x = b.to_int()
  let mut c = 0
  while x != 0 {
    x = x & (x - 1)
    c = c + 1
  }
  c
}

///|
fn nd_double_to_milli(x : Double) -> Int64 {
  let ax = if x < 0.0 { -x } else { x }
  (ax * 1000.0 + 0.5).to_int64()
}

///|
fn nd_chi2_16_bins(bins : FixedArray[Int64], total : Int64) -> Double {
  let expected = total.to_double() / 16.0
  if expected <= 0.0 {
    return 999999.0
  }
  let mut sum = 0.0
  for i = 0; i < 16; i = i + 1 {
    let diff = bins[i].to_double() - expected
    sum = sum + diff * diff / expected
  }
  sum
}

///|
fn nd_evaluate_nonces(
  curve : String,
  nonces : Array[Bytes],
  c_oracle_mismatches : Int,
) -> CurveNonceDistReport {
  let n = nonces.length()
  let seen : Map[String, Bool] = Map([], capacity=n)
  let top_nib_bins : FixedArray[Int64] = FixedArray::make(16, 0L)
  let all_nib_bins : FixedArray[Int64] = FixedArray::make(16, 0L)
  let mut total_ones : Int64 = 0L
  let mut msb_ones = 0
  let mut leading_zero_byte_count = 0

  for k_bytes in nonces {
    let key_hex = match sha256_bytes_hex(k_bytes) {
      Some(h) => h
      None => abort("sha256 failed hashing nonce")
    }
    seen[key_hex] = true
    let b0 = k_bytes[0].to_int()
    if (b0 & 0x80) != 0 {
      msb_ones = msb_ones + 1
    }
    if b0 == 0 {
      leading_zero_byte_count = leading_zero_byte_count + 1
    }
    let top_nib = (b0 >> 4) & 0x0F
    top_nib_bins[top_nib] = top_nib_bins[top_nib] + 1L
    for j = 0; j < 32; j = j + 1 {
      let bj = k_bytes[j]
      total_ones = total_ones + nd_popcount_byte(bj).to_int64()
      let hi = (bj.to_int() >> 4) & 0x0F
      let lo = bj.to_int() & 0x0F
      all_nib_bins[hi] = all_nib_bins[hi] + 1L
      all_nib_bins[lo] = all_nib_bins[lo] + 1L
    }
  }

  let distinct_count = seen.length()
  let total_bits : Int64 = n.to_int64() * 256L
  let bit_expected = total_bits.to_double() * 0.5
  let bit_sigma = (total_bits.to_double() * 0.25).sqrt()
  let bit_z = if bit_sigma > 0.0 {
    (total_ones.to_double() - bit_expected).abs() / bit_sigma
  } else {
    999.0
  }
  let msb_expected = n.to_double() * 0.5
  let msb_sigma = (n.to_double() * 0.25).sqrt()
  let msb_z = if msb_sigma > 0.0 {
    (msb_ones.to_double() - msb_expected).abs() / msb_sigma
  } else {
    999.0
  }
  let top_chi2 = nd_chi2_16_bins(top_nib_bins, n.to_int64())
  let all_chi2 = nd_chi2_16_bins(all_nib_bins, n.to_int64() * 64L)

  // Thresholds:
  // - >= 1,000 samples, 100% distinct, 0 C-vs-MoonBit mismatches
  // - |z| < 4.5 for both total bit balance and MSB (bit 255) balance
  // - chi2 < 40.0 for df=15 (p < 4.5e-4) on both top nibble and all nibbles
  // - leading_zero_byte_count <= max(20, n / 40) (expected n/256 ~= 4 for n=1024)
  let max_lz = if n / 40 > 20 { n / 40 } else { 20 }
  let passed = n >= 1000 &&
    distinct_count == n &&
    c_oracle_mismatches == 0 &&
    bit_z < 4.5 &&
    msb_z < 4.5 &&
    top_chi2 < 40.0 &&
    all_chi2 < 40.0 &&
    leading_zero_byte_count <= max_lz

  {
    curve,
    sample_count: n,
    distinct_count,
    c_oracle_mismatches,
    total_bits,
    total_ones,
    bit_balance_abs_z_milli: nd_double_to_milli(bit_z),
    msb_ones,
    msb_abs_z_milli: nd_double_to_milli(msb_z),
    leading_zero_byte_count,
    top_nibble_chi2_milli: nd_double_to_milli(top_chi2),
    all_nibble_chi2_milli: nd_double_to_milli(all_chi2),
    passed,
  }
}

///|
/// Run the statistical RFC 6979 nonce-distribution check across `samples_per_curve`
/// (minimum 1,000) real signatures on BOTH `secp256k1` and `P-256`, verifying
/// zero HNP/Minerva nonce-bit bias and byte-exact MoonBit == C RFC 6979 agreement.
pub fn run_nonce_distribution_check(
  samples_per_curve? : Int = 1024,
) -> NonceDistributionSuiteReport {
  let n = if samples_per_curve < 1000 { 1000 } else { samples_per_curve }

  // Deterministic valid test private keys for statistical nonce audit
  let d_secp_bytes = nd_hex_to_bytes32(
    "4b688df40bcedbe641ddb16ff0a1842d9c67ea1c3bf63f3e0471baa664531d1a",
  )
  let d_p256_bytes = nd_hex_to_bytes32(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  // --- secp256k1 ---
  let d_secp_sec = must_secret_secp256k1(d_secp_bytes)
  let d_secp_nz = match @field.NonZeroScalarSecp256k1::from_be_bytes(d_secp_bytes) {
    Ok(v) => v
    Err(_) => abort("invalid secp256k1 test key in nonce_dist")
  }
  let d_secp_fn = d_secp_nz.to_fn()
  let secp_n_bytes = @field.secp256k1_n().to_be_bytes()
  let h_secp = c_vault_alloc_secret(d_secp_bytes)
  if h_secp == 0UL {
    abort("failed to allocate C vault handle for secp256k1 nonce_dist")
  }
  let secp_nonces : Array[Bytes] = Array(capacity=n)
  let mut secp_c_mismatches = 0
  for i = 0; i < n; i = i + 1 {
    let (dig, dig_bytes) = nd_digest_for_index("secp256k1", i)
    let k_sec = match d_secp_sec.derive_rfc6979_k(dig, retry_idx=0) {
      Ok(k) => k
      Err(_) => abort("secp256k1 derive_rfc6979_k failed")
    }
    let pt = match @curve.scalar_mul_base_ct_secp256k1(k_sec).to_affine() {
      Some(a) => a
      None => abort("secp256k1 R=[k]G was infinity in nonce_dist")
    }
    let r_fn = @field.fp_to_fn_secp256k1(pt.x())
    let r_nz = match @field.NonZeroScalarSecp256k1::from_u256_checked(r_fn.to_u256()) {
      Ok(v) => v
      Err(_) => abort("secp256k1 r=0 in nonce_dist")
    }
    let z_fn = @field.bits2int_mod_n_secp256k1(dig)
    let s_nz = match
      @field.SecretScalarSecp256k1::ct_sign_s(k_sec, r_nz, d_secp_sec, z_fn) {
      Some(s) => s
      None => abort("secp256k1 ct_sign_s returned None in nonce_dist")
    }
    // Recover exact nonce k = s^-1 * (z + r * d) mod n from the real signature (r, s)
    let k_fn = s_nz.inv_public().to_fn().mul(z_fn.add(r_fn.mul(d_secp_fn)))
    let k_bytes = k_fn.to_u256().to_be_bytes()
    // Cross-check byte-for-byte against C mbcrypto_rfc6979_sha256_derive_k
    match c_vault_derive_rfc6979_bytes(h_secp, dig_bytes, secp_n_bytes) {
      Some(c_k) =>
        if c_k != k_bytes {
          secp_c_mismatches = secp_c_mismatches + 1
        }
      None => secp_c_mismatches = secp_c_mismatches + 1
    }
    secp_nonces.push(k_bytes)
  }
  ignore(c_vault_free_secret(h_secp))
  let rep_secp = nd_evaluate_nonces("secp256k1", secp_nonces, secp_c_mismatches)

  // --- P-256 ---
  let d_p256_sec = must_secret_p256(d_p256_bytes)
  let d_p256_nz = match @field.NonZeroScalarP256::from_be_bytes(d_p256_bytes) {
    Ok(v) => v
    Err(_) => abort("invalid P-256 test key in nonce_dist")
  }
  let d_p256_fn = d_p256_nz.to_fn()
  let p256_n_bytes = @field.p256_n().to_be_bytes()
  let h_p256 = c_vault_alloc_secret(d_p256_bytes)
  if h_p256 == 0UL {
    abort("failed to allocate C vault handle for P-256 nonce_dist")
  }
  let p256_nonces : Array[Bytes] = Array(capacity=n)
  let mut p256_c_mismatches = 0
  for i = 0; i < n; i = i + 1 {
    let (dig, dig_bytes) = nd_digest_for_index("p256", i)
    let k_sec = match d_p256_sec.derive_rfc6979_k(dig, retry_idx=0) {
      Ok(k) => k
      Err(_) => abort("P-256 derive_rfc6979_k failed")
    }
    let pt = match @curve.scalar_mul_base_ct_p256(k_sec).to_affine() {
      Some(a) => a
      None => abort("P-256 R=[k]G was infinity in nonce_dist")
    }
    let r_fn = @field.fp_to_fn_p256(pt.x())
    let r_nz = match @field.NonZeroScalarP256::from_u256_checked(r_fn.to_u256()) {
      Ok(v) => v
      Err(_) => abort("P-256 r=0 in nonce_dist")
    }
    let z_fn = @field.bits2int_mod_n_p256(dig)
    let s_nz = match
      @field.SecretScalarP256::ct_sign_s(k_sec, r_nz, d_p256_sec, z_fn) {
      Some(s) => s
      None => abort("P-256 ct_sign_s returned None in nonce_dist")
    }
    let k_fn = s_nz.inv_public().to_fn().mul(z_fn.add(r_fn.mul(d_p256_fn)))
    let k_bytes = k_fn.to_u256().to_be_bytes()
    match c_vault_derive_rfc6979_bytes(h_p256, dig_bytes, p256_n_bytes) {
      Some(c_k) =>
        if c_k != k_bytes {
          p256_c_mismatches = p256_c_mismatches + 1
        }
      None => p256_c_mismatches = p256_c_mismatches + 1
    }
    p256_nonces.push(k_bytes)
  }
  ignore(c_vault_free_secret(h_p256))
  let rep_p256 = nd_evaluate_nonces("p256", p256_nonces, p256_c_mismatches)

  {
    secp256k1: rep_secp,
    p256: rep_p256,
    passed: rep_secp.passed && rep_p256.passed,
  }
}
