///|
/// Silverfire v1.0.0 Q11 Contract Model, Propositional Witnesses (`Q11-01`..`Q11-06`),
/// E4/E5 Release Path Linker & Link Receipt Validator (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`),
/// and Statement-Module Proof-Import Isolation (`Q11-23`)
/// (`hoskinson/agentic_mars/src/checker`).
///
/// Every witness, provenance, joint-GIVEN, E4/E5 verdict precedence, weakest-level,
/// caller-level preservation, contract-digest gate, module-isolation, and
/// SoundnessRecord release-gate decision is directly governed by the dual-prelude
/// `moon prove` kernels in `hoskinson/agentic_mars/src/checker/proofs/q11_kernel.mbt`
/// and `hoskinson/agentic_evidence/proofs/kernel.mbt` (`WD-SF-007`, `WD-SF-008`).

///|
pub const Q11_LINK_GRAPH_SCHEMA_V1 : String = "silverfire-release-link-graph/1"

///|
pub const Q11_WITNESS_KIND_ITEM : String = "item-witness"

///|
pub const Q11_WITNESS_KIND_JOINT_GIVEN : String = "joint-given-witness"

///|
pub const Q11_EVIDENCE_KIND_ROW_PROOF : String = "row-proof-evidence"

///|
pub const Q11_DISCHARGE_KIND_FOREIGN : String = "foreign-contract-discharge"

///|
fn q11_trim(s : String) -> String {
  s.trim().to_owned()
}

///|
fn q11_is_hex64(s : String) -> Bool {
  @ev.is_raw_sha256_hex(s)
}

///|
fn q11_to_ev_level(lvl : EvidenceLevel) -> @ev.EvidenceLevel {
  match lvl {
    L0 => @ev.L0
    L1 => @ev.L1
    L2 => @ev.L2
    L3 => @ev.L3
  }
}

///|
fn q11_ev_level_to_local(lvl : @ev.EvidenceLevel) -> EvidenceLevel {
  match lvl {
    @ev.L0 => L0
    @ev.L1 => L1
    @ev.L2 => L2
    @ev.L3 => L3
  }
}

///|
fn q11_ev_status_to_local(v : @ev.EvidenceStatus) -> EvidenceVerdict {
  match v {
    @ev.Proved => Proved
    @ev.Passed => Passed
    @ev.Failed => Failed
    @ev.Disproved => Disproved
    @ev.Counterexample => Counterexample
    @ev.Timeout => Timeout
    @ev.Unknown => Unknown
    @ev.Unsupported => Unsupported
    @ev.Cancelled => Cancelled
    @ev.ToolError => ToolError
  }
}

///|
fn q11_to_ev_status(v : EvidenceVerdict) -> @ev.EvidenceStatus {
  match v {
    Proved => @ev.Proved
    Passed => @ev.Passed
    Failed => @ev.Failed
    Disproved => @ev.Disproved
    Counterexample => @ev.Counterexample
    Timeout => @ev.Timeout
    Unknown => @ev.Unknown
    Unsupported => @ev.Unsupported
    Cancelled => @ev.Cancelled
    ToolError => @ev.ToolError
  }
}

///|
fn q11_verdict_from_code(code : Int) -> EvidenceVerdict {
  match code {
    0 => Proved
    1 => Passed
    2 => Failed
    3 => Disproved
    4 => Counterexample
    5 => Timeout
    6 => Unknown
    7 => Unsupported
    8 => Cancelled
    _ => ToolError
  }
}

///|
fn q11_ext_string(exts : Array[@ev.ExtensionSlot], key : String) -> String? {
  for e in exts {
    if e.key == key {
      match e.value {
        @ev.ExtString(s) => return Some(s)
        _ => return None
      }
    }
  }
  None
}

///|
fn q11_ext_bool(exts : Array[@ev.ExtensionSlot], key : String) -> Bool? {
  for e in exts {
    if e.key == key {
      match e.value {
        @ev.ExtBool(b) => return Some(b)
        _ => return None
      }
    }
  }
  None
}

///|
fn q11_ext_string_array(
  exts : Array[@ev.ExtensionSlot],
  key : String,
) -> Array[String]? {
  for e in exts {
    if e.key == key {
      match e.value {
        @ev.ExtStringArray(arr) => return Some(arr)
        _ => return None
      }
    }
  }
  None
}

///|
fn q11_str_array_exact_eq(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn q11_compute_canonical_graph_sha256(req : ReleaseLinkRequest) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("domain=silverfire-release-link-graph-canonical/1\n")
  sb.write_string("target=")
  sb.write_string(req.release_target)
  sb.write_char('\n')
  if q11_trim(req.graph_source_sha256) != "" {
    sb.write_string("source_sha256=")
    sb.write_string(q11_trim(req.graph_source_sha256))
    sb.write_char('\n')
  }
  let row_lines : Array[String] = []
  for r in req.rows {
    let rb = StringBuilder(capacity=160)
    rb.write_string(r.id)
    rb.write_char('|')
    rb.write_string(q11_trim(r.symbol_name))
    rb.write_char('|')
    rb.write_string(q11_trim(r.contract_digest))
    rb.write_char('|')
    rb.write_string(if r.is_foreign_contract { "fc1" } else { "fc0" })
    rb.write_char('|')
    rb.write_string(if r.is_named_assumption { "na1" } else { "na0" })
    rb.write_char('|')
    rb.write_string(q11_trim(r.proposition))
    rb.write_char('|')
    rb.write_string(@ev.json_string_array(r.plain_uses))
    rb.write_char('|')
    rb.write_string(@ev.json_string_array(r.given))
    for g in r.uses_any {
      rb.write_string("|ua:")
      rb.write_string(@ev.json_string_array(g.members))
      rb.write_char(':')
      rb.write_string(g.selected_member.unwrap_or(""))
    }
    row_lines.push(rb.to_string())
  }
  let sorted_rows = @ev.sort_strings_lex(row_lines, dedup=false)
  for ln in sorted_rows {
    sb.write_string("row=")
    sb.write_string(ln)
    sb.write_char('\n')
  }
  let exp_lines : Array[String] = []
  for e in req.expected_contract_digests {
    exp_lines.push(q11_trim(e.symbol_name) + "=" + q11_trim(e.expected_digest))
  }
  for ln in @ev.sort_strings_lex(exp_lines, dedup=false) {
    sb.write_string("exp=")
    sb.write_string(ln)
    sb.write_char('\n')
  }
  for a in @ev.sort_strings_lex(req.authorized_named_assumptions, dedup=true) {
    sb.write_string("auth=")
    sb.write_string(a)
    sb.write_char('\n')
  }
  @ev.sha256_utf8_hex(sb.to_string())
}

///|
/// Compute the shared Stage-2 / MARS canonical release-link graph SHA-256
/// (`W3-03`, raw 64-hex string, domain `silverfire-stage2-release-link-graph/1`).
/// Byte-for-byte identical to the coordinator Stage-2 verifier formula.
pub fn compute_q11_stage2_graph_sha256(req : ReleaseLinkRequest) -> String {
  let node_lines : Array[String] = []
  for r in req.rows {
    let plain_sorted = @ev.sort_strings_lex(r.plain_uses, dedup=false)
    let plain_json = @ev.json_string_array(plain_sorted)
    let grp_encoded : Array[String] = []
    for g in r.uses_any {
      let g_sorted = @ev.sort_strings_lex(g.members, dedup=false)
      grp_encoded.push(@ev.json_string_array(g_sorted))
    }
    let grp_sorted = @ev.sort_strings_lex(grp_encoded, dedup=false)
    let grp_json = @ev.json_string_array(grp_sorted)
    let nb = StringBuilder(capacity=160)
    nb.write_string("node=")
    nb.write_string(r.id)
    nb.write_char('|')
    nb.write_string(q11_trim(r.contract_digest))
    nb.write_char('|')
    nb.write_string(if r.is_foreign_contract { "fc1" } else { "fc0" })
    nb.write_char('|')
    nb.write_string(if r.is_named_assumption { "na1" } else { "na0" })
    nb.write_char('|')
    nb.write_string(plain_json)
    nb.write_char('|')
    nb.write_string(grp_json)
    node_lines.push(nb.to_string())
  }
  let sorted_nodes = @ev.sort_strings_lex(node_lines, dedup=false)
  let sb = StringBuilder(capacity=512)
  sb.write_string("domain=silverfire-stage2-release-link-graph/1\n")
  sb.write_string("target=")
  sb.write_string(req.release_target)
  sb.write_char('\n')
  for ln in sorted_nodes {
    sb.write_string(ln)
    sb.write_char('\n')
  }
  @ev.sha256_utf8_hex(sb.to_string())
}

///|
/// Compute canonical sorted `<row_id>=<contract_digest>` entries for every row
/// with a non-empty `contract_digest` (`W3-03`, shared with Stage-2 coordinator).
pub fn compute_q11_row_contract_digests(
  rows : Array[ReleaseLinkRow],
) -> Array[String] {
  let pairs : Array[String] = []
  for r in rows {
    let d = q11_trim(r.contract_digest)
    if d != "" {
      pairs.push(r.id + "=" + d)
    }
  }
  @ev.sort_strings_lex(pairs, dedup=false)
}

///|
fn q11_join_path_nodes(nodes : Array[String]) -> String {
  let sb = StringBuilder(capacity=64)
  for i = 0; i < nodes.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("->")
    }
    sb.write_string(nodes[i])
  }
  sb.to_string()
}

///|
fn q11_copy_strings(xs : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    out.push(x)
  }
  out
}

///|
/// Closed Q11-05 witness Receipt provenance enum (`prototype-runtime` | `formal-inhabitation`).
#derive(Eq, Debug)
pub(all) enum WitnessProvenance {
  PrototypeRuntime
  FormalInhabitation
}

///|
pub fn WitnessProvenance::as_str(self : WitnessProvenance) -> String {
  match self {
    PrototypeRuntime => "prototype-runtime"
    FormalInhabitation => "formal-inhabitation"
  }
}

///|
pub fn WitnessProvenance::code(self : WitnessProvenance) -> Int {
  match self {
    PrototypeRuntime => 0
    FormalInhabitation => 1
  }
}

///|
pub fn WitnessProvenance::parse(raw : String) -> WitnessProvenance? {
  let code = match raw {
    "prototype-runtime" => 0
    "formal-inhabitation" => 1
    _ => -1
  }
  if !@proofs.q11_witness_provenance_valid(code) {
    return None
  }
  if code == 0 {
    Some(PrototypeRuntime)
  } else {
    Some(FormalInhabitation)
  }
}

///|
/// Item categories for propositional witness enforcement (`Q11-01`..`Q11-04`).
#derive(Eq, Debug)
pub(all) enum WitnessItemKind {
  AssumedProgramValueProp
  ForeignContractItem
  ProofAxiomatizedItem
  TrustCatalogFlagRow
  HardnessOrHardwareAssumption
}

///|
pub fn WitnessItemKind::code(self : WitnessItemKind) -> Int {
  match self {
    AssumedProgramValueProp => 0
    ForeignContractItem => 1
    ProofAxiomatizedItem => 2
    TrustCatalogFlagRow => 3
    HardnessOrHardwareAssumption => 4
  }
}

///|
pub fn WitnessItemKind::as_str(self : WitnessItemKind) -> String {
  match self {
    AssumedProgramValueProp => "assumed-program-value-prop"
    ForeignContractItem => "foreign-contract"
    ProofAxiomatizedItem => "proof-axiomatized"
    TrustCatalogFlagRow => "trust-catalog-flag"
    HardnessOrHardwareAssumption => "hardness-or-hardware-assumption"
  }
}

///|
pub fn WitnessItemKind::parse(raw : String) -> WitnessItemKind? {
  match raw {
    "assumed-program-value-prop" => Some(AssumedProgramValueProp)
    "foreign-contract" => Some(ForeignContractItem)
    "proof-axiomatized" => Some(ProofAxiomatizedItem)
    "trust-catalog-flag" => Some(TrustCatalogFlagRow)
    "hardness-or-hardware-assumption" => Some(HardnessOrHardwareAssumption)
    _ => None
  }
}

///|
/// Structured concrete value domain for deterministic propositional witness
/// evaluation (`W3-02`, `Q11-01`..`Q11-06`).
#derive(Eq)
priv enum Q11WitnessVal {
  WInt(@bigint.BigInt)
  WBool(Bool)
  WStr(String)
  WIntArray(Array[@bigint.BigInt])
}

///|
#derive(Eq)
priv enum Q11ExprTok {
  TIdent(String)
  TInt(@bigint.BigInt)
  TStr(String)
  TBool(Bool)
  TAnd
  TOr
  TNot
  TImplies
  TEq
  TNeq
  TLt
  TLe
  TGt
  TGe
  TPlus
  TMinus
  TStar
  TSlash
  TPercent
  TCaret
  TLParen
  TRParen
  TLBracket
  TRBracket
  TComma
  TEof
}

///|
fn q11_is_ws_cu(cu : Int) -> Bool {
  cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D
}

///|
fn q11_is_digit_cu(cu : Int) -> Bool {
  cu >= 0x30 && cu <= 0x39
}

///|
fn q11_is_ident_start_cu(cu : Int) -> Bool {
  (cu >= 0x41 && cu <= 0x5A) ||
  (cu >= 0x61 && cu <= 0x7A) ||
  cu == 0x5F
}

///|
fn q11_is_ident_cont_cu(cu : Int) -> Bool {
  q11_is_ident_start_cu(cu) || q11_is_digit_cu(cu) || cu == 0x2E
}

///|
/// Parse an exact arbitrary-precision decimal integer (`W3-02`), rejecting
/// non-digits and decimal literals exceeding 128 digits (DoS guard).
fn q11_parse_bigint_str(raw : String) -> Result[@bigint.BigInt, String] {
  let s = q11_trim(raw)
  if s == "" {
    return Err("empty-integer")
  }
  let mut idx = 0
  let mut neg = false
  if s.code_unit_at(0).to_int() == 0x2D {
    neg = true
    idx = 1
  } else if s.code_unit_at(0).to_int() == 0x2B {
    idx = 1
  }
  if idx >= s.length() {
    return Err("invalid-integer:" + raw)
  }
  let digit_count = s.length() - idx
  if digit_count > 128 {
    return Err("integer-literal-too-long:" + raw)
  }
  let ten = @bigint.BigInt::from_int(10)
  let mut acc = @bigint.BigInt::from_int(0)
  while idx < s.length() {
    let cu = s.code_unit_at(idx).to_int()
    if !q11_is_digit_cu(cu) {
      return Err("invalid-integer:" + raw)
    }
    let d = @bigint.BigInt::from_int(cu - 0x30)
    acc = acc * ten + d
    idx = idx + 1
  }
  Ok(if neg { -acc } else { acc })
}

///|
/// Exact arbitrary-precision integer exponentiation (`W3-02`) with DoS guards:
/// rejects negative exponents, exponents > 1024, and results exceeding 16384 bits.
fn q11_pow_bigint(
  base : @bigint.BigInt,
  exp : @bigint.BigInt,
) -> Result[@bigint.BigInt, String] {
  let zero = @bigint.BigInt::from_int(0)
  let max_exp = @bigint.BigInt::from_int(1024)
  if exp < zero {
    return Err("negative-exponent")
  }
  if exp > max_exp {
    return Err("exponent-out-of-range")
  }
  let e_int = exp.to_int()
  let one = @bigint.BigInt::from_int(1)
  let neg_one = @bigint.BigInt::from_int(-1)
  if base != zero && base != one && base != neg_one {
    let est_bits = base.bit_length().to_int64() * e_int.to_int64()
    if est_bits > 16384L {
      return Err("power-result-too-large")
    }
  }
  let mut res = one
  let mut b = base
  let mut e = e_int
  while e > 0 {
    if e % 2 == 1 {
      res = res * b
    }
    e = e / 2
    if e > 0 {
      b = b * b
    }
  }
  Ok(res)
}

///|
fn q11_parse_json_bigint(
  n : Double,
  repr : String?,
  key : String,
) -> Result[@bigint.BigInt, String] {
  match repr {
    Some(rs) => q11_parse_bigint_str(rs)
    None => {
      if n < -9007199254740991.0 || n > 9007199254740991.0 {
        return Err("unsafe-json-number:" + key)
      }
      let i64 = n.to_int64()
      if i64.to_double() != n {
        return Err("non-integer-number:" + key)
      }
      Ok(@bigint.BigInt::from_int64(i64))
    }
  }
}

///|
fn q11_parse_val_literal(raw : String) -> Result[Q11WitnessVal, String] {
  let s = q11_trim(raw)
  if s == "" {
    return Err("empty-value")
  }
  if s == "true" {
    return Ok(WBool(true))
  }
  if s == "false" {
    return Ok(WBool(false))
  }
  if s.has_prefix("\"") && s.has_suffix("\"") && s.length() >= 2 {
    return Ok(WStr(s[1:s.length() - 1].to_owned()))
  }
  if s.has_prefix("[") && s.has_suffix("]") {
    let inner = q11_trim(s[1:s.length() - 1].to_owned())
    let arr : Array[@bigint.BigInt] = []
    if inner != "" {
      for part in inner.split(",") {
        match q11_parse_bigint_str(part.to_owned()) {
          Ok(v) => arr.push(v)
          Err(e) => return Err(e)
        }
      }
    }
    return Ok(WIntArray(arr))
  }
  match s.split_once("^") {
    Some((lhs, rhs)) =>
      match
        (
          q11_parse_bigint_str(lhs.to_owned()),
          q11_parse_bigint_str(rhs.to_owned()),
        ) {
        (Ok(b), Ok(e)) =>
          match q11_pow_bigint(b, e) {
            Ok(v) => return Ok(WInt(v))
            Err(err) => return Err(err)
          }
        _ => ()
      }
    None => ()
  }
  match q11_parse_bigint_str(s) {
    Ok(v) => Ok(WInt(v))
    Err(e) => Err(e)
  }
}

///|
fn q11_insert_binding(
  env : Map[String, Q11WitnessVal],
  name : String,
  val : Q11WitnessVal,
) -> Result[Unit, String] {
  let k = q11_trim(name)
  if k == "" || !q11_is_ident_start_cu(k.code_unit_at(0).to_int()) {
    return Err("invalid-var-name:" + name)
  }
  for i = 1; i < k.length(); i = i + 1 {
    if !q11_is_ident_cont_cu(k.code_unit_at(i).to_int()) {
      return Err("invalid-var-name:" + name)
    }
  }
  match env.get(k) {
    Some(prev) =>
      if prev != val {
        return Err("conflicting-assignment:" + k)
      }
    None => env[k] = val
  }
  Ok(())
}

///|
fn q11_split_top_level_assignments(raw : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let mut bracket_depth = 0
  let mut brace_depth = 0
  let mut in_str = false
  let n = raw.length()
  let mut i = 0
  while i < n {
    let cu = raw.code_unit_at(i).to_int()
    if in_str {
      sb.write_char(Int::unsafe_to_char(cu))
      if cu == 0x5C && i + 1 < n {
        i = i + 1
        sb.write_char(Int::unsafe_to_char(raw.code_unit_at(i).to_int()))
      } else if cu == 0x22 {
        in_str = false
      }
      i = i + 1
      continue
    }
    if cu == 0x22 {
      in_str = true
      sb.write_char('"')
      i = i + 1
      continue
    }
    if cu == 0x5B {
      bracket_depth = bracket_depth + 1
      sb.write_char('[')
      i = i + 1
      continue
    }
    if cu == 0x5D {
      if bracket_depth > 0 {
        bracket_depth = bracket_depth - 1
      }
      sb.write_char(']')
      i = i + 1
      continue
    }
    if cu == 0x7B {
      brace_depth = brace_depth + 1
      sb.write_char('{')
      i = i + 1
      continue
    }
    if cu == 0x7D {
      if brace_depth > 0 {
        brace_depth = brace_depth - 1
      }
      sb.write_char('}')
      i = i + 1
      continue
    }
    if bracket_depth == 0 && brace_depth == 0 {
      if cu == 0x2C || cu == 0x3B {
        let seg = q11_trim(sb.to_string())
        if seg != "" {
          out.push(seg)
        }
        sb.reset()
        i = i + 1
        continue
      }
      if cu == 0x26 && i + 1 < n && raw.code_unit_at(i + 1).to_int() == 0x26 {
        let seg = q11_trim(sb.to_string())
        if seg != "" {
          out.push(seg)
        }
        sb.reset()
        i = i + 2
        continue
      }
    }
    sb.write_char(Int::unsafe_to_char(cu))
    i = i + 1
  }
  let tail = q11_trim(sb.to_string())
  if tail != "" {
    out.push(tail)
  }
  out
}

