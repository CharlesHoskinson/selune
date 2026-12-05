///|
/// Constant-time, table-free, division-free AES-256-GCM authenticated decryption
/// for in-WASM linear-memory secp256k1 envelope unwrapping (`R1-14`, `V032-H-036`).
///
/// - Zero S-box lookup tables: uses the bitsliced Boyar-Peralta (2012) AES S-box
///   over 16-bit bit-planes (`UInt`) across all 16 state bytes in parallel.
/// - Zero GF(2^128) lookup tables: uses constant-time bitwise 128-bit GHASH
///   multiplication over `UInt64` pairs with branchless mask selection.
/// - Zero division/modulo instructions (`i32.div/rem`, `i64.div/rem`).
/// - Authenticates the full 128-bit GCM tag in constant time BEFORE releasing
///   decrypted plaintext bytes to `out_scalar32`, and wipes all internal AES
///   round keys, GHASH state, and plaintext scratch on every exit path.
///
/// Compiles ONLY on `["wasm", "native"]`.

///|
/// Bitsliced Boyar-Peralta (2012) AES S-box over parallel bit-planes (`UInt`).
/// `x0` is MSB (bit 7), `x7` is LSB (bit 0); `lane_mask` selects active lanes
/// (e.g. `0xFFFFU` for a 16-byte block, `0x000FU` for 4-byte key-schedule `SubWord`).
fn bp_sbox_planes(
  x0 : UInt,
  x1 : UInt,
  x2 : UInt,
  x3 : UInt,
  x4 : UInt,
  x5 : UInt,
  x6 : UInt,
  x7 : UInt,
  lane_mask : UInt,
) -> (UInt, UInt, UInt, UInt, UInt, UInt, UInt, UInt) {
  // Top linear transformation
  let y14 = x3 ^ x5
  let y13 = x0 ^ x6
  let y9 = x0 ^ x3
  let y8 = x0 ^ x5
  let t0 = x1 ^ x2
  let y1 = t0 ^ x7
  let y4 = y1 ^ x3
  let y12 = y13 ^ y14
  let y2 = y1 ^ x0
  let y5 = y1 ^ x6
  let y3 = y5 ^ y8
  let t1 = x4 ^ y12
  let y15 = t1 ^ x5
  let y20 = t1 ^ x1
  let y6 = y15 ^ x7
  let y10 = y15 ^ t0
  let y11 = y20 ^ y9
  let y7 = x7 ^ y11
  let y17 = y10 ^ y11
  let y19 = y10 ^ y8
  let y16 = t0 ^ y11
  let y21 = y13 ^ y16
  let y18 = x0 ^ y16

  // Middle non-linear transformation (GF(2^8) inversion in tower field)
  let t2 = y12 & y15
  let t3 = y3 & y6
  let t4 = t3 ^ t2
  let t5 = y4 & x7
  let t6 = t5 ^ t2
  let t7 = y13 & y16
  let t8 = y5 & y1
  let t9 = t8 ^ t7
  let t10 = y2 & y7
  let t11 = t10 ^ t7
  let t12 = y9 & y11
  let t13 = y14 & y17
  let t14 = t13 ^ t12
  let t15 = y8 & y10
  let t16 = t15 ^ t12
  let t17 = t4 ^ t14
  let t18 = t6 ^ t16
  let t19 = t9 ^ t14
  let t20 = t11 ^ t16
  let t21 = t17 ^ y20
  let t22 = t18 ^ y19
  let t23 = t19 ^ y21
  let t24 = t20 ^ y18
  let t25 = t21 ^ t22
  let t26 = t21 & t23
  let t27 = t24 ^ t26
  let t28 = t25 & t27
  let t29 = t28 ^ t22
  let t30 = t23 ^ t24
  let t31 = t22 ^ t26
  let t32 = t31 & t30
  let t33 = t32 ^ t24
  let t34 = t23 ^ t33
  let t35 = t27 ^ t33
  let t36 = t24 & t35
  let t37 = t36 ^ t34
  let t38 = t27 ^ t36
  let t39 = t29 & t38
  let t40 = t25 ^ t39
  let t41 = t40 ^ t37
  let t42 = t29 ^ t33
  let t43 = t29 ^ t40
  let t44 = t33 ^ t37
  let t45 = t42 ^ t41
  let z0 = t44 & y15
  let z1 = t37 & y6
  let z2 = t33 & x7
  let z3 = t43 & y16
  let z4 = t40 & y1
  let z5 = t29 & y7
  let z6 = t42 & y11
  let z7 = t45 & y17
  let z8 = t41 & y10
  let z9 = t44 & y12
  let z10 = t37 & y3
  let z11 = t33 & y4
  let z12 = t43 & y13
  let z13 = t40 & y5
  let z14 = t29 & y2
  let z15 = t42 & y9
  let z16 = t45 & y14
  let z17 = t41 & y8

  // Bottom linear transformation + affine constant 0x63 (bits 6,5,1,0 inverted)
  let t46 = z15 ^ z16
  let t47 = z10 ^ z11
  let t48 = z5 ^ z13
  let t49 = z9 ^ z10
  let t50 = z2 ^ z12
  let t51 = z2 ^ z5
  let t52 = z7 ^ z8
  let t53 = z0 ^ z3
  let t54 = z6 ^ z7
  let t55 = z16 ^ z17
  let t56 = z12 ^ t48
  let t57 = t50 ^ t53
  let t58 = z4 ^ t46
  let t59 = z3 ^ t54
  let t60 = t46 ^ t57
  let t61 = z14 ^ t57
  let t62 = t52 ^ t58
  let t63 = t49 ^ t58
  let t64 = z4 ^ t59
  let t65 = t61 ^ t62
  let t66 = z1 ^ t63
  let s0 = (t59 ^ t63) & lane_mask
  let s6 = (t56 ^ t62 ^ lane_mask) & lane_mask
  let s7 = (t48 ^ t60 ^ lane_mask) & lane_mask
  let t67 = t64 ^ t65
  let s3 = (t53 ^ t66) & lane_mask
  let s4 = (t51 ^ t66) & lane_mask
  let s5 = (t47 ^ t65) & lane_mask
  let s1 = (t64 ^ s3 ^ lane_mask) & lane_mask
  let s2 = (t55 ^ t67 ^ lane_mask) & lane_mask
  (s0, s1, s2, s3, s4, s5, s6, s7)
}

