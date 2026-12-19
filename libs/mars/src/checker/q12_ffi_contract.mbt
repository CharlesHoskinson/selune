///|
/// Silverfire v1.0.0 T10 FFI Foreign Contract & Same-Tree EasyCrypt Discharge Engine
/// (`Q12-01`, `Q12-02`, `Q12-03`).
///
/// Domain-neutral core module inside `hoskinson/agentic_mars/src/checker`:
/// - `Q12-01`: Models `FFIBoundary` / `ForeignContract` metadata on MoonBit FFI
///   declarations (contract name, MoonBit decl, linked Jasmin symbol, ABI calling
///   convention, representation layout, pointer aliasing discipline, memory
///   read/write footprint, result/postcondition contract, canonical digest, and
///   provisional `GIVEN` status until stage-5 discharge). Parses MoonBit `extern`
///   declarations and rejects any declaration lacking a named foreign contract.
/// - `Q12-02`: Verifies real decoded `silverfire-evidence/2` EasyCrypt discharge
///   Receipts against an independent `ForeignDischargeGateContext` (exact same
///   repository tree OID, clean working tree `dirty_count == 0`, exact
///   `Backend::EasyCrypt`, exact `proved` verdict, matching `ToolchainDigest`,
///   x86-64 `jasminc 2026.09.1` binary sha256 pin, and matching contract digest),
///   transitioning `FFIBoundary` from `provisional-given` (`L0`) to
///   `discharged-l2` (`L2` release obligation).
/// - `Q12-03`: Rejects discharge fail-closed whenever ANY of ABI, representation,
///   pointer-alias, memory-footprint, or result contract fields mismatches the
///   declared `FFIBoundary` contract, retaining provisional `GIVEN` status.
///
/// Every admission, compatibility, status transition, and level-cap decision is
/// governed directly by the dual-prelude `moon prove` kernel
/// (`hoskinson/agentic_mars/src/checker/proofs`, WD-SF-007/008).

///|
pub const FFI_CONTRACTS_MANIFEST_SCHEMA_V1 : String = "silverfire-ffi-contracts/1"

///|
pub const EASYCRYPT_DISCHARGE_RECEIPT_KIND : String = "evidence"

///|
pub const JASMIN_LANE_TARGET_ARCH_X86_64 : String = "x86-64"

///|
pub const JASMIN_LANE_PINNED_VERSION : String = "2026.09.1"

///|
/// Lifecycle status of an `FFIBoundary` foreign contract (`Q12-01`, `Q12-02`, `Q12-03`).
#derive(Eq, @debug.Debug)
pub(all) enum ForeignContractStatus {
  ProvisionalGiven
  DischargedL2
}

///|
pub fn ForeignContractStatus::to_code(self : ForeignContractStatus) -> Int {
  match self {
    ProvisionalGiven => 0
    DischargedL2 => 1
  }
}

///|
pub fn ForeignContractStatus::from_code(c : Int) -> ForeignContractStatus {
  match c {
    1 => DischargedL2
    _ => ProvisionalGiven
  }
}

///|
pub fn ForeignContractStatus::to_wire_string(
  self : ForeignContractStatus,
) -> String {
  match self {
    ProvisionalGiven => "provisional-given"
    DischargedL2 => "discharged-l2"
  }
}

///|
pub fn parse_foreign_contract_status(raw : String) -> ForeignContractStatus? {
  match raw.trim().to_owned() {
    "provisional-given" => Some(ProvisionalGiven)
    "discharged-l2" => Some(DischargedL2)
    _ => None
  }
}

///|
/// The five semantic contract dimensions checked by `Q12-03` on every
/// `FFIBoundary` foreign contract and stage-5 EasyCrypt `Receipt`.
#derive(Eq, @debug.Debug)
pub(all) struct ForeignContractSpec {
  abi_calling_convention : String
  representation_layout : String
  alias_discipline : String
  memory_footprint : String
  result_contract : String
}

///|
pub fn ForeignContractSpec::all_nonempty(self : ForeignContractSpec) -> Bool {
  !dp_is_blank(self.abi_calling_convention) &&
  !dp_is_blank(self.representation_layout) &&
  !dp_is_blank(self.alias_discipline) &&
  !dp_is_blank(self.memory_footprint) &&
  !dp_is_blank(self.result_contract)
}

///|
/// Named foreign contract metadata attached to a MoonBit FFI boundary (`Q12-01`).
/// Stays in `ProvisionalGiven` status until discharged by a same-tree clean
/// EasyCrypt `proved` Receipt in stage 5 (`Q12-02`, `Q12-03`).
#derive(Eq, @debug.Debug)
pub(all) struct FFIBoundary {
  contract_name : String
  moonbit_module : String
  moonbit_decl : String
  symbol_name : String
  jasmin_source : String
  target_arch : String
  contract : ForeignContractSpec
  contract_digest : String
  status : ForeignContractStatus
  is_release_obligation : Bool
}

///|
/// Compute canonical length-prefixed SHA-256 over the immutable semantic
/// identity and 5-field contract specification of an `FFIBoundary`.
pub fn compute_foreign_contract_digest(
  contract_name : String,
  symbol_name : String,
  target_arch : String,
  spec : ForeignContractSpec,
) -> String {
  let sb = StringBuilder(capacity=512)
  t08_len_prefix(sb, "silverfire-foreign-contract-v1")
  t08_len_prefix(sb, contract_name)
  t08_len_prefix(sb, symbol_name)
  t08_len_prefix(sb, target_arch)
  t08_len_prefix(sb, spec.abi_calling_convention)
  t08_len_prefix(sb, spec.representation_layout)
  t08_len_prefix(sb, spec.alias_discipline)
  t08_len_prefix(sb, spec.memory_footprint)
  t08_len_prefix(sb, spec.result_contract)
  t08_sha256_utf8_hex(sb.to_string())
}

///|
/// Construct a provisional `FFIBoundary` (`Q12-01`) with its canonical
/// `contract_digest` populated. Always starts as `ProvisionalGiven`.
pub fn make_ffi_boundary(
  contract_name : String,
  moonbit_module : String,
  moonbit_decl : String,
  symbol_name : String,
  jasmin_source : String,
  target_arch : String,
  contract : ForeignContractSpec,
) -> FFIBoundary {
  let digest = compute_foreign_contract_digest(
    contract_name, symbol_name, target_arch, contract,
  )
  {
    contract_name,
    moonbit_module,
    moonbit_decl,
    symbol_name,
    jasmin_source,
    target_arch,
    contract,
    contract_digest: digest,
    status: ProvisionalGiven,
    is_release_obligation: false,
  }
}

///|
/// Manifest of declared `FFIBoundary` foreign contracts for a module/lane (`Q12-01`).
#derive(Eq, @debug.Debug)
pub(all) struct FFIBoundaryManifest {
  schema : String
  manifest_name : String
  target_arch : String
  required_jasminc_version : String
  boundaries : Array[FFIBoundary]
}

///|
pub fn FFIBoundaryManifest::find_contract(
  self : FFIBoundaryManifest,
  contract_name : String,
) -> FFIBoundary? {
  for b in self.boundaries {
    if b.contract_name == contract_name {
      return Some(b)
    }
  }
  None
}

///|
fn q12_req_json_str(
  m : Map[String, Json],
  ctx : String,
  key : String,
) -> Result[String, String] {
  match m.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err(ctx + ": field '" + key + "' must be a string")
    None => Err(ctx + ": missing required field '" + key + "'")
  }
}

///|
fn q12_encode_contract_spec_json(
  sb : StringBuilder,
  spec : ForeignContractSpec,
) -> Unit {
  sb.write_string("{\"abi_calling_convention\":")
  sb.write_string(t08_json_escape(spec.abi_calling_convention))
  sb.write_string(",\"representation_layout\":")
  sb.write_string(t08_json_escape(spec.representation_layout))
  sb.write_string(",\"alias_discipline\":")
  sb.write_string(t08_json_escape(spec.alias_discipline))
  sb.write_string(",\"memory_footprint\":")
  sb.write_string(t08_json_escape(spec.memory_footprint))
  sb.write_string(",\"result_contract\":")
  sb.write_string(t08_json_escape(spec.result_contract))
  sb.write_char('}')
}

///|
fn q12_decode_contract_spec_json(
  j : Json,
  ctx : String,
) -> Result[ForeignContractSpec, String] {
  guard j is Object(m) else {
    return Err(ctx + ": contract specification must be a JSON object")
  }
  let abi_calling_convention = match
    q12_req_json_str(m, ctx, "abi_calling_convention") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let representation_layout = match
    q12_req_json_str(m, ctx, "representation_layout") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let alias_discipline = match q12_req_json_str(m, ctx, "alias_discipline") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let memory_footprint = match q12_req_json_str(m, ctx, "memory_footprint") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let result_contract = match q12_req_json_str(m, ctx, "result_contract") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    abi_calling_convention,
    representation_layout,
    alias_discipline,
    memory_footprint,
    result_contract,
  })
}

///|
/// Serialize an `FFIBoundaryManifest` to canonical JSON (`silverfire-ffi-contracts/1`).
pub fn encode_ffi_boundary_manifest_json(m : FFIBoundaryManifest) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string("{\"schema\":")
  sb.write_string(t08_json_escape(m.schema))
  sb.write_string(",\"manifest_name\":")
  sb.write_string(t08_json_escape(m.manifest_name))
  sb.write_string(",\"target_arch\":")
  sb.write_string(t08_json_escape(m.target_arch))
  sb.write_string(",\"required_jasminc_version\":")
  sb.write_string(t08_json_escape(m.required_jasminc_version))
  sb.write_string(",\"boundaries\":[")
  for i = 0; i < m.boundaries.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let b = m.boundaries[i]
    sb.write_string("{\"contract_name\":")
    sb.write_string(t08_json_escape(b.contract_name))
    sb.write_string(",\"moonbit_module\":")
    sb.write_string(t08_json_escape(b.moonbit_module))
    sb.write_string(",\"moonbit_decl\":")
    sb.write_string(t08_json_escape(b.moonbit_decl))
    sb.write_string(",\"symbol_name\":")
    sb.write_string(t08_json_escape(b.symbol_name))
    sb.write_string(",\"jasmin_source\":")
    sb.write_string(t08_json_escape(b.jasmin_source))
    sb.write_string(",\"target_arch\":")
    sb.write_string(t08_json_escape(b.target_arch))
    sb.write_string(",\"contract\":")
    q12_encode_contract_spec_json(sb, b.contract)
    sb.write_string(",\"contract_digest\":")
    sb.write_string(t08_json_escape(b.contract_digest))
    sb.write_string(",\"status\":")
    sb.write_string(t08_json_escape(b.status.to_wire_string()))
    sb.write_string(",\"is_release_obligation\":")
    sb.write_string(if b.is_release_obligation { "true" } else { "false" })
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Decode and validate a static `FFIBoundaryManifest` from JSON bytes (`Q12-01`).
/// Enforces:
/// - strict schema `silverfire-ffi-contracts/1` and unique JSON keys,
/// - non-empty boundary inventory with unique `contract_name` keys,
/// - all five contract fields non-empty on every boundary,
/// - exact canonical `contract_digest` match on every boundary,
/// - static declarations strictly remain `provisional-given` (cannot forge
///   `discharged-l2` in a static manifest without an EasyCrypt `Receipt`),
/// - governed directly by `@proofs.ffi_boundary_decl_admissible`.
pub fn decode_ffi_boundary_manifest_json(
  raw : String,
) -> Result[FFIBoundaryManifest, String] {
  let ctx = "Q12-01"
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err("Q12-01: invalid JSON in FFI boundary manifest")
  }
  guard parsed is Object(m) else {
    return Err("Q12-01: FFI boundary manifest root must be a JSON object")
  }
  let schema = match q12_req_json_str(m, ctx, "schema") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if schema != FFI_CONTRACTS_MANIFEST_SCHEMA_V1 {
    return Err(
      "Q12-01: FFI boundary manifest schema must be '" +
      FFI_CONTRACTS_MANIFEST_SCHEMA_V1 +
      "' (got '" +
      schema +
      "')",
    )
  }
  let manifest_name = match q12_req_json_str(m, ctx, "manifest_name") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if dp_is_blank(manifest_name) {
    return Err("Q12-01: FFI boundary manifest_name must be non-empty")
  }
  let target_arch = match q12_req_json_str(m, ctx, "target_arch") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if dp_is_blank(target_arch) {
    return Err("Q12-01: FFI boundary manifest target_arch must be non-empty")
  }
  let required_jasminc_version = match
    q12_req_json_str(m, ctx, "required_jasminc_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if dp_is_blank(required_jasminc_version) {
    return Err(
      "Q12-01: FFI boundary manifest required_jasminc_version must be non-empty",
    )
  }
  let boundaries : Array[FFIBoundary] = []
  let seen_names : Map[String, Bool] = Map([])
  match m.get("boundaries") {
    Some(Array(arr)) => {
      if arr.is_empty() {
        return Err(
          "Q12-01: FFI boundary manifest must declare at least one boundary",
        )
      }
      for item in arr {
        guard item is Object(bm) else {
          return Err("Q12-01: each boundary entry must be a JSON object")
        }
        let contract_name = match q12_req_json_str(bm, ctx, "contract_name") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if seen_names.contains(contract_name) {
          return Err(
            "Q12-01: duplicate foreign contract name '" + contract_name + "'",
          )
        }
        let moonbit_module = match q12_req_json_str(bm, ctx, "moonbit_module") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let moonbit_decl = match q12_req_json_str(bm, ctx, "moonbit_decl") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let symbol_name = match q12_req_json_str(bm, ctx, "symbol_name") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let jasmin_source = match q12_req_json_str(bm, ctx, "jasmin_source") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let b_arch = match q12_req_json_str(bm, ctx, "target_arch") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let contract = match bm.get("contract") {
          Some(cj) =>
            match q12_decode_contract_spec_json(cj, ctx) {
              Ok(sp) => sp
              Err(e) => return Err(e)
            }
          None =>
            return Err(
              "Q12-01: boundary '" +
              contract_name +
              "' missing required 'contract' object",
            )
        }
        let contract_digest = match
          q12_req_json_str(bm, ctx, "contract_digest") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let status_raw = match q12_req_json_str(bm, ctx, "status") {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let status = match parse_foreign_contract_status(status_raw) {
          Some(st) => st
          None =>
            return Err(
              "Q12-01: invalid foreign contract status '" +
              status_raw +
              "' for '" +
              contract_name +
              "'",
            )
        }
        if status != ProvisionalGiven {
          return Err(
            "Q12-02: static FFI boundary '" +
            contract_name +
            "' cannot declare status '" +
            status_raw +
            "' without a verified same-tree EasyCrypt Receipt (must start provisional-given)",
          )
        }
        let is_release_obligation = match bm.get("is_release_obligation") {
          Some(True) => true
          Some(False) => false
          None => false
          Some(_) =>
            return Err(
              "Q12-01: boundary '" +
              contract_name +
              "' field 'is_release_obligation' must be a boolean",
            )
        }
        if is_release_obligation {
          return Err(
            "Q12-02: provisional static FFI boundary '" +
            contract_name +
            "' cannot set is_release_obligation=true before EasyCrypt discharge",
          )
        }
        let expected_digest = compute_foreign_contract_digest(
          contract_name, symbol_name, b_arch, contract,
        )
        let has_name = !dp_is_blank(contract_name) &&
          !dp_is_blank(moonbit_module) &&
          !dp_is_blank(moonbit_decl) &&
          !dp_is_blank(jasmin_source) &&
          !dp_is_blank(b_arch)
        let sym_ok = !dp_is_blank(symbol_name)
        let fields_nonempty = contract.all_nonempty()
        let digest_ok = dp_is_lower_hex_64(contract_digest) &&
          contract_digest == expected_digest
        let admissible = @proofs.ffi_boundary_decl_admissible(
          has_name, true, sym_ok, fields_nonempty, digest_ok,
        )
        if !admissible {
          if !has_name {
            return Err(
              "Q12-01: boundary declaration has empty contract/module/decl/source/arch metadata",
            )
          }
          if !sym_ok {
            return Err(
              "Q12-01: boundary '" +
              contract_name +
              "' has empty symbol_name",
            )
          }
          if !fields_nonempty {
            return Err(
              "Q12-01: boundary '" +
              contract_name +
              "' has one or more empty ABI/representation/alias/memory/result contract fields",
            )
          }
          return Err(
            "Q12-01: boundary '" +
            contract_name +
            "' contract_digest mismatch (claimed='" +
            contract_digest +
            "', computed='" +
            expected_digest +
            "')",
          )
        }
        seen_names[contract_name] = true
        boundaries.push({
          contract_name,
          moonbit_module,
          moonbit_decl,
          symbol_name,
          jasmin_source,
          target_arch: b_arch,
          contract,
          contract_digest,
          status,
          is_release_obligation,
        })
      }
    }
    _ =>
      return Err(
        "Q12-01: FFI boundary manifest missing required 'boundaries' array",
      )
  }
  Ok({
    schema,
    manifest_name,
    target_arch,
    required_jasminc_version,
    boundaries,
  })
}