///|
fn q11_parse_witness_assignment(
  raw : String,
) -> Result[Map[String, Q11WitnessVal], String] {
  let s = q11_trim(raw)
  if s == "" {
    return Err("empty-witness-assignment")
  }
  let env : Map[String, Q11WitnessVal] = Map([])
  // Case 1: JSON object {"x": 42, "ok": true, "limbs": [1,0,0]}
  if s.has_prefix("{") && s.has_suffix("}") {
    let parsed_json : Json? = try
      Some(@json.parse(s, reject_duplicate_keys=true))
    catch {
      _ => None
    }
    match parsed_json {
      Some(Object(m)) => {
        for k, v in m {
          let wv = match v {
            Number(n, repr~) =>
              match q11_parse_json_bigint(n, repr, k) {
                Ok(bi) => WInt(bi)
                Err(e) => return Err(e)
              }
            True => WBool(true)
            False => WBool(false)
            String(sv) => WStr(sv)
            Array(xs) => {
              let arr : Array[@bigint.BigInt] = []
              for x in xs {
                match x {
                  Number(n, repr~) =>
                    match q11_parse_json_bigint(n, repr, k) {
                      Ok(bi) => arr.push(bi)
                      Err(e) => return Err(e)
                    }
                  _ => return Err("unsupported-array-item:" + k)
                }
              }
              WIntArray(arr)
            }
            _ => return Err("unsupported-json-value:" + k)
          }
          match q11_insert_binding(env, k, wv) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
        if env.is_empty() {
          return Err("empty-witness-assignment")
        }
        return Ok(env)
      }
      _ => ()
    }
  }
  // Case 2: Record wrapper `state={a:1,b:2}` or `{a:1,b:2}`
  let body = if s.has_prefix("{") && s.has_suffix("}") {
    q11_trim(s[1:s.length() - 1].to_owned())
  } else {
    match s.split_once("={") {
      Some((_, rhs)) =>
        if rhs.has_suffix("}") {
          q11_trim(rhs[0:rhs.length() - 1].to_owned())
        } else {
          s
        }
      None => s
    }
  }
  let parts = q11_split_top_level_assignments(body)
  if parts.is_empty() {
    return Err("empty-witness-assignment")
  }
  for part in parts {
    let pair = match part.split_once("=") {
      Some((k, v)) => Some((k.to_owned(), v.to_owned()))
      None =>
        match part.split_once(":") {
          Some((k, v)) => Some((k.to_owned(), v.to_owned()))
          None => None
        }
    }
    match pair {
      Some((k, v)) => {
        let wv = match q11_parse_val_literal(v) {
          Ok(val) => val
          Err(e) => return Err(e)
        }
        match q11_insert_binding(env, k, wv) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      None =>
        // Allow bare boolean identifier (e.g. `ptr_valid`) as `ptr_valid = true`,
        // or `!ptr_valid` as `ptr_valid = false`, rejecting arbitrary multi-word prose!
        if part.has_prefix("!") {
          let name = q11_trim(part[1:part.length()].to_owned())
          match q11_insert_binding(env, name, WBool(false)) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        } else {
          match q11_insert_binding(env, part, WBool(true)) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
    }
  }
  if env.is_empty() {
    return Err("empty-witness-assignment")
  }
  Ok(env)
}

///|
fn q11_tokenize_prop(raw : String) -> Result[Array[Q11ExprTok], String] {
  let toks : Array[Q11ExprTok] = []
  let n = raw.length()
  let mut i = 0
  while i < n {
    let cu = raw.code_unit_at(i).to_int()
    if q11_is_ws_cu(cu) {
      i = i + 1
      continue
    }
    let next_cu = if i + 1 < n { raw.code_unit_at(i + 1).to_int() } else { -1 }
    if cu == 0x26 && next_cu == 0x26 {
      toks.push(TAnd)
      i = i + 2
    } else if cu == 0x2F && next_cu == 0x5C {
      toks.push(TAnd)
      i = i + 2
    } else if cu == 0x7C && next_cu == 0x7C {
      toks.push(TOr)
      i = i + 2
    } else if cu == 0x5C && next_cu == 0x2F {
      toks.push(TOr)
      i = i + 2
    } else if cu == 0x3D && next_cu == 0x3E {
      toks.push(TImplies)
      i = i + 2
    } else if cu == 0x3D && next_cu == 0x3D {
      toks.push(TEq)
      i = i + 2
    } else if cu == 0x21 && next_cu == 0x3D {
      toks.push(TNeq)
      i = i + 2
    } else if cu == 0x3C && next_cu == 0x3E {
      toks.push(TNeq)
      i = i + 2
    } else if cu == 0x3C && next_cu == 0x3D {
      toks.push(TLe)
      i = i + 2
    } else if cu == 0x3E && next_cu == 0x3D {
      toks.push(TGe)
      i = i + 2
    } else if cu == 0x3D {
      toks.push(TEq)
      i = i + 1
    } else if cu == 0x3C {
      toks.push(TLt)
      i = i + 1
    } else if cu == 0x3E {
      toks.push(TGt)
      i = i + 1
    } else if cu == 0x21 {
      toks.push(TNot)
      i = i + 1
    } else if cu == 0x2B {
      toks.push(TPlus)
      i = i + 1
    } else if cu == 0x2D {
      toks.push(TMinus)
      i = i + 1
    } else if cu == 0x2A {
      toks.push(TStar)
      i = i + 1
    } else if cu == 0x2F {
      toks.push(TSlash)
      i = i + 1
    } else if cu == 0x25 {
      toks.push(TPercent)
      i = i + 1
    } else if cu == 0x5E {
      toks.push(TCaret)
      i = i + 1
    } else if cu == 0x28 {
      toks.push(TLParen)
      i = i + 1
    } else if cu == 0x29 {
      toks.push(TRParen)
      i = i + 1
    } else if cu == 0x5B {
      toks.push(TLBracket)
      i = i + 1
    } else if cu == 0x5D {
      toks.push(TRBracket)
      i = i + 1
    } else if cu == 0x2C {
      toks.push(TComma)
      i = i + 1
    } else if cu == 0x22 {
      i = i + 1
      let sb = StringBuilder()
      let mut closed = false
      while i < n {
        let sc = raw.code_unit_at(i).to_int()
        if sc == 0x22 {
          closed = true
          i = i + 1
          break
        }
        sb.write_char(Int::unsafe_to_char(sc))
        i = i + 1
      }
      if !closed {
        return Err("unterminated-string")
      }
      toks.push(TStr(sb.to_string()))
    } else if q11_is_digit_cu(cu) {
      let start = i
      while i < n && q11_is_digit_cu(raw.code_unit_at(i).to_int()) {
        i = i + 1
      }
      match q11_parse_bigint_str(raw[start:i].to_owned()) {
        Ok(v) => toks.push(TInt(v))
        Err(e) => return Err(e)
      }
    } else if q11_is_ident_start_cu(cu) {
      let start = i
      while i < n && q11_is_ident_cont_cu(raw.code_unit_at(i).to_int()) {
        i = i + 1
      }
      let word = raw[start:i].to_owned()
      match word {
        "true" => toks.push(TBool(true))
        "false" => toks.push(TBool(false))
        "and" => toks.push(TAnd)
        "or" => toks.push(TOr)
        "not" => toks.push(TNot)
        "implies" => toks.push(TImplies)
        _ => toks.push(TIdent(word))
      }
    } else {
      return Err("unexpected-char-in-proposition")
    }
  }
  toks.push(TEof)
  Ok(toks)
}

///|
priv struct Q11PropParser {
  toks : Array[Q11ExprTok]
  mut pos : Int
  env : Map[String, Q11WitnessVal]
}

///|
fn Q11PropParser::peek(self : Q11PropParser) -> Q11ExprTok {
  if self.pos < self.toks.length() {
    self.toks[self.pos]
  } else {
    TEof
  }
}

///|
fn Q11PropParser::bump(self : Q11PropParser) -> Q11ExprTok {
  let t = self.peek()
  if self.pos < self.toks.length() {
    self.pos = self.pos + 1
  }
  t
}

///|
fn q11_expect_bool(v : Q11WitnessVal) -> Result[Bool, String] {
  match v {
    WBool(b) => Ok(b)
    _ => Err("expected-bool")
  }
}

///|
fn q11_expect_int(v : Q11WitnessVal) -> Result[@bigint.BigInt, String] {
  match v {
    WInt(n) => Ok(n)
    _ => Err("expected-int")
  }
}

///|
fn q11_eval_cmp_op(
  op : Q11ExprTok,
  lhs : Q11WitnessVal,
  rhs : Q11WitnessVal,
) -> Result[Bool, String] {
  match op {
    TEq => Ok(lhs == rhs)
    TNeq => Ok(lhs != rhs)
    TLt =>
      match (lhs, rhs) {
        (WInt(a), WInt(b)) => Ok(a < b)
        _ => Err("type-mismatch-lt")
      }
    TLe =>
      match (lhs, rhs) {
        (WInt(a), WInt(b)) => Ok(a <= b)
        _ => Err("type-mismatch-le")
      }
    TGt =>
      match (lhs, rhs) {
        (WInt(a), WInt(b)) => Ok(a > b)
        _ => Err("type-mismatch-gt")
      }
    TGe =>
      match (lhs, rhs) {
        (WInt(a), WInt(b)) => Ok(a >= b)
        _ => Err("type-mismatch-ge")
      }
    _ => Err("invalid-cmp-op")
  }
}

///|
fn Q11PropParser::parse_atom(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  match self.peek() {
    TBool(b) => {
      ignore(self.bump())
      Ok(WBool(b))
    }
    TInt(n) => {
      ignore(self.bump())
      Ok(WInt(n))
    }
    TStr(s) => {
      ignore(self.bump())
      Ok(WStr(s))
    }
    TLParen => {
      ignore(self.bump())
      let v = match self.parse_implies() {
        Ok(x) => x
        Err(e) => return Err(e)
      }
      if self.peek() != TRParen {
        return Err("missing-rparen")
      }
      ignore(self.bump())
      Ok(v)
    }
    TLBracket => {
      ignore(self.bump())
      let arr : Array[@bigint.BigInt] = []
      if self.peek() != TRBracket {
        while true {
          let elem = match self.parse_add() {
            Ok(x) =>
              match q11_expect_int(x) {
                Ok(n) => n
                Err(e) => return Err(e)
              }
            Err(e) => return Err(e)
          }
          arr.push(elem)
          if self.peek() == TComma {
            ignore(self.bump())
          } else {
            break
          }
        }
      }
      if self.peek() != TRBracket {
        return Err("missing-rbracket")
      }
      ignore(self.bump())
      Ok(WIntArray(arr))
    }
    TIdent(name) => {
      ignore(self.bump())
      if name == "len" && self.peek() == TLParen {
        ignore(self.bump())
        let inner = match self.parse_atom() {
          Ok(x) => x
          Err(e) => return Err(e)
        }
        if self.peek() != TRParen {
          return Err("missing-rparen-len")
        }
        ignore(self.bump())
        match inner {
          WIntArray(xs) => Ok(WInt(@bigint.BigInt::from_int(xs.length())))
          WStr(s) => Ok(WInt(@bigint.BigInt::from_int(s.length())))
          _ => Err("len-unsupported-type")
        }
      } else {
        match self.env.get(name) {
          Some(v) => Ok(v)
          None => Err("unbound-variable:" + name)
        }
      }
    }
    _ => Err("unexpected-token-in-atom")
  }
}

///|
fn Q11PropParser::parse_neg(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  if self.peek() == TMinus {
    ignore(self.bump())
    let v = match self.parse_neg() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match q11_expect_int(v) {
      Ok(n) => Ok(WInt(-n))
      Err(e) => Err(e)
    }
  } else {
    self.parse_atom()
  }
}

///|
fn Q11PropParser::parse_pow(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let base = match self.parse_neg() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  if self.peek() == TCaret {
    ignore(self.bump())
    let exp = match self.parse_neg() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match (q11_expect_int(base), q11_expect_int(exp)) {
      (Ok(b), Ok(e)) =>
        match q11_pow_bigint(b, e) {
          Ok(r) => Ok(WInt(r))
          Err(err) => Err(err)
        }
      _ => Err("type-mismatch-pow")
    }
  } else {
    Ok(base)
  }
}

///|
fn Q11PropParser::parse_mul(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let mut acc = match self.parse_pow() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  while self.peek() == TStar ||
        self.peek() == TSlash ||
        self.peek() == TPercent {
    let op = self.bump()
    let rhs = match self.parse_pow() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match (q11_expect_int(acc), q11_expect_int(rhs)) {
      (Ok(a), Ok(b)) =>
        match op {
          TStar => acc = WInt(a * b)
          TSlash =>
            if b.is_zero() {
              return Err("div-by-zero")
            } else {
              acc = WInt(a / b)
            }
          TPercent =>
            if b.is_zero() {
              return Err("mod-by-zero")
            } else {
              acc = WInt(a % b)
            }
          _ => ()
        }
      _ => return Err("type-mismatch-mul")
    }
  }
  Ok(acc)
}

///|
fn Q11PropParser::parse_add(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let mut acc = match self.parse_mul() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  while self.peek() == TPlus || self.peek() == TMinus {
    let op = self.bump()
    let rhs = match self.parse_mul() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match (q11_expect_int(acc), q11_expect_int(rhs)) {
      (Ok(a), Ok(b)) =>
        acc = match op {
          TPlus => WInt(a + b)
          _ => WInt(a - b)
        }
      _ => return Err("type-mismatch-add")
    }
  }
  Ok(acc)
}

///|
fn q11_is_cmp_tok(t : Q11ExprTok) -> Bool {
  t == TEq || t == TNeq || t == TLt || t == TLe || t == TGt || t == TGe
}

///|
fn Q11PropParser::parse_cmp(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let mut prev = match self.parse_add() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  if !q11_is_cmp_tok(self.peek()) {
    return Ok(prev)
  }
  let mut all_ok = true
  while q11_is_cmp_tok(self.peek()) {
    let op = self.bump()
    let rhs = match self.parse_add() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match q11_eval_cmp_op(op, prev, rhs) {
      Ok(b) => if !b { all_ok = false }
      Err(e) => return Err(e)
    }
    prev = rhs
  }
  Ok(WBool(all_ok))
}

///|
fn Q11PropParser::parse_not(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  if self.peek() == TNot {
    ignore(self.bump())
    let v = match self.parse_not() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match q11_expect_bool(v) {
      Ok(b) => Ok(WBool(!b))
      Err(e) => Err(e)
    }
  } else {
    self.parse_cmp()
  }
}

///|
fn Q11PropParser::parse_and(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let mut acc = match self.parse_not() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  while self.peek() == TAnd {
    ignore(self.bump())
    let rhs = match self.parse_not() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match (q11_expect_bool(acc), q11_expect_bool(rhs)) {
      (Ok(a), Ok(b)) => acc = WBool(a && b)
      _ => return Err("type-mismatch-and")
    }
  }
  Ok(acc)
}

///|
fn Q11PropParser::parse_or(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let mut acc = match self.parse_and() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  while self.peek() == TOr {
    ignore(self.bump())
    let rhs = match self.parse_and() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match (q11_expect_bool(acc), q11_expect_bool(rhs)) {
      (Ok(a), Ok(b)) => acc = WBool(a || b)
      _ => return Err("type-mismatch-or")
    }
  }
  Ok(acc)
}

///|
fn Q11PropParser::parse_implies(
  self : Q11PropParser,
) -> Result[Q11WitnessVal, String] {
  let lhs = match self.parse_or() {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  if self.peek() == TImplies {
    ignore(self.bump())
    let rhs = match self.parse_implies() {
      Ok(x) => x
      Err(e) => return Err(e)
    }
    match (q11_expect_bool(lhs), q11_expect_bool(rhs)) {
      (Ok(a), Ok(b)) => Ok(WBool(!a || b))
      _ => Err("type-mismatch-implies")
    }
  } else {
    Ok(lhs)
  }
}

///|
/// Deterministically evaluate a structured proposition expression under a parsed
/// concrete witness assignment (`W3-02`, `Q11-01`..`Q11-06`). Fail-closed on
/// empty/malformed syntax, unbound variables, conflicting assignments, or false
/// evaluation.
pub fn eval_q11_witness_proposition(
  proposition : String,
  concrete_value : String,
) -> Result[Bool, String] {
  let env = match q11_parse_witness_assignment(concrete_value) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  q11_eval_proposition_with_env(proposition, env)
}

///|
fn q11_eval_proposition_with_env(
  proposition : String,
  env : Map[String, Q11WitnessVal],
) -> Result[Bool, String] {
  let p = q11_trim(proposition)
  if p == "" {
    return Err("empty-proposition")
  }
  let toks = match q11_tokenize_prop(p) {
    Ok(ts) => ts
    Err(e) => return Err(e)
  }
  let parser : Q11PropParser = { toks, pos: 0, env }
  let val = match parser.parse_implies() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if parser.peek() != TEof {
    return Err("trailing-tokens-in-proposition")
  }
  q11_expect_bool(val)
}

///|
fn q11_encode_premise_props(
  pairs : Array[(String, String)],
) -> Array[String] {
  let raw : Array[String] = []
  for pair in pairs {
    let (k, v) = pair
    let kt = q11_trim(k)
    let vt = q11_trim(v)
    if kt != "" {
      raw.push(kt + "=" + vt)
    }
  }
  @ev.sort_strings_lex(raw, dedup=true)
}

///|
fn q11_decode_premise_props(
  entries : Array[String],
) -> Map[String, String] {
  let m : Map[String, String] = Map([])
  for entry in entries {
    match entry.split_once("=") {
      Some((k, v)) => m[q11_trim(k.to_owned())] = q11_trim(v.to_owned())
      None => ()
    }
  }
  m
}

///|
/// Create a real canonical `silverfire-evidence/2` witness `ReceiptV2` using
/// strictly typed `x-*` Q01-05 extension slots (`Q11-01`..`Q11-06`).
pub fn create_q11_witness_receipt_v2(
  row_id~ : String,
  witness_kind~ : String,
  provenance~ : WitnessProvenance,
  concrete_value~ : String,
  covered_premises? : Array[String] = [],
  item_kind? : WitnessItemKind? = None,
  proposition? : String = "",
  premise_propositions? : Array[(String, String)] = [],
  tree_oid~ : String,
  dirty_count? : Int = 0,
  backend? : String = "mars-witness-backend",
  checker_digest~ : String,
  toolchain_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  receipt_provenance~ : @ev.ReceiptProvenance,
) -> Result[@ev.ReceiptV2, String] {
  if !@ev.is_valid_nonzero_tree_sha(tree_oid) {
    return Err(
      "invalid-tree-oid: witness receipt tree OID must be non-zero 40/64-hex",
    )
  }
  if q11_trim(row_id) == "" {
    return Err("missing-row-id: witness receipt requires non-empty row_id")
  }
  if q11_trim(concrete_value) == "" {
    return Err(
      "missing-concrete-value: witness receipt requires concrete value or state",
    )
  }
  if witness_kind != Q11_WITNESS_KIND_ITEM &&
    witness_kind != Q11_WITNESS_KIND_JOINT_GIVEN {
    return Err(
      "invalid-witness-kind: expected '" +
      Q11_WITNESS_KIND_ITEM +
      "' or '" +
      Q11_WITNESS_KIND_JOINT_GIVEN +
      "'",
    )
  }
  let sorted_premises = @ev.sort_strings_lex(covered_premises, dedup=true)
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-witness.kind", value: @ev.ExtString(witness_kind) },
    { key: "x-witness.provenance", value: @ev.ExtString(provenance.as_str()) },
    { key: "x-witness.target-row", value: @ev.ExtString(row_id) },
    {
      key: "x-witness.concrete-value",
      value: @ev.ExtString(concrete_value),
    },
    {
      key: "x-witness.covered-premises",
      value: @ev.ExtStringArray(sorted_premises),
    },
  ]
  match item_kind {
    Some(ik) =>
      exts.push({ key: "x-witness.item-kind", value: @ev.ExtString(ik.as_str()) })
    None => ()
  }
  let prop_trimmed = q11_trim(proposition)
  if prop_trimmed != "" {
    exts.push({
      key: "x-witness.proposition",
      value: @ev.ExtString(prop_trimmed),
    })
  }
  let encoded_pprops = q11_encode_premise_props(premise_propositions)
  if !encoded_pprops.is_empty() {
    exts.push({
      key: "x-witness.premise-propositions",
      value: @ev.ExtStringArray(encoded_pprops),
    })
  }
  match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=tree_oid,
      dirty_count~,
      row=row_id,
      method_name="propositional-witness",
      backend~,
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s: 30, memory_mb: Some(512), cpu_cores: Some(1) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance=receipt_provenance,
      extensions=exts,
    ) {
    Ok(r) => Ok(r)
    Err(e) => Err("receipt-create-error: " + @debug.to_string(e))
  }
}

///|
/// Decoded & verified witness Receipt inspection outcome (`Q11-01`..`Q11-06`).
#derive(Eq, Debug)
pub(all) struct WitnessReceiptCheck {
  decoded_ok : Bool
  verdict_passing : Bool
  provenance : WitnessProvenance?
  provenance_code : Int
  tree_valid : Bool
  subject_matches : Bool
  has_concrete_value : Bool
  witness_kind : String
  witness_item_kind : String
  proposition : String
  premise_propositions : Array[String]
  concrete_value : String
  covered_premises : Array[String]
  receipt_sha256 : String
  error_reason : String
}

///|
/// Decode real `silverfire-evidence/2` witness Receipt JSON bytes via shared
/// `@ev.parse_receipt_v2_json` (and optional `GateVerifier` trust check) and
/// verify schema, self-digest, non-zero tree OID, `x-witness.provenance`,
/// target binding, kind, proposition metadata, and concrete witness value.
pub fn inspect_q11_witness_receipt_json(
  raw_json : String,
  expected_row~ : String,
  expected_tree~ : String,
  verifier? : @ev.GateVerifier? = None,
  expected_envelope_sha256? : String = "",
  attachment_store? : @ev.AttachmentStore? = None,
  read_store? : @ev.ReadStore? = None,
) -> WitnessReceiptCheck {
  let rec = match verifier {
    Some(gv) => {
      let exp_env = q11_trim(expected_envelope_sha256)
      if !q11_is_hex64(exp_env) {
        return {
          decoded_ok: false,
          verdict_passing: false,
          provenance: None,
          provenance_code: -1,
          tree_valid: false,
          subject_matches: false,
          has_concrete_value: false,
          witness_kind: "",
          witness_item_kind: "",
          proposition: "",
          premise_propositions: [],
          concrete_value: "",
          covered_premises: [],
          receipt_sha256: "",
          error_reason: "Q11[missing-expected-envelope]",
        }
      }
      let raw_bytes = @utf8.encode(raw_json)
      let eff_att = match attachment_store {
        Some(s) => s
        None => @ev.AttachmentStore::new()
      }
      match
        gv.ingest_receipt_bytes(
          raw_bytes,
          attachment_store=eff_att,
          expected_envelope_sha256=exp_env,
          read_store~,
        ) {
        Ok(vr) => vr.receipt()
        Err(e) =>
          return {
            decoded_ok: false,
            verdict_passing: false,
            provenance: None,
            provenance_code: -1,
            tree_valid: false,
            subject_matches: false,
            has_concrete_value: false,
            witness_kind: "",
            witness_item_kind: "",
            proposition: "",
            premise_propositions: [],
            concrete_value: "",
            covered_premises: [],
            receipt_sha256: "",
            error_reason: "witness-receipt-unverified: " + @debug.to_string(e),
          }
      }
    }
    None =>
      match @ev.parse_receipt_v2_json(raw_json) {
        Ok(r) => r
        Err(e) =>
          return {
            decoded_ok: false,
            verdict_passing: false,
            provenance: None,
            provenance_code: -1,
            tree_valid: false,
            subject_matches: false,
            has_concrete_value: false,
            witness_kind: "",
            witness_item_kind: "",
            proposition: "",
            premise_propositions: [],
            concrete_value: "",
            covered_premises: [],
            receipt_sha256: "",
            error_reason: "witness-receipt-decode-failed: " +
            @debug.to_string(e),
          }
      }
  }
  let exts = rec.extensions()
  let prov_raw = match q11_ext_string(exts, "x-witness.provenance") {
    Some(s) => s
    None => ""
  }
  let prov_opt = WitnessProvenance::parse(prov_raw)
  let prov_code = match prov_opt {
    Some(p) => p.code()
    None => -1
  }
  let target_row = q11_ext_string(exts, "x-witness.target-row").unwrap_or("")
  let concrete_val = q11_ext_string(exts, "x-witness.concrete-value").unwrap_or(
    "",
  )
  let wkind = q11_ext_string(exts, "x-witness.kind").unwrap_or("")
  let witem_kind = q11_ext_string(exts, "x-witness.item-kind").unwrap_or("")
  let prop_text = q11_ext_string(exts, "x-witness.proposition").unwrap_or("")
  let pprops = q11_ext_string_array(exts, "x-witness.premise-propositions").unwrap_or(
    [],
  )
  let covered = q11_ext_string_array(exts, "x-witness.covered-premises").unwrap_or(
    [],
  )
  let tree_ok = @ev.is_valid_nonzero_tree_sha(rec.tree()) &&
    (expected_tree == "" || rec.tree() == expected_tree)
  let subj_ok = rec.kind() == @ev.Evidence &&
    rec.row() == expected_row &&
    target_row == expected_row
  let clean_err = match q11_check_receipt_clean_context(rec, expected_row) {
    Ok(_) => ""
    Err(code) => code
  }
  let pass_ok = rec.result().is_passing() && clean_err == ""
  let has_val = q11_trim(concrete_val) != ""
  let reason = if clean_err != "" {
    clean_err
  } else if !tree_ok {
    "witness-invalid-or-mismatched-tree-oid"
  } else if !subj_ok {
    "witness-target-row-mismatch"
  } else if !pass_ok {
    "witness-verdict-not-passing"
  } else if prov_opt is None {
    "witness-invalid-or-missing-provenance"
  } else if !has_val {
    "witness-missing-concrete-value"
  } else {
    ""
  }
  {
    decoded_ok: true,
    verdict_passing: pass_ok,
    provenance: prov_opt,
    provenance_code: prov_code,
    tree_valid: tree_ok,
    subject_matches: subj_ok,
    has_concrete_value: has_val,
    witness_kind: wkind,
    witness_item_kind: witem_kind,
    proposition: prop_text,
    premise_propositions: q11_copy_strings(pprops),
    concrete_value: concrete_val,
    covered_premises: q11_copy_strings(covered),
    receipt_sha256: rec.receipt_sha256(),
    error_reason: reason,
  }
}

///|
/// Input item checked by propositional witness coverage (`Q11-01`..`Q11-05`).
#derive(Eq, Debug)
pub(all) struct WitnessItemSpec {
  row_id : String
  item_kind : WitnessItemKind
  states_program_value_prop : Bool
  proposition : String
  witness_receipt_json : String?
}

///|
/// Result of checking propositional witness presence & provenance on an item.
#derive(Eq, Debug)
pub(all) struct WitnessItemCheckResult {
  ok : Bool
  verdict : EvidenceVerdict
  row_id : String
  item_kind : WitnessItemKind
  witness_required : Bool
  exempt_named_assumption : Bool
  effective_level : EvidenceLevel
  provenance : WitnessProvenance?
  rejection_code : String
  detail : String
}

///|
/// Check witness Receipt presence, schema, provenance, exact item kind, and
/// deterministic proposition semantics for a row (`Q11-01`..`Q11-05`, `W3-02`).
/// Directly governed by `@proofs.q11_witness_required_for_item`,
/// `@proofs.q11_witness_item_admissible`, and `@proofs.q11_assumed_prop_effective_level_rank`.
pub fn check_item_witness(
  item : WitnessItemSpec,
  expected_tree~ : String,
  verifier? : @ev.GateVerifier? = None,
  expected_envelope_sha256? : String = "",
  attachment_store? : @ev.AttachmentStore? = None,
  read_store? : @ev.ReadStore? = None,
) -> WitnessItemCheckResult {
  let effective_states_prop = item.states_program_value_prop ||
    item.item_kind == AssumedProgramValueProp
  let required = @proofs.q11_witness_required_for_item(
    item.item_kind.code(),
    effective_states_prop,
  )
  let expected_prop = q11_trim(item.proposition)
  let (
    has_witness,
    decoded_ok,
    verdict_passing,
    prov_opt,
    prov_code,
    tree_valid,
    subject_matches,
    has_concrete,
    witness_kind_matches,
    proposition_satisfied,
    inspect_err,
  ) = match item.witness_receipt_json {
    None =>
      (
        false, false, false, None, -1, false, false, false, false, false, "",
      )
    Some(raw) => {
      let chk = inspect_q11_witness_receipt_json(
        raw,
        expected_row=item.row_id,
        expected_tree~,
        verifier~,
        expected_envelope_sha256~,
        attachment_store~,
        read_store~,
      )
      let kind_ok = chk.witness_kind == Q11_WITNESS_KIND_ITEM &&
        chk.witness_item_kind == item.item_kind.as_str()
      let prop_present = expected_prop != ""
      let prop_bound = prop_present &&
        q11_trim(chk.proposition) == expected_prop
      let (prop_sat, prop_eval_err) = if !prop_present {
        (false, "witness-missing-proposition")
      } else if !prop_bound {
        (false, "witness-proposition-mismatch")
      } else {
        match eval_q11_witness_proposition(expected_prop, chk.concrete_value) {
          Ok(true) => (true, "")
          Ok(false) => (false, "witness-proposition-unsatisfied")
          Err(_) => (false, "witness-proposition-unsatisfied")
        }
      }
      let err = if chk.error_reason != "" {
        chk.error_reason
      } else if !kind_ok {
        "witness-kind-mismatch"
      } else if !prop_sat {
        prop_eval_err
      } else {
        ""
      }
      (
        true,
        chk.decoded_ok,
        chk.verdict_passing,
        chk.provenance,
        chk.provenance_code,
        chk.tree_valid,
        chk.subject_matches,
        chk.has_concrete_value,
        kind_ok,
        prop_sat,
        err,
      )
    }
  }
  let ok = @proofs.q11_witness_item_admissible(
    item.item_kind.code(),
    effective_states_prop,
    has_witness,
    decoded_ok,
    verdict_passing,
    prov_code,
    tree_valid,
    subject_matches,
    has_concrete,
    witness_kind_matches,
    proposition_satisfied,
  )
  let eff_level = match item.item_kind {
    AssumedProgramValueProp =>
      EvidenceLevel::from_rank(
        @proofs.q11_assumed_prop_effective_level_rank(ok),
      )
    ForeignContractItem => L0
    ProofAxiomatizedItem => L0
    TrustCatalogFlagRow => L0
    HardnessOrHardwareAssumption => L0
  }
  let exempt_named = !required && ok
  let (rej_code, detail) = if ok {
    ("", "")
  } else if !has_witness && required {
    if item.states_program_value_prop &&
      (item.item_kind == TrustCatalogFlagRow ||
      item.item_kind == HardnessOrHardwareAssumption) {
      (
        "misclassified-program-value-exemption",
        "assumed program-value proposition '" +
        item.row_id +
        "' cannot be exempted under Q11-04 and requires a witness Receipt",
      )
    } else {
      (
        "missing-witness-receipt",
        "row '" +
        item.row_id +
        "' (" +
        item.item_kind.as_str() +
        ") requires a Backend-checked witness Receipt",
      )
    }
  } else {
    (
      if inspect_err == "" { "invalid-witness-receipt" } else { inspect_err },
      "witness Receipt rejected for row '" +
      item.row_id +
      "': " +
      inspect_err,
    )
  }
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    row_id: item.row_id,
    item_kind: item.item_kind,
    witness_required: required,
    exempt_named_assumption: exempt_named,
    effective_level: eff_level,
    provenance: prov_opt,
    rejection_code: rej_code,
    detail,
  }
}

///|
/// Result of checking one joint witness for all `GIVEN` premises of a row (`Q11-06`).
#derive(Eq, Debug)
pub(all) struct JointGivenWitnessResult {
  ok : Bool
  verdict : EvidenceVerdict
  row_id : String
  given_premises : Array[String]
  missing_premises : Array[String]
  provenance : WitnessProvenance?
  rejection_code : String
  detail : String
}

///|
/// Require ONE joint witness Receipt covering every declared `GIVEN` premise of
/// `row_id` simultaneously AND validating one common assignment against every
/// GIVEN premise proposition (`Q11-06`, `W3-02`). Separate per-premise witnesses
/// never satisfy the joint witness rule. Governed directly by
/// `@proofs.q11_joint_given_witness_admissible`.
pub fn check_row_joint_given_witness(
  row_id~ : String,
  given_premises~ : Array[String],
  joint_witness_receipt_json~ : String?,
  expected_tree~ : String,
  premise_propositions? : Array[(String, String)] = [],
  verifier? : @ev.GateVerifier? = None,
  expected_envelope_sha256? : String = "",
  attachment_store? : @ev.AttachmentStore? = None,
  read_store? : @ev.ReadStore? = None,
) -> JointGivenWitnessResult {
  let req_premises = @ev.sort_strings_lex(given_premises, dedup=true)
  let given_count = req_premises.length()
  let expected_prop_map : Map[String, String] = Map([])
  for pair in premise_propositions {
    let (pid, prop) = pair
    let pt = q11_trim(pid)
    let pr = q11_trim(prop)
    if pt != "" && pr != "" {
      expected_prop_map[pt] = pr
    }
  }
  let (
    has_joint,
    covers_all,
    decoded_ok,
    verdict_passing,
    prov_opt,
    prov_code,
    tree_valid,
    subject_matches,
    joint_consistent,
    missing_premises,
    inspect_err,
  ) = match joint_witness_receipt_json {
    None =>
      (
        false,
        false,
        false,
        false,
        None,
        -1,
        false,
        false,
        false,
        q11_copy_strings(req_premises),
        "missing-joint-given-witness",
      )
    Some(raw) => {
      let chk = inspect_q11_witness_receipt_json(
        raw,
        expected_row=row_id,
        expected_tree~,
        verifier~,
        expected_envelope_sha256~,
        attachment_store~,
        read_store~,
      )
      let kind_is_joint = chk.witness_kind == Q11_WITNESS_KIND_JOINT_GIVEN
      let cov_set : Map[String, Bool] = Map([])
      for p in chk.covered_premises {
        cov_set[p] = true
      }
      let missing : Array[String] = []
      for rp in req_premises {
        if !cov_set.contains(rp) {
          missing.push(rp)
        }
      }
      let rec_prop_map = q11_decode_premise_props(chk.premise_propositions)
      let mut all_props_present = true
      let mut all_props_match_receipt = true
      for rp in req_premises {
        match expected_prop_map.get(rp) {
          None => all_props_present = false
          Some(exp_p) =>
            match rec_prop_map.get(rp) {
              Some(rec_p) =>
                if rec_p != exp_p {
                  all_props_match_receipt = false
                }
              None => all_props_match_receipt = false
            }
        }
      }
      let (consistent, sem_err) = if given_count == 0 {
        (true, "")
      } else if !all_props_present {
        (false, "joint-witness-missing-proposition")
      } else if !all_props_match_receipt {
        (false, "joint-witness-proposition-mismatch")
      } else {
        match q11_parse_witness_assignment(chk.concrete_value) {
          Err(_) => (false, "joint-witness-inconsistent")
          Ok(env) => {
            let mut all_sat = true
            for rp in req_premises {
              let prop = expected_prop_map.get(rp).unwrap_or("")
              match q11_eval_proposition_with_env(prop, env) {
                Ok(true) => ()
                _ => {
                  all_sat = false
                  break
                }
              }
            }
            if all_sat {
              (true, "")
            } else {
              (false, "joint-witness-inconsistent")
            }
          }
        }
      }
      let err = if chk.decoded_ok && !kind_is_joint {
        "witness-kind-mismatch"
      } else if chk.error_reason != "" {
        chk.error_reason
      } else if !missing.is_empty() {
        "joint-witness-incomplete-given-coverage"
      } else if !consistent {
        sem_err
      } else {
        ""
      }
      (
        kind_is_joint,
        missing.is_empty() && chk.has_concrete_value,
        chk.decoded_ok,
        chk.verdict_passing,
        chk.provenance,
        chk.provenance_code,
        chk.tree_valid,
        chk.subject_matches,
        consistent,
        missing,
        err,
      )
    }
  }
  let ok = @proofs.q11_joint_given_witness_admissible(
    given_count, has_joint, covers_all, decoded_ok, verdict_passing, prov_code,
    tree_valid, subject_matches, joint_consistent,
  )
  let (rej_code, detail) = if ok {
    ("", "")
  } else {
    (
      if inspect_err == "" { "missing-joint-given-witness" } else { inspect_err },
      "row '" +
      row_id +
      "' requires one joint witness Receipt covering all GIVEN premises simultaneously",
    )
  }
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    row_id,
    given_premises: req_premises,
    missing_premises: if ok { [] } else { missing_premises },
    provenance: prov_opt,
    rejection_code: rej_code,
    detail,
  }
}