///|
/// Apply constant-time bitsliced AES S-box in-place to `buf[0..count)` (`count <= 16`).
fn aes_sub_bytes_slice(buf : FixedArray[Byte], count : Int) -> Unit {
  let mut x0 = 0U
  let mut x1 = 0U
  let mut x2 = 0U
  let mut x3 = 0U
  let mut x4 = 0U
  let mut x5 = 0U
  let mut x6 = 0U
  let mut x7 = 0U
  for i = 0; i < count; i = i + 1 {
    let b = buf[i].to_uint()
    x0 = x0 | (((b >> 7) & 1U) << i)
    x1 = x1 | (((b >> 6) & 1U) << i)
    x2 = x2 | (((b >> 5) & 1U) << i)
    x3 = x3 | (((b >> 4) & 1U) << i)
    x4 = x4 | (((b >> 3) & 1U) << i)
    x5 = x5 | (((b >> 2) & 1U) << i)
    x6 = x6 | (((b >> 1) & 1U) << i)
    x7 = x7 | ((b & 1U) << i)
  }
  let lane_mask = (1U << count) - 1U
  let (s0, s1, s2, s3, s4, s5, s6, s7) = bp_sbox_planes(
    x0,
    x1,
    x2,
    x3,
    x4,
    x5,
    x6,
    x7,
    lane_mask,
  )
  for i = 0; i < count; i = i + 1 {
    let out = (((s0 >> i) & 1U) << 7) |
      (((s1 >> i) & 1U) << 6) |
      (((s2 >> i) & 1U) << 5) |
      (((s3 >> i) & 1U) << 4) |
      (((s4 >> i) & 1U) << 3) |
      (((s5 >> i) & 1U) << 2) |
      (((s6 >> i) & 1U) << 1) |
      ((s7 >> i) & 1U)
    buf[i] = (out & 0xFFU).to_byte()
  }
}

///|
/// Constant-time single-byte AES S-box wrapper (for KAT verification).
#warnings("-unused_value")
fn aes_sbox_byte(b : Byte) -> Byte {
  let tmp = FixedArray::make(1, b)
  aes_sub_bytes_slice(tmp, 1)
  let out = tmp[0]
  tmp[0] = b'\x00'
  out
}

///|
/// Branchless GF(2^8) multiply by `x` modulo `x^8 + x^4 + x^3 + x + 1` (`0x1b`).
fn aes_xtime(b : UInt) -> UInt {
  let hi = (b >> 7) & 1U
  let mask = 0U - hi
  ((b << 1) ^ (0x1BU & mask)) & 0xFFU
}