///|
/// Extracted parameter `(name, type_expr)` from a MoonBit `extern` declaration or
/// linked `.jazz`/C artifact (`Q12-01`..`Q12-03`, `W2-05`).
#derive(Eq, @debug.Debug)
pub(all) struct FfiParamSig {
  name : String
  type_expr : String
}

///|
/// A parsed MoonBit `extern "c"` / `extern "C"` FFI declaration (`Q12-01`, `W2-05`)
/// including extracted calling ABI, ordered parameter types, return type,
/// `#borrow(...)` ownership annotations, and optional memory/alias annotations.
#derive(Eq, @debug.Debug)
pub(all) struct MoonBitFfiDecl {
  source_path : String
  source_sha256 : String
  line_no : Int
  moonbit_decl : String
  symbol_name : String
  foreign_contract_name : String?
  calling_abi : String
  params : Array[FfiParamSig]
  return_type : String
  borrowed_params : Array[String]
  memory_annotation : String
  alias_annotation : String
  raw_signature : String
}

///|
/// Extracted exported symbol signature and memory-write footprint from a linked
/// Jasmin (`.jazz`) or C (`.c`/`.h`) artifact (`Q12-01`..`Q12-03`, `W2-05`).
#derive(Eq, @debug.Debug)
pub(all) struct LinkedArtifactSymbol {
  artifact_path : String
  artifact_kind : String
  artifact_sha256 : String
  symbol_name : String
  params : Array[FfiParamSig]
  return_type : String
  written_params : Array[String]
  raw_signature : String
}

///|
/// Paired inspected source evidence linking a MoonBit `extern` declaration to
/// the actual linked `.jazz`/C artifact on the same source tree (`W2-05`).
#derive(Eq, @debug.Debug)
pub(all) struct LinkedSymbolEvidence {
  moonbit_decl : MoonBitFfiDecl
  artifact : LinkedArtifactSymbol
}

///|
fn q12_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  for part in s.split("\n") {
    let raw = part.to_owned()
    if raw.has_suffix("\r") {
      out.push(raw[:raw.length() - 1].to_owned())
    } else {
      out.push(raw)
    }
  }
  out
}

