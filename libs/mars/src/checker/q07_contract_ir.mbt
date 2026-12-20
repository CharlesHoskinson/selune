///|
/// Silverfire v1.0.0 Q07 Host Language Adapters & Language-Neutral Contract Row IR
/// (`hoskinson/agentic_mars/src/checker/q07_contract_ir.mbt`, `Q07-01`..`Q07-09`).
///
/// Byte-compatible with `hoskinson/formal_bridge/contract_ir.mbt` (identical
/// length-prefixed SHA-256 digests and `silverfire-contract-ir/1` JSON schema).
/// Every admission, projection, translation, and caller-binding decision is
/// governed directly by the dual-prelude `moon prove` kernel in
/// `hoskinson/agentic_mars/src/checker/proofs/q07_kernel.mbt` (WD-SF-007, WD-SF-008).

///|
pub const Q07_CONTRACT_ROW_IR_SCHEMA_V1 : String = "silverfire-contract-ir/1"

///|
pub const Q07_CONTRACT_ROW_IR_FORMAT_V1 : String = "silverfire-contract-row-ir/1"

///|
pub const Q07_PROVER_GOAL_SCHEMA_V1 : String = "silverfire-prover-goal/1"

///|
pub const Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST : String = "interface_digest"

///|
#derive(Eq, @debug.Debug)
pub(all) enum Q07ProverBackendKind {
  Q07ProverLean4
  Q07ProverMoonProve
  Q07ProverEasyCrypt
  Q07ProverQuint
  Q07ProverVeil
  Q07ProverMars
  Q07ProverCbmc
}

