///|
/// Pure portable FIPS 180-4 SHA-256, canonical length-prefixed framing,
/// domain-separated transcript hashing, transport signing payload encoders,
/// and hash-chained binary POSIX WAL record codec across all 4 targets
/// (`native`, `wasm`, `wasm-gc`, `js`).

///|
let sha256_k : FixedArray[UInt32] = [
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
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
/// Pure portable FIPS 180-4 SHA-256 over arbitrary bytes.
pub fn sha256_bytes(data : Array[Byte]) -> @ct.Digest32 {
  let msg_len = data.length()
  let bit_len = msg_len.to_uint64() * 8UL
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let buf = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 : UInt32 = 0x6a09e667U
  let mut h1 : UInt32 = 0xbb67ae85U
  let mut h2 : UInt32 = 0x3c6ef372U
  let mut h3 : UInt32 = 0xa54ff53aU
  let mut h4 : UInt32 = 0x510e527fU
  let mut h5 : UInt32 = 0x9b05688cU
  let mut h6 : UInt32 = 0x1f83d9abU
  let mut h7 : UInt32 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  let mut offset = 0
  while offset < total_len {
    for i = 0; i < 16; i = i + 1 {
      let idx = offset + i * 4
      w[i] = (buf[idx].to_uint() << 24) |
        (buf[idx + 1].to_uint() << 16) |
        (buf[idx + 2].to_uint() << 8) |
        buf[idx + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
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
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + sha256_k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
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
    offset = offset + 64
  }

  let out = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt32] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  @ct.Digest32::from_fixed(out).unwrap()
}

///|
/// Deterministic UTF-8 byte encoding of a MoonBit string.
pub fn utf8_bytes(s : String) -> Array[Byte] {
  let out : Array[Byte] = []
  for ch in s {
    let cp = ch.to_int()
    if cp <= 0x7F {
      out.push(cp.to_byte())
    } else if cp <= 0x7FF {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp <= 0xFFFF {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  out
}

///|
pub fn sha256_utf8(text : String) -> @ct.Digest32 {
  sha256_bytes(utf8_bytes(text))
}

///|
fn push_u32_be(buf : Array[Byte], v : Int32) -> Unit {
  let u = v.reinterpret_as_uint()
  buf.push(((u >> 24) & 0xFFU).to_byte())
  buf.push(((u >> 16) & 0xFFU).to_byte())
  buf.push(((u >> 8) & 0xFFU).to_byte())
  buf.push((u & 0xFFU).to_byte())
}

///|
fn read_u32_be(src : Bytes, off : Int32) -> Int32 {
  let u = (src[off].to_uint() << 24) |
    (src[off + 1].to_uint() << 16) |
    (src[off + 2].to_uint() << 8) |
    src[off + 3].to_uint()
  u.reinterpret_as_int()
}

///|
fn push_i64_be(buf : Array[Byte], v : Int64) -> Unit {
  let u = v.reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf.push(((u >> shift) & 0xFFUL).to_byte())
  }
}

///|
fn read_i64_be(src : Bytes, off : Int32) -> Int64 {
  let mut u = 0UL
  for i = 0; i < 8; i = i + 1 {
    u = (u << 8) | src[off + i].to_uint64()
  }
  u.reinterpret_as_int64()
}

///|
fn read_digest32(src : Bytes, off : Int32) -> @ct.Digest32 raise SessionError {
  if off < 0 || off + 32 > src.length() {
    raise CorruptedJournal("truncated Digest32 in durable journal file")
  }
  match @ct.Digest32::from_bytes(slice_bytes(src, off, 32)) {
    Some(d) => d
    None => raise CorruptedJournal("invalid Digest32 in durable journal file")
  }
}

///|
fn push_str(buf : Array[Byte], s : String) -> Unit {
  let raw = utf8_bytes(s)
  push_u32_be(buf, raw.length())
  for b in raw {
    buf.push(b)
  }
}

///|
fn push_bytes_lp(buf : Array[Byte], src : Bytes) -> Unit {
  push_u32_be(buf, src.length())
  for i = 0; i < src.length(); i = i + 1 {
    buf.push(src[i])
  }
}

///|
fn push_digest32(buf : Array[Byte], d : @ct.Digest32) -> Unit {
  let raw = d.to_bytes()
  for i = 0; i < raw.length(); i = i + 1 {
    buf.push(raw[i])
  }
}

///|
fn push_header(buf : Array[Byte], hdr : @ct.TranscriptHeader) -> Unit {
  push_str(buf, hdr.protocol_id)
  push_u32_be(buf, hdr.version)
  push_u32_be(buf, hdr.suite.wire_tag())
  push_str(buf, hdr.role)
  push_str(buf, hdr.message_type)
}

///|
fn push_route(buf : Array[Byte], route : MessageRoute) -> Unit {
  push_str(buf, route.sender)
  push_str(buf, route.sender_role.wire_name())
  push_str(buf, route.recipient)
  push_str(buf, route.recipient_role.wire_name())
}

///|
fn push_binding(buf : Array[Byte], binding : StepBinding) -> Unit {
  push_u32_be(buf, binding.suite.wire_tag())
  push_str(buf, binding.session_id)
  push_u32_be(buf, binding.attempt_id)
  push_u32_be(buf, binding.round)
  push_str(buf, binding.role.wire_name())
  push_route(buf, binding.route)
  push_digest32(buf, binding.transcript_digest)
  push_str(buf, binding.commitment)
}

///|
fn push_group_keys(buf : Array[Byte], gk : GroupKeyConfig) -> Unit {
  push_u32_be(buf, gk.threshold)
  push_bytes_lp(buf, gk.group_public_key)
  push_bytes_lp(buf, gk.coordinator_public_key)
  push_u32_be(buf, gk.participants.length())
  for p in gk.participants {
    push_str(buf, p.signer_id)
    push_u32_be(buf, p.participant_index)
    push_bytes_lp(buf, p.identity_public_key)
    push_bytes_lp(buf, p.verifying_share)
  }
}

///|
fn push_context(buf : Array[Byte], ctx : SigningContext) -> Unit {
  push_str(buf, ctx.profile_name)
  push_str(buf, ctx.protocol_id)
  push_u32_be(buf, ctx.protocol_version)
  push_u32_be(buf, ctx.suite.wire_tag())
  push_str(buf, ctx.session_id)
  push_u32_be(buf, ctx.attempt_id)
  push_str(buf, ctx.signer_id)
  push_str(buf, ctx.coordinator_id)
  push_str(buf, ctx.role.wire_name())
  push_digest32(buf, ctx.message_digest)
  push_u32_be(buf, ctx.roster.length())
  for participant in ctx.roster {
    push_str(buf, participant)
  }
  push_u32_be(buf, ctx.threshold)
  push_group_keys(buf, ctx.group_keys)
  push_digest32(buf, ctx.transcript_digest)
}

///|
fn push_nonce(buf : Array[Byte], nonce : @ct.NonceIdentity) -> Unit {
  push_str(buf, nonce.key_id)
  push_i64_be(buf, nonce.key_epoch)
  push_str(buf, nonce.nonce_hex)
}

///|
fn push_participant_commitment(
  buf : Array[Byte],
  pc : ParticipantCommitment,
) -> Unit {
  push_str(buf, pc.signer_id)
  push_u32_be(buf, pc.participant_index)
  push_str(buf, pc.commitment)
  push_bytes_lp(buf, pc.hiding_point)
  push_bytes_lp(buf, pc.binding_point)
}

///|
/// Strictly injective length-prefixed canonical key for `@ct.NonceIdentity`.
pub fn nonce_canonical_key(nonce : @ct.NonceIdentity) -> String {
  let sb = StringBuilder(capacity=64)
  sb.write_string(nonce.key_id.length().to_string())
  sb.write_char(':')
  sb.write_string(nonce.key_id)
  sb.write_char('|')
  sb.write_string(nonce.key_epoch.to_string())
  sb.write_char('|')
  sb.write_string(nonce.nonce_hex.length().to_string())
  sb.write_char(':')
  sb.write_string(nonce.nonce_hex)
  sb.to_string()
}

///|
/// Strictly injective canonical key for `(key_id, key_epoch)` policy lookup.
pub fn policy_canonical_key(key_id : String, key_epoch : Int64) -> String {
  let sb = StringBuilder(capacity=48)
  sb.write_string(key_id.length().to_string())
  sb.write_char(':')
  sb.write_string(key_id)
  sb.write_char('|')
  sb.write_string(key_epoch.to_string())
  sb.to_string()
}

///|
/// Strictly injective canonical key for `(session_id, attempt_id)` routing in `SessionHub`.
pub fn session_attempt_key(session_id : String, attempt_id : Int32) -> String {
  let sb = StringBuilder(capacity=48)
  sb.write_string(session_id.length().to_string())
  sb.write_char(':')
  sb.write_string(session_id)
  sb.write_char('|')
  sb.write_string(attempt_id.to_string())
  sb.to_string()
}

///|
/// Pure UTF-8 byte-order lexicographical comparison (identical to Unicode scalar
/// value order and independent of MoonBit's default shortlex `String::compare`).
pub fn lexical_compare_str(a : String, b : String) -> Int32 {
  let ba = utf8_bytes(a)
  let bb = utf8_bytes(b)
  let min_len = if ba.length() < bb.length() {
    ba.length()
  } else {
    bb.length()
  }
  for i = 0; i < min_len; i = i + 1 {
    let x = ba[i].to_int()
    let y = bb[i].to_int()
    if x < y {
      return -1
    }
    if x > y {
      return 1
    }
  }
  if ba.length() < bb.length() {
    -1
  } else if ba.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
pub fn sort_strings_lex(arr : Array[String]) -> Unit {
  arr.sort_by(lexical_compare_str)
}

///|
/// Canonical sorted and deduplicated roster copy.
pub fn canonicalize_roster(
  roster : Array[String],
) -> Array[String] raise SessionError {
  if roster.is_empty() {
    raise InvalidConfig("roster must be non-empty")
  }
  let sorted : Array[String] = []
  for participant in roster {
    if participant.length() == 0 {
      raise InvalidConfig("roster participant id must be non-empty")
    }
    sorted.push(participant)
  }
  sort_strings_lex(sorted)
  for i = 1; i < sorted.length(); i = i + 1 {
    if sorted[i] == sorted[i - 1] {
      raise InvalidConfig("duplicate roster member: " + sorted[i])
    }
  }
  sorted
}

///|
/// Computes the domain-separated Round 1 initial transcript digest (`SCR-037`).
pub fn compute_initial_transcript_digest(
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  coordinator_id : String,
  group_keys : GroupKeyConfig,
  message_digest : @ct.Digest32,
) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_header(buf, {
    protocol_id: profile.protocol_id,
    version: profile.protocol_version,
    suite: profile.suite,
    role: "session",
    message_type: "round1-init",
  })
  push_str(buf, FROST_ED25519_CONTEXT)
  push_str(buf, profile.profile_name)
  push_str(buf, session_id)
  push_u32_be(buf, attempt_id)
  push_str(buf, coordinator_id)
  push_group_keys(buf, group_keys)
  push_digest32(buf, message_digest)
  sha256_bytes(buf)
}

///|
/// Formats an RFC 9591 FROST commitment pair `(D_i, E_i)` into its canonical wire string.
pub fn format_commitment_pair(
  hiding_point : Bytes,
  binding_point : Bytes,
) -> String {
  "cmt:" + bytes_to_hex(hiding_point) + ":" + bytes_to_hex(binding_point)
}

///|
/// Computes the domain-separated Round 2 signing transcript digest over the locked
/// active `(D_j, E_j)` commitment list and RFC 9591 group commitment `R`.
pub fn compute_round2_transcript_digest(
  context : SigningContext,
  active_commitments : Array[ParticipantCommitment],
  group_commitment_point : Bytes,
) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_header(buf, {
    protocol_id: context.protocol_id,
    version: context.protocol_version,
    suite: context.suite,
    role: "coordinator",
    message_type: "round2-package",
  })
  push_str(buf, FROST_ED25519_CONTEXT)
  push_str(buf, context.profile_name)
  push_str(buf, context.session_id)
  push_u32_be(buf, context.attempt_id)
  push_str(buf, context.coordinator_id)
  push_digest32(buf, context.message_digest)
  push_digest32(buf, context.transcript_digest)
  push_group_keys(buf, context.group_keys)
  push_bytes_lp(buf, group_commitment_point)
  push_u32_be(buf, active_commitments.length())
  for pc in active_commitments {
    push_participant_commitment(buf, pc)
  }
  sha256_bytes(buf)
}

///|
pub fn derive_package_id(
  session_id : String,
  attempt_id : Int32,
  signer_id : String,
  round2_transcript_digest : @ct.Digest32,
) -> String {
  let buf : Array[Byte] = []
  push_str(buf, "selune.pkg.v3")
  push_str(buf, session_id)
  push_u32_be(buf, attempt_id)
  push_str(buf, signer_id)
  push_digest32(buf, round2_transcript_digest)
  "pkg:" + sha256_bytes(buf).to_hex()
}

///|
pub fn derive_intent_digest(pkg : AuthenticatedPackage) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_header(buf, {
    protocol_id: pkg.context.protocol_id,
    version: pkg.context.protocol_version,
    suite: pkg.context.suite,
    role: "provider",
    message_type: "request-intent",
  })
  push_context(buf, pkg.context)
  push_binding(buf, pkg.binding)
  push_bytes_lp(buf, pkg.group_commitment_point)
  push_u32_be(buf, pkg.active_commitments.length())
  for pc in pkg.active_commitments {
    push_participant_commitment(buf, pc)
  }
  push_str(buf, pkg.package_id)
  sha256_bytes(buf)
}

///|
/// Canonical domain-separated bytes authenticated by the signer's Ed25519 identity key
/// for Round 1 `CommitmentMessage` carrying `(D_i, E_i)`.
pub fn canonical_commitment_auth_bytes(
  profile_name : String,
  message_digest : @ct.Digest32,
  binding : StepBinding,
  hiding_point : Bytes,
  binding_point : Bytes,
) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, "selune.transport.round1-commitment.v3")
  push_str(buf, FROST_ED25519_CONTEXT)
  push_str(buf, profile_name)
  push_digest32(buf, message_digest)
  push_binding(buf, binding)
  push_bytes_lp(buf, hiding_point)
  push_bytes_lp(buf, binding_point)
  Bytes::from_array(buf)
}