///|
/// AES-256 key expansion (32-byte key -> 240-byte expanded round keys = 15 x 16B).
fn aes256_expand_key(
  key32 : FixedArray[Byte],
  rk240 : FixedArray[Byte],
) -> Unit {
  for i = 0; i < 32; i = i + 1 {
    rk240[i] = key32[i]
  }
  let tmp = FixedArray::make(4, b'\x00')
  let mut rcon : UInt = 1U
  let mut bytes_gen = 32
  let mut word_idx = 8
  while bytes_gen < 240 {
    for j = 0; j < 4; j = j + 1 {
      tmp[j] = rk240[bytes_gen - 4 + j]
    }
    let rem = word_idx & 7
    if rem == 0 {
      let t0 = tmp[0]
      tmp[0] = tmp[1]
      tmp[1] = tmp[2]
      tmp[2] = tmp[3]
      tmp[3] = t0
      aes_sub_bytes_slice(tmp, 4)
      tmp[0] = ((tmp[0].to_uint() ^ rcon) & 0xFFU).to_byte()
      rcon = aes_xtime(rcon)
    } else if rem == 4 {
      aes_sub_bytes_slice(tmp, 4)
    }
    for j = 0; j < 4; j = j + 1 {
      rk240[bytes_gen + j] = (rk240[bytes_gen - 32 + j].to_uint() ^
        tmp[j].to_uint()).to_byte()
    }
    bytes_gen = bytes_gen + 4
    word_idx = word_idx + 1
  }
  wipe_bytes(tmp)
}

///|
fn aes_add_round_key(
  state : FixedArray[Byte],
  rk240 : FixedArray[Byte],
  round_off : Int,
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    state[i] = (state[i].to_uint() ^ rk240[round_off + i].to_uint()).to_byte()
  }
}

///|
fn aes_shift_rows(s : FixedArray[Byte]) -> Unit {
  // Row 1: shift left 1 (indices 1, 5, 9, 13)
  let t1 = s[1]
  s[1] = s[5]
  s[5] = s[9]
  s[9] = s[13]
  s[13] = t1
  // Row 2: shift left 2 (indices 2, 6, 10, 14)
  let t2 = s[2]
  let t6 = s[6]
  s[2] = s[10]
  s[6] = s[14]
  s[10] = t2
  s[14] = t6
  // Row 3: shift left 3 (indices 3, 7, 11, 15)
  let t15 = s[15]
  s[15] = s[11]
  s[11] = s[7]
  s[7] = s[3]
  s[3] = t15
}

///|
fn aes_mix_columns(s : FixedArray[Byte]) -> Unit {
  for c = 0; c < 4; c = c + 1 {
    let base = c << 2
    let a0 = s[base].to_uint()
    let a1 = s[base + 1].to_uint()
    let a2 = s[base + 2].to_uint()
    let a3 = s[base + 3].to_uint()
    let t = a0 ^ a1 ^ a2 ^ a3
    s[base] = (a0 ^ t ^ aes_xtime(a0 ^ a1)).to_byte()
    s[base + 1] = (a1 ^ t ^ aes_xtime(a1 ^ a2)).to_byte()
    s[base + 2] = (a2 ^ t ^ aes_xtime(a2 ^ a3)).to_byte()
    s[base + 3] = (a3 ^ t ^ aes_xtime(a3 ^ a0)).to_byte()
  }
}

///|
/// Constant-time AES-256 forward block encryption (`in16 -> out16`).
fn aes256_encrypt_block(
  rk240 : FixedArray[Byte],
  in16 : FixedArray[Byte],
  out16 : FixedArray[Byte],
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    out16[i] = in16[i]
  }
  aes_add_round_key(out16, rk240, 0)
  for round = 1; round <= 13; round = round + 1 {
    aes_sub_bytes_slice(out16, 16)
    aes_shift_rows(out16)
    aes_mix_columns(out16)
    aes_add_round_key(out16, rk240, round << 4)
  }
  aes_sub_bytes_slice(out16, 16)
  aes_shift_rows(out16)
  aes_add_round_key(out16, rk240, 224)
}

