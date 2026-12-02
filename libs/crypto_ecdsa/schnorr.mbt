///|
/// Cardano CIP-49 / Plutus V3 `verifySchnorrSecp256k1Signature` and BIP-340
/// Schnorr verification + native-only constant-time signing over `secp256k1`
/// (`y^2 = x^3 + 7`).
///
/// Security posture (`CAG-17`, `CAG-22`, `CAG-24`, `CAG-25`, PR #8 `8.2/8-2/8-3`):
/// - Public BIP-340 verification (`verify_schnorr_secp256k1` / `verify_schnorr_secp256k1_bip340`)
///   runs deterministically across all 4 targets (`native`, `wasm`, `wasm-gc`, `js`)
///   via Selûne's fast `Fe9` `secp256k1` curve engine (`verify_schnorr_r_secp256k1`).
/// - BIP-340 signing (`sign_schnorr_secp256k1_typed` / `sign_schnorr_secp256k1_bip340_with_aux`)
///   and raw secret-key derivation (`bip340_xonly_pubkey_from_seckey`) are **Native ONLY**:
///   managed targets (`wasm`, `wasm-gc`, `js`) fail closed immediately with
///   `Err(UnsupportedTarget)` / `Err(ForbiddenCapability)`.
/// - On `native`, secret scalar operations route strictly through `SecretScalarSecp256k1`
///   with constant-time `ct_select` on `is_odd_choice()` (ZERO `.to_bool()` secret parity
///   branches), constant-time modular arithmetic (`ct_inv`, `ct_mul_secret`, `ct_mul_mod_n`,
///   `ct_sign_s`), private wipeable local SHA-256 scratch buffers explicitly zeroized on
///   BOTH success and error paths, and an explicit constant-time `ZeroNonce` exceptional-exit
///   policy check (`k' == 0 mod n`, probability `~2^-256` per BIP-340).
/// - Final signature `(r, s)` is declassified ONLY as the public signature candidate and
///   self-verified against `P` before release; any self-check failure fails closed without
///   returning candidate bytes.

///|
/// Precomputed `SHA256("BIP0340/challenge")`:
/// `7bb52d7a9fef58323eb1bf7a407db382d2f3f2d81bb1224f49fe518f6d48d37c`.
let k_bip340_tag_challenge : Bytes = [
  b'\x7b', b'\xb5', b'\x2d', b'\x7a', b'\x9f', b'\xef', b'\x58', b'\x32',
  b'\x3e', b'\xb1', b'\xbf', b'\x7a', b'\x40', b'\x7d', b'\xb3', b'\x82',
  b'\xd2', b'\xf3', b'\xf2', b'\xd8', b'\x1b', b'\xb1', b'\x22', b'\x4f',
  b'\x49', b'\xfe', b'\x51', b'\x8f', b'\x6d', b'\x48', b'\xd3', b'\x7c',
]

///|
/// Precomputed `SHA256("BIP0340/aux")`:
/// `f1ef4e5ec063cada6d94cafa9d987ea069265839ecc11f972d77a52ed8c1cc90`.
let k_bip340_tag_aux : Bytes = [
  b'\xf1', b'\xef', b'\x4e', b'\x5e', b'\xc0', b'\x63', b'\xca', b'\xda',
  b'\x6d', b'\x94', b'\xca', b'\xfa', b'\x9d', b'\x98', b'\x7e', b'\xa0',
  b'\x69', b'\x26', b'\x58', b'\x39', b'\xec', b'\xc1', b'\x1f', b'\x97',
  b'\x2d', b'\x77', b'\xa5', b'\x2e', b'\xd8', b'\xc1', b'\xcc', b'\x90',
]

///|
/// Precomputed `SHA256("BIP0340/nonce")`:
/// `07497734a79bcb355b9b8c7d034f121cf434d73ef72dda19870061fb52bfeb2f`.
let k_bip340_tag_nonce : Bytes = [
  b'\x07', b'\x49', b'\x77', b'\x34', b'\xa7', b'\x9b', b'\xcb', b'\x35',
  b'\x5b', b'\x9b', b'\x8c', b'\x7d', b'\x03', b'\x4f', b'\x12', b'\x1c',
  b'\xf4', b'\x34', b'\xd7', b'\x3e', b'\xf7', b'\x2d', b'\xda', b'\x19',
  b'\x87', b'\x00', b'\x61', b'\xfb', b'\x52', b'\xbf', b'\xeb', b'\x2f',
]