///|
/// One `USES ANY` dependency group in a release-link graph (`Q11-07`, `Q11-08`, `Q11-10`).
/// When `selected_member` is `Some(m)`, the group is discharged and ONLY `m` is followed.
/// When `selected_member` is `None`, the group is undischarged and ALL `members` are followed.
#derive(Eq, Debug)
pub(all) struct ReleaseUsesAnyGroup {
  members : Array[String]
  selected_member : String?
}

///|
/// Create a canonical `silverfire-evidence/2` row proof evidence `ReceiptV2`
/// bound to `row_id`, `contract_digest`, `symbol_name`, `evidence_level`, and
/// live git `tree_oid` (`W3-01`).
pub fn create_q11_evidence_receipt_v2(
  row_id~ : String,
  result? : EvidenceVerdict = Proved,
  evidence_level~ : EvidenceLevel,
  symbol_name? : String = "",
  contract_digest? : String = "",
  tree_oid~ : String,
  dirty_count? : Int = 0,
  backend? : String = "lean",
  method_name? : String = "formal-proof-audit",
  checker_digest~ : String,
  toolchain_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  receipt_provenance~ : @ev.ReceiptProvenance,
  reads? : Array[@ev.ReadEntry] = [],
  attachments? : Array[@ev.AttachmentRef] = [],
) -> Result[@ev.ReceiptV2, String] {
  if !@ev.is_valid_nonzero_tree_sha(tree_oid) {
    return Err("invalid-tree-oid: evidence receipt requires non-zero tree OID")
  }
  if q11_trim(row_id) == "" {
    return Err("missing-row-id: evidence receipt requires non-empty row_id")
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-evidence.kind", value: @ev.ExtString(Q11_EVIDENCE_KIND_ROW_PROOF) },
    { key: "x-evidence.target-row", value: @ev.ExtString(row_id) },
  ]
  let sym_t = q11_trim(symbol_name)
  if sym_t != "" {
    exts.push({ key: "x-evidence.symbol", value: @ev.ExtString(sym_t) })
  }
  let dig_t = q11_trim(contract_digest)
  if dig_t != "" {
    exts.push({ key: "x-evidence.contract-digest", value: @ev.ExtString(dig_t) })
  }
  match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=q11_to_ev_status(result),
      evidence_level=q11_to_ev_level(evidence_level),
      tree=tree_oid,
      dirty_count~,
      row=row_id,
      method_name~,
      backend~,
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
      reads~,
      attachments~,
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance=receipt_provenance,
      extensions=exts,
    ) {
    Ok(r) => Ok(r)
    Err(e) => Err("evidence-receipt-create-error: " + @debug.to_string(e))
  }
}