///|
fn q12_find_substr(haystack : String, needle : String) -> Int {
  let hn = haystack.length()
  let nn = needle.length()
  if nn == 0 || nn > hn {
    return -1
  }
  for i = 0; i <= hn - nn; i = i + 1 {
    let mut ok = true
    for j = 0; j < nn; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
fn q12_is_ident_char(cu : Int) -> Bool {
  (cu >= 0x30 && cu <= 0x39) ||
  (cu >= 0x41 && cu <= 0x5A) ||
  (cu >= 0x61 && cu <= 0x7A) ||
  cu == 0x5F
}

///|
fn q12_is_contract_token_char(cu : Int) -> Bool {
  q12_is_ident_char(cu) || cu == 0x2E || cu == 0x2D || cu == 0x3A || cu == 0x2F
}

///|
fn q12_extract_contract_annotation_from_line(line : String) -> String? {
  let t = line.trim().to_owned()
  if t == "" {
    return None
  }
  // Support `#foreign_contract("name")` attribute form
  let attr_idx = q12_find_substr(t, "#foreign_contract(")
  if attr_idx >= 0 {
    let rest = t[attr_idx + 18:].to_owned()
    let q1 = q12_find_substr(rest, "\"")
    if q1 >= 0 {
      let after = rest[q1 + 1:].to_owned()
      let q2 = q12_find_substr(after, "\"")
      if q2 > 0 {
        let name = after[:q2].to_owned().trim().to_owned()
        if !dp_is_blank(name) {
          return Some(name)
        }
      }
    }
    return None
  }
  // Support doc/line comments: `/// @foreign-contract <name>` or `// foreign-contract: <name>`
  if !t.has_prefix("//") {
    return None
  }
  let mut idx = q12_find_substr(t, "@foreign-contract")
  let mut skip = 17
  if idx < 0 {
    idx = q12_find_substr(t, "foreign-contract:")
    skip = 17
  }
  if idx < 0 {
    return None
  }
  let mut rest = t[idx + skip:].to_owned().trim().to_owned()
  if rest.has_prefix(":") || rest.has_prefix("=") {
    rest = rest[1:].to_owned().trim().to_owned()
  }
  if rest.has_prefix("\"") {
    let inner = rest[1:].to_owned()
    let q2 = q12_find_substr(inner, "\"")
    if q2 > 0 {
      let name = inner[:q2].to_owned().trim().to_owned()
      if !dp_is_blank(name) {
        return Some(name)
      }
    }
    return None
  }
  let mut end = 0
  while end < rest.length() &&
        q12_is_contract_token_char(rest.code_unit_at(end).to_int()) {
    end = end + 1
  }
  if end == 0 {
    None
  } else {
    Some(rest[:end].to_owned())
  }
}

///|
fn q12_extract_extern_fn_and_abi(line : String) -> (String, String)? {
  let idx_ext = q12_find_substr(line, "extern \"")
  if idx_ext < 0 {
    return None
  }
  let after_ext = line[idx_ext + 8:].to_owned()
  let q2 = q12_find_substr(after_ext, "\"")
  if q2 <= 0 {
    return None
  }
  let abi = after_ext[:q2].to_owned().trim().to_owned()
  let after_q2 = after_ext[q2 + 1:].to_owned().trim().to_owned()
  if !after_q2.has_prefix("fn ") {
    return None
  }
  let rest = after_q2[3:].to_owned().trim().to_owned()
  let mut end = 0
  while end < rest.length() && q12_is_ident_char(rest.code_unit_at(end).to_int()) {
    end = end + 1
  }
  if end == 0 {
    None
  } else {
    Some((abi, rest[:end].to_owned()))
  }
}

///|
fn q12_extract_borrow_params(line : String) -> Array[String] {
  let out : Array[String] = []
  let idx = q12_find_substr(line, "#borrow(")
  if idx < 0 {
    return out
  }
  let rest = line[idx + 8:].to_owned()
  let close = q12_find_substr(rest, ")")
  if close < 0 {
    return out
  }
  let inner = rest[:close].to_owned()
  for part in inner.split(",") {
    let p = part.to_owned().trim().to_owned()
    if !dp_is_blank(p) {
      out.push(p)
    }
  }
  out
}

///|
fn q12_extract_comment_tag_value(line : String, tag1 : String, tag2 : String) -> String {
  let t = line.trim().to_owned()
  if !t.has_prefix("//") {
    return ""
  }
  let mut idx = q12_find_substr(t, tag1)
  let mut skip = tag1.length()
  if idx < 0 {
    idx = q12_find_substr(t, tag2)
    skip = tag2.length()
  }
  if idx < 0 {
    return ""
  }
  let mut rest = t[idx + skip:].to_owned().trim().to_owned()
  if rest.has_prefix(":") || rest.has_prefix("=") {
    rest = rest[1:].to_owned().trim().to_owned()
  }
  if rest.has_prefix("\"") && rest.has_suffix("\"") && rest.length() >= 2 {
    rest = rest[1:rest.length() - 1].to_owned().trim().to_owned()
  }
  rest
}

///|
fn q12_strip_spaces(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for ch in s {
    if ch != ' ' && ch != '\t' && ch != '\r' && ch != '\n' {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn q12_split_top_level_commas(raw : String) -> Array[String] {
  let out : Array[String] = []
  let mut depth_paren = 0
  let mut depth_brack = 0
  let mut start = 0
  for i = 0; i < raw.length(); i = i + 1 {
    let cu = raw.code_unit_at(i).to_int()
    if cu == 0x28 {
      depth_paren = depth_paren + 1
    } else if cu == 0x29 {
      if depth_paren > 0 {
        depth_paren = depth_paren - 1
      }
    } else if cu == 0x5B {
      depth_brack = depth_brack + 1
    } else if cu == 0x5D {
      if depth_brack > 0 {
        depth_brack = depth_brack - 1
      }
    } else if cu == 0x2C && depth_paren == 0 && depth_brack == 0 {
      let piece = raw[start:i].to_owned().trim().to_owned()
      if piece != "" {
        out.push(piece)
      }
      start = i + 1
    }
  }
  let tail = raw[start:].to_owned().trim().to_owned()
  if tail != "" {
    out.push(tail)
  }
  out
}

///|
fn q12_parse_mbt_params_and_return(sig : String) -> (Array[FfiParamSig], String) {
  let params : Array[FfiParamSig] = []
  let open = q12_find_substr(sig, "(")
  if open < 0 {
    return (params, "")
  }
  let mut depth = 0
  let mut close = -1
  for i = open; i < sig.length(); i = i + 1 {
    let cu = sig.code_unit_at(i).to_int()
    if cu == 0x28 {
      depth = depth + 1
    } else if cu == 0x29 {
      depth = depth - 1
      if depth == 0 {
        close = i
        break
      }
    }
  }
  if close < 0 {
    return (params, "")
  }
  let inside = sig[open + 1:close].to_owned().trim().to_owned()
  if inside != "" {
    for raw_p in q12_split_top_level_commas(inside) {
      let colon = q12_find_substr(raw_p, ":")
      if colon >= 0 {
        let mut pname = raw_p[:colon].to_owned().trim().to_owned()
        if pname.has_suffix("~") {
          pname = pname[:pname.length() - 1].to_owned().trim().to_owned()
        }
        let ptype = q12_strip_spaces(raw_p[colon + 1:].to_owned())
        params.push({ name: pname, type_expr: ptype })
      } else {
        params.push({ name: "", type_expr: q12_strip_spaces(raw_p) })
      }
    }
  }
  let after_close = sig[close + 1:].to_owned()
  let arrow = q12_find_substr(after_close, "->")
  let ret = if arrow >= 0 {
    let after_arrow = after_close[arrow + 2:].to_owned()
    let eq = q12_find_substr(after_arrow, "=")
    let raw_ret = if eq >= 0 {
      after_arrow[:eq].to_owned()
    } else {
      after_arrow
    }
    q12_strip_spaces(raw_ret)
  } else {
    ""
  }
  (params, ret)
}

///|
fn q12_extract_symbol_after_eq(snippet : String) -> String {
  let eq_idx = q12_find_substr(snippet, "=")
  if eq_idx < 0 {
    return ""
  }
  let after_eq = snippet[eq_idx + 1:].to_owned()
  let q1 = q12_find_substr(after_eq, "\"")
  if q1 < 0 {
    return ""
  }
  let after_q1 = after_eq[q1 + 1:].to_owned()
  let q2 = q12_find_substr(after_q1, "\"")
  if q2 <= 0 {
    return ""
  }
  after_q1[:q2].to_owned().trim().to_owned()
}

///|
/// Parse all MoonBit `extern "<abi>" fn` declarations from a MoonBit source
/// file, extracting preceding named foreign contract annotations, `#borrow(...)`
/// parameter ownership lists, optional `@memory-footprint` / `@alias-discipline`
/// comments, ordered parameter types, return type, and linked C/Jasmin symbol
/// (`Q12-01`, `W2-05`).
pub fn parse_moonbit_ffi_declarations(
  source_path : String,
  source_text : String,
) -> Array[MoonBitFfiDecl] {
  let source_sha256 = t08_sha256_utf8_hex(source_text)
  let lines = q12_split_lines(source_text)
  let out : Array[MoonBitFfiDecl] = []
  let mut i = 0
  while i < lines.length() {
    let t = lines[i].trim().to_owned()
    // Ignore commented-out extern lines
    if t.has_prefix("//") {
      i = i + 1
      continue
    }
    match q12_extract_extern_fn_and_abi(t) {
      None => i = i + 1
      Some((calling_abi, decl_name)) => {
        // Walk backwards across immediately contiguous attributes & comments
        let mut fc_name : String? = None
        let borrowed_params : Array[String] = []
        let mut memory_annotation = ""
        let mut alias_annotation = ""
        let mut j = i - 1
        while j >= 0 {
          let prev = lines[j].trim().to_owned()
          if prev == "" {
            break
          }
          if prev == "///|" {
            j = j - 1
            continue
          }
          if prev.has_prefix("//") || prev.has_prefix("#") {
            if fc_name is None {
              match q12_extract_contract_annotation_from_line(prev) {
                Some(name) => fc_name = Some(name)
                None => ()
              }
            }
            for bp in q12_extract_borrow_params(prev) {
              if !borrowed_params.contains(bp) {
                borrowed_params.push(bp)
              }
            }
            if memory_annotation == "" {
              let ma = q12_extract_comment_tag_value(
                prev, "@memory-footprint", "memory-footprint:",
              )
              if ma != "" {
                memory_annotation = ma
              }
            }
            if alias_annotation == "" {
              let aa = q12_extract_comment_tag_value(
                prev, "@alias-discipline", "alias-discipline:",
              )
              if aa != "" {
                alias_annotation = aa
              }
            }
            j = j - 1
          } else {
            break
          }
        }
        // Collect full multi-line declaration up to `= "<symbol>"`
        let sig_sb = StringBuilder(capacity=256)
        sig_sb.write_string(t)
        let mut sym = q12_extract_symbol_after_eq(t)
        let mut k = i + 1
        let limit = if i + 40 < lines.length() { i + 40 } else { lines.length() }
        while sym == "" && k < limit {
          let ln = lines[k].trim().to_owned()
          if !ln.has_prefix("//") {
            if ln == "" || ln.has_prefix("fn ") || ln.has_prefix("pub ") {
              break
            }
            sig_sb.write_char(' ')
            sig_sb.write_string(ln)
            sym = q12_extract_symbol_after_eq(ln)
            if sym != "" {
              k = k + 1
              break
            }
          }
          k = k + 1
        }
        let raw_signature = sig_sb.to_string()
        let (params, return_type) = q12_parse_mbt_params_and_return(raw_signature)
        out.push({
          source_path,
          source_sha256,
          line_no: i + 1,
          moonbit_decl: decl_name,
          symbol_name: sym,
          foreign_contract_name: fc_name,
          calling_abi,
          params,
          return_type,
          borrowed_params,
          memory_annotation,
          alias_annotation,
          raw_signature,
        })
        i = if k > i { k } else { i + 1 }
      }
    }
  }
  out
}

///|
fn q12_strip_line_comment(line : String) -> String {
  let idx = q12_find_substr(line, "//")
  if idx >= 0 {
    line[:idx].to_owned()
  } else {
    line
  }
}

///|
fn q12_parse_contract_layout_params(
  representation_layout : String,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for part in representation_layout.split(";") {
    let t = part.to_owned().trim().to_owned()
    if t == "" {
      continue
    }
    let colon = q12_find_substr(t, ":")
    if colon > 0 {
      let pname = t[:colon].to_owned().trim().to_owned()
      let desc = t[colon + 1:].to_owned().trim().to_owned()
      if pname != "" && desc != "" {
        out.push((pname, desc))
      }
    }
  }
  out
}

///|
fn q12_parse_contract_write_params(memory_footprint : String) -> Array[String] {
  let out : Array[String] = []
  for seg in memory_footprint.split(";") {
    let t = seg.to_owned().trim().to_owned()
    if t.has_prefix("write:") {
      let body = t[6:].to_owned().trim().to_owned()
      if body == "" || body == "none" {
        return out
      }
      for item in body.split(",") {
        let it = item.to_owned().trim().to_owned()
        if it == "" || it == "none" {
          continue
        }
        let br = q12_find_substr(it, "[")
        let name = if br > 0 {
          it[:br].to_owned().trim().to_owned()
        } else {
          it
        }
        if name != "" && !out.contains(name) {
          out.push(name)
        }
      }
    }
  }
  out
}

///|
fn q12_parse_expected_return_kind(result_contract : String) -> String {
  let idx = q12_find_substr(result_contract, "return:")
  if idx < 0 {
    return ""
  }
  let rest = result_contract[idx + 7:].to_owned().trim().to_owned()
  let mut end = 0
  while end < rest.length() && q12_is_ident_char(rest.code_unit_at(end).to_int()) {
    end = end + 1
  }
  if end == 0 {
    ""
  } else {
    rest[:end].to_owned().to_lower()
  }
}

///|
fn q12_scan_jasmin_written_params(
  body_lines : Array[String],
  param_names : Array[String],
) -> Array[String] {
  let written : Array[String] = []
  for raw_ln in body_lines {
    let clean = q12_strip_line_comment(raw_ln)
    for stmt in clean.split(";") {
      let s = stmt.to_owned().trim().to_owned()
      if !s.has_prefix("[") {
        continue
      }
      let close_br = q12_find_substr(s, "]")
      if close_br <= 1 {
        continue
      }
      let after_br = s[close_br + 1:].to_owned().trim().to_owned()
      if !after_br.has_prefix("=") || after_br.has_prefix("==") {
        continue
      }
      let addr = s[1:close_br].to_owned().trim().to_owned()
      // Extract leading identifier inside `[param + ...]` or `[param]`
      let mut end = 0
      while end < addr.length() &&
            q12_is_ident_char(addr.code_unit_at(end).to_int()) {
        end = end + 1
      }
      if end > 0 {
        let base_ident = addr[:end].to_owned()
        if param_names.contains(base_ident) && !written.contains(base_ident) {
          written.push(base_ident)
        }
      }
    }
  }
  written
}

///|
/// Parse an exported Jasmin (`.jazz`) or C (`.c`/`.h`) symbol signature and
/// memory-write footprint from real on-disk artifact text (`Q12-01`..`Q12-03`, `W2-05`).
pub fn parse_linked_artifact_symbol(
  artifact_path : String,
  source_text : String,
  symbol_name : String,
) -> Result[LinkedArtifactSymbol, String] {
  if dp_is_blank(symbol_name) {
    return Err("W2-05: cannot extract linked artifact symbol with empty symbol name")
  }
  let artifact_sha256 = t08_sha256_utf8_hex(source_text)
  let lines = q12_split_lines(source_text)
  let needle_jazz = "export fn " + symbol_name + "("
  // 1. Try Jasmin `export fn <symbol_name>(...)`
  for i = 0; i < lines.length(); i = i + 1 {
    let clean = q12_strip_line_comment(lines[i]).trim().to_owned()
    let idx = q12_find_substr(clean, needle_jazz)
    if idx < 0 {
      continue
    }
    let sig_sb = StringBuilder(capacity=256)
    let mut k = i
    let mut found_brace = false
    while k < lines.length() && k < i + 40 {
      let ln = q12_strip_line_comment(lines[k]).trim().to_owned()
      sig_sb.write_char(' ')
      sig_sb.write_string(ln)
      if q12_find_substr(ln, "{") >= 0 {
        found_brace = true
        break
      }
      k = k + 1
    }
    if !found_brace {
      return Err(
        "W2-05: malformed Jasmin export header for '" +
        symbol_name +
        "' in '" +
        artifact_path +
        "'",
      )
    }
    let header = sig_sb.to_string().trim().to_owned()
    let open = q12_find_substr(header, "(")
    let close = q12_find_substr(header, ")")
    if open < 0 || close < open {
      return Err(
        "W2-05: cannot parse Jasmin parameter list for '" +
        symbol_name +
        "' in '" +
        artifact_path +
        "'",
      )
    }
    let params_raw = header[open + 1:close].to_owned().trim().to_owned()
    let params : Array[FfiParamSig] = []
    let param_names : Array[String] = []
    if params_raw != "" {
      for p_entry in q12_split_top_level_commas(params_raw) {
        let mut last_space = -1
        for ci = 0; ci < p_entry.length(); ci = ci + 1 {
          let cu = p_entry.code_unit_at(ci).to_int()
          if cu == 0x20 || cu == 0x09 {
            last_space = ci
          }
        }
        if last_space > 0 {
          let ptype = p_entry[:last_space].to_owned().trim().to_owned()
          let pname = p_entry[last_space + 1:].to_owned().trim().to_owned()
          params.push({ name: pname, type_expr: ptype })
          param_names.push(pname)
        } else {
          params.push({ name: "", type_expr: p_entry })
        }
      }
    }
    let after_close = header[close + 1:].to_owned()
    let brace_pos = q12_find_substr(after_close, "{")
    let ret_slice = if brace_pos >= 0 {
      after_close[:brace_pos].to_owned()
    } else {
      after_close
    }
    let arrow = q12_find_substr(ret_slice, "->")
    let return_type = if arrow >= 0 {
      let rraw = ret_slice[arrow + 2:].to_owned().trim().to_owned()
      if rraw.contains("u64") {
        "u64"
      } else if rraw.contains("u32") || rraw.contains("i32") {
        "i32"
      } else {
        rraw
      }
    } else {
      "void"
    }
    // Collect body lines until matching `}`
    let body_lines : Array[String] = []
    let mut depth = 0
    let mut started = false
    let mut bi = i
    while bi < lines.length() {
      let ln = q12_strip_line_comment(lines[bi])
      for ci = 0; ci < ln.length(); ci = ci + 1 {
        let cu = ln.code_unit_at(ci).to_int()
        if cu == 0x7B {
          depth = depth + 1
          started = true
        } else if cu == 0x7D {
          depth = depth - 1
        }
      }
      if started {
        body_lines.push(ln)
      }
      if started && depth <= 0 {
        break
      }
      bi = bi + 1
    }
    let written_params = q12_scan_jasmin_written_params(body_lines, param_names)
    return Ok({
      artifact_path,
      artifact_kind: "jasmin",
      artifact_sha256,
      symbol_name,
      params,
      return_type,
      written_params,
      raw_signature: header,
    })
  }
  // 2. Fallback: C function prototype/definition `<ret> <symbol_name>(...)`
  let needle_c = symbol_name + "("
  for i = 0; i < lines.length(); i = i + 1 {
    let clean = q12_strip_line_comment(lines[i]).trim().to_owned()
    let idx = q12_find_substr(clean, needle_c)
    if idx <= 0 {
      continue
    }
    let before = clean[:idx].to_owned().trim().to_owned()
    if !(before.contains("void") ||
         before.contains("uint64_t") ||
         before.contains("int32_t") ||
         before.contains("int")) {
      continue
    }
    let sig_sb = StringBuilder(capacity=256)
    let mut k = i
    let mut found_close = false
    while k < lines.length() && k < i + 20 {
      let ln = q12_strip_line_comment(lines[k]).trim().to_owned()
      sig_sb.write_char(' ')
      sig_sb.write_string(ln)
      if q12_find_substr(ln, ")") >= 0 {
        found_close = true
        break
      }
      k = k + 1
    }
    if !found_close {
      continue
    }
    let header = sig_sb.to_string().trim().to_owned()
    let open = q12_find_substr(header, "(")
    let close = q12_find_substr(header, ")")
    if open < 0 || close < open {
      continue
    }
    let ret_type = if before.contains("uint64_t") {
      "u64"
    } else if before.contains("int32_t") || before.contains("int") {
      "i32"
    } else {
      "void"
    }
    let params_raw = header[open + 1:close].to_owned().trim().to_owned()
    let params : Array[FfiParamSig] = []
    let written_params : Array[String] = []
    if params_raw != "" && params_raw != "void" {
      for p_entry in q12_split_top_level_commas(params_raw) {
        let mut pclean = p_entry
        let br = q12_find_substr(pclean, "[")
        if br >= 0 {
          pclean = pclean[:br].to_owned().trim().to_owned()
        }
        let mut last_sep = -1
        for ci = 0; ci < pclean.length(); ci = ci + 1 {
          let cu = pclean.code_unit_at(ci).to_int()
          if cu == 0x20 || cu == 0x09 || cu == 0x2A {
            last_sep = ci
          }
        }
        let (ptype, pname) = if last_sep >= 0 {
          (
            p_entry[:last_sep + 1].to_owned().trim().to_owned(),
            pclean[last_sep + 1:].to_owned().trim().to_owned(),
          )
        } else {
          (p_entry, "")
        }
        params.push({ name: pname, type_expr: ptype })
        if (p_entry.contains("*") || p_entry.contains("[")) &&
           !p_entry.contains("const") &&
           pname != "" {
          written_params.push(pname)
        }
      }
    }
    return Ok({
      artifact_path,
      artifact_kind: "c",
      artifact_sha256,
      symbol_name,
      params,
      return_type: ret_type,
      written_params,
      raw_signature: header,
    })
  }
  Err(
    "W2-05: exported symbol '" +
    symbol_name +
    "' not found in linked artifact '" +
    artifact_path +
    "'",
  )
}

///|
/// Verify an extracted MoonBit `extern` declaration against a declared
/// `FFIBoundary` foreign contract (symbol, calling ABI, parameter count & layout,
/// write-param mutability / `#borrow` / memory footprint, and return type).
pub fn verify_moonbit_decl_contract(
  decl : MoonBitFfiDecl,
  boundary : FFIBoundary,
) -> (Bool, Bool, Bool, Bool, Bool, Array[ForeignDischargeRejectionCode], Array[String]) {
  let codes : Array[ForeignDischargeRejectionCode] = []
  let reasons : Array[String] = []
  let symbol_ok = !dp_is_blank(decl.symbol_name) &&
    decl.symbol_name == boundary.symbol_name &&
    (dp_is_blank(boundary.moonbit_decl) || decl.moonbit_decl == boundary.moonbit_decl)
  if !symbol_ok {
    codes.push(ContractIdentityMismatch)
    reasons.push(
      "W2-05: MoonBit extern declaration '" +
      decl.moonbit_decl +
      "' (symbol '" +
      decl.symbol_name +
      "') does not match boundary ('" +
      boundary.moonbit_decl +
      "' / '" +
      boundary.symbol_name +
      "')",
    )
  }
  let abi_lower = decl.calling_abi.trim().to_owned().to_lower()
  let boundary_abi_lower = boundary.contract.abi_calling_convention
    .trim()
    .to_owned()
    .to_lower()
  let abi_ok = if boundary_abi_lower.contains("sysv") ||
    boundary_abi_lower.contains("aapcs") ||
    boundary_abi_lower.contains("c") {
    abi_lower == "c"
  } else {
    !dp_is_blank(abi_lower) && abi_lower == boundary_abi_lower
  }
  if !abi_ok {
    codes.push(AbiMismatch)
    reasons.push(
      "W2-05: MoonBit extern ABI '" +
      decl.calling_abi +
      "' is incompatible with foreign contract ABI '" +
      boundary.contract.abi_calling_convention +
      "'",
    )
  }
  let contract_params = q12_parse_contract_layout_params(
    boundary.contract.representation_layout,
  )
  let write_params = q12_parse_contract_write_params(
    boundary.contract.memory_footprint,
  )
  let mut layout_ok = !contract_params.is_empty() &&
    decl.params.length() == contract_params.length()
  if !layout_ok {
    codes.push(RepresentationMismatch)
    reasons.push(
      "W2-05: MoonBit extern '" +
      decl.moonbit_decl +
      "' has " +
      decl.params.length().to_string() +
      " parameter(s) but foreign contract '" +
      boundary.contract_name +
      "' declares " +
      contract_params.length().to_string() +
      " parameter(s)",
    )
  }
  let mut memory_ok = true
  let buffer_param_names : Array[String] = []
  if layout_ok {
    for i = 0; i < contract_params.length(); i = i + 1 {
      let (cp_name, cp_desc) = contract_params[i]
      let dp = decl.params[i]
      let ty = dp.type_expr
      let expects_buf = cp_desc.contains("ptr(") || cp_desc.contains("[")
      let expects_u64_buf = cp_desc.contains("u64[") || cp_desc.contains("ptr(u64")
      let is_mut_buf = ty == "FixedArray[UInt64]" || ty == "FixedArray[Byte]"
      let is_ro_buf = ty == "Bytes"
      let is_any_buf = is_mut_buf || is_ro_buf
      if expects_buf {
        if dp.name != "" {
          buffer_param_names.push(dp.name)
        }
        if !is_any_buf {
          layout_ok = false
          codes.push(RepresentationMismatch)
          reasons.push(
            "W2-05: MoonBit extern '" +
            decl.moonbit_decl +
            "' param #" +
            i.to_string() +
            " ('" +
            dp.name +
            " : " +
            ty +
            "') violates pointer/buffer representation '" +
            cp_name +
            ":" +
            cp_desc +
            "'",
          )
        } else if expects_u64_buf &&
                  ty.has_prefix("FixedArray[") &&
                  ty != "FixedArray[UInt64]" &&
                  ty != "FixedArray[Byte]" {
          layout_ok = false
          codes.push(RepresentationMismatch)
          reasons.push(
            "W2-05: MoonBit extern '" +
            decl.moonbit_decl +
            "' param '" +
            dp.name +
            "' element type '" +
            ty +
            "' mismatches u64 buffer layout '" +
            cp_desc +
            "'",
          )
        }
        if write_params.contains(cp_name) && !is_mut_buf {
          memory_ok = false
          codes.push(MemoryMismatch)
          reasons.push(
            "W2-05: MoonBit extern '" +
            decl.moonbit_decl +
            "' param #" +
            i.to_string() +
            " ('" +
            dp.name +
            " : " +
            ty +
            "') is not mutable for contract write footprint '" +
            cp_name +
            "'",
          )
        }
      } else {
        if is_any_buf ||
           (ty != "UInt64" && ty != "Int64" && ty != "Int" && ty != "Int32" && ty != "UInt") {
          layout_ok = false
          codes.push(RepresentationMismatch)
          reasons.push(
            "W2-05: MoonBit extern '" +
            decl.moonbit_decl +
            "' scalar param '" +
            dp.name +
            " : " +
            ty +
            "' mismatches '" +
            cp_name +
            ":" +
            cp_desc +
            "'",
          )
        }
      }
    }
  }
  if !decl.borrowed_params.is_empty() {
    let decl_param_names : Array[String] = []
    for dp in decl.params {
      if dp.name != "" {
        decl_param_names.push(dp.name)
      }
    }
    for bp in decl.borrowed_params {
      if !decl_param_names.contains(bp) {
        memory_ok = false
        codes.push(MemoryMismatch)
        reasons.push(
          "W2-05: #borrow('" +
          bp +
          "') on '" +
          decl.moonbit_decl +
          "' does not match any declared parameter",
        )
      }
    }
    for bname in buffer_param_names {
      if !decl.borrowed_params.contains(bname) {
        memory_ok = false
        codes.push(MemoryMismatch)
        reasons.push(
          "W2-05: buffer parameter '" +
          bname +
          "' on '" +
          decl.moonbit_decl +
          "' is missing from #borrow(...) ownership list",
        )
      }
    }
  }
  if decl.memory_annotation != "" &&
     decl.memory_annotation != boundary.contract.memory_footprint {
    memory_ok = false
    codes.push(MemoryMismatch)
    reasons.push(
      "W2-05: MoonBit @memory-footprint annotation ('" +
      decl.memory_annotation +
      "') disagrees with foreign contract ('" +
      boundary.contract.memory_footprint +
      "')",
    )
  }
  if decl.alias_annotation != "" &&
     decl.alias_annotation != boundary.contract.alias_discipline {
    memory_ok = false
    codes.push(AliasMismatch)
    reasons.push(
      "W2-05: MoonBit @alias-discipline annotation ('" +
      decl.alias_annotation +
      "') disagrees with foreign contract ('" +
      boundary.contract.alias_discipline +
      "')",
    )
  }
  let expected_ret = q12_parse_expected_return_kind(
    boundary.contract.result_contract,
  )
  let return_ok = match expected_ret {
    "void" => decl.return_type == "Unit"
    "u64" => decl.return_type == "UInt64"
    "i32" => decl.return_type == "Int" || decl.return_type == "Int32"
    "" => !dp_is_blank(decl.return_type)
    _ => decl.return_type.to_lower() == expected_ret
  }
  if !return_ok {
    codes.push(ResultMismatch)
    reasons.push(
      "W2-05: MoonBit extern '" +
      decl.moonbit_decl +
      "' return type '" +
      decl.return_type +
      "' mismatches foreign contract return:" +
      expected_ret,
    )
  }
  (symbol_ok, abi_ok, layout_ok, memory_ok, return_ok, codes, reasons)
}

///|
/// Verify an extracted linked `.jazz` / C artifact symbol against a declared
/// `FFIBoundary` foreign contract (symbol name, SysV register ABI, exact
/// parameter count & names, return type, and body memory writes vs footprint).
pub fn verify_linked_artifact_contract(
  artifact : LinkedArtifactSymbol,
  boundary : FFIBoundary,
) -> (Bool, Bool, Bool, Bool, Bool, Array[ForeignDischargeRejectionCode], Array[String]) {
  let codes : Array[ForeignDischargeRejectionCode] = []
  let reasons : Array[String] = []
  let symbol_ok = !dp_is_blank(artifact.symbol_name) &&
    artifact.symbol_name == boundary.symbol_name &&
    dp_is_lower_hex_64(artifact.artifact_sha256)
  if !symbol_ok {
    codes.push(ContractIdentityMismatch)
    reasons.push(
      "W2-05: linked artifact symbol '" +
      artifact.symbol_name +
      "' does not match boundary symbol '" +
      boundary.symbol_name +
      "'",
    )
  }
  let contract_params = q12_parse_contract_layout_params(
    boundary.contract.representation_layout,
  )
  let write_params = q12_parse_contract_write_params(
    boundary.contract.memory_footprint,
  )
  let mut abi_ok = true
  if boundary.contract.abi_calling_convention.to_lower().contains("sysv") &&
     artifact.artifact_kind == "jasmin" &&
     artifact.params.length() > 6 {
    abi_ok = false
    codes.push(AbiMismatch)
    reasons.push(
      "W2-05: Jasmin export '" +
      artifact.symbol_name +
      "' exceeds 6 x86-64 SysV register arguments (" +
      artifact.params.length().to_string() +
      ")",
    )
  }
  let mut layout_ok = !contract_params.is_empty() &&
    artifact.params.length() == contract_params.length()
  if !layout_ok {
    codes.push(RepresentationMismatch)
    reasons.push(
      "W2-05: linked artifact '" +
      artifact.symbol_name +
      "' exports " +
      artifact.params.length().to_string() +
      " parameter(s) but foreign contract '" +
      boundary.contract_name +
      "' declares " +
      contract_params.length().to_string() +
      " parameter(s)",
    )
  } else {
    for i = 0; i < contract_params.length(); i = i + 1 {
      let (cp_name, _) = contract_params[i]
      let ap = artifact.params[i]
      if artifact.artifact_kind == "jasmin" {
        if ap.name != cp_name {
          layout_ok = false
          codes.push(RepresentationMismatch)
          reasons.push(
            "W2-05: linked Jasmin export '" +
            artifact.symbol_name +
            "' param #" +
            i.to_string() +
            " name '" +
            ap.name +
            "' mismatches contract param '" +
            cp_name +
            "'",
          )
        }
        if !ap.type_expr.contains("u64") {
          abi_ok = false
          codes.push(AbiMismatch)
          reasons.push(
            "W2-05: linked Jasmin export '" +
            artifact.symbol_name +
            "' param '" +
            ap.name +
            "' has non-u64 register type '" +
            ap.type_expr +
            "'",
          )
        }
      }
    }
  }
  let mut memory_ok = true
  for wp in artifact.written_params {
    if !write_params.contains(wp) {
      memory_ok = false
      codes.push(MemoryMismatch)
      reasons.push(
        "W2-05: linked artifact '" +
        artifact.symbol_name +
        "' writes through parameter '" +
        wp +
        "' which is NOT permitted by memory_footprint '" +
        boundary.contract.memory_footprint +
        "'",
      )
    }
  }
  let expected_ret = q12_parse_expected_return_kind(
    boundary.contract.result_contract,
  )
  let return_ok = match expected_ret {
    "" => !dp_is_blank(artifact.return_type)
    _ => artifact.return_type == expected_ret
  }
  if !return_ok {
    codes.push(ResultMismatch)
    reasons.push(
      "W2-05: linked artifact '" +
      artifact.symbol_name +
      "' return type '" +
      artifact.return_type +
      "' mismatches foreign contract return:" +
      expected_ret,
    )
  }
  (symbol_ok, abi_ok, layout_ok, memory_ok, return_ok, codes, reasons)
}

///|
/// Per-declaration binding verdict produced by `bind_moonbit_ffi_declaration` (`Q12-01`).
#derive(Eq, @debug.Debug)
pub(all) struct FFIBindingCheckResult {
  ok : Bool
  verdict : EvidenceVerdict
  source_path : String
  line_no : Int
  moonbit_decl : String
  symbol_name : String
  contract_name : String
  bound_boundary : FFIBoundary?
  reasons : Array[String]
}

///|
/// Bind one MoonBit FFI declaration to its named foreign contract row (`Q12-01`).
/// Decision is governed directly by `@proofs.ffi_boundary_decl_admissible`.
pub fn bind_moonbit_ffi_declaration(
  decl : MoonBitFfiDecl,
  registry : Array[FFIBoundary],
) -> FFIBindingCheckResult {
  let reasons : Array[String] = []
  let (has_named_contract, contract_name) = match decl.foreign_contract_name {
    Some(c) => {
      let trimmed = c.trim().to_owned()
      if trimmed == "" {
        (false, "")
      } else {
        (true, trimmed)
      }
    }
    None => (false, "")
  }
  if !has_named_contract {
    reasons.push(
      "Q12-01: MoonBit FFI declaration '" +
      decl.moonbit_decl +
      "' (symbol '" +
      decl.symbol_name +
      "') is missing a named foreign contract reference",
    )
  }
  let mut matched : FFIBoundary? = None
  if has_named_contract {
    for b in registry {
      if b.contract_name == contract_name {
        matched = Some(b)
        break
      }
    }
  }
  let contract_exists = matched is Some(_)
  if has_named_contract && !contract_exists {
    reasons.push(
      "Q12-01: named foreign contract '" +
      contract_name +
      "' on '" +
      decl.moonbit_decl +
      "' was not found in the FFI boundary registry",
    )
  }
  let (symbol_matches, contract_fields_nonempty, contract_digest_valid) = match
    matched {
    None => (false, false, false)
    Some(b) => {
      let sym_ok = !dp_is_blank(decl.symbol_name) &&
        b.symbol_name == decl.symbol_name
      if !sym_ok {
        reasons.push(
          "Q12-01: FFI declaration '" +
          decl.moonbit_decl +
          "' links symbol '" +
          decl.symbol_name +
          "' but foreign contract '" +
          b.contract_name +
          "' declares symbol '" +
          b.symbol_name +
          "'",
        )
      }
      let fields_ok = b.contract.all_nonempty()
      if !fields_ok {
        reasons.push(
          "Q12-01: foreign contract '" +
          b.contract_name +
          "' has empty ABI/representation/alias/memory/result field(s)",
        )
      }
      let expected_dig = compute_foreign_contract_digest(
        b.contract_name, b.symbol_name, b.target_arch, b.contract,
      )
      let dig_ok = dp_is_lower_hex_64(b.contract_digest) &&
        b.contract_digest == expected_dig
      if !dig_ok {
        reasons.push(
          "Q12-01: foreign contract '" +
          b.contract_name +
          "' has invalid or tampered contract_digest",
        )
      }
      // W2-05: For MoonBit extern declarations (not MARS x-ffi rows), verify
      // extracted signature / parameter layout / ABI / memory / return contract!
      let sig_ok = if decl.calling_abi != "mars-row" {
        let (s_ok, a_ok, l_ok, m_ok, r_ok, _, v_reasons) = verify_moonbit_decl_contract(
          decl, b,
        )
        for msg in v_reasons {
          reasons.push(msg)
        }
        s_ok && a_ok && l_ok && m_ok && r_ok
      } else {
        true
      }
      (sym_ok && sig_ok, fields_ok, dig_ok)
    }
  }
  let ok = @proofs.ffi_boundary_decl_admissible(
    has_named_contract, contract_exists, symbol_matches, contract_fields_nonempty,
    contract_digest_valid,
  )
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    source_path: decl.source_path,
    line_no: decl.line_no,
    moonbit_decl: decl.moonbit_decl,
    symbol_name: decl.symbol_name,
    contract_name,
    bound_boundary: if ok { matched } else { None },
    reasons,
  }
}

///|
/// Aggregate FFI declaration check report over a MoonBit source file or MARS ledger (`Q12-01`).
#derive(Eq, @debug.Debug)
pub(all) struct FFISourceCheckReport {
  ok : Bool
  verdict : EvidenceVerdict
  decl_count : Int
  bound_count : Int
  rejected_count : Int
  results : Array[FFIBindingCheckResult]
  reasons : Array[String]
}

///|
/// Inspect all MoonBit FFI declarations in `source_text` and bind every one
/// against `manifest.boundaries` (`Q12-01`). Fails closed on any unbound or
/// mismatched FFI declaration.
pub fn check_moonbit_ffi_source(
  source_path : String,
  source_text : String,
  manifest : FFIBoundaryManifest,
) -> FFISourceCheckReport {
  let decls = parse_moonbit_ffi_declarations(source_path, source_text)
  let results : Array[FFIBindingCheckResult] = []
  let reasons : Array[String] = []
  let mut bound_count = 0
  let mut rejected_count = 0
  for d in decls {
    let r = bind_moonbit_ffi_declaration(d, manifest.boundaries)
    if r.ok {
      bound_count = bound_count + 1
    } else {
      rejected_count = rejected_count + 1
      for msg in r.reasons {
        reasons.push(msg)
      }
    }
    results.push(r)
  }
  if decls.is_empty() {
    reasons.push(
      "W2-05: zero MoonBit extern FFI declarations found in '" +
      source_path +
      "' (zero bindings rejected fail-closed)",
    )
  }
  let ok = @proofs.ffi_source_report_admissible(
    decls.length(),
    bound_count,
    rejected_count,
  )
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    decl_count: decls.length(),
    bound_count,
    rejected_count,
    results,
    reasons,
  }
}

///|
/// Inspect MARS rows carrying `x-ffi.contract` / `x-ffi.symbol` and validate
/// each binding against `manifest.boundaries` (`Q12-01`).
pub fn check_mars_ffi_contract_rows(
  res : CheckResult,
  manifest : FFIBoundaryManifest,
) -> FFISourceCheckReport {
  let results : Array[FFIBindingCheckResult] = []
  let reasons : Array[String] = []
  let mut bound_count = 0
  let mut rejected_count = 0
  for rb in res.resolved_blocks {
    let mut fc_name : String? = None
    let mut sym_name = ""
    let mut has_any_ffi_ext = false
    for f in rb.block.fields {
      if f.key == "x-ffi.contract" && !f.raw_args.is_empty() {
        has_any_ffi_ext = true
        fc_name = Some(strip_delims(f.raw_args[0]))
      } else if f.key == "x-ffi.symbol" && !f.raw_args.is_empty() {
        has_any_ffi_ext = true
        sym_name = strip_delims(f.raw_args[0])
      }
    }
    if has_any_ffi_ext {
      let decl : MoonBitFfiDecl = {
        source_path: rb.module_name,
        source_sha256: "",
        line_no: rb.block.span.line,
        moonbit_decl: rb.qualified_id,
        symbol_name: sym_name,
        foreign_contract_name: fc_name,
        calling_abi: "mars-row",
        params: [],
        return_type: "",
        borrowed_params: [],
        memory_annotation: "",
        alias_annotation: "",
        raw_signature: "",
      }
      let r = bind_moonbit_ffi_declaration(decl, manifest.boundaries)
      if r.ok {
        bound_count = bound_count + 1
      } else {
        rejected_count = rejected_count + 1
        for msg in r.reasons {
          reasons.push(msg)
        }
      }
      results.push(r)
    }
  }
  if results.is_empty() {
    reasons.push(
      "W2-05: zero MARS x-ffi contract rows found (zero bindings rejected fail-closed)",
    )
  }
  let ok = @proofs.ffi_source_report_admissible(
    results.length(),
    bound_count,
    rejected_count,
  )
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    decl_count: results.length(),
    bound_count,
    rejected_count,
    results,
    reasons,
  }
}

///|
/// Stage-5 EasyCrypt foreign-contract discharge Receipt (`silverfire-evidence/2`,
/// `Q12-02`, `Q12-03`). Cryptographically sealed with `receipt_sha256` over every
/// payload field so tampered bytes are rejected fail-closed before discharge.
#derive(Eq, @debug.Debug)
pub(all) struct EasyCryptDischargeReceipt {
  schema : String
  receipt_kind : String
  backend : BackendKind
  backend_raw : String
  verdict : EvidenceVerdict
  claimed_level : EvidenceLevel
  tree_sha : String
  dirty_count : Int
  dirty_paths : Array[String]
  toolchain_digest : String
  target_arch : String
  jasminc_version : String
  jasminc_binary_sha256 : String
  easycrypt_proof_file : String
  easycrypt_theorem : String
  contract_name : String
  symbol_name : String
  contract : ForeignContractSpec
  contract_digest : String
  source_digest : String
  artifact_path : String
  artifact_digest : String
  declaration_path : String
  declaration_digest : String
  proof_digest : String
  reads : Array[@ev.ReadEntry]
  receipt_sha256 : String
}

///|
fn q12_compare_utf8(a : String, b : String) -> Int {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let na = ba.length()
  let nb = bb.length()
  let n = if na < nb { na } else { nb }
  for i = 0; i < n; i = i + 1 {
    let x = ba[i].to_int()
    let y = bb[i].to_int()
    if x < y {
      return -1
    }
    if x > y {
      return 1
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
fn q12_sort_strings_utf8(xs : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    out.push(x)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && q12_compare_utf8(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn q12_write_canonical_json_value(sb : StringBuilder, v : Json) -> Unit {
  match v {
    Null => sb.write_string("null")
    True => sb.write_string("true")
    False => sb.write_string("false")
    Number(n, ..) =>
      if n.floor() == n {
        sb.write_string(n.to_int64().to_string())
      } else {
        sb.write_string(n.to_string())
      }
    String(s) => sb.write_string(t08_json_escape(s))
    Array(arr) => {
      sb.write_char('[')
      for i = 0; i < arr.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        q12_write_canonical_json_value(sb, arr[i])
      }
      sb.write_char(']')
    }
    Object(m) => {
      let keys : Array[String] = []
      for k, _ in m {
        keys.push(k)
      }
      let sorted = q12_sort_strings_utf8(keys)
      sb.write_char('{')
      for i = 0; i < sorted.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let k = sorted[i]
        sb.write_string(t08_json_escape(k))
        sb.write_char(':')
        match m.get(k) {
          Some(sub) => q12_write_canonical_json_value(sb, sub)
          None => sb.write_string("null")
        }
      }
      sb.write_char('}')
    }
  }
}

///|
fn q12_canonicalize_receipt_v2_body_from_root(
  root : Map[String, Json],
) -> String {
  let keys : Array[String] = []
  for k, _ in root {
    if k != "receipt_sha256" {
      keys.push(k)
    }
  }
  let sorted = q12_sort_strings_utf8(keys)
  let sb = StringBuilder(capacity=1024)
  sb.write_char('{')
  for i = 0; i < sorted.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let k = sorted[i]
    sb.write_string(t08_json_escape(k))
    sb.write_char(':')
    match root.get(k) {
      Some(v) => q12_write_canonical_json_value(sb, v)
      None => sb.write_string("null")
    }
  }
  sb.write_char('}')
  sb.to_string()
}

///|
fn q12_verdict_to_ev(v : EvidenceVerdict) -> @ev.EvidenceStatus {
  match v {
    Proved => @ev.EvidenceStatus::Proved
    Passed => @ev.EvidenceStatus::Passed
    Failed => @ev.EvidenceStatus::Failed
    Disproved => @ev.EvidenceStatus::Disproved
    Counterexample => @ev.EvidenceStatus::Counterexample
    Timeout => @ev.EvidenceStatus::Timeout
    Unknown => @ev.EvidenceStatus::Unknown
    Unsupported => @ev.EvidenceStatus::Unsupported
    Cancelled => @ev.EvidenceStatus::Cancelled
    ToolError => @ev.EvidenceStatus::ToolError
  }
}

///|
fn q12_ev_to_verdict(v : @ev.EvidenceStatus) -> EvidenceVerdict {
  match v {
    @ev.EvidenceStatus::Proved => Proved
    @ev.EvidenceStatus::Passed => Passed
    @ev.EvidenceStatus::Failed => Failed
    @ev.EvidenceStatus::Disproved => Disproved
    @ev.EvidenceStatus::Counterexample => Counterexample
    @ev.EvidenceStatus::Timeout => Timeout
    @ev.EvidenceStatus::Unknown => Unknown
    @ev.EvidenceStatus::Unsupported => Unsupported
    @ev.EvidenceStatus::Cancelled => Cancelled
    @ev.EvidenceStatus::ToolError => ToolError
  }
}

///|
fn q12_level_to_ev(l : EvidenceLevel) -> @ev.EvidenceLevel {
  match l {
    L0 => @ev.EvidenceLevel::L0
    L1 => @ev.EvidenceLevel::L1
    L2 => @ev.EvidenceLevel::L2
    L3 => @ev.EvidenceLevel::L3
  }
}

///|
fn q12_ev_to_level(l : @ev.EvidenceLevel) -> EvidenceLevel {
  match l {
    @ev.EvidenceLevel::L0 => L0
    @ev.EvidenceLevel::L1 => L1
    @ev.EvidenceLevel::L2 => L2
    @ev.EvidenceLevel::L3 => L3
  }
}

///|
/// Build a canonical shared `libs/evidence` `ReceiptV2` for an
/// `EasyCryptDischargeReceipt` using ONLY typed `x-*` Q01-05 extension slots (`W2-14`).
pub fn to_evidence_receipt_v2(
  r : EasyCryptDischargeReceipt,
) -> Result[@ev.ReceiptV2, String] {
  let checker_digest = t08_sha256_utf8_hex(
    "silverfire-mars-q12-foreign-discharge-v2",
  )
  let kind = match @ev.ReceiptKind::parse(r.receipt_kind) {
    Ok(k) => k
    Err(_) =>
      return Err(
        "W2-14[malformed-receipt]: invalid ReceiptV2 kind '" +
        r.receipt_kind +
        "'",
      )
  }
  let extensions : Array[@ev.ExtensionSlot] = [
    { key: "x-foreign-contract-abi", value: @ev.ExtString(r.contract.abi_calling_convention) },
    { key: "x-foreign-contract-alias", value: @ev.ExtString(r.contract.alias_discipline) },
    { key: "x-foreign-contract-artifact-digest", value: @ev.ExtString(r.artifact_digest) },
    { key: "x-foreign-contract-artifact-path", value: @ev.ExtString(r.artifact_path) },
    { key: "x-foreign-contract-declaration-digest", value: @ev.ExtString(r.declaration_digest) },
    { key: "x-foreign-contract-declaration-path", value: @ev.ExtString(r.declaration_path) },
    { key: "x-foreign-contract-digest", value: @ev.ExtString(r.contract_digest) },
    { key: "x-foreign-contract-dirty-paths", value: @ev.ExtStringArray(r.dirty_paths) },
    { key: "x-foreign-contract-id", value: @ev.ExtString(r.contract_name) },
    { key: "x-foreign-contract-jasminc-sha256", value: @ev.ExtString(r.jasminc_binary_sha256) },
    { key: "x-foreign-contract-jasminc-version", value: @ev.ExtString(r.jasminc_version) },
    { key: "x-foreign-contract-layout", value: @ev.ExtString(r.contract.representation_layout) },
    { key: "x-foreign-contract-memory", value: @ev.ExtString(r.contract.memory_footprint) },
    { key: "x-foreign-contract-proof-digest", value: @ev.ExtString(r.proof_digest) },
    { key: "x-foreign-contract-proof-file", value: @ev.ExtString(r.easycrypt_proof_file) },
    { key: "x-foreign-contract-result", value: @ev.ExtString(r.contract.result_contract) },
    { key: "x-foreign-contract-source-digest", value: @ev.ExtString(r.source_digest) },
    { key: "x-foreign-contract-symbol", value: @ev.ExtString(r.symbol_name) },
    { key: "x-foreign-contract-target-arch", value: @ev.ExtString(r.target_arch) },
    { key: "x-foreign-contract-theorem", value: @ev.ExtString(r.easycrypt_theorem) },
  ]
  let reads : Array[@ev.ReadEntry] = if r.reads.length() > 0 {
    r.reads
  } else {
    let rs : Array[@ev.ReadEntry] = []
    if !dp_is_blank(r.easycrypt_proof_file) && dp_is_lower_hex_64(r.proof_digest) {
      rs.push({ path: r.easycrypt_proof_file, sha256: r.proof_digest })
    }
    if !dp_is_blank(r.artifact_path) && dp_is_lower_hex_64(r.artifact_digest) {
      rs.push({ path: r.artifact_path, sha256: r.artifact_digest })
    }
    if !dp_is_blank(r.declaration_path) && dp_is_lower_hex_64(r.declaration_digest) {
      rs.push({ path: r.declaration_path, sha256: r.declaration_digest })
    }
    rs
  }
  match
    @ev.ReceiptV2::create(
      kind~,
      result=q12_verdict_to_ev(r.verdict),
      evidence_level=q12_level_to_ev(r.claimed_level),
      tree=r.tree_sha,
      dirty_count=r.dirty_count,
      row=r.contract_name,
      method_name="easycrypt-foreign-discharge",
      backend=r.backend_raw,
      checker_digest~,
      toolchain_digest=r.toolchain_digest,
      limits={ timeout_s: 300, memory_mb: None, cpu_cores: None },
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "backend-lane:easycrypt", role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at: "1970-01-01T00:00:00Z",
        finished_at: "1970-01-01T00:00:00Z",
        exit_code: 0,
        tool: "easycrypt",
        command: ["easycrypt", r.easycrypt_proof_file],
        host: "silverfire-lane",
      },
      extensions~,
    ) {
    Ok(ev_rec) => Ok(ev_rec)
    Err(err) =>
      Err("W2-14[malformed-receipt]: ReceiptV2::create failed: " + q12_ev_err_summary(err))
  }
}

///|
fn q12_ev_err_summary(err : @ev.ReceiptError) -> String {
  match err {
    @ev.ReceiptSelfDigestMismatch(expected~, actual~) =>
      "ReceiptV2 SHA-256 seal mismatch (claimed='" +
      actual +
      "', computed='" +
      expected +
      "')"
    @ev.UntypedExtensionSlot(key~, detail~) =>
      "Q01-05 untyped or non-x-* extension slot '" + key + "': " + detail
    @ev.DuplicateExtensionKey(k) => "duplicate extension slot '" + k + "'"
    @ev.InvalidReceiptSchema(s) => "invalid schema '" + s + "'"
    @ev.InvalidReceiptKind(k) => "invalid kind '" + k + "'"
    @ev.InvalidVerdictWord(w) => "invalid verdict word '" + w + "'"
    @ev.InvalidEvidenceLevel(l) => "invalid evidence_level '" + l + "'"
    @ev.InvalidIssuerRole(r) => "invalid issuer role '" + r + "'"
    @ev.MissingRequiredField(f) => "missing required field '" + f + "'"
    @ev.InvalidFieldValue(field~, detail~) =>
      "invalid field '" + field + "': " + detail
    @ev.InvalidJson(msg) => "invalid JSON: " + msg
    _ => "shared ReceiptV2 validation rejected receipt"
  }
}

///|
fn q12_req_ext_string(
  exts : Array[@ev.ExtensionSlot],
  mal : String,
  key : String,
) -> Result[String, String] {
  for slot in exts {
    if slot.key == key {
      match slot.value {
        @ev.ExtString(s) => return Ok(s)
        _ =>
          return Err(
            mal + ": extension slot '" + key + "' must have type 'string'",
          )
      }
    }
  }
  Err(mal + ": missing required typed extension slot '" + key + "'")
}

///|
fn q12_req_ext_string_array(
  exts : Array[@ev.ExtensionSlot],
  mal : String,
  key : String,
) -> Result[Array[String], String] {
  for slot in exts {
    if slot.key == key {
      match slot.value {
        @ev.ExtStringArray(arr) => return Ok(arr)
        _ =>
          return Err(
            mal +
            ": extension slot '" +
            key +
            "' must have type 'string_array'",
          )
      }
    }
  }
  Err(mal + ": missing required typed extension slot '" + key + "'")
}

///|
/// Compute the canonical `silverfire-evidence/2` (`ReceiptV2`) self-digest SHA-256
/// through the shared `libs/evidence` `ReceiptV2` encoder (`W2-14`).
pub fn compute_easycrypt_discharge_receipt_sha256(
  r : EasyCryptDischargeReceipt,
) -> String {
  match to_evidence_receipt_v2(r) {
    Ok(ev_rec) => ev_rec.receipt_sha256()
    Err(_) => ""
  }
}

///|
/// Re-seal a canonical `ReceiptV2` JSON document after modifying a payload field
/// (such as `tree` in a stale-tree negative control) and verify the resulting
/// bytes through the shared `libs/evidence` `ReceiptV2` decoder (`W2-14`).
pub fn reseal_receipt_v2_json(raw : String) -> Result[String, String] {
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err("W2-14[malformed-receipt]: invalid JSON")
  }
  guard parsed is Object(m) else {
    return Err("W2-14[malformed-receipt]: ReceiptV2 root must be a JSON object")
  }
  let body = q12_canonicalize_receipt_v2_body_from_root(m)
  let seal = t08_sha256_utf8_hex(body)
  let updated : Map[String, Json] = Map([])
  for k, v in m {
    updated[k] = v
  }
  updated["receipt_sha256"] = Json::string(seal)
  let sb = StringBuilder(capacity=raw.length() + 96)
  q12_write_canonical_json_value(sb, Json::object(updated))
  let candidate = sb.to_string()
  match @ev.parse_receipt_v2_json(candidate) {
    Ok(ev_rec) => Ok(ev_rec.to_canonical_json())
    Err(err) =>
      Err("W2-14[malformed-receipt]: re-sealed JSON failed shared ReceiptV2 decode: " + q12_ev_err_summary(err))
  }
}

///|
/// Construct an `EasyCryptDischargeReceipt` with its canonical `contract_digest`
/// and canonical shared `libs/evidence` `ReceiptV2` `receipt_sha256` seal populated.
pub fn make_easycrypt_discharge_receipt(
  backend : BackendKind,
  verdict : EvidenceVerdict,
  claimed_level : EvidenceLevel,
  tree_sha : String,
  dirty_count : Int,
  dirty_paths : Array[String],
  toolchain_digest : String,
  target_arch : String,
  jasminc_version : String,
  jasminc_binary_sha256 : String,
  easycrypt_proof_file : String,
  easycrypt_theorem : String,
  contract_name : String,
  symbol_name : String,
  contract : ForeignContractSpec,
  source_digest? : String = "",
  artifact_path? : String = "",
  artifact_digest? : String = "",
  declaration_path? : String = "",
  declaration_digest? : String = "",
  proof_digest? : String = "",
  reads? : Array[@ev.ReadEntry]? = None,
) -> EasyCryptDischargeReceipt {
  let cdig = compute_foreign_contract_digest(
    contract_name, symbol_name, target_arch, contract,
  )
  // W2-05: NEVER fall back to contract_digest for source_digest, artifact_digest, declaration_digest, or proof_digest!
  let decl_dig = if !dp_is_blank(declaration_digest) {
    declaration_digest
  } else {
    source_digest
  }
  let sdig = if !dp_is_blank(source_digest) { source_digest } else { decl_dig }
  let art_p = if !dp_is_blank(artifact_path) {
    artifact_path
  } else {
    symbol_name + ".jazz"
  }
  let decl_p = if !dp_is_blank(declaration_path) {
    declaration_path
  } else {
    contract_name + ".mbt"
  }
  let resolved_reads : Array[@ev.ReadEntry] = match reads {
    Some(rs) => rs
    None => {
      let rs : Array[@ev.ReadEntry] = []
      if !dp_is_blank(easycrypt_proof_file) && dp_is_lower_hex_64(proof_digest) {
        rs.push({ path: easycrypt_proof_file, sha256: proof_digest })
      }
      if !dp_is_blank(art_p) && dp_is_lower_hex_64(artifact_digest) {
        rs.push({ path: art_p, sha256: artifact_digest })
      }
      if !dp_is_blank(decl_p) && dp_is_lower_hex_64(decl_dig) {
        rs.push({ path: decl_p, sha256: decl_dig })
      }
      rs
    }
  }
  let base : EasyCryptDischargeReceipt = {
    schema: Q04_EVIDENCE_SCHEMA_V2,
    receipt_kind: EASYCRYPT_DISCHARGE_RECEIPT_KIND,
    backend,
    backend_raw: backend.canonical_name(),
    verdict,
    claimed_level,
    tree_sha,
    dirty_count,
    dirty_paths,
    toolchain_digest,
    target_arch,
    jasminc_version,
    jasminc_binary_sha256,
    easycrypt_proof_file,
    easycrypt_theorem,
    contract_name,
    symbol_name,
    contract,
    contract_digest: cdig,
    source_digest: sdig,
    artifact_path: art_p,
    artifact_digest,
    declaration_path: decl_p,
    declaration_digest: decl_dig,
    proof_digest,
    reads: resolved_reads,
    receipt_sha256: "",
  }
  { ..base, receipt_sha256: compute_easycrypt_discharge_receipt_sha256(base) }
}

///|
/// Serialize an `EasyCryptDischargeReceipt` to the canonical sealed `ReceiptV2`
/// JSON envelope via the shared `libs/evidence` `ReceiptV2` encoder (`Q01-01`,
/// `Q01-05`, `Q12-02`, `W2-14`) using ONLY typed `x-*` extension slots.
pub fn encode_easycrypt_discharge_receipt_json(
  r : EasyCryptDischargeReceipt,
) -> String {
  match to_evidence_receipt_v2(r) {
    Ok(ev_rec) => ev_rec.to_canonical_json()
    Err(_) => "{}"
  }
}

///|
/// Decode and cryptographically verify a canonical sealed `ReceiptV2` JSON
/// envelope through the SHARED `libs/evidence` `@ev.parse_receipt_v2_json`
/// decoder (`silverfire-evidence/2`, `Q01-01`/`Q01-05`, `Q12-02`/`Q12-03`,
/// `W2-14`) using ONLY typed `x-foreign-contract-*` extension slots.
///
/// Rejects legacy untyped `foreign_contract.*` keys fail-closed via `Q01-05`.
/// Distinguishes `[malformed-receipt]` from `[invalid-seal]` so a valid
/// re-sealed stale-tree `ReceiptV2` decodes cleanly at both `@ev` and MARS
/// and fails specifically at `tree-oid-mismatch`.
pub fn decode_easycrypt_discharge_receipt_json(
  raw : String,
) -> Result[EasyCryptDischargeReceipt, String] {
  let mal = "W2-14[malformed-receipt]"
  let ev_rec = match @ev.parse_receipt_v2_json(raw) {
    Ok(r) => r
    Err(@ev.ReceiptSelfDigestMismatch(expected~, actual~)) =>
      return Err(
        "W2-14[invalid-seal]: ReceiptV2 SHA-256 seal mismatch (claimed='" +
        actual +
        "', computed='" +
        expected +
        "')",
      )
    Err(err) => return Err(mal + ": " + q12_ev_err_summary(err))
  }
  match ev_rec.verify_self_digest() {
    Ok(_) => ()
    Err(@ev.ReceiptSelfDigestMismatch(expected~, actual~)) =>
      return Err(
        "W2-14[invalid-seal]: ReceiptV2 SHA-256 seal mismatch (claimed='" +
        actual +
        "', computed='" +
        expected +
        "')",
      )
    Err(err) => return Err(mal + ": " + q12_ev_err_summary(err))
  }
  if dp_is_blank(ev_rec.issuer().id) ||
    ev_rec.issuer().role != @ev.IssuerRole::BackendLane {
    return Err(
      mal +
      ": ReceiptV2 evidence issuer must have non-empty id and role='backend-lane'",
    )
  }
  let reads = ev_rec.reads()
  if reads.is_empty() {
    return Err(mal + ": ReceiptV2 'reads' array must be non-empty")
  }
  for rd in reads {
    if dp_is_blank(rd.path) || !dp_is_lower_hex_64(rd.sha256) {
      return Err(
        mal +
        ": ReceiptV2 'reads' entries must have non-empty path and 64-hex sha256",
      )
    }
  }
  let exts = ev_rec.extensions()
  let dirty_paths = match
    q12_req_ext_string_array(exts, mal, "x-foreign-contract-dirty-paths") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target_arch = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-target-arch") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let jasminc_version = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-jasminc-version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let jasminc_binary_sha256 = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-jasminc-sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let easycrypt_proof_file = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-proof-file") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let easycrypt_theorem = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-theorem") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let contract_name = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if ev_rec.row() != contract_name {
    return Err(
      mal +
      ": ReceiptV2 row ('" +
      ev_rec.row() +
      "') disagrees with extension x-foreign-contract-id ('" +
      contract_name +
      "')",
    )
  }
  let symbol_name = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-symbol") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let abi_calling_convention = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-abi") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let representation_layout = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-layout") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let alias_discipline = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-alias") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let memory_footprint = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-memory") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let result_contract = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-result") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let contract_digest = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_digest = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-source-digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let artifact_path = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-artifact-path") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let artifact_digest = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-artifact-digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let declaration_path = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-declaration-path") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let declaration_digest = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-declaration-digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let proof_digest = match
    q12_req_ext_string(exts, mal, "x-foreign-contract-proof-digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend_raw = ev_rec.backend()
  Ok({
    schema: ev_rec.schema(),
    receipt_kind: ev_rec.kind().as_str(),
    backend: parse_backend_kind(backend_raw),
    backend_raw,
    verdict: q12_ev_to_verdict(ev_rec.result()),
    claimed_level: q12_ev_to_level(ev_rec.evidence_level()),
    tree_sha: ev_rec.tree(),
    dirty_count: ev_rec.dirty_count(),
    dirty_paths,
    toolchain_digest: ev_rec.toolchain_digest(),
    target_arch,
    jasminc_version,
    jasminc_binary_sha256,
    easycrypt_proof_file,
    easycrypt_theorem,
    contract_name,
    symbol_name,
    contract: {
      abi_calling_convention,
      representation_layout,
      alias_discipline,
      memory_footprint,
      result_contract,
    },
    contract_digest,
    source_digest,
    artifact_path,
    artifact_digest,
    declaration_path,
    declaration_digest,
    proof_digest,
    reads,
    receipt_sha256: ev_rec.receipt_sha256(),
  })
}