///|
/// Constant-time GF(2^128) multiplication `X * H` per NIST SP 800-38D Algorithm 1.
/// Bit 0 of each 128-bit element is the MSB of byte 0 (`hi >> 63`).
fn gf128_mul_ct(
  x_hi : UInt64,
  x_lo : UInt64,
  h_hi : UInt64,
  h_lo : UInt64,
) -> (UInt64, UInt64) {
  let mut z_hi = 0UL
  let mut z_lo = 0UL
  let mut v_hi = h_hi
  let mut v_lo = h_lo
  // High 64 bits of X (i = 0..63, MSB to LSB)
  for i = 0; i < 64; i = i + 1 {
    let shift = 63 - i
    let bit = (x_hi >> shift) & 1UL
    let mask = 0UL - bit
    z_hi = z_hi ^ (v_hi & mask)
    z_lo = z_lo ^ (v_lo & mask)
    let lsb = v_lo & 1UL
    let r_mask = 0UL - lsb
    let carry = (v_hi & 1UL) << 63
    v_lo = (v_lo >> 1) | carry
    v_hi = (v_hi >> 1) ^ (0xE100000000000000UL & r_mask)
  }
  // Low 64 bits of X (i = 64..127, MSB to LSB)
  for i = 0; i < 64; i = i + 1 {
    let shift = 63 - i
    let bit = (x_lo >> shift) & 1UL
    let mask = 0UL - bit
    z_hi = z_hi ^ (v_hi & mask)
    z_lo = z_lo ^ (v_lo & mask)
    let lsb = v_lo & 1UL
    let r_mask = 0UL - lsb
    let carry = (v_hi & 1UL) << 63
    v_lo = (v_lo >> 1) | carry
    v_hi = (v_hi >> 1) ^ (0xE100000000000000UL & r_mask)
  }
  (z_hi, z_lo)
}

///|
/// Absorb arbitrary byte slice `src[0..len)` into GHASH accumulator `(y_hi, y_lo)`
/// with zero-padding on any final partial 16-byte block.
fn ghash_update_bytes(
  y_hi_in : UInt64,
  y_lo_in : UInt64,
  h_hi : UInt64,
  h_lo : UInt64,
  src : FixedArray[Byte],
  len : Int,
) -> (UInt64, UInt64) {
  let mut y_hi = y_hi_in
  let mut y_lo = y_lo_in
  let blk = FixedArray::make(16, b'\x00')
  let mut off = 0
  while off < len {
    let rem = len - off
    let take = if rem < 16 { rem } else { 16 }
    for j = 0; j < 16; j = j + 1 {
      blk[j] = if j < take { src[off + j] } else { b'\x00' }
    }
    let b_hi = read_u64_be_fixed(blk, 0)
    let b_lo = read_u64_be_fixed(blk, 8)
    let (nh, nl) = gf128_mul_ct(y_hi ^ b_hi, y_lo ^ b_lo, h_hi, h_lo)
    y_hi = nh
    y_lo = nl
    off = off + 16
  }
  wipe_bytes(blk)
  (y_hi, y_lo)
}

