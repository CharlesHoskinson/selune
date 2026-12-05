///|
/// Core Cardano Conway domain types, protocol parameters, certificates,
/// CIP-1694 governance structures, ledger/epoch states, CIP-49 ECDSA hook,
/// and exact upstream Haskell `PredicateFailure` constructors (`CLG-001`..`CLG-022`).

///|
pub const PINNED_UPSTREAM_COMMIT : String = "1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0"

///|
#derive(Eq, Debug)
pub(all) enum Network {
  Mainnet
  Testnet
}

///|
#derive(Eq, Debug)
pub(all) struct ProtVer {
  major : Int
  minor : Int
}

///|
pub fn ProtVer::cmp(self : ProtVer, other : ProtVer) -> Int {
  if self.major < other.major {
    -1
  } else if self.major > other.major {
    1
  } else if self.minor < other.minor {
    -1
  } else if self.minor > other.minor {
    1
  } else {
    0
  }
}

///|
/// Conway bootstrap phase (`major == 9`); post-bootstrap Conway is `major >= 10`.
pub fn is_bootstrap_phase(pv : ProtVer) -> Bool {
  pv.major == 9
}

///|
#derive(Eq, Debug)
pub(all) struct ExUnits {
  mem : Int64
  steps : Int64
}

///|
pub fn ExUnits::zero() -> ExUnits {
  { mem: 0L, steps: 0L }
}

///|
pub fn ExUnits::checked_add(self : ExUnits, other : ExUnits) -> ExUnits? {
  match
    (checked_add_coin(self.mem, other.mem), checked_add_coin(self.steps, other.steps)) {
    (Some(m), Some(s)) => Some({ mem: m, steps: s })
    _ => None
  }
}

///|
pub fn ExUnits::le(self : ExUnits, bound : ExUnits) -> Bool {
  self.mem <= bound.mem && self.steps <= bound.steps
}

///|
#derive(Eq, Debug)
pub(all) struct TxIn {
  tx_id : String
  tx_ix : Int
}