///|
/// Create a canonical `silverfire-evidence/2` foreign-contract discharge
/// `ReceiptV2` (e.g. EasyCrypt discharge) bound to `row_id`, `contract_digest`,
/// and live git `tree_oid` (`W3-01`).
pub fn create_q11_foreign_discharge_receipt_v2(
  row_id~ : String,
  foreign_contract_ref? : String = "",
  evidence_level? : EvidenceLevel = L2,
  symbol_name? : String = "",
  contract_digest? : String = "",
  tree_oid~ : String,
  dirty_count? : Int = 0,
  backend? : String = "easycrypt",
  checker_digest~ : String,
  toolchain_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  receipt_provenance~ : @ev.ReceiptProvenance,
) -> Result[@ev.ReceiptV2, String] {
  if !@ev.is_valid_nonzero_tree_sha(tree_oid) {
    return Err("invalid-tree-oid: discharge receipt requires non-zero tree OID")
  }
  if q11_trim(row_id) == "" {
    return Err("missing-row-id: discharge receipt requires non-empty row_id")
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-discharge.kind", value: @ev.ExtString(Q11_DISCHARGE_KIND_FOREIGN) },
    { key: "x-discharge.target-row", value: @ev.ExtString(row_id) },
  ]
  if q11_trim(foreign_contract_ref) != "" {
    exts.push({
      key: "x-discharge.foreign-contract-ref",
      value: @ev.ExtString(q11_trim(foreign_contract_ref)),
    })
  }
  let sym_t = q11_trim(symbol_name)
  if sym_t != "" {
    exts.push({ key: "x-discharge.symbol", value: @ev.ExtString(sym_t) })
  }
  let dig_t = q11_trim(contract_digest)
  if dig_t != "" {
    exts.push({
      key: "x-discharge.contract-digest",
      value: @ev.ExtString(dig_t),
    })
  }
  match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Proved,
      evidence_level=q11_to_ev_level(evidence_level),
      tree=tree_oid,
      dirty_count~,
      row=row_id,
      method_name="foreign-contract-discharge",
      backend~,
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s: 120, memory_mb: Some(2048), cpu_cores: Some(1) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance=receipt_provenance,
      extensions=exts,
    ) {
    Ok(r) => Ok(r)
    Err(e) => Err("discharge-receipt-create-error: " + @debug.to_string(e))
  }
}

///|
/// One row in the E4/E5 release path linker graph (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`, `W3-01`).
#derive(Eq, Debug)
pub(all) struct ReleaseLinkRow {
  id : String
  is_l0_required_observation : Bool
  is_foreign_contract : Bool
  foreign_discharged : Bool
  is_named_assumption : Bool
  assumption_authorized : Bool
  is_proof_axiomatized : Bool
  states_program_value_prop : Bool
  is_exempt_assumption : Bool
  proposition : String
  closure : ClosureStatus
  receipt_verdict : EvidenceVerdict?
  evidence_level : EvidenceLevel
  plain_uses : Array[String]
  uses_any : Array[ReleaseUsesAnyGroup]
  given : Array[String]
  backend : String
  symbol_name : String
  contract_digest : String
  foreign_contract_ref : String?
  evidence_receipt_json : String?
  foreign_discharge_receipt_json : String?
  item_witness_receipt_json : String?
  joint_given_witness_receipt_json : String?
}

///|
/// Construct a row carrying an UNVERIFIED claim (no attached `ReceiptV2`).
/// `link_release_target` will reject positive proof credit on such a row unless
/// backed by a `GateVerifier`-verified out-of-band receipt (`W3-01`).
pub fn ReleaseLinkRow::satisfied_formal(
  id : String,
  level : EvidenceLevel,
  backend? : String = "lean",
) -> ReleaseLinkRow {
  {
    id,
    is_l0_required_observation: false,
    is_foreign_contract: false,
    foreign_discharged: false,
    is_named_assumption: false,
    assumption_authorized: false,
    is_proof_axiomatized: false,
    states_program_value_prop: false,
    is_exempt_assumption: false,
    proposition: "",
    closure: Proved,
    receipt_verdict: Some(Proved),
    evidence_level: level,
    plain_uses: [],
    uses_any: [],
    given: [],
    backend,
    symbol_name: "",
    contract_digest: "",
    foreign_contract_ref: None,
    evidence_receipt_json: None,
    foreign_discharge_receipt_json: None,
    item_witness_receipt_json: None,
    joint_given_witness_receipt_json: None,
  }
}

///|
/// Construct a row backed by a real canonical `silverfire-evidence/2` proof
/// `ReceiptV2` bound to `tree_oid`, `symbol_name`, `contract_digest`, and
/// `issuer_id` (`W3-01`).
pub fn ReleaseLinkRow::verified_formal(
  id : String,
  level : EvidenceLevel,
  tree_oid~ : String,
  backend? : String = "lean",
  symbol_name? : String = "",
  contract_digest? : String = "",
  issuer_id? : String = "mars-ci-backend",
  checker_digest? : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  toolchain_digest? : String = "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
) -> ReleaseLinkRow {
  let rec_json : String? = match
    create_q11_evidence_receipt_v2(
      row_id=id,
      result=Proved,
      evidence_level=level,
      symbol_name~,
      contract_digest~,
      tree_oid~,
      backend~,
      checker_digest~,
      toolchain_digest~,
      issuer={ id: issuer_id, role: @ev.BackendLane },
      receipt_provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "audit", id],
        host: "local",
      },
    ) {
    Ok(r) => Some(r.to_canonical_json())
    Err(_) => None
  }
  {
    ..ReleaseLinkRow::satisfied_formal(id, level, backend~),
    symbol_name,
    contract_digest,
    evidence_receipt_json: rec_json,
  }
}

///|
/// Construct a foreign-contract row backed by BOTH a real `ReceiptV2` discharge
/// receipt AND a real `ReceiptV2` precondition witness (`W3-01`, `W3-02`, `Q11-02`).
pub fn ReleaseLinkRow::verified_foreign_discharged(
  id : String,
  level : EvidenceLevel,
  tree_oid~ : String,
  proposition~ : String,
  concrete_value~ : String,
  backend? : String = "easycrypt",
  symbol_name? : String = "",
  contract_digest? : String = "",
  foreign_contract_ref? : String = "",
  issuer_id? : String = "mars-ci-backend",
  checker_digest? : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  toolchain_digest? : String = "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
) -> ReleaseLinkRow {
  let effective_fc_ref = if q11_trim(foreign_contract_ref) != "" {
    q11_trim(foreign_contract_ref)
  } else {
    "fc." + id
  }
  let issuer : @ev.ReceiptIssuer = { id: issuer_id, role: @ev.BackendLane }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "discharge", id],
    host: "local",
  }
  let dis_json : String? = match
    create_q11_foreign_discharge_receipt_v2(
      row_id=id,
      foreign_contract_ref=effective_fc_ref,
      evidence_level=level,
      symbol_name~,
      contract_digest~,
      tree_oid~,
      backend~,
      checker_digest~,
      toolchain_digest~,
      issuer~,
      receipt_provenance=prov,
    ) {
    Ok(r) => Some(r.to_canonical_json())
    Err(_) => None
  }
  let wit_json : String? = match
    create_q11_witness_receipt_v2(
      row_id=id,
      witness_kind=Q11_WITNESS_KIND_ITEM,
      provenance=FormalInhabitation,
      concrete_value~,
      item_kind=Some(ForeignContractItem),
      proposition~,
      tree_oid~,
      backend~,
      checker_digest~,
      toolchain_digest~,
      issuer~,
      receipt_provenance=prov,
    ) {
    Ok(r) => Some(r.to_canonical_json())
    Err(_) => None
  }
  {
    ..ReleaseLinkRow::satisfied_formal(id, level, backend~),
    is_foreign_contract: true,
    foreign_discharged: true,
    proposition,
    symbol_name,
    contract_digest,
    foreign_contract_ref: Some(effective_fc_ref),
    foreign_discharge_receipt_json: dis_json,
    item_witness_receipt_json: wit_json,
  }
}

///|
/// Collect explicit expected envelope SHA-256 pairs for built-in in-memory
/// fixtures and unit tests (`W3-01`). NEVER called automatically by
/// `link_release_target` or CLI `--input`.
pub fn q11_fixture_receipt_envelopes(
  rows : Array[ReleaseLinkRow],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for r in rows {
    match r.evidence_receipt_json {
      Some(raw) => out.push((r.id, @ev.sha256_bytes_hex(@utf8.encode(raw))))
      None => ()
    }
    match r.foreign_discharge_receipt_json {
      Some(raw) =>
        out.push(("discharge:" + r.id, @ev.sha256_bytes_hex(@utf8.encode(raw))))
      None => ()
    }
    match r.item_witness_receipt_json {
      Some(raw) =>
        out.push(("witness:" + r.id, @ev.sha256_bytes_hex(@utf8.encode(raw))))
      None => ()
    }
    match r.joint_given_witness_receipt_json {
      Some(raw) =>
        out.push(("joint:" + r.id, @ev.sha256_bytes_hex(@utf8.encode(raw))))
      None => ()
    }
  }
  out
}

///|
/// Expected symbol contract digest entry (`Q11-17`, `Q11-18`).
#derive(Eq, Debug)
pub(all) struct ExpectedContractDigest {
  symbol_name : String
  expected_digest : String
}

///|
/// Full release-link evaluation input (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`, `W3-01`).
#derive(Eq, Debug)
pub(all) struct ReleaseLinkRequest {
  release_target : String
  rows : Array[ReleaseLinkRow]
  authorized_named_assumptions : Array[String]
  expected_contract_digests : Array[ExpectedContractDigest]
  expected_foreign_contracts : Array[(String, String)]
  expected_checker_digests : Array[String]
  expected_toolchain_digests : Array[String]
  prior_soundness_ledger : @ev.SoundnessRecordLedger?
  soundness_ledger : @ev.SoundnessRecordLedger?
  trusted_issuers : Array[String]
  expected_receipt_envelopes : Array[(String, String)]
  trusted_receipt_jsons : Array[String]
  graph_source_sha256 : String
  tree_oid : String
  dirty_count : Int
  toolchain_digest : String
  checker_digest : String
}

///|
pub fn ReleaseLinkRequest::empty(
  release_target : String,
  tree_oid : String,
) -> ReleaseLinkRequest {
  {
    release_target,
    rows: [],
    authorized_named_assumptions: [],
    expected_contract_digests: [],
    expected_foreign_contracts: [],
    expected_checker_digests: [],
    expected_toolchain_digests: [],
    prior_soundness_ledger: None,
    soundness_ledger: None,
    trusted_issuers: [],
    expected_receipt_envelopes: [],
    trusted_receipt_jsons: [],
    graph_source_sha256: "",
    tree_oid,
    dirty_count: 0,
    toolchain_digest: "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    checker_digest: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  }
}

///|
/// One traversed full release path recorded on the link Receipt (`Q11-13`, `Q11-15`).
#derive(Eq, Debug)
pub(all) struct ReleasePathRecord {
  nodes : Array[String]
  weakest_level : EvidenceLevel
  reaches_unsatisfied_obligation : Bool
  reaches_failed : Bool
}

///|
/// Contract-digest proof gate verdict (`Q11-17`, `Q11-18`).
#derive(Eq, Debug)
pub(all) struct ContractDigestGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  error_code : String
  mismatches : Array[String]
}

///|
/// Check contract-digest gate (`Q11-17`, `Q11-18`):
/// - Rejects empty `expected_contract_digests` (`ContractDigestMismatch`, `Q11-18`).
/// - Rejects any contract-digest change or missing symbol (`ContractDigestMismatch`, `Q11-17`).
/// Governed directly by `@proofs.q11_contract_digest_gate_admissible`.
pub fn check_contract_digest_gate(
  rows : Array[ReleaseLinkRow],
  expected_contract_digests : Array[ExpectedContractDigest],
) -> ContractDigestGateResult {
  let mismatches : Array[String] = []
  let expected_count = expected_contract_digests.length()
  let mut all_valid_hex = true
  let expected_map : Map[String, String] = Map([])
  for exp in expected_contract_digests {
    let sym = q11_trim(exp.symbol_name)
    let dig = q11_trim(exp.expected_digest)
    if sym == "" || !q11_is_hex64(dig) {
      all_valid_hex = false
      mismatches.push(
        "ContractDigestMismatch: malformed expected digest entry for '" +
        sym +
        "'",
      )
    } else if expected_map.contains(sym) &&
      expected_map.get(sym).unwrap_or("") != dig {
      all_valid_hex = false
      mismatches.push(
        "ContractDigestMismatch: conflicting expected digests for symbol '" +
        sym +
        "'",
      )
    } else {
      expected_map[sym] = dig
    }
  }
  let actual_map : Map[String, String] = Map([])
  let mut mismatch_count = 0
  let mut unexpected_count = 0
  for r in rows {
    let sym = q11_trim(r.symbol_name)
    let dig = q11_trim(r.contract_digest)
    if sym != "" {
      if !q11_is_hex64(dig) {
        mismatch_count = mismatch_count + 1
        mismatches.push(
          "ContractDigestMismatch: row '" +
          r.id +
          "' symbol '" +
          sym +
          "' has invalid contract_digest '" +
          dig +
          "'",
        )
      } else {
        actual_map[sym] = dig
        match expected_map.get(sym) {
          Some(exp_dig) =>
            if exp_dig != dig {
              mismatch_count = mismatch_count + 1
              mismatches.push(
                "ContractDigestMismatch: symbol '" +
                sym +
                "' expected=" +
                exp_dig +
                " actual=" +
                dig,
              )
            }
          None => {
            unexpected_count = unexpected_count + 1
            mismatches.push(
              "ContractDigestMismatch: symbol '" +
              sym +
              "' missing from expected contract digest list",
            )
          }
        }
      }
    }
  }
  let mut missing_symbol_count = 0
  for exp in expected_contract_digests {
    let sym = q11_trim(exp.symbol_name)
    if sym != "" && !actual_map.contains(sym) {
      missing_symbol_count = missing_symbol_count + 1
      mismatches.push(
        "ContractDigestMismatch: expected symbol '" +
        sym +
        "' absent from release target",
      )
    }
  }
  if expected_count == 0 {
    mismatches.push(
      "ContractDigestMismatch: expected contract digest list must be non-empty (Q11-18)",
    )
  }
  let ok = @proofs.q11_contract_digest_gate_admissible(
    expected_count, all_valid_hex, mismatch_count, missing_symbol_count, unexpected_count,
  )
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    error_code: if ok {
      ""
    } else {
      "ContractDigestMismatch"
    },
    mismatches,
  }
}

///|
/// Authoritative output of the E4/E5 release path linker (`Q11-07`..`Q11-18`,
/// `Q11-25`..`Q11-28`), including a real canonical `silverfire-evidence/2` link `ReceiptV2`.
#derive(Eq, Debug)
pub(all) struct ReleaseLinkResult {
  verdict : EvidenceVerdict
  release_target : String
  traversed_rows : Array[String]
  skipped_unselected_members : Array[String]
  all_paths : Array[ReleasePathRecord]
  unsatisfied_obligation_paths : Array[Array[String]]
  leftover_premises : Array[String]
  active_named_assumptions : Array[String]
  caller_preserved_levels : Array[(String, EvidenceLevel)]
  used_backends : Array[String]
  contract_digest_gate : ContractDigestGateResult
  soundness_gate_ok : Bool
  blocking_soundness_faults : Array[String]
  verified_input_receipt_digests : Array[String]
  error_codes : Array[String]
  link_receipt : @ev.ReceiptV2?
}

///|
fn q11_row_is_failed(r : ReleaseLinkRow) -> Bool {
  if r.is_l0_required_observation {
    return false
  }
  if r.closure == Failed {
    return true
  }
  match r.receipt_verdict {
    Some(Failed) | Some(Disproved) | Some(Counterexample) => true
    _ => false
  }
}

///|
fn q11_row_is_satisfied_obligation(r : ReleaseLinkRow) -> Bool {
  if q11_row_is_failed(r) {
    return false
  }
  if r.is_foreign_contract {
    return r.foreign_discharged
  }
  match r.closure {
    Proved | ModelProved | ImplementationProved => true
    _ => false
  }
}

///|
fn q11_row_is_authorized_listed_assumption(
  r : ReleaseLinkRow,
  auth_set : Map[String, Bool],
) -> Bool {
  r.is_named_assumption &&
  r.assumption_authorized &&
  auth_set.contains(r.id) &&
  !q11_row_is_failed(r) &&
  r.closure != Refuted
}

///|
priv struct LinkWalkState {
  row_map : Map[String, ReleaseLinkRow]
  auth_set : Map[String, Bool]
  tree_oid : String
  verifier : @ev.GateVerifier
  attachment_store : @ev.AttachmentStore
  read_store : @ev.ReadStore?
  env_map : Map[String, String]
  direct_env_set : Map[String, Bool]
  expected_checker_set : Map[String, Bool]
  expected_toolchain_set : Map[String, Bool]
  item_witness_map : Map[String, String]
  joint_witness_map : Map[String, String]
  verified_input_receipts_set : Map[String, Bool]
  witness_checked_rows : Map[String, Bool]
  traversed_set : Map[String, Bool]
  skipped_unselected_set : Map[String, Bool]
  used_backends_set : Map[String, Bool]
  leftover_premises_set : Map[String, Bool]
  active_assumptions_set : Map[String, Bool]
  caller_levels_map : Map[String, EvidenceLevel]
  all_paths : Array[ReleasePathRecord]
  unsatisfied_paths_seen : Map[String, Bool]
  unsatisfied_obligation_paths : Array[Array[String]]
  error_codes : Array[String]
  mut invalid_input : Bool
  mut any_undischarged_group_all_failed : Bool
  mut has_unsatisfied_release_obligation : Bool
  mut has_unsatisfied_unlisted_given : Bool
}

///|
priv struct SubtreeOutcome {
  reaches_active_fail : Bool
  reaches_unsatisfied : Bool
}

///|
fn q11_record_unsatisfied_path(
  st : LinkWalkState,
  path : Array[String],
) -> Unit {
  let key = q11_join_path_nodes(path)
  if !st.unsatisfied_paths_seen.contains(key) {
    st.unsatisfied_paths_seen[key] = true
    st.unsatisfied_obligation_paths.push(q11_copy_strings(path))
  }
}

///|
/// Pure read-only qualification check for a `USES ANY` member (`W3-04`, `Q11-07`,
/// `Q11-08`). Establishes from checked row evidence whether `row_id` (and its
/// active transitive closure) is genuinely satisfied BEFORE allowing
/// `selected_member` to narrow traversal.
fn q11_member_qualifies(
  st : LinkWalkState,
  row_id : String,
  reached_via_given : Bool,
  visiting : Map[String, Bool],
) -> Bool {
  if visiting.contains(row_id) {
    return false
  }
  let row = match st.row_map.get(row_id) {
    Some(r) => r
    None => return false
  }
  if row.is_l0_required_observation {
    return false
  }
  if q11_row_is_failed(row) || row.closure == Refuted {
    return false
  }
  let self_ok = if reached_via_given {
    if row.is_named_assumption {
      q11_row_is_authorized_listed_assumption(row, st.auth_set)
    } else {
      q11_row_is_satisfied_obligation(row)
    }
  } else {
    q11_row_is_satisfied_obligation(row) ||
    q11_row_is_authorized_listed_assumption(row, st.auth_set)
  }
  if !self_ok {
    return false
  }
  visiting[row_id] = true
  let mut ok = true
  for u in row.plain_uses {
    match st.row_map.get(u) {
      Some(dep) =>
        if dep.is_l0_required_observation {
          continue
        }
      None => ()
    }
    if !q11_member_qualifies(st, u, false, visiting) {
      ok = false
      break
    }
  }
  if ok {
    for g in row.given {
      match st.row_map.get(g) {
        Some(dep) =>
          if dep.is_l0_required_observation {
            continue
          }
        None => ()
      }
      if !q11_member_qualifies(st, g, true, visiting) {
        ok = false
        break
      }
    }
  }
  if ok {
    for sub_grp in row.uses_any {
      match sub_grp.selected_member {
        Some(sm) => {
          let mut found = false
          for m in sub_grp.members {
            if m == sm {
              found = true
              break
            }
          }
          if !found || !q11_member_qualifies(st, sm, false, visiting) {
            ok = false
            break
          }
        }
        None => {
          ok = false
          break
        }
      }
    }
  }
  visiting.remove(row_id)
  ok
}

