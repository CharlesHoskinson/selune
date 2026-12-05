///|
/// Private pure-MoonBit FIPS 180-4 SHA-256, RFC 2104 HMAC-SHA-256 (32-byte keys),
/// RFC 6979 §3.2 deterministic nonce derivation, and domain-separated key-material
/// commitment helper for `SecretScalarSecp256k1` and `SecretScalarP256` (Gate 5A).
///
/// Security invariants:
/// - Package-private ONLY: zero public functions, zero exposed `FixedArray` APIs (`WD-CAG-004`).
/// - Pure portable MoonBit: zero FFI, zero `/` or `%`, bit-identical across `native`,
///   `wasm`, `wasm-gc`, and `js`.
/// - Secret bytes (`d`, `K`, `V`, seed, candidate `k`) stay strictly in local mutable
///   `FixedArray[Byte]` / `FixedArray[UInt]` buffers that are explicitly wiped in place
///   before returning — never copied into immutable heap `Bytes`.

///|
/// Shared retry ceiling bound directly to `@proof_kernels.RFC6979_CANONICAL_MAX_RETRIES`
/// (`16`), matching native `MBCRYPTO_RFC6979_MAX_RETRY_IDX` (`16`).
const SECRET_RFC6979_MAX_RETRIES : Int = @proof_kernels.RFC6979_CANONICAL_MAX_RETRIES

///|
const SECRET_RFC6979_FIXED_EXTRA_ROUNDS : Int = 4

///|
/// Shared upper bound matching native `MBCRYPTO_RFC6979_MAX_DRBG_STEPS` (`V032-H-005`).
const SECRET_RFC6979_MAX_DRBG_STEPS : Int = 128

