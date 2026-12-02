///|
/// Named hedged nonce derivation (`HedgedRfc6979Sha256V1` and BIP-340 synthetic
/// tagged-hash nonces) using strictly mutable wipeable SHA-256 / HMAC-SHA-256
/// staging buffers (`WASM-SIGN-013`, `WASM-SIGN-014`).
///
/// Compiles ONLY on `["wasm", "native"]`. Zero deterministic fallback exported.

///|
const HEDGED_RFC6979_FIXED_EXTRA_ROUNDS : Int = 4

///|
let k_ws_sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
/// Precomputed `SHA256("BIP0340/aux")`.
let k_ws_bip340_tag_aux : FixedArray[Byte] = [
  b'\xf1', b'\xef', b'\x4e', b'\x5e', b'\xc0', b'\x63', b'\xca', b'\xda',
  b'\x6d', b'\x94', b'\xca', b'\xfa', b'\x9d', b'\x98', b'\x7e', b'\xa0',
  b'\x69', b'\x26', b'\x58', b'\x39', b'\xec', b'\xc1', b'\x1f', b'\x97',
  b'\x2d', b'\x77', b'\xa5', b'\x2e', b'\xd8', b'\xc1', b'\xcc', b'\x90',
]

///|
/// Precomputed `SHA256("BIP0340/nonce")`.
let k_ws_bip340_tag_nonce : FixedArray[Byte] = [
  b'\x07', b'\x49', b'\x77', b'\x34', b'\xa7', b'\x9b', b'\xcb', b'\x35',
  b'\x5b', b'\x9b', b'\x8c', b'\x7d', b'\x03', b'\x4f', b'\x12', b'\x1c',
  b'\xf4', b'\x34', b'\xd7', b'\x3e', b'\xf7', b'\x2d', b'\xda', b'\x19',
  b'\x87', b'\x00', b'\x61', b'\xfb', b'\x52', b'\xbf', b'\xeb', b'\x2f',
]

///|
/// Precomputed `SHA256("BIP0340/challenge")`.
let k_ws_bip340_tag_challenge : FixedArray[Byte] = [
  b'\x7b', b'\xb5', b'\x2d', b'\x7a', b'\x9f', b'\xef', b'\x58', b'\x32',
  b'\x3e', b'\xb1', b'\xbf', b'\x7a', b'\x40', b'\x7d', b'\xb3', b'\x82',
  b'\xd2', b'\xf3', b'\xf2', b'\xd8', b'\x1b', b'\xb1', b'\x22', b'\x4f',
  b'\x49', b'\xfe', b'\x51', b'\x8f', b'\x6d', b'\x48', b'\xd3', b'\x7c',
]

///|
fn ws_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn ws_load_be32(src : FixedArray[Byte], off : Int) -> UInt {
  (src[off].to_uint() << 24) |
  (src[off + 1].to_uint() << 16) |
  (src[off + 2].to_uint() << 8) |
  src[off + 3].to_uint()
}

///|
fn ws_store_be32(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = ((v >> 24) & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 3] = (v & 0xFFU).to_byte()
}

///|
/// Private wipeable FIPS 180-4 SHA-256 over `msg[0..msg_len)` into `out[0..32)`.
/// Aliasing-safe; wipes all internal state and padding buffers before returning.
fn ws_sha256_fixed(
  msg : FixedArray[Byte],
  msg_len : Int,
  out : FixedArray[Byte],
) -> Unit {
  let rem = (msg_len + 9) & 63
  let pad_zeros = (64 - rem) & 63
  let total_len = msg_len + 1 + pad_zeros + 8
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  let bit_len = msg_len.to_uint64() << 3
  write_u64_be_fixed(padded, total_len - 8, bit_len)

  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  let mut off = 0
  while off < total_len {
    for i = 0; i < 16; i = i + 1 {
      w[i] = ws_load_be32(padded, off + (i << 2))
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = ws_rotr32(w[i - 15], 7) ^
        ws_rotr32(w[i - 15], 18) ^
        (w[i - 15] >> 3)
      let s1 = ws_rotr32(w[i - 2], 17) ^
        ws_rotr32(w[i - 2], 19) ^
        (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let s1 = ws_rotr32(e, 6) ^ ws_rotr32(e, 11) ^ ws_rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFF_FFFFU) & g)
      let temp1 = h + s1 + ch + k_ws_sha256_k[i] + w[i]
      let s0 = ws_rotr32(a, 2) ^ ws_rotr32(a, 13) ^ ws_rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    off = off + 64
  }

  ws_store_be32(out, 0, h0)
  ws_store_be32(out, 4, h1)
  ws_store_be32(out, 8, h2)
  ws_store_be32(out, 12, h3)
  ws_store_be32(out, 16, h4)
  ws_store_be32(out, 20, h5)
  ws_store_be32(out, 24, h6)
  ws_store_be32(out, 28, h7)
  wipe_bytes(padded)
  wipe_u32s(w)
}