///|
fn q11_walk_node(
  st : LinkWalkState,
  row_id : String,
  path : Array[String],
  acc_weakest_rank : Int,
  reached_via_given : Bool,
  in_stack : Map[String, Bool],
) -> SubtreeOutcome {
  if in_stack.contains(row_id) {
    st.invalid_input = true
    st.error_codes.push("release-link-cycle:" + row_id)
    return { reaches_active_fail: true, reaches_unsatisfied: true }
  }
  let row = match st.row_map.get(row_id) {
    Some(r) => r
    None => {
      st.invalid_input = true
      st.error_codes.push("missing-row:" + row_id)
      return { reaches_active_fail: true, reaches_unsatisfied: true }
    }
  }
  // L0 required observation rows remain strictly outside Q11-09 path walks
  if row.is_l0_required_observation {
    return { reaches_active_fail: false, reaches_unsatisfied: false }
  }
  let cur_path = q11_copy_strings(path)
  cur_path.push(row_id)
  st.traversed_set[row_id] = true
  if q11_trim(row.backend) != "" {
    st.used_backends_set[q11_trim(row.backend).to_lower()] = true
  }
  // Computed refuted statement cannot serve as a GIVEN premise (Q11-07, Q11-12)
  if reached_via_given && row.closure == Refuted {
    st.invalid_input = true
    st.error_codes.push("refuted-given-premise:" + row_id)
    return { reaches_active_fail: true, reaches_unsatisfied: true }
  }
  // W3-01: Invoke BOTH item witness checks AND joint GIVEN witness checks inside
  // the release linker for every traversed row!
  if !st.witness_checked_rows.contains(row_id) {
    st.witness_checked_rows[row_id] = true
    let item_kind_opt : WitnessItemKind? = if row.is_foreign_contract {
      Some(ForeignContractItem)
    } else if row.is_proof_axiomatized {
      Some(ProofAxiomatizedItem)
    } else if row.states_program_value_prop {
      Some(AssumedProgramValueProp)
    } else if row.is_named_assumption && !row.is_exempt_assumption {
      Some(AssumedProgramValueProp)
    } else {
      None
    }
    let item_wit_opt : String? = match row.item_witness_receipt_json {
      Some(j) => Some(j)
      None => st.item_witness_map.get(row.id)
    }
    match item_kind_opt {
      Some(ik) => {
        let exp_env = match item_wit_opt {
          Some(raw_w) =>
            q11_resolve_expected_envelope(
              st.env_map,
              st.direct_env_set,
              raw_w,
              ["witness:" + row.id],
            )
          None => ""
        }
        let wres = check_item_witness(
          {
            row_id: row.id,
            item_kind: ik,
            states_program_value_prop: row.states_program_value_prop,
            proposition: row.proposition,
            witness_receipt_json: item_wit_opt,
          },
          expected_tree=st.tree_oid,
          verifier=Some(st.verifier),
          expected_envelope_sha256=exp_env,
          attachment_store=Some(st.attachment_store),
          read_store=st.read_store,
        )
        if !wres.ok {
          st.invalid_input = true
          st.error_codes.push(
            "Q11[item-witness-failed]:" + row.id + ":" + wres.rejection_code,
          )
        } else {
          match item_wit_opt {
            Some(wj) =>
              match @ev.parse_receipt_v2_json(wj) {
                Ok(wr) =>
                  if q11_check_receipt_tool_digests(
                    wr,
                    row.id,
                    st.expected_checker_set,
                    st.expected_toolchain_set,
                    st.error_codes,
                  ) {
                    st.verified_input_receipts_set[wr.receipt_sha256()] = true
                  } else {
                    st.invalid_input = true
                  }
                Err(_) => {
                  st.invalid_input = true
                  st.error_codes.push(
                    "Q11[item-witness-failed]:" + row.id + ":decode-failed",
                  )
                }
              }
            None => ()
          }
        }
      }
      None =>
        match item_wit_opt {
          Some(wj) => {
            let exp_env = q11_resolve_expected_envelope(
              st.env_map,
              st.direct_env_set,
              wj,
              ["witness:" + row.id],
            )
            let wres = check_item_witness(
              {
                row_id: row.id,
                item_kind: HardnessOrHardwareAssumption,
                states_program_value_prop: row.states_program_value_prop,
                proposition: row.proposition,
                witness_receipt_json: Some(wj),
              },
              expected_tree=st.tree_oid,
              verifier=Some(st.verifier),
              expected_envelope_sha256=exp_env,
              attachment_store=Some(st.attachment_store),
              read_store=st.read_store,
            )
            if !wres.ok {
              st.invalid_input = true
              st.error_codes.push(
                "Q11[item-witness-failed]:" + row.id + ":" + wres.rejection_code,
              )
            } else {
              match @ev.parse_receipt_v2_json(wj) {
                Ok(wr) =>
                  if q11_check_receipt_tool_digests(
                    wr,
                    row.id,
                    st.expected_checker_set,
                    st.expected_toolchain_set,
                    st.error_codes,
                  ) {
                    st.verified_input_receipts_set[wr.receipt_sha256()] = true
                  } else {
                    st.invalid_input = true
                  }
                Err(_) => {
                  st.invalid_input = true
                  st.error_codes.push(
                    "Q11[item-witness-failed]:" + row.id + ":decode-failed",
                  )
                }
              }
            }
          }
          None => ()
        }
    }
    // Joint GIVEN witness check for all non-exempt GIVEN premises of this row (Q11-06, W3-01)
    let non_exempt_givens : Array[String] = []
    let given_props : Array[(String, String)] = []
    for g in row.given {
      match st.row_map.get(g) {
        Some(g_row) => {
          if g_row.is_l0_required_observation {
            continue
          }
          if g_row.is_named_assumption &&
            g_row.is_exempt_assumption &&
            !g_row.states_program_value_prop {
            continue
          }
          if g_row.closure == Refuted || q11_row_is_failed(g_row) {
            continue
          }
          non_exempt_givens.push(g)
          given_props.push((g, g_row.proposition))
        }
        None => ()
      }
    }
    if !non_exempt_givens.is_empty() {
      let jw_opt : String? = match row.joint_given_witness_receipt_json {
        Some(j) => Some(j)
        None => st.joint_witness_map.get(row.id)
      }
      let exp_env = match jw_opt {
        Some(raw_j) =>
          q11_resolve_expected_envelope(
            st.env_map,
            st.direct_env_set,
            raw_j,
            ["joint:" + row.id],
          )
        None => ""
      }
      let jres = check_row_joint_given_witness(
        row_id=row.id,
        given_premises=non_exempt_givens,
        premise_propositions=given_props,
        joint_witness_receipt_json=jw_opt,
        expected_tree=st.tree_oid,
        verifier=Some(st.verifier),
        expected_envelope_sha256=exp_env,
        attachment_store=Some(st.attachment_store),
        read_store=st.read_store,
      )
      if !jres.ok {
        st.invalid_input = true
        st.error_codes.push(
          "Q11[joint-given-witness-failed]:" +
          row.id +
          ":" +
          jres.rejection_code,
        )
      } else {
        match jw_opt {
          Some(jw) =>
            match @ev.parse_receipt_v2_json(jw) {
              Ok(jr) =>
                if q11_check_receipt_tool_digests(
                  jr,
                  row.id,
                  st.expected_checker_set,
                  st.expected_toolchain_set,
                  st.error_codes,
                ) {
                  st.verified_input_receipts_set[jr.receipt_sha256()] = true
                } else {
                  st.invalid_input = true
                }
              Err(_) => {
                st.invalid_input = true
                st.error_codes.push(
                  "Q11[joint-given-witness-failed]:" + row.id + ":decode-failed",
                )
              }
            }
          None => ()
        }
      }
    }
  }
  let cur_weakest_rank = if path.is_empty() {
    row.evidence_level.to_rank()
  } else {
    @proofs.q11_path_weakest_level_rank(
      acc_weakest_rank,
      row.evidence_level.to_rank(),
    )
  }
  // Record caller preserved level (never lowered by a discharged foreign contract, Q11-16)
  let mut preserved_rank = row.evidence_level.to_rank()
  let self_failed = q11_row_is_failed(row)
  let mut self_unsatisfied = false
  if reached_via_given {
    if self_failed {
      st.error_codes.push("failed-given-premise-precedence")
    }
    if row.is_named_assumption {
      if q11_row_is_authorized_listed_assumption(row, st.auth_set) {
        st.active_assumptions_set[row.id] = true
      } else {
        st.leftover_premises_set[row.id] = true
        if !self_failed {
          st.has_unsatisfied_unlisted_given = true
          self_unsatisfied = true
        }
      }
    } else if !q11_row_is_satisfied_obligation(row) {
      st.leftover_premises_set[row.id] = true
      if !self_failed {
        st.has_unsatisfied_unlisted_given = true
        self_unsatisfied = true
      }
    }
  } else {
    if row.is_named_assumption &&
      q11_row_is_authorized_listed_assumption(row, st.auth_set) {
      st.active_assumptions_set[row.id] = true
    } else if !q11_row_is_satisfied_obligation(row) {
      self_unsatisfied = true
      st.has_unsatisfied_release_obligation = true
      q11_record_unsatisfied_path(st, cur_path)
      if row.is_foreign_contract && !row.foreign_discharged {
        st.leftover_premises_set[row.id] = true
      }
    }
  }
  in_stack[row_id] = true
  let mut child_active_failed = false
  let mut child_unsatisfied = false
  let mut has_traversed_child = false

  // 1. Plain USES edges (Q11-07, Q11-09, Q11-15, Q11-16)
  for u in row.plain_uses {
    match st.row_map.get(u) {
      Some(dep) => {
        if dep.is_l0_required_observation {
          continue
        }
        if dep.is_foreign_contract {
          preserved_rank = @proofs.q11_caller_level_across_foreign_contract(
            preserved_rank,
            dep.foreign_discharged,
            dep.evidence_level.to_rank(),
          )
        }
      }
      None => ()
    }
    has_traversed_child = true
    let sub = q11_walk_node(
      st, u, cur_path, cur_weakest_rank, false, in_stack,
    )
    if sub.reaches_active_fail {
      child_active_failed = true
    }
    if sub.reaches_unsatisfied {
      child_unsatisfied = true
    }
  }

  // 2. GIVEN premise edges (Q11-07, Q11-09, Q11-12, Q11-14, Q11-26..28)
  for g in row.given {
    match st.row_map.get(g) {
      Some(dep) => {
        if dep.is_l0_required_observation {
          continue
        }
        if dep.is_foreign_contract {
          preserved_rank = @proofs.q11_caller_level_across_foreign_contract(
            preserved_rank,
            dep.foreign_discharged,
            dep.evidence_level.to_rank(),
          )
        }
      }
      None => ()
    }
    has_traversed_child = true
    let sub = q11_walk_node(st, g, cur_path, cur_weakest_rank, true, in_stack)
    if sub.reaches_active_fail {
      child_active_failed = true
    }
    if sub.reaches_unsatisfied {
      child_unsatisfied = true
    }
  }

  // 3. USES ANY groups (Q11-07 discharged -> selected only; Q11-08 undischarged -> all members; Q11-10 all-failed; W3-04 qualification check before narrowing)
  for grp in row.uses_any {
    match grp.selected_member {
      Some(sel) => {
        let mut sel_in_group = false
        for m in grp.members {
          if m == sel {
            sel_in_group = true
          }
        }
        if !sel_in_group {
          st.invalid_input = true
          st.error_codes.push("selected-uses-any-not-in-group:" + sel)
          child_active_failed = true
        } else {
          let qual_visiting : Map[String, Bool] = Map([])
          for k, _ in in_stack {
            qual_visiting[k] = true
          }
          let sel_qualifies = q11_member_qualifies(
            st, sel, false, qual_visiting,
          )
          if sel_qualifies {
            for m in grp.members {
              if m != sel {
                st.skipped_unselected_set[m] = true
              }
            }
            has_traversed_child = true
            let sub = q11_walk_node(
              st, sel, cur_path, cur_weakest_rank, false, in_stack,
            )
            if sub.reaches_active_fail {
              child_active_failed = true
            }
            if sub.reaches_unsatisfied {
              child_unsatisfied = true
            }
          } else {
            // W3-04: Unqualified selected_member MUST be rejected AND MUST NOT hide
            // any sibling member path in the group!
            st.invalid_input = true
            st.error_codes.push("Q11[unqualified-uses-any-selection]:" + sel)
            st.has_unsatisfied_release_obligation = true
            let mut all_members_failed = true
            for m in grp.members {
              has_traversed_child = true
              let sub = q11_walk_node(
                st, m, cur_path, cur_weakest_rank, false, in_stack,
              )
              if !sub.reaches_active_fail {
                all_members_failed = false
              }
              if sub.reaches_unsatisfied {
                child_unsatisfied = true
              }
            }
            if all_members_failed {
              st.any_undischarged_group_all_failed = true
            }
            child_active_failed = true
            child_unsatisfied = true
          }
        }
      }
      None => {
        // Undischarged USES ANY group: follow EVERY member (Q11-08)
        if grp.members.is_empty() {
          st.invalid_input = true
          st.error_codes.push("empty-uses-any-group:" + row_id)
          child_active_failed = true
        } else {
          st.has_unsatisfied_release_obligation = true
          let mut all_members_failed = true
          for m in grp.members {
            has_traversed_child = true
            let sub = q11_walk_node(
              st, m, cur_path, cur_weakest_rank, false, in_stack,
            )
            if !sub.reaches_active_fail {
              all_members_failed = false
            }
            if sub.reaches_unsatisfied {
              child_unsatisfied = true
            }
          }
          if all_members_failed {
            // Q11-10: Every member of undischarged USES ANY group reached a failed row
            st.any_undischarged_group_all_failed = true
            st.error_codes.push("all-undischarged-uses-any-failed")
            child_active_failed = true
          } else {
            // Mixed undischarged group (e.g. one failed + one owed) does NOT trigger Q11-09 or Q11-10!
            child_unsatisfied = true
          }
        }
      }
    }
  }

  in_stack.remove(row_id)
  st.caller_levels_map[row_id] = EvidenceLevel::from_rank(preserved_rank)
  let total_fail = self_failed || child_active_failed
  let total_unsat = self_unsatisfied || child_unsatisfied
  if !has_traversed_child {
    st.all_paths.push({
      nodes: cur_path,
      weakest_level: EvidenceLevel::from_rank(cur_weakest_rank),
      reaches_unsatisfied_obligation: self_unsatisfied,
      reaches_failed: self_failed,
    })
  }
  { reaches_active_fail: total_fail, reaches_unsatisfied: total_unsat }
}

///|
/// Require measured clean execution context on every trusted receipt (`W3-01`):
/// - `dirty_count == 0`
/// - `provenance.exit_code == 0`
/// - non-empty `provenance.tool`, `provenance.host`, and `provenance.command`
fn q11_check_receipt_clean_context(
  rec : @ev.ReceiptV2,
  row_id : String,
) -> Result[Unit, String] {
  if rec.dirty_count() != 0 {
    return Err("Q11[dirty-receipt-rejected]:" + row_id)
  }
  let prov = rec.provenance()
  if prov.exit_code != 0 {
    return Err("Q11[nonzero-receipt-exit-code]:" + row_id)
  }
  if q11_trim(prov.tool) == "" ||
    q11_trim(prov.host) == "" ||
    prov.command.is_empty() {
    return Err("Q11[incomplete-receipt-provenance]:" + row_id)
  }
  let mut has_nonempty_cmd = false
  for arg in prov.command {
    if q11_trim(arg) != "" {
      has_nonempty_cmd = true
      break
    }
  }
  if !has_nonempty_cmd {
    return Err("Q11[incomplete-receipt-provenance]:" + row_id)
  }
  Ok(())
}

///|
/// Strict allowlist of formal proof methods eligible to credit a row proof (`W3-01`).
/// Explicitly rejects `"smoke"`, `"test"`, `"unit-test"`, `"mars-check"`, etc.
fn q11_is_allowed_formal_proof_method(method_name : String) -> Bool {
  match q11_trim(method_name).to_lower() {
    "formal-proof-audit"
    | "moon-prove"
    | "lean4-audit"
    | "lean-audit"
    | "easycrypt-proof"
    | "quint-verify"
    | "cbmc-verify"
    | "smt-proof"
    | "formal-proof"
    | "mars-audit"
    | "veil-proof"
    | "cryptoline-verify"
    | "saw-verify"
    | "binsec-verify" => true
    _ => false
  }
}

///|
/// Strict allowlist of formal verification backends eligible to credit a row proof (`W3-01`).
/// Explicitly rejects `"test"`, `"smoke"`, etc.
fn q11_is_allowed_formal_backend(backend : String) -> Bool {
  match q11_trim(backend).to_lower() {
    "lean"
    | "lean4"
    | "moon-prove"
    | "moon_prove"
    | "easycrypt"
    | "quint"
    | "veil"
    | "cbmc"
    | "bitwuzla"
    | "smt"
    | "z3"
    | "cvc5"
    | "cryptoline"
    | "saw"
    | "binsec"
    | "mars1"
    | "mars" => true
    _ => false
  }
}

///|
/// Resolve an independently supplied expected envelope SHA-256 for `raw_json`
/// strictly from `env_map` (keyed entries) or `direct_env_set` (bare 64-hex
/// `--expected-envelope <sha256>` entries). NEVER falls back to hashing
/// untrusted receipt bytes when absent (`W3-01`).
fn q11_resolve_expected_envelope(
  env_map : Map[String, String],
  direct_env_set : Map[String, Bool],
  raw_json : String,
  candidate_keys : Array[String],
) -> String {
  for k in candidate_keys {
    match env_map.get(k) {
      Some(h) => return h
      None => ()
    }
  }
  let actual = @ev.sha256_bytes_hex(@utf8.encode(raw_json))
  if direct_env_set.contains(actual) {
    actual
  } else {
    ""
  }
}

///|
/// Require independently specified acceptable `checker_digest` and
/// `toolchain_digest` allowlists for EVERY credited input receipt (`W3-01`).
/// NEVER borrows digests from input receipts or falls back when empty.
fn q11_check_receipt_tool_digests(
  rec : @ev.ReceiptV2,
  row_id : String,
  expected_checker_set : Map[String, Bool],
  expected_toolchain_set : Map[String, Bool],
  error_codes : Array[String],
) -> Bool {
  let mut ok = true
  let cd = q11_trim(rec.checker_digest())
  if expected_checker_set.is_empty() || !expected_checker_set.contains(cd) {
    ok = false
    error_codes.push("Q11[untrusted-checker-digest]:" + row_id)
  }
  let td = q11_trim(rec.toolchain_digest())
  if expected_toolchain_set.is_empty() || !expected_toolchain_set.contains(td) {
    ok = false
    error_codes.push("Q11[untrusted-toolchain-digest]:" + row_id)
  }
  ok
}