///|
/// Independent gate context supplied by the release linker / coordinator when
/// verifying stage-5 EasyCrypt foreign-contract discharge (`Q12-02`, `Q12-03`).
#derive(Eq, @debug.Debug)
pub(all) struct ForeignDischargeGateContext {
  expected_tree_sha : String
  expected_toolchain_digest : String
  expected_target_arch : String
  expected_jasminc_version : String
  expected_jasminc_binary_sha256 : String
  gate_dirty_count : Int
  expected_easycrypt_theorem : String
  expected_source_digest : String
  expected_proof_digest : String
  linked_symbol : LinkedSymbolEvidence?
}

///|
/// Construct the default x86-64 `jasminc 2026.09.1` clean-tree gate context.
pub fn ForeignDischargeGateContext::x86_64_clean(
  expected_tree_sha : String,
  expected_toolchain_digest : String,
  expected_jasminc_binary_sha256 : String,
  expected_easycrypt_theorem? : String = "",
  expected_source_digest? : String = "",
  expected_proof_digest? : String = "",
  linked_symbol? : LinkedSymbolEvidence? = None,
) -> ForeignDischargeGateContext {
  {
    expected_tree_sha,
    expected_toolchain_digest,
    expected_target_arch: JASMIN_LANE_TARGET_ARCH_X86_64,
    expected_jasminc_version: JASMIN_LANE_PINNED_VERSION,
    expected_jasminc_binary_sha256,
    gate_dirty_count: 0,
    expected_easycrypt_theorem,
    expected_source_digest,
    expected_proof_digest,
    linked_symbol,
  }
}