///|
pub fn Q07ProverBackendKind::as_str(self : Q07ProverBackendKind) -> String {
  match self {
    Q07ProverLean4 => "lean4"
    Q07ProverMoonProve => "moon_prove"
    Q07ProverEasyCrypt => "easycrypt"
    Q07ProverQuint => "quint"
    Q07ProverVeil => "veil"
    Q07ProverMars => "mars"
    Q07ProverCbmc => "cbmc"
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum Q07ContractIrError {
  WhymlContractRowForbidden(String)
  InvalidSchema(String)
  MissingIdentityField(String)
  MissingSemanticField(String)
  InvalidDigestFormat(String)
  ContractDigestMismatch(expected~ : String, actual~ : String)
  UnprojectedRawProverOutput(String)
  MissingTranslationCheck(String)
  TranslationCheckFailed(String)
  BodyDigestBindingForbidden(String)
  UnboundNameOnlyReference(String)
  CallerBindingMismatch(String)
  AdapterNotRegistered(String)
  DuplicateLanguageAdapter(String)
  AdapterParseError(String)
  InvalidJsonPayload(String)
  DirectLanguageCoupling(String)
  MissingReleaseAdapter(String)
  ControlPlaneViolation(String)
}

///|
pub fn Q07ContractIrError::code(self : Q07ContractIrError) -> String {
  match self {
    WhymlContractRowForbidden(_) => "whyml-contract-row-forbidden"
    InvalidSchema(_) => "invalid-schema"
    MissingIdentityField(_) => "missing-identity-field"
    MissingSemanticField(_) => "missing-semantic-field"
    InvalidDigestFormat(_) => "invalid-digest-format"
    ContractDigestMismatch(..) => "contract-digest-mismatch"
    UnprojectedRawProverOutput(_) => "unprojected-raw-prover-output"
    MissingTranslationCheck(_) => "missing-translation-check"
    TranslationCheckFailed(_) => "translation-check-failed"
    BodyDigestBindingForbidden(_) => "body-digest-binding-forbidden"
    UnboundNameOnlyReference(_) => "unbound-name-only-reference"
    CallerBindingMismatch(_) => "caller-binding-mismatch"
    AdapterNotRegistered(_) => "adapter-not-registered"
    DuplicateLanguageAdapter(_) => "duplicate-language-adapter"
    AdapterParseError(_) => "adapter-parse-error"
    InvalidJsonPayload(_) => "invalid-json-payload"
    DirectLanguageCoupling(_) => "direct-language-coupling"
    MissingReleaseAdapter(_) => "missing-release-adapter"
    ControlPlaneViolation(_) => "control-plane-violation"
  }
}

///|
pub fn Q07ContractIrError::to_string(self : Q07ContractIrError) -> String {
  match self {
    WhymlContractRowForbidden(m) => "whyml-contract-row-forbidden: " + m
    InvalidSchema(m) => "invalid-schema: " + m
    MissingIdentityField(m) => "missing-identity-field: " + m
    MissingSemanticField(m) => "missing-semantic-field: " + m
    InvalidDigestFormat(m) => "invalid-digest-format: " + m
    ContractDigestMismatch(expected~, actual~) =>
      "contract-digest-mismatch: expected=" + expected + " actual=" + actual
    UnprojectedRawProverOutput(m) => "unprojected-raw-prover-output: " + m
    MissingTranslationCheck(m) => "missing-translation-check: " + m
    TranslationCheckFailed(m) => "translation-check-failed: " + m
    BodyDigestBindingForbidden(m) => "body-digest-binding-forbidden: " + m
    UnboundNameOnlyReference(m) => "unbound-name-only-reference: " + m
    CallerBindingMismatch(m) => "caller-binding-mismatch: " + m
    AdapterNotRegistered(m) => "adapter-not-registered: " + m
    DuplicateLanguageAdapter(m) => "duplicate-language-adapter: " + m
    AdapterParseError(m) => "adapter-parse-error: " + m
    InvalidJsonPayload(m) => "invalid-json-payload: " + m
    DirectLanguageCoupling(m) => "direct-language-coupling: " + m
    MissingReleaseAdapter(m) => "missing-release-adapter: " + m
    ControlPlaneViolation(m) => "control-plane-violation: " + m
  }
}

///|
pub impl Show for Q07ContractIrError with output(self, logger) {
  logger.write_string(self.to_string())
}

// ---------------------------------------------------------------------------
// Internal deterministic string, length-prefixed hashing, and JSON helpers
// ---------------------------------------------------------------------------

///|
fn q07c_trim(s : String) -> String {
  s.trim().to_owned()
}

///|
fn q07c_ascii_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 0x41 && cu <= 0x5A {
      sb.write_char(Int::unsafe_to_char(cu + 32))
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  sb.to_string()
}

///|
fn q07c_normalize_ws(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  let mut in_ws = false
  let mut started = false
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_ws = cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D
    if is_ws {
      if started {
        in_ws = true
      }
    } else {
      if in_ws {
        sb.write_char(' ')
        in_ws = false
      }
      started = true
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  sb.to_string()
}

///|
fn q07c_write_lp_str(sb : StringBuilder, label : String, val : String) -> Unit {
  sb.write_string(label)
  sb.write_char('=')
  let utf8_len = @utf8.encode(val).length()
  sb.write_string(utf8_len.to_string())
  sb.write_char(':')
  sb.write_string(val)
  sb.write_char('\n')
}

///|
fn q07c_write_lp_arr(
  sb : StringBuilder,
  label : String,
  arr : Array[String],
) -> Unit {
  sb.write_string(label)
  sb.write_char('[')
  sb.write_string(arr.length().to_string())
  sb.write_string("]:\n")
  for i = 0; i < arr.length(); i = i + 1 {
    let v = arr[i]
    let utf8_len = @utf8.encode(v).length()
    sb.write_string("  ")
    sb.write_string(utf8_len.to_string())
    sb.write_char(':')
    sb.write_string(v)
    sb.write_char('\n')
  }
}

///|
fn q07c_str_array_eq(a : Array[String], b : Array[String]) -> Bool {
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
fn q07c_all_nonblank(arr : Array[String]) -> Bool {
  for s in arr {
    if dp_is_blank(s) {
      return false
    }
  }
  true
}

///|
fn q07c_path_extension_lower(path : String) -> String {
  let n = path.length()
  let mut dot = -1
  let mut slash = -1
  for i = 0; i < n; i = i + 1 {
    let cu = path.code_unit_at(i).to_int()
    if cu == 0x2F || cu == 0x5C {
      slash = i
    } else if cu == 0x2E {
      dot = i
    }
  }
  if dot <= slash || dot < 0 {
    ""
  } else {
    q07c_ascii_lower(path[dot:n].to_owned())
  }
}

///|
fn q07c_write_json_str_arr(sb : StringBuilder, arr : Array[String]) -> Unit {
  sb.write_char('[')
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(arr[i]))
  }
  sb.write_char(']')
}

// ---------------------------------------------------------------------------
// Q07-09: WhyML detection & rejection
// ---------------------------------------------------------------------------

///|
pub fn q07_contains_whyml_token(text : String) -> Bool {
  let low = q07c_ascii_lower(text)
  low.contains("whyml") ||
  low.contains("why3") ||
  low.contains(".mlw") ||
  low.contains(".why") ||
  low.contains("whyml-contract-v1") ||
  low.contains("<file format=\"whyml\"")
}

///|
pub fn q07_detect_whyml_contract_format(raw : String) -> Bool {
  if q07_contains_whyml_token(raw) {
    return true
  }
  let trimmed = q07c_trim(raw)
  if trimmed.has_prefix("theory ") &&
    (trimmed.contains(" end") || trimmed.contains("\nend")) {
    return true
  }
  if (trimmed.has_prefix("module ") || trimmed.contains("\nmodule ")) &&
    (trimmed.contains("use int.") ||
    trimmed.contains("use mach.") ||
    trimmed.contains("ensures {") ||
    trimmed.contains("requires {")) &&
    (trimmed.contains("\nend") || trimmed.has_suffix("end")) {
    return true
  }
  false
}

///|
fn q07c_looks_like_raw_prover_text(raw : String) -> Bool {
  let t = q07c_trim(raw)
  if t == "" || t.has_prefix("{") {
    return false
  }
  t.has_prefix("theorem ") ||
  t.has_prefix("lemma ") ||
  t.has_prefix("module ") ||
  t.has_prefix("requirement ") ||
  t.has_prefix("safety ") ||
  t.has_prefix("action ") ||
  t.has_prefix("val ") ||
  t.has_prefix("proof ") ||
  t.has_prefix("mars ") ||
  t.has_prefix("pub fn ") ||
  t.has_prefix("export fn ") ||
  t.has_prefix("predicate ")
}

///|
pub fn q07_parse_prover_backend_kind(
  raw : String,
) -> Result[Q07ProverBackendKind, Q07ContractIrError] {
  match q07c_ascii_lower(q07c_trim(raw)) {
    "lean4" | "lean" => Ok(Q07ProverLean4)
    "moon_prove" | "moon-prove" | "moonprove" => Ok(Q07ProverMoonProve)
    "easycrypt" | "ec" => Ok(Q07ProverEasyCrypt)
    "quint" => Ok(Q07ProverQuint)
    "veil" => Ok(Q07ProverVeil)
    "mars" => Ok(Q07ProverMars)
    "cbmc" => Ok(Q07ProverCbmc)
    other => {
      let has_whyml = q07_contains_whyml_token(other)
      if !@proofs.q07_whyml_format_rejected(true, has_whyml) {
        Err(
          WhymlContractRowForbidden(
            "WhyML/Why3 is forbidden as a contract row target/format ('" +
            raw +
            "')",
          ),
        )
      } else {
        Err(
          InvalidSchema(
            "unsupported prover backend '" +
            raw +
            "' (expected lean4|moon_prove|easycrypt|quint|veil|mars|cbmc)",
          ),
        )
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Core ContractRowIR, DefinitionTranslationCheck, CallerDependencyRef structs
// ---------------------------------------------------------------------------

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07CallerDependencyRef {
  callee_row_id : String
  digest_kind : String
  callee_interface_digest : String
  callee_contract_digest : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07DefinitionTranslationCheck {
  check_id : String
  row_id : String
  stable_goal_alias : String
  target : String
  symbol : String
  backend : String
  source_definition_digest : String
  projected_goal_digest : String
  expected_interface_digest : String
  expected_contract_digest : String
  signature_preserved : Bool
  precondition_count_source : Int
  precondition_count_projected : Int
  postcondition_count_source : Int
  postcondition_count_projected : Int
  check_digest : String
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07ContractRowIR {
  schema : String
  format : String
  id : String
  target : String
  language : String
  module_path : String
  symbol : String
  stable_goal_alias : String
  interface_digest : String
  source_digest : String
  tree_oid : String
  contract_digest : String
  scope : String
  signature : String
  semantic_profile : String
  preconditions : Array[String]
  postconditions : Array[String]
  guarantees : Array[String]
  invariants : Array[String]
  effects : Array[String]
  memory_footprint : String
  alias_discipline : String
  representation_layout : String
  foreign_contract_ref : String
  dependencies : Array[Q07CallerDependencyRef]
  named_assumptions : Array[String]
  named_assumptions_declared : Bool
  uses : Array[String]
  uses_any : Array[String]
  source_prover_syntax : String
  translation_check : Q07DefinitionTranslationCheck?
}

///|
pub fn q07_compute_interface_digest_canonical(
  target : String,
  module_path : String,
  symbol : String,
  signature : String,
  memory_footprint? : String = "pure:no_heap_mutation",
  alias_discipline? : String = "immutable_value",
  representation_layout? : String = "canonical_value",
  foreign_contract_ref? : String = "none",
) -> String {
  let sb = StringBuilder(capacity=256)
  q07c_write_lp_str(sb, "domain", "silverfire-interface-digest/1")
  q07c_write_lp_str(sb, "target", q07c_trim(target))
  q07c_write_lp_str(sb, "module_path", q07c_trim(module_path))
  q07c_write_lp_str(sb, "symbol", q07c_trim(symbol))
  q07c_write_lp_str(sb, "signature", q07c_normalize_ws(signature))
  q07c_write_lp_str(sb, "memory_footprint", q07c_trim(memory_footprint))
  q07c_write_lp_str(sb, "alias_discipline", q07c_trim(alias_discipline))
  q07c_write_lp_str(
    sb,
    "representation_layout",
    q07c_trim(representation_layout),
  )
  q07c_write_lp_str(sb, "foreign_contract_ref", q07c_trim(foreign_contract_ref))
  t08_sha256_utf8_hex(sb.to_string())
}

///|
pub fn q07_compute_contract_row_digest(row : Q07ContractRowIR) -> String {
  let sb = StringBuilder(capacity=512)
  q07c_write_lp_str(sb, "domain", "silverfire-contract-digest/1")
  q07c_write_lp_str(sb, "schema", row.schema)
  q07c_write_lp_str(sb, "format", row.format)
  q07c_write_lp_str(sb, "id", row.id)
  q07c_write_lp_str(sb, "target", row.target)
  q07c_write_lp_str(sb, "language", row.language)
  q07c_write_lp_str(sb, "module_path", row.module_path)
  q07c_write_lp_str(sb, "symbol", row.symbol)
  q07c_write_lp_str(sb, "stable_goal_alias", row.stable_goal_alias)
  q07c_write_lp_str(sb, "interface_digest", row.interface_digest)
  q07c_write_lp_str(sb, "scope", row.scope)
  q07c_write_lp_str(sb, "signature", q07c_normalize_ws(row.signature))
  q07c_write_lp_str(sb, "semantic_profile", row.semantic_profile)
  q07c_write_lp_arr(sb, "preconditions", row.preconditions)
  q07c_write_lp_arr(sb, "postconditions", row.postconditions)
  q07c_write_lp_arr(sb, "guarantees", row.guarantees)
  q07c_write_lp_arr(sb, "invariants", row.invariants)
  q07c_write_lp_arr(sb, "effects", row.effects)
  q07c_write_lp_str(sb, "memory_footprint", row.memory_footprint)
  q07c_write_lp_str(sb, "alias_discipline", row.alias_discipline)
  q07c_write_lp_str(sb, "representation_layout", row.representation_layout)
  q07c_write_lp_str(sb, "foreign_contract_ref", row.foreign_contract_ref)
  sb.write_string("dependencies[")
  sb.write_string(row.dependencies.length().to_string())
  sb.write_string("]:\n")
  for i = 0; i < row.dependencies.length(); i = i + 1 {
    let d = row.dependencies[i]
    q07c_write_lp_str(sb, "  dep.callee_row_id", d.callee_row_id)
    q07c_write_lp_str(sb, "  dep.digest_kind", d.digest_kind)
    q07c_write_lp_str(
      sb,
      "  dep.callee_interface_digest",
      d.callee_interface_digest,
    )
    q07c_write_lp_str(
      sb,
      "  dep.callee_contract_digest",
      d.callee_contract_digest,
    )
  }
  q07c_write_lp_arr(sb, "named_assumptions", row.named_assumptions)
  q07c_write_lp_arr(sb, "uses", row.uses)
  q07c_write_lp_arr(sb, "uses_any", row.uses_any)
  t08_sha256_utf8_hex(sb.to_string())
}

///|
pub fn q07_compute_source_definition_digest(row : Q07ContractRowIR) -> String {
  let sb = StringBuilder(capacity=256)
  q07c_write_lp_str(sb, "domain", "silverfire-source-definition/1")
  q07c_write_lp_str(sb, "target", row.target)
  q07c_write_lp_str(sb, "module_path", row.module_path)
  q07c_write_lp_str(sb, "symbol", row.symbol)
  q07c_write_lp_str(sb, "signature", q07c_normalize_ws(row.signature))
  q07c_write_lp_str(sb, "contract_digest", row.contract_digest)
  t08_sha256_utf8_hex(sb.to_string())
}

///|
pub fn q07_compute_translation_check_digest(
  chk : Q07DefinitionTranslationCheck,
) -> String {
  let sb = StringBuilder(capacity=384)
  q07c_write_lp_str(sb, "domain", "silverfire-translation-check/1")
  q07c_write_lp_str(sb, "check_id", chk.check_id)
  q07c_write_lp_str(sb, "row_id", chk.row_id)
  q07c_write_lp_str(sb, "stable_goal_alias", chk.stable_goal_alias)
  q07c_write_lp_str(sb, "target", chk.target)
  q07c_write_lp_str(sb, "symbol", chk.symbol)
  q07c_write_lp_str(sb, "backend", chk.backend)
  q07c_write_lp_str(
    sb,
    "source_definition_digest",
    chk.source_definition_digest,
  )
  q07c_write_lp_str(sb, "projected_goal_digest", chk.projected_goal_digest)
  q07c_write_lp_str(
    sb,
    "expected_interface_digest",
    chk.expected_interface_digest,
  )
  q07c_write_lp_str(
    sb,
    "expected_contract_digest",
    chk.expected_contract_digest,
  )
  q07c_write_lp_str(
    sb,
    "signature_preserved",
    if chk.signature_preserved { "true" } else { "false" },
  )
  q07c_write_lp_str(
    sb,
    "precondition_count_source",
    chk.precondition_count_source.to_string(),
  )
  q07c_write_lp_str(
    sb,
    "precondition_count_projected",
    chk.precondition_count_projected.to_string(),
  )
  q07c_write_lp_str(
    sb,
    "postcondition_count_source",
    chk.postcondition_count_source.to_string(),
  )
  q07c_write_lp_str(
    sb,
    "postcondition_count_projected",
    chk.postcondition_count_projected.to_string(),
  )
  t08_sha256_utf8_hex(sb.to_string())
}

///|
pub fn q07_make_contract_row_ir(
  id~ : String,
  target~ : String,
  module_path~ : String,
  symbol~ : String,
  stable_goal_alias~ : String,
  interface_digest~ : String,
  source_digest~ : String,
  tree_oid~ : String,
  scope~ : String,
  signature~ : String,
  semantic_profile~ : String,
  preconditions~ : Array[String],
  postconditions~ : Array[String],
  invariants? : Array[String] = [],
  effects? : Array[String] = ["pure"],
  memory_footprint? : String = "pure:no_heap_mutation",
  alias_discipline? : String = "immutable_value",
  representation_layout? : String = "canonical_value",
  foreign_contract_ref? : String = "none",
  dependencies? : Array[Q07CallerDependencyRef] = [],
  named_assumptions? : Array[String] = [],
  uses? : Array[String] = [],
  uses_any? : Array[String] = [],
  source_prover_syntax? : String = "",
  translation_check? : Q07DefinitionTranslationCheck? = None,
) -> Q07ContractRowIR {
  let norm_target = q07c_ascii_lower(q07c_trim(target))
  let draft : Q07ContractRowIR = {
    schema: Q07_CONTRACT_ROW_IR_SCHEMA_V1,
    format: Q07_CONTRACT_ROW_IR_FORMAT_V1,
    id: q07c_trim(id),
    target: norm_target,
    language: norm_target,
    module_path: q07c_trim(module_path),
    symbol: q07c_trim(symbol),
    stable_goal_alias: q07c_trim(stable_goal_alias),
    interface_digest: q07c_trim(interface_digest),
    source_digest: q07c_trim(source_digest),
    tree_oid: q07c_trim(tree_oid),
    contract_digest: "",
    scope: q07c_trim(scope),
    signature: q07c_normalize_ws(signature),
    semantic_profile: q07c_trim(semantic_profile),
    preconditions,
    postconditions,
    guarantees: postconditions,
    invariants,
    effects,
    memory_footprint: q07c_trim(memory_footprint),
    alias_discipline: q07c_trim(alias_discipline),
    representation_layout: q07c_trim(representation_layout),
    foreign_contract_ref: q07c_trim(foreign_contract_ref),
    dependencies,
    named_assumptions,
    named_assumptions_declared: true,
    uses,
    uses_any,
    source_prover_syntax,
    translation_check,
  }
  { ..draft, contract_digest: q07_compute_contract_row_digest(draft) }
}

///|
pub fn q07_row_contains_whyml_format(row : Q07ContractRowIR) -> Bool {
  if q07_contains_whyml_token(row.schema) ||
    q07_contains_whyml_token(row.format) ||
    q07_contains_whyml_token(row.target) ||
    q07_contains_whyml_token(row.language) ||
    q07_contains_whyml_token(row.module_path) ||
    q07_contains_whyml_token(row.symbol) ||
    q07_contains_whyml_token(row.stable_goal_alias) ||
    q07_contains_whyml_token(row.scope) ||
    q07_contains_whyml_token(row.signature) ||
    q07_contains_whyml_token(row.semantic_profile) ||
    q07_contains_whyml_token(row.memory_footprint) ||
    q07_contains_whyml_token(row.alias_discipline) ||
    q07_contains_whyml_token(row.representation_layout) ||
    q07_contains_whyml_token(row.foreign_contract_ref) ||
    q07_detect_whyml_contract_format(row.source_prover_syntax) {
    return true
  }
  for s in row.preconditions {
    if q07_detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.postconditions {
    if q07_detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.guarantees {
    if q07_detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.invariants {
    if q07_detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.effects {
    if q07_contains_whyml_token(s) {
      return true
    }
  }
  for s in row.named_assumptions {
    if q07_contains_whyml_token(s) {
      return true
    }
  }
  for s in row.uses {
    if q07_contains_whyml_token(s) {
      return true
    }
  }
  for s in row.uses_any {
    if q07_contains_whyml_token(s) {
      return true
    }
  }
  for dep in row.dependencies {
    if q07_contains_whyml_token(dep.callee_row_id) ||
      q07_contains_whyml_token(dep.digest_kind) {
      return true
    }
  }
  match row.translation_check {
    Some(chk) =>
      if q07_contains_whyml_token(chk.check_id) ||
        q07_contains_whyml_token(chk.row_id) ||
        q07_contains_whyml_token(chk.stable_goal_alias) ||
        q07_contains_whyml_token(chk.target) ||
        q07_contains_whyml_token(chk.symbol) ||
        q07_contains_whyml_token(chk.backend) {
        return true
      }
    None => ()
  }
  false
}

///|
/// Validate a `Q07ContractRowIR` fail-closed (`Q07-04`, `Q07-05`, `Q07-09`).
/// Governed directly by `@proofs.q07_whyml_format_rejected` and
/// `@proofs.q07_contract_row_ir_admissible`.
pub fn q07_validate_contract_row_ir(
  row : Q07ContractRowIR,
) -> Result[Unit, Q07ContractIrError] {
  let has_whyml = q07_row_contains_whyml_format(row)
  let is_canonical_schema = row.schema == Q07_CONTRACT_ROW_IR_SCHEMA_V1 &&
    row.format == Q07_CONTRACT_ROW_IR_FORMAT_V1
  if !@proofs.q07_whyml_format_rejected(is_canonical_schema, has_whyml) {
    if has_whyml {
      return Err(
        WhymlContractRowForbidden(
          "ContractRowIR '" + row.id + "' contains forbidden WhyML format markers",
        ),
      )
    }
    return Err(
      InvalidSchema(
        "ContractRowIR schema/format must be '" +
        Q07_CONTRACT_ROW_IR_SCHEMA_V1 +
        "' / '" +
        Q07_CONTRACT_ROW_IR_FORMAT_V1 +
        "'",
      ),
    )
  }

  let identity_complete = !dp_is_blank(row.id) &&
    !dp_is_blank(row.target) &&
    !dp_is_blank(row.language) &&
    row.language == row.target &&
    !dp_is_blank(row.module_path) &&
    !dp_is_blank(row.symbol) &&
    !dp_is_blank(row.stable_goal_alias) &&
    dp_is_lower_hex_64(row.interface_digest) &&
    dp_is_lower_hex_64(row.source_digest) &&
    t08_is_valid_tree_oid(row.tree_oid) &&
    dp_is_lower_hex_64(row.contract_digest)

  let valid_scope = row.scope == "model" ||
    row.scope == "implementation" ||
    row.scope == "interface"
  let semantic_complete = valid_scope &&
    !dp_is_blank(row.signature) &&
    !dp_is_blank(row.semantic_profile) &&
    row.named_assumptions_declared &&
    row.postconditions.length() > 0 &&
    row.guarantees.length() > 0 &&
    q07c_str_array_eq(row.postconditions, row.guarantees) &&
    row.effects.length() > 0 &&
    q07c_all_nonblank(row.preconditions) &&
    q07c_all_nonblank(row.postconditions) &&
    q07c_all_nonblank(row.guarantees) &&
    q07c_all_nonblank(row.invariants) &&
    q07c_all_nonblank(row.effects) &&
    q07c_all_nonblank(row.named_assumptions) &&
    q07c_all_nonblank(row.uses) &&
    q07c_all_nonblank(row.uses_any) &&
    !dp_is_blank(row.memory_footprint) &&
    !dp_is_blank(row.alias_discipline) &&
    !dp_is_blank(row.representation_layout) &&
    !dp_is_blank(row.foreign_contract_ref)

  let expected_iface = q07_compute_interface_digest_canonical(
    row.target,
    row.module_path,
    row.symbol,
    row.signature,
    memory_footprint=row.memory_footprint,
    alias_discipline=row.alias_discipline,
    representation_layout=row.representation_layout,
    foreign_contract_ref=row.foreign_contract_ref,
  )
  let iface_digest_matches = row.interface_digest == expected_iface
  let expected_digest = q07_compute_contract_row_digest(row)
  let contract_digest_matches = row.contract_digest == expected_digest &&
    iface_digest_matches

  if !@proofs.q07_contract_row_ir_admissible(
      is_canonical_schema, has_whyml, identity_complete, semantic_complete,
      contract_digest_matches,
    ) {
    if !identity_complete {
      if dp_is_blank(row.id) {
        return Err(MissingIdentityField("id"))
      } else if dp_is_blank(row.target) {
        return Err(MissingIdentityField("target"))
      } else if dp_is_blank(row.language) || row.language != row.target {
        return Err(MissingIdentityField("language (must match target)"))
      } else if dp_is_blank(row.module_path) {
        return Err(MissingIdentityField("module_path"))
      } else if dp_is_blank(row.symbol) {
        return Err(MissingIdentityField("symbol"))
      } else if dp_is_blank(row.stable_goal_alias) {
        return Err(MissingIdentityField("stable_goal_alias"))
      } else if !dp_is_lower_hex_64(row.interface_digest) {
        return Err(InvalidDigestFormat("interface_digest must be 64-hex sha256"))
      } else if !dp_is_lower_hex_64(row.source_digest) {
        return Err(InvalidDigestFormat("source_digest must be 64-hex sha256"))
      } else if !t08_is_valid_tree_oid(row.tree_oid) {
        return Err(InvalidDigestFormat("tree_oid must be 40-hex or 64-hex git OID"))
      } else {
        return Err(InvalidDigestFormat("contract_digest must be 64-hex sha256"))
      }
    }
    if !semantic_complete {
      if !valid_scope {
        return Err(
          MissingSemanticField("scope (must be model|implementation|interface)"),
        )
      } else if dp_is_blank(row.signature) {
        return Err(MissingSemanticField("signature"))
      } else if dp_is_blank(row.semantic_profile) {
        return Err(MissingSemanticField("semantic_profile"))
      } else if !row.named_assumptions_declared {
        return Err(MissingSemanticField("named_assumptions"))
      } else if row.postconditions.length() == 0 || row.guarantees.length() == 0 {
        return Err(MissingSemanticField("postconditions/guarantees"))
      } else if !q07c_str_array_eq(row.postconditions, row.guarantees) {
        return Err(MissingSemanticField("postconditions and guarantees must match"))
      } else if row.effects.length() == 0 {
        return Err(MissingSemanticField("effects"))
      } else if dp_is_blank(row.memory_footprint) {
        return Err(MissingSemanticField("memory_footprint"))
      } else if dp_is_blank(row.alias_discipline) {
        return Err(MissingSemanticField("alias_discipline"))
      } else if dp_is_blank(row.representation_layout) {
        return Err(MissingSemanticField("representation_layout"))
      } else if dp_is_blank(row.foreign_contract_ref) {
        return Err(MissingSemanticField("foreign_contract_ref"))
      } else {
        return Err(MissingSemanticField("blank entry inside semantic array field"))
      }
    }
    if !iface_digest_matches {
      return Err(
        InvalidDigestFormat(
          "Q07[interface-digest-mismatch]: interface_digest '" +
          row.interface_digest +
          "' does not match canonical declaration interface digest '" +
          expected_iface +
          "'",
        ),
      )
    }
    return Err(
      ContractDigestMismatch(expected=expected_digest, actual=row.contract_digest),
    )
  }
  Ok(())
}

// ---------------------------------------------------------------------------
// Canonical JSON Codec (uses @json.parse with reject_duplicate_keys=true)
// ---------------------------------------------------------------------------

///|
fn q07c_write_dep_json(sb : StringBuilder, dep : Q07CallerDependencyRef) -> Unit {
  sb.write_string("{\"callee_contract_digest\":")
  sb.write_string(t08_json_escape(dep.callee_contract_digest))
  sb.write_string(",\"callee_interface_digest\":")
  sb.write_string(t08_json_escape(dep.callee_interface_digest))
  sb.write_string(",\"callee_row_id\":")
  sb.write_string(t08_json_escape(dep.callee_row_id))
  sb.write_string(",\"digest_kind\":")
  sb.write_string(t08_json_escape(dep.digest_kind))
  sb.write_char('}')
}

///|
fn q07c_write_chk_json(
  sb : StringBuilder,
  chk : Q07DefinitionTranslationCheck,
) -> Unit {
  sb.write_string("{\"backend\":")
  sb.write_string(t08_json_escape(chk.backend))
  sb.write_string(",\"check_digest\":")
  sb.write_string(t08_json_escape(chk.check_digest))
  sb.write_string(",\"check_id\":")
  sb.write_string(t08_json_escape(chk.check_id))
  sb.write_string(",\"expected_contract_digest\":")
  sb.write_string(t08_json_escape(chk.expected_contract_digest))
  sb.write_string(",\"expected_interface_digest\":")
  sb.write_string(t08_json_escape(chk.expected_interface_digest))
  sb.write_string(",\"postcondition_count_projected\":")
  sb.write_string(chk.postcondition_count_projected.to_string())
  sb.write_string(",\"postcondition_count_source\":")
  sb.write_string(chk.postcondition_count_source.to_string())
  sb.write_string(",\"precondition_count_projected\":")
  sb.write_string(chk.precondition_count_projected.to_string())
  sb.write_string(",\"precondition_count_source\":")
  sb.write_string(chk.precondition_count_source.to_string())
  sb.write_string(",\"projected_goal_digest\":")
  sb.write_string(t08_json_escape(chk.projected_goal_digest))
  sb.write_string(",\"row_id\":")
  sb.write_string(t08_json_escape(chk.row_id))
  sb.write_string(",\"signature_preserved\":")
  sb.write_string(if chk.signature_preserved { "true" } else { "false" })
  sb.write_string(",\"source_definition_digest\":")
  sb.write_string(t08_json_escape(chk.source_definition_digest))
  sb.write_string(",\"stable_goal_alias\":")
  sb.write_string(t08_json_escape(chk.stable_goal_alias))
  sb.write_string(",\"symbol\":")
  sb.write_string(t08_json_escape(chk.symbol))
  sb.write_string(",\"target\":")
  sb.write_string(t08_json_escape(chk.target))
  sb.write_char('}')
}

///|
pub fn Q07ContractRowIR::to_canonical_json(self : Q07ContractRowIR) -> String {
  let sb = StringBuilder(capacity=768)
  sb.write_string("{\"alias_discipline\":")
  sb.write_string(t08_json_escape(self.alias_discipline))
  sb.write_string(",\"contract_digest\":")
  sb.write_string(t08_json_escape(self.contract_digest))
  sb.write_string(",\"dependencies\":[")
  for i = 0; i < self.dependencies.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    q07c_write_dep_json(sb, self.dependencies[i])
  }
  sb.write_string("],\"effects\":")
  q07c_write_json_str_arr(sb, self.effects)
  sb.write_string(",\"foreign_contract_ref\":")
  sb.write_string(t08_json_escape(self.foreign_contract_ref))
  sb.write_string(",\"format\":")
  sb.write_string(t08_json_escape(self.format))
  sb.write_string(",\"guarantees\":")
  q07c_write_json_str_arr(sb, self.guarantees)
  sb.write_string(",\"id\":")
  sb.write_string(t08_json_escape(self.id))
  sb.write_string(",\"interface_digest\":")
  sb.write_string(t08_json_escape(self.interface_digest))
  sb.write_string(",\"invariants\":")
  q07c_write_json_str_arr(sb, self.invariants)
  sb.write_string(",\"language\":")
  sb.write_string(t08_json_escape(self.language))
  sb.write_string(",\"memory_footprint\":")
  sb.write_string(t08_json_escape(self.memory_footprint))
  sb.write_string(",\"module_path\":")
  sb.write_string(t08_json_escape(self.module_path))
  sb.write_string(",\"named_assumptions\":")
  q07c_write_json_str_arr(sb, self.named_assumptions)
  sb.write_string(",\"postconditions\":")
  q07c_write_json_str_arr(sb, self.postconditions)
  sb.write_string(",\"preconditions\":")
  q07c_write_json_str_arr(sb, self.preconditions)
  sb.write_string(",\"representation_layout\":")
  sb.write_string(t08_json_escape(self.representation_layout))
  sb.write_string(",\"schema\":")
  sb.write_string(t08_json_escape(self.schema))
  sb.write_string(",\"scope\":")
  sb.write_string(t08_json_escape(self.scope))
  sb.write_string(",\"semantic_profile\":")
  sb.write_string(t08_json_escape(self.semantic_profile))
  sb.write_string(",\"signature\":")
  sb.write_string(t08_json_escape(self.signature))
  sb.write_string(",\"source_digest\":")
  sb.write_string(t08_json_escape(self.source_digest))
  sb.write_string(",\"source_prover_syntax\":")
  sb.write_string(t08_json_escape(self.source_prover_syntax))
  sb.write_string(",\"stable_goal_alias\":")
  sb.write_string(t08_json_escape(self.stable_goal_alias))
  sb.write_string(",\"symbol\":")
  sb.write_string(t08_json_escape(self.symbol))
  sb.write_string(",\"target\":")
  sb.write_string(t08_json_escape(self.target))
  sb.write_string(",\"translation_check\":")
  match self.translation_check {
    Some(chk) => q07c_write_chk_json(sb, chk)
    None => sb.write_string("null")
  }
  sb.write_string(",\"tree_oid\":")
  sb.write_string(t08_json_escape(self.tree_oid))
  sb.write_string(",\"uses\":")
  q07c_write_json_str_arr(sb, self.uses)
  sb.write_string(",\"uses_any\":")
  q07c_write_json_str_arr(sb, self.uses_any)
  sb.write_char('}')
  sb.to_string()
}

///|
fn q07c_jobj_req_str(
  obj : Map[String, Json],
  key : String,
  is_identity : Bool,
) -> Result[String, Q07ContractIrError] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    _ =>
      if is_identity {
        Err(MissingIdentityField(key))
      } else {
        Err(MissingSemanticField(key))
      }
  }
}

///|
fn q07c_jobj_req_str_arr(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[String], Q07ContractIrError] {
  match obj.get(key) {
    Some(Array(items)) => {
      let out : Array[String] = []
      for it in items {
        match it {
          String(s) => out.push(s)
          _ => return Err(MissingSemanticField(key + " must contain strings"))
        }
      }
      Ok(out)
    }
    _ => Err(MissingSemanticField(key))
  }
}

///|
fn q07c_jobj_req_int(
  obj : Map[String, Json],
  key : String,
) -> Result[Int, Q07ContractIrError] {
  match obj.get(key) {
    Some(Number(v, ..)) => {
      let iv = v.to_int()
      if iv.to_double() == v {
        Ok(iv)
      } else {
        Err(TranslationCheckFailed("non-integer field '" + key + "'"))
      }
    }
    _ => Err(TranslationCheckFailed("missing integer field '" + key + "'"))
  }
}

///|
fn q07c_jobj_req_bool(
  obj : Map[String, Json],
  key : String,
) -> Result[Bool, Q07ContractIrError] {
  match obj.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err(TranslationCheckFailed("missing bool field '" + key + "'"))
  }
}

///|
fn q07c_parse_chk_jobj(
  obj : Map[String, Json],
) -> Result[Q07DefinitionTranslationCheck, Q07ContractIrError] {
  let check_id = match q07c_jobj_req_str(obj, "check_id", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let row_id = match q07c_jobj_req_str(obj, "row_id", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let stable_goal_alias = match
    q07c_jobj_req_str(obj, "stable_goal_alias", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target = match q07c_jobj_req_str(obj, "target", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let symbol = match q07c_jobj_req_str(obj, "symbol", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend = match q07c_jobj_req_str(obj, "backend", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_definition_digest = match
    q07c_jobj_req_str(obj, "source_definition_digest", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let projected_goal_digest = match
    q07c_jobj_req_str(obj, "projected_goal_digest", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let expected_interface_digest = match
    q07c_jobj_req_str(obj, "expected_interface_digest", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let expected_contract_digest = match
    q07c_jobj_req_str(obj, "expected_contract_digest", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let signature_preserved = match q07c_jobj_req_bool(obj, "signature_preserved") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let precondition_count_source = match
    q07c_jobj_req_int(obj, "precondition_count_source") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let precondition_count_projected = match
    q07c_jobj_req_int(obj, "precondition_count_projected") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let postcondition_count_source = match
    q07c_jobj_req_int(obj, "postcondition_count_source") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let postcondition_count_projected = match
    q07c_jobj_req_int(obj, "postcondition_count_projected") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let check_digest = match q07c_jobj_req_str(obj, "check_digest", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    check_id,
    row_id,
    stable_goal_alias,
    target,
    symbol,
    backend,
    source_definition_digest,
    projected_goal_digest,
    expected_interface_digest,
    expected_contract_digest,
    signature_preserved,
    precondition_count_source,
    precondition_count_projected,
    postcondition_count_source,
    postcondition_count_projected,
    check_digest,
  })
}

///|
pub fn q07_parse_contract_row_ir_json(
  raw : String,
) -> Result[Q07ContractRowIR, Q07ContractIrError] {
  let raw_has_whyml = q07_detect_whyml_contract_format(raw)
  if !@proofs.q07_whyml_format_rejected(true, raw_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "WhyML (.mlw / why3 / whyml) payload is forbidden as a ContractRowIR interchange format",
      ),
    )
  }
  let root = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err(InvalidJsonPayload(e.to_string()))
  }
  let obj = match root {
    Object(m) => m
    _ => return Err(InvalidJsonPayload("ContractRowIR root must be a JSON object"))
  }
  let schema = match obj.get("schema") {
    Some(String(s)) => s
    _ => return Err(InvalidSchema("missing string field 'schema'"))
  }
  let format = match obj.get("format") {
    Some(String(s)) => s
    None => Q07_CONTRACT_ROW_IR_FORMAT_V1
    _ => return Err(InvalidSchema("field 'format' must be a string"))
  }
  let fmt_whyml = q07_contains_whyml_token(schema) ||
    q07_contains_whyml_token(format)
  let canon_schema = schema == Q07_CONTRACT_ROW_IR_SCHEMA_V1 &&
    format == Q07_CONTRACT_ROW_IR_FORMAT_V1
  if !@proofs.q07_whyml_format_rejected(canon_schema, fmt_whyml) {
    if fmt_whyml {
      return Err(
        WhymlContractRowForbidden(
          "schema/format declares forbidden WhyML format",
        ),
      )
    }
    return Err(
      InvalidSchema(
        "expected schema='" +
        Q07_CONTRACT_ROW_IR_SCHEMA_V1 +
        "' format='" +
        Q07_CONTRACT_ROW_IR_FORMAT_V1 +
        "'",
      ),
    )
  }

  let id = match q07c_jobj_req_str(obj, "id", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target = match q07c_jobj_req_str(obj, "target", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let language = match q07c_jobj_req_str(obj, "language", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let module_path = match q07c_jobj_req_str(obj, "module_path", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let symbol = match q07c_jobj_req_str(obj, "symbol", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let stable_goal_alias = match q07c_jobj_req_str(obj, "stable_goal_alias", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let interface_digest = match q07c_jobj_req_str(obj, "interface_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_digest = match q07c_jobj_req_str(obj, "source_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match q07c_jobj_req_str(obj, "tree_oid", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let contract_digest = match q07c_jobj_req_str(obj, "contract_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let scope = match q07c_jobj_req_str(obj, "scope", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let signature = match q07c_jobj_req_str(obj, "signature", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let semantic_profile = match q07c_jobj_req_str(obj, "semantic_profile", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let preconditions = match q07c_jobj_req_str_arr(obj, "preconditions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let postconditions = match q07c_jobj_req_str_arr(obj, "postconditions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let guarantees = match q07c_jobj_req_str_arr(obj, "guarantees") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let invariants = match q07c_jobj_req_str_arr(obj, "invariants") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let effects = match q07c_jobj_req_str_arr(obj, "effects") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let memory_footprint = match q07c_jobj_req_str(obj, "memory_footprint", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let alias_discipline = match q07c_jobj_req_str(obj, "alias_discipline", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let representation_layout = match
    q07c_jobj_req_str(obj, "representation_layout", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let foreign_contract_ref = match
    q07c_jobj_req_str(obj, "foreign_contract_ref", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let named_assumptions = match q07c_jobj_req_str_arr(obj, "named_assumptions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let uses = match q07c_jobj_req_str_arr(obj, "uses") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let uses_any = match q07c_jobj_req_str_arr(obj, "uses_any") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dependencies : Array[Q07CallerDependencyRef] = []
  match obj.get("dependencies") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(dm) => {
            let callee_row_id = match dm.get("callee_row_id") {
              Some(String(s)) => s
              _ => return Err(MissingSemanticField("dependencies[].callee_row_id"))
            }
            let digest_kind = match dm.get("digest_kind") {
              Some(String(s)) => s
              _ => ""
            }
            let callee_interface_digest = match
              dm.get("callee_interface_digest") {
              Some(String(s)) => s
              _ => ""
            }
            let callee_contract_digest = match dm.get("callee_contract_digest") {
              Some(String(s)) => s
              _ => ""
            }
            dependencies.push({
              callee_row_id,
              digest_kind,
              callee_interface_digest,
              callee_contract_digest,
            })
          }
          _ => return Err(MissingSemanticField("dependencies[] must be objects"))
        }
      }
    _ => return Err(MissingSemanticField("dependencies"))
  }
  let source_prover_syntax = match obj.get("source_prover_syntax") {
    Some(String(s)) => s
    None => ""
    _ => return Err(InvalidSchema("source_prover_syntax must be a string"))
  }
  let translation_check : Q07DefinitionTranslationCheck? = match
    obj.get("translation_check") {
    None | Some(Null) => None
    Some(Object(cm)) =>
      match q07c_parse_chk_jobj(cm) {
        Ok(chk) => Some(chk)
        Err(e) => return Err(e)
      }
    Some(_) =>
      return Err(
        TranslationCheckFailed("translation_check must be a JSON object or null"),
      )
  }
  let row : Q07ContractRowIR = {
    schema,
    format,
    id,
    target,
    language,
    module_path,
    symbol,
    stable_goal_alias,
    interface_digest,
    source_digest,
    tree_oid,
    contract_digest,
    scope,
    signature,
    semantic_profile,
    preconditions,
    postconditions,
    guarantees,
    invariants,
    effects,
    memory_footprint,
    alias_discipline,
    representation_layout,
    foreign_contract_ref,
    dependencies,
    named_assumptions,
    named_assumptions_declared: true,
    uses,
    uses_any,
    source_prover_syntax,
    translation_check,
  }
  match q07_validate_contract_row_ir(row) {
    Ok(_) => Ok(row)
    Err(e) => Err(e)
  }
}

// ---------------------------------------------------------------------------
// Q07-01: Pure MoonBit control-plane compliance check
// ---------------------------------------------------------------------------

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07ControlPlaneReport {
  verdict : EvidenceVerdict
  checked_modules : Array[String]
  violations : Array[String]
}

///|
fn q07c_extract_native_stubs(content : String) -> Array[String] {
  let out : Array[String] = []
  for raw_line in q12_split_lines(content) {
    let ln = q07c_trim(raw_line)
    if ln.contains("native-stub") {
      let mut i = 0
      while i < ln.length() {
        if ln.code_unit_at(i).to_int() == 0x22 {
          let mut j = i + 1
          while j < ln.length() && ln.code_unit_at(j).to_int() != 0x22 {
            j = j + 1
          }
          if j < ln.length() {
            let tok = ln[i + 1:j].to_owned()
            if tok.has_suffix(".c") {
              out.push(tok)
            }
          }
          i = j + 1
        } else {
          i = i + 1
        }
      }
    }
  }
  out
}

///|
fn q07c_is_forbidden_control_plane_ext(ext : String) -> Bool {
  ext == ".py" ||
  ext == ".pyi" ||
  ext == ".js" ||
  ext == ".mjs" ||
  ext == ".cjs" ||
  ext == ".ts" ||
  ext == ".tsx" ||
  ext == ".rs" ||
  ext == ".go" ||
  ext == ".rb" ||
  ext == ".pl" ||
  ext == ".sh" ||
  ext == ".bash" ||
  ext == ".zsh" ||
  ext == ".java" ||
  ext == ".kt" ||
  ext == ".cs" ||
  ext == ".ml" ||
  ext == ".mli" ||
  ext == ".mlw" ||
  ext == ".why" ||
  ext == ".php" ||
  ext == ".lua" ||
  ext == ".cpp" ||
  ext == ".cc" ||
  ext == ".cxx"
}

///|
fn q07c_is_fixture_path(rel_path : String) -> Bool {
  rel_path.contains("/fixtures/") ||
  rel_path.has_prefix("fixtures/") ||
  rel_path.contains("/testdata/") ||
  rel_path.has_prefix("testdata/")
}

///|
/// Verify control-plane packages are pure MoonBit (`Q07-01`).
/// Governed directly by `@proofs.q07_control_plane_moonbit_only_admissible`.
pub fn q07_check_control_plane_moonbit_only(
  files : Array[(String, String)],
  control_plane_dirs : Array[String],
) -> Q07ControlPlaneReport {
  let checked_modules : Array[String] = []
  let violations : Array[String] = []
  let mut moon_mod_count = 0
  let mut mbt_module_count = 0

  for raw_dir in control_plane_dirs {
    let dir = q07c_trim(raw_dir)
    if dir == "" {
      continue
    }
    checked_modules.push(dir)
    let prefix = if dir.has_suffix("/") { dir } else { dir + "/" }
    let mut has_moon_mod = false
    let mut has_mbt = false
    let declared_stubs : Array[String] = []

    for pair in files {
      let (path, content) = pair
      if path == dir + "/moon.mod" || path == prefix + "moon.mod" {
        has_moon_mod = true
      }
      if path.has_prefix(prefix) {
        if path.has_suffix(".mbt") {
          has_mbt = true
        }
        if t08_path_basename(path) == "moon.pkg" {
          for stub in q07c_extract_native_stubs(content) {
            declared_stubs.push(stub)
          }
        }
      }
    }
    if has_moon_mod {
      moon_mod_count = moon_mod_count + 1
    } else {
      violations.push("control-plane module '" + dir + "' missing moon.mod")
    }
    if has_mbt {
      mbt_module_count = mbt_module_count + 1
    } else {
      violations.push(
        "control-plane module '" + dir + "' contains no .mbt sources",
      )
    }

    for pair in files {
      let (path, _) = pair
      if !path.has_prefix(prefix) || q07c_is_fixture_path(path) {
        continue
      }
      let ext = q07c_path_extension_lower(path)
      if q07c_is_forbidden_control_plane_ext(ext) {
        violations.push(
          "non-moonbit-control-plane-source: '" + path + "' (" + ext + ")",
        )
      } else if ext == ".c" {
        let base = t08_path_basename(path)
        let mut is_stub = false
        for s in declared_stubs {
          if s == base {
            is_stub = true
            break
          }
        }
        if !is_stub {
          violations.push(
            "undeclared-c-control-plane-source: '" +
            path +
            "' is not a declared moon.pkg native-stub",
          )
        }
      }
    }
  }

  let ok = @proofs.q07_control_plane_moonbit_only_admissible(
    checked_modules.length(),
    moon_mod_count,
    mbt_module_count,
    violations.length(),
  )
  let verdict = if ok { Passed } else { Failed }
  { verdict, checked_modules, violations }
}

// ---------------------------------------------------------------------------
// Q07-06 & Q07-07: Prover Goal Projection & Per-Definition Translation Check
// ---------------------------------------------------------------------------

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07ProjectedProverGoal {
  schema : String
  backend : Q07ProverBackendKind
  row_id : String
  target : String
  module_path : String
  symbol : String
  stable_goal_alias : String
  interface_digest : String
  source_digest : String
  tree_oid : String
  contract_digest : String
  scope : String
  signature : String
  semantic_profile : String
  preconditions : Array[String]
  postconditions : Array[String]
  guarantees : Array[String]
  invariants : Array[String]
  named_assumptions : Array[String]
  native_goal_syntax : String
  translation_check : Q07DefinitionTranslationCheck?
}

///|
pub fn Q07ProjectedProverGoal::to_canonical_json(
  self : Q07ProjectedProverGoal,
) -> String {
  let sb = StringBuilder(capacity=768)
  sb.write_string("{\"backend\":")
  sb.write_string(t08_json_escape(self.backend.as_str()))
  sb.write_string(",\"contract_digest\":")
  sb.write_string(t08_json_escape(self.contract_digest))
  sb.write_string(",\"guarantees\":")
  q07c_write_json_str_arr(sb, self.guarantees)
  sb.write_string(",\"interface_digest\":")
  sb.write_string(t08_json_escape(self.interface_digest))
  sb.write_string(",\"invariants\":")
  q07c_write_json_str_arr(sb, self.invariants)
  sb.write_string(",\"module_path\":")
  sb.write_string(t08_json_escape(self.module_path))
  sb.write_string(",\"named_assumptions\":")
  q07c_write_json_str_arr(sb, self.named_assumptions)
  sb.write_string(",\"native_goal_syntax\":")
  sb.write_string(t08_json_escape(self.native_goal_syntax))
  sb.write_string(",\"postconditions\":")
  q07c_write_json_str_arr(sb, self.postconditions)
  sb.write_string(",\"preconditions\":")
  q07c_write_json_str_arr(sb, self.preconditions)
  sb.write_string(",\"row_id\":")
  sb.write_string(t08_json_escape(self.row_id))
  sb.write_string(",\"schema\":")
  sb.write_string(t08_json_escape(self.schema))
  sb.write_string(",\"scope\":")
  sb.write_string(t08_json_escape(self.scope))
  sb.write_string(",\"semantic_profile\":")
  sb.write_string(t08_json_escape(self.semantic_profile))
  sb.write_string(",\"signature\":")
  sb.write_string(t08_json_escape(self.signature))
  sb.write_string(",\"source_digest\":")
  sb.write_string(t08_json_escape(self.source_digest))
  sb.write_string(",\"stable_goal_alias\":")
  sb.write_string(t08_json_escape(self.stable_goal_alias))
  sb.write_string(",\"symbol\":")
  sb.write_string(t08_json_escape(self.symbol))
  sb.write_string(",\"target\":")
  sb.write_string(t08_json_escape(self.target))
  sb.write_string(",\"translation_check\":")
  match self.translation_check {
    Some(chk) => q07c_write_chk_json(sb, chk)
    None => sb.write_string("null")
  }
  sb.write_string(",\"tree_oid\":")
  sb.write_string(t08_json_escape(self.tree_oid))
  sb.write_char('}')
  sb.to_string()
}

///|
pub fn q07_parse_projected_prover_goal_json(
  raw : String,
) -> Result[Q07ProjectedProverGoal, Q07ContractIrError] {
  let raw_has_whyml = q07_detect_whyml_contract_format(raw)
  if !@proofs.q07_whyml_format_rejected(true, raw_has_whyml) {
    return Err(
      WhymlContractRowForbidden("projected prover goal contains WhyML markers"),
    )
  }
  let root = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err(InvalidJsonPayload(e.to_string()))
  }
  let obj = match root {
    Object(m) => m
    _ =>
      return Err(
        InvalidJsonPayload("ProjectedProverGoal root must be a JSON object"),
      )
  }
  let schema = match obj.get("schema") {
    Some(String(s)) => s
    _ => return Err(InvalidSchema("missing string field 'schema'"))
  }
  if schema != Q07_PROVER_GOAL_SCHEMA_V1 {
    return Err(InvalidSchema("expected schema='" + Q07_PROVER_GOAL_SCHEMA_V1 + "'"))
  }
  let backend_str = match q07c_jobj_req_str(obj, "backend", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend = match q07_parse_prover_backend_kind(backend_str) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let row_id = match q07c_jobj_req_str(obj, "row_id", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target = match q07c_jobj_req_str(obj, "target", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let module_path = match q07c_jobj_req_str(obj, "module_path", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let symbol = match q07c_jobj_req_str(obj, "symbol", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let stable_goal_alias = match q07c_jobj_req_str(obj, "stable_goal_alias", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let interface_digest = match q07c_jobj_req_str(obj, "interface_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_digest = match q07c_jobj_req_str(obj, "source_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match q07c_jobj_req_str(obj, "tree_oid", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let contract_digest = match q07c_jobj_req_str(obj, "contract_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let scope = match q07c_jobj_req_str(obj, "scope", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let signature = match q07c_jobj_req_str(obj, "signature", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let semantic_profile = match q07c_jobj_req_str(obj, "semantic_profile", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let preconditions = match q07c_jobj_req_str_arr(obj, "preconditions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let postconditions = match q07c_jobj_req_str_arr(obj, "postconditions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let guarantees = match q07c_jobj_req_str_arr(obj, "guarantees") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let invariants = match q07c_jobj_req_str_arr(obj, "invariants") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let named_assumptions = match q07c_jobj_req_str_arr(obj, "named_assumptions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let native_goal_syntax = match
    q07c_jobj_req_str(obj, "native_goal_syntax", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let translation_check : Q07DefinitionTranslationCheck? = match
    obj.get("translation_check") {
    None | Some(Null) => None
    Some(Object(cm)) =>
      match q07c_parse_chk_jobj(cm) {
        Ok(chk) => Some(chk)
        Err(e) => return Err(e)
      }
    Some(_) =>
      return Err(
        TranslationCheckFailed("translation_check must be a JSON object or null"),
      )
  }
  Ok({
    schema,
    backend,
    row_id,
    target,
    module_path,
    symbol,
    stable_goal_alias,
    interface_digest,
    source_digest,
    tree_oid,
    contract_digest,
    scope,
    signature,
    semantic_profile,
    preconditions,
    postconditions,
    guarantees,
    invariants,
    named_assumptions,
    native_goal_syntax,
    translation_check,
  })
}

///|
fn q07c_render_native_goal_syntax(
  row : Q07ContractRowIR,
  backend : Q07ProverBackendKind,
) -> String {
  let sb = StringBuilder(capacity=512)
  match backend {
    Q07ProverLean4 => {
      sb.write_string("-- silverfire-goal row_id=")
      sb.write_string(row.id)
      sb.write_string(" interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string("\n-- symbol: ")
      sb.write_string(row.symbol)
      sb.write_string(" :: ")
      sb.write_string(row.signature)
      sb.write_string("\ntheorem ")
      sb.write_string(row.stable_goal_alias)
      sb.write_string("\n")
      for i = 0; i < row.preconditions.length(); i = i + 1 {
        sb.write_string("  (h_pre_")
        sb.write_string(i.to_string())
        sb.write_string(" : ")
        sb.write_string(row.preconditions[i])
        sb.write_string(")\n")
      }
      sb.write_string("  : ")
      for i = 0; i < row.postconditions.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" /\\ ")
        }
        sb.write_string("(")
        sb.write_string(row.postconditions[i])
        sb.write_string(")")
      }
      sb.write_string(" := by exact ?_obligation")
    }
    Q07ProverMoonProve => {
      sb.write_string("///| silverfire-goal ")
      sb.write_string(row.stable_goal_alias)
      sb.write_string(" row_id=")
      sb.write_string(row.id)
      sb.write_string(" interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string("\n")
      sb.write_string(row.signature)
      sb.write_string(" where {\n")
      if row.preconditions.length() > 0 {
        sb.write_string("  proof_require: ")
        for i = 0; i < row.preconditions.length(); i = i + 1 {
          if i > 0 {
            sb.write_string(" && ")
          }
          sb.write_string("(")
          sb.write_string(row.preconditions[i])
          sb.write_string(")")
        }
        sb.write_string(",\n")
      }
      sb.write_string("  proof_ensure: res => ")
      for i = 0; i < row.postconditions.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" && ")
        }
        sb.write_string("(")
        sb.write_string(row.postconditions[i])
        sb.write_string(")")
      }
      sb.write_string(",\n}")
    }
    Q07ProverEasyCrypt => {
      sb.write_string("(* silverfire-goal row_id=")
      sb.write_string(row.id)
      sb.write_string(" interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string(" symbol=")
      sb.write_string(row.symbol)
      sb.write_string(" *)\nlemma ")
      sb.write_string(row.stable_goal_alias)
      sb.write_string(" :\n  hoare [ M.")
      sb.write_string(row.symbol)
      sb.write_string(" : ")
      if row.preconditions.length() == 0 {
        sb.write_string("true")
      } else {
        for i = 0; i < row.preconditions.length(); i = i + 1 {
          if i > 0 {
            sb.write_string(" /\\ ")
          }
          sb.write_string("(")
          sb.write_string(row.preconditions[i])
          sb.write_string(")")
        }
      }
      sb.write_string(" ==> ")
      for i = 0; i < row.postconditions.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" /\\ ")
        }
        sb.write_string("(")
        sb.write_string(row.postconditions[i])
        sb.write_string(")")
      }
      sb.write_string(" ].")
    }
    Q07ProverQuint => {
      sb.write_string("// silverfire-goal row_id=")
      sb.write_string(row.id)
      sb.write_string(" interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string(" symbol=")
      sb.write_string(row.symbol)
      sb.write_string("\nval ")
      sb.write_string(row.stable_goal_alias)
      sb.write_string(": bool = (")
      if row.preconditions.length() == 0 {
        sb.write_string("true")
      } else {
        for i = 0; i < row.preconditions.length(); i = i + 1 {
          if i > 0 {
            sb.write_string(" and ")
          }
          sb.write_string("(")
          sb.write_string(row.preconditions[i])
          sb.write_string(")")
        }
      }
      sb.write_string(") implies (")
      for i = 0; i < row.postconditions.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" and ")
        }
        sb.write_string("(")
        sb.write_string(row.postconditions[i])
        sb.write_string(")")
      }
      sb.write_string(")")
    }
    Q07ProverVeil => {
      sb.write_string("-- silverfire-goal row_id=")
      sb.write_string(row.id)
      sb.write_string(" interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string(" symbol=")
      sb.write_string(row.symbol)
      sb.write_string("\nsafety [")
      sb.write_string(row.stable_goal_alias)
      sb.write_string("] ")
      if row.preconditions.length() > 0 {
        for i = 0; i < row.preconditions.length(); i = i + 1 {
          if i > 0 {
            sb.write_string(" /\\ ")
          }
          sb.write_string("(")
          sb.write_string(row.preconditions[i])
          sb.write_string(")")
        }
        sb.write_string(" -> ")
      }
      for i = 0; i < row.postconditions.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" /\\ ")
        }
        sb.write_string("(")
        sb.write_string(row.postconditions[i])
        sb.write_string(")")
      }
    }
    Q07ProverMars => {
      sb.write_string("-- silverfire-goal interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string("\nrequirement ")
      sb.write_string(row.stable_goal_alias)
      sb.write_string(" \"")
      sb.write_string(row.id)
      sb.write_string("\":\n  scope ")
      sb.write_string(row.scope)
      sb.write_string("\n")
      for i = 0; i < row.preconditions.length(); i = i + 1 {
        sb.write_string("  WHERE pre_")
        sb.write_string(i.to_string())
        sb.write_string(" : `")
        sb.write_string(row.preconditions[i])
        sb.write_string("`\n")
      }
      sb.write_string("  THE `")
      sb.write_string(row.symbol)
      sb.write_string("` SHALL PROVE `")
      for i = 0; i < row.postconditions.length(); i = i + 1 {
        if i > 0 {
          sb.write_string(" && ")
        }
        sb.write_string(row.postconditions[i])
      }
      sb.write_string("`\nend")
    }
    Q07ProverCbmc => {
      sb.write_string("/* silverfire-goal ")
      sb.write_string(row.stable_goal_alias)
      sb.write_string(" row_id=")
      sb.write_string(row.id)
      sb.write_string(" interface_digest=")
      sb.write_string(row.interface_digest)
      sb.write_string(" contract_digest=")
      sb.write_string(row.contract_digest)
      sb.write_string(" */\nvoid cbmc_harness_")
      sb.write_string(row.symbol)
      sb.write_string("(void) {\n")
      for pre in row.preconditions {
        sb.write_string("  __CPROVER_assume(")
        sb.write_string(pre)
        sb.write_string(");\n")
      }
      for post in row.postconditions {
        sb.write_string("  __CPROVER_assert(")
        sb.write_string(post)
        sb.write_string(", \"")
        sb.write_string(row.stable_goal_alias)
        sb.write_string("\");\n")
      }
      sb.write_string("}")
    }
  }
  sb.to_string()
}

///|
/// Project a validated `Q07ContractRowIR` into a backend-specific
/// `Q07ProjectedProverGoal` (`Q07-06`, `Q07-07`).
/// Governed directly by `@proofs.q07_prover_goal_projection_admissible`.
pub fn q07_project_contract_row_to_prover_goal(
  row : Q07ContractRowIR,
  backend : Q07ProverBackendKind,
) -> Result[Q07ProjectedProverGoal, Q07ContractIrError] {
  match q07_validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let native_goal_syntax = q07c_render_native_goal_syntax(row, backend)
  let has_whyml = q07_detect_whyml_contract_format(native_goal_syntax) ||
    q07_row_contains_whyml_format(row)
  let goal_digest = t08_sha256_utf8_hex(native_goal_syntax)
  let src_def_digest = q07_compute_source_definition_digest(row)
  let chk_draft : Q07DefinitionTranslationCheck = {
    check_id: "tc:" + row.id + ":" + backend.as_str(),
    row_id: row.id,
    stable_goal_alias: row.stable_goal_alias,
    target: row.target,
    symbol: row.symbol,
    backend: backend.as_str(),
    source_definition_digest: src_def_digest,
    projected_goal_digest: goal_digest,
    expected_interface_digest: row.interface_digest,
    expected_contract_digest: row.contract_digest,
    signature_preserved: true,
    precondition_count_source: row.preconditions.length(),
    precondition_count_projected: row.preconditions.length(),
    postcondition_count_source: row.postconditions.length(),
    postcondition_count_projected: row.postconditions.length(),
    check_digest: "",
  }
  let chk : Q07DefinitionTranslationCheck = {
    ..chk_draft,
    check_digest: q07_compute_translation_check_digest(chk_draft),
  }
  let goal : Q07ProjectedProverGoal = {
    schema: Q07_PROVER_GOAL_SCHEMA_V1,
    backend,
    row_id: row.id,
    target: row.target,
    module_path: row.module_path,
    symbol: row.symbol,
    stable_goal_alias: row.stable_goal_alias,
    interface_digest: row.interface_digest,
    source_digest: row.source_digest,
    tree_oid: row.tree_oid,
    contract_digest: row.contract_digest,
    scope: row.scope,
    signature: row.signature,
    semantic_profile: row.semantic_profile,
    preconditions: row.preconditions,
    postconditions: row.postconditions,
    guarantees: row.guarantees,
    invariants: row.invariants,
    named_assumptions: row.named_assumptions,
    native_goal_syntax,
    translation_check: Some(chk),
  }
  let identity_preserved = goal.row_id == row.id &&
    goal.stable_goal_alias == row.stable_goal_alias &&
    goal.interface_digest == row.interface_digest &&
    goal.contract_digest == row.contract_digest &&
    goal.target == row.target &&
    goal.symbol == row.symbol
  if !@proofs.q07_prover_goal_projection_admissible(
      true,
      true,
      true,
      identity_preserved,
      row.preconditions.length(),
      goal.preconditions.length(),
      row.postconditions.length(),
      goal.postconditions.length(),
      has_whyml,
    ) {
    if has_whyml {
      return Err(
        WhymlContractRowForbidden(
          "projected goal contains forbidden WhyML format markers",
        ),
      )
    }
    return Err(
      TranslationCheckFailed(
        "prover goal projection failed kernel admissibility check",
      ),
    )
  }
  Ok(goal)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07NativeProverGoalInput {
  backend : Q07ProverBackendKind
  id : String
  target : String
  module_path : String
  symbol : String
  stable_goal_alias : String
  tree_oid : String
  scope : String
  signature : String
  semantic_profile : String
  preconditions : Array[String]
  guarantees : Array[String]
  invariants : Array[String]
  effects : Array[String]
  named_assumptions : Array[String]
  native_prover_syntax : String
}

///|
pub fn q07_project_native_prover_goal_to_contract_row(
  input : Q07NativeProverGoalInput,
) -> Result[Q07ContractRowIR, Q07ContractIrError] {
  let syn_has_whyml = q07_detect_whyml_contract_format(
    input.native_prover_syntax,
  )
  if !@proofs.q07_whyml_format_rejected(true, syn_has_whyml) {
    return Err(
      WhymlContractRowForbidden("native prover goal uses forbidden WhyML format"),
    )
  }
  if dp_is_blank(input.native_prover_syntax) {
    return Err(
      UnprojectedRawProverOutput("native_prover_syntax must be non-empty"),
    )
  }
  let iface_digest = q07_compute_interface_digest_canonical(
    input.target,
    input.module_path,
    input.symbol,
    input.signature,
  )
  let src_digest = t08_sha256_utf8_hex(input.native_prover_syntax)
  let base_row = q07_make_contract_row_ir(
    id=input.id,
    target=input.target,
    module_path=input.module_path,
    symbol=input.symbol,
    stable_goal_alias=input.stable_goal_alias,
    interface_digest=iface_digest,
    source_digest=src_digest,
    tree_oid=input.tree_oid,
    scope=input.scope,
    signature=input.signature,
    semantic_profile=input.semantic_profile,
    preconditions=input.preconditions,
    postconditions=input.guarantees,
    invariants=input.invariants,
    effects=input.effects,
    named_assumptions=input.named_assumptions,
    source_prover_syntax=input.native_prover_syntax,
  )
  match q07_validate_contract_row_ir(base_row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let chk_draft : Q07DefinitionTranslationCheck = {
    check_id: "tc:" + base_row.id + ":" + input.backend.as_str(),
    row_id: base_row.id,
    stable_goal_alias: base_row.stable_goal_alias,
    target: base_row.target,
    symbol: base_row.symbol,
    backend: input.backend.as_str(),
    source_definition_digest: src_digest,
    projected_goal_digest: base_row.contract_digest,
    expected_interface_digest: base_row.interface_digest,
    expected_contract_digest: base_row.contract_digest,
    signature_preserved: true,
    precondition_count_source: input.preconditions.length(),
    precondition_count_projected: base_row.preconditions.length(),
    postcondition_count_source: input.guarantees.length(),
    postcondition_count_projected: base_row.guarantees.length(),
    check_digest: "",
  }
  let chk : Q07DefinitionTranslationCheck = {
    ..chk_draft,
    check_digest: q07_compute_translation_check_digest(chk_draft),
  }
  let projected_row : Q07ContractRowIR = {
    ..base_row,
    translation_check: Some(chk),
  }
  if !@proofs.q07_prover_goal_projection_admissible(
      true,
      true,
      true,
      true,
      input.preconditions.length(),
      projected_row.preconditions.length(),
      input.guarantees.length(),
      projected_row.guarantees.length(),
      q07_row_contains_whyml_format(projected_row),
    ) {
    return Err(
      TranslationCheckFailed(
        "native prover goal projection failed kernel admissibility check",
      ),
    )
  }
  Ok(projected_row)
}

///|
pub fn q07_verify_projected_row_translation_check(
  row : Q07ContractRowIR,
) -> Result[Unit, Q07ContractIrError] {
  match q07_validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match row.translation_check {
    None => {
      let _ = row.id
      if !@proofs.q07_definition_translation_admissible(
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          false,
          row.preconditions.length(),
          0,
          row.postconditions.length(),
          0,
          false,
          false,
        ) {
        return Err(
          MissingTranslationCheck(
            "projected ContractRowIR '" +
            row.id +
            "' lacks a per-definition translation_check",
          ),
        )
      }
      Err(MissingTranslationCheck("missing translation_check"))
    }
    Some(chk) => {
      let row_id_ok = chk.row_id == row.id
      let alias_ok = chk.stable_goal_alias == row.stable_goal_alias
      let sig_ok = chk.signature_preserved &&
        chk.target == row.target &&
        chk.symbol == row.symbol
      let iface_ok = chk.expected_interface_digest == row.interface_digest
      let contract_ok = chk.expected_contract_digest == row.contract_digest
      let goal_ok = dp_is_lower_hex_64(chk.projected_goal_digest) &&
        dp_is_lower_hex_64(chk.source_definition_digest) &&
        (if row.source_prover_syntax != "" {
          chk.source_definition_digest ==
          t08_sha256_utf8_hex(row.source_prover_syntax) &&
          chk.source_definition_digest == row.source_digest &&
          chk.projected_goal_digest == row.contract_digest
        } else {
          true
        })
      let chk_digest_ok = chk.check_digest ==
        q07_compute_translation_check_digest(chk)
      let pre_src = if chk.precondition_count_source < 0 {
        0
      } else {
        chk.precondition_count_source
      }
      let pre_proj = if chk.precondition_count_projected < 0 {
        0
      } else {
        chk.precondition_count_projected
      }
      let post_src = if chk.postcondition_count_source < 0 {
        0
      } else {
        chk.postcondition_count_source
      }
      let post_proj = if chk.postcondition_count_projected < 0 {
        0
      } else {
        chk.postcondition_count_projected
      }
      let pre_exact = chk.precondition_count_source == row.preconditions.length() &&
        chk.precondition_count_projected == row.preconditions.length()
      let post_exact = chk.postcondition_count_source ==
        row.postconditions.length() &&
        chk.postcondition_count_projected == row.postconditions.length()
      if !@proofs.q07_definition_translation_admissible(
          true, row_id_ok, alias_ok, sig_ok, iface_ok, contract_ok, goal_ok,
          chk_digest_ok, pre_src, pre_proj, post_src, post_proj, pre_exact,
          post_exact,
        ) {
        return Err(
          TranslationCheckFailed(
            "per-definition translation_check mismatch for row '" + row.id + "'",
          ),
        )
      }
      Ok(())
    }
  }
}

///|
pub fn q07_validate_prover_intake_payload(
  raw_payload : String,
) -> Result[Q07ContractRowIR, Q07ContractIrError] {
  let raw_has_whyml = q07_detect_whyml_contract_format(raw_payload)
  if !@proofs.q07_whyml_format_rejected(true, raw_has_whyml) {
    return Err(
      WhymlContractRowForbidden("prover intake rejected WhyML contract row payload"),
    )
  }
  let is_raw_prover = q07c_looks_like_raw_prover_text(raw_payload)
  if !@proofs.q07_prover_goal_projection_admissible(
      !is_raw_prover, true, !is_raw_prover, !is_raw_prover, 0, 0, 1, 1, false,
    ) {
    return Err(
      UnprojectedRawProverOutput(
        "prover adapter returned raw prover text instead of a silverfire-contract-ir/1 ContractRowIR",
      ),
    )
  }
  let row = match q07_parse_contract_row_ir_json(raw_payload) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match q07_verify_projected_row_translation_check(row) {
    Ok(_) => Ok(row)
    Err(e) => Err(e)
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07TranslationCheckResult {
  verdict : EvidenceVerdict
  row_id : String
  backend : String
  reasons : Array[String]
}

///|
/// Strip all line and (possibly nested) block comments for `backend` while
/// preserving string literals (`"..."`) and MARS backtick spans (`` `...` ``).
/// Fails closed on unclosed block comments (`W3-08`).
fn q07c_strip_backend_comments(
  src : String,
  backend : Q07ProverBackendKind,
) -> Result[String, String] {
  let use_dash_comment = backend == Q07ProverLean4 ||
    backend == Q07ProverVeil ||
    backend == Q07ProverMars
  let use_slash_comment = backend == Q07ProverMoonProve ||
    backend == Q07ProverQuint ||
    backend == Q07ProverCbmc
  let use_ec_comment = backend == Q07ProverEasyCrypt
  let use_backtick = backend == Q07ProverMars
  let sb = StringBuilder(capacity=src.length())
  let n = src.length()
  let mut i = 0
  let mut in_str = false
  let mut in_bt = false
  let mut block_depth = 0
  while i < n {
    let cu = src.code_unit_at(i).to_int()
    let next = if i + 1 < n { src.code_unit_at(i + 1).to_int() } else { -1 }
    if block_depth > 0 {
      if use_dash_comment && cu == 0x2F && next == 0x2D {
        block_depth = block_depth + 1
        i = i + 2
      } else if use_dash_comment && cu == 0x2D && next == 0x2F {
        block_depth = block_depth - 1
        if block_depth == 0 {
          sb.write_char(' ')
        }
        i = i + 2
      } else if use_slash_comment && cu == 0x2A && next == 0x2F {
        block_depth = 0
        sb.write_char(' ')
        i = i + 2
      } else if use_ec_comment && cu == 0x28 && next == 0x2A {
        block_depth = block_depth + 1
        i = i + 2
      } else if use_ec_comment && cu == 0x2A && next == 0x29 {
        block_depth = block_depth - 1
        if block_depth == 0 {
          sb.write_char(' ')
        }
        i = i + 2
      } else {
        i = i + 1
      }
      continue
    }
    if in_str {
      sb.write_char(Int::unsafe_to_char(cu))
      if cu == 0x5C && i + 1 < n {
        sb.write_char(Int::unsafe_to_char(next))
        i = i + 2
      } else {
        if cu == 0x22 {
          in_str = false
        }
        i = i + 1
      }
      continue
    }
    if in_bt {
      sb.write_char(Int::unsafe_to_char(cu))
      if cu == 0x60 {
        in_bt = false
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
    if use_backtick && cu == 0x60 {
      in_bt = true
      sb.write_char('`')
      i = i + 1
      continue
    }
    if use_dash_comment && cu == 0x2D && next == 0x2D {
      i = i + 2
      while i < n && src.code_unit_at(i).to_int() != 0x0A {
        i = i + 1
      }
      sb.write_char(' ')
      continue
    }
    if use_dash_comment && cu == 0x2F && next == 0x2D {
      block_depth = 1
      i = i + 2
      continue
    }
    if use_slash_comment && cu == 0x2F && next == 0x2F {
      i = i + 2
      while i < n && src.code_unit_at(i).to_int() != 0x0A {
        i = i + 1
      }
      sb.write_char(' ')
      continue
    }
    if use_slash_comment && cu == 0x2F && next == 0x2A {
      block_depth = 1
      i = i + 2
      continue
    }
    if use_ec_comment && cu == 0x28 && next == 0x2A {
      block_depth = 1
      i = i + 2
      continue
    }
    sb.write_char(Int::unsafe_to_char(cu))
    i = i + 1
  }
  if block_depth != 0 {
    return Err("unclosed-block-comment-in-projected-goal")
  }
  Ok(sb.to_string())
}

///|
/// Verify per-definition translation from `Q07ContractRowIR` to
/// `Q07ProjectedProverGoal` (`Q07-07`, `W3-08`).
/// Reconstructs the expected canonical backend goal, strips comments from both
/// actual and expected native syntax, and verifies exact proposition equality.
/// Governed directly by `@proofs.q07_definition_translation_admissible`.
pub fn q07_verify_definition_translation(
  row : Q07ContractRowIR,
  projected : Q07ProjectedProverGoal,
) -> Q07TranslationCheckResult {
  let reasons : Array[String] = []
  match q07_validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => {
      reasons.push("source-row-invalid: " + e.to_string())
      return {
        verdict: Failed,
        row_id: row.id,
        backend: projected.backend.as_str(),
        reasons,
      }
    }
  }
  let has_whyml = q07_detect_whyml_contract_format(projected.native_goal_syntax)
  if !@proofs.q07_whyml_format_rejected(true, has_whyml) {
    reasons.push("whyml-contract-row-forbidden: projected goal contains WhyML")
    return {
      verdict: Failed,
      row_id: row.id,
      backend: projected.backend.as_str(),
      reasons,
    }
  }
  let expected_syntax = q07c_render_native_goal_syntax(row, projected.backend)
  let (actual_code, expected_code, prop_structure_ok) = match
    (
      q07c_strip_backend_comments(projected.native_goal_syntax, projected.backend),
      q07c_strip_backend_comments(expected_syntax, projected.backend),
    ) {
    (Ok(act), Ok(exp)) => {
      let norm_act = q07c_normalize_ws(act)
      let norm_exp = q07c_normalize_ws(exp)
      let matched = norm_act == norm_exp && norm_act != ""
      if !matched {
        reasons.push(
          "Q07[goal-proposition-mismatch]: comment-stripped backend goal does not match canonical proposition for '" +
          row.id +
          "'",
        )
      }
      (norm_act, norm_exp, matched)
    }
    (Err(e), _) => {
      reasons.push("Q07[goal-comment-error]: " + e)
      ("", "", false)
    }
    (_, Err(e)) => {
      reasons.push("Q07[expected-goal-comment-error]: " + e)
      ("", "", false)
    }
  }
  let _ = expected_code
  let (has_chk, chk_row_ok, chk_alias_ok, chk_sig_ok, chk_iface_ok, chk_contract_ok, chk_goal_ok, chk_digest_ok, pre_src, pre_proj, post_src, post_proj) = match
    projected.translation_check {
    None => {
      reasons.push(
        "missing-translation-check: projected goal carries no DefinitionTranslationCheck",
      )
      (
        false,
        false,
        false,
        false,
        false,
        false,
        false,
        false,
        row.preconditions.length(),
        projected.preconditions.length(),
        row.postconditions.length(),
        projected.postconditions.length(),
      )
    }
    Some(chk) => {
      let actual_goal_sha = t08_sha256_utf8_hex(projected.native_goal_syntax)
      let expected_chk_sha = q07_compute_translation_check_digest(chk)
      let r_ok = chk.row_id == row.id && projected.row_id == row.id
      if !r_ok {
        reasons.push("row-id-mismatch")
      }
      let alias_in_syntax = if projected.backend == Q07ProverMoonProve {
        projected.native_goal_syntax.contains(row.stable_goal_alias)
      } else {
        actual_code.contains(row.stable_goal_alias)
      }
      let a_ok = chk.stable_goal_alias == row.stable_goal_alias &&
        projected.stable_goal_alias == row.stable_goal_alias &&
        alias_in_syntax
      if !a_ok {
        reasons.push("stable-goal-alias-mismatch")
      }
      let s_ok = chk.signature_preserved &&
        q07c_normalize_ws(projected.signature) ==
        q07c_normalize_ws(row.signature) &&
        chk.target == row.target &&
        projected.target == row.target &&
        projected.module_path == row.module_path &&
        projected.scope == row.scope &&
        projected.semantic_profile == row.semantic_profile &&
        chk.symbol == row.symbol &&
        projected.symbol == row.symbol &&
        chk.source_definition_digest ==
        q07_compute_source_definition_digest(row)
      if !s_ok {
        reasons.push("signature-or-symbol-mismatch")
      }
      let i_ok = chk.expected_interface_digest == row.interface_digest &&
        projected.interface_digest == row.interface_digest
      if !i_ok {
        reasons.push("interface-digest-mismatch")
      }
      let c_ok = chk.expected_contract_digest == row.contract_digest &&
        projected.contract_digest == row.contract_digest
      if !c_ok {
        reasons.push("contract-digest-mismatch")
      }
      let g_ok = chk.projected_goal_digest == actual_goal_sha &&
        chk.backend == projected.backend.as_str() &&
        prop_structure_ok
      if chk.projected_goal_digest != actual_goal_sha ||
        chk.backend != projected.backend.as_str() {
        reasons.push("projected-goal-digest-mismatch")
      }
      let d_ok = chk.check_digest == expected_chk_sha
      if !d_ok {
        reasons.push("translation-check-digest-mismatch")
      }
      let ps = if chk.precondition_count_source < 0 {
        0
      } else {
        chk.precondition_count_source
      }
      let pp = if chk.precondition_count_projected < 0 {
        0
      } else {
        chk.precondition_count_projected
      }
      let qs = if chk.postcondition_count_source < 0 {
        0
      } else {
        chk.postcondition_count_source
      }
      let qp = if chk.postcondition_count_projected < 0 {
        0
      } else {
        chk.postcondition_count_projected
      }
      (true, r_ok, a_ok, s_ok, i_ok, c_ok, g_ok, d_ok, ps, pp, qs, qp)
    }
  }

  let mut pre_exact = q07c_str_array_eq(
      row.preconditions,
      projected.preconditions,
    ) &&
    pre_src == row.preconditions.length() &&
    pre_proj == projected.preconditions.length() &&
    prop_structure_ok
  for pre in row.preconditions {
    if !actual_code.contains(q07c_normalize_ws(pre)) {
      pre_exact = false
    }
  }
  if !pre_exact {
    reasons.push("preconditions-dropped-or-altered")
  }

  let mut post_exact = q07c_str_array_eq(
      row.postconditions,
      projected.postconditions,
    ) &&
    q07c_str_array_eq(row.guarantees, projected.guarantees) &&
    post_src == row.postconditions.length() &&
    post_proj == projected.postconditions.length() &&
    prop_structure_ok
  for post in row.postconditions {
    if !actual_code.contains(q07c_normalize_ws(post)) {
      post_exact = false
    }
  }
  if !post_exact {
    reasons.push("postconditions-dropped-or-altered")
  }

  let ok = @proofs.q07_definition_translation_admissible(
    has_chk, chk_row_ok, chk_alias_ok, chk_sig_ok, chk_iface_ok, chk_contract_ok,
    chk_goal_ok, chk_digest_ok, pre_src, pre_proj, post_src, post_proj,
    pre_exact, post_exact,
  )
  let verdict = if ok { Passed } else { Failed }
  { verdict, row_id: row.id, backend: projected.backend.as_str(), reasons }
}

// ---------------------------------------------------------------------------
// Q07-08: Caller Binding Strictly by Interface Digest (never BodyDigest)
// ---------------------------------------------------------------------------

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07CallerBindingResult {
  verdict : EvidenceVerdict
  caller_row_id : String
  bound_count : Int
  rejected_count : Int
  reasons : Array[String]
}

///|
/// Bind caller contract dependencies strictly by callee row id + canonical
/// `interface_digest` and `contract_digest` (`Q07-08`).
/// Governed directly by `@proofs.q07_caller_interface_binding_admissible` and
/// `@proofs.q07_caller_binding_aggregate_admissible`.
pub fn q07_bind_caller_to_interface_digest(
  caller : Q07ContractRowIR,
  callees : Array[Q07ContractRowIR],
  known_body_digests? : Map[String, String] = Map([]),
) -> Q07CallerBindingResult {
  let reasons : Array[String] = []
  let caller_valid = match q07_validate_contract_row_ir(caller) {
    Ok(_) => true
    Err(e) => {
      reasons.push("caller-row-invalid: " + e.to_string())
      false
    }
  }

  let callee_map : Map[String, Q07ContractRowIR] = Map([])
  let conflicting_callees : Map[String, Bool] = Map([])
  for c in callees {
    match q07_validate_contract_row_ir(c) {
      Ok(_) =>
        match callee_map.get(c.id) {
          Some(prev) =>
            if prev.interface_digest != c.interface_digest ||
              prev.contract_digest != c.contract_digest {
              conflicting_callees[c.id] = true
              reasons.push(
                "conflicting-callee-row-id: duplicate callee '" +
                c.id +
                "' with mismatched digests",
              )
            }
          None => callee_map[c.id] = c
        }
      Err(e) => reasons.push("callee-row-invalid(" + c.id + "): " + e.to_string())
    }
  }

  let bound_dep_ids : Map[String, Bool] = Map([])
  for dep in caller.dependencies {
    if !dp_is_blank(dep.callee_row_id) {
      bound_dep_ids[dep.callee_row_id] = true
    }
  }
  let mut unbound_uses_count = 0
  for u in caller.uses {
    if !bound_dep_ids.contains(u) {
      unbound_uses_count = unbound_uses_count + 1
      reasons.push(
        "unbound-name-only-reference: uses '" +
        u +
        "' lacks an interface_digest dependency binding",
      )
    }
  }
  for u in caller.uses_any {
    if !bound_dep_ids.contains(u) {
      unbound_uses_count = unbound_uses_count + 1
      reasons.push(
        "unbound-name-only-reference: uses_any '" +
        u +
        "' lacks an interface_digest dependency binding",
      )
    }
  }

  let mut bound_count = 0
  let mut rejected_count = 0

  for dep in caller.dependencies {
    let kind_low = q07c_ascii_lower(q07c_trim(dep.digest_kind))
    let uses_iface_kind = kind_low == Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST
    let uses_body_kind = kind_low == "body_digest" ||
      kind_low == "bodydigest" ||
      kind_low == "source_digest" ||
      kind_low == "sourcedigest"
    let has_nonempty_digests = dp_is_lower_hex_64(dep.callee_interface_digest) &&
      dp_is_lower_hex_64(dep.callee_contract_digest)

    let body_hit_external = match known_body_digests.get(dep.callee_row_id) {
      Some(bd) =>
        bd != "" &&
        (dep.callee_interface_digest == bd || dep.callee_contract_digest == bd)
      None => false
    }
    let (callee_found, iface_matches, contract_matches, cites_body) = if conflicting_callees.contains(
        dep.callee_row_id,
      ) {
      (false, false, false, body_hit_external)
    } else {
      match callee_map.get(dep.callee_row_id) {
        None => (false, false, false, body_hit_external)
        Some(callee) => {
          let expected_callee_iface = q07_compute_interface_digest_canonical(
            callee.target,
            callee.module_path,
            callee.symbol,
            callee.signature,
            memory_footprint=callee.memory_footprint,
            alias_discipline=callee.alias_discipline,
            representation_layout=callee.representation_layout,
            foreign_contract_ref=callee.foreign_contract_ref,
          )
          let im = callee.interface_digest == expected_callee_iface &&
            dep.callee_interface_digest == expected_callee_iface
          let cm = dep.callee_contract_digest == callee.contract_digest
          let body_hit_known = match known_body_digests.get(callee.id) {
            Some(bd) =>
              bd != "" &&
              (dep.callee_interface_digest == bd ||
              dep.callee_contract_digest == bd)
            None => false
          }
          let body_hit_src = dep.callee_interface_digest == callee.source_digest ||
            dep.callee_contract_digest == callee.source_digest
          (true, im, cm, body_hit_known || body_hit_src)
        }
      }
    }

    if @proofs.q07_caller_interface_binding_admissible(
        callee_found, uses_iface_kind, uses_body_kind, has_nonempty_digests,
        iface_matches, contract_matches, cites_body,
      ) {
      bound_count = bound_count + 1
    } else {
      rejected_count = rejected_count + 1
      if uses_body_kind || cites_body {
        reasons.push(
          "body-digest-binding-forbidden: caller '" +
          caller.id +
          "' cites BodyDigest for callee '" +
          dep.callee_row_id +
          "'",
        )
      } else if !has_nonempty_digests {
        reasons.push(
          "unbound-name-only-reference: caller '" +
          caller.id +
          "' references callee '" +
          dep.callee_row_id +
          "' without valid 64-hex interface_digest and contract_digest",
        )
      } else if !callee_found {
        reasons.push("unknown-callee-row-id: '" + dep.callee_row_id + "'")
      } else if !uses_iface_kind {
        reasons.push(
          "invalid-digest-kind: expected 'interface_digest', got '" +
          dep.digest_kind +
          "'",
        )
      } else if !iface_matches {
        reasons.push(
          "stale-interface-digest: caller '" +
          caller.id +
          "' interface_digest mismatch for callee '" +
          dep.callee_row_id +
          "'",
        )
      } else {
        reasons.push(
          "stale-contract-digest: caller '" +
          caller.id +
          "' contract_digest mismatch for callee '" +
          dep.callee_row_id +
          "'",
        )
      }
    }
  }

  let ok = @proofs.q07_caller_binding_aggregate_admissible(
    caller_valid, unbound_uses_count, rejected_count,
  )
  let verdict = if ok { Passed } else { Failed }
  {
    verdict,
    caller_row_id: caller.id,
    bound_count,
    rejected_count: rejected_count + unbound_uses_count,
    reasons,
  }
}

// ---------------------------------------------------------------------------
// Q07-02 & Q07-03: Uniform LanguageAdapter Trait, Registry, MoonBit & Jasmin Adapters
// ---------------------------------------------------------------------------

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07AdapterSelfCheckReport {
  adapter_id : String
  target_language : String
  verdict : EvidenceVerdict
  rows_checked : Int
  detail : String
}

///|
pub(open) trait Q07LanguageAdapter {
  adapter_id(Self) -> String
  target_language(Self) -> String
  supported_extensions(Self) -> Array[String]
  self_check(Self) -> Result[Q07AdapterSelfCheckReport, Q07ContractIrError]
  compute_interface_digest(Self, String, String, String) -> Result[
    String,
    Q07ContractIrError,
  ]
  parse_contract_rows(Self, String, String, String) -> Result[
    Array[Q07ContractRowIR],
    Q07ContractIrError,
  ]
  emit_contract_row_ir(Self, Q07ContractRowIR) -> Result[
    String,
    Q07ContractIrError,
  ]
  project_prover_goal(Self, Q07ContractRowIR, Q07ProverBackendKind) -> Result[
    Q07ProjectedProverGoal,
    Q07ContractIrError,
  ]
  check_definition_translation(Self, Q07ContractRowIR, Q07ProjectedProverGoal) -> Q07TranslationCheckResult
}

///|
pub struct Q07LanguageAdapterRegistry {
  priv adapters : Map[String, &Q07LanguageAdapter]
  priv order : Array[String]
}

///|
pub fn Q07LanguageAdapterRegistry::new() -> Q07LanguageAdapterRegistry {
  { adapters: Map([]), order: [] }
}

///|
pub fn Q07LanguageAdapterRegistry::register(
  self : Q07LanguageAdapterRegistry,
  adapter : &Q07LanguageAdapter,
) -> Result[Unit, Q07ContractIrError] {
  let lang = q07c_ascii_lower(q07c_trim(adapter.target_language()))
  let aid = q07c_trim(adapter.adapter_id())
  if lang == "" || aid == "" {
    return Err(
      AdapterParseError(
        "LanguageAdapter adapter_id and target_language must be non-empty",
      ),
    )
  }
  let has_whyml = q07_contains_whyml_token(lang) ||
    q07_contains_whyml_token(aid)
  if !@proofs.q07_whyml_format_rejected(true, has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "cannot register WhyML as a ContractRowIR LanguageAdapter",
      ),
    )
  }
  if self.adapters.contains(lang) {
    return Err(DuplicateLanguageAdapter(lang))
  }
  self.adapters[lang] = adapter
  self.order.push(lang)
  Ok(())
}

///|
pub fn Q07LanguageAdapterRegistry::has_adapter(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
) -> Bool {
  self.adapters.contains(q07c_ascii_lower(q07c_trim(target_language)))
}

///|
pub fn Q07LanguageAdapterRegistry::registered_languages(
  self : Q07LanguageAdapterRegistry,
) -> Array[String] {
  let out : Array[String] = []
  for l in self.order {
    out.push(l)
  }
  out
}

///|
fn Q07LanguageAdapterRegistry::resolve_adapter(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
) -> Result[&Q07LanguageAdapter, Q07ContractIrError] {
  let key = q07c_ascii_lower(q07c_trim(target_language))
  let found = self.adapters.get(key)
  let has = match found {
    Some(_) => true
    None => false
  }
  if !@proofs.q07_language_adapter_boundary_admissible(has, true, 0) {
    return Err(AdapterNotRegistered(target_language))
  }
  match found {
    Some(a) => Ok(a)
    None => Err(AdapterNotRegistered(target_language))
  }
}

///|
pub fn Q07LanguageAdapterRegistry::parse_contract_rows(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
  source_path : String,
  source_text : String,
  tree_oid : String,
) -> Result[Array[Q07ContractRowIR], Q07ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let rows = match
    adapter.parse_contract_rows(source_path, source_text, tree_oid) {
    Ok(rs) => rs
    Err(e) => return Err(e)
  }
  for r in rows {
    match q07_validate_contract_row_ir(r) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(rows)
}

///|
pub fn Q07LanguageAdapterRegistry::emit_contract_row_ir(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
  row : Q07ContractRowIR,
) -> Result[String, Q07ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  match q07_validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  adapter.emit_contract_row_ir(row)
}

///|
pub fn Q07LanguageAdapterRegistry::project_prover_goal(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
  row : Q07ContractRowIR,
  backend : Q07ProverBackendKind,
) -> Result[Q07ProjectedProverGoal, Q07ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  adapter.project_prover_goal(row, backend)
}

///|
pub fn Q07LanguageAdapterRegistry::check_definition_translation(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
  row : Q07ContractRowIR,
  projected : Q07ProjectedProverGoal,
) -> Result[Q07TranslationCheckResult, Q07ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  Ok(adapter.check_definition_translation(row, projected))
}

///|
pub fn Q07LanguageAdapterRegistry::run_self_check(
  self : Q07LanguageAdapterRegistry,
  target_language : String,
) -> Result[Q07AdapterSelfCheckReport, Q07ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  adapter.self_check()
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07BoundaryAuditReport {
  verdict : EvidenceVerdict
  files_checked : Int
  violations : Array[String]
}

///|
/// Audit core orchestrator sources for hard-coded target-language branches (`Q07-02`).
/// Governed directly by `@proofs.q07_language_adapter_boundary_admissible`.
pub fn q07_audit_language_adapter_boundary(
  orchestrator_sources : Array[(String, String)],
) -> Q07BoundaryAuditReport {
  let violations : Array[String] = []
  let mut has_trait_dispatch = false
  for pair in orchestrator_sources {
    let (path, content) = pair
    if content.contains("LanguageAdapter") {
      has_trait_dispatch = true
    }
    let lines = q12_split_lines(content)
    for idx = 0; idx < lines.length(); idx = idx + 1 {
      let line = q07c_trim(lines[idx])
      if line == "" || line.has_prefix("//") {
        continue
      }
      if line.contains("== \"jasmin\"") ||
        line.contains("== \"moonbit\"") ||
        line.contains("== \"rust\"") ||
        line.contains("\"jasmin\" =>") ||
        line.contains("\"moonbit\" =>") ||
        line.contains("\"rust\" =>") ||
        line.contains(".has_suffix(\".jazz\")") ||
        line.contains("parse_jasmin_direct(") {
        violations.push(
          "direct-language-coupling: " +
          path +
          ":" +
          (idx + 1).to_string() +
          " hard-codes target language branch bypassing LanguageAdapter",
        )
      }
    }
  }
  let ok = @proofs.q07_language_adapter_boundary_admissible(
    orchestrator_sources.length() > 0,
    has_trait_dispatch,
    violations.length(),
  )
  let verdict = if ok { Passed } else { Failed }
  { verdict, files_checked: orchestrator_sources.length(), violations }
}

// ---------------------------------------------------------------------------
// Shipped MoonBit & Jasmin Adapters (`Q07-03`)
// ---------------------------------------------------------------------------

///|
fn q07c_is_valid_qualified_ident(sym : String) -> Bool {
  if sym == "" {
    return false
  }
  if sym.has_prefix(":") || sym.has_suffix(":") {
    return false
  }
  let mut i = 0
  let n = sym.length()
  while i < n {
    let cu = sym.code_unit_at(i).to_int()
    if cu == 0x3A {
      // ':' MUST appear strictly as '::' between identifier segments
      if i + 1 >= n || sym.code_unit_at(i + 1).to_int() != 0x3A {
        return false
      }
      if i + 2 < n && sym.code_unit_at(i + 2).to_int() == 0x3A {
        return false
      }
      i = i + 2
    } else if q12_is_ident_char(cu) {
      i = i + 1
    } else {
      return false
    }
  }
  true
}

///|
fn q07c_extract_ident_after(s : String, prefix : String) -> String {
  if !s.has_prefix(prefix) {
    return ""
  }
  let rest = q07c_trim(s[prefix.length():s.length()].to_owned())
  let sb = StringBuilder()
  let mut i = 0
  let n = rest.length()
  while i < n {
    let cu = rest.code_unit_at(i).to_int()
    if q12_is_ident_char(cu) {
      sb.write_char(Int::unsafe_to_char(cu))
      i = i + 1
    } else if cu == 0x3A && i + 1 < n && rest.code_unit_at(i + 1).to_int() == 0x3A {
      sb.write_string("::")
      i = i + 2
    } else {
      break
    }
  }
  let sym = sb.to_string()
  if q07c_is_valid_qualified_ident(sym) {
    sym
  } else {
    ""
  }
}

///|
fn q07c_norm_rel_path(path : String) -> String {
  let mut s = q07c_trim(path).replace(old="\\", new="/")
  while s.has_prefix("./") {
    s = s[2:s.length()].to_owned()
  }
  s
}

///|
fn q07c_parse_dep_annotation(
  raw : String,
) -> Result[Q07CallerDependencyRef, Q07ContractIrError] {
  let trimmed = q07c_trim(raw)
  if trimmed == "" {
    return Err(
      AdapterParseError("Q07[malformed-dep-annotation]: empty @dep annotation"),
    )
  }
  let has_pipe = trimmed.contains("|")
  let has_at = trimmed.contains("@")
  if (has_pipe && has_at) || (!has_pipe && !has_at) {
    return Err(
      AdapterParseError(
        "Q07[malformed-dep-annotation]: @dep must use consistent '|' or '@' separators: '" +
        trimmed +
        "'",
      ),
    )
  }
  let sep = if has_pipe { 0x7C } else { 0x40 }
  let parts : Array[String] = []
  let sb = StringBuilder()
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == sep {
      parts.push(q07c_trim(sb.to_string()))
      sb.reset()
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  parts.push(q07c_trim(sb.to_string()))
  let (callee_id, digest_kind, iface_dig, contract_dig) = if parts.length() == 4 {
    (parts[0], parts[1], parts[2], parts[3])
  } else if parts.length() == 3 {
    (parts[0], Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST, parts[1], parts[2])
  } else {
    return Err(
      AdapterParseError(
        "Q07[malformed-dep-annotation]: expected 3 or 4 fields in @dep '" +
        trimmed +
        "'",
      ),
    )
  }
  if dp_is_blank(callee_id) {
    return Err(
      AdapterParseError("Q07[malformed-dep-annotation]: blank callee row id"),
    )
  }
  if digest_kind == "body_digest" ||
    q07c_ascii_lower(digest_kind).contains("body") {
    return Err(
      BodyDigestBindingForbidden(
        "Q07[body-digest-binding-forbidden]: @dep cannot bind body_digest for '" +
        callee_id +
        "'",
      ),
    )
  }
  if digest_kind != Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST {
    return Err(
      AdapterParseError(
        "Q07[malformed-dep-annotation]: unsupported digest_kind '" +
        digest_kind +
        "'",
      ),
    )
  }
  if !dp_is_lower_hex_64(iface_dig) {
    return Err(
      InvalidDigestFormat(
        "Q07[malformed-dep-annotation]: invalid 64-hex interface_digest '" +
        iface_dig +
        "'",
      ),
    )
  }
  if !dp_is_lower_hex_64(contract_dig) {
    return Err(
      InvalidDigestFormat(
        "Q07[malformed-dep-annotation]: invalid 64-hex contract_digest '" +
        contract_dig +
        "'",
      ),
    )
  }
  Ok({
    callee_row_id: callee_id,
    digest_kind,
    callee_interface_digest: iface_dig,
    callee_contract_digest: contract_dig,
  })
}

///|
fn q07c_split_ws_tokens(s : String) -> Array[String] {
  let norm = q07c_normalize_ws(s)
  if norm == "" {
    return []
  }
  let out : Array[String] = []
  for part in norm.split(" ") {
    let t = q07c_trim(part.to_owned())
    if t != "" {
      out.push(t)
    }
  }
  out
}

///|
fn q07c_parse_jasmin_signature_abi(
  signature : String,
) -> Result[(Array[(String, String)], String), String] {
  let lp = match signature.find("(") {
    Some(idx) => idx
    None => return Err("missing '(' in Jasmin export signature")
  }
  let mut rp = -1
  for k = lp + 1; k < signature.length(); k = k + 1 {
    if signature.code_unit_at(k).to_int() == 0x29 {
      rp = k
      break
    }
  }
  if rp < 0 {
    return Err("missing ')' in Jasmin export signature")
  }
  let params_raw = q07c_trim(signature[lp + 1:rp].to_owned())
  let params : Array[(String, String)] = []
  if params_raw != "" {
    for chunk_view in params_raw.split(",") {
      let chunk = q07c_trim(chunk_view.to_owned())
      if chunk == "" {
        return Err("empty parameter clause in Jasmin export signature")
      }
      let toks = q07c_split_ws_tokens(chunk)
      if toks.length() < 2 {
        return Err("malformed Jasmin parameter '" + chunk + "'")
      }
      if toks[0] == "reg" || toks[0] == "stack" || toks[0] == "inline" {
        let mut type_end = 2
        if toks.length() >= 3 && (toks[1] == "const" || toks[1] == "ptr") {
          type_end = 3
        }
        if toks.length() <= type_end {
          return Err("missing parameter name in Jasmin parameter '" + chunk + "'")
        }
        let ty_sb = StringBuilder()
        for t_i = 0; t_i < type_end; t_i = t_i + 1 {
          if t_i > 0 {
            ty_sb.write_char(' ')
          }
          ty_sb.write_string(toks[t_i])
        }
        let ty_s = ty_sb.to_string()
        for n_i = type_end; n_i < toks.length(); n_i = n_i + 1 {
          params.push((ty_s, toks[n_i]))
        }
      } else {
        params.push((toks[0], toks[1]))
      }
    }
  }
  let after = q07c_trim(signature[rp + 1:signature.length()].to_owned())
  let ret_type = if after == "" {
    ""
  } else if after.has_prefix("->") {
    q07c_normalize_ws(after[2:after.length()].to_owned())
  } else {
    return Err("unexpected trailing tokens after ')' in Jasmin signature: '" + after + "'")
  }
  Ok((params, ret_type))
}

///|
fn q07c_parse_layout_params(
  layout : String,
) -> Result[Array[(String, String)], String] {
  let out : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  for entry_view in layout.split(";") {
    let entry = q07c_trim(entry_view.to_owned())
    if entry == "" {
      continue
    }
    let colon = match entry.find(":") {
      Some(idx) => idx
      None => return Err("representation_layout entry missing ':' -> '" + entry + "'")
    }
    let pname = q07c_trim(entry[0:colon].to_owned())
    let pspec = q07c_trim(entry[colon + 1:entry.length()].to_owned())
    if pname == "" || pspec == "" {
      return Err("representation_layout entry has blank name/spec -> '" + entry + "'")
    }
    if seen.contains(pname) {
      return Err("duplicate parameter '" + pname + "' in representation_layout")
    }
    seen[pname] = true
    out.push((pname, pspec))
  }
  if out.is_empty() {
    return Err("representation_layout must declare at least one parameter")
  }
  Ok(out)
}

///|
fn q07c_verify_jasmin_export_against_hint(
  source_path : String,
  sym : String,
  signature : String,
  h : Q07JasminFfiHint,
) -> Result[Unit, Q07ContractIrError] {
  let norm_src = q07c_norm_rel_path(source_path)
  let norm_hint = q07c_norm_rel_path(h.jasmin_source)
  if norm_hint == "" || norm_src != norm_hint {
    return Err(
      AdapterParseError(
        "Q07[jasmin-source-path-mismatch]: export '" +
        sym +
        "' in '" +
        source_path +
        "' does not match manifest jasmin_source '" +
        h.jasmin_source +
        "'",
      ),
    )
  }
  let (parsed_params, ret_type) = match q07c_parse_jasmin_signature_abi(signature) {
    Ok(v) => v
    Err(e) =>
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: export '" + sym + "': " + e,
        ),
      )
  }
  let expected_params = match q07c_parse_layout_params(h.representation_layout) {
    Ok(v) => v
    Err(e) =>
      return Err(
        AdapterParseError(
          "Q07[inconsistent-ffi-manifest]: contract '" +
          h.contract_name +
          "': " +
          e,
        ),
      )
  }
  if parsed_params.length() != expected_params.length() {
    return Err(
      AdapterParseError(
        "Q07[jasmin-signature-abi-mismatch]: export '" +
        sym +
        "' has " +
        parsed_params.length().to_string() +
        " param(s), manifest '" +
        h.contract_name +
        "' requires " +
        expected_params.length().to_string(),
      ),
    )
  }
  if h.abi_calling_convention == "sysv-amd64" && parsed_params.length() > 6 {
    return Err(
      AdapterParseError(
        "Q07[jasmin-signature-abi-mismatch]: sysv-amd64 export '" +
        sym +
        "' exceeds 6 register params",
      ),
    )
  }
  for k = 0; k < expected_params.length(); k = k + 1 {
    let (actual_ty, actual_name) = parsed_params[k]
    let (exp_name, exp_spec) = expected_params[k]
    if actual_name != exp_name {
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: export '" +
          sym +
          "' param #" +
          k.to_string() +
          " is '" +
          actual_name +
          "', manifest '" +
          h.contract_name +
          "' requires '" +
          exp_name +
          "'",
        ),
      )
    }
    if exp_spec.has_prefix("ptr(") &&
      (h.target_arch == "x86-64" || h.abi_calling_convention == "sysv-amd64") &&
      actual_ty != "reg u64" {
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: pointer param '" +
          actual_name +
          "' of export '" +
          sym +
          "' has type '" +
          actual_ty +
          "', expected 'reg u64'",
        ),
      )
    }
  }
  if h.result_contract.contains("return:void") {
    if ret_type != "" {
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: export '" +
          sym +
          "' declares return '" +
          ret_type +
          "', manifest requires return:void",
        ),
      )
    }
  } else if h.result_contract.contains("return:u64") {
    if ret_type != "reg u64" {
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: export '" +
          sym +
          "' declares return '" +
          ret_type +
          "', manifest requires 'reg u64'",
        ),
      )
    }
  } else if h.result_contract.contains("return:u32") {
    if ret_type != "reg u32" {
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: export '" +
          sym +
          "' declares return '" +
          ret_type +
          "', manifest requires 'reg u32'",
        ),
      )
    }
  }
  Ok(())
}

///|
fn q07c_find_fn_decl_symbol(line : String) -> (Bool, String) {
  let t = q07c_trim(line)
  if t.has_prefix("pub fn ") {
    (false, q07c_extract_ident_after(t, "pub fn "))
  } else if t.has_prefix("fn ") {
    (false, q07c_extract_ident_after(t, "fn "))
  } else if t.has_prefix("extern \"c\" fn ") {
    (true, q07c_extract_ident_after(t, "extern \"c\" fn "))
  } else if t.has_prefix("extern \"C\" fn ") {
    (true, q07c_extract_ident_after(t, "extern \"C\" fn "))
  } else if t.has_prefix("pub extern \"c\" fn ") {
    (true, q07c_extract_ident_after(t, "pub extern \"c\" fn "))
  } else if t.has_prefix("pub extern \"C\" fn ") {
    (true, q07c_extract_ident_after(t, "pub extern \"C\" fn "))
  } else {
    (false, "")
  }
}

///|
fn q07c_strip_doc_prefix(line : String) -> String? {
  let t = q07c_trim(line)
  if t.has_prefix("///") {
    Some(q07c_trim(t[3:t.length()].to_owned()))
  } else if t.has_prefix("//") {
    Some(q07c_trim(t[2:t.length()].to_owned()))
  } else {
    None
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07MoonBitLanguageAdapter {
  default_semantic_profile : String
}

///|
pub fn Q07MoonBitLanguageAdapter::new() -> Q07MoonBitLanguageAdapter {
  { default_semantic_profile: "moonbit-1.0-rc2" }
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with adapter_id(_self) {
  "silverfire-moonbit-adapter/1"
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with target_language(
  _self,
) {
  "moonbit"
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with supported_extensions(
  _self,
) {
  [".mbt", ".mbti", ".mbtp"]
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with compute_interface_digest(
  _self,
  source_path,
  symbol,
  signature,
) {
  if dp_is_blank(source_path) || dp_is_blank(symbol) || dp_is_blank(signature) {
    return Err(
      MissingIdentityField(
        "MoonBitLanguageAdapter.compute_interface_digest requires non-empty source_path, symbol, signature",
      ),
    )
  }
  Ok(
    q07_compute_interface_digest_canonical(
      "moonbit", source_path, symbol, signature,
    ),
  )
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with parse_contract_rows(
  self,
  source_path,
  source_text,
  tree_oid,
) {
  let src_has_whyml = q07_detect_whyml_contract_format(source_text) ||
    q07_contains_whyml_token(source_path)
  if !@proofs.q07_whyml_format_rejected(true, src_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "MoonBitLanguageAdapter rejects WhyML source/format in '" +
        source_path +
        "'",
      ),
    )
  }
  if !t08_is_valid_tree_oid(tree_oid) {
    return Err(InvalidDigestFormat("tree_oid must be 40-hex or 64-hex git OID"))
  }
  let src_digest = t08_sha256_utf8_hex(source_text)
  let lines = q12_split_lines(source_text)
  let n = lines.length()
  let rows : Array[Q07ContractRowIR] = []
  let seen_row_ids : Map[String, Bool] = Map([])
  let seen_goal_aliases : Map[String, Bool] = Map([])
  let seen_symbols : Map[String, Bool] = Map([])
  let mut doc_lines : Array[String] = []
  let mut i = 0
  while i < n {
    let raw_line = lines[i]
    let trimmed = q07c_trim(raw_line)
    if trimmed == "" || trimmed == "///|" {
      if trimmed == "///|" {
        doc_lines = []
      }
      i = i + 1
      continue
    }
    match q07c_strip_doc_prefix(raw_line) {
      Some(d) => {
        doc_lines.push(d)
        i = i + 1
        continue
      }
      None => ()
    }
    if trimmed.has_prefix("#") {
      i = i + 1
      continue
    }
    let (is_extern, sym) = q07c_find_fn_decl_symbol(raw_line)
    if sym == "" {
      doc_lines = []
      i = i + 1
      continue
    }
    let sig_sb = StringBuilder()
    let mut j = i
    let mut has_where = false
    while j < n {
      let ln = q07c_trim(lines[j])
      if ln.contains(" where {") ||
        ln.has_prefix("where {") ||
        ln.has_suffix(" where") ||
        ln == "where" {
        has_where = true
        let mut wpos = ln.length()
        for p = 0; p + 5 <= ln.length(); p = p + 1 {
          if ln[p:p + 5].to_owned() == "where" {
            wpos = p
            break
          }
        }
        if sig_sb.to_string().length() > 0 {
          sig_sb.write_char(' ')
        }
        sig_sb.write_string(q07c_trim(ln[0:wpos].to_owned()))
        break
      } else if ln.contains("{") {
        let mut bpos = ln.length()
        for p = 0; p < ln.length(); p = p + 1 {
          if ln.code_unit_at(p).to_int() == 0x7B {
            bpos = p
            break
          }
        }
        if sig_sb.to_string().length() > 0 {
          sig_sb.write_char(' ')
        }
        sig_sb.write_string(q07c_trim(ln[0:bpos].to_owned()))
        break
      } else {
        if sig_sb.to_string().length() > 0 {
          sig_sb.write_char(' ')
        }
        sig_sb.write_string(ln)
        if is_extern && ln.contains("=") {
          break
        }
      }
      j = j + 1
    }
    let signature = q07c_normalize_ws(sig_sb.to_string())

    let where_requires : Array[String] = []
    let where_ensures : Array[String] = []
    if has_where {
      let where_sb = StringBuilder()
      let mut depth = 0
      let mut started = false
      let mut wj = j
      while wj < n {
        let wln = lines[wj]
        for k = 0; k < wln.length(); k = k + 1 {
          let cu = wln.code_unit_at(k).to_int()
          if cu == 0x7B {
            depth = depth + 1
            started = true
          } else if cu == 0x7D {
            depth = depth - 1
          }
          if started && depth > 0 {
            where_sb.write_char(Int::unsafe_to_char(cu))
          }
        }
        if started && depth <= 0 {
          j = wj
          break
        }
        where_sb.write_char('\n')
        wj = wj + 1
      }
      let mut cur_kind = ""
      let clause_sb = StringBuilder()
      fn flush_clause() -> Unit {
        let c = q07c_normalize_ws(clause_sb.to_string())
        let c_clean = if c.has_suffix(",") {
          q07c_trim(c[0:c.length() - 1].to_owned())
        } else {
          c
        }
        if c_clean != "" {
          if cur_kind == "req" {
            where_requires.push(c_clean)
          } else if cur_kind == "ens" {
            where_ensures.push(c_clean)
          }
        }
        clause_sb.reset()
      }
      for wl in q12_split_lines(where_sb.to_string()) {
        let wt = q07c_trim(wl)
        if wt == "" || wt == "{" || wt == "}" {
          continue
        }
        if wt.has_prefix("proof_require:") {
          flush_clause()
          cur_kind = "req"
          clause_sb.write_string(q07c_trim(wt[14:wt.length()].to_owned()))
        } else if wt.has_prefix("proof_ensure:") {
          flush_clause()
          cur_kind = "ens"
          clause_sb.write_string(q07c_trim(wt[13:wt.length()].to_owned()))
        } else if cur_kind != "" {
          clause_sb.write_char(' ')
          clause_sb.write_string(wt)
        }
      }
      flush_clause()
    }

    let mut row_id = "row.moonbit." + sym
    let mut goal_alias = "sf.goal.moonbit." + sym
    let mut scope = "implementation"
    let mut semantic_profile = self.default_semantic_profile
    let preconditions : Array[String] = []
    let postconditions : Array[String] = []
    let invariants : Array[String] = []
    let effects : Array[String] = []
    let mut memory_footprint = if is_extern {
      "ffi:foreign_memory_contract"
    } else {
      "pure:no_heap_mutation"
    }
    let mut alias_discipline = if is_extern {
      "ffi_borrow_checked"
    } else {
      "immutable_value"
    }
    let mut representation_layout = "moonbit_canonical_abi"
    let mut foreign_contract_ref = "none"
    let named_assumptions : Array[String] = []
    let dependencies : Array[Q07CallerDependencyRef] = []
    let seen_dep_callees : Map[String, Q07CallerDependencyRef] = Map([])
    let uses : Array[String] = []
    let uses_any : Array[String] = []
    let mut seen_contract_id = false
    let mut seen_goal_alias = false
    let mut seen_scope = false
    let mut seen_semantic_profile = false
    let mut seen_memory_footprint = false
    let mut seen_alias_discipline = false
    let mut seen_representation_layout = false
    let mut seen_foreign_contract = false
    let mut has_contract_metadata = is_extern ||
      where_requires.length() > 0 ||
      where_ensures.length() > 0

    for d in doc_lines {
      if d.has_prefix("@contract-id ") || d == "@contract-id" {
        if seen_contract_id {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @contract-id on '" + sym + "'",
            ),
          )
        }
        let v = if d.length() > 13 { q07c_trim(d[13:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @contract-id on '" + sym + "'",
            ),
          )
        }
        seen_contract_id = true
        row_id = v
        has_contract_metadata = true
      } else if d.has_prefix("@goal-alias ") || d == "@goal-alias" {
        if seen_goal_alias {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @goal-alias on '" + sym + "'",
            ),
          )
        }
        let v = if d.length() > 12 { q07c_trim(d[12:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @goal-alias on '" + sym + "'",
            ),
          )
        }
        seen_goal_alias = true
        goal_alias = v
        has_contract_metadata = true
      } else if d.has_prefix("@scope ") || d == "@scope" {
        if seen_scope {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @scope on '" + sym + "'",
            ),
          )
        }
        let v = if d.length() > 7 { q07c_trim(d[7:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @scope on '" + sym + "'",
            ),
          )
        }
        seen_scope = true
        scope = v
        has_contract_metadata = true
      } else if d.has_prefix("@semantic-profile ") || d == "@semantic-profile" {
        if seen_semantic_profile {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @semantic-profile on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if d.length() > 18 { q07c_trim(d[18:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @semantic-profile on '" +
              sym +
              "'",
            ),
          )
        }
        seen_semantic_profile = true
        semantic_profile = v
        has_contract_metadata = true
      } else if d.has_prefix("@requires ") {
        let v = q07c_trim(d[10:d.length()].to_owned())
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @requires on '" + sym + "'",
            ),
          )
        }
        preconditions.push(v)
        has_contract_metadata = true
      } else if d.has_prefix("requires ") {
        preconditions.push(q07c_trim(d[9:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@ensures ") {
        let v = q07c_trim(d[9:d.length()].to_owned())
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @ensures on '" + sym + "'",
            ),
          )
        }
        postconditions.push(v)
        has_contract_metadata = true
      } else if d.has_prefix("ensures ") {
        postconditions.push(q07c_trim(d[8:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@invariant ") {
        let v = q07c_trim(d[11:d.length()].to_owned())
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @invariant on '" + sym + "'",
            ),
          )
        }
        invariants.push(v)
        has_contract_metadata = true
      } else if d.has_prefix("@effects ") {
        let v = q07c_trim(d[9:d.length()].to_owned())
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @effects on '" + sym + "'",
            ),
          )
        }
        effects.push(v)
        has_contract_metadata = true
      } else if d.has_prefix("@memory-footprint ") || d == "@memory-footprint" {
        if seen_memory_footprint {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @memory-footprint on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if d.length() > 18 { q07c_trim(d[18:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @memory-footprint on '" +
              sym +
              "'",
            ),
          )
        }
        seen_memory_footprint = true
        memory_footprint = v
        has_contract_metadata = true
      } else if d.has_prefix("@alias-discipline ") || d == "@alias-discipline" {
        if seen_alias_discipline {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @alias-discipline on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if d.length() > 18 { q07c_trim(d[18:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @alias-discipline on '" +
              sym +
              "'",
            ),
          )
        }
        seen_alias_discipline = true
        alias_discipline = v
        has_contract_metadata = true
      } else if d.has_prefix("@representation-layout ") ||
        d == "@representation-layout" {
        if seen_representation_layout {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @representation-layout on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if d.length() > 23 { q07c_trim(d[23:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @representation-layout on '" +
              sym +
              "'",
            ),
          )
        }
        seen_representation_layout = true
        representation_layout = v
        has_contract_metadata = true
      } else if d.has_prefix("@foreign-contract ") || d == "@foreign-contract" {
        if seen_foreign_contract {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @foreign-contract on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if d.length() > 18 { q07c_trim(d[18:d.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @foreign-contract on '" +
              sym +
              "'",
            ),
          )
        }
        seen_foreign_contract = true
        foreign_contract_ref = v
        named_assumptions.push("provisional-given:" + foreign_contract_ref)
        has_contract_metadata = true
      } else if d.has_prefix("@assumption ") {
        named_assumptions.push(q07c_trim(d[12:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@uses-any ") {
        uses_any.push(q07c_trim(d[10:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@uses ") {
        uses.push(q07c_trim(d[6:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@dep ") || d == "@dep" {
        let raw_dep = if d.length() > 5 { d[5:d.length()].to_owned() } else { "" }
        match q07c_parse_dep_annotation(raw_dep) {
          Ok(dep) => {
            match seen_dep_callees.get(dep.callee_row_id) {
              Some(prev) =>
                if prev != dep {
                  return Err(
                    AdapterParseError(
                      "Q07[ambiguous-annotation]: conflicting @dep entries for callee '" +
                      dep.callee_row_id +
                      "' on '" +
                      sym +
                      "'",
                    ),
                  )
                }
              None => {
                seen_dep_callees[dep.callee_row_id] = dep
                dependencies.push(dep)
              }
            }
            has_contract_metadata = true
          }
          Err(e) => return Err(e)
        }
      }
    }

    for r in where_requires {
      preconditions.push(r)
    }
    for e in where_ensures {
      postconditions.push(e)
    }

    if has_contract_metadata {
      if is_extern && foreign_contract_ref == "none" {
        return Err(
          MissingSemanticField(
            "extern MoonBit declaration '" +
            sym +
            "' requires @foreign-contract annotation",
          ),
        )
      }
      if postconditions.length() == 0 {
        if is_extern {
          postconditions.push("foreign_contract(" + foreign_contract_ref + ")")
        } else {
          return Err(
            MissingSemanticField(
              "MoonBit declaration '" + sym + "' requires @ensures or proof_ensure",
            ),
          )
        }
      }
      let final_effects = if effects.length() > 0 {
        effects
      } else if is_extern {
        ["ffi:" + foreign_contract_ref]
      } else {
        ["pure"]
      }
      let iface_digest = q07_compute_interface_digest_canonical(
        "moonbit",
        source_path,
        sym,
        signature,
        memory_footprint~,
        alias_discipline~,
        representation_layout~,
        foreign_contract_ref~,
      )
      let row = q07_make_contract_row_ir(
        id=row_id,
        target="moonbit",
        module_path=source_path,
        symbol=sym,
        stable_goal_alias=goal_alias,
        interface_digest=iface_digest,
        source_digest=src_digest,
        tree_oid~,
        scope~,
        signature~,
        semantic_profile~,
        preconditions~,
        postconditions~,
        invariants~,
        effects=final_effects,
        memory_footprint~,
        alias_discipline~,
        representation_layout~,
        foreign_contract_ref~,
        dependencies~,
        named_assumptions~,
        uses~,
        uses_any~,
      )
      if seen_row_ids.contains(row.id) {
        return Err(
          AdapterParseError(
            "Q07[duplicate-contract-identity]: duplicate contract row id '" +
            row.id +
            "'",
          ),
        )
      }
      if seen_goal_aliases.contains(row.stable_goal_alias) {
        return Err(
          AdapterParseError(
            "Q07[duplicate-contract-identity]: duplicate stable_goal_alias '" +
            row.stable_goal_alias +
            "'",
          ),
        )
      }
      if seen_symbols.contains(row.symbol) {
        return Err(
          AdapterParseError(
            "Q07[duplicate-contract-identity]: duplicate contract symbol '" +
            row.symbol +
            "'",
          ),
        )
      }
      match q07_validate_contract_row_ir(row) {
        Ok(_) => {
          seen_row_ids[row.id] = true
          seen_goal_aliases[row.stable_goal_alias] = true
          seen_symbols[row.symbol] = true
          rows.push(row)
        }
        Err(e) => return Err(e)
      }
    }
    doc_lines = []
    i = j + 1
  }
  Ok(rows)
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with emit_contract_row_ir(
  _self,
  row,
) {
  match q07_validate_contract_row_ir(row) {
    Ok(_) => Ok(row.to_canonical_json())
    Err(e) => Err(e)
  }
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with project_prover_goal(
  _self,
  row,
  backend,
) {
  q07_project_contract_row_to_prover_goal(row, backend)
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with check_definition_translation(
  _self,
  row,
  projected,
) {
  q07_verify_definition_translation(row, projected)
}

///|
pub impl Q07LanguageAdapter for Q07MoonBitLanguageAdapter with self_check(self) {
  let sample =
    #|///|
    #|/// @contract-id row.moonbit.selfcheck.clamp
    #|/// @goal-alias sf.goal.moonbit.selfcheck.clamp
    #|/// @scope implementation
    #|/// @semantic-profile moonbit-1.0-rc2
    #|/// @requires a >= 0 && b >= 0
    #|/// @ensures res <= a && res <= b
    #|pub fn selfcheck_clamp(a : Int, b : Int) -> Int {
    #|  if a <= b { a } else { b }
    #|}
  let tree = "0000000000000000000000000000000000000001"
  let rows = match
    Q07LanguageAdapter::parse_contract_rows(
      self, "selfcheck/moonbit.mbt", sample, tree,
    ) {
    Ok(rs) => rs
    Err(e) => return Err(e)
  }
  if rows.length() != 1 {
    return Err(AdapterParseError("MoonBit self_check expected 1 row"))
  }
  let encoded = match Q07LanguageAdapter::emit_contract_row_ir(self, rows[0]) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let decoded = match q07_parse_contract_row_ir_json(encoded) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let goal = match
    Q07LanguageAdapter::project_prover_goal(self, decoded, Q07ProverMoonProve) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let tr = Q07LanguageAdapter::check_definition_translation(self, decoded, goal)
  if tr.verdict != Passed {
    return Err(
      TranslationCheckFailed("MoonBit self_check translation check failed"),
    )
  }
  Ok({
    adapter_id: Q07LanguageAdapter::adapter_id(self),
    target_language: Q07LanguageAdapter::target_language(self),
    verdict: Passed,
    rows_checked: rows.length(),
    detail: "moonbit adapter parse/emit/project/translate round-trip passed",
  })
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07JasminFfiHint {
  contract_name : String
  symbol_name : String
  jasmin_source : String
  target_arch : String
  abi_calling_convention : String
  representation_layout : String
  alias_discipline : String
  memory_footprint : String
  result_contract : String
  status : String
}

///|
pub fn q07_parse_jasmin_ffi_hints_json(
  json_text : String,
) -> Result[Array[Q07JasminFfiHint], Q07ContractIrError] {
  if dp_is_blank(json_text) {
    return Ok([])
  }
  let root = @json.parse(json_text, reject_duplicate_keys=true) catch {
    e => return Err(InvalidJsonPayload(e.to_string()))
  }
  let obj = match root {
    Object(m) => m
    _ =>
      return Err(
        InvalidJsonPayload("ffi_contracts.json root must be a JSON object"),
      )
  }
  match obj.get("schema") {
    Some(String(s)) =>
      if s != "silverfire-ffi-contracts/1" {
        return Err(
          InvalidSchema(
            "ffi_contracts.json schema must be 'silverfire-ffi-contracts/1', got '" +
            s +
            "'",
          ),
        )
      }
    Some(_) =>
      return Err(
        InvalidJsonPayload("ffi_contracts.json 'schema' must be a string"),
      )
    None => ()
  }
  let boundaries = match obj.get("boundaries") {
    Some(Array(arr)) => arr
    _ =>
      return Err(
        InvalidJsonPayload("ffi_contracts.json missing 'boundaries' array"),
      )
  }
  let out : Array[Q07JasminFfiHint] = []
  let seen_syms : Map[String, Bool] = Map([])
  let seen_contracts : Map[String, Bool] = Map([])
  for item in boundaries {
    let bm = match item {
      Object(m) => m
      _ =>
        return Err(
          InvalidJsonPayload(
            "Q07[inconsistent-ffi-manifest]: every entry in 'boundaries' must be a JSON object",
          ),
        )
    }
    let contract_name = match bm.get("contract_name") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let symbol_name = match bm.get("symbol_name") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let jasmin_source = match bm.get("jasmin_source") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let target_arch = match bm.get("target_arch") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let status = match bm.get("status") {
      Some(String(s)) => q07c_trim(s)
      _ => "provisional-given"
    }
    match bm.get("contract_digest") {
      Some(String(d)) =>
        if !dp_is_lower_hex_64(d) {
          return Err(
            AdapterParseError(
              "Q07[inconsistent-ffi-manifest]: invalid contract_digest for '" +
              contract_name +
              "'",
            ),
          )
        }
      Some(_) =>
        return Err(
          AdapterParseError(
            "Q07[inconsistent-ffi-manifest]: contract_digest must be a 64-hex string",
          ),
        )
      None => ()
    }
    let cm = match bm.get("contract") {
      Some(Object(m)) => m
      _ =>
        return Err(
          AdapterParseError(
            "Q07[inconsistent-ffi-manifest]: boundary '" +
            contract_name +
            "' missing 'contract' object",
          ),
        )
    }
    let abi_calling_convention = match cm.get("abi_calling_convention") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let representation_layout = match cm.get("representation_layout") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let alias_discipline = match cm.get("alias_discipline") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let memory_footprint = match cm.get("memory_footprint") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    let result_contract = match cm.get("result_contract") {
      Some(String(s)) => q07c_trim(s)
      _ => ""
    }
    if contract_name == "" ||
      symbol_name == "" ||
      jasmin_source == "" ||
      target_arch == "" ||
      abi_calling_convention == "" ||
      representation_layout == "" ||
      alias_discipline == "" ||
      memory_footprint == "" ||
      result_contract == "" {
      return Err(
        AdapterParseError(
          "Q07[inconsistent-ffi-manifest]: incomplete boundary entry for contract '" +
          contract_name +
          "' / symbol '" +
          symbol_name +
          "'",
        ),
      )
    }
    match q07c_parse_layout_params(representation_layout) {
      Ok(_) => ()
      Err(e) =>
        return Err(
          AdapterParseError(
            "Q07[inconsistent-ffi-manifest]: boundary '" +
            contract_name +
            "': " +
            e,
          ),
        )
    }
    if seen_syms.contains(symbol_name) {
      return Err(
        AdapterParseError(
          "Q07[inconsistent-ffi-manifest]: duplicate symbol_name '" +
          symbol_name +
          "'",
        ),
      )
    }
    if seen_contracts.contains(contract_name) {
      return Err(
        AdapterParseError(
          "Q07[inconsistent-ffi-manifest]: duplicate contract_name '" +
          contract_name +
          "'",
        ),
      )
    }
    seen_syms[symbol_name] = true
    seen_contracts[contract_name] = true
    out.push({
      contract_name,
      symbol_name,
      jasmin_source,
      target_arch,
      abi_calling_convention,
      representation_layout,
      alias_discipline,
      memory_footprint,
      result_contract,
      status,
    })
  }
  Ok(out)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07JasminLanguageAdapter {
  ffi_hints : Array[Q07JasminFfiHint]
  default_arch : String
}

///|
pub fn Q07JasminLanguageAdapter::new() -> Q07JasminLanguageAdapter {
  { ffi_hints: [], default_arch: "x86-64" }
}

///|
pub fn Q07JasminLanguageAdapter::from_ffi_contracts_json(
  ffi_contracts_json : String,
) -> Result[Q07JasminLanguageAdapter, Q07ContractIrError] {
  let hints = match q07_parse_jasmin_ffi_hints_json(ffi_contracts_json) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  Ok({ ffi_hints: hints, default_arch: "x86-64" })
}

///|
fn Q07JasminLanguageAdapter::find_hint(
  self : Q07JasminLanguageAdapter,
  symbol : String,
) -> Q07JasminFfiHint? {
  for h in self.ffi_hints {
    if h.symbol_name == symbol {
      return Some(h)
    }
  }
  None
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with adapter_id(_self) {
  "silverfire-jasmin-adapter/1"
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with target_language(
  _self,
) {
  "jasmin"
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with supported_extensions(
  _self,
) {
  [".jazz", ".jinc"]
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with compute_interface_digest(
  _self,
  source_path,
  symbol,
  signature,
) {
  if dp_is_blank(source_path) || dp_is_blank(symbol) || dp_is_blank(signature) {
    return Err(
      MissingIdentityField(
        "JasminLanguageAdapter.compute_interface_digest requires non-empty source_path, symbol, signature",
      ),
    )
  }
  Ok(
    q07_compute_interface_digest_canonical(
      "jasmin", source_path, symbol, signature,
    ),
  )
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with parse_contract_rows(
  self,
  source_path,
  source_text,
  tree_oid,
) {
  let src_has_whyml = q07_detect_whyml_contract_format(source_text) ||
    q07_contains_whyml_token(source_path)
  if !@proofs.q07_whyml_format_rejected(true, src_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "JasminLanguageAdapter rejects WhyML source/format in '" +
        source_path +
        "'",
      ),
    )
  }
  if !t08_is_valid_tree_oid(tree_oid) {
    return Err(InvalidDigestFormat("tree_oid must be 40-hex or 64-hex git OID"))
  }
  let src_digest = t08_sha256_utf8_hex(source_text)
  let lines = q12_split_lines(source_text)
  let n = lines.length()
  let rows : Array[Q07ContractRowIR] = []
  let seen_row_ids : Map[String, Bool] = Map([])
  let seen_goal_aliases : Map[String, Bool] = Map([])
  let seen_symbols : Map[String, Bool] = Map([])
  let mut comment_lines : Array[String] = []
  let mut i = 0
  while i < n {
    let trimmed = q07c_trim(lines[i])
    if trimmed == "" {
      comment_lines = []
      i = i + 1
      continue
    }
    if trimmed.has_prefix("//") {
      comment_lines.push(q07c_trim(trimmed[2:trimmed.length()].to_owned()))
      i = i + 1
      continue
    }
    if !trimmed.has_prefix("export fn ") {
      comment_lines = []
      i = i + 1
      continue
    }
    let sym = q07c_extract_ident_after(trimmed, "export fn ")
    if sym == "" {
      comment_lines = []
      i = i + 1
      continue
    }
    let sig_sb = StringBuilder()
    let mut j = i
    while j < n {
      let ln = q07c_trim(lines[j])
      if ln.contains("{") {
        let mut bpos = ln.length()
        for p = 0; p < ln.length(); p = p + 1 {
          if ln.code_unit_at(p).to_int() == 0x7B {
            bpos = p
            break
          }
        }
        if sig_sb.to_string().length() > 0 {
          sig_sb.write_char(' ')
        }
        sig_sb.write_string(q07c_trim(ln[0:bpos].to_owned()))
        break
      } else {
        if sig_sb.to_string().length() > 0 {
          sig_sb.write_char(' ')
        }
        sig_sb.write_string(ln)
      }
      j = j + 1
    }
    let signature = q07c_normalize_ws(sig_sb.to_string())
    let hint = self.find_hint(sym)

    let mut row_id = "row.jasmin." + sym
    let mut goal_alias = "sf.goal.jasmin." + sym
    let mut scope = "implementation"
    let mut semantic_profile = "jasmin-" + self.default_arch + "-sysv-amd64"
    let preconditions : Array[String] = []
    let postconditions : Array[String] = []
    let invariants : Array[String] = []
    let effects : Array[String] = []
    let mut memory_footprint = "read_write_export_pointers;stack_zero:loopSCT"
    let mut alias_discipline = "out_may_alias_inputs"
    let mut representation_layout = "u64_registers_le"
    let mut foreign_contract_ref = "none"
    let named_assumptions : Array[String] = []
    let dependencies : Array[Q07CallerDependencyRef] = []
    let seen_dep_callees : Map[String, Q07CallerDependencyRef] = Map([])
    let uses : Array[String] = []
    let uses_any : Array[String] = []

    match hint {
      Some(h) => {
        match q07c_verify_jasmin_export_against_hint(source_path, sym, signature, h) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        semantic_profile = "jasmin-" +
          h.target_arch +
          "-" +
          h.abi_calling_convention
        memory_footprint = h.memory_footprint
        alias_discipline = h.alias_discipline
        representation_layout = h.representation_layout
        foreign_contract_ref = h.contract_name
        preconditions.push(
          "abi(" + h.abi_calling_convention + ") && arch(" + h.target_arch + ")",
        )
        if h.result_contract != "" {
          postconditions.push(h.result_contract)
        }
        effects.push("mem:" + h.memory_footprint)
        named_assumptions.push(h.status + ":" + h.contract_name)
      }
      None => ()
    }

    let mut seen_contract_id = false
    let mut seen_goal_alias = false
    let mut seen_scope = false
    let mut seen_semantic_profile = false
    let mut seen_memory_footprint = false
    let mut seen_alias_discipline = false
    let mut seen_representation_layout = false
    let mut seen_foreign_contract = false

    for c in comment_lines {
      if c.has_prefix("@contract-id ") || c == "@contract-id" {
        if seen_contract_id {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @contract-id on Jasmin export '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 13 { q07c_trim(c[13:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @contract-id on '" + sym + "'",
            ),
          )
        }
        seen_contract_id = true
        row_id = v
      } else if c.has_prefix("@goal-alias ") || c == "@goal-alias" {
        if seen_goal_alias {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @goal-alias on Jasmin export '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 12 { q07c_trim(c[12:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @goal-alias on '" + sym + "'",
            ),
          )
        }
        seen_goal_alias = true
        goal_alias = v
      } else if c.has_prefix("@scope ") || c == "@scope" {
        if seen_scope {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @scope on Jasmin export '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 7 { q07c_trim(c[7:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @scope on '" + sym + "'",
            ),
          )
        }
        seen_scope = true
        scope = v
      } else if c.has_prefix("@semantic-profile ") || c == "@semantic-profile" {
        if seen_semantic_profile {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @semantic-profile on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 18 { q07c_trim(c[18:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @semantic-profile on '" +
              sym +
              "'",
            ),
          )
        }
        match hint {
          Some(h) => {
            let manifest_profile = "jasmin-" +
              h.target_arch +
              "-" +
              h.abi_calling_convention
            if v != manifest_profile {
              return Err(
                AdapterParseError(
                  "Q07[manifest-annotation-conflict]: @semantic-profile '" +
                  v +
                  "' conflicts with manifest '" +
                  manifest_profile +
                  "'",
                ),
              )
            }
          }
          None => ()
        }
        seen_semantic_profile = true
        semantic_profile = v
      } else if c.has_prefix("@abi ") || c == "@abi" {
        if seen_semantic_profile {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @abi/@semantic-profile on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 5 { q07c_trim(c[5:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @abi on '" + sym + "'",
            ),
          )
        }
        match hint {
          Some(h) => {
            let manifest_profile = "jasmin-" +
              h.target_arch +
              "-" +
              h.abi_calling_convention
            if v != h.abi_calling_convention && v != manifest_profile {
              return Err(
                AdapterParseError(
                  "Q07[manifest-annotation-conflict]: @abi '" +
                  v +
                  "' conflicts with manifest '" +
                  h.abi_calling_convention +
                  "'",
                ),
              )
            }
          }
          None =>
            semantic_profile = if v.has_prefix("jasmin-") {
              v
            } else {
              "jasmin-" + self.default_arch + "-" + v
            }
        }
        seen_semantic_profile = true
      } else if c.has_prefix("@requires ") {
        preconditions.push(q07c_trim(c[10:c.length()].to_owned()))
      } else if c.has_prefix("@ensures ") {
        postconditions.push(q07c_trim(c[9:c.length()].to_owned()))
      } else if c.has_prefix("@invariant ") {
        invariants.push(q07c_trim(c[11:c.length()].to_owned()))
      } else if c.has_prefix("@effects ") {
        effects.push(q07c_trim(c[9:c.length()].to_owned()))
      } else if c.has_prefix("@memory-footprint ") ||
        c == "@memory-footprint" ||
        c.has_prefix("@memory ") ||
        c == "@memory" {
        let is_short = c.has_prefix("@memory ") || c == "@memory"
        let tag = if is_short { "@memory" } else { "@memory-footprint" }
        let pfx_len = if is_short { 8 } else { 18 }
        if seen_memory_footprint {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate " +
              tag +
              " on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > pfx_len {
          q07c_trim(c[pfx_len:c.length()].to_owned())
        } else {
          ""
        }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty " + tag + " on '" + sym + "'",
            ),
          )
        }
        match hint {
          Some(h) =>
            if v != h.memory_footprint {
              return Err(
                AdapterParseError(
                  "Q07[manifest-annotation-conflict]: " +
                  tag +
                  " '" +
                  v +
                  "' conflicts with manifest '" +
                  h.memory_footprint +
                  "'",
                ),
              )
            }
          None => ()
        }
        seen_memory_footprint = true
        memory_footprint = v
      } else if c.has_prefix("@alias-discipline ") || c == "@alias-discipline" {
        if seen_alias_discipline {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @alias-discipline on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 18 { q07c_trim(c[18:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @alias-discipline on '" +
              sym +
              "'",
            ),
          )
        }
        match hint {
          Some(h) =>
            if v != h.alias_discipline {
              return Err(
                AdapterParseError(
                  "Q07[manifest-annotation-conflict]: @alias-discipline '" +
                  v +
                  "' conflicts with manifest '" +
                  h.alias_discipline +
                  "'",
                ),
              )
            }
          None => ()
        }
        seen_alias_discipline = true
        alias_discipline = v
      } else if c.has_prefix("@representation-layout ") ||
        c == "@representation-layout" ||
        c.has_prefix("@representation ") ||
        c == "@representation" {
        let is_short = c.has_prefix("@representation ") ||
          c == "@representation"
        let tag = if is_short {
          "@representation"
        } else {
          "@representation-layout"
        }
        let pfx_len = if is_short { 16 } else { 23 }
        if seen_representation_layout {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate " +
              tag +
              " on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > pfx_len {
          q07c_trim(c[pfx_len:c.length()].to_owned())
        } else {
          ""
        }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty " + tag + " on '" + sym + "'",
            ),
          )
        }
        match hint {
          Some(h) =>
            if v != h.representation_layout {
              return Err(
                AdapterParseError(
                  "Q07[manifest-annotation-conflict]: " +
                  tag +
                  " '" +
                  v +
                  "' conflicts with manifest '" +
                  h.representation_layout +
                  "'",
                ),
              )
            }
          None => ()
        }
        seen_representation_layout = true
        representation_layout = v
      } else if c.has_prefix("@foreign-contract ") || c == "@foreign-contract" {
        if seen_foreign_contract {
          return Err(
            AdapterParseError(
              "Q07[ambiguous-annotation]: duplicate @foreign-contract on '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 18 { q07c_trim(c[18:c.length()].to_owned()) } else { "" }
        if v == "" {
          return Err(
            AdapterParseError(
              "Q07[empty-annotation-value]: empty @foreign-contract on '" +
              sym +
              "'",
            ),
          )
        }
        match hint {
          Some(h) =>
            if v != h.contract_name {
              return Err(
                AdapterParseError(
                  "Q07[manifest-annotation-conflict]: @foreign-contract '" +
                  v +
                  "' conflicts with manifest '" +
                  h.contract_name +
                  "'",
                ),
              )
            }
          None => ()
        }
        seen_foreign_contract = true
        foreign_contract_ref = v
      } else if c.has_prefix("@assumption ") {
        named_assumptions.push(q07c_trim(c[12:c.length()].to_owned()))
      } else if c.has_prefix("@uses-any ") {
        uses_any.push(q07c_trim(c[10:c.length()].to_owned()))
      } else if c.has_prefix("@uses ") {
        uses.push(q07c_trim(c[6:c.length()].to_owned()))
      } else if c.has_prefix("@dep ") || c == "@dep" {
        let raw_dep = if c.length() > 5 { c[5:c.length()].to_owned() } else { "" }
        match q07c_parse_dep_annotation(raw_dep) {
          Ok(dep) =>
            match seen_dep_callees.get(dep.callee_row_id) {
              Some(prev) =>
                if prev != dep {
                  return Err(
                    AdapterParseError(
                      "Q07[ambiguous-annotation]: conflicting @dep for callee '" +
                      dep.callee_row_id +
                      "' on '" +
                      sym +
                      "'",
                    ),
                  )
                }
              None => {
                seen_dep_callees[dep.callee_row_id] = dep
                dependencies.push(dep)
              }
            }
          Err(e) => return Err(e)
        }
      }
    }

    if postconditions.length() == 0 {
      postconditions.push("jasmin_export_safety(" + sym + ")")
    }
    let final_effects = if effects.length() > 0 {
      effects
    } else {
      ["mem:" + memory_footprint]
    }
    let iface_digest = q07_compute_interface_digest_canonical(
      "jasmin",
      source_path,
      sym,
      signature,
      memory_footprint~,
      alias_discipline~,
      representation_layout~,
      foreign_contract_ref~,
    )
    let row = q07_make_contract_row_ir(
      id=row_id,
      target="jasmin",
      module_path=source_path,
      symbol=sym,
      stable_goal_alias=goal_alias,
      interface_digest=iface_digest,
      source_digest=src_digest,
      tree_oid~,
      scope~,
      signature~,
      semantic_profile~,
      preconditions~,
      postconditions~,
      invariants~,
      effects=final_effects,
      memory_footprint~,
      alias_discipline~,
      representation_layout~,
      foreign_contract_ref~,
      dependencies~,
      named_assumptions~,
      uses~,
      uses_any~,
    )
    if seen_row_ids.contains(row.id) {
      return Err(
        AdapterParseError(
          "Q07[duplicate-contract-identity]: duplicate Jasmin contract row id '" +
          row.id +
          "'",
        ),
      )
    }
    if seen_goal_aliases.contains(row.stable_goal_alias) {
      return Err(
        AdapterParseError(
          "Q07[duplicate-contract-identity]: duplicate Jasmin stable_goal_alias '" +
          row.stable_goal_alias +
          "'",
        ),
      )
    }
    if seen_symbols.contains(row.symbol) {
      return Err(
        AdapterParseError(
          "Q07[duplicate-contract-identity]: duplicate Jasmin symbol '" +
          row.symbol +
          "'",
        ),
      )
    }
    match q07_validate_contract_row_ir(row) {
      Ok(_) => {
        seen_row_ids[row.id] = true
        seen_goal_aliases[row.stable_goal_alias] = true
        seen_symbols[row.symbol] = true
        rows.push(row)
      }
      Err(e) => return Err(e)
    }
    comment_lines = []
    i = j + 1
  }
  Ok(rows)
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with emit_contract_row_ir(
  _self,
  row,
) {
  match q07_validate_contract_row_ir(row) {
    Ok(_) => Ok(row.to_canonical_json())
    Err(e) => Err(e)
  }
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with project_prover_goal(
  _self,
  row,
  backend,
) {
  q07_project_contract_row_to_prover_goal(row, backend)
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with check_definition_translation(
  _self,
  row,
  projected,
) {
  q07_verify_definition_translation(row, projected)
}

///|
pub impl Q07LanguageAdapter for Q07JasminLanguageAdapter with self_check(self) {
  let sample =
    #|// @contract-id row.jasmin.selfcheck.fp_add
    #|// @goal-alias sf.goal.jasmin.selfcheck.fp_add
    #|// @requires valid_ptr(rp) && valid_ptr(ap) && valid_ptr(bp)
    #|// @ensures rp == (ap + bp) mod p
    #|export fn selfcheck_fp_add(reg u64 rp, reg u64 ap, reg u64 bp) {
    #|  reg u64 x;
    #|  x = [ap];
    #|  [rp] = x;
    #|}
  let tree = "0000000000000000000000000000000000000001"
  let rows = match
    Q07LanguageAdapter::parse_contract_rows(
      self, "selfcheck/sample.jazz", sample, tree,
    ) {
    Ok(rs) => rs
    Err(e) => return Err(e)
  }
  if rows.length() != 1 {
    return Err(AdapterParseError("Jasmin self_check expected 1 row"))
  }
  let encoded = match Q07LanguageAdapter::emit_contract_row_ir(self, rows[0]) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let decoded = match q07_parse_contract_row_ir_json(encoded) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let goal = match
    Q07LanguageAdapter::project_prover_goal(self, decoded, Q07ProverEasyCrypt) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let tr = Q07LanguageAdapter::check_definition_translation(self, decoded, goal)
  if tr.verdict != Passed {
    return Err(
      TranslationCheckFailed("Jasmin self_check translation check failed"),
    )
  }
  Ok({
    adapter_id: Q07LanguageAdapter::adapter_id(self),
    target_language: Q07LanguageAdapter::target_language(self),
    verdict: Passed,
    rows_checked: rows.length(),
    detail: "jasmin adapter parse/emit/project/translate round-trip passed",
  })
}

///|
pub fn q07_default_release_language_adapter_registry(
  ffi_contracts_json? : String = "",
) -> Result[Q07LanguageAdapterRegistry, Q07ContractIrError] {
  let reg = Q07LanguageAdapterRegistry::new()
  match reg.register(Q07MoonBitLanguageAdapter::new()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let jasmin = if dp_is_blank(ffi_contracts_json) {
    Q07JasminLanguageAdapter::new()
  } else {
    match Q07JasminLanguageAdapter::from_ffi_contracts_json(ffi_contracts_json) {
      Ok(j) => j
      Err(e) => return Err(e)
    }
  }
  match reg.register(jasmin) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok(reg)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct Q07ReleaseAdapterCheckResult {
  verdict : EvidenceVerdict
  has_moonbit : Bool
  moonbit_self_check_ok : Bool
  has_jasmin : Bool
  jasmin_self_check_ok : Bool
  reasons : Array[String]
}

///|
/// Verify v1.0.0 release registry ships MoonBit + Jasmin adapters (`Q07-03`).
/// Governed directly by `@proofs.q07_release_adapters_admissible`.
pub fn q07_verify_release_adapters(
  registry : Q07LanguageAdapterRegistry,
) -> Q07ReleaseAdapterCheckResult {
  let reasons : Array[String] = []
  let has_moonbit = registry.has_adapter("moonbit")
  let moonbit_ok = if has_moonbit {
    match registry.run_self_check("moonbit") {
      Ok(rep) =>
        if rep.verdict == Passed {
          true
        } else {
          reasons.push("moonbit adapter self_check did not pass")
          false
        }
      Err(e) => {
        reasons.push("moonbit adapter self_check error: " + e.to_string())
        false
      }
    }
  } else {
    reasons.push("missing-release-adapter: moonbit")
    false
  }

  let has_jasmin = registry.has_adapter("jasmin")
  let jasmin_ok = if has_jasmin {
    match registry.run_self_check("jasmin") {
      Ok(rep) =>
        if rep.verdict == Passed {
          true
        } else {
          reasons.push("jasmin adapter self_check did not pass")
          false
        }
      Err(e) => {
        reasons.push("jasmin adapter self_check error: " + e.to_string())
        false
      }
    }
  } else {
    reasons.push("missing-release-adapter: jasmin")
    false
  }

  let ok = @proofs.q07_release_adapters_admissible(
    has_moonbit, moonbit_ok, has_jasmin, jasmin_ok,
  )
  let verdict = if ok { Passed } else { Failed }
  {
    verdict,
    has_moonbit,
    moonbit_self_check_ok: moonbit_ok,
    has_jasmin,
    jasmin_self_check_ok: jasmin_ok,
    reasons,
  }
}