///|
fn q11_verify_receipt_with_gate(
  gv : @ev.GateVerifier,
  raw_json : String,
  expected_envelope_sha256 : String,
  attachment_store~ : @ev.AttachmentStore,
  read_store~ : @ev.ReadStore?,
) -> Result[@ev.VerifiedReceipt, String] {
  let exp_env = q11_trim(expected_envelope_sha256)
  if !q11_is_hex64(exp_env) {
    return Err("Q11[missing-expected-envelope]")
  }
  let raw_bytes = @utf8.encode(raw_json)
  match
    gv.ingest_receipt_bytes(
      raw_bytes,
      attachment_store~,
      expected_envelope_sha256=exp_env,
      read_store~,
    ) {
    Ok(vr) => Ok(vr)
    Err(e) => Err(@debug.to_string(e))
  }
}

///|
fn q11_receipt_matches_row_contract(
  rec : @ev.ReceiptV2,
  row : ReleaseLinkRow,
  tree_oid : String,
  contract_ext_key : String,
  symbol_ext_key : String,
) -> Bool {
  if rec.kind() != @ev.Evidence {
    return false
  }
  if rec.row() != row.id {
    return false
  }
  if !@ev.is_valid_nonzero_tree_sha(rec.tree()) || rec.tree() != tree_oid {
    return false
  }
  let exts = rec.extensions()
  let sym = q11_trim(row.symbol_name)
  let dig = q11_trim(row.contract_digest)
  if sym != "" {
    match q11_ext_string(exts, symbol_ext_key) {
      Some(rsym) => if q11_trim(rsym) != sym { return false }
      None => ()
    }
  }
  if dig != "" {
    match q11_ext_string(exts, contract_ext_key) {
      Some(rdig) => if q11_trim(rdig) != dig { return false }
      None => return false
    }
  }
  true
}

///|
/// Execute the full E4/E5 release path linker + contract-digest gate +
/// SoundnessRecord gate + canonical `silverfire-evidence/2` link `ReceiptV2`
/// emission (`Q11-07`..`Q11-18`, `Q11-25`..`Q11-28`, `W3-01`..`W3-05`).
pub fn link_release_target(
  req : ReleaseLinkRequest,
  attachment_store? : @ev.AttachmentStore? = None,
  read_store? : @ev.ReadStore? = None,
) -> ReleaseLinkResult {
  let eff_att = match attachment_store {
    Some(s) => s
    None => @ev.AttachmentStore::new()
  }
  let issuers = @ev.IssuerRegistry::new()
  for issuer_id in req.trusted_issuers {
    let tid = q11_trim(issuer_id)
    if tid != "" {
      issuers.register_backend_lane(tid)
    }
  }
  let catalog_sha = if q11_is_hex64(req.checker_digest) {
    req.checker_digest
  } else {
    @ev.sha256_utf8_hex(req.checker_digest)
  }
  let catalog = @ev.TrustCatalog::new(
    catalog_name="silverfire-release-link",
    catalog_sha256=catalog_sha,
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=catalog)
  let env_map : Map[String, String] = Map([])
  let direct_env_set : Map[String, Bool] = Map([])
  let error_codes : Array[String] = []
  let mut invalid_input = false
  for pair in req.expected_receipt_envelopes {
    let (k_raw, v_raw) = pair
    let k = q11_trim(k_raw)
    let v = q11_trim(v_raw)
    if !q11_is_hex64(v) {
      invalid_input = true
      error_codes.push("Q11[invalid-expected-envelope]:" + k)
      continue
    }
    if k == "" || k == "*" {
      direct_env_set[v] = true
    } else {
      match env_map.get(k) {
        Some(prev) =>
          if prev != v {
            invalid_input = true
            error_codes.push("Q11[conflicting-expected-envelope]:" + k)
          }
        None => env_map[k] = v
      }
    }
  }

  let auth_set : Map[String, Bool] = Map([])
  for a in req.authorized_named_assumptions {
    auth_set[a] = true
  }

  // W3-01: Independently specified expected foreign contract identities and
  // acceptable checker/toolchain digest allowlists for credited input receipts.
  let expected_fc_map : Map[String, String] = Map([])
  for pair in req.expected_foreign_contracts {
    let (rid_raw, fc_raw) = pair
    let rid = q11_trim(rid_raw)
    let fc = q11_trim(fc_raw)
    if rid == "" || fc == "" || fc.to_lower() == "none" {
      invalid_input = true
      error_codes.push("Q11[invalid-expected-foreign-contract]:" + rid)
      continue
    }
    match expected_fc_map.get(rid) {
      Some(prev) =>
        if prev != fc {
          invalid_input = true
          error_codes.push("Q11[conflicting-expected-foreign-contract]:" + rid)
        }
      None => expected_fc_map[rid] = fc
    }
  }
  let expected_checker_set : Map[String, Bool] = Map([])
  for cd_raw in req.expected_checker_digests {
    let cd = q11_trim(cd_raw)
    if !@ev.is_valid_sha256_digest(cd) {
      invalid_input = true
      error_codes.push("Q11[invalid-expected-checker-digest]:" + cd)
    } else {
      expected_checker_set[cd] = true
    }
  }
  let expected_toolchain_set : Map[String, Bool] = Map([])
  for td_raw in req.expected_toolchain_digests {
    let td = q11_trim(td_raw)
    if !@ev.is_valid_sha256_digest(td) {
      invalid_input = true
      error_codes.push("Q11[invalid-expected-toolchain-digest]:" + td)
    } else {
      expected_toolchain_set[td] = true
    }
  }

  if !@ev.is_valid_nonzero_tree_sha(req.tree_oid) {
    invalid_input = true
    error_codes.push("invalid-tree-oid")
  }

  // Verify and index out-of-band trusted receipts through libs/evidence GateVerifier (W3-01)
  let verified_row_receipts : Map[String, @ev.VerifiedReceipt] = Map([])
  let verified_discharge_receipts : Map[String, @ev.VerifiedReceipt] = Map([])
  let item_witness_map : Map[String, String] = Map([])
  let joint_witness_map : Map[String, String] = Map([])
  let verified_input_receipts_set : Map[String, Bool] = Map([])

  for raw_rec in req.trusted_receipt_jsons {
    // Require an independently supplied expected envelope (keyed or direct 64-hex);
    // NEVER fall back to hashing untrusted receipt bytes (W3-01).
    let prelim_env = match @ev.parse_receipt_v2_json(raw_rec) {
      Ok(pr) => {
        let exts = pr.extensions()
        if q11_ext_string(exts, "x-discharge.kind") ==
          Some(Q11_DISCHARGE_KIND_FOREIGN) {
          q11_resolve_expected_envelope(env_map, direct_env_set, raw_rec, [
            "discharge:" + pr.row(),
            pr.row(),
          ])
        } else if q11_ext_string(exts, "x-witness.kind") ==
          Some(Q11_WITNESS_KIND_ITEM) {
          q11_resolve_expected_envelope(env_map, direct_env_set, raw_rec, [
            "witness:" + pr.row(),
          ])
        } else if q11_ext_string(exts, "x-witness.kind") ==
          Some(Q11_WITNESS_KIND_JOINT_GIVEN) {
          q11_resolve_expected_envelope(env_map, direct_env_set, raw_rec, [
            "joint:" + pr.row(),
          ])
        } else {
          q11_resolve_expected_envelope(env_map, direct_env_set, raw_rec, [
            pr.row(),
          ])
        }
      }
      Err(_) =>
        q11_resolve_expected_envelope(env_map, direct_env_set, raw_rec, [])
    }
    match
      q11_verify_receipt_with_gate(
        gv,
        raw_rec,
        prelim_env,
        attachment_store=eff_att,
        read_store~,
      ) {
      Err(err) => {
        invalid_input = true
        if err.has_prefix("Q11[missing-expected-envelope]") {
          error_codes.push(err)
        } else {
          error_codes.push("Q11[unverified-trusted-receipt]:" + err)
        }
      }
      Ok(vr) => {
        let rec = vr.receipt()
        let exts = rec.extensions()
        let row_key = rec.row()
        match q11_check_receipt_clean_context(rec, row_key) {
          Err(code) => {
            invalid_input = true
            error_codes.push(code)
          }
          Ok(_) => ()
        }
        if q11_ext_string(exts, "x-discharge.kind") ==
          Some(Q11_DISCHARGE_KIND_FOREIGN) {
          if verified_discharge_receipts.contains(row_key) {
            invalid_input = true
            error_codes.push("Q11[duplicate-discharge-receipt]:" + row_key)
          } else {
            verified_discharge_receipts[row_key] = vr
          }
        } else if q11_ext_string(exts, "x-witness.kind") ==
          Some(Q11_WITNESS_KIND_ITEM) {
          item_witness_map[row_key] = raw_rec
        } else if q11_ext_string(exts, "x-witness.kind") ==
          Some(Q11_WITNESS_KIND_JOINT_GIVEN) {
          joint_witness_map[row_key] = raw_rec
        } else {
          if verified_row_receipts.contains(row_key) {
            invalid_input = true
            error_codes.push("Q11[duplicate-evidence-receipt]:" + row_key)
          } else {
            verified_row_receipts[row_key] = vr
          }
        }
      }
    }
  }

  // W3-01: Reject duplicate row/item IDs and duplicate symbol bindings fail-closed
  // (NEVER overwrite duplicate IDs in row_map!) and derive closure/levels/foreign_discharged
  // strictly from GateVerifier-verified receipts!
  let row_map : Map[String, ReleaseLinkRow] = Map([])
  let seen_symbols : Map[String, String] = Map([])
  for r in req.rows {
    if row_map.contains(r.id) {
      invalid_input = true
      error_codes.push("Q11[duplicate-row-id]:" + r.id)
      continue
    }
    let sym = q11_trim(r.symbol_name)
    if sym != "" {
      match seen_symbols.get(sym) {
        Some(prev_id) =>
          if prev_id != r.id {
            invalid_input = true
            error_codes.push("Q11[duplicate-symbol]:" + sym)
          }
        None => seen_symbols[sym] = r.id
      }
    }
    let derived_auth = r.is_named_assumption && auth_set.contains(r.id)
    if r.is_l0_required_observation {
      row_map[r.id] = {
        ..r,
        assumption_authorized: false,
        foreign_discharged: false,
        evidence_level: L0,
      }
      continue
    }
    if !r.is_foreign_contract && expected_fc_map.contains(r.id) {
      invalid_input = true
      error_codes.push("Q11[foreign-contract-ref-mismatch]:" + r.id)
    }
    if r.is_foreign_contract {
      // W3-01: Require independently specified non-empty foreign contract identity
      // for EVERY foreign contract row, matching both row.foreign_contract_ref
      // and the verified EasyCrypt discharge receipt's x-discharge.foreign-contract-ref.
      let expected_fc_opt : String? = match expected_fc_map.get(r.id) {
        Some(efc) =>
          if q11_trim(efc) != "" && q11_trim(efc).to_lower() != "none" {
            Some(q11_trim(efc))
          } else {
            None
          }
        None => None
      }
      let row_fc_ref = match r.foreign_contract_ref {
        Some(s) => q11_trim(s)
        None => ""
      }
      let mut fc_identity_ok = true
      match expected_fc_opt {
        None => {
          fc_identity_ok = false
          invalid_input = true
          error_codes.push("Q11[missing-expected-foreign-contract]:" + r.id)
        }
        Some(expected_fc) =>
          if row_fc_ref == "" || row_fc_ref != expected_fc {
            fc_identity_ok = false
            invalid_input = true
            error_codes.push("Q11[foreign-contract-ref-mismatch]:" + r.id)
          }
      }
      let dis_vr_opt : @ev.VerifiedReceipt? = match
        r.foreign_discharge_receipt_json {
        Some(raw_dis) => {
          let exp_env = q11_resolve_expected_envelope(
            env_map,
            direct_env_set,
            raw_dis,
            ["discharge:" + r.id, r.id],
          )
          match
            q11_verify_receipt_with_gate(
              gv,
              raw_dis,
              exp_env,
              attachment_store=eff_att,
              read_store~,
            ) {
            Ok(vr) => Some(vr)
            Err(err) => {
              invalid_input = true
              if err.has_prefix("Q11[missing-expected-envelope]") {
                error_codes.push(err + ":discharge:" + r.id)
              } else {
                error_codes.push(
                  "Q11[unverified-foreign-discharge]:" + r.id + ":" + err,
                )
              }
              None
            }
          }
        }
        None => verified_discharge_receipts.get(r.id)
      }
      let (dis_ok, dis_level, dis_backend) = match dis_vr_opt {
        Some(vr) => {
          let rec = vr.receipt()
          let exts = rec.extensions()
          let clean_ok = match q11_check_receipt_clean_context(rec, r.id) {
            Ok(_) => true
            Err(code) => {
              invalid_input = true
              error_codes.push(code)
              false
            }
          }
          let digests_ok = q11_check_receipt_tool_digests(
            rec, r.id, expected_checker_set, expected_toolchain_set, error_codes,
          )
          if !digests_ok {
            invalid_input = true
          }
          let kind_ok = q11_ext_string(exts, "x-discharge.kind") ==
            Some(Q11_DISCHARGE_KIND_FOREIGN) &&
            q11_ext_string(exts, "x-discharge.target-row") == Some(r.id)
          let fc_ref_val = q11_trim(
            q11_ext_string(exts, "x-discharge.foreign-contract-ref").unwrap_or(
              "",
            ),
          )
          let fc_ref_ok = match expected_fc_opt {
            Some(expected_fc) =>
              fc_identity_ok && fc_ref_val != "" && fc_ref_val == expected_fc
            None => false
          }
          let backend_ok = q11_trim(rec.backend()).to_lower() == "easycrypt"
          let method_ok = q11_trim(rec.method_name()) ==
            "foreign-contract-discharge"
          let result_ok = rec.result() == @ev.Proved
          let rec_lvl = q11_ev_level_to_local(rec.evidence_level())
          let level_ok = rec_lvl.to_rank() >= L2.to_rank() &&
            rec_lvl.to_rank() >= r.evidence_level.to_rank()
          let bind_ok = q11_receipt_matches_row_contract(
            rec, r, req.tree_oid, "x-discharge.contract-digest", "x-discharge.symbol",
          )
          if clean_ok &&
            digests_ok &&
            kind_ok &&
            fc_ref_ok &&
            backend_ok &&
            method_ok &&
            result_ok &&
            level_ok &&
            bind_ok {
            verified_input_receipts_set[rec.receipt_sha256()] = true
            (true, rec_lvl, rec.backend())
          } else {
            invalid_input = true
            if !level_ok {
              error_codes.push("Q11[unverified-evidence-level]:" + r.id)
            }
            if !backend_ok || !method_ok || !result_ok || !fc_ref_ok {
              error_codes.push(
                "Q11[unverified-foreign-discharge]:" +
                r.id +
                ":policy-violation",
              )
            } else {
              error_codes.push("Q11[unverified-foreign-discharge]:" + r.id)
            }
            (false, L0, r.backend)
          }
        }
        None => {
          if r.foreign_discharged {
            invalid_input = true
            error_codes.push("Q11[unverified-foreign-discharge]:" + r.id)
          }
          (false, L0, r.backend)
        }
      }
      let derived_closure : ClosureStatus = if q11_row_is_failed(r) {
        Failed
      } else if dis_ok {
        ImplementationProved
      } else {
        Owed
      }
      row_map[r.id] = {
        ..r,
        foreign_discharged: dis_ok,
        assumption_authorized: derived_auth,
        closure: derived_closure,
        receipt_verdict: if q11_row_is_failed(r) {
          r.receipt_verdict
        } else if dis_ok {
          Some(Proved)
        } else {
          None
        },
        evidence_level: dis_level,
        backend: dis_backend,
      }
      continue
    }
    if r.is_named_assumption {
      let derived_closure : ClosureStatus = if r.closure == Failed ||
        r.closure == Refuted {
        r.closure
      } else {
        Assumed
      }
      row_map[r.id] = {
        ..r,
        foreign_discharged: false,
        assumption_authorized: derived_auth,
        closure: derived_closure,
        evidence_level: L0,
      }
      continue
    }
    // Ordinary obligation row: derive closure, verdict, level, backend strictly
    // from GateVerifier-verified ReceiptV2 with measured clean context and strict
    // formal proof policy (NEVER turn Passed into Proved; W3-01).
    let ev_vr_opt : @ev.VerifiedReceipt? = match r.evidence_receipt_json {
      Some(raw_ev) => {
        let exp_env = q11_resolve_expected_envelope(
          env_map,
          direct_env_set,
          raw_ev,
          [r.id],
        )
        match
          q11_verify_receipt_with_gate(
            gv,
            raw_ev,
            exp_env,
            attachment_store=eff_att,
            read_store~,
          ) {
          Ok(vr) => Some(vr)
          Err(err) => {
            invalid_input = true
            if err.has_prefix("Q11[missing-expected-envelope]") {
              error_codes.push(err + ":" + r.id)
            } else {
              error_codes.push("Q11[unverified-proof-claim]:" + r.id + ":" + err)
            }
            None
          }
        }
      }
      None => verified_row_receipts.get(r.id)
    }
    match ev_vr_opt {
      Some(vr) => {
        let rec = vr.receipt()
        let bind_ok = q11_receipt_matches_row_contract(
          rec, r, req.tree_oid, "x-evidence.contract-digest", "x-evidence.symbol",
        )
        let clean_ok = match q11_check_receipt_clean_context(rec, r.id) {
          Ok(_) => true
          Err(code) => {
            invalid_input = true
            error_codes.push(code)
            false
          }
        }
        if !bind_ok {
          invalid_input = true
          error_codes.push("Q11[receipt-binding-mismatch]:" + r.id)
          row_map[r.id] = {
            ..r,
            foreign_discharged: false,
            assumption_authorized: false,
            closure: Owed,
            receipt_verdict: None,
            evidence_level: L0,
          }
        } else {
          let rv = q11_ev_status_to_local(rec.result())
          let rlvl = q11_ev_level_to_local(rec.evidence_level())
          if rec.result() == @ev.Disproved ||
            rec.result() == @ev.Failed ||
            rec.result() == @ev.Counterexample {
            row_map[r.id] = {
              ..r,
              foreign_discharged: false,
              assumption_authorized: false,
              closure: if r.closure == Refuted { Refuted } else { Failed },
              receipt_verdict: Some(rv),
              evidence_level: L0,
              backend: rec.backend(),
            }
          } else if rec.result() == @ev.Proved {
            let digests_ok = q11_check_receipt_tool_digests(
              rec, r.id, expected_checker_set, expected_toolchain_set, error_codes,
            )
            if !digests_ok {
              invalid_input = true
            }
            let method_ok = q11_is_allowed_formal_proof_method(rec.method_name())
            let backend_allowed = q11_is_allowed_formal_backend(rec.backend())
            let declared_backend = q11_trim(r.backend).to_lower()
            let backend_matches = declared_backend == "" ||
              q11_trim(rec.backend()).to_lower() == declared_backend
            let level_ok = rlvl.to_rank() >= L1.to_rank() &&
              rlvl.to_rank() >= r.evidence_level.to_rank()
            if !method_ok {
              invalid_input = true
              error_codes.push(
                "Q11[proof-policy-violation]:" +
                r.id +
                ":disallowed-method:" +
                rec.method_name(),
              )
            }
            if !backend_allowed {
              invalid_input = true
              error_codes.push(
                "Q11[proof-policy-violation]:" +
                r.id +
                ":disallowed-backend:" +
                rec.backend(),
              )
            } else if !backend_matches {
              invalid_input = true
              error_codes.push(
                "Q11[proof-policy-violation]:" + r.id + ":backend-mismatch",
              )
            }
            if !level_ok {
              invalid_input = true
              error_codes.push("Q11[unverified-evidence-level]:" + r.id)
            }
            if clean_ok &&
              digests_ok &&
              method_ok &&
              backend_allowed &&
              backend_matches &&
              level_ok {
              verified_input_receipts_set[rec.receipt_sha256()] = true
              let derived_closure : ClosureStatus = if r.closure == Refuted {
                Refuted
              } else if q11_row_is_failed(r) {
                Failed
              } else {
                Proved
              }
              row_map[r.id] = {
                ..r,
                foreign_discharged: false,
                assumption_authorized: false,
                closure: derived_closure,
                receipt_verdict: Some(Proved),
                evidence_level: if derived_closure == Proved {
                  rlvl
                } else {
                  L0
                },
                backend: rec.backend(),
              }
            } else {
              row_map[r.id] = {
                ..r,
                foreign_discharged: false,
                assumption_authorized: false,
                closure: if r.closure == Refuted {
                  Refuted
                } else if q11_row_is_failed(r) {
                  Failed
                } else {
                  Owed
                },
                receipt_verdict: Some(rv),
                evidence_level: L0,
                backend: rec.backend(),
              }
            }
          } else if rec.result() == @ev.Passed {
            // NEVER turn Passed into Proved!
            invalid_input = true
            error_codes.push(
              "Q11[proof-policy-violation]:" +
              r.id +
              ":result-passed-cannot-grant-proof-credit",
            )
            row_map[r.id] = {
              ..r,
              foreign_discharged: false,
              assumption_authorized: false,
              closure: if r.closure == Refuted {
                Refuted
              } else if q11_row_is_failed(r) {
                Failed
              } else {
                Owed
              },
              receipt_verdict: Some(Passed),
              evidence_level: L0,
              backend: rec.backend(),
            }
          } else {
            row_map[r.id] = {
              ..r,
              foreign_discharged: false,
              assumption_authorized: false,
              closure: if r.closure == Refuted {
                Refuted
              } else if q11_row_is_failed(r) {
                Failed
              } else {
                Owed
              },
              receipt_verdict: Some(rv),
              evidence_level: L0,
              backend: rec.backend(),
            }
          }
        }
      }
      None => {
        let claims_positive = match r.closure {
          Proved | ModelProved | ImplementationProved => true
          _ => false
        }
        if claims_positive || r.evidence_level != L0 {
          invalid_input = true
          error_codes.push("Q11[unverified-proof-claim]:" + r.id)
        }
        let safe_closure : ClosureStatus = match r.closure {
          Failed | Refuted | Owed | Assumed => r.closure
          _ => Owed
        }
        let safe_verdict : EvidenceVerdict? = match r.receipt_verdict {
          Some(Failed) | Some(Disproved) | Some(Counterexample) =>
            r.receipt_verdict
          _ => None
        }
        row_map[r.id] = {
          ..r,
          foreign_discharged: false,
          assumption_authorized: false,
          closure: safe_closure,
          receipt_verdict: safe_verdict,
          evidence_level: L0,
        }
      }
    }
  }

  let st : LinkWalkState = {
    row_map,
    auth_set,
    tree_oid: req.tree_oid,
    verifier: gv,
    attachment_store: eff_att,
    read_store,
    env_map,
    direct_env_set,
    expected_checker_set,
    expected_toolchain_set,
    item_witness_map,
    joint_witness_map,
    verified_input_receipts_set,
    witness_checked_rows: Map([]),
    traversed_set: Map([]),
    skipped_unselected_set: Map([]),
    used_backends_set: Map([]),
    leftover_premises_set: Map([]),
    active_assumptions_set: Map([]),
    caller_levels_map: Map([]),
    all_paths: [],
    unsatisfied_paths_seen: Map([]),
    unsatisfied_obligation_paths: [],
    error_codes,
    invalid_input,
    any_undischarged_group_all_failed: false,
    has_unsatisfied_release_obligation: false,
    has_unsatisfied_unlisted_given: false,
  }
  let root_outcome = match row_map.get(req.release_target) {
    None => {
      st.invalid_input = true
      st.error_codes.push("missing-release-target:" + req.release_target)
      { reaches_active_fail: true, reaches_unsatisfied: true }
    }
    Some(root_row) =>
      if root_row.is_l0_required_observation {
        st.invalid_input = true
        st.error_codes.push(
          "l0-observation-cannot-be-formal-release-target:" +
          req.release_target,
        )
        { reaches_active_fail: true, reaches_unsatisfied: true }
      } else {
        q11_walk_node(
          st,
          req.release_target,
          [],
          root_row.evidence_level.to_rank(),
          false,
          Map([]),
        )
      }
  }
  let traversed_raw : Array[String] = []
  for k, _ in st.traversed_set {
    traversed_raw.push(k)
  }
  let traversed_rows = @ev.sort_strings_lex(traversed_raw, dedup=true)

  let skipped_raw : Array[String] = []
  for k, _ in st.skipped_unselected_set {
    if !st.traversed_set.contains(k) {
      skipped_raw.push(k)
    }
  }
  let skipped_unselected_members = @ev.sort_strings_lex(skipped_raw, dedup=true)

  let backends_raw : Array[String] = []
  for k, _ in st.used_backends_set {
    backends_raw.push(k)
  }
  let used_backends = @ev.sort_strings_lex(backends_raw, dedup=true)

  let leftover_raw : Array[String] = []
  for k, _ in st.leftover_premises_set {
    leftover_raw.push(k)
  }
  let leftover_premises = @ev.sort_strings_lex(leftover_raw, dedup=true)

  let assumptions_raw : Array[String] = []
  for k, _ in st.active_assumptions_set {
    assumptions_raw.push(k)
  }
  let active_named_assumptions = @ev.sort_strings_lex(
    assumptions_raw,
    dedup=true,
  )

  let caller_preserved_levels : Array[(String, EvidenceLevel)] = []
  for r_id in traversed_rows {
    match st.caller_levels_map.get(r_id) {
      Some(lvl) => caller_preserved_levels.push((r_id, lvl))
      None => ()
    }
  }

  // Q11-17 & Q11-18: Contract-digest gate over traversed rows
  let traversed_row_objs : Array[ReleaseLinkRow] = []
  for r_id in traversed_rows {
    match row_map.get(r_id) {
      Some(r) => traversed_row_objs.push(r)
      None => ()
    }
  }
  let contract_digest_gate = check_contract_digest_gate(
    traversed_row_objs,
    req.expected_contract_digests,
  )
  if !contract_digest_gate.ok {
    st.error_codes.push("ContractDigestMismatch")
  }

  // Q11-24 & Q11-25 (W3-05): Mandatory anchored SoundnessRecord release-gate check.
  // NEVER treats omitted ledger or omitted prior checkpoint as an empty valid history.
  let blocking_soundness_faults : Array[String] = []
  let sres = @ev.check_release_gate_soundness_anchored(
    prior=req.prior_soundness_ledger,
    next=req.soundness_ledger,
    used_backends~,
  )
  for bf in sres.blocking_faults {
    blocking_soundness_faults.push(
      bf.entry_id + ":" + bf.backend + ":" + bf.kind.as_str(),
    )
  }
  let soundness_gate_ok = @proofs.q11_release_soundness_gate_admissible(
      sres.ledger_valid,
      sres.blocking_faults.length(),
    ) &&
    sres.allowed
  if !soundness_gate_ok {
    if req.prior_soundness_ledger is None || req.soundness_ledger is None {
      st.error_codes.push("Q11-24/25[missing-soundness-history]")
    } else if !sres.ledger_valid {
      st.error_codes.push("Q11-24[" + sres.error_detail + "]")
    } else {
      st.error_codes.push("OpenBackendSoundnessFault")
    }
  }

  // E4/E5 authoritative verdict precedence governed directly by proved kernel
  let verdict_code = @proofs.q11_release_verdict_code(
    st.invalid_input,
    root_outcome.reaches_active_fail,
    st.any_undischarged_group_all_failed,
    st.has_unsatisfied_release_obligation,
    st.has_unsatisfied_unlisted_given,
    contract_digest_gate.ok,
    soundness_gate_ok,
  )
  let verdict = q11_verdict_from_code(verdict_code)

  // Compute overall weakest level for ReceiptV2 header
  let mut overall_weakest_rank = 3
  if st.all_paths.is_empty() {
    overall_weakest_rank = 0
  } else {
    for p in st.all_paths {
      overall_weakest_rank = @proofs.q11_path_weakest_level_rank(
        overall_weakest_rank,
        p.weakest_level.to_rank(),
      )
    }
  }
  let receipt_level = if verdict == Passed {
    EvidenceLevel::from_rank(overall_weakest_rank)
  } else {
    L0
  }

  let verified_receipts_raw : Array[String] = []
  for k, _ in st.verified_input_receipts_set {
    verified_receipts_raw.push(k)
  }
  let verified_input_receipt_digests = @ev.sort_strings_lex(
    verified_receipts_raw,
    dedup=true,
  )

  let canonical_graph_sha256 = q11_compute_canonical_graph_sha256(req)
  let stage2_graph_sha256 = compute_q11_stage2_graph_sha256(req)
  let row_contract_digests = compute_q11_row_contract_digests(req.rows)
  let exp_contract_raw : Array[String] = []
  for e in req.expected_contract_digests {
    exp_contract_raw.push(
      q11_trim(e.symbol_name) + "=" + q11_trim(e.expected_digest),
    )
  }
  let expected_contract_pairs = @ev.sort_strings_lex(
    exp_contract_raw,
    dedup=true,
  )
  let obs_contract_raw : Array[String] = []
  for r in traversed_row_objs {
    let sym = q11_trim(r.symbol_name)
    if sym != "" {
      obs_contract_raw.push(sym + "=" + q11_trim(r.contract_digest))
    }
  }
  let observed_contract_pairs = @ev.sort_strings_lex(
    obs_contract_raw,
    dedup=true,
  )
  let soundness_head = match req.soundness_ledger {
    Some(l) => l.head_sha256
    None => "missing"
  }
  let soundness_prior_head = match req.prior_soundness_ledger {
    Some(p) => p.head_sha256
    None => "missing"
  }

  // Encode typed x-* Q01-05 extension slots & canonical reads[]/parent_digests for
  // the silverfire-evidence/2 link Receipt (Q11-13..18, W3-03)
  let enc_unsat_paths : Array[String] = []
  for up in st.unsatisfied_obligation_paths {
    enc_unsat_paths.push(q11_join_path_nodes(up))
  }
  let sorted_unsat_paths = @ev.sort_strings_lex(enc_unsat_paths, dedup=true)
  let enc_path_levels : Array[String] = []
  let enc_traversed_paths : Array[String] = []
  for p in st.all_paths {
    let pkey = q11_join_path_nodes(p.nodes)
    enc_traversed_paths.push(pkey)
    enc_path_levels.push(pkey + "=" + p.weakest_level.to_wire_string())
  }
  let sorted_traversed_paths = @ev.sort_strings_lex(
    enc_traversed_paths,
    dedup=true,
  )
  let sorted_path_levels = @ev.sort_strings_lex(enc_path_levels, dedup=true)
  let enc_caller_levels : Array[String] = []
  for pair in caller_preserved_levels {
    let (cid, clvl) = pair
    enc_caller_levels.push(cid + "=" + clvl.to_wire_string())
  }
  let link_reads : Array[@ev.ReadEntry] = [
    { path: "release-link-graph", sha256: canonical_graph_sha256 },
    { path: "stage2-release-link-graph", sha256: stage2_graph_sha256 },
    {
      path: "expected-contract-digests",
      sha256: @ev.sha256_utf8_hex(
        @ev.json_string_array(expected_contract_pairs),
      ),
    },
    {
      path: "observed-contract-digests",
      sha256: @ev.sha256_utf8_hex(
        @ev.json_string_array(observed_contract_pairs),
      ),
    },
  ]
  for rd in verified_input_receipt_digests {
    if q11_is_hex64(rd) {
      link_reads.push({ path: "input-receipt/" + rd, sha256: rd })
    }
  }
  match req.soundness_ledger {
    Some(l) =>
      link_reads.push({
        path: "soundness-record-ledger",
        sha256: @ev.sha256_bytes_hex(l.to_canonical_bytes()),
      })
    None => ()
  }
  match req.prior_soundness_ledger {
    Some(p) =>
      link_reads.push({
        path: "soundness-record-prior",
        sha256: @ev.sha256_bytes_hex(p.to_canonical_bytes()),
      })
    None => ()
  }
  let link_exts : Array[@ev.ExtensionSlot] = [
    { key: "x-link.target", value: @ev.ExtString(req.release_target) },
    { key: "x-link.verdict", value: @ev.ExtString(verdict.to_wire_string()) },
    {
      key: "x-link.unsatisfied-paths",
      value: @ev.ExtStringArray(sorted_unsat_paths),
    },
    {
      key: "x-link.leftover-premises",
      value: @ev.ExtStringArray(leftover_premises),
    },
    {
      key: "x-link.path-weakest-levels",
      value: @ev.ExtStringArray(sorted_path_levels),
    },
    {
      key: "x-link.caller-levels",
      value: @ev.ExtStringArray(enc_caller_levels),
    },
    { key: "x-link.used-backends", value: @ev.ExtStringArray(used_backends) },
    {
      key: "x-link.contract-digest-ok",
      value: @ev.ExtBool(contract_digest_gate.ok),
    },
    { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(soundness_gate_ok) },
    { key: "x-release.target", value: @ev.ExtString(req.release_target) },
    {
      key: "x-release.evidence-level",
      value: @ev.ExtString(receipt_level.to_wire_string()),
    },
    {
      key: "x-release.graph-sha256",
      value: @ev.ExtString(canonical_graph_sha256),
    },
    {
      key: "x-release.stage2-graph-sha256",
      value: @ev.ExtString(stage2_graph_sha256),
    },
    {
      key: "x-release.row-contract-digests",
      value: @ev.ExtStringArray(row_contract_digests),
    },
    {
      key: "x-release.expected-contracts",
      value: @ev.ExtStringArray(expected_contract_pairs),
    },
    {
      key: "x-release.observed-contracts",
      value: @ev.ExtStringArray(observed_contract_pairs),
    },
    {
      key: "x-release.input-receipts",
      value: @ev.ExtStringArray(verified_input_receipt_digests),
    },
    {
      key: "x-release.soundness-head",
      value: @ev.ExtString(soundness_head),
    },
    {
      key: "x-release.soundness-prior-head",
      value: @ev.ExtString(soundness_prior_head),
    },
    {
      key: "x-release.traversed-paths",
      value: @ev.ExtStringArray(sorted_traversed_paths),
    },
    {
      key: "x-release.assumptions",
      value: @ev.ExtStringArray(active_named_assumptions),
    },
  ]
  let link_receipt : @ev.ReceiptV2? = if @ev.is_valid_nonzero_tree_sha(
      req.tree_oid,
    ) {
    match
      @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=q11_to_ev_status(verdict),
        evidence_level=q11_to_ev_level(receipt_level),
        tree=req.tree_oid,
        dirty_count=if req.dirty_count < 0 { 0 } else { req.dirty_count },
        row=req.release_target,
        method_name="release-path-link",
        backend="mars-release-linker",
        checker_digest=req.checker_digest,
        toolchain_digest=req.toolchain_digest,
        limits={ timeout_s: 60, memory_mb: Some(1024), cpu_cores: Some(1) },
        reads=link_reads,
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=active_named_assumptions,
        issuer={ id: "mars-release-linker", role: @ev.BackendLane },
        provenance={
          started_at: "2026-12-19T00:00:00Z",
          finished_at: "2026-12-19T00:00:01Z",
          exit_code: if verdict == Passed { 0 } else { 1 },
          tool: "mars1",
          command: ["mars1", "link-release", req.release_target],
          host: "local",
        },
        extensions=link_exts,
      ) {
      Ok(r) => Some(r)
      Err(_) => None
    }
  } else {
    None
  }

  {
    verdict,
    release_target: req.release_target,
    traversed_rows,
    skipped_unselected_members,
    all_paths: st.all_paths,
    unsatisfied_obligation_paths: st.unsatisfied_obligation_paths,
    leftover_premises,
    active_named_assumptions,
    caller_preserved_levels,
    used_backends,
    contract_digest_gate,
    soundness_gate_ok,
    blocking_soundness_faults,
    verified_input_receipt_digests,
    error_codes: @ev.sort_strings_lex(st.error_codes, dedup=true),
    link_receipt,
  }
}