///|
/// Typed fail-closed rejection codes for `discharge_foreign_contract`.
#derive(Eq, @debug.Debug)
pub(all) enum ForeignDischargeRejectionCode {
  MalformedReceipt
  InvalidSeal
  InvalidEnvelope
  InvalidReceiptDigest
  InvalidBackend
  NonProvedVerdict
  ClaimedLevelExceedsL2
  ClaimedLevelBelowL2
  TheoremMismatch
  SourceDigestMismatch
  TreeOidMismatch
  DirtyWorkingTree
  ToolchainDigestMismatch
  InvalidTargetArch
  JasminPinMismatch
  ContractIdentityMismatch
  ContractDigestMismatch
  ContractFieldEmpty
  AbiMismatch
  RepresentationMismatch
  AliasMismatch
  MemoryMismatch
  ResultMismatch
  MissingLinkedDeclaration
  MissingLinkedArtifact
  LinkedContractMismatch
  ForeignArtifactDigestMismatch
  ForeignDeclarationDigestMismatch
  ProofReadsDigestMismatch
  MissingProofInput
}

///|
pub fn ForeignDischargeRejectionCode::to_wire_string(
  self : ForeignDischargeRejectionCode,
) -> String {
  match self {
    MalformedReceipt => "malformed-receipt"
    InvalidSeal => "invalid-seal"
    InvalidEnvelope => "invalid-envelope"
    InvalidReceiptDigest => "invalid-receipt-digest"
    InvalidBackend => "invalid-backend"
    NonProvedVerdict => "non-proved-verdict"
    ClaimedLevelExceedsL2 => "claimed-level-exceeds-l2"
    ClaimedLevelBelowL2 => "claimed-level-below-l2"
    TheoremMismatch => "theorem-mismatch"
    SourceDigestMismatch => "source-digest-mismatch"
    TreeOidMismatch => "tree-oid-mismatch"
    DirtyWorkingTree => "dirty-working-tree"
    ToolchainDigestMismatch => "toolchain-digest-mismatch"
    InvalidTargetArch => "invalid-target-arch"
    JasminPinMismatch => "jasmin-pin-mismatch"
    ContractIdentityMismatch => "contract-identity-mismatch"
    ContractDigestMismatch => "contract-digest-mismatch"
    ContractFieldEmpty => "contract-field-empty"
    AbiMismatch => "abi-mismatch"
    RepresentationMismatch => "representation-mismatch"
    AliasMismatch => "alias-mismatch"
    MemoryMismatch => "memory-mismatch"
    ResultMismatch => "result-mismatch"
    MissingLinkedDeclaration => "missing-linked-declaration"
    MissingLinkedArtifact => "missing-linked-artifact"
    LinkedContractMismatch => "linked-contract-mismatch"
    ForeignArtifactDigestMismatch => "foreign-artifact-digest-mismatch"
    ForeignDeclarationDigestMismatch => "foreign-declaration-digest-mismatch"
    ProofReadsDigestMismatch => "proof-reads-digest-mismatch"
    MissingProofInput => "missing-proof-input"
  }
}

