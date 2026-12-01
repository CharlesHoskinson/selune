///|
/// Canonical implementation-verification receipt bundle model, honest non-upgradable
/// `L2`/`L3` evidence lattice serialization, pure-MoonBit strict JSON parser, and
/// fail-closed REAL disk-hash verifier (`verify_receipt_bundle_with_hashes`).
///
/// Evidence lattice contract (`SOL-07`, `CR-01`, `CR-02`, `D4-04`, `D4-05`, `SOL-09`):
///   - `L3` is strictly reserved for kernel-checked Lean 4 proofs audited via
///     `#print axioms` to depend ONLY on `{propext, Classical.choice, Quot.sound}`
///     (zero `sorryAx`, zero `_native.bv_decide.ax_*`, zero custom axioms).
///   - `L2` caps ALL SMT/LLVM-IR QF_BV lanes (`llvm_ct_smt` with `ir_only: true`,
///     `cbmc`, `binsec_rel`, `cryptoline`, `saw`, `bitwuzla`), native `bv_decide`
///     proofs, negative-control refutations, and fail-closed `ToolUnavailable` probes.
///   - Verification NEVER uses `rec.target_sha256` as its own expected digest: every
///     `target_path` is resolved and hashed independently from disk via `resolve_disk_sha256`.

///|
pub const RECEIPT_BUNDLE_SCHEMA_V1 : String = "selune.formal_bridge.impl_receipt_bundle.v2"

///|
pub const RELEASE_MANIFEST_SCHEMA_V1 : String = "selune.formal_bridge.release_manifest.v1"

///|
pub const DEFAULT_RELEASE_MANIFEST_PATH : String = "libs/formal_bridge/fixtures/release-manifest.json"

///|
#derive(Eq, Debug)
pub(all) enum EvidenceLevel {
  L2
  L3
}