///|
/// Independent completeness & honesty validation of a serialized link `ReceiptV2`
/// against its authoritative `ReleaseLinkRequest` (`Q11-13`..`Q11-18`, `W3-03`).
#derive(Eq, Debug)
pub(all) struct LinkReceiptValidationResult {
  ok : Bool
  verdict : EvidenceVerdict
  violations : Array[String]
}

///|
/// Alias for `validate_link_receipt_json` (`W3-03`).
pub fn verify_release_receipt(
  raw_json : String,
  req : ReleaseLinkRequest,
) -> LinkReceiptValidationResult {
  validate_link_receipt_json(raw_json, req)
}

///|
pub fn validate_link_receipt_json(
  raw_json : String,
  req : ReleaseLinkRequest,
  attachment_store? : @ev.AttachmentStore? = None,
  read_store? : @ev.ReadStore? = None,
) -> LinkReceiptValidationResult {
  let violations : Array[String] = []
  let rec = match @ev.parse_receipt_v2_json(raw_json) {
    Ok(r) => r
    Err(e) =>
      return {
        ok: false,
        verdict: Failed,
        violations: ["link-receipt-decode-failed: " + @debug.to_string(e)],
      }
  }
  if !@ev.is_valid_nonzero_tree_sha(rec.tree()) {
    violations.push("invalid-or-zero-tree-oid")
  }
  if rec.tree() != req.tree_oid {
    violations.push("link-receipt-tree-mismatch")
  }
  let expected = link_release_target(req, attachment_store~, read_store~)
  let exp_rec = match expected.link_receipt {
    Some(r) => r
    None =>
      return {
        ok: false,
        verdict: Failed,
        violations: ["expected-link-receipt-unavailable"],
      }
  }
  let exts = rec.extensions()
  let exp_exts = exp_rec.extensions()

  // W3-03: Exact agreement on header identity, target, verdict, level, provenance, tools, reads, parents
  if rec.kind() != exp_rec.kind() {
    violations.push("link-receipt-kind-mismatch")
  }
  if rec.row() != req.release_target ||
    q11_ext_string(exts, "x-link.target") != Some(req.release_target) ||
    q11_ext_string(exts, "x-release.target") != Some(req.release_target) {
    violations.push("link-receipt-target-mismatch")
  }
  if rec.dirty_count() != exp_rec.dirty_count() {
    violations.push("link-receipt-dirty-count-mismatch")
  }
  if rec.result() != exp_rec.result() ||
    q11_ext_string(exts, "x-link.verdict") !=
    Some(expected.verdict.to_wire_string()) {
    violations.push(
      "link-receipt-verdict-mismatch: expected=" +
      expected.verdict.to_wire_string() +
      " actual=" +
      rec.result().as_str(),
    )
  }
  if rec.evidence_level() != exp_rec.evidence_level() ||
    q11_ext_string(exts, "x-release.evidence-level") !=
    Some(exp_rec.evidence_level().as_str()) {
    violations.push("link-receipt-evidence-level-mismatch")
  }
  if rec.method_name() != exp_rec.method_name() ||
    rec.backend() != exp_rec.backend() {
    violations.push("link-receipt-backend-or-method-mismatch")
  }
  if rec.checker_digest() != exp_rec.checker_digest() {
    violations.push("link-receipt-checker-digest-mismatch")
  }
  if rec.toolchain_digest() != exp_rec.toolchain_digest() {
    violations.push("link-receipt-toolchain-digest-mismatch")
  }
  if rec.provenance() != exp_rec.provenance() {
    violations.push("link-receipt-provenance-mismatch")
  }
  if rec.reads() != exp_rec.reads() {
    violations.push("link-receipt-reads-mismatch")
  }
  if !q11_str_array_exact_eq(rec.parent_digests(), exp_rec.parent_digests()) {
    violations.push("link-receipt-parent-digests-mismatch")
  }

  // W3-03: Exact agreement on graph digest, Stage-2 canonical graph digest,
  // row contract digests, expected & observed contracts, input receipts, soundness heads
  if q11_ext_string(exts, "x-release.graph-sha256") !=
    q11_ext_string(exp_exts, "x-release.graph-sha256") {
    violations.push("link-receipt-graph-digest-mismatch")
  }
  match q11_ext_string(exts, "x-release.stage2-graph-sha256") {
    Some(act_s2) =>
      if Some(act_s2) != q11_ext_string(exp_exts, "x-release.stage2-graph-sha256") {
        violations.push("link-receipt-stage2-graph-digest-mismatch")
      }
    None => violations.push("missing-release-stage2-graph-sha256")
  }
  let exp_rcd = q11_ext_string_array(exp_exts, "x-release.row-contract-digests").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-release.row-contract-digests") {
    Some(act_rcd) =>
      if !q11_str_array_exact_eq(act_rcd, exp_rcd) {
        violations.push("link-receipt-row-contract-digests-mismatch")
      }
    None => violations.push("missing-release-row-contract-digests")
  }
  let exp_ec = q11_ext_string_array(exp_exts, "x-release.expected-contracts").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-release.expected-contracts") {
    Some(act) =>
      if !q11_str_array_exact_eq(act, exp_ec) {
        violations.push("link-receipt-expected-contracts-mismatch")
      }
    None => violations.push("missing-release-expected-contracts")
  }
  let exp_oc = q11_ext_string_array(exp_exts, "x-release.observed-contracts").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-release.observed-contracts") {
    Some(act) =>
      if !q11_str_array_exact_eq(act, exp_oc) {
        violations.push("link-receipt-observed-contracts-mismatch")
      }
    None => violations.push("missing-release-observed-contracts")
  }
  let exp_ir = q11_ext_string_array(exp_exts, "x-release.input-receipts").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-release.input-receipts") {
    Some(act) =>
      if !q11_str_array_exact_eq(act, exp_ir) {
        violations.push("link-receipt-input-receipts-mismatch")
      }
    None => violations.push("missing-release-input-receipts")
  }
  if q11_ext_string(exts, "x-release.soundness-head") !=
    q11_ext_string(exp_exts, "x-release.soundness-head") ||
    q11_ext_string(exts, "x-release.soundness-prior-head") !=
    q11_ext_string(exp_exts, "x-release.soundness-prior-head") {
    violations.push("link-receipt-soundness-head-mismatch")
  }
  let exp_tp = q11_ext_string_array(exp_exts, "x-release.traversed-paths").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-release.traversed-paths") {
    Some(act) =>
      if !q11_str_array_exact_eq(act, exp_tp) {
        violations.push("link-receipt-traversed-paths-mismatch")
      }
    None => violations.push("missing-release-traversed-paths")
  }

  // Q11-13: EXACT equality on unsatisfied obligation paths (neither missing nor extra!)
  let exp_unsat = q11_ext_string_array(exp_exts, "x-link.unsatisfied-paths").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-link.unsatisfied-paths") {
    Some(rec_unsat) =>
      if !q11_str_array_exact_eq(rec_unsat, exp_unsat) {
        violations.push("unsatisfied-obligation-paths-mismatch")
      }
    None => violations.push("missing-unsatisfied-obligation-paths")
  }

  // Q11-14: EXACT equality on leftover premises AND active named assumptions (rejects missing AND extra!)
  let exp_leftover = q11_ext_string_array(exp_exts, "x-link.leftover-premises").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-link.leftover-premises") {
    Some(rec_leftover) =>
      if !q11_str_array_exact_eq(rec_leftover, exp_leftover) {
        violations.push("leftover-premises-mismatch")
      }
    None => violations.push("missing-leftover-premises")
  }
  if !q11_str_array_exact_eq(
      rec.named_assumptions(),
      exp_rec.named_assumptions(),
    ) {
    violations.push("named-assumptions-mismatch")
  }
  match q11_ext_string_array(exts, "x-release.assumptions") {
    Some(act_a) =>
      if !q11_str_array_exact_eq(act_a, exp_rec.named_assumptions()) {
        violations.push("release-assumptions-extension-mismatch")
      }
    None => violations.push("missing-release-assumptions-extension")
  }

  // Q11-15: EXACT equality on path weakest levels (neither missing nor extra nor overstated!)
  let exp_levels = q11_ext_string_array(exp_exts, "x-link.path-weakest-levels").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-link.path-weakest-levels") {
    Some(rec_levels) =>
      if !q11_str_array_exact_eq(rec_levels, exp_levels) {
        violations.push("path-weakest-levels-mismatch")
      }
    None => violations.push("missing-path-weakest-levels")
  }

  // Q11-16: EXACT equality on caller preserved levels
  let exp_caller = q11_ext_string_array(exp_exts, "x-link.caller-levels").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-link.caller-levels") {
    Some(rec_caller) =>
      if !q11_str_array_exact_eq(rec_caller, exp_caller) {
        violations.push("caller-levels-mismatch")
      }
    None => violations.push("missing-caller-levels")
  }

  // Exact equality on used backends
  let exp_backends = q11_ext_string_array(exp_exts, "x-link.used-backends").unwrap_or(
    [],
  )
  match q11_ext_string_array(exts, "x-link.used-backends") {
    Some(rec_backends) =>
      if !q11_str_array_exact_eq(rec_backends, exp_backends) {
        violations.push("used-backends-mismatch")
      }
    None => violations.push("missing-used-backends")
  }

  // Check boolean extension flags match
  match q11_ext_bool(exts, "x-link.contract-digest-ok") {
    Some(b) =>
      if b != expected.contract_digest_gate.ok {
        violations.push("contract-digest-flag-mismatch")
      }
    None => violations.push("missing-contract-digest-flag")
  }
  match q11_ext_bool(exts, "x-link.soundness-gate-ok") {
    Some(b) =>
      if b != expected.soundness_gate_ok {
        violations.push("soundness-gate-flag-mismatch")
      }
    None => violations.push("missing-soundness-gate-flag")
  }
  let ok = violations.is_empty()
  { ok, verdict: if ok { Passed } else { Failed }, violations }
}