///|
/// Result of evaluating stage-5 EasyCrypt discharge for one `FFIBoundary`.
/// Preserves all verified original evidence identity (tree OID, source digest,
/// exact proof declaration/theorem, proof file, evidence level, receipt digest,
/// toolchain digest, and linked declaration/artifact binding) so downstream Q02
/// bridges never synthesize fresh claims.
#derive(Eq, @debug.Debug)
pub(all) struct ForeignDischargeResult {
  ok : Bool
  verdict : EvidenceVerdict
  status : ForeignContractStatus
  evidence_level : EvidenceLevel
  target_level : EvidenceLevel
  is_release_obligation : Bool
  boundary : FFIBoundary
  receipt_sha256 : String
  verified_tree_sha : String
  verified_source_digest : String
  verified_proof_declaration : String
  verified_proof_file : String
  verified_evidence_level : EvidenceLevel
  verified_toolchain_digest : String
  verified_linked_decl_path : String
  verified_artifact_sha256 : String
  rejection_codes : Array[ForeignDischargeRejectionCode]
  reasons : Array[String]
}

///|
/// Verify a decoded stage-5 EasyCrypt `Receipt` against a declared `FFIBoundary`
/// and an independent `ForeignDischargeGateContext` (`Q12-02`, `Q12-03`).
///
/// Every admission, contract-compatibility, status-transition, and L2-cap
/// decision is governed directly by the dual-prelude proved kernel:
/// - `@proofs.ffi_contract_fields_match`
/// - `@proofs.foreign_contract_discharge_admissible`
/// - `@proofs.foreign_contract_next_status_code`
/// - `@proofs.foreign_contract_discharged_level_rank`
pub fn discharge_foreign_contract(
  boundary : FFIBoundary,
  receipt : EasyCryptDischargeReceipt,
  gate_ctx : ForeignDischargeGateContext,
) -> ForeignDischargeResult {
  let codes : Array[ForeignDischargeRejectionCode] = []
  let reasons : Array[String] = []
  let mut envelope_and_digest_ok = true

  // 1. Receipt envelope, L2 cap, proof metadata, and SHA-256 verification
  if receipt.schema != Q04_EVIDENCE_SCHEMA_V2 {
    envelope_and_digest_ok = false
    codes.push(InvalidEnvelope)
    reasons.push(
      "Q12-02: receipt schema must be '" +
      Q04_EVIDENCE_SCHEMA_V2 +
      "' (got '" +
      receipt.schema +
      "')",
    )
  }
  if receipt.receipt_kind != EASYCRYPT_DISCHARGE_RECEIPT_KIND {
    envelope_and_digest_ok = false
    codes.push(InvalidEnvelope)
    reasons.push(
      "Q12-02: foreign discharge receipt must have receipt_kind='evidence' (got '" +
      receipt.receipt_kind +
      "')",
    )
  }
  if receipt.claimed_level == L3 {
    envelope_and_digest_ok = false
    codes.push(ClaimedLevelExceedsL2)
    reasons.push(
      "Q12-02: EasyCrypt foreign discharge caps strictly at L2 (claimed L3 rejected)",
    )
  } else if receipt.claimed_level != L2 {
    envelope_and_digest_ok = false
    codes.push(ClaimedLevelBelowL2)
    reasons.push(
      "Q12-02: EasyCrypt foreign discharge requires exact L2 input (got '" +
      receipt.claimed_level.to_wire_string() +
      "'; lower-level evidence is never promoted to L2)",
    )
  }
  let proof_file_ok = !dp_is_blank(receipt.easycrypt_proof_file)
  if !proof_file_ok {
    envelope_and_digest_ok = false
    codes.push(InvalidEnvelope)
    reasons.push(
      "Q12-02: EasyCrypt discharge receipt must name non-empty easycrypt_proof_file",
    )
  }
  let theorem_matches = !dp_is_blank(gate_ctx.expected_easycrypt_theorem) &&
    !dp_is_blank(receipt.easycrypt_theorem) &&
    receipt.easycrypt_theorem == gate_ctx.expected_easycrypt_theorem
  if !theorem_matches {
    envelope_and_digest_ok = false
    codes.push(TheoremMismatch)
    reasons.push(
      "Q12-02: EasyCrypt theorem mismatch (expected='" +
      gate_ctx.expected_easycrypt_theorem +
      "', receipt='" +
      receipt.easycrypt_theorem +
      "')",
    )
  }
  let source_digest_matches = dp_is_lower_hex_64(gate_ctx.expected_source_digest) &&
    dp_is_lower_hex_64(receipt.source_digest) &&
    receipt.source_digest == gate_ctx.expected_source_digest
  if !source_digest_matches {
    envelope_and_digest_ok = false
    codes.push(SourceDigestMismatch)
    reasons.push(
      "Q12-02: EasyCrypt receipt source_digest mismatch (expected='" +
      gate_ctx.expected_source_digest +
      "', receipt='" +
      receipt.source_digest +
      "')",
    )
  }
  // W2-05: Verify proof input file bytes on the selected tree match receipt proof_digest AND reads entry!
  let mut proof_input_ok = true
  if !dp_is_lower_hex_64(gate_ctx.expected_proof_digest) {
    proof_input_ok = false
    envelope_and_digest_ok = false
    codes.push(MissingProofInput)
    reasons.push(
      "W2-05: missing actual EasyCrypt proof input file digest on selected tree for '" +
      receipt.easycrypt_proof_file +
      "'",
    )
  } else {
    if !dp_is_lower_hex_64(receipt.proof_digest) ||
      receipt.proof_digest != gate_ctx.expected_proof_digest {
      proof_input_ok = false
      envelope_and_digest_ok = false
      if !codes.contains(ProofReadsDigestMismatch) {
        codes.push(ProofReadsDigestMismatch)
      }
      reasons.push(
        "W2-05: EasyCrypt receipt x-foreign-contract-proof-digest mismatch (expected='" +
        gate_ctx.expected_proof_digest +
        "', receipt='" +
        receipt.proof_digest +
        "')",
      )
    }
    let mut proof_read_matched = false
    let mut proof_read_conflict = false
    for rd in receipt.reads {
      if rd.path == receipt.easycrypt_proof_file {
        if rd.sha256 == gate_ctx.expected_proof_digest {
          proof_read_matched = true
        } else {
          proof_read_conflict = true
        }
      }
    }
    if !proof_read_matched || proof_read_conflict {
      proof_input_ok = false
      envelope_and_digest_ok = false
      if !codes.contains(ProofReadsDigestMismatch) {
        codes.push(ProofReadsDigestMismatch)
      }
      reasons.push(
        "W2-05: EasyCrypt receipt reads[] omits or mismatches actual proof file '" +
        receipt.easycrypt_proof_file +
        "' digest '" +
        gate_ctx.expected_proof_digest +
        "'",
      )
    }
  }
  let recomputed_receipt_sha = compute_easycrypt_discharge_receipt_sha256(
    receipt,
  )
  if !dp_is_lower_hex_64(receipt.receipt_sha256) ||
     receipt.receipt_sha256 != recomputed_receipt_sha {
    envelope_and_digest_ok = false
    codes.push(InvalidReceiptDigest)
    reasons.push(
      "Q12-02: EasyCrypt receipt_sha256 mismatch (claimed='" +
      receipt.receipt_sha256 +
      "', computed='" +
      recomputed_receipt_sha +
      "')",
    )
  }

  // Contract identity & canonical contract digest verification
  if dp_is_blank(boundary.contract_name) ||
     dp_is_blank(boundary.symbol_name) ||
     receipt.contract_name != boundary.contract_name ||
     receipt.symbol_name != boundary.symbol_name {
    envelope_and_digest_ok = false
    codes.push(ContractIdentityMismatch)
    reasons.push(
      "Q12-02: receipt contract/symbol ('" +
      receipt.contract_name +
      "' / '" +
      receipt.symbol_name +
      "') does not match declared FFIBoundary ('" +
      boundary.contract_name +
      "' / '" +
      boundary.symbol_name +
      "')",
    )
  }
  let expected_boundary_digest = compute_foreign_contract_digest(
    boundary.contract_name, boundary.symbol_name, boundary.target_arch,
    boundary.contract,
  )
  let computed_receipt_contract_digest = compute_foreign_contract_digest(
    receipt.contract_name, receipt.symbol_name, receipt.target_arch,
    receipt.contract,
  )
  if !dp_is_lower_hex_64(boundary.contract_digest) ||
     boundary.contract_digest != expected_boundary_digest ||
     !dp_is_lower_hex_64(receipt.contract_digest) ||
     receipt.contract_digest != expected_boundary_digest ||
     receipt.contract_digest != computed_receipt_contract_digest {
    envelope_and_digest_ok = false
    codes.push(ContractDigestMismatch)
    reasons.push(
      "Q12-02: contract_digest mismatch (boundary='" +
      boundary.contract_digest +
      "', expected='" +
      expected_boundary_digest +
      "', receipt='" +
      receipt.contract_digest +
      "')",
    )
  }

  // 2. Exact Backend::EasyCrypt check (Q12-02)
  let raw_lower = receipt.backend_raw.trim().to_owned().to_lower()
  let backend_is_easycrypt = receipt.backend == EasyCrypt &&
    (raw_lower == "easycrypt" || raw_lower == "jasmin2ec")
  if !backend_is_easycrypt {
    codes.push(InvalidBackend)
    reasons.push(
      "Q12-02: foreign contract discharge requires Backend::EasyCrypt (got '" +
      receipt.backend_raw +
      "')",
    )
  }

  // 3. Exact `proved` verdict check (Q12-02)
  let verdict_code = evidence_verdict_to_code(receipt.verdict)
  if verdict_code != 0 {
    codes.push(NonProvedVerdict)
    reasons.push(
      "Q12-02: EasyCrypt foreign contract discharge requires verdict 'proved' (got '" +
      receipt.verdict.to_wire_string() +
      "')",
    )
  }

  // 4. Independent same-tree OID check (Q12-02)
  let same_tree_oid = t08_is_valid_tree_oid(gate_ctx.expected_tree_sha) &&
    t08_is_valid_tree_oid(receipt.tree_sha) &&
    receipt.tree_sha == gate_ctx.expected_tree_sha
  if !same_tree_oid {
    codes.push(TreeOidMismatch)
    reasons.push(
      "Q12-02: EasyCrypt receipt tree OID mismatch (expected='" +
      gate_ctx.expected_tree_sha +
      "', receipt='" +
      receipt.tree_sha +
      "')",
    )
  }

  // 5. Clean working tree check (Q12-02): dirty_count == 0 and empty dirty_paths
  let effective_dirty = if receipt.dirty_count < 0 || gate_ctx.gate_dirty_count < 0 {
    1
  } else {
    receipt.dirty_count + receipt.dirty_paths.length() + gate_ctx.gate_dirty_count
  }
  if effective_dirty > 0 {
    codes.push(DirtyWorkingTree)
    reasons.push(
      "Q12-02: dirty working tree rejected for EasyCrypt discharge (receipt.dirty_count=" +
      receipt.dirty_count.to_string() +
      ", dirty_paths=" +
      receipt.dirty_paths.length().to_string() +
      ", gate_dirty_count=" +
      gate_ctx.gate_dirty_count.to_string() +
      ")",
    )
  }

  // 6. Pinned ToolchainDigest + x86-64 jasminc 2026.09.1 binary sha256 check (Q12-02)
  let mut toolchain_and_jasmin_pin_ok = true
  if !t08_is_valid_toolchain_digest(gate_ctx.expected_toolchain_digest) ||
     !t08_is_valid_toolchain_digest(receipt.toolchain_digest) ||
     receipt.toolchain_digest != gate_ctx.expected_toolchain_digest {
    toolchain_and_jasmin_pin_ok = false
    codes.push(ToolchainDigestMismatch)
    reasons.push(
      "Q12-02: ToolchainDigest mismatch or unpinned NEEDS-RUN (expected='" +
      gate_ctx.expected_toolchain_digest +
      "', receipt='" +
      receipt.toolchain_digest +
      "')",
    )
  }
  if gate_ctx.expected_target_arch != JASMIN_LANE_TARGET_ARCH_X86_64 ||
     boundary.target_arch != JASMIN_LANE_TARGET_ARCH_X86_64 ||
     receipt.target_arch != JASMIN_LANE_TARGET_ARCH_X86_64 {
    toolchain_and_jasmin_pin_ok = false
    codes.push(InvalidTargetArch)
    reasons.push(
      "Q12-02: EasyCrypt L2 foreign discharge requires target_arch='x86-64' (boundary='" +
      boundary.target_arch +
      "', receipt='" +
      receipt.target_arch +
      "', gate='" +
      gate_ctx.expected_target_arch +
      "')",
    )
  }
  if gate_ctx.expected_jasminc_version != JASMIN_LANE_PINNED_VERSION ||
     receipt.jasminc_version != JASMIN_LANE_PINNED_VERSION ||
     !dp_is_lower_hex_64(gate_ctx.expected_jasminc_binary_sha256) ||
     !dp_is_lower_hex_64(receipt.jasminc_binary_sha256) ||
     receipt.jasminc_binary_sha256 != gate_ctx.expected_jasminc_binary_sha256 {
    toolchain_and_jasmin_pin_ok = false
    codes.push(JasminPinMismatch)
    reasons.push(
      "Q12-02: x86-64 jasminc 2026.09.1 binary sha256 pin mismatch (expected=" +
      gate_ctx.expected_jasminc_version +
      ":" +
      gate_ctx.expected_jasminc_binary_sha256 +
      ", receipt=" +
      receipt.jasminc_version +
      ":" +
      receipt.jasminc_binary_sha256 +
      ")",
    )
  }

  // 7. Five-field contract compatibility check (Q12-03):
  //    ABI, representation, pointer-alias, memory-footprint, and result contract.
  let abi_nonempty = !dp_is_blank(boundary.contract.abi_calling_convention) &&
    !dp_is_blank(receipt.contract.abi_calling_convention)
  let rep_nonempty = !dp_is_blank(boundary.contract.representation_layout) &&
    !dp_is_blank(receipt.contract.representation_layout)
  let alias_nonempty = !dp_is_blank(boundary.contract.alias_discipline) &&
    !dp_is_blank(receipt.contract.alias_discipline)
  let mem_nonempty = !dp_is_blank(boundary.contract.memory_footprint) &&
    !dp_is_blank(receipt.contract.memory_footprint)
  let res_nonempty = !dp_is_blank(boundary.contract.result_contract) &&
    !dp_is_blank(receipt.contract.result_contract)

  let abi_matches = abi_nonempty &&
    boundary.contract.abi_calling_convention ==
    receipt.contract.abi_calling_convention
  let representation_matches = rep_nonempty &&
    boundary.contract.representation_layout ==
    receipt.contract.representation_layout
  let alias_matches = alias_nonempty &&
    boundary.contract.alias_discipline == receipt.contract.alias_discipline
  let memory_matches = mem_nonempty &&
    boundary.contract.memory_footprint == receipt.contract.memory_footprint
  let result_matches = res_nonempty &&
    boundary.contract.result_contract == receipt.contract.result_contract

  let fields_ok = @proofs.ffi_contract_fields_match(
    abi_matches, representation_matches, alias_matches, memory_matches, result_matches,
  )
  if !fields_ok {
    if !abi_nonempty || !rep_nonempty || !alias_nonempty || !mem_nonempty || !res_nonempty {
      codes.push(ContractFieldEmpty)
    }
    if !abi_matches {
      codes.push(AbiMismatch)
      reasons.push(
        "Q12-03: ABI calling convention contract mismatch (boundary='" +
        boundary.contract.abi_calling_convention +
        "', receipt='" +
        receipt.contract.abi_calling_convention +
        "')",
      )
    }
    if !representation_matches {
      codes.push(RepresentationMismatch)
      reasons.push(
        "Q12-03: data representation layout contract mismatch (boundary='" +
        boundary.contract.representation_layout +
        "', receipt='" +
        receipt.contract.representation_layout +
        "')",
      )
    }
    if !alias_matches {
      codes.push(AliasMismatch)
      reasons.push(
        "Q12-03: pointer aliasing discipline contract mismatch (boundary='" +
        boundary.contract.alias_discipline +
        "', receipt='" +
        receipt.contract.alias_discipline +
        "')",
      )
    }
    if !memory_matches {
      codes.push(MemoryMismatch)
      reasons.push(
        "Q12-03: memory read/write footprint contract mismatch (boundary='" +
        boundary.contract.memory_footprint +
        "', receipt='" +
        receipt.contract.memory_footprint +
        "')",
      )
    }
    if !result_matches {
      codes.push(ResultMismatch)
      reasons.push(
        "Q12-03: result/postcondition contract mismatch (boundary='" +
        boundary.contract.result_contract +
        "', receipt='" +
        receipt.contract.result_contract +
        "')",
      )
    }
  }

  // 7b. Linked MoonBit extern declaration AND linked .jazz/C artifact binding (W2-05):
  //     Discharge MUST NEVER succeed from manifest + receipt alone without inspecting
  //     the actual linked declaration & artifact!
  let mut linked_ok = false
  let mut verified_decl_path = ""
  let mut verified_art_sha = ""
  match gate_ctx.linked_symbol {
    None => {
      codes.push(MissingLinkedDeclaration)
      codes.push(MissingLinkedArtifact)
      reasons.push(
        "W2-05: foreign contract discharge requires an inspected linked MoonBit extern declaration AND linked .jazz/C artifact (manifest + receipt alone is rejected)",
      )
    }
    Some(ev) => {
      let has_decl = !dp_is_blank(ev.moonbit_decl.moonbit_decl) &&
        !dp_is_blank(ev.moonbit_decl.symbol_name)
      let has_art = !dp_is_blank(ev.artifact.symbol_name) &&
        dp_is_lower_hex_64(ev.artifact.artifact_sha256)
      if !has_decl {
        codes.push(MissingLinkedDeclaration)
        reasons.push("W2-05: missing linked MoonBit extern declaration")
      }
      if !has_art {
        codes.push(MissingLinkedArtifact)
        reasons.push("W2-05: missing linked .jazz/C artifact symbol")
      }
      let contract_ann_ok = match ev.moonbit_decl.foreign_contract_name {
        Some(cn) => cn.trim().to_owned() == boundary.contract_name
        None => false
      }
      if !contract_ann_ok {
        codes.push(LinkedContractMismatch)
        reasons.push(
          "W2-05: linked MoonBit extern '" +
          ev.moonbit_decl.moonbit_decl +
          "' is missing or mismatched @foreign-contract annotation for '" +
          boundary.contract_name +
          "'",
        )
      }
      let (d_sym, d_abi, d_lay, d_mem, d_ret, d_codes, d_reasons) = verify_moonbit_decl_contract(
        ev.moonbit_decl, boundary,
      )
      for c in d_codes {
        if !codes.contains(c) {
          codes.push(c)
        }
      }
      for msg in d_reasons {
        reasons.push(msg)
      }
      let (a_sym, a_abi, a_lay, a_mem, a_ret, a_codes, a_reasons) = verify_linked_artifact_contract(
        ev.artifact, boundary,
      )
      for c in a_codes {
        if !codes.contains(c) {
          codes.push(c)
        }
      }
      for msg in a_reasons {
        reasons.push(msg)
      }
      let cross_arity_ok = ev.moonbit_decl.params.length() ==
        ev.artifact.params.length()
      if !cross_arity_ok {
        if !codes.contains(RepresentationMismatch) {
          codes.push(RepresentationMismatch)
        }
        reasons.push(
          "W2-05: MoonBit extern parameter count (" +
          ev.moonbit_decl.params.length().to_string() +
          ") disagrees with linked artifact parameter count (" +
          ev.artifact.params.length().to_string() +
          ")",
        )
      }
      // W2-05: Compare ACTUAL hashed linked artifact bytes AND ACTUAL hashed declaration bytes
      // against receipt-bound typed extensions AND receipt reads[] entries!
      let mut art_bytes_bound = dp_is_lower_hex_64(receipt.artifact_digest) &&
        dp_is_lower_hex_64(ev.artifact.artifact_sha256) &&
        receipt.artifact_digest == ev.artifact.artifact_sha256
      if !art_bytes_bound {
        codes.push(ForeignArtifactDigestMismatch)
        reasons.push(
          "W2-05: linked artifact byte digest '" +
          ev.artifact.artifact_sha256 +
          "' does not match receipt x-foreign-contract-artifact-digest '" +
          receipt.artifact_digest +
          "' (same-signature implementation change rejected)",
        )
      }
      let mut art_read_matched = false
      let mut art_read_conflict = false
      for rd in receipt.reads {
        let path_matches = rd.path == receipt.artifact_path ||
          rd.path == boundary.jasmin_source ||
          rd.path == ev.artifact.artifact_path ||
          ev.artifact.artifact_path.has_suffix("/" + rd.path)
        if path_matches {
          if rd.sha256 == ev.artifact.artifact_sha256 {
            art_read_matched = true
          } else {
            art_read_conflict = true
          }
        }
      }
      if !art_read_matched || art_read_conflict {
        art_bytes_bound = false
        if !codes.contains(ProofReadsDigestMismatch) {
          codes.push(ProofReadsDigestMismatch)
        }
        reasons.push(
          "W2-05: EasyCrypt receipt reads[] omits or mismatches linked artifact digest '" +
          ev.artifact.artifact_sha256 +
          "'",
        )
      }
      let mut decl_bytes_bound = dp_is_lower_hex_64(ev.moonbit_decl.source_sha256) &&
        dp_is_lower_hex_64(receipt.declaration_digest) &&
        receipt.declaration_digest == ev.moonbit_decl.source_sha256 &&
        receipt.source_digest == ev.moonbit_decl.source_sha256 &&
        gate_ctx.expected_source_digest == ev.moonbit_decl.source_sha256
      if !decl_bytes_bound {
        codes.push(ForeignDeclarationDigestMismatch)
        reasons.push(
          "W2-05: linked declaration byte digest '" +
          ev.moonbit_decl.source_sha256 +
          "' does not match receipt declaration/source digests ('" +
          receipt.declaration_digest +
          "' / '" +
          receipt.source_digest +
          "')",
        )
      }
      let mut decl_read_matched = false
      let mut decl_read_conflict = false
      for rd in receipt.reads {
        let path_matches = rd.path == receipt.declaration_path ||
          rd.path == ev.moonbit_decl.source_path ||
          ev.moonbit_decl.source_path.has_suffix("/" + rd.path)
        if path_matches {
          if rd.sha256 == ev.moonbit_decl.source_sha256 {
            decl_read_matched = true
          } else {
            decl_read_conflict = true
          }
        }
      }
      if !decl_read_matched || decl_read_conflict {
        decl_bytes_bound = false
        if !codes.contains(ProofReadsDigestMismatch) {
          codes.push(ProofReadsDigestMismatch)
        }
        reasons.push(
          "W2-05: EasyCrypt receipt reads[] omits or mismatches linked declaration digest '" +
          ev.moonbit_decl.source_sha256 +
          "'",
        )
      }
      let linked_admissible = @proofs.foreign_linked_symbol_binding_admissible(
        has_decl && contract_ann_ok && decl_bytes_bound,
        has_art && art_bytes_bound && proof_input_ok,
        d_sym && a_sym && ev.moonbit_decl.symbol_name == receipt.symbol_name && ev.artifact.symbol_name == receipt.symbol_name,
        d_abi && a_abi,
        d_lay && a_lay && cross_arity_ok,
        d_mem && a_mem,
        d_ret && a_ret,
      )
      if !linked_admissible && !codes.contains(LinkedContractMismatch) {
        codes.push(LinkedContractMismatch)
      }
      linked_ok = linked_admissible
      if linked_admissible {
        verified_decl_path = ev.moonbit_decl.source_path
        verified_art_sha = ev.artifact.artifact_sha256
      }
    }
  }

  // 8. Final kernel-governed admission, identity check, linked-symbol check, state transition, and L2 level cap
  let base_ok = @proofs.foreign_contract_discharge_admissible(
    envelope_and_digest_ok && linked_ok,
    backend_is_easycrypt,
    verdict_code,
    same_tree_oid,
    effective_dirty,
    toolchain_and_jasmin_pin_ok,
    abi_matches,
    representation_matches,
    alias_matches,
    memory_matches,
    result_matches,
  )
  let metadata_present = proof_file_ok &&
    dp_is_lower_hex_64(receipt.receipt_sha256) &&
    t08_is_valid_toolchain_digest(receipt.toolchain_digest) &&
    linked_ok
  let ok = @proofs.foreign_contract_identity_admissible(
    base_ok,
    receipt.claimed_level.to_rank(),
    same_tree_oid,
    source_digest_matches,
    theorem_matches,
    metadata_present,
  )
  let next_status = ForeignContractStatus::from_code(
    @proofs.foreign_contract_next_status_code(ok),
  )
  let next_level = EvidenceLevel::from_rank(
    @proofs.foreign_contract_discharged_level_rank(ok),
  )
  let updated_boundary : FFIBoundary = {
    ..boundary,
    status: next_status,
    is_release_obligation: ok,
  }
  {
    ok,
    verdict: if ok { Proved } else { Failed },
    status: next_status,
    evidence_level: next_level,
    target_level: L2,
    is_release_obligation: ok,
    boundary: updated_boundary,
    receipt_sha256: receipt.receipt_sha256,
    verified_tree_sha: if ok { receipt.tree_sha } else { "" },
    verified_source_digest: if ok { receipt.source_digest } else { "" },
    verified_proof_declaration: if ok { receipt.easycrypt_theorem } else { "" },
    verified_proof_file: if ok { receipt.easycrypt_proof_file } else { "" },
    verified_evidence_level: if ok { receipt.claimed_level } else { L0 },
    verified_toolchain_digest: if ok { receipt.toolchain_digest } else { "" },
    verified_linked_decl_path: if ok { verified_decl_path } else { "" },
    verified_artifact_sha256: if ok { verified_art_sha } else { "" },
    rejection_codes: codes,
    reasons,
  }
}