///|
/// Canonical domain-separated bytes authenticated by the coordinator's Ed25519 identity key
/// for Round 2 `AuthenticatedPackage`.
pub fn canonical_package_auth_bytes(
  context : SigningContext,
  binding : StepBinding,
  active_commitments : Array[ParticipantCommitment],
  group_commitment_point : Bytes,
  package_id : String,
) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, "selune.transport.round2-package.v3")
  push_str(buf, FROST_ED25519_CONTEXT)
  push_context(buf, context)
  push_binding(buf, binding)
  push_bytes_lp(buf, group_commitment_point)
  push_u32_be(buf, active_commitments.length())
  for pc in active_commitments {
    push_participant_commitment(buf, pc)
  }
  push_str(buf, package_id)
  Bytes::from_array(buf)
}

///|
/// Canonical domain-separated bytes authenticated by the signer's Ed25519 identity key
/// for Round 3 `ShareReceipt`.
pub fn canonical_share_auth_bytes(
  signer_id : String,
  package_id : String,
  binding : StepBinding,
  hiding_point : Bytes,
  binding_point : Bytes,
  binding_factor : Bytes,
  share_scalar : Bytes,
  share_ref : String,
  share_digest : @ct.Digest32,
) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, "selune.transport.round3-share.v3")
  push_str(buf, FROST_ED25519_CONTEXT)
  push_str(buf, signer_id)
  push_str(buf, package_id)
  push_binding(buf, binding)
  push_bytes_lp(buf, hiding_point)
  push_bytes_lp(buf, binding_point)
  push_bytes_lp(buf, binding_factor)
  push_bytes_lp(buf, share_scalar)
  push_str(buf, share_ref)
  push_digest32(buf, share_digest)
  Bytes::from_array(buf)
}