///|
/// Module role classification for `Q11-23` statement-module proof-import prohibition.
#derive(Eq, Debug)
pub(all) enum MarsModuleRole {
  StatementModule
  ProofModule
  OrdinaryModule
}

///|
pub fn MarsModuleRole::as_str(self : MarsModuleRole) -> String {
  match self {
    StatementModule => "statement"
    ProofModule => "proof"
    OrdinaryModule => "ordinary"
  }
}

///|
pub fn MarsModuleRole::parse(raw : String) -> MarsModuleRole? {
  match raw {
    "statement" => Some(StatementModule)
    "proof" => Some(ProofModule)
    "ordinary" => Some(OrdinaryModule)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ModuleImportSpec {
  module_name : String
  role : MarsModuleRole
  imports : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct ModuleIsolationReport {
  ok : Bool
  verdict : EvidenceVerdict
  error_code : String
  violations : Array[String]
}

///|
/// Q11-23: Reject any statement module that directly or transitively imports a
/// proof module (`module-isolation-error`). Proof modules importing statement
/// modules are permitted. Directly governed by `@proofs.q11_statement_module_imports_admissible`.
pub fn check_module_import_isolation(
  modules : Array[ModuleImportSpec],
) -> ModuleIsolationReport {
  let role_map : Map[String, MarsModuleRole] = Map([])
  let imports_map : Map[String, Array[String]] = Map([])
  for m in modules {
    role_map[m.module_name] = m.role
    imports_map[m.module_name] = q11_copy_strings(m.imports)
  }
  let violations : Array[String] = []
  let mut all_admissible = true
  for m in modules {
    let is_stmt = m.role == StatementModule
    let mut proof_import_count = 0
    if is_stmt {
      // BFS across transitive imports of statement module m
      let visited : Map[String, Bool] = Map([])
      let queue : Array[String] = []
      for imp in m.imports {
        queue.push(imp)
      }
      let mut head = 0
      while head < queue.length() {
        let cur = queue[head]
        head = head + 1
        if visited.contains(cur) {
          continue
        }
        visited[cur] = true
        match role_map.get(cur) {
          Some(ProofModule) => {
            proof_import_count = proof_import_count + 1
            violations.push(
              "module-isolation-error: statement module '" +
              m.module_name +
              "' imports proof module '" +
              cur +
              "'",
            )
          }
          Some(_) =>
            match imports_map.get(cur) {
              Some(nexts) =>
                for nx in nexts {
                  if !visited.contains(nx) {
                    queue.push(nx)
                  }
                }
              None => ()
            }
          None => ()
        }
      }
    }
    if !@proofs.q11_statement_module_imports_admissible(
        is_stmt, proof_import_count,
      ) {
      all_admissible = false
    }
  }
  let ok = all_admissible && violations.is_empty()
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    error_code: if ok {
      ""
    } else {
      "module-isolation-error"
    },
    violations,
  }
}

///|
/// Infer a MARS module's isolation role (`StatementModule`, `ProofModule`, or
/// `OrdinaryModule`) directly from a parsed `@syntax.MarsDocument` (`Q11-23`, `W3-06`).
/// Explicit `x-module.role` takes precedence; otherwise any `lean-import` directive,
/// `evidence` block, or block field `proof`/`witness`/`drop` marks `ProofModule`,
/// while pure `requirement`/`assumption` modules classify as `StatementModule`.
pub fn infer_mars_document_module_role(
  doc : @syntax.MarsDocument,
) -> MarsModuleRole {
  for blk in doc.blocks {
    for f in blk.fields {
      if f.key == "x-module.role" && !f.raw_args.is_empty() {
        let role_raw = q11_trim(f.raw_args[0]).replace(old="\"", new="")
        if role_raw == "proof" {
          return ProofModule
        } else if role_raw == "statement" {
          return StatementModule
        } else if role_raw == "ordinary" {
          return OrdinaryModule
        }
      }
    }
  }
  for d in doc.directives {
    if d.kind == "lean-import" {
      return ProofModule
    }
  }
  let mut has_stmt_block = false
  for blk in doc.blocks {
    if blk.kind == "evidence" {
      return ProofModule
    }
    if blk.kind == "requirement" || blk.kind == "assumption" {
      has_stmt_block = true
    }
    for f in blk.fields {
      if f.key == "proof" || f.key == "witness" || f.key == "drop" {
        return ProofModule
      }
    }
  }
  if has_stmt_block {
    StatementModule
  } else {
    OrdinaryModule
  }
}

///|
/// Q11-23 / W3-06: Exercise module-import isolation directly on real parsed
/// `@syntax.MarsDocument` and recursively loaded `ImportedModule` artifacts from
/// the MARS loader. Fails closed on parse diagnostics or unresolved `import` directives.
pub fn check_mars_document_module_isolation(
  root_doc : @syntax.MarsDocument,
  imported_modules : Array[ImportedModule],
) -> ModuleIsolationReport {
  let pre_violations : Array[String] = []
  if !root_doc.diagnostics.is_empty() {
    pre_violations.push(
      "mars-parse-error: root module '" + root_doc.name + "' has parse diagnostics",
    )
  }
  for im in imported_modules {
    if !im.doc.diagnostics.is_empty() {
      pre_violations.push(
        "mars-parse-error: imported module '" +
        im.module_name +
        "' has parse diagnostics",
      )
    }
  }
  let by_prefix : Map[String, ImportedModule] = Map([])
  for im in imported_modules {
    by_prefix[im.prefix] = im
  }
  let specs : Array[ModuleImportSpec] = []
  let root_name = if root_doc.name != "" { root_doc.name } else { "<root>" }
  let root_imports : Array[String] = []
  for d in root_doc.directives {
    if d.kind == "import" {
      let expected_prefix = d.alias_name + "."
      match by_prefix.get(expected_prefix) {
        Some(im) => root_imports.push(im.module_name)
        None =>
          pre_violations.push(
            "unresolved-mars-import: module '" +
            root_name +
            "' import alias '" +
            d.alias_name +
            "' was not loaded",
          )
      }
    }
  }
  specs.push({
    module_name: root_name,
    role: infer_mars_document_module_role(root_doc),
    imports: root_imports,
  })
  for im in imported_modules {
    let im_imports : Array[String] = []
    for d in im.doc.directives {
      if d.kind == "import" {
        let expected_prefix = im.prefix + d.alias_name + "."
        match by_prefix.get(expected_prefix) {
          Some(child) => im_imports.push(child.module_name)
          None =>
            pre_violations.push(
              "unresolved-mars-import: module '" +
              im.module_name +
              "' import alias '" +
              d.alias_name +
              "' was not loaded",
            )
        }
      }
    }
    specs.push({
      module_name: im.module_name,
      role: infer_mars_document_module_role(im.doc),
      imports: im_imports,
    })
  }
  let iso_rep = check_module_import_isolation(specs)
  if pre_violations.is_empty() {
    iso_rep
  } else {
    let all_v = pre_violations.copy()
    for v in iso_rep.violations {
      all_v.push(v)
    }
    {
      ok: false,
      verdict: Failed,
      error_code: if !iso_rep.ok {
        iso_rep.error_code
      } else {
        "module-isolation-error"
      },
      violations: all_v,
    }
  }
}

///|
/// Parse a JSON `silverfire-release-link-graph/1` file into `ReleaseLinkRequest`
/// for the native `mars1 link-release` CLI subcommand.
pub fn parse_release_link_request_json(
  raw : String,
  tree_oid~ : String,
  dirty_count~ : Int,
) -> Result[ReleaseLinkRequest, String] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("invalid-json: " + e.to_string())
  }
  let obj = match j {
    Object(m) => m
    _ => return Err("invalid-json: root must be object")
  }
  let schema = match obj.get("schema") {
    Some(String(s)) => s
    _ => return Err("missing-field: schema")
  }
  if schema != Q11_LINK_GRAPH_SCHEMA_V1 {
    return Err(
      "invalid-schema: expected '" +
      Q11_LINK_GRAPH_SCHEMA_V1 +
      "' got '" +
      schema +
      "'",
    )
  }
  let release_target = match obj.get("release_target") {
    Some(String(s)) => q11_trim(s)
    _ => return Err("missing-field: release_target")
  }
  if release_target == "" {
    return Err("invalid-field: release_target must be non-empty")
  }
  // W3-01: Untrusted graph JSON NEVER supplies trusted expected_contract_digests
  // or authorized_named_assumptions; those MUST come from independent out-of-band
  // sealed target / CLI flags (--expected-contracts, --authorized-assumptions, --sealed-target).
  let rows : Array[ReleaseLinkRow] = []
  let rows_arr = match obj.get("rows") {
    Some(Array(xs)) => xs
    _ => return Err("missing-field: rows")
  }
  for rj in rows_arr {
    let rm = match rj {
      Object(m) => m
      _ => return Err("invalid-field: row must be object")
    }
    let id = match rm.get("id") {
      Some(String(s)) => s
      _ => return Err("missing-field: row.id")
    }
    let is_l0 = match rm.get("is_l0_required_observation") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_l0_required_observation")
    }
    let is_fc = match rm.get("is_foreign_contract") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_foreign_contract")
    }
    let fc_dis = match rm.get("foreign_discharged") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: foreign_discharged")
    }
    let is_na = match rm.get("is_named_assumption") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_named_assumption")
    }
    let is_pax = match rm.get("is_proof_axiomatized") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_proof_axiomatized")
    }
    let states_pvp = match rm.get("states_program_value_prop") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: states_program_value_prop")
    }
    let is_ex = match rm.get("is_exempt_assumption") {
      Some(True) => true
      Some(False) | None => false
      _ => return Err("invalid-field: is_exempt_assumption")
    }
    let proposition = match rm.get("proposition") {
      Some(String(s)) => s
      None => ""
      _ => return Err("invalid-field: proposition")
    }
    // W3-01: NEVER default closure to "proved"! Omitted closure defaults to "owed".
    let closure_s = match rm.get("closure") {
      Some(String(s)) => s
      None => "owed"
      _ => return Err("invalid-field: row.closure")
    }
    let closure = match parse_closure_status(closure_s) {
      Some(c) => c
      None => return Err("invalid-closure-status: " + closure_s)
    }
    let receipt_verdict : EvidenceVerdict? = match rm.get("receipt_verdict") {
      Some(String(s)) =>
        match parse_evidence_verdict(s) {
          Some(v) => Some(v)
          None => return Err("invalid-verdict: " + s)
        }
      Some(Null) | None => None
      _ => return Err("invalid-field: receipt_verdict")
    }
    let lvl_s = match rm.get("evidence_level") {
      Some(String(s)) => s
      None => "L0"
      _ => return Err("invalid-field: evidence_level")
    }
    let evidence_level = match parse_evidence_level(lvl_s) {
      Some(l) => l
      None => return Err("invalid-evidence-level: " + lvl_s)
    }
    let plain_uses : Array[String] = []
    match rm.get("plain_uses") {
      Some(Array(xs)) =>
        for x in xs {
          match x {
            String(s) => plain_uses.push(s)
            _ => return Err("invalid-field: plain_uses")
          }
        }
      None => ()
      _ => return Err("invalid-field: plain_uses")
    }
    let given : Array[String] = []
    match rm.get("given") {
      Some(Array(xs)) =>
        for x in xs {
          match x {
            String(s) => given.push(s)
            _ => return Err("invalid-field: given")
          }
        }
      None => ()
      _ => return Err("invalid-field: given")
    }
    let uses_any : Array[ReleaseUsesAnyGroup] = []
    match rm.get("uses_any") {
      Some(Array(gs)) =>
        for g in gs {
          match g {
            Object(gm) => {
              let members : Array[String] = []
              match gm.get("members") {
                Some(Array(ms)) =>
                  for m in ms {
                    match m {
                      String(s) => members.push(s)
                      _ => return Err("invalid-field: uses_any.members")
                    }
                  }
                _ => return Err("missing-field: uses_any.members")
              }
              let sel : String? = match gm.get("selected_member") {
                Some(String(s)) => if s == "" { None } else { Some(s) }
                Some(Null) | None => None
                _ => return Err("invalid-field: uses_any.selected_member")
              }
              uses_any.push({ members, selected_member: sel })
            }
            _ => return Err("invalid-field: uses_any group")
          }
        }
      None => ()
      _ => return Err("invalid-field: uses_any")
    }
    let backend = match rm.get("backend") {
      Some(String(s)) => s
      None => ""
      _ => return Err("invalid-field: backend")
    }
    let symbol_name = match rm.get("symbol_name") {
      Some(String(s)) => s
      None => ""
      _ => return Err("invalid-field: symbol_name")
    }
    let contract_digest = match rm.get("contract_digest") {
      Some(String(s)) => s
      None => ""
      _ => return Err("invalid-field: contract_digest")
    }
    let foreign_contract_ref : String? = match rm.get("foreign_contract_ref") {
      Some(String(s)) => {
        let st = q11_trim(s)
        if st == "" { None } else { Some(st) }
      }
      Some(Null) | None => None
      _ => return Err("invalid-field: foreign_contract_ref")
    }
    rows.push({
      id,
      is_l0_required_observation: is_l0,
      is_foreign_contract: is_fc,
      foreign_discharged: fc_dis,
      is_named_assumption: is_na,
      assumption_authorized: false,
      is_proof_axiomatized: is_pax,
      states_program_value_prop: states_pvp,
      is_exempt_assumption: is_ex && is_na && !states_pvp,
      proposition,
      closure,
      receipt_verdict,
      evidence_level,
      plain_uses,
      uses_any,
      given,
      backend,
      symbol_name,
      contract_digest,
      foreign_contract_ref,
      evidence_receipt_json: None,
      foreign_discharge_receipt_json: None,
      item_witness_receipt_json: None,
      joint_given_witness_receipt_json: None,
    })
  }
  Ok({
    release_target,
    rows,
    authorized_named_assumptions: [],
    expected_contract_digests: [],
    expected_foreign_contracts: [],
    expected_checker_digests: [],
    expected_toolchain_digests: [],
    prior_soundness_ledger: None,
    soundness_ledger: None,
    trusted_issuers: [],
    expected_receipt_envelopes: [],
    trusted_receipt_jsons: [],
    graph_source_sha256: @ev.sha256_utf8_hex(raw),
    tree_oid,
    dirty_count,
    toolchain_digest: "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    checker_digest: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  })
}