///|
/// Constant-time AES-256-GCM authenticated decryption for a 32-byte secp256k1 scalar
/// envelope (`ct_and_tag48 = ciphertext32 || tag16`, 12-byte IV, `aad[0..aad_len)`).
///
/// Authenticates the 128-bit GCM tag in constant time BEFORE writing decrypted
/// plaintext bytes to `out_scalar32`. On authentication failure, `out_scalar32`
/// is explicitly zeroed and `Err(ERR_ENVELOPE_AUTH_FAILED)` is returned.
/// All internal key schedule and cipher scratch buffers are wiped before return.
pub fn aes256_gcm_open_32(
  key32 : FixedArray[Byte],
  iv12 : FixedArray[Byte],
  ct_and_tag48 : FixedArray[Byte],
  aad : FixedArray[Byte],
  aad_len : Int,
  out_scalar32 : FixedArray[Byte],
) -> Result[Unit, Int] {
  wipe_bytes(out_scalar32)
  if key32.length() != 32 ||
    iv12.length() != 12 ||
    ct_and_tag48.length() != 48 ||
    out_scalar32.length() != 32 ||
    aad_len < 0 ||
    aad_len > aad.length() ||
    aad_len > WS_ENVELOPE_AAD_MAX {
    return Err(ERR_INVALID_REQUEST)
  }
  if ct_is_all_zero_slice(key32, 0, 32) || ct_is_all_zero_slice(iv12, 0, 12) {
    return Err(ERR_ENVELOPE_AUTH_FAILED)
  }

  let rk = FixedArray::make(240, b'\x00')
  let zero_blk = FixedArray::make(16, b'\x00')
  let h_blk = FixedArray::make(16, b'\x00')
  let j0 = FixedArray::make(16, b'\x00')
  let s_mask = FixedArray::make(16, b'\x00')
  let ctr_blk = FixedArray::make(16, b'\x00')
  let ks_blk = FixedArray::make(16, b'\x00')
  let expected_tag = FixedArray::make(16, b'\x00')
  let pt_scratch = FixedArray::make(32, b'\x00')

  aes256_expand_key(key32, rk)

  // H = AES_K(0^128)
  aes256_encrypt_block(rk, zero_blk, h_blk)
  let h_hi = read_u64_be_fixed(h_blk, 0)
  let h_lo = read_u64_be_fixed(h_blk, 8)

  // J0 = IV(96) || 0x00000001
  for i = 0; i < 12; i = i + 1 {
    j0[i] = iv12[i]
  }
  j0[12] = b'\x00'
  j0[13] = b'\x00'
  j0[14] = b'\x00'
  j0[15] = b'\x01'

  // Compute GHASH(H, AAD, CT[0..32))
  let (y_hi1, y_lo1) = ghash_update_bytes(0UL, 0UL, h_hi, h_lo, aad, aad_len)
  let (y_hi2, y_lo2) = ghash_update_bytes(
    y_hi1,
    y_lo1,
    h_hi,
    h_lo,
    ct_and_tag48,
    32,
  )
  // Final length block: len(AAD)_bits_64be || len(CT)_bits_64be (32 * 8 = 256)
  let aad_bits = aad_len.to_uint64() << 3
  let ct_bits : UInt64 = 256UL
  let (y_hi3, y_lo3) = gf128_mul_ct(
    y_hi2 ^ aad_bits,
    y_lo2 ^ ct_bits,
    h_hi,
    h_lo,
  )

  // Expected tag = AES_K(J0) XOR GHASH
  aes256_encrypt_block(rk, j0, s_mask)
  let s_hi = read_u64_be_fixed(s_mask, 0)
  let s_lo = read_u64_be_fixed(s_mask, 8)
  write_u64_be_fixed(expected_tag, 0, s_hi ^ y_hi3)
  write_u64_be_fixed(expected_tag, 8, s_lo ^ y_lo3)

  // Constant-time 128-bit authentication tag check BEFORE decrypting into output!
  let tag_ok = ct_eq_fixed_slices(expected_tag, 0, ct_and_tag48, 32, 16)
  if !tag_ok {
    wipe_bytes(rk)
    wipe_bytes(h_blk)
    wipe_bytes(j0)
    wipe_bytes(s_mask)
    wipe_bytes(ctr_blk)
    wipe_bytes(ks_blk)
    wipe_bytes(expected_tag)
    wipe_bytes(pt_scratch)
    wipe_bytes(out_scalar32)
    return Err(ERR_ENVELOPE_AUTH_FAILED)
  }

  // Decrypt 2 AES-CTR blocks: counter = 2 for bytes [0..16), counter = 3 for bytes [16..32)
  for i = 0; i < 12; i = i + 1 {
    ctr_blk[i] = iv12[i]
  }
  ctr_blk[12] = b'\x00'
  ctr_blk[13] = b'\x00'
  ctr_blk[14] = b'\x00'
  ctr_blk[15] = b'\x02'
  aes256_encrypt_block(rk, ctr_blk, ks_blk)
  for i = 0; i < 16; i = i + 1 {
    pt_scratch[i] = (ct_and_tag48[i].to_uint() ^ ks_blk[i].to_uint()).to_byte()
  }

  ctr_blk[15] = b'\x03'
  aes256_encrypt_block(rk, ctr_blk, ks_blk)
  for i = 0; i < 16; i = i + 1 {
    pt_scratch[16 + i] = (ct_and_tag48[16 + i].to_uint() ^ ks_blk[i].to_uint()).to_byte()
  }

  // Validate decrypted secp256k1 scalar lies strictly in [1, n - 1]
  let d_u = u256_from_be_fixed(pt_scratch, 0)
  let scalar_valid = match @field.NonZeroScalarSecp256k1::from_u256_checked(d_u) {
    Ok(_) => true
    Err(_) => false
  }
  if scalar_valid {
    copy_fixed_slice(out_scalar32, 0, pt_scratch, 0, 32)
  } else {
    wipe_bytes(out_scalar32)
  }

  // Unconditionally wipe all internal AES/GHASH/plaintext scratch before returning
  wipe_bytes(rk)
  wipe_bytes(h_blk)
  wipe_bytes(j0)
  wipe_bytes(s_mask)
  wipe_bytes(ctr_blk)
  wipe_bytes(ks_blk)
  wipe_bytes(expected_tag)
  wipe_bytes(pt_scratch)

  if scalar_valid {
    Ok(())
  } else {
    Err(ERR_KEY_MISMATCH)
  }
}