///|
pub fn compute_share_digest(
  signer_id : String,
  package_id : String,
  binding : StepBinding,
  hiding_point : Bytes,
  binding_point : Bytes,
  binding_factor : Bytes,
  share_scalar : Bytes,
) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_str(buf, "selune.frost.share-receipt.v3")
  push_str(buf, FROST_ED25519_CONTEXT)
  push_str(buf, signer_id)
  push_str(buf, package_id)
  push_binding(buf, binding)
  push_bytes_lp(buf, hiding_point)
  push_bytes_lp(buf, binding_point)
  push_bytes_lp(buf, binding_factor)
  push_bytes_lp(buf, share_scalar)
  sha256_bytes(buf)
}

///|
pub fn compute_threshold_signature_digest(
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  round2_transcript_digest : @ct.Digest32,
  group_public_key : Bytes,
  signature_bytes : Bytes,
  sorted_shares : Array[ShareReceipt],
) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_header(buf, {
    protocol_id: profile.protocol_id,
    version: profile.protocol_version,
    suite: profile.suite,
    role: "coordinator",
    message_type: "threshold-signature",
  })
  push_str(buf, FROST_ED25519_CONTEXT)
  push_str(buf, profile.profile_name)
  push_str(buf, session_id)
  push_u32_be(buf, attempt_id)
  push_digest32(buf, round2_transcript_digest)
  push_bytes_lp(buf, group_public_key)
  push_bytes_lp(buf, signature_bytes)
  push_u32_be(buf, sorted_shares.length())
  for share in sorted_shares {
    push_str(buf, share.signer_id)
    push_str(buf, share.package_id)
    push_binding(buf, share.binding)
    push_bytes_lp(buf, share.hiding_point)
    push_bytes_lp(buf, share.binding_point)
    push_bytes_lp(buf, share.binding_factor)
    push_bytes_lp(buf, share.share_scalar)
    push_str(buf, share.share_ref)
    push_digest32(buf, share.share_digest)
    push_bytes_lp(buf, share.transport_signature)
  }
  sha256_bytes(buf)
}

///|
fn phase_tag(phase : NoncePhase) -> Int32 {
  match phase {
    Ready => 0
    Reserved => 1
    Committed => 2
    Pending => 3
    Spent => 4
  }
}

///|
fn outcome_tag_bytes(buf : Array[Byte], outcome : @ct.ProviderOutcome) -> Unit {
  match outcome {
    Pending => push_u32_be(buf, 0)
    Resolved(d) => {
      push_u32_be(buf, 1)
      push_digest32(buf, d)
    }
    Rejected(code) => {
      push_u32_be(buf, 2)
      push_u32_be(buf, code.code())
    }
    Unresolved(reason) => {
      push_u32_be(buf, 3)
      push_str(buf, reason)
    }
  }
}

