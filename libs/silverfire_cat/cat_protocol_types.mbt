///|
/// Self-contained, domain-neutral digest, canonical framing, and substructural
/// protocol-bridge vocabulary types for `hoskinson/silverfire_cat` (`Q10-07`).
///
/// Pure portable MoonBit with zero crypto, Cardano, or external `protocol_vocab`
/// package imports so all 4 targets (`native`, `wasm`, `wasm-gc`, `js`) produce
/// bit-for-bit identical digests and validation outcomes.

///|
/// 32-byte canonical digest with constant-time equality.
#derive(Debug)
pub struct Digest32 {
  priv bytes : FixedArray[Byte]
}

///|
pub fn Digest32::zero() -> Digest32 {
  { bytes: FixedArray::make(32, b'\x00') }
}

///|
pub fn Digest32::from_bytes(src : Bytes) -> Digest32? {
  if src.length() != 32 {
    return None
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = src[i]
  }
  Some({ bytes: out })
}

///|
pub fn Digest32::from_fixed(src : FixedArray[Byte]) -> Digest32? {
  if src.length() != 32 {
    return None
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = src[i]
  }
  Some({ bytes: out })
}

///|
pub fn Digest32::to_bytes(self : Digest32) -> Bytes {
  Bytes::from_array(self.bytes)
}