///|
pub fn TxIn::cmp(self : TxIn, other : TxIn) -> Int {
  let c = compare_str_lex(self.tx_id, other.tx_id)
  if c != 0 {
    c
  } else if self.tx_ix < other.tx_ix {
    -1
  } else if self.tx_ix > other.tx_ix {
    1
  } else {
    0
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Credential {
  KeyHash(String)
  ScriptHash(String)
}

///|
pub fn Credential::key_str(self : Credential) -> String {
  match self {
    KeyHash(h) => "k:" + h
    ScriptHash(h) => "s:" + h
  }
}

///|
pub fn Credential::is_script(self : Credential) -> Bool {
  match self {
    ScriptHash(_) => true
    KeyHash(_) => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Addr {
  network : Network
  payment_cred : Credential
  stake_cred : Credential?
}

///|
#derive(Eq, Debug)
pub(all) struct AccountAddr {
  network : Network
  cred : Credential
}

///|
#derive(Eq, Debug)
pub(all) enum DatumOption {
  NoDatum
  DatumHash(String)
  InlineDatum(Bytes)
}

///|
/// Explicit Cardano Plutus ledger language version (`8.5`, `8.6`, `8.10`).
#derive(Eq, Debug)
pub(all) enum PlutusLanguage {
  PlutusV1
  PlutusV2
  PlutusV3
}

///|
/// Cardano script-hash language prefix byte (`0x01` = V1, `0x02` = V2, `0x03` = V3).
pub fn PlutusLanguage::tag_byte(self : PlutusLanguage) -> Byte {
  match self {
    PlutusV1 => b'\x01'
    PlutusV2 => b'\x02'
    PlutusV3 => b'\x03'
  }
}

///|
pub fn PlutusLanguage::to_cek_version(self : PlutusLanguage) -> @cek.PlutusVersion {
  match self {
    PlutusV1 => @cek.PlutusVersion::V1
    PlutusV2 => @cek.PlutusVersion::V2
    PlutusV3 => @cek.PlutusVersion::V3
  }
}

///|
pub fn PlutusLanguage::to_script_kind(self : PlutusLanguage) -> ScriptKind {
  match self {
    PlutusV1 => ScriptKind::PlutusV1
    PlutusV2 => ScriptKind::PlutusV2
    PlutusV3 => ScriptKind::PlutusV3
  }
}

///|
pub fn PlutusLanguage::name(self : PlutusLanguage) -> String {
  match self {
    PlutusV1 => "PlutusV1"
    PlutusV2 => "PlutusV2"
    PlutusV3 => "PlutusV3"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ScriptKind {
  NativeScript
  PlutusV1
  PlutusV2
  PlutusV3
}

///|
pub fn ScriptKind::plutus_language(self : ScriptKind) -> PlutusLanguage? {
  match self {
    NativeScript => None
    PlutusV1 => Some(PlutusLanguage::PlutusV1)
    PlutusV2 => Some(PlutusLanguage::PlutusV2)
    PlutusV3 => Some(PlutusLanguage::PlutusV3)
  }
}

///|
/// Purpose-indexed script invocation key (`(ScriptPurpose, index)`, `8.6`, `8-15`).
#derive(Eq, Debug)
pub(all) enum ScriptPurpose {
  Spend(Int)
  Mint(Int)
  Cert(Int)
  Reward(Int)
  Vote(Int)
  Propose(Int)
}

///|
pub fn ScriptPurpose::to_tag(self : ScriptPurpose) -> String {
  match self {
    Spend(i) => "spend:" + i.to_string()
    Mint(i) => "mint:" + i.to_string()
    Cert(i) => "cert:" + i.to_string()
    Reward(i) => "reward:" + i.to_string()
    Vote(i) => "vote:" + i.to_string()
    Propose(i) => "propose:" + i.to_string()
  }
}

///|
fn parse_nonneg_decimal(s : StringView) -> Int? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    let d = c - 48
    if acc > (2147483647 - d) / 10 {
      return None
    }
    acc = acc * 10 + d
  }
  Some(acc)
}

///|
pub fn ScriptPurpose::from_tag(tag : String) -> ScriptPurpose? {
  match tag.strip_prefix("spend:") {
    Some(rest) =>
      match parse_nonneg_decimal(rest) {
        Some(i) => Some(Spend(i))
        None => None
      }
    None =>
      match tag.strip_prefix("mint:") {
        Some(rest) =>
          match parse_nonneg_decimal(rest) {
            Some(i) => Some(Mint(i))
            None => None
          }
        None =>
          match tag.strip_prefix("cert:") {
            Some(rest) =>
              match parse_nonneg_decimal(rest) {
                Some(i) => Some(Cert(i))
                None => None
              }
            None =>
              match tag.strip_prefix("reward:") {
                Some(rest) =>
                  match parse_nonneg_decimal(rest) {
                    Some(i) => Some(Reward(i))
                    None => None
                  }
                None =>
                  match tag.strip_prefix("vote:") {
                    Some(rest) =>
                      match parse_nonneg_decimal(rest) {
                        Some(i) => Some(Vote(i))
                        None => None
                      }
                    None =>
                      match tag.strip_prefix("propose:") {
                        Some(rest) =>
                          match parse_nonneg_decimal(rest) {
                            Some(i) => Some(Propose(i))
                            None => None
                          }
                        None => None
                      }
                  }
              }
          }
      }
  }
}

///|
fn bytes_to_hex_lower_ledger(bs : Bytes) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for b in bs {
    let v = b.to_int() & 0xff
    sb.write_char(digits[v >> 4].to_int().unsafe_to_char())
    sb.write_char(digits[v & 0x0f].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Canonical Cardano language-tagged Plutus script hash:
/// `Blake2b-224(language_prefix_byte || flat_bytes)`, lowercase hex (56 chars).
pub fn compute_plutus_script_hash(
  language : PlutusLanguage,
  flat_bytes : Bytes,
) -> String {
  let tagged = Bytes::makei(flat_bytes.length() + 1, fn(i) {
    if i == 0 { language.tag_byte() } else { flat_bytes[i - 1] }
  })
  bytes_to_hex_lower_ledger(@cek.blake2b_224(tagged))
}

///|
/// Construct a hash-bound, size-metered `ScriptRef` for a FLAT-encoded UPLC Plutus script.
pub fn make_uplc_script_ref(
  language : PlutusLanguage,
  flat_bytes : Bytes,
) -> ScriptRef {
  {
    script_hash: compute_plutus_script_hash(language, flat_bytes),
    kind: language.to_script_kind(),
    size_bytes: flat_bytes.length(),
    program: ScriptHookProgram::UplcCekScript(language~, flat_bytes~),
  }
}

///|
/// Metered phase-2 script-hook programs (`CLG-007`, `OOS-02`).
/// `Cip49VerifyEcdsa(invert=true)` / `Cip49VerifySchnorr(invert=true)` model `not(verify(...))`:
/// - `Err(_)` (malformed pubkey/digest/sig length or off-curve key) ABORTS script (never inverted!).
/// - `Ok(false)` (valid format, invalid/high-S signature) is catchable (`not(false) == true`).
/// `UplcCekScript` carries ONLY explicit `language` and admitted FLAT bytes — NEVER an
/// embedded budget (`8.6`, `8-15`); CPU/mem budgets come strictly from the validated redeemer.
#derive(Eq, Debug)
pub(all) enum ScriptHookProgram {
  AlwaysSucceed
  AlwaysFail
  RequireKeyHash(String)
  Cip49VerifyEcdsa(pubkey~ : Bytes, digest~ : Bytes, sig~ : Bytes, invert~ : Bool)
  Cip49VerifySchnorr(pubkey~ : Bytes, msg~ : Bytes, sig~ : Bytes, invert~ : Bool)
  UplcCekScript(language~ : PlutusLanguage, flat_bytes~ : Bytes)
  WasmMeteredScript(wasm_bytes~ : Bytes, entrypoint~ : String, expected_ret~ : Int)
}

///|
#derive(Eq, Debug)
pub(all) struct ScriptRef {
  script_hash : String
  kind : ScriptKind
  size_bytes : Int
  program : ScriptHookProgram
}

///|
/// Validated ledger execution context binding purpose, dual-dimension ExUnits,
/// optional datum, redeemer Data, ScriptContext Data, and active `PParams` (`8.5`, `8.6`).
#derive(Eq, Debug)
pub(all) struct ScriptEvalContext {
  purpose : ScriptPurpose
  ex_units : ExUnits
  datum : Bytes?
  redeemer_data : @cek.PlutusData
  script_context : @cek.PlutusData
  pp : PParams
}

///|
#derive(Eq, Debug)
pub(all) struct TxOut {
  addr : Addr
  value : Value
  datum : DatumOption
  ref_script : ScriptRef?
}

///|
fn default_schnorr_cip49_fn(
  pubkey : Bytes,
  msg : Bytes,
  sig : Bytes,
) -> Result[Bool, String] {
  match @ecdsa.verify_schnorr_secp256k1(pubkey, msg, sig) {
    @ecdsa.SchnorrVerifyOutcome::Valid => Ok(true)
    @ecdsa.SchnorrVerifyOutcome::InvalidSignature(_) => Ok(false)
    @ecdsa.SchnorrVerifyOutcome::MalformedInputError(detail) =>
      Err("MalformedInputError: " + detail.reason_code())
  }
}

///|
/// Injectable CIP-49 secp256k1 verifier boundary (`CLG-007`, `8-16`) covering BOTH
/// `verifyEcdsaSecp256k1Signature` and `verifySchnorrSecp256k1Signature`.
/// Distinguishes:
/// - `Err(detail)` => `MalformedInputError` (Plutus builtin error aborting script)
/// - `Ok(false)` => valid-format failed verification / high-S / zero component (catchable boolean `false`)
/// - `Ok(true)` => valid signature under strict CIP-49 rules.
pub struct EcdsaCip49Verifier {
  verify_fn : (Bytes, Bytes, Bytes) -> Result[Bool, String]
  verify_schnorr_fn : (Bytes, Bytes, Bytes) -> Result[Bool, String]
}

///|
pub fn EcdsaCip49Verifier::new(
  verify_fn : (Bytes, Bytes, Bytes) -> Result[Bool, String],
  verify_schnorr_fn? : ((Bytes, Bytes, Bytes) -> Result[Bool, String])? = None,
) -> EcdsaCip49Verifier {
  let schnorr_fn = match verify_schnorr_fn {
    Some(f) => f
    None => default_schnorr_cip49_fn
  }
  { verify_fn, verify_schnorr_fn: schnorr_fn }
}

///|
pub fn EcdsaCip49Verifier::verify(
  self : EcdsaCip49Verifier,
  pubkey : Bytes,
  digest : Bytes,
  sig : Bytes,
) -> Result[Bool, String] {
  (self.verify_fn)(pubkey, digest, sig)
}

///|
pub fn EcdsaCip49Verifier::verify_schnorr(
  self : EcdsaCip49Verifier,
  pubkey : Bytes,
  msg : Bytes,
  sig : Bytes,
) -> Result[Bool, String] {
  (self.verify_schnorr_fn)(pubkey, msg, sig)
}

///|
fn be32_to_u256_limbs(b : Bytes, offset : Int) -> (UInt64, UInt64, UInt64, UInt64) {
  let mut w3 : UInt64 = 0UL
  let mut w2 : UInt64 = 0UL
  let mut w1 : UInt64 = 0UL
  let mut w0 : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    w3 = (w3 << 8) | b[offset + i].to_uint64()
    w2 = (w2 << 8) | b[offset + 8 + i].to_uint64()
    w1 = (w1 << 8) | b[offset + 16 + i].to_uint64()
    w0 = (w0 << 8) | b[offset + 24 + i].to_uint64()
  }
  (w3, w2, w1, w0)
}

///|
fn cmp_u256_be(
  a : (UInt64, UInt64, UInt64, UInt64),
  b : (UInt64, UInt64, UInt64, UInt64),
) -> Int {
  if a.0 != b.0 {
    if a.0 < b.0 { -1 } else { 1 }
  } else if a.1 != b.1 {
    if a.1 < b.1 { -1 } else { 1 }
  } else if a.2 != b.2 {
    if a.2 < b.2 { -1 } else { 1 }
  } else if a.3 != b.3 {
    if a.3 < b.3 { -1 } else { 1 }
  } else {
    0
  }
}

///|
fn is_zero_u256(a : (UInt64, UInt64, UInt64, UInt64)) -> Bool {
  a.0 == 0UL && a.1 == 0UL && a.2 == 0UL && a.3 == 0UL
}

///|
/// Strict CIP-49 format & range validator:
/// - Rejects wrong lengths (`pubkey != 33`, `digest != 32`, `sig != 64`), bad SEC 1 compressed prefix
///   (anything other than `0x02` or `0x03`), `x >= p_secp256k1`, or `r >= n` / `s >= n`
///   (per `libsecp256k1` `secp256k1_ecdsa_signature_parse_compact` and Cardano `builtins3.tex`)
///   with `Err("MalformedInputError: ...")`.
/// - Returns `Ok(false)` when `r == 0`, `s == 0`, or `floor(n/2) < s < n` (strict low-S).
/// - Returns `Ok(true)` when format & low-S bounds are valid (caller-supplied cryptographic check runs next).
pub fn validate_cip49_inputs(
  pubkey : Bytes,
  digest : Bytes,
  sig : Bytes,
) -> Result[Bool, String] {
  if pubkey.length() != 33 {
    return Err("MalformedInputError: CIP-49 pubkey must be 33 bytes")
  }
  let prefix = pubkey[0]
  if prefix != b'\x02' && prefix != b'\x03' {
    return Err("MalformedInputError: CIP-49 pubkey must have 0x02/0x03 compressed prefix")
  }
  let x = be32_to_u256_limbs(pubkey, 1)
  // secp256k1 field prime p = 2^256 - 2^32 - 977
  let p_secp = (
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFE_FFFF_FC2FUL,
  )
  if cmp_u256_be(x, p_secp) >= 0 {
    return Err("MalformedInputError: CIP-49 pubkey x >= p")
  }
  if digest.length() != 32 {
    return Err("MalformedInputError: CIP-49 digest must be 32 bytes")
  }
  if sig.length() != 64 {
    return Err("MalformedInputError: CIP-49 signature must be 64 bytes")
  }
  let r = be32_to_u256_limbs(sig, 0)
  let s = be32_to_u256_limbs(sig, 32)
  // secp256k1 order n and floor(n/2)
  let n_secp = (
    0xFFFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFEUL,
    0xBAAE_DCE6_AF48_A03BUL,
    0xBFD2_5E8C_D036_4141UL,
  )
  let half_n = (
    0x7FFF_FFFF_FFFF_FFFFUL,
    0xFFFF_FFFF_FFFF_FFFFUL,
    0x5D57_6E73_57A4_501DUL,
    0xDFE9_2F46_681B_20A0UL,
  )
  if cmp_u256_be(r, n_secp) >= 0 {
    return Err("MalformedInputError: CIP-49 signature r >= n")
  }
  if cmp_u256_be(s, n_secp) >= 0 {
    return Err("MalformedInputError: CIP-49 signature s >= n")
  }
  if is_zero_u256(r) {
    return Ok(false)
  }
  if is_zero_u256(s) || cmp_u256_be(s, half_n) > 0 {
    return Ok(false)
  }
  Ok(true)
}

///|
/// Production CIP-49 verifier wired directly to `libs/crypto_ecdsa::verify_secp256k1_cip49` (`CLG-007`):
/// - `Valid` => `Ok(true)`
/// - `InvalidSignature(_)` => `Ok(false)` (catchable Plutus boolean `false`, e.g. `not(verify(...))`)
/// - `MalformedInputError(_, detail)` => `Err(...)` (Plutus builtin error aborting script).
pub fn real_cip49_verifier() -> EcdsaCip49Verifier {
  EcdsaCip49Verifier::new(
    fn(pubkey, digest, sig) {
      match @ecdsa.verify_secp256k1_cip49_typed(pubkey, digest, sig) {
        @ecdsa.Cip49TypedOutcome::Valid => Ok(true)
        @ecdsa.Cip49TypedOutcome::MalformedInputError(detail) =>
          Err("MalformedInputError: " + detail.reason_code())
        @ecdsa.Cip49TypedOutcome::InvalidSignature(reason) =>
          match reason {
            @ecdsa.EcdsaRejectReason::OutOfRangeComponent =>
              Err("MalformedInputError: OutOfRangeComponent")
            _ => Ok(false)
          }
      }
    },
    verify_schnorr_fn=Some(default_schnorr_cip49_fn),
  )
}

///|
/// Default CIP-49 verifier: delegates to `real_cip49_verifier()` (`@ecdsa.verify_secp256k1_cip49`).
pub fn default_cip49_verifier() -> EcdsaCip49Verifier {
  real_cip49_verifier()
}

///|
/// CIP-1694 governance voting thresholds for DReps.
#derive(Eq, Debug)
pub(all) struct DRepVotingThresholds {
  motion_no_confidence : Rational
  committee_normal : Rational
  committee_no_confidence : Rational
  update_to_constitution : Rational
  hard_fork_initiation : Rational
  pp_network_group : Rational
  pp_economic_group : Rational
  pp_technical_group : Rational
  pp_gov_group : Rational
  treasury_withdrawal : Rational
}

///|
/// CIP-1694 governance voting thresholds for Stake Pool Operators (SPOs).
#derive(Eq, Debug)
pub(all) struct PoolVotingThresholds {
  motion_no_confidence : Rational
  committee_normal : Rational
  committee_no_confidence : Rational
  hard_fork_initiation : Rational
  pp_security_group : Rational
}

///|
/// Conway protocol parameters (`PParams`).
#derive(Eq, Debug)
pub(all) struct PParams {
  network : Network
  min_fee_a : Int64
  min_fee_b : Int64
  min_fee_ref_script_cost_per_byte : Int64
  min_fee_ref_script_tier_size : Int
  min_fee_ref_script_mult_num : UInt64
  min_fee_ref_script_mult_den : UInt64
  max_tx_size : Int
  max_val_size : Int
  max_tx_ex_units : ExUnits
  max_block_ex_units : ExUnits
  max_ref_script_size_per_tx : Int
  max_ref_script_size_per_block : Int
  coins_per_utxo_byte : Int64
  collateral_percentage : UInt64
  max_collateral_inputs : Int
  price_mem_num : UInt64
  price_mem_den : UInt64
  price_step_num : UInt64
  price_step_den : UInt64
  key_deposit : Int64
  pool_deposit : Int64
  pool_max_retire_horizon : Int64
  drep_deposit : Int64
  drep_activity : Int64
  gov_action_deposit : Int64
  gov_action_lifetime : Int64
  committee_min_size : Int
  committee_max_term_length : Int64
  protocol_version : ProtVer
  drep_thresholds : DRepVotingThresholds
  pool_thresholds : PoolVotingThresholds
  cost_models : Array[(PlutusLanguage, @cek.CostModel)]
}

///|
/// Look up the active CEK `CostModel` for `lang` from `PParams` (returns `None` if absent).
pub fn PParams::cost_model_for(
  self : PParams,
  lang : PlutusLanguage,
) -> @cek.CostModel? {
  for entry in self.cost_models {
    if entry.0 == lang {
      return Some(entry.1)
    }
  }
  None
}

///|
/// Build the canonical language-view tag for `ScriptIntegrityHash` directly from the active
/// `PParams::cost_models` for `used_languages` (`8.6`, `8-15`). Fails closed if any used
/// Plutus language has no active cost model in `PParams`.
pub fn PParams::language_view_tag(
  self : PParams,
  used_languages : Array[PlutusLanguage],
) -> Result[String, String] {
  if used_languages.length() == 0 {
    return Ok("PlutusV3-Conway-v1")
  }
  let mut has_v1 = false
  let mut has_v2 = false
  let mut has_v3 = false
  for lang in used_languages {
    match lang {
      PlutusV1 => has_v1 = true
      PlutusV2 => has_v2 = true
      PlutusV3 => has_v3 = true
    }
  }
  if !has_v1 && !has_v2 && has_v3 {
    return match self.cost_model_for(PlutusV3) {
      Some(cm) => Ok(cm.language_view_tag())
      None => Err("missing PlutusV3 cost model in PParams")
    }
  }
  let parts : Array[String] = []
  if has_v1 {
    match self.cost_model_for(PlutusV1) {
      Some(cm) => parts.push(cm.language_view_tag())
      None => return Err("missing PlutusV1 cost model in PParams")
    }
  }
  if has_v2 {
    match self.cost_model_for(PlutusV2) {
      Some(cm) => parts.push(cm.language_view_tag())
      None => return Err("missing PlutusV2 cost model in PParams")
    }
  }
  if has_v3 {
    match self.cost_model_for(PlutusV3) {
      Some(cm) => parts.push(cm.language_view_tag())
      None => return Err("missing PlutusV3 cost model in PParams")
    }
  }
  let sb = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("+")
    }
    sb.write_string(parts[i])
  }
  Ok(sb.to_string())
}

///|
pub fn PParams::default_conway(
  protocol_version? : ProtVer = { major: 10, minor: 0 },
) -> PParams {
  {
    network: Testnet,
    min_fee_a: 44L,
    min_fee_b: 155381L,
    min_fee_ref_script_cost_per_byte: 15L,
    min_fee_ref_script_tier_size: 25600,
    min_fee_ref_script_mult_num: 12UL,
    min_fee_ref_script_mult_den: 10UL,
    max_tx_size: 16384,
    max_val_size: 5000,
    max_tx_ex_units: { mem: 14_000_000L, steps: 10_000_000_000L },
    max_block_ex_units: { mem: 62_000_000L, steps: 20_000_000_000L },
    max_ref_script_size_per_tx: 204800,
    max_ref_script_size_per_block: 204800,
    coins_per_utxo_byte: 4310L,
    collateral_percentage: 150UL,
    max_collateral_inputs: 3,
    price_mem_num: 577UL,
    price_mem_den: 10000UL,
    price_step_num: 721UL,
    price_step_den: 10_000_000UL,
    key_deposit: 2_000_000L,
    pool_deposit: 500_000_000L,
    pool_max_retire_horizon: 18L,
    drep_deposit: 500_000_000L,
    drep_activity: 20L,
    gov_action_deposit: 100_000_000_000L,
    gov_action_lifetime: 6L,
    committee_min_size: 1,
    committee_max_term_length: 146L,
    protocol_version,
    drep_thresholds: {
      motion_no_confidence: { num: 67UL, den: 100UL },
      committee_normal: { num: 67UL, den: 100UL },
      committee_no_confidence: { num: 60UL, den: 100UL },
      update_to_constitution: { num: 75UL, den: 100UL },
      hard_fork_initiation: { num: 60UL, den: 100UL },
      pp_network_group: { num: 67UL, den: 100UL },
      pp_economic_group: { num: 67UL, den: 100UL },
      pp_technical_group: { num: 67UL, den: 100UL },
      pp_gov_group: { num: 75UL, den: 100UL },
      treasury_withdrawal: { num: 67UL, den: 100UL },
    },
    pool_thresholds: {
      motion_no_confidence: { num: 51UL, den: 100UL },
      committee_normal: { num: 51UL, den: 100UL },
      committee_no_confidence: { num: 51UL, den: 100UL },
      hard_fork_initiation: { num: 51UL, den: 100UL },
      pp_security_group: { num: 51UL, den: 100UL },
    },
    cost_models: [
      (PlutusV1, @cek.CostModel::for_version(@cek.PlutusVersion::V1)),
      (PlutusV2, @cek.CostModel::for_version(@cek.PlutusVersion::V2)),
      (PlutusV3, @cek.CostModel::for_version(@cek.PlutusVersion::V3)),
    ],
  }
}

///|
/// Protocol parameter update delta carried by `ParameterChange` governance action.
#derive(Eq, Debug)
pub(all) struct PParamsUpdate {
  min_fee_a : Int64?
  min_fee_b : Int64?
  key_deposit : Int64?
  drep_deposit : Int64?
  gov_action_deposit : Int64?
  committee_min_size : Int?
  max_tx_size : Int?
  security_relevant : Bool
}

///|
pub fn PParamsUpdate::empty() -> PParamsUpdate {
  {
    min_fee_a: None,
    min_fee_b: None,
    key_deposit: None,
    drep_deposit: None,
    gov_action_deposit: None,
    committee_min_size: None,
    max_tx_size: None,
    security_relevant: false,
  }
}

///|
pub fn apply_pparams_update(pp : PParams, upd : PParamsUpdate) -> PParams {
  {
    ..pp,
    min_fee_a: match upd.min_fee_a { Some(v) => v; None => pp.min_fee_a },
    min_fee_b: match upd.min_fee_b { Some(v) => v; None => pp.min_fee_b },
    key_deposit: match upd.key_deposit { Some(v) => v; None => pp.key_deposit },
    drep_deposit: match upd.drep_deposit { Some(v) => v; None => pp.drep_deposit },
    gov_action_deposit: match upd.gov_action_deposit {
      Some(v) => v
      None => pp.gov_action_deposit
    },
    committee_min_size: match upd.committee_min_size {
      Some(v) => v
      None => pp.committee_min_size
    },
    max_tx_size: match upd.max_tx_size { Some(v) => v; None => pp.max_tx_size },
  }
}

///|
/// DRep delegation targets (credential DRep or CIP-1694 predefined voting options).
#derive(Eq, Debug)
pub(all) enum DRep {
  DRepCredential(Credential)
  DRepAlwaysAbstain
  DRepAlwaysNoConfidence
}

///|
/// Conway certificates (`CERTS -> CERT -> DELEG | POOL | GOVCERT`).
#derive(Eq, Debug)
pub(all) enum TxCert {
  RegStake(cred~ : Credential, deposit~ : Int64)
  UnRegStake(cred~ : Credential, refund~ : Int64)
  DelegateStake(cred~ : Credential, pool_id~ : String)
  DelegateVote(cred~ : Credential, drep~ : DRep)
  RegPool(pool_id~ : String, reward_account~ : AccountAddr, deposit~ : Int64)
  RetirePool(pool_id~ : String, retire_epoch~ : Int64)
  RegDRep(cred~ : Credential, deposit~ : Int64, anchor~ : String)
  UnRegDRep(cred~ : Credential, refund~ : Int64)
  UpdateDRep(cred~ : Credential, anchor~ : String)
  AuthCommitteeHotKey(cold_cred~ : Credential, hot_cred~ : Credential)
  ResignCommitteeColdKey(cold_cred~ : Credential, anchor~ : String)
}

///|
/// CIP-1694 governance action identifier `(tx_id, action_index)`.
#derive(Eq, Debug)
pub(all) struct GovActionId {
  tx_id : String
  action_index : Int
}

///|
pub fn GovActionId::key_str(self : GovActionId) -> String {
  self.tx_id + "#" + self.action_index.to_string()
}

///|
/// Per-purpose governance lineage roots (`PrevGovActionIds`).
#derive(Eq, Debug)
pub(all) struct PrevGovActionIds {
  pparam_update : GovActionId?
  hard_fork : GovActionId?
  committee : GovActionId?
  constitution : GovActionId?
}

///|
pub fn PrevGovActionIds::empty() -> PrevGovActionIds {
  {
    pparam_update: None,
    hard_fork: None,
    committee: None,
    constitution: None,
  }
}

///|
/// Enacted Constitution with optional guardrails script hash (`CLG-014`).
#derive(Eq, Debug)
pub(all) struct Constitution {
  anchor : String
  guardrails_script_hash : String?
}

///|
/// Constitutional Committee enacted state (cold credential -> expiration epoch, plus rational threshold).
#derive(Eq, Debug)
pub(all) struct Committee {
  members : Array[(Credential, Int64)]
  threshold : Rational
}

///|
/// All seven CIP-1694 governance actions (`CLG-017`).
#derive(Eq, Debug)
pub(all) enum GovAction {
  ParameterChange(prev~ : GovActionId?, update~ : PParamsUpdate, guardrails~ : String?)
  HardForkInitiation(prev~ : GovActionId?, prot_ver~ : ProtVer)
  TreasuryWithdrawals(withdrawals~ : Array[(AccountAddr, Int64)], guardrails~ : String?)
  NoConfidence(prev~ : GovActionId?)
  UpdateCommittee(
    prev~ : GovActionId?,
    removed~ : Array[Credential],
    added~ : Array[(Credential, Int64)],
    threshold~ : Rational,
  )
  NewConstitution(prev~ : GovActionId?, constitution~ : Constitution)
  InfoAction
}

///|
/// Exact Conway 7-action ratification priority order (`qa-3roles.md #4`):
/// `NoConfidence (0) > UpdateCommittee (1) > NewConstitution (2) > HardForkInitiation (3) > ParameterChange (4) > TreasuryWithdrawals (5) > InfoAction (6)`.
pub fn gov_action_priority(action : GovAction) -> Int {
  match action {
    NoConfidence(..) => 0
    UpdateCommittee(..) => 1
    NewConstitution(..) => 2
    HardForkInitiation(..) => 3
    ParameterChange(..) => 4
    TreasuryWithdrawals(..) => 5
    InfoAction => 6
  }
}

///|
/// Delaying actions per `Ratify.hs` (`CLG-016`):
/// `NoConfidence`, `HardForkInitiation`, `UpdateCommittee`, `NewConstitution`.
pub fn is_delaying_action(action : GovAction) -> Bool {
  match action {
    NoConfidence(..) | HardForkInitiation(..) | UpdateCommittee(..) | NewConstitution(..) =>
      true
    ParameterChange(..) | TreasuryWithdrawals(..) | InfoAction => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ProposalProcedure {
  deposit : Int64
  return_addr : AccountAddr
  gov_action : GovAction
  anchor : String
}

///|
#derive(Eq, Debug)
pub(all) enum Voter {
  CommitteeVoter(Credential)
  DRepVoter(Credential)
  StakePoolVoter(String)
}

///|
#derive(Eq, Debug)
pub(all) enum Vote {
  VoteNo
  VoteYes
  Abstain
}

///|
#derive(Eq, Debug)
pub(all) struct VotingProcedure {
  voter : Voter
  action_id : GovActionId
  vote : Vote
}

///|
/// Live governance action state inside `ProposalsState` (`OMap` preserving insertion order!).
#derive(Eq, Debug)
pub(all) struct GovActionState {
  id : GovActionId
  committee_votes : Array[(Credential, Vote)]
  drep_votes : Array[(Credential, Vote)]
  spo_votes : Array[(String, Vote)]
  proposal : ProposalProcedure
  proposed_in : Int64
  expires_after : Int64
}

///|
/// Ordered proposal forest preserving exact `OMap` insertion order (`proposals` array).
#derive(Eq, Debug)
pub(all) struct ProposalsState {
  roots : PrevGovActionIds
  proposals : Array[GovActionState]
}

///|
pub fn ProposalsState::empty() -> ProposalsState {
  { roots: PrevGovActionIds::empty(), proposals: [] }
}

///|
#derive(Eq, Debug)
pub(all) struct EnactState {
  committee : Committee?
  constitution : Constitution
  cur_pparams : PParams
  prev_pparams : PParams
  treasury : Int64
  withdrawals : Array[(Credential, Int64)]
  prev_gov_action_ids : PrevGovActionIds
}

///|
#derive(Eq, Debug)
pub(all) struct RatifyState {
  enact_state : EnactState
  enacted : Array[GovActionState]
  expired : Array[GovActionId]
  delayed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct GovState {
  proposals : ProposalsState
  committee : Committee?
  constitution : Constitution
  cur_pparams : PParams
  prev_pparams : PParams
  enact_state : EnactState
}

///|
#derive(Eq, Debug)
pub(all) struct AccountState {
  balance : Int64
  deposit : Int64
  pool_deleg : String?
  drep_deleg : DRep?
}

///|
#derive(Eq, Debug)
pub(all) struct DState {
  accounts : Array[(Credential, AccountState)]
}

///|
#derive(Eq, Debug)
pub(all) struct PoolState {
  pool_id : String
  reward_account : AccountAddr
  deposit : Int64
  retire_epoch : Int64?
  stake_override : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct PState {
  pools : Array[PoolState]
}

///|
#derive(Eq, Debug)
pub(all) struct DRepState {
  expiry : Int64
  anchor : String
  deposit : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum CommitteeMemberState {
  CommitteeHotCredential(Credential)
  CommitteeMemberResigned(String)
}

///|
#derive(Eq, Debug)
pub(all) struct CommitteeState {
  creds : Array[(Credential, CommitteeMemberState)]
}

///|
#derive(Eq, Debug)
pub(all) struct VState {
  dreps : Array[(Credential, DRepState)]
  committee_state : CommitteeState
  num_dormant_epochs : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct CertState {
  vstate : VState
  pstate : PState
  dstate : DState
}

///|
pub fn CertState::empty() -> CertState {
  {
    vstate: {
      dreps: [],
      committee_state: { creds: [] },
      num_dormant_epochs: 0L,
    },
    pstate: { pools: [] },
    dstate: { accounts: [] },
  }
}

///|
#derive(Eq, Debug)
pub(all) struct UTxOEntry {
  tx_in : TxIn
  tx_out : TxOut
}

///|
#derive(Eq, Debug)
pub(all) struct UTxOState {
  utxos : Array[UTxOEntry]
  deposited : Int64
  fees : Int64
  gov_state : GovState
  donation : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct ChainAccountState {
  treasury : Int64
  reserves : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct LedgerState {
  utxo_state : UTxOState
  cert_state : CertState
}

///|
#derive(Eq, Debug)
pub(all) struct SnapShot {
  epoch : Int64
  pool_stakes : Array[(String, Int64)]
  drep_stakes : Array[(DRep, Int64)]
}

///|
#derive(Eq, Debug)
pub(all) struct EpochState {
  epoch : Int64
  chain_account_state : ChainAccountState
  ledger_state : LedgerState
  snapshots : Array[SnapShot]
}

///|
/// Transaction body (`TxBody`).
#derive(Eq, Debug)
pub(all) struct TxBody {
  inputs : Array[TxIn]
  collateral_inputs : Array[TxIn]
  reference_inputs : Array[TxIn]
  outputs : Array[TxOut]
  collateral_return : TxOut?
  total_collateral : Int64?
  certs : Array[TxCert]
  withdrawals : Array[(AccountAddr, Int64)]
  fee : Int64
  validity_start : Int64?
  validity_end : Int64?
  mint : MultiAsset
  script_integrity_hash : String?
  aux_data_hash : String?
  req_signer_hashes : Array[String]
  network_id : Network?
  voting_procedures : Array[VotingProcedure]
  proposal_procedures : Array[ProposalProcedure]
  current_treasury_value : Int64?
  treasury_donation : Int64
}

///|
pub fn TxBody::empty() -> TxBody {
  {
    inputs: [],
    collateral_inputs: [],
    reference_inputs: [],
    outputs: [],
    collateral_return: None,
    total_collateral: None,
    certs: [],
    withdrawals: [],
    fee: 0L,
    validity_start: None,
    validity_end: None,
    mint: MultiAsset::empty(),
    script_integrity_hash: None,
    aux_data_hash: None,
    req_signer_hashes: [],
    network_id: None,
    voting_procedures: [],
    proposal_procedures: [],
    current_treasury_value: None,
    treasury_donation: 0L,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct VKeyWitness {
  key_hash : String
  ed25519_pubkey : Bytes?
  ed25519_sig : Bytes?
}

///|
#derive(Eq, Debug)
pub(all) struct Redeemer {
  purpose : String
  script_hash : String
  ex_units : ExUnits
}

///|
#derive(Eq, Debug)
pub(all) struct TxWitnessSet {
  vkey_witnesses : Array[VKeyWitness]
  scripts : Array[ScriptRef]
  datums : Array[(String, Bytes)]
  redeemers : Array[Redeemer]
}

///|
pub fn TxWitnessSet::empty() -> TxWitnessSet {
  { vkey_witnesses: [], scripts: [], datums: [], redeemers: [] }
}

///|
#derive(Eq, Debug)
pub(all) struct ConwayTx {
  body : TxBody
  witnesses : TxWitnessSet
  is_phase2_valid : Bool
  aux_data : Bytes?
}

///|
#derive(Eq, Debug)
pub(all) struct BlockBodyLimits {
  txs_size : Int
  ex_units : ExUnits
  ref_scripts_size : Int
}

///|
pub fn BlockBodyLimits::zero() -> BlockBodyLimits {
  { txs_size: 0, ex_units: ExUnits::zero(), ref_scripts_size: 0 }
}

///|
#derive(Eq, Debug)
pub(all) struct ConwayBlock {
  slot : Int64
  epoch : Int64
  header_prot_ver : ProtVer
  declared_body_size : Int
  declared_body_hash : String
  txs : Array[ConwayTx]
}

///|
/// Ledger events emitted by `UTXOS` / `EPOCH`.
#derive(Eq, Debug)
pub(all) enum ConwayEvent {
  SuccessfulPlutusScriptsEvent(Array[String])
  FailedPlutusScriptsEvent(Array[String])
  EpochRatifiedEvent(Array[GovActionId])
  EpochExpiredEvent(Array[GovActionId])
  PoolReapRefundEvent(String, Int64)
}

///|
/// Exact upstream Haskell Conway `PredicateFailure` types (`rules/*.hs`).

///|
#derive(Eq, Debug)
pub(all) enum ConwayUtxosPredFailure {
  ValidationTagMismatch(is_valid~ : Bool, reason~ : String)
  CollectErrors(Array[String])
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayUtxoPredFailure {
  UtxosFailure(ConwayUtxosPredFailure)
  InputSetEmptyUTxO
  BadInputsUTxO(Array[TxIn])
  OutsideValidityIntervalUTxO(slot~ : Int64, start~ : Int64?, end~ : Int64?)
  MaxTxSizeUTxO(actual~ : Int, max~ : Int)
  FeeTooSmallUTxO(min_fee~ : Int64, supplied~ : Int64)
  ValueNotConservedUTxO(detail~ : String)
  WrongNetwork(expected~ : Network, actual~ : Network)
  WrongNetworkWithdrawal(expected~ : Network, actual~ : Network)
  WrongNetworkInTxBody(expected~ : Network, actual~ : Network)
  BabbageOutputTooSmallUTxO(output_ix~ : Int, min_coin~ : Int64, actual_coin~ : Int64)
  OutputTooBigUTxO(output_ix~ : Int, actual_size~ : Int, max_size~ : Int)
  InsufficientCollateral(net_collateral~ : Int64, required_min~ : Int64)
  ScriptsNotPaidUTxO(Array[TxIn])
  ExUnitsTooBigUTxO(actual~ : ExUnits, max~ : ExUnits)
  CollateralContainsNonADA(String)
  TooManyCollateralInputs(actual~ : Int, max~ : Int)
  NoCollateralInputs
  IncorrectTotalCollateralField(declared~ : Int64, actual~ : Int64)
  BabbageNonDisjointRefInputs(Array[TxIn])
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayUtxowPredFailure {
  UtxoFailure(ConwayUtxoPredFailure)
  InvalidWitnessesUTXOW(Array[String])
  MissingVKeyWitnessesUTXOW(Array[String])
  MissingScriptWitnessesUTXOW(Array[String])
  ScriptWitnessNotValidatingUTXOW(Array[String])
  MissingTxBodyMetadataHash(String)
  MissingTxMetadata(String)
  ConflictingMetadataHash(expected~ : String, actual~ : String)
  InvalidMetadata
  ExtraneousScriptWitnessesUTXOW(Array[String])
  MissingRedeemers(Array[String])
  ExtraRedeemers(Array[String])
  MissingRequiredDatums(Array[String])
  NotAllowedSupplementalDatums(Array[String])
  UnspendableUTxONoDatumHash(Array[TxIn])
  PPViewHashesDontMatch(expected~ : String?, actual~ : String?)
  ScriptIntegrityHashMismatch(expected~ : String?, actual~ : String?)
  MalformedScriptWitnesses(Array[String])
  MalformedReferenceScripts(Array[String])
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayDelegPredFailure {
  IncorrectDepositDELEG(Int64)
  DelegAccountAlreadyRegistered(Credential)
  StakeKeyNotRegisteredDELEG(Credential)
  StakeKeyHasNonZeroAccountBalanceDELEG(Int64)
  DelegateeDRepNotRegisteredDELEG(Credential)
  DelegateeStakePoolNotRegisteredDELEG(String)
  DepositIncorrectDELEG(supplied~ : Int64, expected~ : Int64)
  RefundIncorrectDELEG(supplied~ : Int64, expected~ : Int64)
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayPoolPredFailure {
  StakePoolNotRegisteredOnKeyPOOL(String)
  StakePoolRetirementWrongEpochPOOL(retire~ : Int64, current~ : Int64, max~ : Int64)
  IncorrectPoolDepositPOOL(supplied~ : Int64, expected~ : Int64)
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayGovCertPredFailure {
  ConwayDRepAlreadyRegistered(Credential)
  ConwayDRepNotRegistered(Credential)
  ConwayDRepIncorrectDeposit(supplied~ : Int64, expected~ : Int64)
  ConwayDRepIncorrectRefund(supplied~ : Int64, expected~ : Int64)
  ConwayCommitteeHasPreviouslyResigned(Credential)
  ConwayCommitteeIsUnknown(Credential)
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayCertPredFailure {
  DelegFailure(ConwayDelegPredFailure)
  PoolFailure(ConwayPoolPredFailure)
  GovCertFailure(ConwayGovCertPredFailure)
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayCertsPredFailure {
  CertFailure(ConwayCertPredFailure)
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayGovPredFailure {
  GovActionsDoNotExist(Array[GovActionId])
  MalformedProposal(String)
  ProposalProcedureNetworkIdMismatch(AccountAddr, Network)
  TreasuryWithdrawalsNetworkIdMismatch(Array[AccountAddr], Network)
  ProposalDepositIncorrect(supplied~ : Int64, expected~ : Int64)
  DisallowedVoters(Array[(Voter, GovActionId)])
  ConflictingCommitteeUpdate(Array[Credential])
  ExpirationEpochTooSmall(Array[(Credential, Int64)])
  InvalidPrevGovActionId(GovActionId?)
  VotingOnExpiredGovAction(Array[(Voter, GovActionId)])
  ProposalCantFollow(prev_ver~ : ProtVer, next_ver~ : ProtVer)
  InvalidGuardrailsScriptHash(supplied~ : String?, expected~ : String?)
  DisallowedProposalDuringBootstrap(String)
  DisallowedVotesDuringBootstrap(Array[(Voter, GovActionId)])
  VotersDoNotExist(Array[Voter])
  ZeroTreasuryWithdrawals
  ProposalReturnAccountDoesNotExist(AccountAddr)
  TreasuryWithdrawalReturnAccountsDoNotExist(Array[AccountAddr])
  UnelectedCommitteeVoters(Array[Credential])
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayLedgerPredFailure {
  ConwayUtxowFailure(ConwayUtxowPredFailure)
  ConwayCertsFailure(ConwayCertsPredFailure)
  ConwayGovFailure(ConwayGovPredFailure)
  ConwayWdrlNotDelegatedToDRep(Array[Credential])
  ConwayTreasuryValueMismatch(declared~ : Int64, actual~ : Int64)
  ConwayTxRefScriptsSizeTooBig(actual~ : Int, max~ : Int)
  ConwayWithdrawalsMissingAccounts(Array[AccountAddr])
  ConwayIncompleteWithdrawals(Array[(AccountAddr, Int64, Int64)])
}

///|
#derive(Eq, Debug)
pub(all) enum ConwayBbodyPredFailure {
  WrongBlockBodySizeBBODY(declared~ : Int, actual~ : Int)
  InvalidBodyHashBBODY(declared~ : String, actual~ : String)
  LedgersFailure(tx_index~ : Int, failure~ : ConwayLedgerPredFailure)
  TooManyExUnits(actual~ : ExUnits, max~ : ExUnits)
  BodyRefScriptsSizeTooBig(actual~ : Int, max~ : Int)
  HeaderProtVerTooHigh(header_major~ : Int, ledger_major~ : Int)
}