///|
fn key_op_tag(op : @ct.KeyOperation) -> Int32 {
  match op {
    Sign => 1
    Verify => 2
    Seal => 3
    Open => 4
    Wrap => 5
    Unwrap => 6
    Derive => 7
    ThresholdCommit => 8
    ThresholdSign => 9
  }
}

///|
/// Computes the hash-chain link digest `SHA-256("selune.journal.chain.v4" || lineage || seq || prev || checksum)`.
pub fn compute_journal_chain_digest(
  lineage_id : @ct.Digest32,
  seq : Int64,
  prev_checksum : @ct.Digest32,
  checksum : @ct.Digest32,
) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_str(buf, "selune.journal.chain.v4")
  push_digest32(buf, lineage_id)
  push_i64_be(buf, seq)
  push_digest32(buf, prev_checksum)
  push_digest32(buf, checksum)
  sha256_bytes(buf)
}

///|
fn push_authenticated_package(
  buf : Array[Byte],
  pkg : AuthenticatedPackage,
) -> Unit {
  push_context(buf, pkg.context)
  push_binding(buf, pkg.binding)
  push_u32_be(buf, pkg.active_commitments.length())
  for pc in pkg.active_commitments {
    push_participant_commitment(buf, pc)
  }
  push_bytes_lp(buf, pkg.group_commitment_point)
  push_str(buf, pkg.package_id)
  push_bytes_lp(buf, pkg.coordinator_signature)
}

///|
fn push_request_identity(
  buf : Array[Byte],
  req_id : @ct.RequestIdentity,
) -> Unit {
  push_str(buf, req_id.request_id)
  push_digest32(buf, req_id.intent_digest)
  push_str(buf, req_id.key_id)
  push_i64_be(buf, req_id.key_epoch)
}

///|
fn push_share_receipt(buf : Array[Byte], rcpt : ShareReceipt) -> Unit {
  push_str(buf, rcpt.signer_id)
  push_str(buf, rcpt.package_id)
  push_binding(buf, rcpt.binding)
  push_bytes_lp(buf, rcpt.hiding_point)
  push_bytes_lp(buf, rcpt.binding_point)
  push_bytes_lp(buf, rcpt.binding_factor)
  push_bytes_lp(buf, rcpt.share_scalar)
  push_str(buf, rcpt.share_ref)
  push_digest32(buf, rcpt.share_digest)
  push_bytes_lp(buf, rcpt.transport_signature)
}

///|
/// Encodes the complete, lossless canonical payload bytes of a `JournalSnapshot`
/// (excluding checksum/chain/signature) so `DurableJournalStore::open_file` can
/// reconstruct `latest_snapshot` directly from disk across process restarts.
pub fn encode_journal_payload(snap : JournalSnapshot) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, "selune.journal.payload.v4")
  push_u32_be(buf, snap.version)
  push_digest32(buf, snap.lineage_id)
  push_i64_be(buf, snap.seq)
  push_u32_be(buf, snap.entries.length())
  push_u32_be(buf, snap.recovery_epoch)
  push_u32_be(buf, snap.snapshot_count)
  push_i64_be(buf, snap.work_units_used)
  push_str(buf, snap.signer_id)
  push_bytes_lp(buf, snap.identity_public_key)
  push_digest32(buf, snap.prev_checksum)
  push_u32_be(buf, snap.ceiling.max_items)
  push_u32_be(buf, snap.ceiling.max_bytes)
  push_u32_be(buf, snap.ceiling.max_depth)
  push_u32_be(buf, snap.ceiling.max_snapshots)
  push_i64_be(buf, snap.ceiling.max_work_units)
  push_i64_be(buf, snap.ceiling.max_gas)
  push_u32_be(buf, snap.aliases.length())
  for a in snap.aliases {
    push_str(buf, a.alias_name)
    push_nonce(buf, a.nonce)
  }
  push_u32_be(buf, snap.policies.length())
  for pol in snap.policies {
    push_str(buf, pol.key_id)
    push_u32_be(buf, pol.suite.wire_tag())
    push_i64_be(buf, pol.key_epoch)
    push_u32_be(buf, if pol.exportable { 1 } else { 0 })
    push_u32_be(buf, if pol.revoked { 1 } else { 0 })
    push_u32_be(buf, pol.allowed_ops.length())
    for op in pol.allowed_ops {
      push_u32_be(buf, key_op_tag(op))
    }
  }
  push_u32_be(buf, snap.entries.length())
  for e in snap.entries {
    push_nonce(buf, e.nonce)
    push_context(buf, e.context)
    push_str(buf, e.commitment)
    push_bytes_lp(buf, e.hiding_point)
    push_bytes_lp(buf, e.binding_point)
    push_bytes_lp(buf, e.sealed_nonce_salt)
    push_u32_be(buf, phase_tag(e.phase))
    push_u32_be(buf, e.reservations)
    push_u32_be(buf, e.launches)
    push_u32_be(buf, e.completions)
    push_u32_be(buf, e.recovery_count)
    outcome_tag_bytes(buf, e.provider_outcome)
    match e.accepted {
      Some(pkg) => {
        push_u32_be(buf, 1)
        push_authenticated_package(buf, pkg)
      }
      None => push_u32_be(buf, 0)
    }
    match e.request_identity {
      Some(req_id) => {
        push_u32_be(buf, 1)
        push_request_identity(buf, req_id)
      }
      None => push_u32_be(buf, 0)
    }
    match e.completed_package_id {
      Some(cid) => {
        push_u32_be(buf, 1)
        push_str(buf, cid)
      }
      None => push_u32_be(buf, 0)
    }
    match e.share_receipt {
      Some(rcpt) => {
        push_u32_be(buf, 1)
        push_share_receipt(buf, rcpt)
      }
      None => push_u32_be(buf, 0)
    }
  }
  Bytes::from_array(buf)
}

///|
fn compute_frame_checksum(
  version : Int32,
  lineage_id : @ct.Digest32,
  seq : Int64,
  entry_count : Int32,
  prev_checksum : @ct.Digest32,
  payload_bytes : Bytes,
) -> @ct.Digest32 {
  let frame_buf : Array[Byte] = []
  push_str(frame_buf, "selune.journal.frame.v4")
  push_u32_be(frame_buf, version)
  push_digest32(frame_buf, lineage_id)
  push_i64_be(frame_buf, seq)
  push_u32_be(frame_buf, entry_count)
  push_digest32(frame_buf, prev_checksum)
  push_bytes_lp(frame_buf, payload_bytes)
  sha256_bytes(frame_buf)
}