///|
pub fn Digest32::to_hex(self : Digest32) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=64)
  for i = 0; i < 32; i = i + 1 {
    let b = self.bytes[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn digest32_ct_equal(a : Digest32, b : Digest32) -> Bool {
  let mut diff : UInt = 0U
  for i = 0; i < 32; i = i + 1 {
    diff = diff | (a.bytes[i].to_uint() ^ b.bytes[i].to_uint())
  }
  let nz = (diff | (0U - diff)) >> 31
  nz == 0U
}

///|
pub impl Eq for Digest32 with equal(self, other) {
  digest32_ct_equal(self, other)
}

///|
/// Domain-neutral assurance evidence tier.
#derive(Eq, Debug)
pub(all) enum EvidenceTier {
  L0
  L1
  L2
  L3
}

///|
/// Domain-neutral protocol error codes.
#derive(Eq, Debug)
pub(all) enum ProtocolErrorCode {
  Ok
  InvalidEncoding
  UnauthorizedOperation
  ForbiddenCapability
  NonceAlreadyReserved
  UnresolvedProviderOutcome
  DepthLimitExceeded
  BoundaryMismatch
  ConflictDetected
}

///|
pub fn ProtocolErrorCode::code(self : ProtocolErrorCode) -> Int {
  match self {
    Ok => 0
    InvalidEncoding => 1001
    UnauthorizedOperation => 2001
    NonceAlreadyReserved => 2005
    UnresolvedProviderOutcome => 2006
    DepthLimitExceeded => 1005
    ForbiddenCapability => 3006
    BoundaryMismatch => 5001
    ConflictDetected => 5002
  }
}

///|
/// Domain-neutral suite identifier tag carried on typed protocol ports.
#derive(Eq, Debug)
pub(all) enum ProtocolSuite {
  Sha256
  Ed25519Pure
  ChaCha20Poly1305
  X25519Wrap
  FrostEd25519
  Custom(String)
}

///|
pub fn suite_label(suite : ProtocolSuite) -> String {
  match suite {
    Sha256 => "Sha256"
    Ed25519Pure => "Ed25519Pure"
    ChaCha20Poly1305 => "ChaCha20Poly1305"
    X25519Wrap => "X25519Wrap"
    FrostEd25519 => "FrostEd25519"
    Custom(s) => s
  }
}

///|
/// Resource ceiling parameters bound into canonical profile digests.
#derive(Eq, Debug)
pub(all) struct ResourceCeiling {
  max_items : Int
  max_bytes : Int
  max_depth : Int
  max_snapshots : Int
  max_work_units : Int64
  max_gas : Int64
}

///|
pub fn ResourceCeiling::default_v030() -> ResourceCeiling {
  {
    max_items: 256,
    max_bytes: 1048576,
    max_depth: 32,
    max_snapshots: 64,
    max_work_units: 100000L,
    max_gas: 10000000L,
  }
}

///|
let cat_sha256_k : FixedArray[UInt] = [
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
fn cat_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
/// Pure portable FIPS 180-4 SHA-256 returning `Digest32`.
pub fn sha256_bytes(data : Bytes) -> Digest32 {
  let msg_len = data.length()
  let bit_len : UInt64 = msg_len.to_uint64() * 8UL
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

  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  for offset = 0; offset < total_len; offset = offset + 64 {
    for i = 0; i < 16; i = i + 1 {
      let idx = offset + i * 4
      w[i] = (buf[idx].to_uint() << 24) |
        (buf[idx + 1].to_uint() << 16) |
        (buf[idx + 2].to_uint() << 8) |
        buf[idx + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = cat_rotr32(w[i - 15], 7) ^
        cat_rotr32(w[i - 15], 18) ^
        (w[i - 15] >> 3)
      let s1 = cat_rotr32(w[i - 2], 17) ^
        cat_rotr32(w[i - 2], 19) ^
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
      let big_s1 = cat_rotr32(e, 6) ^ cat_rotr32(e, 11) ^ cat_rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
      let temp1 = h + big_s1 + ch + cat_sha256_k[i] + w[i]
      let big_s0 = cat_rotr32(a, 2) ^ cat_rotr32(a, 13) ^ cat_rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = big_s0 + maj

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
  }

  let out = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  Digest32::from_fixed(out).unwrap()
}

///|
pub fn sha256_utf8(input : String) -> Digest32 {
  sha256_bytes(@utf8.encode(input))
}

///|
pub fn sha256_utf8_hex(input : String) -> String {
  sha256_utf8(input).to_hex()
}

///|
pub fn canonicalize_hex_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      let lower_code = ch.to_int() + ('a'.to_int() - 'A'.to_int())
      sb.write_char(Int::unsafe_to_char(lower_code))
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
pub fn is_valid_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for ch in s {
    let ok = (ch >= '0' && ch <= '9') ||
      (ch >= 'a' && ch <= 'f') ||
      (ch >= 'A' && ch <= 'F')
    if !ok {
      return false
    }
  }
  true
}

///|
/// Length-prefixed domain-separated canonical field writer for unambiguous digests.
pub struct CanonicalEncoder {
  buf : StringBuilder
}

///|
pub fn CanonicalEncoder::new(domain : String) -> CanonicalEncoder {
  let sb = StringBuilder(capacity=256)
  sb.write_string("selune-v030-alg:")
  sb.write_string(domain.length().to_string())
  sb.write_char(':')
  sb.write_string(domain)
  sb.write_char('|')
  { buf: sb }
}

///|
pub fn CanonicalEncoder::field(
  self : CanonicalEncoder,
  tag : String,
  value : String,
) -> Unit {
  self.buf.write_string(tag)
  self.buf.write_char('=')
  self.buf.write_string(value.length().to_string())
  self.buf.write_char(':')
  self.buf.write_string(value)
  self.buf.write_char(';')
}

///|
pub fn CanonicalEncoder::int_field(
  self : CanonicalEncoder,
  tag : String,
  value : Int,
) -> Unit {
  self.field(tag, value.to_string())
}

///|
pub fn CanonicalEncoder::int64_field(
  self : CanonicalEncoder,
  tag : String,
  value : Int64,
) -> Unit {
  self.field(tag, value.to_string())
}

///|
pub fn CanonicalEncoder::bool_field(
  self : CanonicalEncoder,
  tag : String,
  value : Bool,
) -> Unit {
  self.field(tag, if value { "1" } else { "0" })
}

///|
pub fn CanonicalEncoder::list_field(
  self : CanonicalEncoder,
  tag : String,
  values : Array[String],
) -> Unit {
  self.buf.write_string(tag)
  self.buf.write_char('[')
  self.buf.write_string(values.length().to_string())
  self.buf.write_char(']')
  for v in values {
    self.buf.write_string(v.length().to_string())
    self.buf.write_char(':')
    self.buf.write_string(v)
    self.buf.write_char(',')
  }
  self.buf.write_char(';')
}

///|
pub fn CanonicalEncoder::to_string(self : CanonicalEncoder) -> String {
  self.buf.to_string()
}

///|
pub fn CanonicalEncoder::digest(self : CanonicalEncoder) -> Digest32 {
  sha256_utf8(self.buf.to_string())
}

///|
/// Deterministic insertion sort for canonical key ordering.
pub fn sort_strings(items : Array[String]) -> Array[String] {
  let out = items.copy()
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && out[j] > key {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
#derive(Eq, Debug)
pub(all) enum WireKind {
  Plaintext
  Key
  Nonce
  Ciphertext
  Commitment
  Share
  Signature
  Transcript
  Receipt
  Authority(String)
  Opaque(String)
}

///|
pub fn WireKind::label(self : WireKind) -> String {
  match self {
    Plaintext => "Plaintext"
    Key => "Key"
    Nonce => "Nonce"
    Ciphertext => "Ciphertext"
    Commitment => "Commitment"
    Share => "Share"
    Signature => "Signature"
    Transcript => "Transcript"
    Receipt => "Receipt"
    Authority(tag) => "Authority(" + tag + ")"
    Opaque(tag) => "Opaque(" + tag + ")"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum UsePolicy {
  Copyable
  Discardable
  OneUse
}

///|
pub fn UsePolicy::label(self : UsePolicy) -> String {
  match self {
    Copyable => "Copyable"
    Discardable => "Discardable"
    OneUse => "OneUse"
  }
}

///|
/// Typed boundary port carrying wire kind, suite, domain, role, context,
/// explicit use policy, and optional authority identity.
#derive(Eq, Debug)
pub(all) struct Port {
  wire : WireKind
  suite : ProtocolSuite
  domain : String
  role : String
  context : String
  use_policy : UsePolicy
  authority_id : String?
}

///|
pub fn Port::canonical_string(self : Port) -> String {
  let enc = CanonicalEncoder::new("port")
  enc.field("wire", self.wire.label())
  enc.field("suite", suite_label(self.suite))
  enc.field("domain", self.domain)
  enc.field("role", self.role)
  enc.field("context", self.context)
  enc.field("policy", self.use_policy.label())
  enc.field(
    "auth",
    match self.authority_id {
      Some(a) => "some:" + a
      None => "none"
    },
  )
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) enum EffectKind {
  ReserveNonce
  WriteState(String)
  ReadState(String)
  ProviderAction(String)
}

///|
pub fn EffectKind::label(self : EffectKind) -> String {
  match self {
    ReserveNonce => "ReserveNonce"
    WriteState(ns) => "WriteState(" + ns + ")"
    ReadState(ns) => "ReadState(" + ns + ")"
    ProviderAction(act) => "ProviderAction(" + act + ")"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct NonceIdentity {
  key_id : String
  key_epoch : Int64
  nonce_hex : String
}

///|
#derive(Eq, Debug)
pub(all) enum PhysicalResource {
  NonceRes(NonceIdentity)
  StateKeyRes(String)
  ProviderSlotRes(String, String)
}

///|
#derive(Eq, Debug)
pub(all) struct DeclaredEffect {
  alias_name : String
  kind : EffectKind
}

///|
#derive(Eq, Debug)
pub(all) enum PrimitiveKind {
  Operation
  Consume
  Transfer
  AuthorizedRetire
}

///|
pub fn PrimitiveKind::label(self : PrimitiveKind) -> String {
  match self {
    Operation => "Operation"
    Consume => "Consume"
    Transfer => "Transfer"
    AuthorizedRetire => "AuthorizedRetire"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PrimitiveDecl {
  id : String
  clause_id : String
  kind : PrimitiveKind
  inputs : Array[Port]
  outputs : Array[Port]
  effect_slots : Array[EffectKind]
}

///|
#derive(Eq, Debug)
pub(all) struct ConversionDecl {
  id : String
  clause_id : String
  from : Port
  to : Port
}

///|
#derive(Eq, Debug)
pub(all) struct ParallelEffectRule {
  law_id : String
  left_kind : EffectKind
  right_kind : EffectKind
  allow_same_resource : Bool
}

///|
pub struct PrimitiveRegistry {
  revision : String
  primitives : Map[String, PrimitiveDecl]
}

///|
pub fn PrimitiveRegistry::new(revision : String) -> PrimitiveRegistry {
  { revision, primitives: Map([]) }
}

///|
pub fn PrimitiveRegistry::register(
  self : PrimitiveRegistry,
  decl : PrimitiveDecl,
) -> Unit {
  self.primitives.set(decl.id, decl)
}

///|
pub fn PrimitiveRegistry::lookup(
  self : PrimitiveRegistry,
  id : String,
) -> PrimitiveDecl? {
  self.primitives.get(id)
}

///|
pub fn PrimitiveRegistry::digest(self : PrimitiveRegistry) -> Digest32 {
  let enc = CanonicalEncoder::new("primitive-registry")
  enc.field("revision", self.revision)
  let keys : Array[String] = []
  self.primitives.each(fn(k, _v) { keys.push(k) })
  for k in sort_strings(keys) {
    match self.primitives.get(k) {
      Some(p) => {
        enc.field("key", k)
        enc.field("id", p.id)
        enc.field("clause", p.clause_id)
        enc.field("kind", p.kind.label())
        enc.list_field("in", p.inputs.map(fn(pt) { pt.canonical_string() }))
        enc.list_field("out", p.outputs.map(fn(pt) { pt.canonical_string() }))
        enc.list_field("fx", p.effect_slots.map(fn(ek) { ek.label() }))
      }
      None => ()
    }
  }
  enc.digest()
}

///|
pub struct ProtocolProfile {
  profile_id : String
  revision : String
  allowed_primitives : Array[String]
  conversions : Map[String, ConversionDecl]
  parallel_rules : Array[ParallelEffectRule]
  ceiling : ResourceCeiling
}

///|
pub fn ProtocolProfile::new(
  profile_id : String,
  revision : String,
  allowed_primitives : Array[String],
  conversions : Array[ConversionDecl],
  parallel_rules : Array[ParallelEffectRule],
  ceiling? : ResourceCeiling = ResourceCeiling::default_v030(),
) -> ProtocolProfile raise VocabError {
  for rule in parallel_rules {
    if rule.allow_same_resource &&
      rule.left_kind == ReserveNonce &&
      rule.right_kind == ReserveNonce {
      raise ForbiddenParallelRule(rule.law_id)
    }
  }
  let conv_map : Map[String, ConversionDecl] = Map([])
  for c in conversions {
    conv_map.set(c.id, c)
  }
  {
    profile_id,
    revision,
    allowed_primitives,
    conversions: conv_map,
    parallel_rules,
    ceiling,
  }
}

///|
pub fn ProtocolProfile::allows_primitive(
  self : ProtocolProfile,
  id : String,
) -> Bool {
  self.allowed_primitives.contains(id)
}

///|
pub fn ProtocolProfile::lookup_conversion(
  self : ProtocolProfile,
  id : String,
) -> ConversionDecl? {
  self.conversions.get(id)
}

///|
pub fn ProtocolProfile::authorizes_shared_resource(
  self : ProtocolProfile,
  left : EffectKind,
  right : EffectKind,
) -> String? {
  if left == ReserveNonce && right == ReserveNonce {
    return None
  }
  for rule in self.parallel_rules {
    if rule.allow_same_resource &&
      ((rule.left_kind == left && rule.right_kind == right) ||
        (rule.left_kind == right && rule.right_kind == left)) {
      return Some(rule.law_id)
    }
  }
  None
}

///|
pub fn ProtocolProfile::digest(self : ProtocolProfile) -> Digest32 {
  let enc = CanonicalEncoder::new("protocol-profile")
  enc.field("profile_id", self.profile_id)
  enc.field("revision", self.revision)
  enc.list_field("allowed", sort_strings(self.allowed_primitives))
  let conv_keys : Array[String] = []
  self.conversions.each(fn(k, _v) { conv_keys.push(k) })
  for k in sort_strings(conv_keys) {
    match self.conversions.get(k) {
      Some(c) => {
        enc.field("conv_key", k)
        enc.field("conv_id", c.id)
        enc.field("conv_clause", c.clause_id)
        enc.field("conv_from", c.from.canonical_string())
        enc.field("conv_to", c.to.canonical_string())
      }
      None => ()
    }
  }
  for r in self.parallel_rules {
    enc.field("law", r.law_id)
    enc.field("lk", r.left_kind.label())
    enc.field("rk", r.right_kind.label())
    enc.bool_field("allow_same", r.allow_same_resource)
  }
  enc.int_field("ceil_items", self.ceiling.max_items)
  enc.int_field("ceil_bytes", self.ceiling.max_bytes)
  enc.int_field("ceil_depth", self.ceiling.max_depth)
  enc.int_field("ceil_snaps", self.ceiling.max_snapshots)
  enc.int64_field("ceil_work", self.ceiling.max_work_units)
  enc.int64_field("ceil_gas", self.ceiling.max_gas)
  enc.digest()
}

///|
/// Algebraic protocol term AST supporting `Seq`, `Tensor`, `Swap`, `Copy`, `Drop`,
/// profile-checked `Step` and `Convert`, plus branching terminal paths.
#derive(Eq, Debug)
pub(all) enum ProtocolTerm {
  Unit
  Identity(Port)
  Step(String, Array[String])
  Convert(String)
  Seq(ProtocolTerm, ProtocolTerm)
  Tensor(ProtocolTerm, ProtocolTerm)
  Swap(Port, Port)
  Copy(Port)
  Drop(Port)
  Branch(String, ProtocolTerm, ProtocolTerm)
}

///|
#derive(Eq, Debug)
pub(all) enum BoundaryMismatchReason {
  ArityMismatch(Int, Int)
  WireMismatch(Int, WireKind, WireKind)
  RoleMismatch(Int, String, String)
  SuiteMismatch(Int, ProtocolSuite, ProtocolSuite)
  DomainMismatch(Int, String, String)
  ContextMismatch(Int, String, String)
  UsePolicyMismatch(Int, UsePolicy, UsePolicy)
  AuthorityMismatch(Int, String?, String?)
}

///|
pub(all) suberror VocabError {
  UnresolvedPrimitive(String)
  DisallowedPrimitive(String, String)
  UndeclaredConversion(String)
  EffectArityMismatch(String, Int, Int)
  ForbiddenParallelRule(String)
  BoundaryMismatch(BoundaryMismatchReason)
  ForbiddenCopy(Port)
  ForbiddenDrop(Port)
  UnconsumedAuthority(String, Port)
  DuplicateOneUseAuthority(String)
  ConflictingEffects(String, String, PhysicalResource)
  TooDeep(Int)
  InvalidPath(String)
}

///|
#derive(Eq, Debug)
pub(all) struct TerminalPath {
  path_id : String
  outputs : Array[Port]
  consumed_authorities : Array[String]
  retired_authorities : Array[String]
  transferred_authorities : Array[String]
  minted_authorities : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct CheckedProtocol {
  protocol_id : String
  profile_id : String
  profile_revision : String
  profile_digest : Digest32
  registry_revision : String
  registry_digest : Digest32
  inputs : Array[Port]
  outputs : Array[Port]
  declared_effects : Array[DeclaredEffect]
  clause_ids : Array[String]
  terminal_paths : Array[TerminalPath]
  description_digest : Digest32
}

///|
pub fn CheckedProtocol::arity(self : CheckedProtocol) -> (Int, Int) {
  (self.inputs.length(), self.outputs.length())
}

///|
priv struct ElabState {
  inputs : Array[Port]
  outputs : Array[Port]
  input_authorities : Array[String]
  declared_effects : Array[DeclaredEffect]
  clause_ids : Array[String]
  terminal_paths : Array[TerminalPath]
}

///|
fn elab_push_unique_str(dst : Array[String], val : String) -> Unit {
  if val.length() > 0 && !dst.contains(val) {
    dst.push(val)
  }
}

///|
fn elab_merge_disjoint_authorities(
  left : Array[String],
  right : Array[String],
) -> Array[String] raise VocabError {
  let out = left.copy()
  for a in right {
    if out.contains(a) {
      raise DuplicateOneUseAuthority(a)
    }
    out.push(a)
  }
  out
}

///|
fn elab_step_instance_scope(declared : Array[DeclaredEffect]) -> String? {
  for de in declared {
    if de.kind == ReserveNonce {
      return Some("alias:" + de.alias_name)
    }
  }
  None
}

///|
fn elab_derive_one_use_auth_ids(
  ports : Array[Port],
  instance_scope : String?,
) -> Array[String] raise VocabError {
  let out : Array[String] = []
  for p in ports {
    if p.use_policy == OneUse {
      let auth_opt : String? = match (p.authority_id, instance_scope) {
        (Some(base), Some(sfx)) => Some(base + "@" + sfx)
        (Some(base), None) => Some(base)
        (None, Some(sfx)) => Some("nonce@" + sfx)
        (None, None) => None
      }
      match auth_opt {
        Some(a) => {
          if out.contains(a) {
            raise DuplicateOneUseAuthority(a)
          }
          out.push(a)
        }
        None => ()
      }
    }
  }
  out
}

///|
fn elab_check_port_boundary(
  expected : Array[Port],
  actual : Array[Port],
) -> Unit raise VocabError {
  if expected.length() != actual.length() {
    raise BoundaryMismatch(ArityMismatch(expected.length(), actual.length()))
  }
  for i = 0; i < expected.length(); i = i + 1 {
    let l = expected[i]
    let r = actual[i]
    if l.wire != r.wire {
      raise BoundaryMismatch(WireMismatch(i, l.wire, r.wire))
    }
    if l.role != r.role {
      raise BoundaryMismatch(RoleMismatch(i, l.role, r.role))
    }
    if l.suite != r.suite {
      raise BoundaryMismatch(SuiteMismatch(i, l.suite, r.suite))
    }
    if l.domain != r.domain {
      raise BoundaryMismatch(DomainMismatch(i, l.domain, r.domain))
    }
    if l.context != r.context {
      raise BoundaryMismatch(ContextMismatch(i, l.context, r.context))
    }
    if l.use_policy != r.use_policy {
      raise BoundaryMismatch(UsePolicyMismatch(i, l.use_policy, r.use_policy))
    }
    if l.authority_id != r.authority_id {
      raise BoundaryMismatch(AuthorityMismatch(i, l.authority_id, r.authority_id))
    }
  }
}

///|
fn canonical_term_string(term : ProtocolTerm) -> String {
  let enc = CanonicalEncoder::new("term")
  match term {
    Unit => enc.field("op", "Unit")
    Identity(p) => {
      enc.field("op", "Identity")
      enc.field("p", p.canonical_string())
    }
    Step(id, aliases) => {
      enc.field("op", "Step")
      enc.field("id", id)
      enc.list_field("aliases", aliases)
    }
    Convert(id) => {
      enc.field("op", "Convert")
      enc.field("id", id)
    }
    Seq(l, r) => {
      enc.field("op", "Seq")
      enc.field("l", canonical_term_string(l))
      enc.field("r", canonical_term_string(r))
    }
    Tensor(l, r) => {
      enc.field("op", "Tensor")
      enc.field("l", canonical_term_string(l))
      enc.field("r", canonical_term_string(r))
    }
    Swap(a, b) => {
      enc.field("op", "Swap")
      enc.field("a", a.canonical_string())
      enc.field("b", b.canonical_string())
    }
    Copy(p) => {
      enc.field("op", "Copy")
      enc.field("p", p.canonical_string())
    }
    Drop(p) => {
      enc.field("op", "Drop")
      enc.field("p", p.canonical_string())
    }
    Branch(label, a, b) => {
      enc.field("op", "Branch")
      enc.field("label", label)
      enc.field("a", canonical_term_string(a))
      enc.field("b", canonical_term_string(b))
    }
  }
  enc.to_string()
}

///|
fn elaborate_inner(
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
  remaining_depth : Int,
) -> ElabState raise VocabError {
  if remaining_depth <= 0 {
    raise TooDeep(profile.ceiling.max_depth)
  }
  match term {
    Unit =>
      {
        inputs: [],
        outputs: [],
        input_authorities: [],
        declared_effects: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "root",
            outputs: [],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    Identity(p) =>
      {
        inputs: [p],
        outputs: [p],
        input_authorities: elab_derive_one_use_auth_ids([p], None),
        declared_effects: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "root",
            outputs: [p],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    Step(prim_id, aliases) => {
      let decl = match registry.lookup(prim_id) {
        Some(d) => d
        None => raise UnresolvedPrimitive(prim_id)
      }
      if !profile.allows_primitive(prim_id) {
        raise DisallowedPrimitive(prim_id, profile.profile_id)
      }
      if aliases.length() != decl.effect_slots.length() {
        raise EffectArityMismatch(
          prim_id,
          decl.effect_slots.length(),
          aliases.length(),
        )
      }
      let declared : Array[DeclaredEffect] = []
      for i = 0; i < aliases.length(); i = i + 1 {
        declared.push({ alias_name: aliases[i], kind: decl.effect_slots[i] })
      }
      let scope = elab_step_instance_scope(declared)
      let in_auth = elab_derive_one_use_auth_ids(decl.inputs, scope)
      let out_auth = elab_derive_one_use_auth_ids(decl.outputs, scope)
      let consumed : Array[String] = []
      let retired : Array[String] = []
      let transferred : Array[String] = []
      let minted : Array[String] = []
      match decl.kind {
        AuthorizedRetire =>
          for a in in_auth {
            retired.push(a)
          }
        Transfer => {
          for a in out_auth {
            transferred.push(a)
            if !in_auth.contains(a) {
              minted.push(a)
            }
          }
          for a in in_auth {
            if !out_auth.contains(a) {
              consumed.push(a)
            }
          }
        }
        Operation | Consume => {
          for a in in_auth {
            if !out_auth.contains(a) {
              consumed.push(a)
            }
          }
          for a in out_auth {
            if !in_auth.contains(a) {
              minted.push(a)
            }
          }
        }
      }
      let clauses : Array[String] = []
      elab_push_unique_str(clauses, decl.clause_id)
      {
        inputs: decl.inputs.copy(),
        outputs: decl.outputs.copy(),
        input_authorities: in_auth,
        declared_effects: declared,
        clause_ids: clauses,
        terminal_paths: [
          {
            path_id: "step:" + prim_id,
            outputs: decl.outputs.copy(),
            consumed_authorities: consumed,
            retired_authorities: retired,
            transferred_authorities: transferred,
            minted_authorities: minted,
          },
        ],
      }
    }
    Convert(conv_id) => {
      let conv = match profile.lookup_conversion(conv_id) {
        Some(c) => c
        None => raise UndeclaredConversion(conv_id)
      }
      if conv.from.use_policy != conv.to.use_policy {
        raise BoundaryMismatch(
          UsePolicyMismatch(0, conv.from.use_policy, conv.to.use_policy),
        )
      }
      if conv.from.authority_id != conv.to.authority_id {
        raise BoundaryMismatch(
          AuthorityMismatch(0, conv.from.authority_id, conv.to.authority_id),
        )
      }
      let clauses : Array[String] = []
      elab_push_unique_str(clauses, conv.clause_id)
      let in_auth = elab_derive_one_use_auth_ids([conv.from], None)
      let transferred = elab_derive_one_use_auth_ids([conv.to], None)
      {
        inputs: [conv.from],
        outputs: [conv.to],
        input_authorities: in_auth,
        declared_effects: [],
        clause_ids: clauses,
        terminal_paths: [
          {
            path_id: "convert:" + conv_id,
            outputs: [conv.to],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: transferred,
            minted_authorities: [],
          },
        ],
      }
    }
    Swap(a, b) =>
      {
        inputs: [a, b],
        outputs: [b, a],
        input_authorities: elab_derive_one_use_auth_ids([a, b], None),
        declared_effects: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "swap",
            outputs: [b, a],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    Copy(p) => {
      if p.use_policy != Copyable {
        raise ForbiddenCopy(p)
      }
      {
        inputs: [p],
        outputs: [p, p],
        input_authorities: [],
        declared_effects: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "copy",
            outputs: [p, p],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    }
    Drop(p) => {
      if p.use_policy == OneUse {
        raise ForbiddenDrop(p)
      }
      {
        inputs: [p],
        outputs: [],
        input_authorities: [],
        declared_effects: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "drop",
            outputs: [],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    }
    Seq(left, right) => {
      let l = elaborate_inner(left, profile, registry, remaining_depth - 1)
      let r = elaborate_inner(right, profile, registry, remaining_depth - 1)
      for lp in l.terminal_paths {
        elab_check_port_boundary(lp.outputs, r.inputs)
      }
      elab_check_port_boundary(l.outputs, r.inputs)
      let clauses = l.clause_ids.copy()
      for c in r.clause_ids {
        elab_push_unique_str(clauses, c)
      }
      let paths : Array[TerminalPath] = []
      for lp in l.terminal_paths {
        for rp in r.terminal_paths {
          let lp_spent = elab_merge_disjoint_authorities(
            lp.consumed_authorities,
            lp.retired_authorities,
          )
          let rp_spent = elab_merge_disjoint_authorities(
            rp.consumed_authorities,
            rp.retired_authorities,
          )
          let _ = elab_merge_disjoint_authorities(lp_spent, rp_spent)
          let cons = elab_merge_disjoint_authorities(
            lp.consumed_authorities,
            rp.consumed_authorities,
          )
          let ret = elab_merge_disjoint_authorities(
            lp.retired_authorities,
            rp.retired_authorities,
          )
          let minted = elab_merge_disjoint_authorities(
            lp.minted_authorities,
            rp.minted_authorities,
          )
          let xfer = lp.transferred_authorities.copy()
          for a in rp.transferred_authorities {
            elab_push_unique_str(xfer, a)
          }
          paths.push({
            path_id: lp.path_id + ";" + rp.path_id,
            outputs: rp.outputs.copy(),
            consumed_authorities: cons,
            retired_authorities: ret,
            transferred_authorities: xfer,
            minted_authorities: minted,
          })
        }
      }
      {
        inputs: l.inputs,
        outputs: r.outputs,
        input_authorities: l.input_authorities,
        declared_effects: l.declared_effects + r.declared_effects,
        clause_ids: clauses,
        terminal_paths: paths,
      }
    }
    Tensor(left, right) => {
      let l = elaborate_inner(left, profile, registry, remaining_depth - 1)
      let r = elaborate_inner(right, profile, registry, remaining_depth - 1)
      let combined_in_auth = elab_merge_disjoint_authorities(
        l.input_authorities,
        r.input_authorities,
      )
      for le in l.declared_effects {
        for re in r.declared_effects {
          if le.alias_name == re.alias_name {
            match profile.authorizes_shared_resource(le.kind, re.kind) {
              Some(_) => ()
              None =>
                raise ConflictingEffects(
                  le.alias_name,
                  re.alias_name,
                  StateKeyRes("alias:" + le.alias_name),
                )
            }
          }
        }
      }
      let clauses = l.clause_ids.copy()
      for c in r.clause_ids {
        elab_push_unique_str(clauses, c)
      }
      let paths : Array[TerminalPath] = []
      for lp in l.terminal_paths {
        for rp in r.terminal_paths {
          let lp_spent = elab_merge_disjoint_authorities(
            lp.consumed_authorities,
            lp.retired_authorities,
          )
          let rp_spent = elab_merge_disjoint_authorities(
            rp.consumed_authorities,
            rp.retired_authorities,
          )
          let _ = elab_merge_disjoint_authorities(lp_spent, rp_spent)
          let cons = elab_merge_disjoint_authorities(
            lp.consumed_authorities,
            rp.consumed_authorities,
          )
          let ret = elab_merge_disjoint_authorities(
            lp.retired_authorities,
            rp.retired_authorities,
          )
          let minted = elab_merge_disjoint_authorities(
            lp.minted_authorities,
            rp.minted_authorities,
          )
          let xfer = elab_merge_disjoint_authorities(
            lp.transferred_authorities,
            rp.transferred_authorities,
          )
          paths.push({
            path_id: lp.path_id + "||" + rp.path_id,
            outputs: lp.outputs + rp.outputs,
            consumed_authorities: cons,
            retired_authorities: ret,
            transferred_authorities: xfer,
            minted_authorities: minted,
          })
        }
      }
      {
        inputs: l.inputs + r.inputs,
        outputs: l.outputs + r.outputs,
        input_authorities: combined_in_auth,
        declared_effects: l.declared_effects + r.declared_effects,
        clause_ids: clauses,
        terminal_paths: paths,
      }
    }
    Branch(label, arm_a, arm_b) => {
      let a = elaborate_inner(arm_a, profile, registry, remaining_depth - 1)
      let b = elaborate_inner(arm_b, profile, registry, remaining_depth - 1)
      elab_check_port_boundary(a.inputs, b.inputs)
      let clauses = a.clause_ids.copy()
      for c in b.clause_ids {
        elab_push_unique_str(clauses, c)
      }
      let paths : Array[TerminalPath] = []
      for ap in a.terminal_paths {
        paths.push({ ..ap, path_id: label + ".left/" + ap.path_id })
      }
      for bp in b.terminal_paths {
        paths.push({ ..bp, path_id: label + ".right/" + bp.path_id })
      }
      {
        inputs: a.inputs,
        outputs: a.outputs,
        input_authorities: a.input_authorities,
        declared_effects: a.declared_effects + b.declared_effects,
        clause_ids: clauses,
        terminal_paths: paths,
      }
    }
  }
}

///|
/// Elaborate an algebraic protocol term against a pinned `ProtocolProfile` & `PrimitiveRegistry`.
pub fn elaborate(
  protocol_id : String,
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
) -> CheckedProtocol raise VocabError {
  let st = elaborate_inner(term, profile, registry, profile.ceiling.max_depth)
  let profile_digest = profile.digest()
  let registry_digest = registry.digest()
  let enc = CanonicalEncoder::new("checked-protocol")
  enc.field("protocol_id", protocol_id)
  enc.field("profile_id", profile.profile_id)
  enc.field("profile_digest", profile_digest.to_hex())
  enc.field("registry_digest", registry_digest.to_hex())
  enc.field("term", canonical_term_string(term))
  {
    protocol_id,
    profile_id: profile.profile_id,
    profile_revision: profile.revision,
    profile_digest,
    registry_revision: registry.revision,
    registry_digest,
    inputs: st.inputs,
    outputs: st.outputs,
    declared_effects: st.declared_effects,
    clause_ids: st.clause_ids,
    terminal_paths: st.terminal_paths,
    description_digest: enc.digest(),
  }
}

///|
/// Validate terminal-path linear port consumption.
pub fn validate_terminal_use(
  checked : CheckedProtocol,
  allowed_transfers : Array[Port],
) -> Unit raise VocabError {
  if checked.terminal_paths.is_empty() {
    raise InvalidPath("checked protocol has no terminal paths")
  }
  for path in checked.terminal_paths {
    for out_port in path.outputs {
      if out_port.use_policy == OneUse && !allowed_transfers.contains(out_port) {
        raise UnconsumedAuthority(path.path_id, out_port)
      }
    }
  }
}