///|
/// Decode raw `EasyCryptDischargeReceipt` JSON bytes and execute
/// `discharge_foreign_contract` fail-closed (`Q12-02`, `Q12-03`).
pub fn discharge_foreign_contract_from_json(
  boundary : FFIBoundary,
  raw_receipt_json : String,
  gate_ctx : ForeignDischargeGateContext,
) -> ForeignDischargeResult {
  match decode_easycrypt_discharge_receipt_json(raw_receipt_json) {
    Ok(rec) => discharge_foreign_contract(boundary, rec, gate_ctx)
    Err(err) => {
      let next_status = ForeignContractStatus::from_code(
        @proofs.foreign_contract_next_status_code(false),
      )
      let next_level = EvidenceLevel::from_rank(
        @proofs.foreign_contract_discharged_level_rank(false),
      )
      let rej_codes : Array[ForeignDischargeRejectionCode] = if err.contains(
          "[invalid-seal]",
        ) ||
        err.contains("SHA-256") {
        [InvalidSeal, InvalidReceiptDigest]
      } else {
        [MalformedReceipt]
      }
      {
        ok: false,
        verdict: Failed,
        status: next_status,
        evidence_level: next_level,
        target_level: L2,
        is_release_obligation: false,
        boundary: { ..boundary, status: next_status, is_release_obligation: false },
        receipt_sha256: "",
        verified_tree_sha: "",
        verified_source_digest: "",
        verified_proof_declaration: "",
        verified_proof_file: "",
        verified_evidence_level: L0,
        verified_toolchain_digest: "",
        verified_linked_decl_path: "",
        verified_artifact_sha256: "",
        rejection_codes: rej_codes,
        reasons: [err],
      }
    }
  }
}