///|
pub fn EvidenceLevel::canonical_name(self : EvidenceLevel) -> String {
  match self {
    L2 => "L2"
    L3 => "L3"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ToolProbeRecord {
  tool : String
  backend : ImplProofBackend
  binary : String
  available : Bool
  version : String
}

///|
#derive(Eq, Debug)
pub(all) struct BundleReceiptEntry {
  evidence_level : EvidenceLevel
  expected_outcome : String
  upgradable_to_l3 : Bool
  ir_only : Bool
  target_symbol : String
  solver_name : String
  axioms_audit : String
  receipt : ImplProofReceipt
}

///|
#derive(Eq, Debug)
pub(all) struct ImplReceiptBundle {
  schema_version : String
  generated_utc : String
  manifest_sha256 : String
  shipped_symbols_covered : Array[String]
  tool_probes : Array[ToolProbeRecord]
  positive_proofs : Array[BundleReceiptEntry]
  negative_controls : Array[BundleReceiptEntry]
  external_backend_probes : Array[BundleReceiptEntry]
}

///|
#derive(Eq, Debug)
pub(all) struct ManifestPositiveObligation {
  obligation_id : String
  target_path : String
  expected_target_sha256 : String
  target_symbol : String
  expected_theorem_type : String
  lane : ImplProofBackend
  solver : String
  secret_param_indices : Array[Int]
  required_property : String
  max_evidence_level : EvidenceLevel
  require_zero_custom_axioms : Bool
  require_ir_only : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ManifestNegativeControl {
  obligation_id : String
  target_path : String
  expected_target_sha256 : String
  target_symbol : String
  lane : ImplProofBackend
  solver : String
  secret_param_indices : Array[Int]
  required_property : String
  expected_status : String
}

///|
#derive(Eq, Debug)
pub(all) struct ManifestExternalProbe {
  obligation_id : String
  target_path : String
  expected_target_sha256 : String
  lane : ImplProofBackend
  max_evidence_level : EvidenceLevel
}

///|
/// Production source file pin in `release-manifest.json` (`Finding #14`).
/// Pins a real non-fixture production source file's live on-disk SHA-256 so any
/// mutation of shipped crypto/FFI code fails manifest verification fail-closed.
#derive(Eq, Debug)
pub(all) struct ManifestProductionSource {
  source_id : String
  target_path : String
  expected_sha256 : String
  covered_by_obligations : Array[String]
  description : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseManifest {
  schema_version : String
  positive_obligations : Array[ManifestPositiveObligation]
  negative_controls : Array[ManifestNegativeControl]
  external_probes : Array[ManifestExternalProbe]
  production_sources : Array[ManifestProductionSource]
}

///|
#derive(Eq, Debug)
pub(all) struct BundleVerifySummary {
  all_gates_passed : Bool
  positive_total : Int
  positive_proved : Int
  lean_l3_proved : Int
  llvm_ct_l2_proved : Int
  negative_total : Int
  negative_refuted : Int
  external_total : Int
  external_unavailable : Int
  external_proved : Int
  disk_hashes_verified : Int
  manifest_obligations_verified : Int
  production_sources_verified : Int
  replayed_obligations : Int
}

///|
fn write_tool_probe_json(sb : StringBuilder, p : ToolProbeRecord) -> Unit {
  sb.write_string("{\"available\":")
  sb.write_string(if p.available { "true" } else { "false" })
  sb.write_string(",\"backend\":")
  json_escape_into(sb, p.backend.canonical_name())
  sb.write_string(",\"binary\":")
  json_escape_into(sb, p.binary)
  sb.write_string(",\"tool\":")
  json_escape_into(sb, p.tool)
  sb.write_string(",\"version\":")
  json_escape_into(sb, p.version)
  sb.write_char('}')
}

///|
fn write_bundle_entry_json(sb : StringBuilder, e : BundleReceiptEntry) -> Unit {
  sb.write_string("{\"axioms_audit\":")
  json_escape_into(sb, e.axioms_audit)
  sb.write_string(",\"evidence_level\":")
  json_escape_into(sb, e.evidence_level.canonical_name())
  sb.write_string(",\"expected_outcome\":")
  json_escape_into(sb, e.expected_outcome)
  sb.write_string(",\"ir_only\":")
  sb.write_string(if e.ir_only { "true" } else { "false" })
  sb.write_string(",\"receipt\":")
  sb.write_string(e.receipt.to_canonical_json())
  sb.write_string(",\"solver_name\":")
  json_escape_into(sb, e.solver_name)
  sb.write_string(",\"target_symbol\":")
  json_escape_into(sb, e.target_symbol)
  sb.write_string(",\"upgradable_to_l3\":")
  sb.write_string(if e.upgradable_to_l3 { "true" } else { "false" })
  sb.write_char('}')
}

///|
/// Canonical JSON encoding for `selune_formal probe --json`.
pub fn tool_probes_to_json(
  probes : Array[ToolProbeRecord],
  generated_utc : String,
) -> String {
  let mut avail = 0
  for i = 0; i < probes.length(); i = i + 1 {
    if probes[i].available {
      avail = avail + 1
    }
  }
  let sb = StringBuilder(capacity=1024)
  sb.write_string("{\"available_count\":")
  sb.write_string(avail.to_string())
  sb.write_string(",\"generated_utc\":")
  json_escape_into(sb, generated_utc)
  sb.write_string(",\"tools\":[")
  for i = 0; i < probes.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_tool_probe_json(sb, probes[i])
  }
  sb.write_string("],\"total_count\":")
  sb.write_string(probes.length().to_string())
  sb.write_char('}')
  sb.to_string()
}

///|
/// Collect honest shipped (non-fixture) `target_path::target_symbol` identifiers
/// directly proved in `positive_proofs`. Returns `[]` when only fixture files are proved.
pub fn compute_shipped_symbols_covered(
  positive_proofs : Array[BundleReceiptEntry],
) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for i = 0; i < positive_proofs.length(); i = i + 1 {
    let e = positive_proofs[i]
    if e.receipt.status.is_proved() && !is_fixture_path(e.receipt.target_path) {
      let item = "\{e.receipt.target_path}::\{e.target_symbol}"
      if !map_has_true(seen, item) {
        seen.set(item, true)
        out.push(item)
      }
    }
  }
  // Deterministic insertion sort
  for i = 1; i < out.length(); i = i + 1 {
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
/// Deterministic canonical JSON encoding for a full implementation-verification
/// receipt bundle with honest non-upgradable `L3` (kernel-only Lean) vs `L2`
/// (SMT/LLVM-IR `ir_only: true`, negative controls, external probes) labels.
/// Sets `summary.all_gates_passed` to `false` whenever ANY external engine is unavailable.
pub fn ImplReceiptBundle::to_canonical_json(self : ImplReceiptBundle) -> String {
  let mut pos_proved = 0
  let mut lean_l3 = 0
  let mut llvm_l2 = 0
  for i = 0; i < self.positive_proofs.length(); i = i + 1 {
    let e = self.positive_proofs[i]
    if e.receipt.status.is_proved() {
      pos_proved = pos_proved + 1
      match (e.receipt.backend, e.evidence_level) {
        (LeanBvDecide, L3) => lean_l3 = lean_l3 + 1
        (LlvmCtSmt, L2) => llvm_l2 = llvm_l2 + 1
        _ => ()
      }
    }
  }
  let mut neg_refuted = 0
  for i = 0; i < self.negative_controls.length(); i = i + 1 {
    if self.negative_controls[i].receipt.status is Refuted(_) {
      neg_refuted = neg_refuted + 1
    }
  }
  let mut ext_unavail = 0
  let mut ext_proved = 0
  for i = 0; i < self.external_backend_probes.length(); i = i + 1 {
    match self.external_backend_probes[i].receipt.status {
      ToolUnavailable(_) => ext_unavail = ext_unavail + 1
      Proved => ext_proved = ext_proved + 1
      _ => ()
    }
  }
  let core_passed = self.positive_proofs.length() > 0 &&
    pos_proved == self.positive_proofs.length() &&
    lean_l3 > 0 &&
    llvm_l2 > 0 &&
    self.negative_controls.length() > 0 &&
    neg_refuted == self.negative_controls.length()
  let all_passed = core_passed &&
    ext_unavail == 0 &&
    ext_proved == self.external_backend_probes.length()
  let highest = if lean_l3 > 0 && core_passed { "L3" } else { "L2" }

  // Build deterministic sorted tool_versions entries from tool_probes
  let sorted_probes : Array[ToolProbeRecord] = []
  for p in self.tool_probes {
    sorted_probes.push(p)
  }
  for i = 1; i < sorted_probes.length(); i = i + 1 {
    let key = sorted_probes[i]
    let mut j = i - 1
    while j >= 0 && sorted_probes[j].tool > key.tool {
      sorted_probes[j + 1] = sorted_probes[j]
      j = j - 1
    }
    sorted_probes[j + 1] = key
  }

  let sb = StringBuilder(capacity=4096)
  sb.write_string("{\n")
  sb.write_string("  \"schema_version\": ")
  json_escape_into(sb, self.schema_version)
  sb.write_string(",\n  \"generated_utc\": ")
  json_escape_into(sb, self.generated_utc)
  sb.write_string(",\n  \"manifest_sha256\": ")
  json_escape_into(sb, self.manifest_sha256)
  sb.write_string(",\n  \"shipped_symbols_covered\": [")
  for i = 0; i < self.shipped_symbols_covered.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    json_escape_into(sb, self.shipped_symbols_covered[i])
  }
  sb.write_string("],\n  \"tool_versions\": {")
  for i = 0; i < sorted_probes.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    let p = sorted_probes[i]
    json_escape_into(sb, p.tool)
    sb.write_string(": ")
    json_escape_into(
      sb,
      if p.available && p.version.length() > 0 { p.version } else { "tool-error" },
    )
  }
  sb.write_string("},\n  \"evidence_policy\": {\n")
  sb.write_string("    \"highest_achieved_level\": ")
  json_escape_into(sb, highest)
  sb.write_string(",\n    \"l2_definition\": \"LLVM-IR relational QF_BV proofs (Z3 + cvc5, ir_only: true), native bv_decide proofs, adversarial negative-control refutations, and external tool probes (non-upgradable to L3)\"")
  sb.write_string(",\n    \"l3_definition\": \"kernel-checked Lean 4 proofs audited via #print axioms with zero sorryAx, zero _native.bv_decide.ax_*, and zero custom axioms\"")
  sb.write_string(",\n    \"non_upgradable_lattice\": true")
  sb.write_string(",\n    \"real_disk_hash_required\": true\n  }")
  sb.write_string(",\n  \"tool_probes\": [\n")
  for i = 0; i < self.tool_probes.length(); i = i + 1 {
    sb.write_string("    ")
    write_tool_probe_json(sb, self.tool_probes[i])
    if i + 1 < self.tool_probes.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"positive_proofs\": [\n")
  for i = 0; i < self.positive_proofs.length(); i = i + 1 {
    sb.write_string("    ")
    write_bundle_entry_json(sb, self.positive_proofs[i])
    if i + 1 < self.positive_proofs.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"negative_controls\": [\n")
  for i = 0; i < self.negative_controls.length(); i = i + 1 {
    sb.write_string("    ")
    write_bundle_entry_json(sb, self.negative_controls[i])
    if i + 1 < self.negative_controls.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"external_backend_probes\": [\n")
  for i = 0; i < self.external_backend_probes.length(); i = i + 1 {
    sb.write_string("    ")
    write_bundle_entry_json(sb, self.external_backend_probes[i])
    if i + 1 < self.external_backend_probes.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"summary\": {\n")
  sb.write_string("    \"all_gates_passed\": ")
  sb.write_string(if all_passed { "true" } else { "false" })
  sb.write_string(",\n    \"core_gates_passed\": ")
  sb.write_string(if core_passed { "true" } else { "false" })
  sb.write_string(",\n    \"external_proved\": ")
  sb.write_string(ext_proved.to_string())
  sb.write_string(",\n    \"external_total\": ")
  sb.write_string(self.external_backend_probes.length().to_string())
  sb.write_string(",\n    \"external_unavailable\": ")
  sb.write_string(ext_unavail.to_string())
  sb.write_string(",\n    \"lean_l3_proved\": ")
  sb.write_string(lean_l3.to_string())
  sb.write_string(",\n    \"llvm_ct_l2_proved\": ")
  sb.write_string(llvm_l2.to_string())
  sb.write_string(",\n    \"negative_refuted\": ")
  sb.write_string(neg_refuted.to_string())
  sb.write_string(",\n    \"negative_total\": ")
  sb.write_string(self.negative_controls.length().to_string())
  sb.write_string(",\n    \"positive_proved\": ")
  sb.write_string(pos_proved.to_string())
  sb.write_string(",\n    \"positive_total\": ")
  sb.write_string(self.positive_proofs.length().to_string())
  sb.write_string("\n  }\n}\n")
  sb.to_string()
}

///|
priv enum JsonVal {
  JNull
  JBool(Bool)
  JInt(Int)
  JStr(String)
  JArr(Array[JsonVal])
  JObj(Map[String, JsonVal])
}

///|
priv struct JsonParser {
  src : String
  len : Int
  mut pos : Int
}

///|
fn JsonParser::skip_ws(self : JsonParser) -> Unit {
  while self.pos < self.len {
    let cu = self.src.code_unit_at(self.pos).to_int()
    if cu == 32 || cu == 9 || cu == 10 || cu == 13 {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn JsonParser::peek(self : JsonParser) -> Int {
  if self.pos < self.len {
    self.src.code_unit_at(self.pos).to_int()
  } else {
    -1
  }
}

///|
fn hex_val(cu : Int) -> Int {
  if cu >= 48 && cu <= 57 {
    cu - 48
  } else if cu >= 97 && cu <= 102 {
    cu - 87
  } else if cu >= 65 && cu <= 70 {
    cu - 55
  } else {
    -1
  }
}

///|
fn JsonParser::parse_string(self : JsonParser) -> Result[String, String] {
  if self.peek() != 34 {
    return Err("expected '\"' at offset \{self.pos}")
  }
  self.pos = self.pos + 1
  let sb = StringBuilder(capacity=64)
  while self.pos < self.len {
    let cu = self.src.code_unit_at(self.pos).to_int()
    self.pos = self.pos + 1
    if cu == 34 {
      return Ok(sb.to_string())
    }
    if cu < 32 {
      return Err("unescaped control character in JSON string at offset \{self.pos}")
    }
    if cu == 92 {
      if self.pos >= self.len {
        return Err("unterminated escape in JSON string")
      }
      let esc = self.src.code_unit_at(self.pos).to_int()
      self.pos = self.pos + 1
      match esc {
        34 => sb.write_char('"')
        92 => sb.write_char('\\')
        47 => sb.write_char('/')
        98 => sb.write_char('\b')
        102 => sb.write_char('\u{0C}')
        110 => sb.write_char('\n')
        114 => sb.write_char('\r')
        116 => sb.write_char('\t')
        117 => {
          if self.pos + 4 > self.len {
            return Err("truncated \\u escape at offset \{self.pos}")
          }
          let mut code = 0
          for k = 0; k < 4; k = k + 1 {
            let h = hex_val(self.src.code_unit_at(self.pos + k).to_int())
            if h < 0 {
              return Err("invalid hex in \\u escape at offset \{self.pos}")
            }
            code = (code << 4) | h
          }
          self.pos = self.pos + 4
          sb.write_char(Int::unsafe_to_char(code))
        }
        _ => return Err("invalid JSON escape at offset \{self.pos}")
      }
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  Err("unterminated JSON string")
}

///|
fn JsonParser::parse_int(self : JsonParser) -> Result[Int, String] {
  let start = self.pos
  let mut neg = false
  if self.peek() == 45 {
    neg = true
    self.pos = self.pos + 1
  }
  let digit_start = self.pos
  let mut acc = 0
  while self.pos < self.len {
    let cu = self.src.code_unit_at(self.pos).to_int()
    if cu >= 48 && cu <= 57 {
      acc = acc * 10 + (cu - 48)
      self.pos = self.pos + 1
    } else {
      break
    }
  }
  if self.pos == digit_start {
    return Err("invalid JSON number at offset \{start}")
  }
  Ok(if neg { -acc } else { acc })
}

///|
fn JsonParser::expect_literal(self : JsonParser, lit : String) -> Result[Unit, String] {
  if self.pos + lit.length() > self.len {
    return Err("unexpected EOF expecting \{lit}")
  }
  for i = 0; i < lit.length(); i = i + 1 {
    if self.src.code_unit_at(self.pos + i) != lit.code_unit_at(i) {
      return Err("unexpected token at offset \{self.pos}")
    }
  }
  self.pos = self.pos + lit.length()
  Ok(())
}

///|
fn JsonParser::parse_value(self : JsonParser, depth : Int) -> Result[JsonVal, String] {
  if depth > 32 {
    return Err("JSON nesting depth exceeded")
  }
  self.skip_ws()
  let ch = self.peek()
  if ch == 34 {
    match self.parse_string() {
      Ok(s) => Ok(JStr(s))
      Err(e) => Err(e)
    }
  } else if ch == 123 {
    self.pos = self.pos + 1
    let obj : Map[String, JsonVal] = Map([])
    self.skip_ws()
    if self.peek() == 125 {
      self.pos = self.pos + 1
      return Ok(JObj(obj))
    }
    while true {
      self.skip_ws()
      let key = match self.parse_string() {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      self.skip_ws()
      if self.peek() != 58 {
        return Err("expected ':' after object key \{key}")
      }
      self.pos = self.pos + 1
      let val = match self.parse_value(depth + 1) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      obj.set(key, val)
      self.skip_ws()
      let sep = self.peek()
      if sep == 44 {
        self.pos = self.pos + 1
      } else if sep == 125 {
        self.pos = self.pos + 1
        break
      } else {
        return Err("expected ',' or '}' in JSON object at offset \{self.pos}")
      }
    }
    Ok(JObj(obj))
  } else if ch == 91 {
    self.pos = self.pos + 1
    let arr : Array[JsonVal] = []
    self.skip_ws()
    if self.peek() == 93 {
      self.pos = self.pos + 1
      return Ok(JArr(arr))
    }
    while true {
      let val = match self.parse_value(depth + 1) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      arr.push(val)
      self.skip_ws()
      let sep = self.peek()
      if sep == 44 {
        self.pos = self.pos + 1
      } else if sep == 93 {
        self.pos = self.pos + 1
        break
      } else {
        return Err("expected ',' or ']' in JSON array at offset \{self.pos}")
      }
    }
    Ok(JArr(arr))
  } else if ch == 116 {
    match self.expect_literal("true") {
      Ok(_) => Ok(JBool(true))
      Err(e) => Err(e)
    }
  } else if ch == 102 {
    match self.expect_literal("false") {
      Ok(_) => Ok(JBool(false))
      Err(e) => Err(e)
    }
  } else if ch == 110 {
    match self.expect_literal("null") {
      Ok(_) => Ok(JNull)
      Err(e) => Err(e)
    }
  } else if ch == 45 || (ch >= 48 && ch <= 57) {
    match self.parse_int() {
      Ok(n) => Ok(JInt(n))
      Err(e) => Err(e)
    }
  } else {
    Err("unexpected char in JSON at offset \{self.pos}")
  }
}

///|
fn parse_json_strict(src : String) -> Result[JsonVal, String] {
  let p : JsonParser = { src, len: src.length(), pos: 0 }
  let val = match p.parse_value(0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  p.skip_ws()
  if p.pos != p.len {
    return Err("trailing characters after JSON root at offset \{p.pos}")
  }
  Ok(val)
}

///|
fn obj_get_str(obj : Map[String, JsonVal], key : String) -> Result[String, String] {
  match obj.get(key) {
    Some(JStr(s)) => Ok(s)
    _ => Err("missing or non-string field `\{key}`")
  }
}

///|
fn obj_get_bool(obj : Map[String, JsonVal], key : String) -> Result[Bool, String] {
  match obj.get(key) {
    Some(JBool(b)) => Ok(b)
    _ => Err("missing or non-bool field `\{key}`")
  }
}

///|
fn obj_get_int(obj : Map[String, JsonVal], key : String) -> Result[Int, String] {
  match obj.get(key) {
    Some(JInt(n)) => Ok(n)
    _ => Err("missing or non-int field `\{key}`")
  }
}

///|
fn obj_get_arr(obj : Map[String, JsonVal], key : String) -> Result[Array[JsonVal], String] {
  match obj.get(key) {
    Some(JArr(a)) => Ok(a)
    _ => Err("missing or non-array field `\{key}`")
  }
}

///|
fn obj_get_obj(
  obj : Map[String, JsonVal],
  key : String,
) -> Result[Map[String, JsonVal], String] {
  match obj.get(key) {
    Some(JObj(m)) => Ok(m)
    _ => Err("missing or non-object field `\{key}`")
  }
}

///|
fn parse_backend_name(name : String) -> Result[ImplProofBackend, String] {
  match name {
    "lean_bv_decide" => Ok(LeanBvDecide)
    "llvm_ct_smt" => Ok(LlvmCtSmt)
    "cbmc" => Ok(Cbmc)
    "binsec_rel" => Ok(BinsecRel)
    "cryptoline" => Ok(CryptoLine)
    "saw" => Ok(Saw)
    "bitwuzla" => Ok(Bitwuzla)
    _ => Err("unknown backend `\{name}`")
  }
}

///|
fn parse_receipt_object(obj : Map[String, JsonVal]) -> Result[ImplProofReceipt, String] {
  let obligation_id = match obj_get_str(obj, "obligation_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend_str = match obj_get_str(obj, "backend") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend = match parse_backend_name(backend_str) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let status_tag = match obj_get_str(obj, "status") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let status_detail = match obj_get_str(obj, "status_detail") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let status : ImplProofStatus = match status_tag {
    "proved" => Proved
    "disproved" | "counterexample" | "refuted" => Refuted(status_detail)
    "unsupported" => Unsupported(status_detail)
    "tool-error" | "tool_unavailable" => ToolUnavailable(status_detail)
    "timeout" | "budget_exceeded" => BudgetExceeded(status_detail)
    "unknown" | "failed" | "cancelled" | "passed" =>
      Unsupported(
        if status_detail.length() > 0 {
          "evidence_status=\{status_tag}: \{status_detail}"
        } else {
          "evidence_status=\{status_tag}"
        },
      )
    _ => return Err("unknown receipt status `\{status_tag}`")
  }
  let target_path = match obj_get_str(obj, "target_path") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target_sha256 = match obj_get_str(obj, "target_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let solver_version = match obj_get_str(obj, "solver_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let property_kind = match obj_get_str(obj, "property_kind") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let counterexample_summary = match obj_get_str(obj, "counterexample_summary") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let timestamp_utc = match obj_get_str(obj, "timestamp_utc") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    obligation_id,
    backend,
    status,
    target_path,
    target_sha256,
    solver_version,
    property_kind,
    counterexample_summary,
    timestamp_utc,
  })
}

///|
fn is_safe_repo_relative_path(path : String) -> Bool {
  if is_blank_string(path) {
    return false
  }
  if path.code_unit_at(0).to_int() == 47 {
    return false
  }
  if str_contains(path, "..") || str_contains(path, "\\") {
    return false
  }
  true
}

///|
fn is_valid_kernel_only_axioms_audit(audit : String) -> Bool {
  starts_with_str(audit, "kernel-only:") &&
  !str_contains(audit, "sorryAx") &&
  !str_contains(audit, "_native.bv_decide.ax_") &&
  !str_contains(audit, "ofReduceBool") &&
  !str_contains(audit, "trustCompiler") &&
  !str_contains(audit, "rejected")
}

///|
/// Fail-closed verifier for a canonical `ImplReceiptBundle` JSON document using
/// an INDEPENDENT disk-hash resolver (`resolve_disk_sha256`).
///
/// NEVER trusts `rec.target_sha256` as its own expected hash: every single entry
/// in `positive_proofs`, `negative_controls`, and `external_backend_probes` MUST
/// point to a safe repo-relative `target_path` whose independently read disk
/// SHA-256 equals `rec.target_sha256`.
///
/// Enforces the honest non-upgradable `L2`/`L3` lattice:
///   - `llvm_ct_smt` and all external backends are strictly capped at `L2` (`ir_only: true` for LLVM-IR);
///   - `L3` is strictly reserved for kernel-checked Lean 4 proofs with clean `kernel-only:` `#print axioms` audit;
///   - Zero duplicate `obligation_id`s, zero `Unsupported`/`ToolUnavailable` claiming `Proved`.
pub fn verify_receipt_bundle_with_hashes(
  json_text : String,
  resolve_disk_sha256 : (String) -> Result[String, String],
) -> Result[BundleVerifySummary, String] {
  let root = match parse_json_strict(json_text) {
    Ok(JObj(m)) => m
    Ok(_) => return Err("receipt bundle root must be a JSON object")
    Err(e) => return Err("JSON parse error: \{e}")
  }
  let schema = match obj_get_str(root, "schema_version") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if schema != RECEIPT_BUNDLE_SCHEMA_V1 {
    return Err("unsupported schema_version `\{schema}` (expected `\{RECEIPT_BUNDLE_SCHEMA_V1}`)")
  }
  let gen_utc = match obj_get_str(root, "generated_utc") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if is_blank_string(gen_utc) {
    return Err("empty generated_utc")
  }
  let policy = match obj_get_obj(root, "evidence_policy") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  match obj_get_bool(policy, "non_upgradable_lattice") {
    Ok(true) => ()
    _ => return Err("evidence_policy.non_upgradable_lattice must be true")
  }
  match obj_get_bool(policy, "real_disk_hash_required") {
    Ok(true) => ()
    _ => return Err("evidence_policy.real_disk_hash_required must be true")
  }

  let probes_arr = match obj_get_arr(root, "tool_probes") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if probes_arr.length() == 0 {
    return Err("tool_probes must not be empty")
  }
  let backend_avail : Map[String, Bool] = Map([])
  for i = 0; i < probes_arr.length(); i = i + 1 {
    let p_obj = match probes_arr[i] {
      JObj(m) => m
      _ => return Err("tool_probes[\{i}] must be an object")
    }
    let bname = match obj_get_str(p_obj, "backend") {
      Ok(s) => s
      Err(e) => return Err("tool_probes[\{i}]: \{e}")
    }
    let avail = match obj_get_bool(p_obj, "available") {
      Ok(b) => b
      Err(e) => return Err("tool_probes[\{i}]: \{e}")
    }
    if avail {
      backend_avail.set(bname, true)
    } else if !map_has_true(backend_avail, bname) {
      backend_avail.set(bname, false)
    }
  }

  let seen_obligations : Map[String, Bool] = Map([])
  let mut disk_hashes_verified = 0

  // Validate positive_proofs
  let pos_arr = match obj_get_arr(root, "positive_proofs") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if pos_arr.length() == 0 {
    return Err("positive_proofs must not be empty")
  }
  let mut pos_proved = 0
  let mut lean_l3_proved = 0
  let mut llvm_ct_l2_proved = 0
  for i = 0; i < pos_arr.length(); i = i + 1 {
    let entry = match pos_arr[i] {
      JObj(m) => m
      _ => return Err("positive_proofs[\{i}] must be an object")
    }
    let level = match obj_get_str(entry, "evidence_level") {
      Ok(s) => s
      Err(e) => return Err("positive_proofs[\{i}]: \{e}")
    }
    match obj_get_str(entry, "expected_outcome") {
      Ok("proved") => ()
      Ok(other) =>
        return Err("positive_proofs[\{i}] expected_outcome must be `proved`, got `\{other}`")
      Err(e) => return Err("positive_proofs[\{i}]: \{e}")
    }
    match obj_get_bool(entry, "upgradable_to_l3") {
      Ok(false) => ()
      _ => return Err("positive_proofs[\{i}].upgradable_to_l3 must be false")
    }
    let ir_only = match obj_get_bool(entry, "ir_only") {
      Ok(b) => b
      Err(e) => return Err("positive_proofs[\{i}]: \{e}")
    }
    let axioms_audit = match obj_get_str(entry, "axioms_audit") {
      Ok(s) => s
      Err(e) => return Err("positive_proofs[\{i}]: \{e}")
    }
    let rec_obj = match obj_get_obj(entry, "receipt") {
      Ok(m) => m
      Err(e) => return Err("positive_proofs[\{i}]: \{e}")
    }
    let rec = match parse_receipt_object(rec_obj) {
      Ok(r) => r
      Err(e) => return Err("positive_proofs[\{i}].receipt: \{e}")
    }
    if map_has_true(seen_obligations, rec.obligation_id) {
      return Err("duplicate obligation_id `\{rec.obligation_id}` in receipt bundle")
    }
    seen_obligations.set(rec.obligation_id, true)
    if !is_safe_repo_relative_path(rec.target_path) {
      return Err("positive_proofs[\{i}] unsafe or empty target_path `\{rec.target_path}`")
    }
    let disk_sha = match resolve_disk_sha256(rec.target_path) {
      Ok(h) => h
      Err(e) => return Err("positive_proofs[\{i}] disk hash lookup failed for `\{rec.target_path}`: \{e}")
    }
    match verify_impl_proof_receipt(rec, disk_sha) {
      Ok(_) => disk_hashes_verified = disk_hashes_verified + 1
      Err(e) => return Err("positive_proofs[\{i}] failed verification against disk file `\{rec.target_path}`: \{e}")
    }
    let bkey = rec.backend.canonical_name()
    if !map_has_true(backend_avail, bkey) {
      return Err("positive_proofs[\{i}] claims Proved for unavailable backend `\{bkey}`")
    }
    match rec.backend {
      LeanBvDecide => {
        if !starts_with_str(rec.property_kind, "bv_") {
          return Err("positive_proofs[\{i}] Lean proof property_kind must start with `bv_`")
        }
        if ir_only {
          return Err("positive_proofs[\{i}] Lean proof must not set ir_only=true")
        }
        if level == "L3" {
          if !is_valid_kernel_only_axioms_audit(axioms_audit) {
            return Err(
              "positive_proofs[\{i}] stamped L3 without clean kernel-only #print axioms audit (`\{axioms_audit}`)",
            )
          }
          lean_l3_proved = lean_l3_proved + 1
        } else if level == "L2" {
          if !starts_with_str(axioms_audit, "native-bv-L2:") ||
            str_contains(axioms_audit, "sorryAx") ||
            str_contains(axioms_audit, "rejected") {
            return Err("positive_proofs[\{i}] invalid Lean L2 axioms_audit `\{axioms_audit}`")
          }
        } else {
          return Err("positive_proofs[\{i}] invalid evidence_level `\{level}`")
        }
      }
      LlvmCtSmt => {
        if level != "L2" {
          return Err(
            "positive_proofs[\{i}] SMT/LLVM-IR proof MUST be capped at L2 (non-upgradable lattice), got `\{level}`",
          )
        }
        if !ir_only {
          return Err("positive_proofs[\{i}] LLVM-IR CT proof must declare `ir_only: true`")
        }
        if !starts_with_str(rec.property_kind, "llvm_ir_") {
          return Err("positive_proofs[\{i}] LLVM-IR proof property_kind must start with `llvm_ir_`")
        }
        llvm_ct_l2_proved = llvm_ct_l2_proved + 1
      }
      Cbmc | BinsecRel | CryptoLine | Saw | Bitwuzla =>
        if level != "L2" {
          return Err(
            "positive_proofs[\{i}] external SMT/BMC backend `\{bkey}` MUST be capped at L2, got `\{level}`",
          )
        }
    }
    pos_proved = pos_proved + 1
  }
  if lean_l3_proved == 0 {
    return Err("bundle missing required kernel-checked Lean 4 L3 positive proof")
  }
  if llvm_ct_l2_proved == 0 {
    return Err("bundle missing required LLVM-IR CT SMT L2 positive proof")
  }

  // Validate negative_controls (all MUST be L2 Refuted with real on-disk target hash)
  let neg_arr = match obj_get_arr(root, "negative_controls") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if neg_arr.length() == 0 {
    return Err("negative_controls must not be empty")
  }
  let mut neg_refuted = 0
  let mut lean_neg = 0
  let mut llvm_neg = 0
  for i = 0; i < neg_arr.length(); i = i + 1 {
    let entry = match neg_arr[i] {
      JObj(m) => m
      _ => return Err("negative_controls[\{i}] must be an object")
    }
    match obj_get_str(entry, "evidence_level") {
      Ok("L2") => ()
      Ok(other) =>
        return Err("negative_controls[\{i}] must carry evidence_level L2, got `\{other}`")
      Err(e) => return Err("negative_controls[\{i}]: \{e}")
    }
    match obj_get_bool(entry, "upgradable_to_l3") {
      Ok(false) => ()
      _ => return Err("negative_controls[\{i}].upgradable_to_l3 must be false")
    }
    match obj_get_str(entry, "expected_outcome") {
      Ok("disproved") | Ok("counterexample") | Ok("refuted") => ()
      Ok(other) =>
        return Err(
          "negative_controls[\{i}] expected_outcome must be `disproved`/`counterexample`/`refuted`, got `\{other}`",
        )
      Err(e) => return Err("negative_controls[\{i}]: \{e}")
    }
    let rec_obj = match obj_get_obj(entry, "receipt") {
      Ok(m) => m
      Err(e) => return Err("negative_controls[\{i}]: \{e}")
    }
    let rec = match parse_receipt_object(rec_obj) {
      Ok(r) => r
      Err(e) => return Err("negative_controls[\{i}].receipt: \{e}")
    }
    if map_has_true(seen_obligations, rec.obligation_id) {
      return Err("duplicate obligation_id `\{rec.obligation_id}` in receipt bundle")
    }
    seen_obligations.set(rec.obligation_id, true)
    if !is_safe_repo_relative_path(rec.target_path) {
      return Err("negative_controls[\{i}] unsafe or empty target_path `\{rec.target_path}`")
    }
    let disk_sha = match resolve_disk_sha256(rec.target_path) {
      Ok(h) => h
      Err(e) => return Err("negative_controls[\{i}] disk hash lookup failed for `\{rec.target_path}`: \{e}")
    }
    if !is_valid_sha256_hex(disk_sha) ||
      is_all_zero_hex(disk_sha) ||
      rec.target_sha256 != disk_sha {
      return Err(
        "negative_controls[\{i}] target_sha256 mismatch against disk file `\{rec.target_path}`",
      )
    }
    disk_hashes_verified = disk_hashes_verified + 1
    if is_blank_string(rec.obligation_id) ||
      is_blank_string(rec.property_kind) ||
      is_blank_string(rec.solver_version) ||
      is_blank_string(rec.timestamp_utc) {
      return Err("negative_controls[\{i}] missing required metadata")
    }
    match rec.status {
      Refuted(_) => {
        if is_blank_string(rec.counterexample_summary) {
          return Err("negative_controls[\{i}] missing counterexample_summary")
        }
        neg_refuted = neg_refuted + 1
      }
      Proved =>
        return Err("negative_controls[\{i}] falsely claimed Proved on a leaky/broken control")
      Unsupported(r) =>
        return Err("negative_controls[\{i}] returned Unsupported instead of Refuted: \{r}")
      ToolUnavailable(r) =>
        return Err("negative_controls[\{i}] failed closed as ToolUnavailable: \{r}")
      BudgetExceeded(r) =>
        return Err("negative_controls[\{i}] exceeded budget: \{r}")
    }
    match rec.backend {
      LeanBvDecide => lean_neg = lean_neg + 1
      LlvmCtSmt => llvm_neg = llvm_neg + 1
      _ => ()
    }
  }
  if lean_neg == 0 {
    return Err("bundle missing required Lean 4 negative control")
  }
  if llvm_neg == 0 {
    return Err("bundle missing required LLVM-IR CT SMT negative control")
  }

  // Validate external_backend_probes (real disk hash + zero ToolUnavailable claiming Proved or L3)
  let ext_arr = match obj_get_arr(root, "external_backend_probes") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let mut ext_unavail = 0
  let mut ext_proved = 0
  for i = 0; i < ext_arr.length(); i = i + 1 {
    let entry = match ext_arr[i] {
      JObj(m) => m
      _ => return Err("external_backend_probes[\{i}] must be an object")
    }
    let level = match obj_get_str(entry, "evidence_level") {
      Ok(s) => s
      Err(e) => return Err("external_backend_probes[\{i}]: \{e}")
    }
    if level != "L2" {
      return Err(
        "external_backend_probes[\{i}] MUST be capped at L2 (non-upgradable lattice), got `\{level}`",
      )
    }
    match obj_get_bool(entry, "upgradable_to_l3") {
      Ok(false) => ()
      _ => return Err("external_backend_probes[\{i}].upgradable_to_l3 must be false")
    }
    let rec_obj = match obj_get_obj(entry, "receipt") {
      Ok(m) => m
      Err(e) => return Err("external_backend_probes[\{i}]: \{e}")
    }
    let rec = match parse_receipt_object(rec_obj) {
      Ok(r) => r
      Err(e) => return Err("external_backend_probes[\{i}].receipt: \{e}")
    }
    if map_has_true(seen_obligations, rec.obligation_id) {
      return Err("duplicate obligation_id `\{rec.obligation_id}` in receipt bundle")
    }
    seen_obligations.set(rec.obligation_id, true)
    if !is_safe_repo_relative_path(rec.target_path) {
      return Err("external_backend_probes[\{i}] unsafe target_path `\{rec.target_path}`")
    }
    let disk_sha = match resolve_disk_sha256(rec.target_path) {
      Ok(h) => h
      Err(e) => return Err("external_backend_probes[\{i}] disk hash lookup failed for `\{rec.target_path}`: \{e}")
    }
    if !is_valid_sha256_hex(disk_sha) ||
      is_all_zero_hex(disk_sha) ||
      rec.target_sha256 != disk_sha {
      return Err(
        "external_backend_probes[\{i}] target_sha256 mismatch against disk file `\{rec.target_path}`",
      )
    }
    disk_hashes_verified = disk_hashes_verified + 1
    let bkey = rec.backend.canonical_name()
    let avail = map_has_true(backend_avail, bkey)
    match rec.status {
      ToolUnavailable(_) => ext_unavail = ext_unavail + 1
      Proved => {
        if !avail {
          return Err(
            "external_backend_probes[\{i}] claims Proved while `\{bkey}` is unavailable",
          )
        }
        match verify_impl_proof_receipt(rec, disk_sha) {
          Ok(_) => ext_proved = ext_proved + 1
          Err(e) => return Err("external_backend_probes[\{i}] invalid Proved receipt: \{e}")
        }
      }
      Refuted(_) | Unsupported(_) | BudgetExceeded(_) => ()
    }
  }

  // Optional top-level `manifest_sha256` must be valid lowercase 64-hex if non-empty
  match root.get("manifest_sha256") {
    Some(JStr(ms)) =>
      if ms.length() > 0 && (!is_valid_sha256_hex(ms) || is_all_zero_hex(ms)) {
        return Err("bundle manifest_sha256 is malformed or all-zero")
      }
    Some(_) => return Err("bundle manifest_sha256 must be a string")
    None => ()
  }

  let summary = match obj_get_obj(root, "summary") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let core_passed = pos_arr.length() > 0 &&
    pos_proved == pos_arr.length() &&
    lean_l3_proved > 0 &&
    llvm_ct_l2_proved > 0 &&
    neg_arr.length() > 0 &&
    neg_refuted == neg_arr.length()
  if !core_passed {
    return Err("core proof gates did not pass (positive/negative/L3/L2 checks incomplete)")
  }
  let expected_all_passed = core_passed &&
    ext_unavail == 0 &&
    ext_proved == ext_arr.length()
  match obj_get_bool(summary, "all_gates_passed") {
    Ok(claimed) => {
      if claimed && ext_unavail > 0 {
        return Err(
          "summary.all_gates_passed MUST be false when external_unavailable > 0 (got external_unavailable=\{ext_unavail})",
        )
      }
      if claimed != expected_all_passed {
        return Err(
          "summary.all_gates_passed mismatch (claimed=\{claimed}, expected=\{expected_all_passed})",
        )
      }
    }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "positive_total") {
    Ok(n) => if n != pos_arr.length() { return Err("summary.positive_total mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "positive_proved") {
    Ok(n) => if n != pos_proved { return Err("summary.positive_proved mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "lean_l3_proved") {
    Ok(n) => if n != lean_l3_proved { return Err("summary.lean_l3_proved mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "llvm_ct_l2_proved") {
    Ok(n) => if n != llvm_ct_l2_proved { return Err("summary.llvm_ct_l2_proved mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "negative_total") {
    Ok(n) => if n != neg_arr.length() { return Err("summary.negative_total mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "negative_refuted") {
    Ok(n) => if n != neg_refuted { return Err("summary.negative_refuted mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "external_total") {
    Ok(n) => if n != ext_arr.length() { return Err("summary.external_total mismatch") }
    Err(e) => return Err(e)
  }
  match obj_get_int(summary, "external_unavailable") {
    Ok(n) => if n != ext_unavail { return Err("summary.external_unavailable mismatch") }
    Err(e) => return Err(e)
  }

  Ok({
    all_gates_passed: expected_all_passed,
    positive_total: pos_arr.length(),
    positive_proved: pos_proved,
    lean_l3_proved,
    llvm_ct_l2_proved,
    negative_total: neg_arr.length(),
    negative_refuted: neg_refuted,
    external_total: ext_arr.length(),
    external_unavailable: ext_unavail,
    external_proved: ext_proved,
    disk_hashes_verified,
    manifest_obligations_verified: 0,
    production_sources_verified: 0,
    replayed_obligations: 0,
  })
}

///|
fn parse_evidence_level_str(s : String) -> Result[EvidenceLevel, String] {
  match s {
    "L2" => Ok(L2)
    "L3" => Ok(L3)
    _ => Err("invalid evidence level `\{s}` (expected L2 or L3)")
  }
}

///|
fn parse_int_array(obj : Map[String, JsonVal], key : String) -> Result[Array[Int], String] {
  let arr = match obj_get_arr(obj, key) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let out : Array[Int] = []
  for i = 0; i < arr.length(); i = i + 1 {
    match arr[i] {
      JInt(n) => out.push(n)
      _ => return Err("field `\{key}`[\{i}] must be an integer")
    }
  }
  Ok(out)
}

///|
fn parse_string_array(
  obj : Map[String, JsonVal],
  key : String,
) -> Result[Array[String], String] {
  let arr = match obj_get_arr(obj, key) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let out : Array[String] = []
  for i = 0; i < arr.length(); i = i + 1 {
    match arr[i] {
      JStr(s) => out.push(s)
      _ => return Err("field `\{key}`[\{i}] must be a string")
    }
  }
  Ok(out)
}

///|
fn is_fixture_path(path : String) -> Bool {
  path.has_prefix("libs/formal_bridge/fixtures/") ||
  path.contains("/fixtures/")
}

///|
/// Parse an independent checked-in `ReleaseManifest` JSON file (`release-manifest.json`).
/// Strictly fail-closed on malformed JSON, wrong schema, duplicate obligation IDs,
/// unsafe paths, or invalid backend/evidence-level specs.
pub fn parse_release_manifest_json(json_text : String) -> Result[ReleaseManifest, String] {
  let root = match parse_json_strict(json_text) {
    Ok(JObj(m)) => m
    Ok(_) => return Err("release manifest root must be a JSON object")
    Err(e) => return Err("manifest JSON parse error: \{e}")
  }
  let schema = match obj_get_str(root, "schema_version") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if schema != RELEASE_MANIFEST_SCHEMA_V1 {
    return Err(
      "unsupported manifest schema_version `\{schema}` (expected `\{RELEASE_MANIFEST_SCHEMA_V1}`)",
    )
  }
  let seen_ids : Map[String, Bool] = Map([])

  let pos_raw = match obj_get_arr(root, "positive_obligations") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if pos_raw.length() == 0 {
    return Err("manifest positive_obligations must not be empty")
  }
  let positive_obligations : Array[ManifestPositiveObligation] = []
  for i = 0; i < pos_raw.length(); i = i + 1 {
    let m = match pos_raw[i] {
      JObj(obj) => obj
      _ => return Err("manifest positive_obligations[\{i}] must be an object")
    }
    let obligation_id = match obj_get_str(m, "obligation_id") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    if is_blank_string(obligation_id) || map_has_true(seen_ids, obligation_id) {
      return Err("manifest duplicate or blank obligation_id `\{obligation_id}`")
    }
    seen_ids.set(obligation_id, true)
    let target_path = match obj_get_str(m, "target_path") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    if !is_safe_repo_relative_path(target_path) {
      return Err("manifest positive[\{i}] unsafe target_path `\{target_path}`")
    }
    let expected_target_sha256 = match obj_get_str(m, "expected_target_sha256") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    if !is_valid_sha256_hex(expected_target_sha256) ||
      is_all_zero_hex(expected_target_sha256) {
      return Err(
        "manifest positive[\{i}] invalid or all-zero expected_target_sha256 `\{expected_target_sha256}`",
      )
    }
    let target_symbol = match obj_get_str(m, "target_symbol") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    if is_blank_string(target_symbol) {
      return Err("manifest positive[\{i}] empty target_symbol")
    }
    let expected_theorem_type = match m.get("expected_theorem_type") {
      Some(JStr(s)) => s
      Some(_) =>
        return Err("manifest positive[\{i}] non-string expected_theorem_type")
      None => ""
    }
    let lane_str = match obj_get_str(m, "lane") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let lane = match parse_backend_name(lane_str) {
      Ok(b) => b
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let solver = match obj_get_str(m, "solver") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let secret_param_indices = match parse_int_array(m, "secret_param_indices") {
      Ok(a) => a
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let required_property = match obj_get_str(m, "required_property") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let max_lvl_str = match obj_get_str(m, "max_evidence_level") {
      Ok(s) => s
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let max_evidence_level = match parse_evidence_level_str(max_lvl_str) {
      Ok(l) => l
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    // Enforce non-upgradable lattice even inside manifest
    if lane != LeanBvDecide && max_evidence_level == L3 {
      return Err(
        "manifest positive[\{i}] violates non-upgradable lattice: `\{lane_str}` cannot have max_evidence_level L3",
      )
    }
    if lane == LeanBvDecide &&
      max_evidence_level == L3 &&
      is_blank_string(expected_theorem_type) {
      return Err(
        "manifest positive[\{i}] Lean L3 obligation `\{obligation_id}` must pin non-empty expected_theorem_type",
      )
    }
    let require_zero_custom_axioms = match obj_get_bool(m, "require_zero_custom_axioms") {
      Ok(b) => b
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    let require_ir_only = match obj_get_bool(m, "require_ir_only") {
      Ok(b) => b
      Err(e) => return Err("manifest positive[\{i}]: \{e}")
    }
    positive_obligations.push({
      obligation_id,
      target_path,
      expected_target_sha256,
      target_symbol,
      expected_theorem_type,
      lane,
      solver,
      secret_param_indices,
      required_property,
      max_evidence_level,
      require_zero_custom_axioms,
      require_ir_only,
    })
  }

  let neg_raw = match obj_get_arr(root, "negative_controls") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  if neg_raw.length() == 0 {
    return Err("manifest negative_controls must not be empty")
  }
  let negative_controls : Array[ManifestNegativeControl] = []
  for i = 0; i < neg_raw.length(); i = i + 1 {
    let m = match neg_raw[i] {
      JObj(obj) => obj
      _ => return Err("manifest negative_controls[\{i}] must be an object")
    }
    let obligation_id = match obj_get_str(m, "obligation_id") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    if is_blank_string(obligation_id) || map_has_true(seen_ids, obligation_id) {
      return Err("manifest duplicate or blank obligation_id `\{obligation_id}`")
    }
    seen_ids.set(obligation_id, true)
    let target_path = match obj_get_str(m, "target_path") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    if !is_safe_repo_relative_path(target_path) {
      return Err("manifest negative[\{i}] unsafe target_path `\{target_path}`")
    }
    let expected_target_sha256 = match obj_get_str(m, "expected_target_sha256") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    if !is_valid_sha256_hex(expected_target_sha256) ||
      is_all_zero_hex(expected_target_sha256) {
      return Err(
        "manifest negative[\{i}] invalid or all-zero expected_target_sha256 `\{expected_target_sha256}`",
      )
    }
    let target_symbol = match obj_get_str(m, "target_symbol") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    let lane_str = match obj_get_str(m, "lane") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    let lane = match parse_backend_name(lane_str) {
      Ok(b) => b
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    let solver = match obj_get_str(m, "solver") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    let secret_param_indices = match parse_int_array(m, "secret_param_indices") {
      Ok(a) => a
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    let required_property = match obj_get_str(m, "required_property") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    let expected_status = match obj_get_str(m, "expected_status") {
      Ok(s) => s
      Err(e) => return Err("manifest negative[\{i}]: \{e}")
    }
    if expected_status != "refuted" {
      return Err("manifest negative[\{i}] expected_status must be `refuted`")
    }
    negative_controls.push({
      obligation_id,
      target_path,
      expected_target_sha256,
      target_symbol,
      lane,
      solver,
      secret_param_indices,
      required_property,
      expected_status,
    })
  }

  let ext_raw = match obj_get_arr(root, "external_probes") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let external_probes : Array[ManifestExternalProbe] = []
  for i = 0; i < ext_raw.length(); i = i + 1 {
    let m = match ext_raw[i] {
      JObj(obj) => obj
      _ => return Err("manifest external_probes[\{i}] must be an object")
    }
    let obligation_id = match obj_get_str(m, "obligation_id") {
      Ok(s) => s
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    if is_blank_string(obligation_id) || map_has_true(seen_ids, obligation_id) {
      return Err("manifest duplicate or blank obligation_id `\{obligation_id}`")
    }
    seen_ids.set(obligation_id, true)
    let target_path = match obj_get_str(m, "target_path") {
      Ok(s) => s
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    if !is_safe_repo_relative_path(target_path) {
      return Err("manifest external[\{i}] unsafe target_path `\{target_path}`")
    }
    let expected_target_sha256 = match obj_get_str(m, "expected_target_sha256") {
      Ok(s) => s
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    if !is_valid_sha256_hex(expected_target_sha256) ||
      is_all_zero_hex(expected_target_sha256) {
      return Err(
        "manifest external[\{i}] invalid or all-zero expected_target_sha256 `\{expected_target_sha256}`",
      )
    }
    let lane_str = match obj_get_str(m, "lane") {
      Ok(s) => s
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    let lane = match parse_backend_name(lane_str) {
      Ok(b) => b
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    let max_lvl_str = match obj_get_str(m, "max_evidence_level") {
      Ok(s) => s
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    let max_evidence_level = match parse_evidence_level_str(max_lvl_str) {
      Ok(l) => l
      Err(e) => return Err("manifest external[\{i}]: \{e}")
    }
    if max_evidence_level == L3 {
      return Err("manifest external[\{i}] cannot allow L3")
    }
    external_probes.push({
      obligation_id,
      target_path,
      expected_target_sha256,
      lane,
      max_evidence_level,
    })
  }

  let prod_raw = match obj_get_arr(root, "production_sources") {
    Ok(a) => a
    Err(e) => return Err("manifest missing required `production_sources`: \{e}")
  }
  if prod_raw.length() == 0 {
    return Err("manifest `production_sources` must not be empty")
  }
  let seen_prod_ids : Map[String, Bool] = Map([])
  let seen_prod_paths : Map[String, Bool] = Map([])
  let production_sources : Array[ManifestProductionSource] = []
  for i = 0; i < prod_raw.length(); i = i + 1 {
    let m = match prod_raw[i] {
      JObj(obj) => obj
      _ => return Err("manifest production_sources[\{i}] must be an object")
    }
    let source_id = match obj_get_str(m, "source_id") {
      Ok(s) => s
      Err(e) => return Err("manifest production_sources[\{i}]: \{e}")
    }
    if is_blank_string(source_id) || map_has_true(seen_prod_ids, source_id) {
      return Err("manifest duplicate or blank production source_id `\{source_id}`")
    }
    seen_prod_ids.set(source_id, true)
    let target_path = match obj_get_str(m, "target_path") {
      Ok(s) => s
      Err(e) => return Err("manifest production_sources[\{i}]: \{e}")
    }
    if !is_safe_repo_relative_path(target_path) {
      return Err(
        "manifest production_sources[\{i}] unsafe target_path `\{target_path}`",
      )
    }
    if is_fixture_path(target_path) {
      return Err(
        "manifest production_sources[\{i}] forbids fixture path `\{target_path}`; must pin a real production source file",
      )
    }
    if map_has_true(seen_prod_paths, target_path) {
      return Err(
        "manifest duplicate production_sources target_path `\{target_path}`",
      )
    }
    seen_prod_paths.set(target_path, true)
    let expected_sha256 = match obj_get_str(m, "expected_sha256") {
      Ok(s) => s
      Err(e) => return Err("manifest production_sources[\{i}]: \{e}")
    }
    if !is_valid_sha256_hex(expected_sha256) ||
      is_all_zero_hex(expected_sha256) {
      return Err(
        "manifest production_sources[\{i}] invalid or all-zero expected_sha256 `\{expected_sha256}`",
      )
    }
    let covered_by_obligations = match parse_string_array(m, "covered_by_obligations") {
      Ok(a) => a
      Err(e) => return Err("manifest production_sources[\{i}]: \{e}")
    }
    if covered_by_obligations.length() == 0 {
      return Err(
        "manifest production_sources[\{i}] `covered_by_obligations` must not be empty",
      )
    }
    for j = 0; j < covered_by_obligations.length(); j = j + 1 {
      let ob_id = covered_by_obligations[j]
      if is_blank_string(ob_id) || !map_has_true(seen_ids, ob_id) {
        return Err(
          "manifest production_sources[\{i}] references unknown obligation_id `\{ob_id}`",
        )
      }
    }
    let description = match m.get("description") {
      Some(JStr(s)) => s
      Some(_) =>
        return Err("manifest production_sources[\{i}] non-string description")
      None => ""
    }
    production_sources.push({
      source_id,
      target_path,
      expected_sha256,
      covered_by_obligations,
      description,
    })
  }

  Ok({
    schema_version: schema,
    positive_obligations,
    negative_controls,
    external_probes,
    production_sources,
  })
}

///|
priv struct ParsedBundleEntry {
  evidence_level : EvidenceLevel
  ir_only : Bool
  target_symbol : String
  solver_name : String
  axioms_audit : String
  receipt : ImplProofReceipt
}

///|
fn parse_bundle_entry_map(
  arr : Array[JsonVal],
  section : String,
) -> Result[Map[String, ParsedBundleEntry], String] {
  let out : Map[String, ParsedBundleEntry] = Map([])
  for i = 0; i < arr.length(); i = i + 1 {
    let entry = match arr[i] {
      JObj(m) => m
      _ => return Err("\{section}[\{i}] must be an object")
    }
    let lvl_str = match obj_get_str(entry, "evidence_level") {
      Ok(s) => s
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let evidence_level = match parse_evidence_level_str(lvl_str) {
      Ok(l) => l
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let ir_only = match obj_get_bool(entry, "ir_only") {
      Ok(b) => b
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let target_symbol = match obj_get_str(entry, "target_symbol") {
      Ok(s) => s
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let solver_name = match obj_get_str(entry, "solver_name") {
      Ok(s) => s
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let axioms_audit = match obj_get_str(entry, "axioms_audit") {
      Ok(s) => s
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let rec_obj = match obj_get_obj(entry, "receipt") {
      Ok(m) => m
      Err(e) => return Err("\{section}[\{i}]: \{e}")
    }
    let receipt = match parse_receipt_object(rec_obj) {
      Ok(r) => r
      Err(e) => return Err("\{section}[\{i}].receipt: \{e}")
    }
    out.set(receipt.obligation_id, {
      evidence_level,
      ir_only,
      target_symbol,
      solver_name,
      axioms_audit,
      receipt,
    })
  }
  Ok(out)
}

///|
/// Verify a receipt bundle BOTH against independent real disk hashes AND against
/// an independent checked-in `ReleaseManifest` (`SOL-07`, `CAG-34/36`).
/// Rejects missing obligations, extra unmanifested obligations, cross-obligation
/// receipt swaps, forged properties/symbols/solvers/paths, and evidence-level upgrades.
pub fn verify_receipt_bundle_against_manifest(
  json_text : String,
  manifest : ReleaseManifest,
  resolve_disk_sha256 : (String) -> Result[String, String],
) -> Result[BundleVerifySummary, String] {
  let base = match verify_receipt_bundle_with_hashes(json_text, resolve_disk_sha256) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let root = match parse_json_strict(json_text) {
    Ok(JObj(m)) => m
    _ => return Err("receipt bundle root must be a JSON object")
  }
  let pos_arr = match obj_get_arr(root, "positive_proofs") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let neg_arr = match obj_get_arr(root, "negative_controls") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let ext_arr = match obj_get_arr(root, "external_backend_probes") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let pos_map = match parse_bundle_entry_map(pos_arr, "positive_proofs") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let neg_map = match parse_bundle_entry_map(neg_arr, "negative_controls") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let ext_map = match parse_bundle_entry_map(ext_arr, "external_backend_probes") {
    Ok(m) => m
    Err(e) => return Err(e)
  }

  // Exact positive set check against independent manifest
  if pos_arr.length() != manifest.positive_obligations.length() {
    return Err(
      "manifest mismatch: positive_proofs count \{pos_arr.length()} != manifest count \{manifest.positive_obligations.length()}",
    )
  }
  for i = 0; i < manifest.positive_obligations.length(); i = i + 1 {
    let ob = manifest.positive_obligations[i]
    let entry = match pos_map.get(ob.obligation_id) {
      Some(e) => e
      None =>
        return Err(
          "manifest violation: missing required positive obligation `\{ob.obligation_id}`",
        )
    }
    if entry.receipt.target_path != ob.target_path {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): target_path `\{entry.receipt.target_path}` != expected `\{ob.target_path}`",
      )
    }
    if !is_valid_sha256_hex(ob.expected_target_sha256) ||
      is_all_zero_hex(ob.expected_target_sha256) {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): manifest expected_target_sha256 is missing or invalid",
      )
    }
    if entry.receipt.target_sha256 != ob.expected_target_sha256 {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): receipt target_sha256 `\{entry.receipt.target_sha256}` != manifest expected_target_sha256 `\{ob.expected_target_sha256}`",
      )
    }
    let disk_sha = match resolve_disk_sha256(ob.target_path) {
      Ok(h) => h
      Err(e) =>
        return Err(
          "manifest violation (`\{ob.obligation_id}`): disk read failed for `\{ob.target_path}`: \{e}",
        )
    }
    if disk_sha != ob.expected_target_sha256 {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): disk sha256 `\{disk_sha}` != manifest expected_target_sha256 `\{ob.expected_target_sha256}`",
      )
    }
    if entry.target_symbol != ob.target_symbol {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): target_symbol `\{entry.target_symbol}` != expected `\{ob.target_symbol}`",
      )
    }
    if entry.receipt.backend != ob.lane {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): lane `\{entry.receipt.backend.canonical_name()}` != expected `\{ob.lane.canonical_name()}`",
      )
    }
    if entry.solver_name != ob.solver {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): solver_name `\{entry.solver_name}` != expected `\{ob.solver}`",
      )
    }
    if entry.receipt.property_kind != ob.required_property {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): property_kind `\{entry.receipt.property_kind}` != expected `\{ob.required_property}`",
      )
    }
    if ob.max_evidence_level == L2 && entry.evidence_level == L3 {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): evidence_level L3 exceeds manifest max L2",
      )
    }
    if ob.require_ir_only && !entry.ir_only {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): required `ir_only: true` missing",
      )
    }
    if ob.require_zero_custom_axioms &&
      !is_valid_kernel_only_axioms_audit(entry.axioms_audit) {
      return Err(
        "manifest violation (`\{ob.obligation_id}`): requires zero custom/native axioms, got `\{entry.axioms_audit}`",
      )
    }
  }

  // Exact negative-control set check against independent manifest
  if neg_arr.length() != manifest.negative_controls.length() {
    return Err(
      "manifest mismatch: negative_controls count \{neg_arr.length()} != manifest count \{manifest.negative_controls.length()}",
    )
  }
  for i = 0; i < manifest.negative_controls.length(); i = i + 1 {
    let nc = manifest.negative_controls[i]
    let entry = match neg_map.get(nc.obligation_id) {
      Some(e) => e
      None =>
        return Err(
          "manifest violation: missing required negative control `\{nc.obligation_id}`",
        )
    }
    if entry.receipt.target_path != nc.target_path {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): target_path `\{entry.receipt.target_path}` != expected `\{nc.target_path}`",
      )
    }
    if !is_valid_sha256_hex(nc.expected_target_sha256) ||
      is_all_zero_hex(nc.expected_target_sha256) {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): manifest expected_target_sha256 is missing or invalid",
      )
    }
    if entry.receipt.target_sha256 != nc.expected_target_sha256 {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): receipt target_sha256 `\{entry.receipt.target_sha256}` != manifest expected_target_sha256 `\{nc.expected_target_sha256}`",
      )
    }
    let nc_disk_sha = match resolve_disk_sha256(nc.target_path) {
      Ok(h) => h
      Err(e) =>
        return Err(
          "manifest violation (`\{nc.obligation_id}`): disk read failed for `\{nc.target_path}`: \{e}",
        )
    }
    if nc_disk_sha != nc.expected_target_sha256 {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): disk sha256 `\{nc_disk_sha}` != manifest expected_target_sha256 `\{nc.expected_target_sha256}`",
      )
    }
    if entry.target_symbol != nc.target_symbol {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): target_symbol `\{entry.target_symbol}` != expected `\{nc.target_symbol}`",
      )
    }
    if entry.receipt.backend != nc.lane {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): lane `\{entry.receipt.backend.canonical_name()}` != expected `\{nc.lane.canonical_name()}`",
      )
    }
    if entry.solver_name != nc.solver {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): solver_name `\{entry.solver_name}` != expected `\{nc.solver}`",
      )
    }
    if entry.receipt.property_kind != nc.required_property {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): property_kind `\{entry.receipt.property_kind}` != expected `\{nc.required_property}`",
      )
    }
    let expected_norm = match nc.expected_status {
      "refuted" | "counterexample" => "disproved"
      "tool_unavailable" => "tool-error"
      "budget_exceeded" => "timeout"
      other => other
    }
    if entry.receipt.status.canonical_tag() != expected_norm {
      return Err(
        "manifest violation (`\{nc.obligation_id}`): status `\{entry.receipt.status.canonical_tag()}` != expected `\{expected_norm}`",
      )
    }
  }

  // Exact external-probe set check against independent manifest
  if ext_arr.length() != manifest.external_probes.length() {
    return Err(
      "manifest mismatch: external_backend_probes count \{ext_arr.length()} != manifest count \{manifest.external_probes.length()}",
    )
  }
  for i = 0; i < manifest.external_probes.length(); i = i + 1 {
    let ep = manifest.external_probes[i]
    let entry = match ext_map.get(ep.obligation_id) {
      Some(e) => e
      None =>
        return Err(
          "manifest violation: missing required external probe `\{ep.obligation_id}`",
        )
    }
    if entry.receipt.target_path != ep.target_path {
      return Err(
        "manifest violation (`\{ep.obligation_id}`): target_path `\{entry.receipt.target_path}` != expected `\{ep.target_path}`",
      )
    }
    if !is_valid_sha256_hex(ep.expected_target_sha256) ||
      is_all_zero_hex(ep.expected_target_sha256) {
      return Err(
        "manifest violation (`\{ep.obligation_id}`): manifest expected_target_sha256 is missing or invalid",
      )
    }
    if entry.receipt.target_sha256 != ep.expected_target_sha256 {
      return Err(
        "manifest violation (`\{ep.obligation_id}`): receipt target_sha256 `\{entry.receipt.target_sha256}` != manifest expected_target_sha256 `\{ep.expected_target_sha256}`",
      )
    }
    let ep_disk_sha = match resolve_disk_sha256(ep.target_path) {
      Ok(h) => h
      Err(e) =>
        return Err(
          "manifest violation (`\{ep.obligation_id}`): disk read failed for `\{ep.target_path}`: \{e}",
        )
    }
    if ep_disk_sha != ep.expected_target_sha256 {
      return Err(
        "manifest violation (`\{ep.obligation_id}`): disk sha256 `\{ep_disk_sha}` != manifest expected_target_sha256 `\{ep.expected_target_sha256}`",
      )
    }
    if entry.receipt.backend != ep.lane {
      return Err(
        "manifest violation (`\{ep.obligation_id}`): lane `\{entry.receipt.backend.canonical_name()}` != expected `\{ep.lane.canonical_name()}`",
      )
    }
    if ep.max_evidence_level == L2 && entry.evidence_level == L3 {
      return Err(
        "manifest violation (`\{ep.obligation_id}`): evidence_level L3 exceeds manifest max L2",
      )
    }
  }

  // Real production-source SHA-256 pinning check (Finding #14):
  // Every pinned production file must exist on disk, must not be a fixture copy,
  // and its live SHA-256 must match `expected_sha256` byte-for-byte.
  if manifest.production_sources.length() == 0 {
    return Err(
      "manifest violation: `production_sources` must pin at least one real production file",
    )
  }
  for i = 0; i < manifest.production_sources.length(); i = i + 1 {
    let ps = manifest.production_sources[i]
    if !is_safe_repo_relative_path(ps.target_path) ||
      is_fixture_path(ps.target_path) {
      return Err(
        "manifest production_sources violation (`\{ps.source_id}`): invalid or fixture target_path `\{ps.target_path}`",
      )
    }
    if !is_valid_sha256_hex(ps.expected_sha256) ||
      is_all_zero_hex(ps.expected_sha256) {
      return Err(
        "manifest production_sources violation (`\{ps.source_id}`): invalid or all-zero expected_sha256",
      )
    }
    let prod_disk_sha = match resolve_disk_sha256(ps.target_path) {
      Ok(h) => h
      Err(e) =>
        return Err(
          "manifest production_sources violation (`\{ps.source_id}` / `\{ps.target_path}`): disk read failed: \{e}",
        )
    }
    if prod_disk_sha != ps.expected_sha256 {
      return Err(
        "manifest production_sources violation (`\{ps.source_id}` / `\{ps.target_path}`): disk sha256 `\{prod_disk_sha}` != manifest expected_sha256 `\{ps.expected_sha256}`",
      )
    }
  }

  let verified_count = manifest.positive_obligations.length() +
    manifest.negative_controls.length() +
    manifest.external_probes.length()
  Ok({
    ..base,
    manifest_obligations_verified: verified_count,
    production_sources_verified: manifest.production_sources.length(),
  })
}

///|
fn write_int_array_json(sb : StringBuilder, xs : Array[Int]) -> Unit {
  sb.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(xs[i].to_string())
  }
  sb.write_char(']')
}

///|
fn write_string_array_json(sb : StringBuilder, xs : Array[String]) -> Unit {
  sb.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    json_escape_into(sb, xs[i])
  }
  sb.write_char(']')
}

///|
/// Serialize a `ReleaseManifest` deterministically as pretty-printed JSON.
pub fn ReleaseManifest::to_pretty_json(
  self : ReleaseManifest,
  description : String,
) -> String {
  let sb = StringBuilder()
  sb.write_string("{\n")
  sb.write_string("  \"schema_version\": ")
  json_escape_into(sb, self.schema_version)
  sb.write_string(",\n")
  if description.length() > 0 {
    sb.write_string("  \"description\": ")
    json_escape_into(sb, description)
    sb.write_string(",\n")
  }
  sb.write_string("  \"positive_obligations\": [\n")
  for i = 0; i < self.positive_obligations.length(); i = i + 1 {
    let ob = self.positive_obligations[i]
    sb.write_string("    {\n")
    sb.write_string("      \"obligation_id\": ")
    json_escape_into(sb, ob.obligation_id)
    sb.write_string(",\n      \"target_path\": ")
    json_escape_into(sb, ob.target_path)
    sb.write_string(",\n      \"expected_target_sha256\": ")
    json_escape_into(sb, ob.expected_target_sha256)
    sb.write_string(",\n      \"target_symbol\": ")
    json_escape_into(sb, ob.target_symbol)
    sb.write_string(",\n      \"expected_theorem_type\": ")
    json_escape_into(sb, ob.expected_theorem_type)
    sb.write_string(",\n      \"lane\": ")
    json_escape_into(sb, ob.lane.canonical_name())
    sb.write_string(",\n      \"solver\": ")
    json_escape_into(sb, ob.solver)
    sb.write_string(",\n      \"secret_param_indices\": ")
    write_int_array_json(sb, ob.secret_param_indices)
    sb.write_string(",\n      \"required_property\": ")
    json_escape_into(sb, ob.required_property)
    sb.write_string(",\n      \"max_evidence_level\": ")
    json_escape_into(sb, ob.max_evidence_level.canonical_name())
    sb.write_string(",\n      \"require_zero_custom_axioms\": ")
    sb.write_string(if ob.require_zero_custom_axioms { "true" } else { "false" })
    sb.write_string(",\n      \"require_ir_only\": ")
    sb.write_string(if ob.require_ir_only { "true" } else { "false" })
    sb.write_string("\n    }")
    if i + 1 < self.positive_obligations.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"negative_controls\": [\n")
  for i = 0; i < self.negative_controls.length(); i = i + 1 {
    let nc = self.negative_controls[i]
    sb.write_string("    {\n")
    sb.write_string("      \"obligation_id\": ")
    json_escape_into(sb, nc.obligation_id)
    sb.write_string(",\n      \"target_path\": ")
    json_escape_into(sb, nc.target_path)
    sb.write_string(",\n      \"expected_target_sha256\": ")
    json_escape_into(sb, nc.expected_target_sha256)
    sb.write_string(",\n      \"target_symbol\": ")
    json_escape_into(sb, nc.target_symbol)
    sb.write_string(",\n      \"lane\": ")
    json_escape_into(sb, nc.lane.canonical_name())
    sb.write_string(",\n      \"solver\": ")
    json_escape_into(sb, nc.solver)
    sb.write_string(",\n      \"secret_param_indices\": ")
    write_int_array_json(sb, nc.secret_param_indices)
    sb.write_string(",\n      \"required_property\": ")
    json_escape_into(sb, nc.required_property)
    sb.write_string(",\n      \"expected_status\": ")
    json_escape_into(sb, nc.expected_status)
    sb.write_string("\n    }")
    if i + 1 < self.negative_controls.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"external_probes\": [\n")
  for i = 0; i < self.external_probes.length(); i = i + 1 {
    let ep = self.external_probes[i]
    sb.write_string("    {\n")
    sb.write_string("      \"obligation_id\": ")
    json_escape_into(sb, ep.obligation_id)
    sb.write_string(",\n      \"target_path\": ")
    json_escape_into(sb, ep.target_path)
    sb.write_string(",\n      \"expected_target_sha256\": ")
    json_escape_into(sb, ep.expected_target_sha256)
    sb.write_string(",\n      \"lane\": ")
    json_escape_into(sb, ep.lane.canonical_name())
    sb.write_string(",\n      \"max_evidence_level\": ")
    json_escape_into(sb, ep.max_evidence_level.canonical_name())
    sb.write_string("\n    }")
    if i + 1 < self.external_probes.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ],\n  \"production_sources\": [\n")
  for i = 0; i < self.production_sources.length(); i = i + 1 {
    let ps = self.production_sources[i]
    sb.write_string("    {\n")
    sb.write_string("      \"source_id\": ")
    json_escape_into(sb, ps.source_id)
    sb.write_string(",\n      \"target_path\": ")
    json_escape_into(sb, ps.target_path)
    sb.write_string(",\n      \"expected_sha256\": ")
    json_escape_into(sb, ps.expected_sha256)
    sb.write_string(",\n      \"covered_by_obligations\": ")
    write_string_array_json(sb, ps.covered_by_obligations)
    sb.write_string(",\n      \"description\": ")
    json_escape_into(sb, ps.description)
    sb.write_string("\n    }")
    if i + 1 < self.production_sources.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ]\n}\n")
  sb.to_string()
}