///|
/// Private wipeable RFC 2104 HMAC-SHA-256 for 32-byte keys (`out32` may alias `key32`/`msg`).
fn ws_hmac_sha256_k32(
  key32 : FixedArray[Byte],
  msg : FixedArray[Byte],
  msg_len : Int,
  out32 : FixedArray[Byte],
) -> Unit {
  let inner = FixedArray::make(64 + msg_len, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    inner[i] = (key32[i].to_int() ^ 0x36).to_byte()
  }
  for i = 32; i < 64; i = i + 1 {
    inner[i] = b'\x36'
  }
  for i = 0; i < msg_len; i = i + 1 {
    inner[64 + i] = msg[i]
  }
  let inner_hash = FixedArray::make(32, b'\x00')
  ws_sha256_fixed(inner, 64 + msg_len, inner_hash)

  let outer = FixedArray::make(96, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    outer[i] = (key32[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 32; i < 64; i = i + 1 {
    outer[i] = b'\x5c'
  }
  for i = 0; i < 32; i = i + 1 {
    outer[64 + i] = inner_hash[i]
  }
  ws_sha256_fixed(outer, 96, out32)
  wipe_bytes(inner)
  wipe_bytes(inner_hash)
  wipe_bytes(outer)
}

///|
/// Core RFC 6979 §3.2 / §3.6 HMAC-SHA-256 DRBG over supported 256-bit prime
/// subgroup orders (`@field.secp256k1_n()` or `@field.p256_n()`).
/// When `extra_a` is `Some(a32)` (`a32.length() == 32`), appends `a32` in BOTH
/// initial HMAC updates (`V || 0x00 || x || h1 || a` and `V || 0x01 || x || h1 || a`)
/// per `HedgedRfc6979Sha256V1` (`WASM-SIGN-013`).
/// Uses a pure public fixed schedule (`retry_idx + 1 + HEDGED_RFC6979_FIXED_EXTRA_ROUNDS`,
/// i.e. `retry_idx + 5`) with zero secret-dependent tail loop or early break (`SF-01`),
/// failing closed with `ERR_ZERO_COMPONENT` if exhausted (`<= 2^-160` P-256 at `retry_idx=0`,
/// `<= 2^-145.6` at max `retry_idx=16`; `<= 2^-638` secp256k1).
/// Package-private: production callers MUST call `derive_hedged_rfc6979_sha256_v1`
/// which enforces mandatory non-zero 32-byte `a`.
fn rfc6979_sha256_core_internal(
  secret_d : @core.U256,
  digest32 : FixedArray[Byte],
  order : @core.U256,
  extra_a : FixedArray[Byte]?,
  retry_idx : Int,
) -> Result[@core.U256, Int] {
  if digest32.length() != 32 || retry_idx < 0 || retry_idx > 16 {
    return Err(ERR_INVALID_REQUEST)
  }
  let is_supported_order = @core.ct_eq_u256(order, @field.secp256k1_n()).bit_or(
    @core.ct_eq_u256(order, @field.p256_n()),
  )
  if !is_supported_order.to_bool() {
    return Err(ERR_INVALID_REQUEST)
  }
  let seed_len = match extra_a {
    Some(a) => {
      if a.length() != 32 {
        return Err(ERR_ENTROPY_INVALID)
      }
      129
    }
    None => 97
  }
  let z = u256_from_be_fixed(digest32, 0)
  let h_mod = ct_sub_if_ge_u256(z, order)

  let v = FixedArray::make(32, b'\x01')
  let k = FixedArray::make(32, b'\x00')
  let seed = FixedArray::make(seed_len, b'\x00')
  u256_to_be_fixed(secret_d, seed, 33)
  u256_to_be_fixed(h_mod, seed, 65)
  match extra_a {
    Some(a) => copy_fixed_slice(seed, 97, a, 0, 32)
    None => ()
  }

  // Step d & e: K = HMAC_K(V || 0x00 || int2octets(d) || bits2octets(H(m)) [|| a]), V = HMAC_K(V)
  copy_fixed_slice(seed, 0, v, 0, 32)
  seed[32] = b'\x00'
  ws_hmac_sha256_k32(k, seed, seed_len, k)
  ws_hmac_sha256_k32(k, v, 32, v)

  // Step f & g: K = HMAC_K(V || 0x01 || int2octets(d) || bits2octets(H(m)) [|| a]), V = HMAC_K(V)
  copy_fixed_slice(seed, 0, v, 0, 32)
  seed[32] = b'\x01'
  ws_hmac_sha256_k32(k, seed, seed_len, k)
  ws_hmac_sha256_k32(k, v, 32, v)

  wipe_bytes(seed)

  // Step h: pure public fixed schedule (`fixed_steps = retry_idx + 5`) with zero
  // secret-dependent loop entry or early break (`SF-01`; exhaustion probability
  // `<= 2^-160` P-256 at `retry_idx=0`, `<= 2^-145.6` at max `retry_idx=16`,
  // `<= 2^-638` secp256k1; fails closed with `ERR_ZERO_COMPONENT`).
  let fixed_steps = retry_idx + 1 + HEDGED_RFC6979_FIXED_EXTRA_ROUNDS
  let target_retry = retry_idx.to_uint64()
  let v_zero = FixedArray::make(33, b'\x00')
  let mut accepted = 0
  let mut selected = @core.U256::zero()
  let mut found_choice = @core.Choice::false_()
  for _step = 0; _step < fixed_steps; _step = _step + 1 {
    ws_hmac_sha256_k32(k, v, 32, v)
    let cand = u256_from_be_fixed(v, 0)
    let is_nonzero = @core.ct_is_zero_u256(cand).not()
    let is_lt_order = @core.ct_lt_u256(cand, order)
    let valid = is_nonzero.bit_and(is_lt_order)
    let eq_retry = @core.ct_eq_u64(accepted.to_uint64(), target_retry)
    let take = valid.bit_and(eq_retry).bit_and(found_choice.not())
    selected = @core.ct_select_u256(take, cand, selected)
    found_choice = found_choice.bit_or(take)
    accepted = accepted + (valid.to_u32().reinterpret_as_int() & 1)
    // Step h.3: K = HMAC_K(V || 0x00), V = HMAC_K(V) — always executed in fixed schedule.
    copy_fixed_slice(v_zero, 0, v, 0, 32)
    v_zero[32] = b'\x00'
    ws_hmac_sha256_k32(k, v_zero, 33, k)
    ws_hmac_sha256_k32(k, v, 32, v)
  }

  wipe_bytes(k)
  wipe_bytes(v)
  wipe_bytes(v_zero)

  if found_choice.to_bool() {
    Ok(selected)
  } else {
    Err(ERR_ZERO_COMPONENT)
  }
}

///|
/// Production `HedgedRfc6979Sha256V1` nonce derivation for `secp256k1` (`WASM-SIGN-013`).
/// Strictly requires 32 fresh non-zero bytes `hedging_a32`; never falls back to deterministic RFC 6979.
fn derive_hedged_rfc6979_sha256_v1(
  secret_d : @core.U256,
  digest32 : FixedArray[Byte],
  hedging_a32 : FixedArray[Byte],
) -> Result[@core.U256, Int] {
  if hedging_a32.length() != 32 || ct_is_all_zero_slice(hedging_a32, 0, 32) {
    return Err(ERR_ENTROPY_INVALID)
  }
  rfc6979_sha256_core_internal(
    secret_d,
    digest32,
    @field.secp256k1_n(),
    Some(hedging_a32),
    0,
  )
}

///|
/// BIP-340 `t = bytes(d) XOR tagged_hash("BIP0340/aux", aux_rand32)` into `out_t32`.
/// Wipes all staging buffers before returning.
fn bip340_derive_masked_d_aux(
  d_bytes32 : FixedArray[Byte],
  aux_rand32 : FixedArray[Byte],
  out_t32 : FixedArray[Byte],
) -> Unit {
  let msg = FixedArray::make(96, b'\x00')
  copy_fixed_slice(msg, 0, k_ws_bip340_tag_aux, 0, 32)
  copy_fixed_slice(msg, 32, k_ws_bip340_tag_aux, 0, 32)
  copy_fixed_slice(msg, 64, aux_rand32, 0, 32)
  let h_aux = FixedArray::make(32, b'\x00')
  ws_sha256_fixed(msg, 96, h_aux)
  for i = 0; i < 32; i = i + 1 {
    out_t32[i] = (d_bytes32[i].to_int() ^ h_aux[i].to_int()).to_byte()
  }
  wipe_bytes(msg)
  wipe_bytes(h_aux)
}

///|
/// BIP-340 synthetic nonce `k' = int(tagged_hash("BIP0340/nonce", t || pk_x || msg32)) mod n`.
/// Rejects `k' == 0` with `ERR_ZERO_COMPONENT`. Wipes all staging buffers.
fn bip340_derive_nonce_k_prime(
  t32 : FixedArray[Byte],
  pk_x32 : FixedArray[Byte],
  msg32 : FixedArray[Byte],
) -> Result[@core.U256, Int] {
  let buf = FixedArray::make(160, b'\x00')
  copy_fixed_slice(buf, 0, k_ws_bip340_tag_nonce, 0, 32)
  copy_fixed_slice(buf, 32, k_ws_bip340_tag_nonce, 0, 32)
  copy_fixed_slice(buf, 64, t32, 0, 32)
  copy_fixed_slice(buf, 96, pk_x32, 0, 32)
  copy_fixed_slice(buf, 128, msg32, 0, 32)
  let rand = FixedArray::make(32, b'\x00')
  ws_sha256_fixed(buf, 160, rand)
  let raw = u256_from_be_fixed(rand, 0)
  wipe_bytes(buf)
  wipe_bytes(rand)
  let reduced = ct_sub_if_ge_u256(raw, @field.secp256k1_n())
  if @core.ct_is_zero_u256(reduced).to_bool() {
    return Err(ERR_ZERO_COMPONENT)
  }
  Ok(reduced)
}

///|
/// BIP-340 challenge `e = int(tagged_hash("BIP0340/challenge", rx32 || pk_x32 || msg32)) mod n`.
fn bip340_derive_challenge_e(
  rx32 : FixedArray[Byte],
  pk_x32 : FixedArray[Byte],
  msg32 : FixedArray[Byte],
) -> @field.FnSecp256k1 {
  let buf = FixedArray::make(160, b'\x00')
  copy_fixed_slice(buf, 0, k_ws_bip340_tag_challenge, 0, 32)
  copy_fixed_slice(buf, 32, k_ws_bip340_tag_challenge, 0, 32)
  copy_fixed_slice(buf, 64, rx32, 0, 32)
  copy_fixed_slice(buf, 96, pk_x32, 0, 32)
  copy_fixed_slice(buf, 128, msg32, 0, 32)
  let h = FixedArray::make(32, b'\x00')
  ws_sha256_fixed(buf, 160, h)
  let raw = u256_from_be_fixed(h, 0)
  wipe_bytes(buf)
  wipe_bytes(h)
  let reduced = ct_sub_if_ge_u256(raw, @field.secp256k1_n())
  @field.FnSecp256k1::from_u256_checked(reduced).unwrap()
}