///|
/// Map a `ForeignDischargeResult` into a `Q02RowInput` (`ImplementationScope`,
/// `BackendKind::EasyCrypt`, `target_level = L2`) by consuming ONLY the
/// preserved verified original evidence inside `res` and independently comparing
/// it against the caller's current `(current_tree_sha, current_source_digest,
/// expected_theorem)` (`Q02-15`, `Q02-36`, `Q11-16`, `Q12-02`, `W2-04`).
///
/// NEVER synthesizes a fresh receipt from caller-supplied tree/source digests
/// or substitutes the FFI symbol name for the verified EasyCrypt theorem.
pub fn foreign_contract_to_q02_row(
  res : ForeignDischargeResult,
  current_tree_sha : String,
  current_source_digest : String,
  expected_theorem : String,
) -> Q02RowInput {
  let base = Q02RowInput::formal(
    res.boundary.contract_name,
    ImplementationScope,
    EasyCrypt,
  )
  let same_tree = t08_is_valid_tree_oid(res.verified_tree_sha) &&
    t08_is_valid_tree_oid(current_tree_sha) &&
    res.verified_tree_sha == current_tree_sha
  let same_source = dp_is_lower_hex_64(res.verified_source_digest) &&
    dp_is_lower_hex_64(current_source_digest) &&
    res.verified_source_digest == current_source_digest
  let same_theorem = !dp_is_blank(expected_theorem) &&
    !dp_is_blank(res.verified_proof_declaration) &&
    res.verified_proof_declaration == expected_theorem
  let metadata_ok = !dp_is_blank(res.verified_proof_file) &&
    dp_is_lower_hex_64(res.receipt_sha256) &&
    t08_is_valid_toolchain_digest(res.verified_toolchain_digest)
  let base_discharged = res.ok &&
    res.status == DischargedL2 &&
    res.verdict == Proved &&
    res.evidence_level == L2
  let identity_ok = @proofs.foreign_contract_identity_admissible(
    base_discharged,
    res.verified_evidence_level.to_rank(),
    same_tree,
    same_source,
    same_theorem,
    metadata_ok,
  )
  if identity_ok {
    {
      ..base,
      written_status: "stubbed",
      has_any_binding: true,
      missing_required_binding: false,
      declared_proof_target: expected_theorem,
      receipt: Some({
        ..Q02EvidenceReceipt::default(
          EasyCrypt,
          res.verdict,
          res.verified_tree_sha,
          res.verified_source_digest,
        ),
        claimed_level: Some(res.verified_evidence_level),
        declaration_name: res.verified_proof_declaration,
      }),
      current_tree_sha,
      current_source_digest,
      target_level: L2,
      pack_floor: L2,
    }
  } else {
    {
      ..base,
      written_status: "open",
      has_any_binding: false,
      missing_required_binding: false,
      declared_proof_target: expected_theorem,
      receipt: None,
      current_tree_sha,
      current_source_digest,
      target_level: L2,
      pack_floor: L0,
    }
  }
}

///|
/// Serialize an `FFISourceCheckReport` to JSON for CLI/machine consumers (`Q12-01`).
pub fn encode_ffi_source_check_report_json(
  manifest : FFIBoundaryManifest,
  report : FFISourceCheckReport,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"schema\":")
  sb.write_string(t08_json_escape(manifest.schema))
  sb.write_string(",\"manifest_name\":")
  sb.write_string(t08_json_escape(manifest.manifest_name))
  sb.write_string(",\"boundary_count\":")
  sb.write_string(manifest.boundaries.length().to_string())
  sb.write_string(",\"ok\":")
  sb.write_string(if report.ok { "true" } else { "false" })
  sb.write_string(",\"verdict\":")
  sb.write_string(t08_json_escape(report.verdict.to_wire_string()))
  sb.write_string(",\"decl_count\":")
  sb.write_string(report.decl_count.to_string())
  sb.write_string(",\"bound_count\":")
  sb.write_string(report.bound_count.to_string())
  sb.write_string(",\"rejected_count\":")
  sb.write_string(report.rejected_count.to_string())
  sb.write_string(",\"bindings\":[")
  for i = 0; i < report.results.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let r = report.results[i]
    sb.write_string("{\"source_path\":")
    sb.write_string(t08_json_escape(r.source_path))
    sb.write_string(",\"line_no\":")
    sb.write_string(r.line_no.to_string())
    sb.write_string(",\"moonbit_decl\":")
    sb.write_string(t08_json_escape(r.moonbit_decl))
    sb.write_string(",\"symbol_name\":")
    sb.write_string(t08_json_escape(r.symbol_name))
    sb.write_string(",\"contract_name\":")
    sb.write_string(t08_json_escape(r.contract_name))
    sb.write_string(",\"ok\":")
    sb.write_string(if r.ok { "true" } else { "false" })
    sb.write_string(",\"verdict\":")
    sb.write_string(t08_json_escape(r.verdict.to_wire_string()))
    sb.write_char('}')
  }
  sb.write_string("],\"reasons\":[")
  for i = 0; i < report.reasons.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(report.reasons[i]))
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Serialize a `ForeignDischargeResult` to JSON for CLI/machine consumers (`Q12-02`, `Q12-03`).
pub fn encode_foreign_discharge_result_json(
  res : ForeignDischargeResult,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"ok\":")
  sb.write_string(if res.ok { "true" } else { "false" })
  sb.write_string(",\"verdict\":")
  sb.write_string(t08_json_escape(res.verdict.to_wire_string()))
  sb.write_string(",\"status\":")
  sb.write_string(t08_json_escape(res.status.to_wire_string()))
  sb.write_string(",\"evidence_level\":")
  sb.write_string(t08_json_escape(res.evidence_level.to_wire_string()))
  sb.write_string(",\"level\":")
  sb.write_string(t08_json_escape(res.evidence_level.to_wire_string()))
  sb.write_string(",\"target_level\":")
  sb.write_string(t08_json_escape(res.target_level.to_wire_string()))
  sb.write_string(",\"is_release_obligation\":")
  sb.write_string(if res.is_release_obligation { "true" } else { "false" })
  sb.write_string(",\"contract_name\":")
  sb.write_string(t08_json_escape(res.boundary.contract_name))
  sb.write_string(",\"symbol_name\":")
  sb.write_string(t08_json_escape(res.boundary.symbol_name))
  sb.write_string(",\"contract_digest\":")
  sb.write_string(t08_json_escape(res.boundary.contract_digest))
  sb.write_string(",\"receipt_sha256\":")
  sb.write_string(t08_json_escape(res.receipt_sha256))
  sb.write_string(",\"verified_tree_sha\":")
  sb.write_string(t08_json_escape(res.verified_tree_sha))
  sb.write_string(",\"verified_source_digest\":")
  sb.write_string(t08_json_escape(res.verified_source_digest))
  sb.write_string(",\"verified_proof_declaration\":")
  sb.write_string(t08_json_escape(res.verified_proof_declaration))
  sb.write_string(",\"verified_proof_file\":")
  sb.write_string(t08_json_escape(res.verified_proof_file))
  sb.write_string(",\"verified_evidence_level\":")
  sb.write_string(t08_json_escape(res.verified_evidence_level.to_wire_string()))
  sb.write_string(",\"verified_toolchain_digest\":")
  sb.write_string(t08_json_escape(res.verified_toolchain_digest))
  sb.write_string(",\"verified_linked_decl_path\":")
  sb.write_string(t08_json_escape(res.verified_linked_decl_path))
  sb.write_string(",\"verified_artifact_sha256\":")
  sb.write_string(t08_json_escape(res.verified_artifact_sha256))
  sb.write_string(",\"discharged\":")
  sb.write_string(if res.ok && res.status == DischargedL2 { "true" } else { "false" })
  sb.write_string(",\"rejection_codes\":[")
  for i = 0; i < res.rejection_codes.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(res.rejection_codes[i].to_wire_string()))
  }
  sb.write_string("],\"reasons\":[")
  for i = 0; i < res.reasons.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(res.reasons[i]))
  }
  sb.write_string("]}")
  sb.to_string()
}