///|
/// Recompute ONLY `production_sources[*].expected_sha256` from live hashes while
/// preserving every fixture obligation, negative control, and external probe pin verbatim.
pub fn refresh_manifest_production_pins_json(
  manifest_json : String,
  resolve_disk_sha256 : (String) -> Result[String, String],
) -> Result[(String, Array[ManifestProductionSource]), String] {
  let manifest = match parse_release_manifest_json(manifest_json) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let desc = match parse_json_strict(manifest_json) {
    Ok(JObj(root)) =>
      match root.get("description") {
        Some(JStr(s)) => s
        _ => ""
      }
    _ => ""
  }
  let updated : Array[ManifestProductionSource] = []
  for i = 0; i < manifest.production_sources.length(); i = i + 1 {
    let ps = manifest.production_sources[i]
    let live_sha = match resolve_disk_sha256(ps.target_path) {
      Ok(h) => h
      Err(e) =>
        return Err(
          "refresh production pins failed for `\{ps.source_id}` (`\{ps.target_path}`): \{e}",
        )
    }
    if !is_valid_sha256_hex(live_sha) || is_all_zero_hex(live_sha) {
      return Err(
        "refresh production pins got invalid sha256 `\{live_sha}` for `\{ps.target_path}`",
      )
    }
    updated.push({ ..ps, expected_sha256: live_sha })
  }
  let new_manifest : ReleaseManifest = { ..manifest, production_sources: updated }
  Ok((new_manifest.to_pretty_json(desc), updated))
}