///|
/// Computes the canonical hash-chained `FramedJournalRecord` for `snap`.
pub fn frame_journal_snapshot(snap : JournalSnapshot) -> FramedJournalRecord {
  let payload_bytes = encode_journal_payload(snap)
  let entry_count = snap.entries.length()
  let checksum = compute_frame_checksum(
    snap.version,
    snap.lineage_id,
    snap.seq,
    entry_count,
    snap.prev_checksum,
    payload_bytes,
  )
  let chain_digest = compute_journal_chain_digest(
    snap.lineage_id,
    snap.seq,
    snap.prev_checksum,
    checksum,
  )
  {
    version: snap.version,
    lineage_id: snap.lineage_id,
    seq: snap.seq,
    entry_count,
    prev_checksum: snap.prev_checksum,
    payload_bytes,
    checksum,
    chain_digest,
    journal_signature: snap.journal_signature,
  }
}

///|
/// Encodes a `FramedJournalRecord` (including its full serialized `JournalSnapshot` payload
/// and provider Ed25519 `journal_signature`) into the restart-durable binary file format
/// `"SJRN"` v4 with trailing outer SHA-256 integrity checksum.
pub fn encode_durable_file_record(frame : FramedJournalRecord) -> Bytes {
  let buf : Array[Byte] = []
  buf.push(b'S')
  buf.push(b'J')
  buf.push(b'R')
  buf.push(b'N')
  push_u32_be(buf, frame.version)
  push_digest32(buf, frame.lineage_id)
  push_i64_be(buf, frame.seq)
  push_u32_be(buf, frame.entry_count)
  push_digest32(buf, frame.prev_checksum)
  push_digest32(buf, frame.checksum)
  push_digest32(buf, frame.chain_digest)
  push_bytes_lp(buf, frame.payload_bytes)
  push_bytes_lp(buf, frame.journal_signature)
  let outer_sha = sha256_bytes(buf)
  push_digest32(buf, outer_sha)
  Bytes::from_array(buf)
}

///|
/// Decodes and strictly validates a restart-durable `"SJRN"` v4 binary WAL file record,
/// rejecting truncation, trailing bytes, magic/version mismatch, corrupted outer SHA-256,
/// corrupted frame checksum, broken hash-chain digest, or malformed signature length.
pub fn decode_durable_file_record(
  raw : Bytes,
) -> FramedJournalRecord raise SessionError {
  // Header = 4 (magic) + 4 (ver) + 32 (lineage) + 8 (seq) + 4 (count) + 32*3 (hashes) + 4 (plen) = 152
  // Plus 4 (sig_len) + 32 (outer SHA-256) => minimum 188 bytes.
  if raw.length() < 188 {
    raise CorruptedJournal("durable journal file shorter than minimum header")
  }
  if raw[0] != b'S' || raw[1] != b'J' || raw[2] != b'R' || raw[3] != b'N' {
    raise CorruptedJournal("invalid durable journal file magic")
  }
  let body_len = raw.length() - 32
  let body_arr : Array[Byte] = []
  for i = 0; i < body_len; i = i + 1 {
    body_arr.push(raw[i])
  }
  let expected_outer = sha256_bytes(body_arr)
  let stored_outer = read_digest32(raw, body_len)
  if stored_outer != expected_outer {
    raise CorruptedJournal(
      "durable journal file outer SHA-256 integrity mismatch",
    )
  }
  let version = read_u32_be(raw, 4)
  if version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported durable journal file version")
  }
  let lineage_id = read_digest32(raw, 8)
  let seq = read_i64_be(raw, 40)
  if seq < 0L {
    raise CorruptedJournal("negative sequence in durable journal file")
  }
  let entry_count = read_u32_be(raw, 48)
  if entry_count < 0 {
    raise CorruptedJournal("negative entry_count in durable journal file")
  }
  let prev_checksum = read_digest32(raw, 52)
  let checksum = read_digest32(raw, 84)
  let chain_digest = read_digest32(raw, 116)
  let payload_len = read_u32_be(raw, 148)
  if payload_len < 0 || 152 + payload_len + 4 > body_len {
    raise CorruptedJournal("payload length mismatch in durable journal file")
  }
  let payload_bytes = slice_bytes(raw, 152, payload_len)
  let sig_len_off = 152 + payload_len
  let sig_len = read_u32_be(raw, sig_len_off)
  if sig_len < 0 || sig_len_off + 4 + sig_len != body_len {
    raise CorruptedJournal("signature length mismatch in durable journal file")
  }
  let journal_signature = slice_bytes(raw, sig_len_off + 4, sig_len)
  if seq == 0L {
    let zero = @ct.Digest32::zero()
    if entry_count != 0 ||
      payload_len != 0 ||
      sig_len != 0 ||
      prev_checksum != zero ||
      checksum != zero {
      raise CorruptedJournal("corrupted genesis record in durable journal file")
    }
  } else {
    if sig_len != 64 {
      raise CorruptedJournal(
        "non-genesis durable journal file missing 64-byte journal_signature",
      )
    }
    let recomputed_chk = compute_frame_checksum(
      version, lineage_id, seq, entry_count, prev_checksum, payload_bytes,
    )
    if checksum != recomputed_chk {
      raise CorruptedJournal(
        "inner frame checksum mismatch in durable journal file",
      )
    }
  }
  let recomputed_chain = compute_journal_chain_digest(
    lineage_id, seq, prev_checksum, checksum,
  )
  if chain_digest != recomputed_chain {
    raise CorruptedJournal("hash-chain digest mismatch in durable journal file")
  }
  {
    version,
    lineage_id,
    seq,
    entry_count,
    prev_checksum,
    payload_bytes,
    checksum,
    chain_digest,
    journal_signature,
  }
}

///|
priv struct ByteCursor {
  src : Bytes
  mut pos : Int32
}

///|
fn ByteCursor::ensure(self : ByteCursor, n : Int32) -> Unit raise SessionError {
  if n < 0 || self.pos < 0 || self.pos + n > self.src.length() {
    raise CorruptedJournal("unexpected EOF while decoding journal snapshot")
  }
}

///|
fn ByteCursor::read_u32(self : ByteCursor) -> Int32 raise SessionError {
  self.ensure(4)
  let v = read_u32_be(self.src, self.pos)
  self.pos = self.pos + 4
  v
}