///|
let k_schnorr_sha256_k : FixedArray[UInt] = [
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
/// Typed rejection cause for well-formed inputs that fail BIP-340 Schnorr verification
/// (maps to Plutus V3 `false`, NEVER a builtin evaluation error).
#derive(Eq, Debug)
pub(all) enum SchnorrRejectReason {
  OutOfRangeR
  OutOfRangeS
  InfinityResult
  VerifyEquationFailed
}

///|
pub fn SchnorrRejectReason::reason_code(self : SchnorrRejectReason) -> String {
  match self {
    OutOfRangeR => "OutOfRangeR"
    OutOfRangeS => "OutOfRangeS"
    InfinityResult => "InfinityResult"
    VerifyEquationFailed => "VerifyEquationFailed"
  }
}

///|
pub impl Show for SchnorrRejectReason with output(self, logger) {
  logger.write_string(self.reason_code())
}

///|
/// Typed malformed-input cause for BIP-340 Schnorr verification
/// (maps to Plutus V3 builtin evaluation failure).
#derive(Eq, Debug)
pub(all) enum SchnorrMalformedCause {
  MalformedPubkey32
  MalformedSig64
  ChallengeDigestLength
}

///|
pub fn SchnorrMalformedCause::reason_code(
  self : SchnorrMalformedCause,
) -> String {
  match self {
    MalformedPubkey32 => "MalformedPubkey32"
    MalformedSig64 => "MalformedSig64"
    ChallengeDigestLength => "ChallengeDigestLength"
  }
}

///|
pub impl Show for SchnorrMalformedCause with output(self, logger) {
  logger.write_string(self.reason_code())
}

///|
/// Sealed malformed-input detail for BIP-340 verification.
#derive(Eq, Debug)
pub struct SchnorrMalformedDetail {
  priv code : @crypto_types.ProtocolErrorCode
  priv cause : SchnorrMalformedCause
}

///|
fn SchnorrMalformedDetail::new(
  code : @crypto_types.ProtocolErrorCode,
  cause : SchnorrMalformedCause,
) -> SchnorrMalformedDetail {
  let effective_code = if code == @crypto_types.ProtocolErrorCode::Ok {
    @crypto_types.ProtocolErrorCode::InvalidEncoding
  } else {
    code
  }
  { code: effective_code, cause }
}

///|
pub fn SchnorrMalformedDetail::code(
  self : SchnorrMalformedDetail,
) -> @crypto_types.ProtocolErrorCode {
  self.code
}

///|
pub fn SchnorrMalformedDetail::cause(
  self : SchnorrMalformedDetail,
) -> SchnorrMalformedCause {
  self.cause
}

///|
pub fn SchnorrMalformedDetail::reason_code(
  self : SchnorrMalformedDetail,
) -> String {
  self.cause.reason_code()
}

///|
/// Sealed typed BIP-340 / Plutus V3 Schnorr verification outcome.
/// Separates Plutus `false` (`InvalidSignature(SchnorrRejectReason)`) from
/// Plutus builtin evaluation failure (`MalformedInputError(SchnorrMalformedDetail)`).
#derive(Eq, Debug)
pub enum SchnorrVerifyOutcome {
  Valid
  InvalidSignature(SchnorrRejectReason)
  MalformedInputError(SchnorrMalformedDetail)
}

///|
pub fn SchnorrVerifyOutcome::is_valid(self : SchnorrVerifyOutcome) -> Bool {
  match self {
    Valid => true
    InvalidSignature(_) | MalformedInputError(_) => false
  }
}

///|
/// Convert typed BIP-340 verification outcome into wire-compatible `Cip49VerifyOutcome`
/// used by `libs/cardano_cek` and ledger adapters (single source of truth).
pub fn SchnorrVerifyOutcome::to_wire_outcome(
  self : SchnorrVerifyOutcome,
) -> Cip49VerifyOutcome {
  match self {
    Valid => Cip49VerifyOutcome::Valid
    InvalidSignature(reason) =>
      Cip49VerifyOutcome::InvalidSignature(reason.reason_code())
    MalformedInputError(detail) =>
      Cip49VerifyOutcome::MalformedInputError(
        detail.code(),
        detail.reason_code(),
      )
  }
}

///|
/// Typed error for BIP-340 Schnorr signing (`CAG-17/22/24`, PR #8 `8.2/8-2/8-3`).
/// - `UnsupportedTarget`: signing attempted on managed target (`wasm`, `wasm-gc`, `js`).
/// - `ZeroNonce`: explicit BIP-340 exceptional-exit policy (`k' = int(rand) mod n == 0`,
///   probability `~2^-256`), detected in constant time via `@core.ct_is_zero_u256`.
/// - `SelfVerifyFailed`: candidate signature failed public transcript verification before release.
#derive(Eq, Debug)
pub(all) enum SchnorrSignError {
  UnsupportedTarget
  InvalidInputEncoding
  InvalidSecretKey
  ZeroNonce
  SelfVerifyFailed
}

///|
pub fn SchnorrSignError::to_protocol_error(
  self : SchnorrSignError,
) -> @crypto_types.ProtocolErrorCode {
  match self {
    UnsupportedTarget => @crypto_types.ProtocolErrorCode::ForbiddenCapability
    InvalidInputEncoding | InvalidSecretKey =>
      @crypto_types.ProtocolErrorCode::InvalidEncoding
    ZeroNonce | SelfVerifyFailed =>
      @crypto_types.ProtocolErrorCode::InvalidProof
  }
}

///|
fn bip340_tagged_hash(tag_hash : Bytes, parts : Array[Bytes]) -> Bytes {
  let hasher = @codec.Sha256Hasher::new()
  hasher.update(tag_hash)
  hasher.update(tag_hash)
  for part in parts {
    hasher.update(part)
  }
  hasher.finalize_bytes()
}

///|
fn schnorr_wipe_bytes(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
fn schnorr_wipe_u32s(buf : FixedArray[UInt]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = 0U
  }
}

///|
fn schnorr_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn schnorr_load_be32(src : FixedArray[Byte], off : Int) -> UInt {
  (src[off].to_uint() << 24) |
  (src[off + 1].to_uint() << 16) |
  (src[off + 2].to_uint() << 8) |
  src[off + 3].to_uint()
}

///|
fn schnorr_store_be32(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = ((v >> 24) & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 3] = (v & 0xFFU).to_byte()
}

///|
fn schnorr_read_u64_be(src : FixedArray[Byte], off : Int) -> UInt64 {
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
fn schnorr_u256_from_be_fixed(src : FixedArray[Byte]) -> @core.U256 {
  @core.U256::from_limbs(
    schnorr_read_u64_be(src, 24),
    schnorr_read_u64_be(src, 16),
    schnorr_read_u64_be(src, 8),
    schnorr_read_u64_be(src, 0),
  )
}

///|
fn schnorr_sha256_compress_block(
  state : FixedArray[UInt],
  block : FixedArray[Byte],
  w : FixedArray[UInt],
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    w[i] = schnorr_load_be32(block, i * 4)
  }
  for i = 16; i < 64; i = i + 1 {
    let s0 = schnorr_rotr32(w[i - 15], 7) ^
      schnorr_rotr32(w[i - 15], 18) ^
      (w[i - 15] >> 3)
    let s1 = schnorr_rotr32(w[i - 2], 17) ^
      schnorr_rotr32(w[i - 2], 19) ^
      (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i = 0; i < 64; i = i + 1 {
    let s1 = schnorr_rotr32(e, 6) ^ schnorr_rotr32(e, 11) ^ schnorr_rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = h + s1 + ch + k_schnorr_sha256_k[i] + w[i]
    let s0 = schnorr_rotr32(a, 2) ^ schnorr_rotr32(a, 13) ^ schnorr_rotr32(a, 22)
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
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
/// Private wipeable SHA-256 computing `SHA256(tag || tag || t_secret_32 || p_32 || msg)`
/// directly into mutable `out_32` without ever placing `t_secret_32` or the resulting
/// nonce preimage `rand` into immutable heap `Bytes`. Wipes all internal SHA-256 state.
fn schnorr_tagged_nonce_hash_fixed(
  tag_hash_32 : Bytes,
  t_secret_32 : FixedArray[Byte],
  p_32 : Bytes,
  msg : Bytes,
  out_32 : FixedArray[Byte],
) -> Unit {
  let state : FixedArray[UInt] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
    0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U,
  ]
  let block = FixedArray::make(64, b'\x00')
  let w = FixedArray::make(64, 0U)
  let mut buf_len = 0
  let mut total_bytes : UInt64 = 0UL

  fn push_byte(byte_val : Byte) -> Unit {
    block[buf_len] = byte_val
    buf_len = buf_len + 1
    total_bytes = total_bytes + 1UL
    if buf_len == 64 {
      schnorr_sha256_compress_block(state, block, w)
      buf_len = 0
    }
  }

  for i = 0; i < 32; i = i + 1 {
    push_byte(tag_hash_32[i])
  }
  for i = 0; i < 32; i = i + 1 {
    push_byte(tag_hash_32[i])
  }
  for i = 0; i < 32; i = i + 1 {
    push_byte(t_secret_32[i])
  }
  for i = 0; i < 32; i = i + 1 {
    push_byte(p_32[i])
  }
  for i = 0; i < msg.length(); i = i + 1 {
    push_byte(msg[i])
  }

  let total_bits = total_bytes << 3
  block[buf_len] = b'\x80'
  buf_len = buf_len + 1
  if buf_len > 56 {
    while buf_len < 64 {
      block[buf_len] = b'\x00'
      buf_len = buf_len + 1
    }
    schnorr_sha256_compress_block(state, block, w)
    buf_len = 0
  }
  while buf_len < 56 {
    block[buf_len] = b'\x00'
    buf_len = buf_len + 1
  }
  block[56] = ((total_bits >> 56) & 0xFFUL).to_byte()
  block[57] = ((total_bits >> 48) & 0xFFUL).to_byte()
  block[58] = ((total_bits >> 40) & 0xFFUL).to_byte()
  block[59] = ((total_bits >> 32) & 0xFFUL).to_byte()
  block[60] = ((total_bits >> 24) & 0xFFUL).to_byte()
  block[61] = ((total_bits >> 16) & 0xFFUL).to_byte()
  block[62] = ((total_bits >> 8) & 0xFFUL).to_byte()
  block[63] = (total_bits & 0xFFUL).to_byte()
  schnorr_sha256_compress_block(state, block, w)

  for i = 0; i < 8; i = i + 1 {
    schnorr_store_be32(out_32, i * 4, state[i])
  }
  schnorr_wipe_u32s(state)
  schnorr_wipe_u32s(w)
  schnorr_wipe_bytes(block)
}

///|
/// Constant-time big-endian subtraction `out_32 = n - d_32` for `1 <= d < n`.
/// Uses branchless unsigned borrow propagation with ZERO secret-dependent branches.
fn schnorr_sub_n_be_ct(d_32 : Bytes, out_32 : FixedArray[Byte]) -> Unit {
  let n_bytes = @field.secp256k1_n().to_be_bytes()
  let mut borrow : UInt = 0U
  for k = 0; k < 32; k = k + 1 {
    let idx = 31 - k
    let diff = n_bytes[idx].to_uint() - d_32[idx].to_uint() - borrow
    out_32[idx] = (diff & 0xFFU).to_byte()
    borrow = (diff >> 31) & 1U
  }
}

///|
/// Constant-time BIP-340 nonce reduction `k' = int(rand) mod n` and zero-nonce predicate.
/// Because `0 <= rand < 2^256 < 2*n` for `secp256k1`, a single branchless conditional
/// subtraction yields exact canonical `rand mod n`.
fn schnorr_reduce_nonce_ct(rand_u256 : @core.U256) -> (@core.U256, @core.Choice) {
  let n_u256 = @field.secp256k1_n()
  let ge_n = @core.ct_ge_u256(rand_u256, n_u256)
  let sub_n = rand_u256.sbb(n_u256, 0UL).value
  let k0_u256 = @core.ct_select_u256(ge_n, sub_n, rand_u256)
  (k0_u256, @core.ct_is_zero_u256(k0_u256))
}

///|
/// Constant-time scalar negation `-s mod n` inside `SecretScalarSecp256k1` using
/// multiplication by public constant `n - 1`.
fn schnorr_secret_neg_ct(
  s : @field.SecretScalarSecp256k1,
) -> @field.SecretScalarSecp256k1 {
  let minus_one = @field.FnSecp256k1::one().neg().to_nonzero().unwrap()
  s.ct_mul_mod_n(minus_one)
}

///|
/// Canonical typed Cardano CIP-49 / Plutus V3 `verifySchnorrSecp256k1Signature` & BIP-340
/// verifier. Runs identically across all 4 targets (`native`, `wasm`, `wasm-gc`, `js`).
/// - Rejects `pubkey_32.len != 32`, `sig_64.len != 64`, `pk >= p`, or off-curve `pk` as
///   `MalformedInputError` (Plutus builtin evaluation failure).
/// - Rejects `r >= p`, `s >= n`, `R = O`, odd `R.y`, or `R.x != r` as
///   `InvalidSignature(SchnorrRejectReason)` (catchable Plutus `false`).
/// - Always reduces the BIP-340 challenge hash `e` modulo `n`.
pub fn verify_schnorr_secp256k1(
  pubkey_32 : Bytes,
  msg : Bytes,
  sig_64 : Bytes,
) -> SchnorrVerifyOutcome {
  if pubkey_32.length() < 32 {
    return MalformedInputError(
      SchnorrMalformedDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedPubkey32,
      ),
    )
  }
  if pubkey_32.length() > 32 {
    return MalformedInputError(
      SchnorrMalformedDetail::new(
        @crypto_types.ProtocolErrorCode::TrailingBytes,
        MalformedPubkey32,
      ),
    )
  }
  if sig_64.length() < 64 {
    return MalformedInputError(
      SchnorrMalformedDetail::new(
        @crypto_types.ProtocolErrorCode::InvalidEncoding,
        MalformedSig64,
      ),
    )
  }
  if sig_64.length() > 64 {
    return MalformedInputError(
      SchnorrMalformedDetail::new(
        @crypto_types.ProtocolErrorCode::TrailingBytes,
        MalformedSig64,
      ),
    )
  }
  let p = match @curve.AffinePointSecp256k1::from_xonly_bytes(pubkey_32) {
    Ok(pt) => pt
    Err(code) =>
      return MalformedInputError(
        SchnorrMalformedDetail::new(code, MalformedPubkey32),
      )
  }
  let r_bytes = slice_bytes_ecdsa(sig_64, 0, 32)
  let s_bytes = slice_bytes_ecdsa(sig_64, 32, 32)
  let r_fp = match @field.FpSecp256k1::from_be_bytes(r_bytes) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeR)
  }
  let s_fn = match @field.FnSecp256k1::from_be_bytes(s_bytes) {
    Ok(v) => v
    Err(_) => return InvalidSignature(OutOfRangeS)
  }
  let e_bytes = bip340_tagged_hash(
    k_bip340_tag_challenge,
    [r_bytes, pubkey_32, msg],
  )
  let e_digest = match @crypto_types.Digest32::from_bytes(e_bytes) {
    Some(d) => d
    None =>
      return MalformedInputError(
        SchnorrMalformedDetail::new(
          @crypto_types.ProtocolErrorCode::InvalidProof,
          ChallengeDigestLength,
        ),
      )
  }
  let e_fn = @field.bits2int_mod_n_secp256k1(e_digest)
  match @curve.verify_schnorr_r_secp256k1(s_fn, e_fn.neg(), p, r_fp) {
    Matches => Valid
    InfinityResult => InvalidSignature(InfinityResult)
    Mismatch => InvalidSignature(VerifyEquationFailed)
  }
}

///|
/// Wire-compatible Cardano CIP-49 / Plutus V3 `verifySchnorrSecp256k1Signature` & BIP-340
/// verification, delegating directly to `verify_schnorr_secp256k1`.
pub fn verify_schnorr_secp256k1_bip340(
  pubkey_32 : Bytes,
  msg : Bytes,
  sig_64 : Bytes,
) -> Cip49VerifyOutcome {
  verify_schnorr_secp256k1(pubkey_32, msg, sig_64).to_wire_outcome()
}

///|
/// Alias for `verify_schnorr_secp256k1_bip340` matching `verify_secp256k1_cip49`.
pub fn verify_secp256k1_schnorr_cip49(
  pubkey_32 : Bytes,
  msg : Bytes,
  sig_64 : Bytes,
) -> Cip49VerifyOutcome {
  verify_schnorr_secp256k1_bip340(pubkey_32, msg, sig_64)
}

///|
/// NON-CUSTODY RAW API (`V032-H-015`): Native-only derivation of the 32-byte BIP-340
/// x-only public key from a raw 32-byte secret key (`1 <= d < n`).
/// Excluded from guarded custody capability metadata and dispatch; production custody
/// workflows MUST import keys into `GuardedSecretVault` via `EcdsaCustodySigner` /
/// `DurableSigner` and read authenticated `stored_public_key`.
/// Managed targets (`wasm`, `wasm-gc`, `js`) fail closed with `Err(ForbiddenCapability)`.
pub fn bip340_xonly_pubkey_from_seckey(
  seckey_32 : Bytes,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  if !compile_time_signing_allowed() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let d0_secret = match @field.SecretScalarSecp256k1::from_be_bytes(seckey_32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let p_opt = @curve.scalar_mul_base_ct_secp256k1(d0_secret).to_affine_ct()
  if !p_opt.is_some() {
    return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  Ok(p_opt.unwrap_or(@curve.generator_secp256k1()).to_xonly_bytes())
}

///|
/// NON-CUSTODY RAW API (`V032-H-015`): Native-only constant-time deterministic BIP-340
/// Schnorr signing from raw caller-supplied secret bytes with explicit 32-byte
/// `aux_rand_32`, returning typed `SchnorrSignError`.
///
/// Explicitly excluded from guarded custody capability metadata (`guarded_schnorr_custody_capabilities`)
/// and custody dispatch (`validate_guarded_schnorr_surface`). Production custody-confined
/// workflows MUST use `EcdsaCustodySigner::sign_schnorr_bip340` or
/// `DurableSigner::sign_schnorr_bip340`.
///
/// Hardening invariants (`CAG-17`, `CAG-22`, `CAG-24`, `CAG-25`):
/// - Refuses execution on managed targets (`wasm`, `wasm-gc`, `js`) with `Err(UnsupportedTarget)`.
/// - Secret scalar `d` and ephemeral nonce `k` stay inside `SecretScalarSecp256k1` /
///   `SecretResidueSecp256k1` with branchless `ct_select` on `is_odd_choice()` (ZERO
///   `.to_bool()` parity branches) and `ct_inv` / `ct_mul_secret` / `ct_sign_s`.
/// - All local secret byte buffers (`d_neg_buf`, `d_buf`, `t_buf`, `rand_buf`) are
///   explicitly wiped on BOTH success and error return paths.
/// - Enforces an explicit constant-time `ZeroNonce` policy exit if `int(rand) mod n == 0`.
/// - Declassifies ONLY the final public candidate signature `(r, s)` and self-verifies it
///   against `P` before release (failing closed with `Err(SelfVerifyFailed)` on any fault).
pub fn sign_schnorr_secp256k1_typed(
  seckey_32 : Bytes,
  msg : Bytes,
  aux_rand_32 : Bytes,
) -> Result[Bytes, SchnorrSignError] {
  if !compile_time_signing_allowed() {
    return Err(UnsupportedTarget)
  }
  if aux_rand_32.length() != 32 || seckey_32.length() != 32 {
    return Err(InvalidInputEncoding)
  }
  let d0_secret = match @field.SecretScalarSecp256k1::from_be_bytes(seckey_32) {
    Ok(v) => v
    Err(_) => return Err(InvalidSecretKey)
  }

  let d_neg_buf = FixedArray::make(32, b'\x00')
  let d_buf = FixedArray::make(32, b'\x00')
  let t_buf = FixedArray::make(32, b'\x00')
  let rand_buf = FixedArray::make(32, b'\x00')

  fn wipe_all() -> Unit {
    schnorr_wipe_bytes(d_neg_buf)
    schnorr_wipe_bytes(d_buf)
    schnorr_wipe_bytes(t_buf)
    schnorr_wipe_bytes(rand_buf)
  }

  let p_opt = @curve.scalar_mul_base_ct_secp256k1(d0_secret).to_affine_ct()
  if !p_opt.is_some() {
    wipe_all()
    return Err(SelfVerifyFailed)
  }
  let p_pt = p_opt.unwrap_or(@curve.generator_secp256k1())
  let p_y_odd = p_pt.y().is_odd_choice()

  // Branchless parity adjustment inside SecretScalarSecp256k1 (ZERO `.to_bool()`).
  let d_secret = @field.SecretScalarSecp256k1::ct_select(
    p_y_odd,
    schnorr_secret_neg_ct(d0_secret),
    d0_secret,
  )

  // Branchless byte-level parity adjustment and XOR mask `t = bytes(d) XOR H_aux(a)`.
  schnorr_sub_n_be_ct(seckey_32, d_neg_buf)
  let aux_hash = bip340_tagged_hash(k_bip340_tag_aux, [aux_rand_32])
  for i = 0; i < 32; i = i + 1 {
    d_buf[i] = @core.ct_select_byte(p_y_odd, d_neg_buf[i], seckey_32[i])
    t_buf[i] = (d_buf[i].to_int() ^ aux_hash[i].to_int()).to_byte()
  }
  schnorr_wipe_bytes(d_neg_buf)
  schnorr_wipe_bytes(d_buf)

  let p_bytes = p_pt.to_xonly_bytes()
  schnorr_tagged_nonce_hash_fixed(
    k_bip340_tag_nonce,
    t_buf,
    p_bytes,
    msg,
    rand_buf,
  )
  schnorr_wipe_bytes(t_buf)

  let rand_u256 = schnorr_u256_from_be_fixed(rand_buf)
  schnorr_wipe_bytes(rand_buf)

  // Explicit BIP-340 constant-time ZeroNonce policy check (`k' = int(rand) mod n == 0`).
  let (k0_u256, is_zero_nonce) = schnorr_reduce_nonce_ct(rand_u256)
  if is_zero_nonce.to_bool() {
    wipe_all()
    return Err(ZeroNonce)
  }
  let k0_nz = match @field.NonZeroScalarSecp256k1::from_u256_checked(k0_u256) {
    Ok(v) => v
    Err(_) => {
      wipe_all()
      return Err(ZeroNonce)
    }
  }
  let k0_secret = @field.SecretScalarSecp256k1::from_nonzero(k0_nz)

  let r_opt = @curve.scalar_mul_base_ct_secp256k1(k0_secret).to_affine_ct()
  if !r_opt.is_some() {
    wipe_all()
    return Err(SelfVerifyFailed)
  }
  let r_pt = r_opt.unwrap_or(@curve.generator_secp256k1())
  let r_y_odd = r_pt.y().is_odd_choice()

  // Branchless nonce parity adjustment inside SecretScalarSecp256k1 (ZERO `.to_bool()`).
  let k_secret = @field.SecretScalarSecp256k1::ct_select(
    r_y_odd,
    schnorr_secret_neg_ct(k0_secret),
    k0_secret,
  )

  let r_bytes = r_pt.to_xonly_bytes()
  let e_bytes = bip340_tagged_hash(
    k_bip340_tag_challenge,
    [r_bytes, p_bytes, msg],
  )
  let e_digest = match @crypto_types.Digest32::from_bytes(e_bytes) {
    Some(d) => d
    None => {
      wipe_all()
      return Err(SelfVerifyFailed)
    }
  }
  let e_fn = @field.bits2int_mod_n_secp256k1(e_digest)

  // Compute `s = (k + e * d) mod n` strictly inside `SecretScalarSecp256k1` /
  // `SecretResidueSecp256k1` (`ct_inv`, `ct_mul_secret`, `ct_mul_mod_n`, `ct_add_mod_n`
  // inside `ct_sign_s`), declassifying ONLY the final public scalar `s`.
  // Algebra: for public `e != 0`, `k_inv = k^{-1}`, `d_div_k = d * k^{-1}`,
  // `ct_sign_s(k_inv, e, d_div_k, 1) = (k_inv)^{-1} * (1 + e * d * k^{-1}) = k + e * d mod n`.
  let s_fn = match e_fn.to_nonzero() {
    Some(e_nz) => {
      let k_inv = k_secret.ct_inv()
      let d_div_k = d_secret.ct_mul_secret(k_inv)
      match
        @field.SecretScalarSecp256k1::ct_sign_s(
          k_inv,
          e_nz,
          d_div_k,
          @field.FnSecp256k1::one(),
        ) {
        Some(s_nz) => s_nz.to_fn()
        None => @field.FnSecp256k1::zero()
      }
    }
    None => {
      let one_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(
        @core.U256::from_u64(1UL),
      ).unwrap()
      let one_secret = @field.SecretScalarSecp256k1::from_nonzero(one_nz)
      match
        @field.SecretScalarSecp256k1::ct_sign_s(
          one_secret,
          one_nz,
          k_secret,
          @field.FnSecp256k1::zero(),
        ) {
        Some(s_nz) => s_nz.to_fn()
        None => @field.FnSecp256k1::zero()
      }
    }
  }
  let s_bytes = s_fn.to_be_bytes()

  let sig_arr = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    sig_arr[i] = r_bytes[i]
    sig_arr[32 + i] = s_bytes[i]
  }
  let sig = Bytes::from_array(sig_arr)
  wipe_all()

  // Public candidate transcript self-verification fault gate before release.
  match verify_schnorr_secp256k1(p_bytes, msg, sig) {
    Valid => Ok(sig)
    InvalidSignature(_) | MalformedInputError(_) => Err(SelfVerifyFailed)
  }
}

///|
/// NON-CUSTODY RAW API (`V032-H-015`): Native-only deterministic BIP-340 Schnorr signing
/// from raw caller-supplied secret bytes returning `ProtocolErrorCode`
/// (`Err(ForbiddenCapability)` on managed targets `wasm`, `wasm-gc`, `js`).
/// Explicitly excluded from guarded custody capability metadata and dispatch; production
/// custody-confined workflows MUST use `EcdsaCustodySigner::sign_schnorr_bip340` or
/// `DurableSigner::sign_schnorr_bip340`.
pub fn sign_schnorr_secp256k1_bip340_with_aux(
  seckey_32 : Bytes,
  msg : Bytes,
  aux_rand_32 : Bytes,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  match sign_schnorr_secp256k1_typed(seckey_32, msg, aux_rand_32) {
    Ok(sig) => Ok(sig)
    Err(err) => Err(err.to_protocol_error())
  }
}

///|
/// Canonical custody profile identifier for guarded BIP-340 Schnorr signing (`V032-H-015`).
pub const SCHNORR_BIP340_CUSTODY_PROFILE_ID : String = "Secp256k1SchnorrBip340Custody"

///|
/// Explicit auxiliary randomness policy for guarded BIP-340 Schnorr custody signing (`V032-H-015`).
/// - `DeterministicZero`: standard BIP-340 deterministic signing with 32 zero aux bytes.
/// - `ExplicitAux32`: caller-approved 32-byte auxiliary randomness (any non-32 length fails closed).
#derive(Eq, Debug)
pub(all) enum SchnorrAuxRandPolicy {
  DeterministicZero
  ExplicitAux32(Bytes)
}

///|
/// Security surface classification for BIP-340 Schnorr signing entry points (`V032-H-015`).
#derive(Eq, Debug)
pub(all) enum SchnorrSigningSurfaceClass {
  GuardedCustody
  RawNonCustody
}

///|
/// Honest capability descriptor for BIP-340 Schnorr signing surfaces (`V032-H-015`).
/// Standalone raw exports are explicitly tagged `RawNonCustody` (`production_custody_allowed = false`)
/// and excluded from `guarded_schnorr_custody_capabilities()` and `validate_guarded_schnorr_surface()`.
#derive(Eq, Debug)
pub(all) struct SchnorrSigningCapability {
  surface_id : String
  surface_class : SchnorrSigningSurfaceClass
  guarded_vault_required : Bool
  durable_reservation_required : Bool
  stored_pubkey_self_verify_required : Bool
  production_custody_allowed : Bool
}

///|
/// Authenticated output returned by guarded BIP-340 Schnorr custody signing (`V032-H-015`).
#derive(Eq, Debug)
pub(all) struct SchnorrSignedOutput {
  profile_id : String
  pubkey_xonly_32 : Bytes
  sig_64 : Bytes
  r_bytes : Bytes
  s_bytes : Bytes
  reservation_key : String
}

///|
/// Complete inventory of BIP-340 Schnorr signing surfaces, explicitly separating the
/// qualified guarded custody entry point from non-custody raw helpers (`V032-H-015`).
pub fn schnorr_signing_capabilities() -> Array[SchnorrSigningCapability] {
  [
    {
      surface_id: SCHNORR_BIP340_CUSTODY_PROFILE_ID,
      surface_class: GuardedCustody,
      guarded_vault_required: true,
      durable_reservation_required: true,
      stored_pubkey_self_verify_required: true,
      production_custody_allowed: true,
    },
    {
      surface_id: "raw:sign_schnorr_secp256k1_typed",
      surface_class: RawNonCustody,
      guarded_vault_required: false,
      durable_reservation_required: false,
      stored_pubkey_self_verify_required: false,
      production_custody_allowed: false,
    },
    {
      surface_id: "raw:sign_schnorr_secp256k1_bip340_with_aux",
      surface_class: RawNonCustody,
      guarded_vault_required: false,
      durable_reservation_required: false,
      stored_pubkey_self_verify_required: false,
      production_custody_allowed: false,
    },
  ]
}

///|
/// Return ONLY qualified guarded BIP-340 Schnorr custody surfaces (`V032-H-015`).
/// Raw non-custody helpers are excluded.
pub fn guarded_schnorr_custody_capabilities() -> Array[SchnorrSigningCapability] {
  let out : Array[SchnorrSigningCapability] = []
  for cap in schnorr_signing_capabilities() {
    if cap.surface_class == GuardedCustody && cap.production_custody_allowed {
      out.push(cap)
    }
  }
  out
}

///|
/// Validate that `surface_id` names an approved guarded Schnorr custody surface (`V032-H-015`).
/// Rejects raw non-custody helpers and unknown identifiers fail-closed with `Err(ForbiddenCapability)`.
pub fn validate_guarded_schnorr_surface(
  surface_id : String,
) -> Result[SchnorrSigningCapability, @crypto_types.ProtocolErrorCode] {
  for cap in guarded_schnorr_custody_capabilities() {
    if cap.surface_id == surface_id {
      return Ok(cap)
    }
  }
  Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
}

///|
fn schnorr_resolve_aux_rand_policy(
  policy : SchnorrAuxRandPolicy,
) -> Result[Bytes, @crypto_types.ProtocolErrorCode] {
  match policy {
    DeterministicZero => Ok(Bytes::make(32, b'\x00'))
    ExplicitAux32(aux) =>
      if aux.length() == 32 {
        Ok(aux)
      } else {
        Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
  }
}

///|
fn schnorr_store_u64_be_fixed(
  dst : FixedArray[Byte],
  off : Int,
  v : UInt64,
) -> Unit {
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
fn schnorr_u64_le4_to_be_fixed(
  limbs : FixedArray[UInt64],
  out_32 : FixedArray[Byte],
) -> Unit {
  schnorr_store_u64_be_fixed(out_32, 0, limbs[3])
  schnorr_store_u64_be_fixed(out_32, 8, limbs[2])
  schnorr_store_u64_be_fixed(out_32, 16, limbs[1])
  schnorr_store_u64_be_fixed(out_32, 24, limbs[0])
}

///|
fn schnorr_sub_n_be_fixed_ct(
  d_32 : FixedArray[Byte],
  out_32 : FixedArray[Byte],
) -> Unit {
  let n_bytes = @field.secp256k1_n().to_be_bytes()
  let mut borrow : UInt = 0U
  for k = 0; k < 32; k = k + 1 {
    let idx = 31 - k
    let diff = n_bytes[idx].to_uint() - d_32[idx].to_uint() - borrow
    out_32[idx] = (diff & 0xFFU).to_byte()
    borrow = (diff >> 31) & 1U
  }
}

///|
/// Guarded BIP-340 Schnorr signing core routed through `GuardedSecretVault` (`V032-H-015`).
/// - Reads the long-term `secp256k1` secret key `d` from the mlocked `vault_handle` slot.
/// - Stores the derived BIP-340 nonce `k'` in a dedicated mlocked `GuardedSecretVault` nonce
///   slot wrapped in a single-use `GuardedVaultNonceLease` bound to `reservation_key`.
/// - Performs constant-time parity selection and scalar math (`ct_select`, `ct_inv`,
///   `ct_mul_secret`, `ct_sign_s`) WITHOUT invoking standalone raw `sign_schnorr_secp256k1_*`.
/// - Unconditionally wipes every transient limb/byte array via `vault.wipe_u64_array` /
///   `schnorr_wipe_bytes` and releases the guarded nonce slot on EVERY exit path,
///   propagating any wipe/free failure fail-closed.
/// Returns `(sig_64, r_bytes, s_bytes, wipe_failed)`.
fn schnorr_compute_guarded_attempt(
  vault : GuardedSecretVault,
  vault_handle : VaultSlotHandle,
  reservation_key : String,
  stored_q : @curve.AffinePointSecp256k1,
  msg : Bytes,
  aux_rand_32 : Bytes,
) -> (Result[(Bytes, Bytes, Bytes), @crypto_types.ProtocolErrorCode], Bool) {
  let d_limbs = FixedArray::make(4, 0UL)
  let k_limbs = FixedArray::make(4, 0UL)
  let d_be_buf = FixedArray::make(32, b'\x00')
  let d_neg_buf = FixedArray::make(32, b'\x00')
  let d_even_buf = FixedArray::make(32, b'\x00')
  let t_buf = FixedArray::make(32, b'\x00')
  let rand_buf = FixedArray::make(32, b'\x00')

  fn wipe_local_scratch() -> Unit {
    (vault.wipe_u64_array)(d_limbs)
    (vault.wipe_u64_array)(k_limbs)
    schnorr_wipe_bytes(d_be_buf)
    schnorr_wipe_bytes(d_neg_buf)
    schnorr_wipe_bytes(d_even_buf)
    schnorr_wipe_bytes(t_buf)
    schnorr_wipe_bytes(rand_buf)
  }

  match (vault.read_u64_le4)(vault_handle, d_limbs) {
    Ok(_) => ()
    Err(e) => {
      wipe_local_scratch()
      return (Err(e), false)
    }
  }
  let d_u = @core.U256::from_limbs(
    d_limbs[0],
    d_limbs[1],
    d_limbs[2],
    d_limbs[3],
  )
  let d0_nz = match @field.NonZeroScalarSecp256k1::from_u256_checked(d_u) {
    Ok(v) => v
    Err(e) => {
      wipe_local_scratch()
      return (Err(e), false)
    }
  }
  let d0_secret = @field.SecretScalarSecp256k1::from_nonzero(d0_nz)
  let p_opt = @curve.scalar_mul_base_ct_secp256k1(d0_secret).to_affine_ct()
  if !p_opt.is_some() {
    wipe_local_scratch()
    return (Err(@crypto_types.ProtocolErrorCode::InvalidProof), false)
  }
  let p_derived = p_opt.unwrap_or(@curve.generator_secp256k1())
  let p_y_odd = p_derived.y().is_odd_choice()
  let d_secret = @field.SecretScalarSecp256k1::ct_select(
    p_y_odd,
    schnorr_secret_neg_ct(d0_secret),
    d0_secret,
  )

  schnorr_u64_le4_to_be_fixed(d_limbs, d_be_buf)
  schnorr_sub_n_be_fixed_ct(d_be_buf, d_neg_buf)
  let aux_hash = bip340_tagged_hash(k_bip340_tag_aux, [aux_rand_32])
  for i = 0; i < 32; i = i + 1 {
    d_even_buf[i] = @core.ct_select_byte(p_y_odd, d_neg_buf[i], d_be_buf[i])
    t_buf[i] = (d_even_buf[i].to_int() ^ aux_hash[i].to_int()).to_byte()
  }
  schnorr_wipe_bytes(d_be_buf)
  schnorr_wipe_bytes(d_neg_buf)
  schnorr_wipe_bytes(d_even_buf)

  // Bind nonce derivation to the authenticated stored public key P (`stored_q`).
  let p_bytes = stored_q.to_xonly_bytes()
  schnorr_tagged_nonce_hash_fixed(
    k_bip340_tag_nonce,
    t_buf,
    p_bytes,
    msg,
    rand_buf,
  )
  schnorr_wipe_bytes(t_buf)

  let rand_u256 = schnorr_u256_from_be_fixed(rand_buf)
  schnorr_wipe_bytes(rand_buf)
  let (k0_u256, is_zero_nonce) = schnorr_reduce_nonce_ct(rand_u256)
  if is_zero_nonce.to_bool() {
    wipe_local_scratch()
    return (Err(@crypto_types.ProtocolErrorCode::InvalidProof), false)
  }

  // Park derived nonce k' inside a dedicated mlocked GuardedSecretVault slot
  // wrapped in a reservation-bound single-use GuardedVaultNonceLease.
  let k_vh = match vault.alloc_secp256k1(k0_u256.to_be_bytes()) {
    Ok(h) => h
    Err(e) => {
      wipe_local_scratch()
      return (Err(e), false)
    }
  }
  let k_vault_lease = GuardedVaultNonceLease::issue(
    vault,
    Secp256k1Slot(k_vh),
    reservation_key,
  )

  let sign_res : Result[(Bytes, Bytes, Bytes), @crypto_types.ProtocolErrorCode] = match
    k_vault_lease.read_once_into(reservation_key, k_limbs) {
    Err(NonceAlreadyConsumed) =>
      Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    Err(ZeroSignatureComponent) =>
      Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    Err(DerivationFailed(e)) => Err(e)
    Ok(_) => {
      let k_u = @core.U256::from_limbs(
        k_limbs[0],
        k_limbs[1],
        k_limbs[2],
        k_limbs[3],
      )
      match @field.NonZeroScalarSecp256k1::from_u256_checked(k_u) {
        Err(e) => Err(e)
        Ok(k0_nz) => {
          let k_lease = NonceLeaseSecp256k1::issue(
            @field.SecretScalarSecp256k1::from_nonzero(k0_nz),
          )
          match k_lease.consume_once() {
            Err(_) => Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
            Ok(k0_secret) => {
              let r_opt = @curve.scalar_mul_base_ct_secp256k1(k0_secret).to_affine_ct()
              if !r_opt.is_some() {
                Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              } else {
                let r_pt = r_opt.unwrap_or(@curve.generator_secp256k1())
                let r_y_odd = r_pt.y().is_odd_choice()
                let k_secret = @field.SecretScalarSecp256k1::ct_select(
                  r_y_odd,
                  schnorr_secret_neg_ct(k0_secret),
                  k0_secret,
                )
                let r_bytes = r_pt.to_xonly_bytes()
                let e_bytes = bip340_tagged_hash(
                  k_bip340_tag_challenge,
                  [r_bytes, p_bytes, msg],
                )
                match @crypto_types.Digest32::from_bytes(e_bytes) {
                  None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
                  Some(e_digest) => {
                    let e_fn = @field.bits2int_mod_n_secp256k1(e_digest)
                    let s_fn = match e_fn.to_nonzero() {
                      Some(e_nz) => {
                        let k_inv = k_secret.ct_inv()
                        let d_div_k = d_secret.ct_mul_secret(k_inv)
                        match
                          @field.SecretScalarSecp256k1::ct_sign_s(
                            k_inv,
                            e_nz,
                            d_div_k,
                            @field.FnSecp256k1::one(),
                          ) {
                          Some(s_nz) => s_nz.to_fn()
                          None => @field.FnSecp256k1::zero()
                        }
                      }
                      None => {
                        let one_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(
                          @core.U256::from_u64(1UL),
                        ).unwrap()
                        let one_secret = @field.SecretScalarSecp256k1::from_nonzero(
                          one_nz,
                        )
                        match
                          @field.SecretScalarSecp256k1::ct_sign_s(
                            one_secret,
                            one_nz,
                            k_secret,
                            @field.FnSecp256k1::zero(),
                          ) {
                          Some(s_nz) => s_nz.to_fn()
                          None => @field.FnSecp256k1::zero()
                        }
                      }
                    }
                    let s_bytes = s_fn.to_be_bytes()
                    let sig_arr = FixedArray::make(64, b'\x00')
                    for i = 0; i < 32; i = i + 1 {
                      sig_arr[i] = r_bytes[i]
                      sig_arr[32 + i] = s_bytes[i]
                    }
                    Ok((Bytes::from_array(sig_arr), r_bytes, s_bytes))
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  wipe_local_scratch()
  match k_vault_lease.release() {
    Ok(_) => (sign_res, false)
    Err(wipe_err) => (Err(wipe_err), true)
  }
}