///|
/// Verify that a receipt bundle's `manifest_sha256` (when present and non-empty)
/// matches the live SHA-256 digest of the manifest file being verified against.
pub fn verify_receipt_manifest_sha256(
  receipt_json : String,
  expected_manifest_sha256 : String,
) -> Result[Unit, String] {
  let root = match parse_json_strict(receipt_json) {
    Ok(JObj(m)) => m
    _ => return Err("failed to parse receipt JSON for manifest_sha256 check")
  }
  match root.get("manifest_sha256") {
    Some(JStr(ms)) =>
      if ms.length() == 0 {
        Ok(())
      } else if !is_valid_sha256_hex(ms) || is_all_zero_hex(ms) {
        Err("receipt manifest_sha256 is malformed or all-zero")
      } else if ms != expected_manifest_sha256 {
        Err(
          "receipt manifest_sha256 mismatch: receipt=`\{ms}` != manifest=`\{expected_manifest_sha256}`",
        )
      } else {
        Ok(())
      }
    Some(_) => Err("receipt manifest_sha256 must be a string")
    None => Ok(())
  }
}

///|
/// Extract the first `X.Y.Z` semantic version token from a tool version banner
/// (e.g. `Lean (version 4.35.0, ...)` -> `"4.35.0"`).
pub fn extract_semver_token(banner : String) -> String {
  let len = banner.length()
  let mut i = 0
  while i < len {
    let cu = banner.code_unit_at(i).to_int()
    if cu >= 48 && cu <= 57 {
      let start = i
      while i < len {
        let c = banner.code_unit_at(i).to_int()
        if c >= 48 && c <= 57 {
          i = i + 1
        } else {
          break
        }
      }
      if i < len && banner.code_unit_at(i).to_int() == 46 {
        i = i + 1
        let d2 = i
        while i < len {
          let c = banner.code_unit_at(i).to_int()
          if c >= 48 && c <= 57 {
            i = i + 1
          } else {
            break
          }
        }
        if i > d2 && i < len && banner.code_unit_at(i).to_int() == 46 {
          i = i + 1
          let d3 = i
          while i < len {
            let c = banner.code_unit_at(i).to_int()
            if c >= 48 && c <= 57 {
              i = i + 1
            } else {
              break
            }
          }
          if i > d3 {
            let sb = StringBuilder()
            for k = start; k < i; k = k + 1 {
              sb.write_char(Int::unsafe_to_char(banner.code_unit_at(k).to_int()))
            }
            return sb.to_string()
          }
        }
      }
    } else {
      i = i + 1
    }
  }
  ""
}