///|
/// Shared portable RFC 6979 retry-window schedule check (`V032-H-005`, `A2-13`):
/// enforces `0 <= retry_idx <= SECRET_RFC6979_MAX_RETRIES` (`16`) and
/// `fixed_steps = retry_idx + 1 + extra_rounds <= SECRET_RFC6979_MAX_DRBG_STEPS` (`128`),
/// matching native `mbcrypto.h` (`MBCRYPTO_RFC6979_MAX_RETRY_IDX == 16`, `FIXED_EXTRA_ROUNDS == 4`).
/// Unified error code: ANY out-of-range `retry_idx` (`< 0` or `> SECRET_RFC6979_MAX_RETRIES`)
/// returns `Err(ProtocolErrorCode::SizeLimitExceeded)`.
fn secret_rfc6979_fixed_window_steps(
  retry_idx : Int,
  max_retries? : Int = SECRET_RFC6979_MAX_RETRIES,
  extra_rounds? : Int = SECRET_RFC6979_FIXED_EXTRA_ROUNDS,
) -> Result[Int, @crypto_types.ProtocolErrorCode] {
  if max_retries < 0 ||
    max_retries > SECRET_RFC6979_MAX_RETRIES ||
    retry_idx < 0 ||
    retry_idx > max_retries {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  if extra_rounds < 0 {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  let steps = retry_idx + 1 + extra_rounds
  if steps <= 0 || steps > SECRET_RFC6979_MAX_DRBG_STEPS {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  Ok(steps)
}

///|
let k_secret_sha256_k : FixedArray[UInt] = [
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
let k_key_material_fp_domain : Bytes = b"silverfire.key_material_fp.v1"

///|
fn secret_wipe_bytes(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
fn secret_wipe_u32s(buf : FixedArray[UInt]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = 0U
  }
}

///|
fn secret_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn secret_load_be32(src : FixedArray[Byte], off : Int) -> UInt {
  (src[off].to_uint() << 24) |
  (src[off + 1].to_uint() << 16) |
  (src[off + 2].to_uint() << 8) |
  src[off + 3].to_uint()
}

///|
fn secret_store_be32(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = ((v >> 24) & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 3] = (v & 0xFFU).to_byte()
}

///|
fn secret_write_u64_be(dst : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  dst[off] = ((v >> 56) & 0xFFUL).to_byte()
  dst[off + 1] = ((v >> 48) & 0xFFUL).to_byte()
  dst[off + 2] = ((v >> 40) & 0xFFUL).to_byte()
  dst[off + 3] = ((v >> 32) & 0xFFUL).to_byte()
  dst[off + 4] = ((v >> 24) & 0xFFUL).to_byte()
  dst[off + 5] = ((v >> 16) & 0xFFUL).to_byte()
  dst[off + 6] = ((v >> 8) & 0xFFUL).to_byte()
  dst[off + 7] = (v & 0xFFUL).to_byte()
}

///|
fn secret_read_u64_be(src : FixedArray[Byte], off : Int) -> UInt64 {
  (src[off].to_uint64() << 56) |
  (src[off + 1].to_uint64() << 48) |
  (src[off + 2].to_uint64() << 40) |
  (src[off + 3].to_uint64() << 32) |
  (src[off + 4].to_uint64() << 24) |
  (src[off + 5].to_uint64() << 16) |
  (src[off + 6].to_uint64() << 8) |
  src[off + 7].to_uint64()
}

///|
fn secret_u256_to_be_fixed(
  u : @core.U256,
  dst : FixedArray[Byte],
  off : Int,
) -> Unit {
  secret_write_u64_be(dst, off, u.l3)
  secret_write_u64_be(dst, off + 8, u.l2)
  secret_write_u64_be(dst, off + 16, u.l1)
  secret_write_u64_be(dst, off + 24, u.l0)
}

///|
fn secret_u256_from_be_fixed(src : FixedArray[Byte]) -> @core.U256 {
  @core.U256::from_limbs(
    secret_read_u64_be(src, 24),
    secret_read_u64_be(src, 16),
    secret_read_u64_be(src, 8),
    secret_read_u64_be(src, 0),
  )
}

///|
/// FIPS 180-4 SHA-256 over `msg[0..msg_len)` into `out[0..32)`.
/// Aliasing-safe (`out` may alias `msg`); zero `/` or `%`; wipes internal scratch buffers.
fn secret_sha256_fixed(
  msg : FixedArray[Byte],
  msg_len : Int,
  out : FixedArray[Byte],
) -> Unit {
  if msg_len < 0 || msg_len > msg.length() || out.length() < 32 {
    abort("secret_sha256_fixed: invalid buffer bounds")
  }
  let rem = (msg_len + 9) & 63
  let pad_zeros = (64 - rem) & 63
  let total_len = msg_len + 1 + pad_zeros + 8
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  let bit_len = msg_len.to_uint64() << 3
  secret_write_u64_be(padded, total_len - 8, bit_len)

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
      w[i] = secret_load_be32(padded, off + (i << 2))
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = secret_rotr32(w[i - 15], 7) ^
        secret_rotr32(w[i - 15], 18) ^
        (w[i - 15] >> 3)
      let s1 = secret_rotr32(w[i - 2], 17) ^
        secret_rotr32(w[i - 2], 19) ^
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
      let s1 = secret_rotr32(e, 6) ^
        secret_rotr32(e, 11) ^
        secret_rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFF_FFFFU) & g)
      let temp1 = h + s1 + ch + k_secret_sha256_k[i] + w[i]
      let s0 = secret_rotr32(a, 2) ^
        secret_rotr32(a, 13) ^
        secret_rotr32(a, 22)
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

  secret_store_be32(out, 0, h0)
  secret_store_be32(out, 4, h1)
  secret_store_be32(out, 8, h2)
  secret_store_be32(out, 12, h3)
  secret_store_be32(out, 16, h4)
  secret_store_be32(out, 20, h5)
  secret_store_be32(out, 24, h6)
  secret_store_be32(out, 28, h7)
  secret_wipe_bytes(padded)
  secret_wipe_u32s(w)
}

///|
/// RFC 2104 HMAC-SHA-256 specialized for 32-byte keys (`key32.length() == 32`).
/// Aliasing-safe (`out32` may alias `key32` and/or `msg`); wipes all staging buffers.
fn secret_hmac_sha256_k32(
  key32 : FixedArray[Byte],
  msg : FixedArray[Byte],
  msg_len : Int,
  out32 : FixedArray[Byte],
) -> Unit {
  if key32.length() < 32 ||
    msg_len < 0 ||
    msg_len > msg.length() ||
    out32.length() < 32 {
    abort("secret_hmac_sha256_k32: invalid buffer bounds")
  }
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
  secret_sha256_fixed(inner, 64 + msg_len, inner_hash)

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
  secret_sha256_fixed(outer, 96, out32)

  secret_wipe_bytes(inner)
  secret_wipe_bytes(inner_hash)
  secret_wipe_bytes(outer)
}

///|
/// Core RFC 6979 §3.2 HMAC-SHA-256 deterministic nonce derivation for supported
/// 256-bit prime subgroup orders (`k_secp256k1_n` or `k_p256_n`; `qlen = hlen = 256`,
/// `rlen = 32`), returning the `retry_idx`-th valid candidate `1 <= k < order`.
///
/// Precondition validation precedence (pinned by whitebox tests, `A2-12`/`A2-13`):
///   1. `retry_idx` outside `[0, SECRET_RFC6979_MAX_RETRIES]` -> `Err(SizeLimitExceeded)`.
///   2. Unsupported `order` (neither `k_secp256k1_n` nor `k_p256_n`) -> `Err(InvalidEncoding)`.
///   3. Invalid secret scalar (`secret == 0` or `secret >= order`) -> `Err(InvalidEncoding)`
///      (EXPLICIT PUBLIC-ERROR DECLASSIFICATION, `A2-12`: public contract precondition;
///      all checked `SecretScalar*` constructors already enforce `1 <= secret < order`).
///   4. Fixed-window Step h exhaustion -> `Err(SizeLimitExceeded)` (`<= 2^-160` P-256 at
///      `retry_idx=0`, `<= 2^-145.6` at max `retry_idx=16`; `<= 2^-638` secp256k1).
///
/// Step h uses a pure public fixed schedule (`fixed_steps = retry_idx + 1 +
/// SECRET_RFC6979_FIXED_EXTRA_ROUNDS`) with zero secret-dependent tail loop or early
/// break (`SF-01`), and all paths after buffer allocation exit through one unified
/// cleanup wiping `seed`, `k`, `v`, and `v_zero` (`A2-11`).
fn secret_derive_rfc6979_u256(
  secret : @core.U256,
  digest : @crypto_types.Digest32,
  order : @core.U256,
  retry_idx : Int,
) -> Result[@core.U256, @crypto_types.ProtocolErrorCode] {
  let fixed_steps = match
    secret_rfc6979_fixed_window_steps(
      retry_idx,
      max_retries=SECRET_RFC6979_MAX_RETRIES,
      extra_rounds=SECRET_RFC6979_FIXED_EXTRA_ROUNDS,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let is_supported_order = @core.ct_eq_u256(order, k_secp256k1_n).bit_or(
    @core.ct_eq_u256(order, k_p256_n),
  )
  if !is_supported_order.to_bool() {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  // CT-DECLASSIFY (`A2-12`): explicit public-error declassification of the 1-bit
  // key-validity precondition (`1 <= secret < order`) prior to DRBG initialization.
  // Public callers already enforce this invariant via `SecretScalar*::from_be_bytes`,
  // and rejection produces the public `Err(InvalidEncoding)` outcome without touching
  // any DRBG state. This is strictly separate from the constant-time Step h loop below.
  let secret_valid = @core.ct_is_zero_u256(secret).not().bit_and(
    @core.ct_lt_u256(secret, order),
  )
  if !secret_valid.to_bool() {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }

  let z = @core.U256::from_digest32_be(digest)
  let h_mod = ct_sub_if_ge(z, order)

  // Allocate all transient secret buffers up front; zero early returns are permitted
  // from this point until the single unified cleanup block below (`A2-11`).
  // Step b & c
  let v = FixedArray::make(32, b'\x01')
  let k = FixedArray::make(32, b'\x00')
  // Staging seed buffer: V (32) || marker (1) || int2octets(x) (32) || bits2octets(h1) (32)
  let seed = FixedArray::make(97, b'\x00')
  let v_zero = FixedArray::make(33, b'\x00')

  secret_u256_to_be_fixed(secret, seed, 33)
  secret_u256_to_be_fixed(h_mod, seed, 65)

  // Step d & e
  for i = 0; i < 32; i = i + 1 {
    seed[i] = v[i]
  }
  seed[32] = b'\x00'
  secret_hmac_sha256_k32(k, seed, 97, k)
  secret_hmac_sha256_k32(k, v, 32, v)

  // Step f & g
  for i = 0; i < 32; i = i + 1 {
    seed[i] = v[i]
  }
  seed[32] = b'\x01'
  secret_hmac_sha256_k32(k, seed, 97, k)
  secret_hmac_sha256_k32(k, v, 32, v)

  // Secret x_octets and h_octets are no longer needed past step g; wipe eagerly
  // (and wipe again in the unified exit cleanup below).
  secret_wipe_bytes(seed)

  // Step h: pure public fixed schedule (`fixed_steps = retry_idx + 1 +
  // SECRET_RFC6979_FIXED_EXTRA_ROUNDS`, sourced solely from
  // `secret_rfc6979_fixed_window_steps`) with zero secret-dependent loop entry or
  // early break (`SF-01`, `V032-H-005`, `A2-11`).
  let target_retry = retry_idx.to_uint64()
  let mut accepted = 0
  let mut selected = @core.U256::zero()
  let mut found_choice = @core.Choice::false_()
  for _step = 0; _step < fixed_steps; _step = _step + 1 {
    secret_hmac_sha256_k32(k, v, 32, v)
    let cand = secret_u256_from_be_fixed(v)
    let is_nonzero = @core.ct_is_zero_u256(cand).not()
    let is_lt_order = @core.ct_lt_u256(cand, order)
    let valid = is_nonzero.bit_and(is_lt_order)
    let eq_retry = @core.ct_eq_u64(accepted.to_uint64(), target_retry)
    let take = valid.bit_and(eq_retry).bit_and(found_choice.not())
    selected = @core.ct_select_u256(take, cand, selected)
    found_choice = found_choice.bit_or(take)
    accepted = accepted + (valid.to_u32().reinterpret_as_int() & 1)
    // Step h.3: K = HMAC_K(V || 0x00), V = HMAC_K(V) — always executed in fixed schedule.
    for i = 0; i < 32; i = i + 1 {
      v_zero[i] = v[i]
    }
    v_zero[32] = b'\x00'
    secret_hmac_sha256_k32(k, v_zero, 33, k)
    secret_hmac_sha256_k32(k, v, 32, v)
  }

  // Unified single-exit cleanup wiping every transient secret buffer (`A2-11`).
  secret_wipe_bytes(seed)
  secret_wipe_bytes(k)
  secret_wipe_bytes(v)
  secret_wipe_bytes(v_zero)

  if found_choice.to_bool() {
    Ok(selected)
  } else {
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
}

///|
/// Domain-separated one-way commitment `SHA-256("silverfire.key_material_fp.v1" || 32-byte BE secret)`
/// for revocation and cross-curve key-reuse tracking without ever leaking the secret scalar.
fn secret_key_material_fingerprint(secret : @core.U256) -> Bytes {
  let prefix_len = k_key_material_fp_domain.length()
  let buf = FixedArray::make(prefix_len + 32, b'\x00')
  for i = 0; i < prefix_len; i = i + 1 {
    buf[i] = k_key_material_fp_domain[i]
  }
  secret_u256_to_be_fixed(secret, buf, prefix_len)
  let out = FixedArray::make(32, b'\x00')
  secret_sha256_fixed(buf, prefix_len + 32, out)
  secret_wipe_bytes(buf)
  let fp = Bytes::from_array(out)
  secret_wipe_bytes(out)
  fp
}