///|
fn ByteCursor::read_i64(self : ByteCursor) -> Int64 raise SessionError {
  self.ensure(8)
  let v = read_i64_be(self.src, self.pos)
  self.pos = self.pos + 8
  v
}

///|
fn ByteCursor::read_digest(
  self : ByteCursor,
) -> @ct.Digest32 raise SessionError {
  self.ensure(32)
  let d = read_digest32(self.src, self.pos)
  self.pos = self.pos + 32
  d
}

///|
fn ByteCursor::read_bytes(self : ByteCursor) -> Bytes raise SessionError {
  let len = self.read_u32()
  if len < 0 {
    raise CorruptedJournal("negative byte slice length in journal snapshot")
  }
  self.ensure(len)
  let out = slice_bytes(self.src, self.pos, len)
  self.pos = self.pos + len
  out
}

///|
fn utf8_decode_strict(raw : Bytes) -> String raise SessionError {
  let sb = StringBuilder(capacity=raw.length())
  let n = raw.length()
  let mut i = 0
  while i < n {
    let b0 = raw[i].to_int()
    if b0 <= 0x7F {
      match b0.to_char() {
        Some(ch) => sb.write_char(ch)
        None => raise CorruptedJournal("invalid ASCII scalar in UTF-8 string")
      }
      i = i + 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= n {
        raise CorruptedJournal("truncated 2-byte UTF-8 sequence")
      }
      let b1 = raw[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        raise CorruptedJournal("invalid 2-byte UTF-8 continuation")
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      match cp.to_char() {
        Some(ch) => sb.write_char(ch)
        None => raise CorruptedJournal("invalid 2-byte UTF-8 codepoint")
      }
      i = i + 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= n {
        raise CorruptedJournal("truncated 3-byte UTF-8 sequence")
      }
      let b1 = raw[i + 1].to_int()
      let b2 = raw[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        raise CorruptedJournal("invalid 3-byte UTF-8 continuation")
      }
      if b0 == 0xE0 && b1 < 0xA0 {
        raise CorruptedJournal("overlong 3-byte UTF-8 sequence")
      }
      if b0 == 0xED && b1 >= 0xA0 {
        raise CorruptedJournal("UTF-8 surrogate codepoint rejected")
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      match cp.to_char() {
        Some(ch) => sb.write_char(ch)
        None => raise CorruptedJournal("invalid 3-byte UTF-8 codepoint")
      }
      i = i + 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= n {
        raise CorruptedJournal("truncated 4-byte UTF-8 sequence")
      }
      let b1 = raw[i + 1].to_int()
      let b2 = raw[i + 2].to_int()
      let b3 = raw[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        raise CorruptedJournal("invalid 4-byte UTF-8 continuation")
      }
      if b0 == 0xF0 && b1 < 0x90 {
        raise CorruptedJournal("overlong 4-byte UTF-8 sequence")
      }
      if b0 == 0xF4 && b1 > 0x8F {
        raise CorruptedJournal("UTF-8 codepoint above U+10FFFF")
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      match cp.to_char() {
        Some(ch) => sb.write_char(ch)
        None => raise CorruptedJournal("invalid 4-byte UTF-8 codepoint")
      }
      i = i + 4
    } else {
      raise CorruptedJournal("invalid UTF-8 lead byte in journal snapshot")
    }
  }
  sb.to_string()
}

///|
fn ByteCursor::read_str(self : ByteCursor) -> String raise SessionError {
  utf8_decode_strict(self.read_bytes())
}

///|
fn ByteCursor::read_bool(self : ByteCursor) -> Bool raise SessionError {
  match self.read_u32() {
    0 => false
    1 => true
    _ => raise CorruptedJournal("invalid boolean tag in journal snapshot")
  }
}

///|
fn ByteCursor::read_role(self : ByteCursor) -> SessionRole raise SessionError {
  match self.read_str() {
    "coordinator" => Coordinator
    "signer" => Signer
    _ => raise CorruptedJournal("invalid SessionRole in journal snapshot")
  }
}

///|
fn ByteCursor::read_suite(
  self : ByteCursor,
) -> @ct.CryptoSuite raise SessionError {
  match @ct.CryptoSuite::from_wire_tag(self.read_u32()) {
    Some(s) => s
    None =>
      raise CorruptedJournal("invalid CryptoSuite tag in journal snapshot")
  }
}

///|
fn ByteCursor::read_phase(self : ByteCursor) -> NoncePhase raise SessionError {
  match self.read_u32() {
    0 => Ready
    1 => Reserved
    2 => Committed
    3 => Pending
    4 => Spent
    _ => raise CorruptedJournal("invalid NoncePhase tag in journal snapshot")
  }
}

///|
fn ByteCursor::read_key_op(
  self : ByteCursor,
) -> @ct.KeyOperation raise SessionError {
  match self.read_u32() {
    1 => Sign
    2 => Verify
    3 => Seal
    4 => Open
    5 => Wrap
    6 => Unwrap
    7 => Derive
    8 => ThresholdCommit
    9 => ThresholdSign
    _ => raise CorruptedJournal("invalid KeyOperation tag in journal snapshot")
  }
}

///|
fn protocol_error_code_from_int(
  code : Int32,
) -> @ct.ProtocolErrorCode raise SessionError {
  match code {
    0 => Ok
    1001 => InvalidEncoding
    1002 => TrailingBytes
    1003 => NonMinimalLength
    1004 => InvalidFieldOrder
    1005 => DepthLimitExceeded
    1006 => SizeLimitExceeded
    2001 => UnauthorizedOperation
    2002 => ExportForbidden
    2003 => StaleKeyHandle
    2004 => RevokedKey
    2005 => NonceAlreadyReserved
    2006 => UnresolvedProviderOutcome
    3001 => OutOfGas
    3002 => MemoryLimitExceeded
    3003 => StackLimitExceeded
    3004 => HostCallLimitExceeded
    3005 => OutputLimitExceeded
    3006 => ForbiddenCapability
    4001 => StaleParent
    4002 => StaleTicket
    4003 => InvalidProof
    5001 => BoundaryMismatch
    5002 => ConflictDetected
    _ => raise CorruptedJournal("invalid ProtocolErrorCode in journal snapshot")
  }
}

///|
fn ByteCursor::read_outcome(
  self : ByteCursor,
) -> @ct.ProviderOutcome raise SessionError {
  match self.read_u32() {
    0 => Pending
    1 => Resolved(self.read_digest())
    2 => Rejected(protocol_error_code_from_int(self.read_u32()))
    3 => Unresolved(self.read_str())
    _ =>
      raise CorruptedJournal("invalid ProviderOutcome tag in journal snapshot")
  }
}

///|
fn ByteCursor::read_route(self : ByteCursor) -> MessageRoute raise SessionError {
  let sender = self.read_str()
  let sender_role = self.read_role()
  let recipient = self.read_str()
  let recipient_role = self.read_role()
  { sender, sender_role, recipient, recipient_role, }
}

///|
fn ByteCursor::read_binding(
  self : ByteCursor,
) -> StepBinding raise SessionError {
  let suite = self.read_suite()
  let session_id = self.read_str()
  let attempt_id = self.read_u32()
  let round = self.read_u32()
  let role = self.read_role()
  let route = self.read_route()
  let transcript_digest = self.read_digest()
  let commitment = self.read_str()
  {
    suite,
    session_id,
    attempt_id,
    round,
    role,
    route,
    transcript_digest,
    commitment,
  }
}

///|
fn ByteCursor::read_group_keys(
  self : ByteCursor,
) -> GroupKeyConfig raise SessionError {
  let threshold = self.read_u32()
  let group_public_key = self.read_bytes()
  let coordinator_public_key = self.read_bytes()
  let count = self.read_u32()
  if count <= 0 || count > 1024 {
    raise CorruptedJournal("invalid participant count in journal group_keys")
  }
  let participants : Array[ParticipantPublicKey] = []
  for _i = 0; _i < count; _i = _i + 1 {
    let signer_id = self.read_str()
    let participant_index = self.read_u32()
    let identity_public_key = self.read_bytes()
    let verifying_share = self.read_bytes()
    participants.push({
      signer_id,
      participant_index,
      identity_public_key,
      verifying_share,
    })
  }
  GroupKeyConfig::new(
    threshold, group_public_key, coordinator_public_key, participants,
  ) catch {
    _ =>
      raise CorruptedJournal("invalid GroupKeyConfig inside journal snapshot")
  }
}

///|
fn ByteCursor::read_context(
  self : ByteCursor,
) -> SigningContext raise SessionError {
  let profile_name = self.read_str()
  let protocol_id = self.read_str()
  let protocol_version = self.read_u32()
  let suite = self.read_suite()
  let session_id = self.read_str()
  let attempt_id = self.read_u32()
  let signer_id = self.read_str()
  let coordinator_id = self.read_str()
  let role = self.read_role()
  let message_digest = self.read_digest()
  let roster_len = self.read_u32()
  if roster_len <= 0 || roster_len > 1024 {
    raise CorruptedJournal("invalid roster length in journal context")
  }
  let roster : Array[String] = []
  for _i = 0; _i < roster_len; _i = _i + 1 {
    roster.push(self.read_str())
  }
  let threshold = self.read_u32()
  let group_keys = self.read_group_keys()
  let transcript_digest = self.read_digest()
  if roster != group_keys.roster() || threshold != group_keys.threshold() {
    raise CorruptedJournal("journal context roster/threshold mismatch")
  }
  {
    profile_name,
    protocol_id,
    protocol_version,
    suite,
    session_id,
    attempt_id,
    signer_id,
    coordinator_id,
    role,
    message_digest,
    roster,
    threshold,
    group_keys,
    transcript_digest,
  }
}

///|
fn ByteCursor::read_nonce(
  self : ByteCursor,
) -> @ct.NonceIdentity raise SessionError {
  let key_id = self.read_str()
  let key_epoch = self.read_i64()
  let nonce_hex = self.read_str()
  { key_id, key_epoch, nonce_hex, }
}

///|
fn ByteCursor::read_participant_commitment(
  self : ByteCursor,
) -> ParticipantCommitment raise SessionError {
  let signer_id = self.read_str()
  let participant_index = self.read_u32()
  let commitment = self.read_str()
  let hiding_point = self.read_bytes()
  let binding_point = self.read_bytes()
  { signer_id, participant_index, commitment, hiding_point, binding_point, }
}

///|
fn ByteCursor::read_authenticated_package(
  self : ByteCursor,
) -> AuthenticatedPackage raise SessionError {
  let context = self.read_context()
  let binding = self.read_binding()
  let active_len = self.read_u32()
  if active_len <= 0 || active_len > 1024 {
    raise CorruptedJournal(
      "invalid active_commitments count in journal package",
    )
  }
  let active_commitments : Array[ParticipantCommitment] = []
  for _i = 0; _i < active_len; _i = _i + 1 {
    active_commitments.push(self.read_participant_commitment())
  }
  let group_commitment_point = self.read_bytes()
  let package_id = self.read_str()
  let coordinator_signature = self.read_bytes()
  {
    context,
    binding,
    active_commitments,
    group_commitment_point,
    package_id,
    coordinator_signature,
  }
}

///|
fn ByteCursor::read_request_identity(
  self : ByteCursor,
) -> @ct.RequestIdentity raise SessionError {
  let request_id = self.read_str()
  let intent_digest = self.read_digest()
  let key_id = self.read_str()
  let key_epoch = self.read_i64()
  { request_id, intent_digest, key_id, key_epoch, }
}

///|
fn ByteCursor::read_share_receipt(
  self : ByteCursor,
) -> ShareReceipt raise SessionError {
  let signer_id = self.read_str()
  let package_id = self.read_str()
  let binding = self.read_binding()
  let hiding_point = self.read_bytes()
  let binding_point = self.read_bytes()
  let binding_factor = self.read_bytes()
  let share_scalar = self.read_bytes()
  let share_ref = self.read_str()
  let share_digest = self.read_digest()
  let transport_signature = self.read_bytes()
  {
    signer_id,
    package_id,
    binding,
    hiding_point,
    binding_point,
    binding_factor,
    share_scalar,
    share_ref,
    share_digest,
    transport_signature,
  }
}

///|
/// Decodes a complete `JournalSnapshot` directly from a validated `FramedJournalRecord`
/// (reconstructed from the on-disk `"SJRN"` v4 WAL file by `DurableJournalStore::open_file`).
/// Enforces exact tag/version/header consistency, zero trailing bytes, and exact re-frame
/// checksum and hash-chain digest equality.
pub fn decode_journal_snapshot(
  frame : FramedJournalRecord,
) -> JournalSnapshot raise SessionError {
  if frame.seq <= 0L {
    raise CorruptedJournal("cannot decode JournalSnapshot from genesis frame")
  }
  if frame.version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported journal frame version")
  }
  if frame.journal_signature.length() != 64 {
    raise CorruptedJournal(
      "journal frame missing 64-byte provider journal_signature",
    )
  }
  let cur : ByteCursor = { src: frame.payload_bytes, pos: 0, }
  let tag = cur.read_str()
  if tag != "selune.journal.payload.v4" {
    raise CorruptedJournal("invalid journal payload domain tag")
  }
  let version = cur.read_u32()
  let lineage_id = cur.read_digest()
  let seq = cur.read_i64()
  let header_entry_count = cur.read_u32()
  let recovery_epoch = cur.read_u32()
  let snapshot_count = cur.read_u32()
  let work_units_used = cur.read_i64()
  let signer_id = cur.read_str()
  let identity_public_key = cur.read_bytes()
  let prev_checksum = cur.read_digest()
  if version != frame.version ||
    lineage_id != frame.lineage_id ||
    seq != frame.seq ||
    header_entry_count != frame.entry_count ||
    prev_checksum != frame.prev_checksum {
    raise CorruptedJournal("journal payload header mismatches frame header")
  }
  let max_items = cur.read_u32()
  let max_bytes = cur.read_u32()
  let max_depth = cur.read_u32()
  let max_snapshots = cur.read_u32()
  let max_work_units = cur.read_i64()
  let max_gas = cur.read_i64()
  let ceiling : @ct.ResourceCeiling = {
    max_items,
    max_bytes,
    max_depth,
    max_snapshots,
    max_work_units,
    max_gas,
  }
  let alias_count = cur.read_u32()
  if alias_count < 0 || alias_count > 65536 {
    raise CorruptedJournal("invalid alias count in journal snapshot")
  }
  let aliases : Array[AliasBinding] = []
  for _i = 0; _i < alias_count; _i = _i + 1 {
    let alias_name = cur.read_str()
    let nonce = cur.read_nonce()
    aliases.push({ alias_name, nonce, })
  }
  let policy_count = cur.read_u32()
  if policy_count < 0 || policy_count > 65536 {
    raise CorruptedJournal("invalid policy count in journal snapshot")
  }
  let policies : Array[@ct.KeyPolicy] = []
  for _i = 0; _i < policy_count; _i = _i + 1 {
    let key_id = cur.read_str()
    let suite = cur.read_suite()
    let key_epoch = cur.read_i64()
    let exportable = cur.read_bool()
    let revoked = cur.read_bool()
    let ops_len = cur.read_u32()
    if ops_len < 0 || ops_len > 64 {
      raise CorruptedJournal("invalid allowed_ops count in journal snapshot")
    }
    let allowed_ops : Array[@ct.KeyOperation] = []
    for _j = 0; _j < ops_len; _j = _j + 1 {
      allowed_ops.push(cur.read_key_op())
    }
    policies.push({
      key_id,
      suite,
      key_epoch,
      exportable,
      revoked,
      allowed_ops,
    })
  }
  let entry_count = cur.read_u32()
  if entry_count != header_entry_count || entry_count < 0 || entry_count > 65536 {
    raise CorruptedJournal("invalid entry count in journal snapshot")
  }
  let entries : Array[JournalEntry] = []
  for _i = 0; _i < entry_count; _i = _i + 1 {
    let nonce = cur.read_nonce()
    let context = cur.read_context()
    let commitment = cur.read_str()
    let hiding_point = cur.read_bytes()
    let binding_point = cur.read_bytes()
    let sealed_nonce_salt = cur.read_bytes()
    let phase = cur.read_phase()
    let reservations = cur.read_u32()
    let launches = cur.read_u32()
    let completions = cur.read_u32()
    let recovery_count = cur.read_u32()
    let provider_outcome = cur.read_outcome()
    let accepted = if cur.read_bool() {
      Some(cur.read_authenticated_package())
    } else {
      None
    }
    let request_identity = if cur.read_bool() {
      Some(cur.read_request_identity())
    } else {
      None
    }
    let completed_package_id = if cur.read_bool() {
      Some(cur.read_str())
    } else {
      None
    }
    let share_receipt = if cur.read_bool() {
      Some(cur.read_share_receipt())
    } else {
      None
    }
    entries.push({
      nonce,
      context,
      commitment,
      hiding_point,
      binding_point,
      sealed_nonce_salt,
      phase,
      accepted,
      request_identity,
      completed_package_id,
      share_receipt,
      provider_outcome,
      reservations,
      launches,
      completions,
      recovery_count,
    })
  }
  if cur.pos != frame.payload_bytes.length() {
    raise CorruptedJournal("trailing bytes in journal snapshot payload")
  }
  let snap : JournalSnapshot = {
    version,
    lineage_id,
    seq,
    entry_count,
    recovery_epoch,
    snapshot_count,
    work_units_used,
    signer_id,
    identity_public_key,
    ceiling,
    aliases,
    policies,
    entries,
    prev_checksum,
    checksum: frame.checksum,
    chain_digest: frame.chain_digest,
    journal_signature: frame.journal_signature,
  }
  let reframed = frame_journal_snapshot(snap)
  if reframed.checksum != frame.checksum ||
    reframed.chain_digest != frame.chain_digest {
    raise CorruptedJournal(
      "decoded journal snapshot fails canonical re-frame verification",
    )
  }
  snap
}

///|
/// Canonical domain-separated bytes signed by the provider's Ed25519 identity key
/// to authenticate a hash-chained durable journal snapshot against forgery.
pub fn canonical_journal_auth_bytes(
  signer_id : String,
  frame : FramedJournalRecord,
) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, "selune.journal.auth.v4")
  push_str(buf, signer_id)
  push_u32_be(buf, frame.version)
  push_digest32(buf, frame.lineage_id)
  push_i64_be(buf, frame.seq)
  push_u32_be(buf, frame.entry_count)
  push_digest32(buf, frame.prev_checksum)
  push_digest32(buf, frame.checksum)
  push_digest32(buf, frame.chain_digest)
  Bytes::from_array(buf)
}

///|
/// Deterministic canonical digest of a durable `JournalSnapshot`.
pub fn JournalSnapshot::digest(self : JournalSnapshot) -> @ct.Digest32 {
  frame_journal_snapshot(self).checksum
}
