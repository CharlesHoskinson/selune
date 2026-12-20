///|
/// Silverfire v1.0.0 Q07 Host Language Adapters & Language-Neutral Contract Row IR
/// (`Q07-01`..`Q07-09`).
///
/// - `Q07-01`: Pure MoonBit control-plane implementation compliance check.
/// - `Q07-02`: Uniform `LanguageAdapter` trait & `LanguageAdapterRegistry` +
///   interface-boundary coupling audit.
/// - `Q07-03`: Shipped release `MoonBitLanguageAdapter` & `JasminLanguageAdapter`
///   over real `.mbt` declarations and real Jasmin `.jazz` exports +
///   `libs/crypto_jasmin/ffi_contracts.json`.
/// - `Q07-04` & `Q07-05`: Language-neutral `ContractRowIR` (`silverfire-contract-ir/1`)
///   carrying strict identity & semantic fields, canonical JSON codec, and
///   deterministic length-prefixed SHA-256 `contract_digest`.
/// - `Q07-06`: Prover goal projection (both `ContractRowIR -> ProjectedProverGoal`
///   for `Lean4`/`MoonProve`/`EasyCrypt`/`Quint`/`Veil`/`Mars`/`CBMC` AND native
///   prover goal intake -> `ContractRowIR`, rejecting raw unprojected prover text).
/// - `Q07-07`: Per-definition translation check (`DefinitionTranslationCheck` +
///   `verify_definition_translation`) rejecting missing, stale, or dropped translations.
/// - `Q07-08`: Caller binding strictly by callee row id + canonical `interface_digest`
///   (and `contract_digest`), rejecting `BodyDigest` citations and name-only refs,
///   while staying intact across body-only edits.
/// - `Q07-09`: Fail-closed rejection of WhyML (`.mlw` / `why3` / `whyml`) as a
///   contract row interchange format (`whyml-contract-row-forbidden`).
///
/// Every admission, projection, translation, and binding decision is governed
/// directly by the dual-prelude `moon prove` kernel in
/// `hoskinson/formal_bridge/proofs` (zero drift, WD-SF-007 / WD-SF-008).

///|
pub const CONTRACT_ROW_IR_SCHEMA_V1 : String = "silverfire-contract-ir/1"

///|
pub const CONTRACT_ROW_IR_FORMAT_V1 : String = "silverfire-contract-row-ir/1"

///|
pub const PROVER_GOAL_SCHEMA_V1 : String = "silverfire-prover-goal/1"

///|
pub const CALLER_BINDING_KIND_INTERFACE_DIGEST : String = "interface_digest"

///|
/// Supported prover backend targets for goal projection (`Q07-06`).
#derive(Eq, Debug)
pub(all) enum ProverBackendKind {
  ProverLean4
  ProverMoonProve
  ProverEasyCrypt
  ProverQuint
  ProverVeil
  ProverMars
  ProverCbmc
}

///|
pub fn ProverBackendKind::as_str(self : ProverBackendKind) -> String {
  match self {
    ProverLean4 => "lean4"
    ProverMoonProve => "moon_prove"
    ProverEasyCrypt => "easycrypt"
    ProverQuint => "quint"
    ProverVeil => "veil"
    ProverMars => "mars"
    ProverCbmc => "cbmc"
  }
}

///|
pub fn parse_prover_backend_kind(
  raw : String,
) -> Result[ProverBackendKind, ContractIrError] {
  match q07_ascii_lower(q07_trim(raw)) {
    "lean4" | "lean" => Ok(ProverLean4)
    "moon_prove" | "moon-prove" | "moonprove" => Ok(ProverMoonProve)
    "easycrypt" | "ec" => Ok(ProverEasyCrypt)
    "quint" => Ok(ProverQuint)
    "veil" => Ok(ProverVeil)
    "mars" => Ok(ProverMars)
    "cbmc" => Ok(ProverCbmc)
    other =>
      if q07_contains_whyml_token(other) {
        Err(
          WhymlContractRowForbidden(
            "whyml-contract-row-forbidden: WhyML/Why3 is forbidden as a contract row target/format ('" +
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

///|
/// Typed fail-closed error surface for Q07 ContractRowIR & LanguageAdapter checks.
#derive(Eq, Debug)
pub(all) enum ContractIrError {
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
pub fn ContractIrError::code(self : ContractIrError) -> String {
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
pub fn ContractIrError::to_string(self : ContractIrError) -> String {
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
pub impl Show for ContractIrError with output(self, logger) {
  logger.write_string(self.to_string())
}

// ---------------------------------------------------------------------------
// Internal deterministic string, hex, and length-prefixed SHA-256 helpers
// ---------------------------------------------------------------------------

///|
fn q07_trim(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n {
    let cu = s.code_unit_at(start).to_int()
    if cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D {
      start = start + 1
    } else {
      break
    }
  }
  let mut end = n
  while end > start {
    let cu = s.code_unit_at(end - 1).to_int()
    if cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D {
      end = end - 1
    } else {
      break
    }
  }
  if start == 0 && end == n {
    s
  } else {
    s[start:end].to_owned()
  }
}

///|
fn q07_ascii_lower(s : String) -> String {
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
fn q07_is_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_hex {
      return false
    }
  }
  true
}

///|
fn q07_split_lines(src : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for i = 0; i < src.length(); i = i + 1 {
    let cu = src.code_unit_at(i).to_int()
    if cu == 0x0A {
      out.push(sb.to_string())
      sb.reset()
    } else if cu != 0x0D {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn q07_normalize_ws(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  let mut in_ws = false
  let trimmed = q07_trim(s)
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D {
      if !in_ws {
        sb.write_char(' ')
        in_ws = true
      }
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
      in_ws = false
    }
  }
  sb.to_string()
}

///|
fn q07_write_lp_str(sb : StringBuilder, label : String, val : String) -> Unit {
  let bytes = @utf8.encode(val)
  sb.write_string(label)
  sb.write_char(':')
  sb.write_string(bytes.length().to_string())
  sb.write_char(':')
  sb.write_string(val)
  sb.write_char('\n')
}

///|
fn q07_write_lp_arr(
  sb : StringBuilder,
  label : String,
  arr : Array[String],
) -> Unit {
  sb.write_string(label)
  sb.write_char('[')
  sb.write_string(arr.length().to_string())
  sb.write_string("]:\n")
  for i = 0; i < arr.length(); i = i + 1 {
    let elem = arr[i]
    let bytes = @utf8.encode(elem)
    sb.write_string("  #")
    sb.write_string(i.to_string())
    sb.write_char(':')
    sb.write_string(bytes.length().to_string())
    sb.write_char(':')
    sb.write_string(elem)
    sb.write_char('\n')
  }
}

///|
fn q07_str_array_eq(a : Array[String], b : Array[String]) -> Bool {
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
fn q07_all_nonblank(arr : Array[String]) -> Bool {
  for item in arr {
    if is_blank_string(item) {
      return false
    }
  }
  true
}

///|
fn q07_path_extension_lower(path : String) -> String {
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
    q07_ascii_lower(path[dot:n].to_owned())
  }
}

///|
fn q07_path_basename(path : String) -> String {
  let n = path.length()
  let mut slash = -1
  for i = 0; i < n; i = i + 1 {
    let cu = path.code_unit_at(i).to_int()
    if cu == 0x2F || cu == 0x5C {
      slash = i
    }
  }
  if slash < 0 {
    path
  } else {
    path[slash + 1:n].to_owned()
  }
}

// ---------------------------------------------------------------------------
// Q07-09: Strict WhyML format detection & fail-closed rejection
// ---------------------------------------------------------------------------

///|
/// Detect WhyML / Why3 / `.mlw` format markers in a single token or text field (`Q07-09`).
pub fn q07_contains_whyml_token(text : String) -> Bool {
  let low = q07_ascii_lower(text)
  if low.contains("whyml") ||
    low.contains("why3") ||
    low.contains(".mlw") ||
    low.contains(".why") ||
    low.contains("whyml-contract-v1") ||
    low.contains("<file format=\"whyml\"") {
    return true
  }
  false
}

///|
/// Detect raw WhyML interchange payloads (`theory ... end`, `module ... val ... ensures {`,
/// `.mlw` / `why3` / `whyml` markers) (`Q07-09`).
pub fn detect_whyml_contract_format(raw : String) -> Bool {
  if q07_contains_whyml_token(raw) {
    return true
  }
  let trimmed = q07_trim(raw)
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
/// Detect unprojected raw prover text (`theorem `, `lemma `, `requirement `, `safety `, etc.)
/// that was NOT projected into a `silverfire-contract-ir/1` JSON row (`Q07-06`).
fn q07_looks_like_raw_prover_text(raw : String) -> Bool {
  let t = q07_trim(raw)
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

// ---------------------------------------------------------------------------
// Q07-04, Q07-05, Q07-07, Q07-08: Core ContractRowIR data structures
// ---------------------------------------------------------------------------

///|
/// Caller-to-callee dependency binding reference (`Q07-08`).
/// MUST bind by `digest_kind == "interface_digest"` plus canonical
/// `callee_interface_digest` and `callee_contract_digest`, NEVER `body_digest`.
#derive(Eq, Debug)
pub(all) struct CallerDependencyRef {
  callee_row_id : String
  digest_kind : String
  callee_interface_digest : String
  callee_contract_digest : String
}

///|
/// Per-definition translation check attached to every projected row/goal (`Q07-07`).
#derive(Eq, Debug)
pub(all) struct DefinitionTranslationCheck {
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
/// Language-neutral Silverfire Contract Row IR (`silverfire-contract-ir/1`, `Q07-04`..`Q07-09`).
#derive(Eq, Debug)
pub(all) struct ContractRowIR {
  schema : String
  format : String
  // Q07-04 identity fields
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
  // Q07-05 semantic fields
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
  dependencies : Array[CallerDependencyRef]
  named_assumptions : Array[String]
  named_assumptions_declared : Bool
  uses : Array[String]
  uses_any : Array[String]
  // Q07-06/Q07-07 native prover provenance & translation check
  source_prover_syntax : String
  translation_check : DefinitionTranslationCheck?
}

///|
/// Compute deterministic length-prefixed SHA-256 `interface_digest` strictly from
/// a declaration's public interface & contract metadata — NEVER implementation body bytes (`Q07-08`).
pub fn compute_interface_digest_canonical(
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
  q07_write_lp_str(sb, "domain", "silverfire-interface-digest/1")
  q07_write_lp_str(sb, "target", q07_trim(target))
  q07_write_lp_str(sb, "module_path", q07_trim(module_path))
  q07_write_lp_str(sb, "symbol", q07_trim(symbol))
  q07_write_lp_str(sb, "signature", q07_normalize_ws(signature))
  q07_write_lp_str(sb, "memory_footprint", q07_trim(memory_footprint))
  q07_write_lp_str(sb, "alias_discipline", q07_trim(alias_discipline))
  q07_write_lp_str(sb, "representation_layout", q07_trim(representation_layout))
  q07_write_lp_str(sb, "foreign_contract_ref", q07_trim(foreign_contract_ref))
  sha256_utf8_hex(sb.to_string())
}

///|
/// Compute deterministic length-prefixed SHA-256 `contract_digest` over all canonical
/// identity and semantic fields of a `ContractRowIR` (`Q07-04`, `Q07-05`, `Q07-08`).
/// Intentionally excludes whole-file `source_digest` and `tree_oid` so body-only edits
/// that leave the interface and contract untouched keep `contract_digest` invariant.
pub fn compute_contract_row_digest(row : ContractRowIR) -> String {
  let sb = StringBuilder(capacity=512)
  q07_write_lp_str(sb, "domain", "silverfire-contract-digest/1")
  q07_write_lp_str(sb, "schema", row.schema)
  q07_write_lp_str(sb, "format", row.format)
  q07_write_lp_str(sb, "id", row.id)
  q07_write_lp_str(sb, "target", row.target)
  q07_write_lp_str(sb, "language", row.language)
  q07_write_lp_str(sb, "module_path", row.module_path)
  q07_write_lp_str(sb, "symbol", row.symbol)
  q07_write_lp_str(sb, "stable_goal_alias", row.stable_goal_alias)
  q07_write_lp_str(sb, "interface_digest", row.interface_digest)
  q07_write_lp_str(sb, "scope", row.scope)
  q07_write_lp_str(sb, "signature", q07_normalize_ws(row.signature))
  q07_write_lp_str(sb, "semantic_profile", row.semantic_profile)
  q07_write_lp_arr(sb, "preconditions", row.preconditions)
  q07_write_lp_arr(sb, "postconditions", row.postconditions)
  q07_write_lp_arr(sb, "guarantees", row.guarantees)
  q07_write_lp_arr(sb, "invariants", row.invariants)
  q07_write_lp_arr(sb, "effects", row.effects)
  q07_write_lp_str(sb, "memory_footprint", row.memory_footprint)
  q07_write_lp_str(sb, "alias_discipline", row.alias_discipline)
  q07_write_lp_str(sb, "representation_layout", row.representation_layout)
  q07_write_lp_str(sb, "foreign_contract_ref", row.foreign_contract_ref)
  sb.write_string("dependencies[")
  sb.write_string(row.dependencies.length().to_string())
  sb.write_string("]:\n")
  for i = 0; i < row.dependencies.length(); i = i + 1 {
    let d = row.dependencies[i]
    q07_write_lp_str(sb, "  dep.callee_row_id", d.callee_row_id)
    q07_write_lp_str(sb, "  dep.digest_kind", d.digest_kind)
    q07_write_lp_str(sb, "  dep.callee_interface_digest", d.callee_interface_digest)
    q07_write_lp_str(sb, "  dep.callee_contract_digest", d.callee_contract_digest)
  }
  q07_write_lp_arr(sb, "named_assumptions", row.named_assumptions)
  q07_write_lp_arr(sb, "uses", row.uses)
  q07_write_lp_arr(sb, "uses_any", row.uses_any)
  sha256_utf8_hex(sb.to_string())
}

///|
/// Compute deterministic length-prefixed SHA-256 digest binding a source definition's
/// canonical identity, signature, and `contract_digest` (`Q07-07`).
pub fn compute_source_definition_digest(row : ContractRowIR) -> String {
  let sb = StringBuilder(capacity=256)
  q07_write_lp_str(sb, "domain", "silverfire-source-definition/1")
  q07_write_lp_str(sb, "target", row.target)
  q07_write_lp_str(sb, "module_path", row.module_path)
  q07_write_lp_str(sb, "symbol", row.symbol)
  q07_write_lp_str(sb, "signature", q07_normalize_ws(row.signature))
  q07_write_lp_str(sb, "contract_digest", row.contract_digest)
  sha256_utf8_hex(sb.to_string())
}

///|
/// Compute deterministic length-prefixed SHA-256 self-digest for a `DefinitionTranslationCheck`.
pub fn compute_translation_check_digest(chk : DefinitionTranslationCheck) -> String {
  let sb = StringBuilder(capacity=384)
  q07_write_lp_str(sb, "domain", "silverfire-translation-check/1")
  q07_write_lp_str(sb, "check_id", chk.check_id)
  q07_write_lp_str(sb, "row_id", chk.row_id)
  q07_write_lp_str(sb, "stable_goal_alias", chk.stable_goal_alias)
  q07_write_lp_str(sb, "target", chk.target)
  q07_write_lp_str(sb, "symbol", chk.symbol)
  q07_write_lp_str(sb, "backend", chk.backend)
  q07_write_lp_str(sb, "source_definition_digest", chk.source_definition_digest)
  q07_write_lp_str(sb, "projected_goal_digest", chk.projected_goal_digest)
  q07_write_lp_str(sb, "expected_interface_digest", chk.expected_interface_digest)
  q07_write_lp_str(sb, "expected_contract_digest", chk.expected_contract_digest)
  q07_write_lp_str(
    sb,
    "signature_preserved",
    if chk.signature_preserved { "true" } else { "false" },
  )
  q07_write_lp_str(
    sb,
    "precondition_count_source",
    chk.precondition_count_source.to_string(),
  )
  q07_write_lp_str(
    sb,
    "precondition_count_projected",
    chk.precondition_count_projected.to_string(),
  )
  q07_write_lp_str(
    sb,
    "postcondition_count_source",
    chk.postcondition_count_source.to_string(),
  )
  q07_write_lp_str(
    sb,
    "postcondition_count_projected",
    chk.postcondition_count_projected.to_string(),
  )
  sha256_utf8_hex(sb.to_string())
}

///|
/// Construct a canonical `ContractRowIR` with deterministic length-prefixed SHA-256 `contract_digest`.
pub fn make_contract_row_ir(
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
  dependencies? : Array[CallerDependencyRef] = [],
  named_assumptions? : Array[String] = [],
  uses? : Array[String] = [],
  uses_any? : Array[String] = [],
  source_prover_syntax? : String = "",
  translation_check? : DefinitionTranslationCheck? = None,
) -> ContractRowIR {
  let draft : ContractRowIR = {
    schema: CONTRACT_ROW_IR_SCHEMA_V1,
    format: CONTRACT_ROW_IR_FORMAT_V1,
    id,
    target,
    language: target,
    module_path,
    symbol,
    stable_goal_alias,
    interface_digest,
    source_digest,
    tree_oid,
    contract_digest: "",
    scope,
    signature: q07_normalize_ws(signature),
    semantic_profile,
    preconditions,
    postconditions,
    guarantees: postconditions,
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
  let digest = compute_contract_row_digest(draft)
  { ..draft, contract_digest: digest }
}

///|
/// Check whether any field of a `ContractRowIR` contains WhyML format markers (`Q07-09`).
pub fn row_contains_whyml_format(row : ContractRowIR) -> Bool {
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
    detect_whyml_contract_format(row.source_prover_syntax) {
    return true
  }
  for s in row.preconditions {
    if detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.postconditions {
    if detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.guarantees {
    if detect_whyml_contract_format(s) {
      return true
    }
  }
  for s in row.invariants {
    if detect_whyml_contract_format(s) {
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
/// Validate a `ContractRowIR` fail-closed (`Q07-04`, `Q07-05`, `Q07-09`),
/// governed directly by `@proofs.whyml_format_rejected_kernel` and
/// `@proofs.contract_row_ir_admissible`.
pub fn validate_contract_row_ir(
  row : ContractRowIR,
) -> Result[Unit, ContractIrError] {
  let has_whyml = row_contains_whyml_format(row)
  let is_canonical_schema = row.schema == CONTRACT_ROW_IR_SCHEMA_V1 &&
    row.format == CONTRACT_ROW_IR_FORMAT_V1
  if !@proofs.whyml_format_rejected_kernel(is_canonical_schema, has_whyml) {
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
        CONTRACT_ROW_IR_SCHEMA_V1 +
        "' / '" +
        CONTRACT_ROW_IR_FORMAT_V1 +
        "', got '" +
        row.schema +
        "' / '" +
        row.format +
        "'",
      ),
    )
  }

  // Q07-04 identity completeness
  let identity_complete = !is_blank_string(row.id) &&
    !is_blank_string(row.target) &&
    !is_blank_string(row.language) &&
    row.language == row.target &&
    !is_blank_string(row.module_path) &&
    !is_blank_string(row.symbol) &&
    !is_blank_string(row.stable_goal_alias) &&
    q07_is_sha256_hex(row.interface_digest) &&
    q07_is_sha256_hex(row.source_digest) &&
    is_valid_git_tree_sha(row.tree_oid) &&
    q07_is_sha256_hex(row.contract_digest)

  // Q07-05 semantic completeness
  let valid_scope = row.scope == "model" ||
    row.scope == "implementation" ||
    row.scope == "interface"
  let semantic_complete = valid_scope &&
    !is_blank_string(row.signature) &&
    !is_blank_string(row.semantic_profile) &&
    row.named_assumptions_declared &&
    row.postconditions.length() > 0 &&
    row.guarantees.length() > 0 &&
    q07_str_array_eq(row.postconditions, row.guarantees) &&
    row.effects.length() > 0 &&
    q07_all_nonblank(row.preconditions) &&
    q07_all_nonblank(row.postconditions) &&
    q07_all_nonblank(row.guarantees) &&
    q07_all_nonblank(row.invariants) &&
    q07_all_nonblank(row.effects) &&
    q07_all_nonblank(row.named_assumptions) &&
    q07_all_nonblank(row.uses) &&
    q07_all_nonblank(row.uses_any) &&
    !is_blank_string(row.memory_footprint) &&
    !is_blank_string(row.alias_discipline) &&
    !is_blank_string(row.representation_layout) &&
    !is_blank_string(row.foreign_contract_ref)

  let expected_iface = compute_interface_digest_canonical(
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
  let expected_digest = compute_contract_row_digest(row)
  let contract_digest_matches = row.contract_digest == expected_digest &&
    iface_digest_matches

  // Proved kernel directly governs admission!
  if !@proofs.contract_row_ir_admissible(
      is_canonical_schema,
      has_whyml,
      identity_complete,
      semantic_complete,
      contract_digest_matches,
    ) {
    if !identity_complete {
      if is_blank_string(row.id) {
        return Err(MissingIdentityField("id"))
      } else if is_blank_string(row.target) {
        return Err(MissingIdentityField("target"))
      } else if is_blank_string(row.language) || row.language != row.target {
        return Err(MissingIdentityField("language (must match target)"))
      } else if is_blank_string(row.module_path) {
        return Err(MissingIdentityField("module_path"))
      } else if is_blank_string(row.symbol) {
        return Err(MissingIdentityField("symbol"))
      } else if is_blank_string(row.stable_goal_alias) {
        return Err(MissingIdentityField("stable_goal_alias"))
      } else if !q07_is_sha256_hex(row.interface_digest) {
        return Err(InvalidDigestFormat("interface_digest must be 64-hex sha256"))
      } else if !q07_is_sha256_hex(row.source_digest) {
        return Err(InvalidDigestFormat("source_digest must be 64-hex sha256"))
      } else if !is_valid_git_tree_sha(row.tree_oid) {
        return Err(InvalidDigestFormat("tree_oid must be 40-hex or 64-hex git OID"))
      } else {
        return Err(InvalidDigestFormat("contract_digest must be 64-hex sha256"))
      }
    }
    if !semantic_complete {
      if !valid_scope {
        return Err(MissingSemanticField("scope (must be model|implementation|interface)"))
      } else if is_blank_string(row.signature) {
        return Err(MissingSemanticField("signature"))
      } else if is_blank_string(row.semantic_profile) {
        return Err(MissingSemanticField("semantic_profile"))
      } else if !row.named_assumptions_declared {
        return Err(MissingSemanticField("named_assumptions"))
      } else if row.postconditions.length() == 0 || row.guarantees.length() == 0 {
        return Err(MissingSemanticField("postconditions/guarantees"))
      } else if !q07_str_array_eq(row.postconditions, row.guarantees) {
        return Err(MissingSemanticField("postconditions and guarantees must match"))
      } else if row.effects.length() == 0 {
        return Err(MissingSemanticField("effects"))
      } else if is_blank_string(row.memory_footprint) {
        return Err(MissingSemanticField("memory_footprint"))
      } else if is_blank_string(row.alias_discipline) {
        return Err(MissingSemanticField("alias_discipline"))
      } else if is_blank_string(row.representation_layout) {
        return Err(MissingSemanticField("representation_layout"))
      } else if is_blank_string(row.foreign_contract_ref) {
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
// Canonical JSON Serialization & Strict Fail-Closed Parser (Q07-04, Q07-05, Q07-09)
// ---------------------------------------------------------------------------

///|
fn write_caller_dep_json(sb : StringBuilder, dep : CallerDependencyRef) -> Unit {
  sb.write_string("{\"callee_contract_digest\":")
  write_quoted_json_str(sb, dep.callee_contract_digest)
  sb.write_string(",\"callee_interface_digest\":")
  write_quoted_json_str(sb, dep.callee_interface_digest)
  sb.write_string(",\"callee_row_id\":")
  write_quoted_json_str(sb, dep.callee_row_id)
  sb.write_string(",\"digest_kind\":")
  write_quoted_json_str(sb, dep.digest_kind)
  sb.write_char('}')
}

///|
fn write_translation_check_json(
  sb : StringBuilder,
  chk : DefinitionTranslationCheck,
) -> Unit {
  sb.write_string("{\"backend\":")
  write_quoted_json_str(sb, chk.backend)
  sb.write_string(",\"check_digest\":")
  write_quoted_json_str(sb, chk.check_digest)
  sb.write_string(",\"check_id\":")
  write_quoted_json_str(sb, chk.check_id)
  sb.write_string(",\"expected_contract_digest\":")
  write_quoted_json_str(sb, chk.expected_contract_digest)
  sb.write_string(",\"expected_interface_digest\":")
  write_quoted_json_str(sb, chk.expected_interface_digest)
  sb.write_string(",\"postcondition_count_projected\":")
  sb.write_string(chk.postcondition_count_projected.to_string())
  sb.write_string(",\"postcondition_count_source\":")
  sb.write_string(chk.postcondition_count_source.to_string())
  sb.write_string(",\"precondition_count_projected\":")
  sb.write_string(chk.precondition_count_projected.to_string())
  sb.write_string(",\"precondition_count_source\":")
  sb.write_string(chk.precondition_count_source.to_string())
  sb.write_string(",\"projected_goal_digest\":")
  write_quoted_json_str(sb, chk.projected_goal_digest)
  sb.write_string(",\"row_id\":")
  write_quoted_json_str(sb, chk.row_id)
  sb.write_string(",\"signature_preserved\":")
  sb.write_string(if chk.signature_preserved { "true" } else { "false" })
  sb.write_string(",\"source_definition_digest\":")
  write_quoted_json_str(sb, chk.source_definition_digest)
  sb.write_string(",\"stable_goal_alias\":")
  write_quoted_json_str(sb, chk.stable_goal_alias)
  sb.write_string(",\"symbol\":")
  write_quoted_json_str(sb, chk.symbol)
  sb.write_string(",\"target\":")
  write_quoted_json_str(sb, chk.target)
  sb.write_char('}')
}

///|
/// Serialize a `ContractRowIR` to deterministic canonical JSON (`silverfire-contract-ir/1`).
pub fn ContractRowIR::to_canonical_json(self : ContractRowIR) -> String {
  let sb = StringBuilder(capacity=768)
  sb.write_string("{\"alias_discipline\":")
  write_quoted_json_str(sb, self.alias_discipline)
  sb.write_string(",\"contract_digest\":")
  write_quoted_json_str(sb, self.contract_digest)
  sb.write_string(",\"dependencies\":[")
  for i = 0; i < self.dependencies.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_caller_dep_json(sb, self.dependencies[i])
  }
  sb.write_string("],\"effects\":")
  write_compact_str_array(sb, self.effects)
  sb.write_string(",\"foreign_contract_ref\":")
  write_quoted_json_str(sb, self.foreign_contract_ref)
  sb.write_string(",\"format\":")
  write_quoted_json_str(sb, self.format)
  sb.write_string(",\"guarantees\":")
  write_compact_str_array(sb, self.guarantees)
  sb.write_string(",\"id\":")
  write_quoted_json_str(sb, self.id)
  sb.write_string(",\"interface_digest\":")
  write_quoted_json_str(sb, self.interface_digest)
  sb.write_string(",\"invariants\":")
  write_compact_str_array(sb, self.invariants)
  sb.write_string(",\"language\":")
  write_quoted_json_str(sb, self.language)
  sb.write_string(",\"memory_footprint\":")
  write_quoted_json_str(sb, self.memory_footprint)
  sb.write_string(",\"module_path\":")
  write_quoted_json_str(sb, self.module_path)
  sb.write_string(",\"named_assumptions\":")
  write_compact_str_array(sb, self.named_assumptions)
  sb.write_string(",\"postconditions\":")
  write_compact_str_array(sb, self.postconditions)
  sb.write_string(",\"preconditions\":")
  write_compact_str_array(sb, self.preconditions)
  sb.write_string(",\"representation_layout\":")
  write_quoted_json_str(sb, self.representation_layout)
  sb.write_string(",\"schema\":")
  write_quoted_json_str(sb, self.schema)
  sb.write_string(",\"scope\":")
  write_quoted_json_str(sb, self.scope)
  sb.write_string(",\"semantic_profile\":")
  write_quoted_json_str(sb, self.semantic_profile)
  sb.write_string(",\"signature\":")
  write_quoted_json_str(sb, self.signature)
  sb.write_string(",\"source_digest\":")
  write_quoted_json_str(sb, self.source_digest)
  sb.write_string(",\"source_prover_syntax\":")
  write_quoted_json_str(sb, self.source_prover_syntax)
  sb.write_string(",\"stable_goal_alias\":")
  write_quoted_json_str(sb, self.stable_goal_alias)
  sb.write_string(",\"symbol\":")
  write_quoted_json_str(sb, self.symbol)
  sb.write_string(",\"target\":")
  write_quoted_json_str(sb, self.target)
  match self.translation_check {
    Some(chk) => {
      sb.write_string(",\"translation_check\":")
      write_translation_check_json(sb, chk)
    }
    None => sb.write_string(",\"translation_check\":null")
  }
  sb.write_string(",\"tree_oid\":")
  write_quoted_json_str(sb, self.tree_oid)
  sb.write_string(",\"uses\":")
  write_compact_str_array(sb, self.uses)
  sb.write_string(",\"uses_any\":")
  write_compact_str_array(sb, self.uses_any)
  sb.write_char('}')
  sb.to_string()
}

///|
fn q07_json_req_str(
  obj : Map[String, JsonVal],
  key : String,
  is_identity : Bool,
) -> Result[String, ContractIrError] {
  match obj.get(key) {
    Some(JStr(s)) =>
      if is_blank_string(s) {
        if is_identity {
          Err(MissingIdentityField(key))
        } else {
          Err(MissingSemanticField(key))
        }
      } else {
        Ok(s)
      }
    Some(_) =>
      if is_identity {
        Err(MissingIdentityField(key + " must be a string"))
      } else {
        Err(MissingSemanticField(key + " must be a string"))
      }
    None =>
      if is_identity {
        Err(MissingIdentityField(key))
      } else {
        Err(MissingSemanticField(key))
      }
  }
}

///|
fn q07_json_req_str_arr(
  obj : Map[String, JsonVal],
  key : String,
) -> Result[Array[String], ContractIrError] {
  match obj.get(key) {
    Some(JArr(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          JStr(s) => out.push(s)
          _ => return Err(MissingSemanticField(key + " elements must be strings"))
        }
      }
      Ok(out)
    }
    Some(_) => Err(MissingSemanticField(key + " must be an array of strings"))
    None => Err(MissingSemanticField(key))
  }
}

///|
fn q07_json_req_int(
  obj : Map[String, JsonVal],
  key : String,
) -> Result[Int, ContractIrError] {
  match obj.get(key) {
    Some(JInt(n)) => Ok(n)
    _ => Err(TranslationCheckFailed("translation_check missing integer field '" + key + "'"))
  }
}

///|
fn q07_json_req_bool(
  obj : Map[String, JsonVal],
  key : String,
) -> Result[Bool, ContractIrError] {
  match obj.get(key) {
    Some(JBool(b)) => Ok(b)
    _ => Err(TranslationCheckFailed("translation_check missing bool field '" + key + "'"))
  }
}

///|
fn parse_translation_check_jobj(
  obj : Map[String, JsonVal],
) -> Result[DefinitionTranslationCheck, ContractIrError] {
  let check_id = match q07_json_req_str(obj, "check_id", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing check_id"))
  }
  let row_id = match q07_json_req_str(obj, "row_id", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing row_id"))
  }
  let stable_goal_alias = match q07_json_req_str(obj, "stable_goal_alias", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing stable_goal_alias"))
  }
  let target = match q07_json_req_str(obj, "target", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing target"))
  }
  let symbol = match q07_json_req_str(obj, "symbol", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing symbol"))
  }
  let backend = match q07_json_req_str(obj, "backend", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing backend"))
  }
  let source_definition_digest = match
    q07_json_req_str(obj, "source_definition_digest", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing source_definition_digest"))
  }
  let projected_goal_digest = match
    q07_json_req_str(obj, "projected_goal_digest", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing projected_goal_digest"))
  }
  let expected_interface_digest = match
    q07_json_req_str(obj, "expected_interface_digest", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing expected_interface_digest"))
  }
  let expected_contract_digest = match
    q07_json_req_str(obj, "expected_contract_digest", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing expected_contract_digest"))
  }
  let signature_preserved = match q07_json_req_bool(obj, "signature_preserved") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let precondition_count_source = match
    q07_json_req_int(obj, "precondition_count_source") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let precondition_count_projected = match
    q07_json_req_int(obj, "precondition_count_projected") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let postcondition_count_source = match
    q07_json_req_int(obj, "postcondition_count_source") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let postcondition_count_projected = match
    q07_json_req_int(obj, "postcondition_count_projected") {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let check_digest = match q07_json_req_str(obj, "check_digest", true) {
    Ok(s) => s
    Err(_) => return Err(TranslationCheckFailed("missing check_digest"))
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
/// Parse and strictly validate a `ContractRowIR` JSON payload (`Q07-04`, `Q07-05`, `Q07-09`).
/// Immediately rejects WhyML payloads fail-closed with `WhymlContractRowForbidden`.
pub fn parse_contract_row_ir_json(
  raw : String,
) -> Result[ContractRowIR, ContractIrError] {
  let raw_has_whyml = detect_whyml_contract_format(raw)
  // Governed directly by proved WhyML rejection kernel
  if !@proofs.whyml_format_rejected_kernel(true, raw_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "WhyML (.mlw / why3 / whyml) payload is forbidden as a ContractRowIR interchange format",
      ),
    )
  }
  let root = match parse_json_strict(raw) {
    Ok(v) => v
    Err(e) => return Err(InvalidJsonPayload(e))
  }
  let obj = match root {
    JObj(m) => m
    _ => return Err(InvalidJsonPayload("ContractRowIR root must be a JSON object"))
  }
  let schema = match obj.get("schema") {
    Some(JStr(s)) => s
    _ => return Err(InvalidSchema("missing string field 'schema'"))
  }
  let format = match obj.get("format") {
    Some(JStr(s)) => s
    None => CONTRACT_ROW_IR_FORMAT_V1
    _ => return Err(InvalidSchema("field 'format' must be a string"))
  }
  let fmt_whyml = q07_contains_whyml_token(schema) ||
    q07_contains_whyml_token(format)
  let canon_schema = schema == CONTRACT_ROW_IR_SCHEMA_V1 &&
    format == CONTRACT_ROW_IR_FORMAT_V1
  if !@proofs.whyml_format_rejected_kernel(canon_schema, fmt_whyml) {
    if fmt_whyml {
      return Err(
        WhymlContractRowForbidden(
          "schema/format declares forbidden WhyML format ('" +
          schema +
          "' / '" +
          format +
          "')",
        ),
      )
    }
    return Err(
      InvalidSchema(
        "expected schema='" +
        CONTRACT_ROW_IR_SCHEMA_V1 +
        "' format='" +
        CONTRACT_ROW_IR_FORMAT_V1 +
        "'",
      ),
    )
  }

  let id = match q07_json_req_str(obj, "id", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target = match q07_json_req_str(obj, "target", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let language = match q07_json_req_str(obj, "language", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let module_path = match q07_json_req_str(obj, "module_path", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let symbol = match q07_json_req_str(obj, "symbol", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let stable_goal_alias = match q07_json_req_str(obj, "stable_goal_alias", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let interface_digest = match q07_json_req_str(obj, "interface_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_digest = match q07_json_req_str(obj, "source_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match q07_json_req_str(obj, "tree_oid", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let contract_digest = match q07_json_req_str(obj, "contract_digest", true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let scope = match q07_json_req_str(obj, "scope", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let signature = match q07_json_req_str(obj, "signature", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let semantic_profile = match q07_json_req_str(obj, "semantic_profile", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let preconditions = match q07_json_req_str_arr(obj, "preconditions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let postconditions = match q07_json_req_str_arr(obj, "postconditions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let guarantees = match q07_json_req_str_arr(obj, "guarantees") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let invariants = match q07_json_req_str_arr(obj, "invariants") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let effects = match q07_json_req_str_arr(obj, "effects") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let memory_footprint = match q07_json_req_str(obj, "memory_footprint", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let alias_discipline = match q07_json_req_str(obj, "alias_discipline", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let representation_layout = match
    q07_json_req_str(obj, "representation_layout", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let foreign_contract_ref = match
    q07_json_req_str(obj, "foreign_contract_ref", false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let named_assumptions = match q07_json_req_str_arr(obj, "named_assumptions") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let uses = match q07_json_req_str_arr(obj, "uses") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let uses_any = match q07_json_req_str_arr(obj, "uses_any") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dependencies : Array[CallerDependencyRef] = []
  match obj.get("dependencies") {
    Some(JArr(items)) =>
      for item in items {
        match item {
          JObj(dm) => {
            let callee_row_id = match dm.get("callee_row_id") {
              Some(JStr(s)) => s
              _ => return Err(MissingSemanticField("dependencies[].callee_row_id"))
            }
            let digest_kind = match dm.get("digest_kind") {
              Some(JStr(s)) => s
              _ => ""
            }
            let callee_interface_digest = match
              dm.get("callee_interface_digest") {
              Some(JStr(s)) => s
              _ => ""
            }
            let callee_contract_digest = match dm.get("callee_contract_digest") {
              Some(JStr(s)) => s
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
    Some(JStr(s)) => s
    None => ""
    _ => return Err(InvalidSchema("source_prover_syntax must be a string"))
  }
  let translation_check : DefinitionTranslationCheck? = match
    obj.get("translation_check") {
    None | Some(JNull) => None
    Some(JObj(cm)) =>
      match parse_translation_check_jobj(cm) {
        Ok(chk) => Some(chk)
        Err(e) => return Err(e)
      }
    Some(_) =>
      return Err(
        TranslationCheckFailed("translation_check must be a JSON object or null"),
      )
  }

  let row : ContractRowIR = {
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
  match validate_contract_row_ir(row) {
    Ok(_) => Ok(row)
    Err(e) => Err(e)
  }
}

// ---------------------------------------------------------------------------
// Q07-01: Pure MoonBit control-plane compliance check
// ---------------------------------------------------------------------------

///|
#derive(Eq, Debug)
pub(all) struct ControlPlaneComplianceReport {
  verdict : EvidenceVerdict
  checked_modules : Array[String]
  violations : Array[String]
}

///|
fn q07_extract_native_stubs_from_moon_pkg(content : String) -> Array[String] {
  let out : Array[String] = []
  for raw_line in q07_split_lines(content) {
    let line = q07_trim(raw_line)
    if line.contains("native-stub") {
      // Collect quoted `.c` filenames on this line
      let n = line.length()
      let mut i = 0
      while i < n {
        if line.code_unit_at(i).to_int() == 0x22 {
          i = i + 1
          let sb = StringBuilder()
          while i < n && line.code_unit_at(i).to_int() != 0x22 {
            sb.write_char(Int::unsafe_to_char(line.code_unit_at(i).to_int()))
            i = i + 1
          }
          let tok = sb.to_string()
          if tok.has_suffix(".c") {
            out.push(q07_path_basename(tok))
          }
          if i < n {
            i = i + 1
          }
        } else {
          i = i + 1
        }
      }
    }
  }
  out
}

///|
fn q07_is_forbidden_control_plane_ext(ext : String) -> Bool {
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
fn q07_is_fixture_path(rel_path : String) -> Bool {
  rel_path.contains("/fixtures/") ||
  rel_path.has_prefix("fixtures/") ||
  rel_path.contains("/testdata/") ||
  rel_path.has_prefix("testdata/")
}

///|
/// Verify that all Silverfire control-plane packages are implemented in MoonBit
/// with zero Python or non-MoonBit control-plane scripts (`Q07-01`).
/// Governed directly by `@proofs.control_plane_moonbit_only_admissible`.
pub fn check_control_plane_moonbit_only(
  files : Array[(String, String)],
  control_plane_dirs : Array[String],
) -> ControlPlaneComplianceReport {
  let checked_modules : Array[String] = []
  let violations : Array[String] = []
  let mut moon_mod_count = 0
  let mut mbt_module_count = 0

  for raw_dir in control_plane_dirs {
    let dir = q07_trim(raw_dir)
    if dir == "" {
      continue
    }
    checked_modules.push(dir)
    let prefix = if dir.has_suffix("/") { dir } else { dir + "/" }
    let mut has_moon_mod = false
    let mut has_mbt = false
    let declared_stubs : Array[String] = []

    // First pass: collect moon.mod, .mbt presence, and declared moon.pkg native-stubs
    for pair in files {
      let (path, content) = pair
      if path == dir + "/moon.mod" || path == prefix + "moon.mod" {
        has_moon_mod = true
      }
      if path.has_prefix(prefix) {
        if path.has_suffix(".mbt") {
          has_mbt = true
        }
        if q07_path_basename(path) == "moon.pkg" {
          for stub in q07_extract_native_stubs_from_moon_pkg(content) {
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
      violations.push("control-plane module '" + dir + "' contains no .mbt sources")
    }

    // Second pass: flag any non-MoonBit control-plane implementation file
    for pair in files {
      let (path, _) = pair
      if !path.has_prefix(prefix) {
        continue
      }
      if q07_is_fixture_path(path) {
        continue
      }
      let ext = q07_path_extension_lower(path)
      if q07_is_forbidden_control_plane_ext(ext) {
        violations.push(
          "non-moonbit-control-plane-source: '" +
          path +
          "' (extension '" +
          ext +
          "' is forbidden in MoonBit control-plane module '" +
          dir +
          "')",
        )
      } else if ext == ".c" {
        let base = q07_path_basename(path)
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

  let ok = @proofs.control_plane_moonbit_only_admissible(
    checked_modules.length(),
    moon_mod_count,
    mbt_module_count,
    violations.length(),
  )
  let verdict = if ok { VerdictPassed } else { VerdictFailed }
  { verdict, checked_modules, violations }
}

// ---------------------------------------------------------------------------
// Q07-06 & Q07-07: Prover Goal Projection & Per-Definition Translation Check
// ---------------------------------------------------------------------------

///|
/// Backend-specific projected goal carrying canonical `ContractRowIR` identity,
/// all preconditions/guarantees, native backend syntax, and its attached
/// per-definition `DefinitionTranslationCheck` (`Q07-06`, `Q07-07`).
#derive(Eq, Debug)
pub(all) struct ProjectedProverGoal {
  schema : String
  backend : ProverBackendKind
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
  translation_check : DefinitionTranslationCheck?
}

///|
pub fn ProjectedProverGoal::to_canonical_json(
  self : ProjectedProverGoal,
) -> String {
  let sb = StringBuilder(capacity=768)
  sb.write_string("{\"backend\":")
  write_quoted_json_str(sb, self.backend.as_str())
  sb.write_string(",\"contract_digest\":")
  write_quoted_json_str(sb, self.contract_digest)
  sb.write_string(",\"guarantees\":")
  write_compact_str_array(sb, self.guarantees)
  sb.write_string(",\"interface_digest\":")
  write_quoted_json_str(sb, self.interface_digest)
  sb.write_string(",\"invariants\":")
  write_compact_str_array(sb, self.invariants)
  sb.write_string(",\"module_path\":")
  write_quoted_json_str(sb, self.module_path)
  sb.write_string(",\"named_assumptions\":")
  write_compact_str_array(sb, self.named_assumptions)
  sb.write_string(",\"native_goal_syntax\":")
  write_quoted_json_str(sb, self.native_goal_syntax)
  sb.write_string(",\"postconditions\":")
  write_compact_str_array(sb, self.postconditions)
  sb.write_string(",\"preconditions\":")
  write_compact_str_array(sb, self.preconditions)
  sb.write_string(",\"row_id\":")
  write_quoted_json_str(sb, self.row_id)
  sb.write_string(",\"schema\":")
  write_quoted_json_str(sb, self.schema)
  sb.write_string(",\"scope\":")
  write_quoted_json_str(sb, self.scope)
  sb.write_string(",\"semantic_profile\":")
  write_quoted_json_str(sb, self.semantic_profile)
  sb.write_string(",\"signature\":")
  write_quoted_json_str(sb, self.signature)
  sb.write_string(",\"source_digest\":")
  write_quoted_json_str(sb, self.source_digest)
  sb.write_string(",\"stable_goal_alias\":")
  write_quoted_json_str(sb, self.stable_goal_alias)
  sb.write_string(",\"symbol\":")
  write_quoted_json_str(sb, self.symbol)
  sb.write_string(",\"target\":")
  write_quoted_json_str(sb, self.target)
  match self.translation_check {
    Some(chk) => {
      sb.write_string(",\"translation_check\":")
      write_translation_check_json(sb, chk)
    }
    None => sb.write_string(",\"translation_check\":null")
  }
  sb.write_string(",\"tree_oid\":")
  write_quoted_json_str(sb, self.tree_oid)
  sb.write_char('}')
  sb.to_string()
}

///|
fn render_native_goal_syntax(
  row : ContractRowIR,
  backend : ProverBackendKind,
) -> String {
  let sb = StringBuilder(capacity=512)
  match backend {
    ProverLean4 => {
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
    ProverMoonProve => {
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
    ProverEasyCrypt => {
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
    ProverQuint => {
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
    ProverVeil => {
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
    ProverMars => {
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
    ProverCbmc => {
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
/// Project a validated canonical `ContractRowIR` into a backend-specific
/// `ProjectedProverGoal` (`Lean4`, `MoonProve`, `EasyCrypt`, `Quint`, `Veil`,
/// `Mars`, `CBMC`) with an attached, digest-sealed `DefinitionTranslationCheck`
/// (`Q07-06`, `Q07-07`).
/// Governed directly by `@proofs.prover_goal_projection_admissible`.
pub fn project_contract_row_to_prover_goal(
  row : ContractRowIR,
  backend : ProverBackendKind,
) -> Result[ProjectedProverGoal, ContractIrError] {
  match validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let native_goal_syntax = render_native_goal_syntax(row, backend)
  let has_whyml = detect_whyml_contract_format(native_goal_syntax) ||
    row_contains_whyml_format(row)
  let goal_digest = sha256_utf8_hex(native_goal_syntax)
  let src_def_digest = compute_source_definition_digest(row)
  let chk_draft : DefinitionTranslationCheck = {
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
  let chk : DefinitionTranslationCheck = {
    ..chk_draft,
    check_digest: compute_translation_check_digest(chk_draft),
  }
  let goal : ProjectedProverGoal = {
    schema: PROVER_GOAL_SCHEMA_V1,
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
  if !@proofs.prover_goal_projection_admissible(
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
/// Native prover goal descriptor for projecting native `moon prove`, `MARS`,
/// `Quint`, `Veil`, and `EasyCrypt` goals INTO `ContractRowIR` (`Q07-06`, `Q07-07`).
#derive(Eq, Debug)
pub(all) struct NativeProverGoalInput {
  backend : ProverBackendKind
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
/// Project a native goal authored in `moon prove`, `MARS`, `Quint`, `Veil`, or
/// `EasyCrypt` into a schema-conforming `ContractRowIR` while keeping its native
/// prover syntax and attaching a verified `DefinitionTranslationCheck` (`Q07-06`, `Q07-07`).
pub fn project_native_prover_goal_to_contract_row(
  input : NativeProverGoalInput,
) -> Result[ContractRowIR, ContractIrError] {
  let syn_has_whyml = detect_whyml_contract_format(input.native_prover_syntax)
  if !@proofs.whyml_format_rejected_kernel(true, syn_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "native prover goal uses forbidden WhyML format",
      ),
    )
  }
  if is_blank_string(input.native_prover_syntax) {
    return Err(
      UnprojectedRawProverOutput("native_prover_syntax must be non-empty"),
    )
  }
  let iface_digest = compute_interface_digest_canonical(
    input.target,
    input.module_path,
    input.symbol,
    input.signature,
  )
  let src_digest = sha256_utf8_hex(input.native_prover_syntax)
  let base_row = make_contract_row_ir(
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
  match validate_contract_row_ir(base_row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let chk_draft : DefinitionTranslationCheck = {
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
  let chk : DefinitionTranslationCheck = {
    ..chk_draft,
    check_digest: compute_translation_check_digest(chk_draft),
  }
  let projected_row : ContractRowIR = { ..base_row, translation_check: Some(chk) }
  if !@proofs.prover_goal_projection_admissible(
      true,
      true,
      true,
      true,
      input.preconditions.length(),
      projected_row.preconditions.length(),
      input.guarantees.length(),
      projected_row.guarantees.length(),
      row_contains_whyml_format(projected_row),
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
/// Validate an intake payload emitted by a prover adapter (`Q07-06`, `Q07-07`, `Q07-09`):
/// - Rejects WhyML payloads fail-closed (`whyml-contract-row-forbidden`).
/// - Rejects raw unprojected prover text (`unprojected-raw-prover-output`).
/// - Requires a valid `ContractRowIR` carrying a present, intact `DefinitionTranslationCheck`
///   (`missing-translation-check` / `translation-check-failed`).
pub fn validate_prover_intake_payload(
  raw_payload : String,
) -> Result[ContractRowIR, ContractIrError] {
  let raw_has_whyml = detect_whyml_contract_format(raw_payload)
  if !@proofs.whyml_format_rejected_kernel(true, raw_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "prover intake rejected WhyML contract row payload",
      ),
    )
  }
  let is_raw_prover = q07_looks_like_raw_prover_text(raw_payload)
  if !@proofs.prover_goal_projection_admissible(
      !is_raw_prover, true, !is_raw_prover, !is_raw_prover, 0, 0, 1, 1, false,
    ) {
    return Err(
      UnprojectedRawProverOutput(
        "prover adapter returned raw prover text instead of a silverfire-contract-ir/1 ContractRowIR",
      ),
    )
  }
  let row = match parse_contract_row_ir_json(raw_payload) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match verify_projected_row_translation_check(row) {
    Ok(_) => Ok(row)
    Err(e) => Err(e)
  }
}

///|
/// Verify the attached per-definition `DefinitionTranslationCheck` on a projected
/// `ContractRowIR` (`Q07-07`), governed by `@proofs.definition_translation_admissible`.
pub fn verify_projected_row_translation_check(
  row : ContractRowIR,
) -> Result[Unit, ContractIrError] {
  match validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match row.translation_check {
    None => {
      if !@proofs.definition_translation_admissible(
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
      let goal_ok = q07_is_sha256_hex(chk.projected_goal_digest) &&
        q07_is_sha256_hex(chk.source_definition_digest) &&
        (if row.source_prover_syntax != "" {
          chk.source_definition_digest == sha256_utf8_hex(row.source_prover_syntax) &&
          chk.source_definition_digest == row.source_digest &&
          chk.projected_goal_digest == row.contract_digest
        } else {
          true
        })
      let chk_digest_ok = chk.check_digest == compute_translation_check_digest(chk)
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
      let post_exact = chk.postcondition_count_source == row.postconditions.length() &&
        chk.postcondition_count_projected == row.postconditions.length()
      if !@proofs.definition_translation_admissible(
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
/// Structured result of `verify_definition_translation` (`Q07-07`).
#derive(Eq, Debug)
pub(all) struct TranslationCheckResult {
  verdict : EvidenceVerdict
  row_id : String
  backend : String
  reasons : Array[String]
}

///|
/// Strip all line and (possibly nested) block comments for `backend` while
/// preserving string literals (`"..."`) and MARS backtick spans (`` `...` ``).
/// Fails closed on unclosed block comments (`W3-08`).
fn q07_strip_backend_comments(
  src : String,
  backend : ProverBackendKind,
) -> Result[String, String] {
  let use_dash_comment = backend == ProverLean4 ||
    backend == ProverVeil ||
    backend == ProverMars
  let use_slash_comment = backend == ProverMoonProve ||
    backend == ProverQuint ||
    backend == ProverCbmc
  let use_ec_comment = backend == ProverEasyCrypt
  let use_backtick = backend == ProverMars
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
/// Verify a per-definition translation from `ContractRowIR` to a `ProjectedProverGoal`
/// (`Q07-07`, `W3-08`): reconstructs the expected canonical backend goal, strips
/// comments from both actual and expected native syntax, and enforces exact
/// proposition agreement alongside translation-check digests.
/// Governed directly by `@proofs.definition_translation_admissible`.
pub fn verify_definition_translation(
  row : ContractRowIR,
  projected : ProjectedProverGoal,
) -> TranslationCheckResult {
  let reasons : Array[String] = []
  match validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => {
      reasons.push("source-row-invalid: " + e.to_string())
      return {
        verdict: VerdictFailed,
        row_id: row.id,
        backend: projected.backend.as_str(),
        reasons,
      }
    }
  }
  if detect_whyml_contract_format(projected.native_goal_syntax) {
    reasons.push("whyml-contract-row-forbidden: projected goal contains WhyML")
    return {
      verdict: VerdictFailed,
      row_id: row.id,
      backend: projected.backend.as_str(),
      reasons,
    }
  }

  let expected_syntax = render_native_goal_syntax(row, projected.backend)
  let (actual_code, expected_code, prop_structure_ok) = match
    (
      q07_strip_backend_comments(projected.native_goal_syntax, projected.backend),
      q07_strip_backend_comments(expected_syntax, projected.backend),
    ) {
    (Ok(act), Ok(exp)) => {
      let norm_act = q07_normalize_ws(act)
      let norm_exp = q07_normalize_ws(exp)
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
      reasons.push("missing-translation-check: projected goal carries no DefinitionTranslationCheck")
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
      let actual_goal_sha = sha256_utf8_hex(projected.native_goal_syntax)
      let expected_chk_sha = compute_translation_check_digest(chk)
      let r_ok = chk.row_id == row.id && projected.row_id == row.id
      if !r_ok {
        reasons.push("row-id-mismatch")
      }
      let alias_in_syntax = if projected.backend == ProverMoonProve {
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
        q07_normalize_ws(projected.signature) == q07_normalize_ws(row.signature) &&
        chk.target == row.target &&
        projected.target == row.target &&
        projected.module_path == row.module_path &&
        projected.scope == row.scope &&
        projected.semantic_profile == row.semantic_profile &&
        chk.symbol == row.symbol &&
        projected.symbol == row.symbol &&
        chk.source_definition_digest == compute_source_definition_digest(row)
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

  let mut pre_exact = q07_str_array_eq(row.preconditions, projected.preconditions) &&
    pre_src == row.preconditions.length() &&
    pre_proj == projected.preconditions.length() &&
    prop_structure_ok
  for pre in row.preconditions {
    if !actual_code.contains(q07_normalize_ws(pre)) {
      pre_exact = false
    }
  }
  if !pre_exact {
    reasons.push("preconditions-dropped-or-altered")
  }

  let mut post_exact = q07_str_array_eq(
      row.postconditions,
      projected.postconditions,
    ) &&
    q07_str_array_eq(row.guarantees, projected.guarantees) &&
    post_src == row.postconditions.length() &&
    post_proj == projected.postconditions.length() &&
    prop_structure_ok
  for post in row.postconditions {
    if !actual_code.contains(q07_normalize_ws(post)) {
      post_exact = false
    }
  }
  if !post_exact {
    reasons.push("postconditions-dropped-or-altered")
  }

  let ok = @proofs.definition_translation_admissible(
    has_chk, chk_row_ok, chk_alias_ok, chk_sig_ok, chk_iface_ok, chk_contract_ok,
    chk_goal_ok, chk_digest_ok, pre_src, pre_proj, post_src, post_proj,
    pre_exact, post_exact,
  )
  let verdict = if ok { VerdictPassed } else { VerdictFailed }
  { verdict, row_id: row.id, backend: projected.backend.as_str(), reasons }
}

// ---------------------------------------------------------------------------
// Q07-08: Caller Binding Strictly by Interface Digest (never BodyDigest)
// ---------------------------------------------------------------------------

///|
#derive(Eq, Debug)
pub(all) struct CallerBindingResult {
  verdict : EvidenceVerdict
  caller_row_id : String
  bound_count : Int
  rejected_count : Int
  reasons : Array[String]
}

///|
/// Bind caller contract dependencies strictly by callee row id + canonical
/// `interface_digest` (and `contract_digest`) (`Q07-08`).
/// - Stays intact across body-only callee edits that preserve `interface_digest`
///   and `contract_digest`.
/// - Fails closed on:
///   - `BodyDigest` / `body_digest` / `source_digest` citations (`body-digest-binding-forbidden`),
///   - name-only unbound references (blank digest or `uses`/`uses_any` entry missing
///     a digest-bound `CallerDependencyRef`) (`unbound-name-only-reference`),
///   - unknown callee row id or stale/mismatched `interface_digest` / `contract_digest`.
/// Governed directly by `@proofs.caller_interface_binding_admissible` and
/// `@proofs.caller_binding_aggregate_admissible`.
pub fn bind_caller_to_interface_digest(
  caller : ContractRowIR,
  callees : Array[ContractRowIR],
  known_body_digests? : Map[String, String] = Map([]),
) -> CallerBindingResult {
  let reasons : Array[String] = []
  let caller_valid = match validate_contract_row_ir(caller) {
    Ok(_) => true
    Err(e) => {
      reasons.push("caller-row-invalid: " + e.to_string())
      false
    }
  }

  let callee_map : Map[String, ContractRowIR] = Map([])
  let conflicting_callees : Map[String, Bool] = Map([])
  for c in callees {
    match validate_contract_row_ir(c) {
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

  // Verify every `uses` / `uses_any` reference has a digest-bound dependency entry
  let bound_dep_ids : Map[String, Bool] = Map([])
  for dep in caller.dependencies {
    if !is_blank_string(dep.callee_row_id) {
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
    let kind_low = q07_ascii_lower(q07_trim(dep.digest_kind))
    let uses_iface_kind = kind_low == CALLER_BINDING_KIND_INTERFACE_DIGEST
    let uses_body_kind = kind_low == "body_digest" ||
      kind_low == "bodydigest" ||
      kind_low == "source_digest" ||
      kind_low == "sourcedigest"
    let has_nonempty_digests = q07_is_sha256_hex(dep.callee_interface_digest) &&
      q07_is_sha256_hex(dep.callee_contract_digest)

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
          let expected_callee_iface = compute_interface_digest_canonical(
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

    // Proved kernel governs EVERY dependency admission directly!
    if @proofs.caller_interface_binding_admissible(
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
        reasons.push(
          "unknown-callee-row-id: '" + dep.callee_row_id + "' not found",
        )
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

  let ok = @proofs.caller_binding_aggregate_admissible(
    caller_valid, unbound_uses_count, rejected_count,
  )
  let verdict = if ok { VerdictPassed } else { VerdictFailed }
  {
    verdict,
    caller_row_id: caller.id,
    bound_count,
    rejected_count: rejected_count + unbound_uses_count,
    reasons,
  }
}

// ---------------------------------------------------------------------------
// Q07-02: Uniform LanguageAdapter Trait, Registry & Interface Boundary Audit
// ---------------------------------------------------------------------------

///|
#derive(Eq, Debug)
pub(all) struct AdapterSelfCheckReport {
  adapter_id : String
  target_language : String
  verdict : EvidenceVerdict
  rows_checked : Int
  detail : String
}

///|
/// Uniform host-language integration boundary (`Q07-02`).
/// New target languages implement this trait and register into
/// `LanguageAdapterRegistry` with ZERO edits to core orchestrators.
pub(open) trait LanguageAdapter {
  adapter_id(Self) -> String
  target_language(Self) -> String
  supported_extensions(Self) -> Array[String]
  self_check(Self) -> Result[AdapterSelfCheckReport, ContractIrError]
  compute_interface_digest(Self, String, String, String) -> Result[
    String,
    ContractIrError,
  ]
  parse_contract_rows(Self, String, String, String) -> Result[
    Array[ContractRowIR],
    ContractIrError,
  ]
  emit_contract_row_ir(Self, ContractRowIR) -> Result[String, ContractIrError]
  project_prover_goal(Self, ContractRowIR, ProverBackendKind) -> Result[
    ProjectedProverGoal,
    ContractIrError,
  ]
  check_definition_translation(Self, ContractRowIR, ProjectedProverGoal) -> TranslationCheckResult
}

///|
/// Uniform registry dispatching strictly through `&LanguageAdapter` trait objects
/// with ZERO hard-coded target-language branches (`Q07-02`).
pub struct LanguageAdapterRegistry {
  priv adapters : Map[String, &LanguageAdapter]
  priv order : Array[String]
}

///|
pub fn LanguageAdapterRegistry::new() -> LanguageAdapterRegistry {
  { adapters: Map([]), order: [] }
}

///|
pub fn LanguageAdapterRegistry::register(
  self : LanguageAdapterRegistry,
  adapter : &LanguageAdapter,
) -> Result[Unit, ContractIrError] {
  let lang = q07_ascii_lower(q07_trim(adapter.target_language()))
  let aid = q07_trim(adapter.adapter_id())
  if lang == "" || aid == "" {
    return Err(
      AdapterParseError("LanguageAdapter adapter_id and target_language must be non-empty"),
    )
  }
  let lang_has_whyml = q07_contains_whyml_token(lang) ||
    q07_contains_whyml_token(aid)
  if !@proofs.whyml_format_rejected_kernel(true, lang_has_whyml) {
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
pub fn LanguageAdapterRegistry::has_adapter(
  self : LanguageAdapterRegistry,
  target_language : String,
) -> Bool {
  self.adapters.contains(q07_ascii_lower(q07_trim(target_language)))
}

///|
pub fn LanguageAdapterRegistry::registered_languages(
  self : LanguageAdapterRegistry,
) -> Array[String] {
  let out : Array[String] = []
  for lang in self.order {
    out.push(lang)
  }
  out
}

///|
fn LanguageAdapterRegistry::resolve_adapter(
  self : LanguageAdapterRegistry,
  target_language : String,
) -> Result[&LanguageAdapter, ContractIrError] {
  let key = q07_ascii_lower(q07_trim(target_language))
  let found = self.adapters.get(key)
  let has = match found {
    Some(_) => true
    None => false
  }
  if !@proofs.language_adapter_boundary_admissible(has, true, 0) {
    return Err(AdapterNotRegistered(target_language))
  }
  match found {
    Some(a) => Ok(a)
    None => Err(AdapterNotRegistered(target_language))
  }
}

///|
pub fn LanguageAdapterRegistry::compute_interface_digest(
  self : LanguageAdapterRegistry,
  target_language : String,
  source_path : String,
  symbol : String,
  signature : String,
) -> Result[String, ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  adapter.compute_interface_digest(source_path, symbol, signature)
}

///|
pub fn LanguageAdapterRegistry::parse_contract_rows(
  self : LanguageAdapterRegistry,
  target_language : String,
  source_path : String,
  source_text : String,
  tree_oid : String,
) -> Result[Array[ContractRowIR], ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let rows = match adapter.parse_contract_rows(source_path, source_text, tree_oid) {
    Ok(rs) => rs
    Err(e) => return Err(e)
  }
  for r in rows {
    match validate_contract_row_ir(r) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(rows)
}

///|
pub fn LanguageAdapterRegistry::emit_contract_row_ir(
  self : LanguageAdapterRegistry,
  target_language : String,
  row : ContractRowIR,
) -> Result[String, ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  match validate_contract_row_ir(row) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  adapter.emit_contract_row_ir(row)
}

///|
pub fn LanguageAdapterRegistry::project_prover_goal(
  self : LanguageAdapterRegistry,
  target_language : String,
  row : ContractRowIR,
  backend : ProverBackendKind,
) -> Result[ProjectedProverGoal, ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  adapter.project_prover_goal(row, backend)
}

///|
pub fn LanguageAdapterRegistry::check_definition_translation(
  self : LanguageAdapterRegistry,
  target_language : String,
  row : ContractRowIR,
  projected : ProjectedProverGoal,
) -> Result[TranslationCheckResult, ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  Ok(adapter.check_definition_translation(row, projected))
}

///|
pub fn LanguageAdapterRegistry::run_self_check(
  self : LanguageAdapterRegistry,
  target_language : String,
) -> Result[AdapterSelfCheckReport, ContractIrError] {
  let adapter = match self.resolve_adapter(target_language) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  adapter.self_check()
}

///|
#derive(Eq, Debug)
pub(all) struct BoundaryAuditReport {
  verdict : EvidenceVerdict
  files_checked : Int
  violations : Array[String]
}

///|
/// Audit core control-plane orchestrator sources for hard-coded target-language
/// branches bypassing `LanguageAdapter` (`Q07-02` negative control).
/// Governed directly by `@proofs.language_adapter_boundary_admissible`.
pub fn audit_language_adapter_boundary(
  orchestrator_sources : Array[(String, String)],
) -> BoundaryAuditReport {
  let violations : Array[String] = []
  let mut has_trait_dispatch = false
  for pair in orchestrator_sources {
    let (path, content) = pair
    if content.contains("LanguageAdapter") {
      has_trait_dispatch = true
    }
    let lines = q07_split_lines(content)
    for idx = 0; idx < lines.length(); idx = idx + 1 {
      let line = q07_trim(lines[idx])
      if line == "" || line.has_prefix("//") {
        continue
      }
      let has_direct_branch = line.contains("== \"jasmin\"") ||
        line.contains("== \"moonbit\"") ||
        line.contains("== \"rust\"") ||
        line.contains("\"jasmin\" =>") ||
        line.contains("\"moonbit\" =>") ||
        line.contains("\"rust\" =>") ||
        line.contains(".has_suffix(\".jazz\")") ||
        line.contains("parse_jasmin_direct(")
      if has_direct_branch {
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
  let has_files = orchestrator_sources.length() > 0
  let ok = @proofs.language_adapter_boundary_admissible(
    has_files,
    has_trait_dispatch,
    violations.length(),
  )
  let verdict = if ok { VerdictPassed } else { VerdictFailed }
  { verdict, files_checked: orchestrator_sources.length(), violations }
}

// ---------------------------------------------------------------------------
// Q07-03: Shipped v1.0.0 MoonBitLanguageAdapter & JasminLanguageAdapter
// ---------------------------------------------------------------------------

///|
fn q07_is_valid_qualified_ident(sym : String) -> Bool {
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
    let is_id = (cu >= 0x61 && cu <= 0x7A) ||
      (cu >= 0x41 && cu <= 0x5A) ||
      (cu >= 0x30 && cu <= 0x39) ||
      cu == 0x5F
    if cu == 0x3A {
      if i + 1 >= n || sym.code_unit_at(i + 1).to_int() != 0x3A {
        return false
      }
      if i + 2 < n && sym.code_unit_at(i + 2).to_int() == 0x3A {
        return false
      }
      i = i + 2
    } else if is_id {
      i = i + 1
    } else {
      return false
    }
  }
  true
}

///|
fn q07_extract_ident_after(s : String, prefix : String) -> String {
  if !s.has_prefix(prefix) {
    return ""
  }
  let rest = q07_trim(s[prefix.length():s.length()].to_owned())
  let sb = StringBuilder()
  let mut i = 0
  let n = rest.length()
  while i < n {
    let cu = rest.code_unit_at(i).to_int()
    let is_id = (cu >= 0x61 && cu <= 0x7A) ||
      (cu >= 0x41 && cu <= 0x5A) ||
      (cu >= 0x30 && cu <= 0x39) ||
      cu == 0x5F
    if is_id {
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
  if q07_is_valid_qualified_ident(sym) {
    sym
  } else {
    ""
  }
}

///|
fn q07_norm_rel_path(path : String) -> String {
  let mut s = q07_trim(path).replace(old="\\", new="/")
  while s.has_prefix("./") {
    s = s[2:s.length()].to_owned()
  }
  s
}

///|
fn q07_parse_dep_annotation(
  raw : String,
) -> Result[CallerDependencyRef, ContractIrError] {
  let trimmed = q07_trim(raw)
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
      parts.push(q07_trim(sb.to_string()))
      sb.reset()
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  parts.push(q07_trim(sb.to_string()))
  let (callee_id, digest_kind, iface_dig, contract_dig) = if parts.length() == 4 {
    (parts[0], parts[1], parts[2], parts[3])
  } else if parts.length() == 3 {
    (parts[0], CALLER_BINDING_KIND_INTERFACE_DIGEST, parts[1], parts[2])
  } else {
    return Err(
      AdapterParseError(
        "Q07[malformed-dep-annotation]: expected 3 or 4 fields in @dep '" +
        trimmed +
        "'",
      ),
    )
  }
  if is_blank_string(callee_id) {
    return Err(
      AdapterParseError("Q07[malformed-dep-annotation]: blank callee row id"),
    )
  }
  if digest_kind == "body_digest" ||
    q07_ascii_lower(digest_kind).contains("body") {
    return Err(
      BodyDigestBindingForbidden(
        "Q07[body-digest-binding-forbidden]: @dep cannot bind body_digest for '" +
        callee_id +
        "'",
      ),
    )
  }
  if digest_kind != CALLER_BINDING_KIND_INTERFACE_DIGEST {
    return Err(
      AdapterParseError(
        "Q07[malformed-dep-annotation]: unsupported digest_kind '" +
        digest_kind +
        "'",
      ),
    )
  }
  if !is_valid_sha256_hex(iface_dig) {
    return Err(
      InvalidDigestFormat(
        "Q07[malformed-dep-annotation]: invalid 64-hex interface_digest '" +
        iface_dig +
        "'",
      ),
    )
  }
  if !is_valid_sha256_hex(contract_dig) {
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
fn q07_split_ws_tokens(s : String) -> Array[String] {
  let norm = q07_normalize_ws(s)
  if norm == "" {
    return []
  }
  let out : Array[String] = []
  for part in norm.split(" ") {
    let t = q07_trim(part.to_owned())
    if t != "" {
      out.push(t)
    }
  }
  out
}

///|
fn q07_parse_jasmin_signature_abi(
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
  let params_raw = q07_trim(signature[lp + 1:rp].to_owned())
  let params : Array[(String, String)] = []
  if params_raw != "" {
    for chunk_view in params_raw.split(",") {
      let chunk = q07_trim(chunk_view.to_owned())
      if chunk == "" {
        return Err("empty parameter clause in Jasmin export signature")
      }
      let toks = q07_split_ws_tokens(chunk)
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
  let after = q07_trim(signature[rp + 1:signature.length()].to_owned())
  let ret_type = if after == "" {
    ""
  } else if after.has_prefix("->") {
    q07_normalize_ws(after[2:after.length()].to_owned())
  } else {
    return Err(
      "unexpected trailing tokens after ')' in Jasmin signature: '" + after + "'",
    )
  }
  Ok((params, ret_type))
}

///|
fn q07_parse_layout_params(
  layout : String,
) -> Result[Array[(String, String)], String] {
  let out : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  for entry_view in layout.split(";") {
    let entry = q07_trim(entry_view.to_owned())
    if entry == "" {
      continue
    }
    let colon = match entry.find(":") {
      Some(idx) => idx
      None => return Err("representation_layout entry missing ':' -> '" + entry + "'")
    }
    let pname = q07_trim(entry[0:colon].to_owned())
    let pspec = q07_trim(entry[colon + 1:entry.length()].to_owned())
    if pname == "" || pspec == "" {
      return Err(
        "representation_layout entry has blank name/spec -> '" + entry + "'",
      )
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
fn q07_verify_jasmin_export_against_hint(
  source_path : String,
  sym : String,
  signature : String,
  h : JasminFfiBoundaryHint,
) -> Result[Unit, ContractIrError] {
  let norm_src = q07_norm_rel_path(source_path)
  let norm_hint = q07_norm_rel_path(h.jasmin_source)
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
  let (parsed_params, ret_type) = match q07_parse_jasmin_signature_abi(signature) {
    Ok(v) => v
    Err(e) =>
      return Err(
        AdapterParseError(
          "Q07[jasmin-signature-abi-mismatch]: export '" + sym + "': " + e,
        ),
      )
  }
  let expected_params = match q07_parse_layout_params(h.representation_layout) {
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
fn q07_strip_mbt_doc_prefix(line : String) -> String? {
  let t = q07_trim(line)
  if t.has_prefix("///") {
    let rest = t[3:t.length()].to_owned()
    Some(q07_trim(rest))
  } else if t.has_prefix("//") {
    let rest = t[2:t.length()].to_owned()
    Some(q07_trim(rest))
  } else {
    None
  }
}

///|
fn q07_find_fn_decl_symbol(line : String) -> (Bool, String) {
  let t = q07_trim(line)
  if t.has_prefix("pub fn ") {
    (false, q07_extract_ident_after(t, "pub fn "))
  } else if t.has_prefix("fn ") {
    (false, q07_extract_ident_after(t, "fn "))
  } else if t.has_prefix("extern \"c\" fn ") {
    (true, q07_extract_ident_after(t, "extern \"c\" fn "))
  } else if t.has_prefix("extern \"C\" fn ") {
    (true, q07_extract_ident_after(t, "extern \"C\" fn "))
  } else if t.has_prefix("pub extern \"c\" fn ") {
    (true, q07_extract_ident_after(t, "pub extern \"c\" fn "))
  } else if t.has_prefix("pub extern \"C\" fn ") {
    (true, q07_extract_ident_after(t, "pub extern \"C\" fn "))
  } else {
    (false, "")
  }
}

///|
/// Extract a SHA-256 digest of a MoonBit function's implementation body `{ ... }`
/// (strictly separated from its `interface_digest`, useful for Q07-08 verification).
pub fn extract_moonbit_function_body_digest(
  source_text : String,
  symbol : String,
) -> String? {
  let lines = q07_split_lines(source_text)
  let n = lines.length()
  let mut i = 0
  while i < n {
    let (_, sym) = q07_find_fn_decl_symbol(lines[i])
    if sym == symbol {
      // Skip past signature and optional `where { ... }` block to reach body `{ ... }`
      let sb = StringBuilder()
      let mut in_where = false
      let mut where_depth = 0
      let mut started_body = false
      let mut body_depth = 0
      while i < n {
        let ln = lines[i]
        for k = 0; k < ln.length(); k = k + 1 {
          let cu = ln.code_unit_at(k).to_int()
          if !started_body {
            if !in_where &&
              k + 5 <= ln.length() &&
              ln[k:k + 5].to_owned() == "where" {
              in_where = true
            }
            if cu == 0x7B {
              if in_where {
                where_depth = where_depth + 1
              } else {
                started_body = true
                body_depth = 1
                sb.write_char('{')
              }
            } else if cu == 0x7D && in_where {
              where_depth = where_depth - 1
              if where_depth <= 0 {
                in_where = false
              }
            }
          } else {
            sb.write_char(Int::unsafe_to_char(cu))
            if cu == 0x7B {
              body_depth = body_depth + 1
            } else if cu == 0x7D {
              body_depth = body_depth - 1
              if body_depth == 0 {
                return Some(sha256_utf8_hex(sb.to_string()))
              }
            }
          }
        }
        if started_body {
          sb.write_char('\n')
        }
        i = i + 1
      }
      return None
    }
    i = i + 1
  }
  None
}

///|
/// Shipped v1.0.0 MoonBit `LanguageAdapter` (`Q07-03`).
/// Parses real MoonBit declarations (`.mbt` `pub fn`, `extern "c" fn`,
/// `@foreign-contract`, `@requires`/`@ensures`, and `where { proof_require/proof_ensure }`).
#derive(Eq, Debug)
pub(all) struct MoonBitLanguageAdapter {
  default_semantic_profile : String
}

///|
pub fn MoonBitLanguageAdapter::new() -> MoonBitLanguageAdapter {
  { default_semantic_profile: "moonbit-1.0-rc2" }
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with adapter_id(_self) {
  "silverfire-moonbit-adapter/1"
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with target_language(_self) {
  "moonbit"
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with supported_extensions(
  _self,
) {
  [".mbt", ".mbti", ".mbtp"]
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with compute_interface_digest(
  _self,
  source_path,
  symbol,
  signature,
) {
  if is_blank_string(source_path) ||
    is_blank_string(symbol) ||
    is_blank_string(signature) {
    return Err(
      MissingIdentityField(
        "MoonBitLanguageAdapter.compute_interface_digest requires non-empty source_path, symbol, signature",
      ),
    )
  }
  Ok(compute_interface_digest_canonical("moonbit", source_path, symbol, signature))
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with parse_contract_rows(
  self,
  source_path,
  source_text,
  tree_oid,
) {
  let src_has_whyml = detect_whyml_contract_format(source_text) ||
    q07_contains_whyml_token(source_path)
  if !@proofs.whyml_format_rejected_kernel(true, src_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "MoonBitLanguageAdapter rejects WhyML source/format in '" +
        source_path +
        "'",
      ),
    )
  }
  if !is_valid_git_tree_sha(tree_oid) {
    return Err(InvalidDigestFormat("tree_oid must be 40-hex or 64-hex git OID"))
  }
  let src_digest = sha256_utf8_hex(source_text)
  let lines = q07_split_lines(source_text)
  let n = lines.length()
  let rows : Array[ContractRowIR] = []
  let seen_row_ids : Map[String, Bool] = Map([])
  let seen_goal_aliases : Map[String, Bool] = Map([])
  let seen_symbols : Map[String, Bool] = Map([])

  let mut doc_lines : Array[String] = []
  let mut i = 0
  while i < n {
    let raw_line = lines[i]
    let trimmed = q07_trim(raw_line)
    if trimmed == "" || trimmed == "///|" {
      if trimmed == "///|" {
        doc_lines = []
      }
      i = i + 1
      continue
    }
    match q07_strip_mbt_doc_prefix(raw_line) {
      Some(d) => {
        doc_lines.push(d)
        i = i + 1
        continue
      }
      None => ()
    }
    if trimmed.has_prefix("#") {
      // Attribute like `#borrow(...)` or `#derive(...)` — keep doc_lines intact
      i = i + 1
      continue
    }
    let (is_extern, sym) = q07_find_fn_decl_symbol(raw_line)
    if sym == "" {
      doc_lines = []
      i = i + 1
      continue
    }

    // Collect full declaration header up to `where {` or `{` or `=` (extern symbol)
    let sig_sb = StringBuilder()
    let mut j = i
    let mut has_where = false
    while j < n {
      let ln = q07_trim(lines[j])
      if ln.contains(" where {") ||
        ln.has_prefix("where {") ||
        ln.has_suffix(" where") ||
        ln == "where" {
        has_where = true
        // Take everything before `where`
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
        sig_sb.write_string(q07_trim(ln[0:wpos].to_owned()))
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
        sig_sb.write_string(q07_trim(ln[0:bpos].to_owned()))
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
    let signature = q07_normalize_ws(sig_sb.to_string())

    // Extract `where { proof_require: ..., proof_ensure: ... }` if present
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
      let wtxt = where_sb.to_string()
      // Extract proof_require and proof_ensure clauses
      let wlines = q07_split_lines(wtxt)
      let mut cur_kind = ""
      let clause_sb = StringBuilder()
      fn flush_clause() -> Unit {
        let c = q07_normalize_ws(clause_sb.to_string())
        let c_clean = if c.has_suffix(",") {
          q07_trim(c[0:c.length() - 1].to_owned())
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
      for wl in wlines {
        let wt = q07_trim(wl)
        if wt == "" || wt == "{" || wt == "}" {
          continue
        }
        if wt.has_prefix("proof_require:") {
          flush_clause()
          cur_kind = "req"
          clause_sb.write_string(q07_trim(wt[14:wt.length()].to_owned()))
        } else if wt.has_prefix("proof_ensure:") {
          flush_clause()
          cur_kind = "ens"
          clause_sb.write_string(q07_trim(wt[13:wt.length()].to_owned()))
        } else if cur_kind != "" {
          clause_sb.write_char(' ')
          clause_sb.write_string(wt)
        }
      }
      flush_clause()
    }

    // Parse doc annotations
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
    let dependencies : Array[CallerDependencyRef] = []
    let seen_dep_callees : Map[String, CallerDependencyRef] = Map([])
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
        let v = if d.length() > 13 { q07_trim(d[13:d.length()].to_owned()) } else { "" }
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
        let v = if d.length() > 12 { q07_trim(d[12:d.length()].to_owned()) } else { "" }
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
        let v = if d.length() > 7 { q07_trim(d[7:d.length()].to_owned()) } else { "" }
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
        let v = if d.length() > 18 { q07_trim(d[18:d.length()].to_owned()) } else { "" }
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
        let v = q07_trim(d[10:d.length()].to_owned())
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
        preconditions.push(q07_trim(d[9:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@ensures ") {
        let v = q07_trim(d[9:d.length()].to_owned())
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
        postconditions.push(q07_trim(d[8:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@invariant ") {
        let v = q07_trim(d[11:d.length()].to_owned())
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
        let v = q07_trim(d[9:d.length()].to_owned())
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
        let v = if d.length() > 18 { q07_trim(d[18:d.length()].to_owned()) } else { "" }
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
        let v = if d.length() > 18 { q07_trim(d[18:d.length()].to_owned()) } else { "" }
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
        let v = if d.length() > 23 { q07_trim(d[23:d.length()].to_owned()) } else { "" }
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
        let v = if d.length() > 18 { q07_trim(d[18:d.length()].to_owned()) } else { "" }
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
        named_assumptions.push(q07_trim(d[12:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@uses-any ") {
        uses_any.push(q07_trim(d[10:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@uses ") {
        uses.push(q07_trim(d[6:d.length()].to_owned()))
        has_contract_metadata = true
      } else if d.has_prefix("@dep ") || d == "@dep" {
        let raw_dep = if d.length() > 5 { d[5:d.length()].to_owned() } else { "" }
        match q07_parse_dep_annotation(raw_dep) {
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
      let iface_digest = compute_interface_digest_canonical(
        "moonbit",
        source_path,
        sym,
        signature,
        memory_footprint~,
        alias_discipline~,
        representation_layout~,
        foreign_contract_ref~,
      )
      let row = make_contract_row_ir(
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
      match validate_contract_row_ir(row) {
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
pub impl LanguageAdapter for MoonBitLanguageAdapter with emit_contract_row_ir(
  _self,
  row,
) {
  match validate_contract_row_ir(row) {
    Ok(_) => Ok(row.to_canonical_json())
    Err(e) => Err(e)
  }
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with project_prover_goal(
  _self,
  row,
  backend,
) {
  project_contract_row_to_prover_goal(row, backend)
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with check_definition_translation(
  _self,
  row,
  projected,
) {
  verify_definition_translation(row, projected)
}

///|
pub impl LanguageAdapter for MoonBitLanguageAdapter with self_check(self) {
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
    LanguageAdapter::parse_contract_rows(self, "selfcheck/moonbit.mbt", sample, tree) {
    Ok(rs) => rs
    Err(e) => return Err(e)
  }
  if rows.length() != 1 {
    return Err(AdapterParseError("MoonBit self_check expected 1 row"))
  }
  let encoded = match LanguageAdapter::emit_contract_row_ir(self, rows[0]) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let decoded = match parse_contract_row_ir_json(encoded) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let goal = match
    LanguageAdapter::project_prover_goal(self, decoded, ProverMoonProve) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let tr = LanguageAdapter::check_definition_translation(self, decoded, goal)
  if tr.verdict != VerdictPassed {
    return Err(
      TranslationCheckFailed("MoonBit self_check translation check failed"),
    )
  }
  Ok({
    adapter_id: LanguageAdapter::adapter_id(self),
    target_language: LanguageAdapter::target_language(self),
    verdict: VerdictPassed,
    rows_checked: rows.length(),
    detail: "moonbit adapter parse/emit/project/translate round-trip passed",
  })
}

// ---------------------------------------------------------------------------
// Shipped v1.0.0 JasminLanguageAdapter (Q07-03)
// ---------------------------------------------------------------------------

///|
/// Parsed foreign-contract boundary entry from `libs/crypto_jasmin/ffi_contracts.json`.
#derive(Eq, Debug)
pub(all) struct JasminFfiBoundaryHint {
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
/// Parse boundary metadata entries from a `silverfire-ffi-contracts/1` JSON file
/// (such as real `libs/crypto_jasmin/ffi_contracts.json`).
pub fn parse_jasmin_ffi_contract_hints_json(
  json_text : String,
) -> Result[Array[JasminFfiBoundaryHint], ContractIrError] {
  if is_blank_string(json_text) {
    return Ok([])
  }
  let root = match parse_json_strict(json_text) {
    Ok(v) => v
    Err(e) => return Err(InvalidJsonPayload(e))
  }
  let obj = match root {
    JObj(m) => m
    _ =>
      return Err(
        InvalidJsonPayload("ffi_contracts.json root must be a JSON object"),
      )
  }
  match obj.get("schema") {
    Some(JStr(s)) =>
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
    Some(JArr(arr)) => arr
    _ =>
      return Err(
        InvalidJsonPayload("ffi_contracts.json missing 'boundaries' array"),
      )
  }
  let out : Array[JasminFfiBoundaryHint] = []
  let seen_syms : Map[String, Bool] = Map([])
  let seen_contracts : Map[String, Bool] = Map([])
  for item in boundaries {
    let bm = match item {
      JObj(m) => m
      _ =>
        return Err(
          InvalidJsonPayload(
            "Q07[inconsistent-ffi-manifest]: every entry in 'boundaries' must be a JSON object",
          ),
        )
    }
    let contract_name = match bm.get("contract_name") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let symbol_name = match bm.get("symbol_name") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let jasmin_source = match bm.get("jasmin_source") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let target_arch = match bm.get("target_arch") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let status = match bm.get("status") {
      Some(JStr(s)) => q07_trim(s)
      _ => "provisional-given"
    }
    match bm.get("contract_digest") {
      Some(JStr(d)) =>
        if !is_valid_sha256_hex(d) {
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
      Some(JObj(m)) => m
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
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let representation_layout = match cm.get("representation_layout") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let alias_discipline = match cm.get("alias_discipline") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let memory_footprint = match cm.get("memory_footprint") {
      Some(JStr(s)) => q07_trim(s)
      _ => ""
    }
    let result_contract = match cm.get("result_contract") {
      Some(JStr(s)) => q07_trim(s)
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
    match q07_parse_layout_params(representation_layout) {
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
/// Extract a SHA-256 digest of a Jasmin `export fn` implementation body `{ ... }`
/// (strictly separated from its `interface_digest`, useful for Q07-08 verification).
pub fn extract_jasmin_export_body_digest(
  source_text : String,
  symbol : String,
) -> String? {
  let lines = q07_split_lines(source_text)
  let n = lines.length()
  let mut i = 0
  while i < n {
    let t = q07_trim(lines[i])
    if t.has_prefix("export fn ") {
      let sym = q07_extract_ident_after(t, "export fn ")
      if sym == symbol {
        let sb = StringBuilder()
        let mut started = false
        let mut depth = 0
        while i < n {
          let ln = lines[i]
          for k = 0; k < ln.length(); k = k + 1 {
            let cu = ln.code_unit_at(k).to_int()
            if !started {
              if cu == 0x7B {
                started = true
                depth = 1
                sb.write_char('{')
              }
            } else {
              sb.write_char(Int::unsafe_to_char(cu))
              if cu == 0x7B {
                depth = depth + 1
              } else if cu == 0x7D {
                depth = depth - 1
                if depth == 0 {
                  return Some(sha256_utf8_hex(sb.to_string()))
                }
              }
            }
          }
          if started {
            sb.write_char('\n')
          }
          i = i + 1
        }
        return None
      }
    }
    i = i + 1
  }
  None
}

///|
/// Shipped v1.0.0 Jasmin `LanguageAdapter` (`Q07-03`).
/// Parses real Jasmin `.jazz` `export fn` signatures (single-line and multi-line)
/// and binds them with `libs/crypto_jasmin/ffi_contracts.json` foreign contracts.
#derive(Eq, Debug)
pub(all) struct JasminLanguageAdapter {
  ffi_hints : Array[JasminFfiBoundaryHint]
  default_arch : String
}

///|
pub fn JasminLanguageAdapter::new() -> JasminLanguageAdapter {
  { ffi_hints: [], default_arch: "x86-64" }
}

///|
pub fn JasminLanguageAdapter::from_ffi_contracts_json(
  ffi_contracts_json : String,
) -> Result[JasminLanguageAdapter, ContractIrError] {
  let hints = match parse_jasmin_ffi_contract_hints_json(ffi_contracts_json) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  Ok({ ffi_hints: hints, default_arch: "x86-64" })
}

///|
fn JasminLanguageAdapter::find_hint(
  self : JasminLanguageAdapter,
  symbol : String,
) -> JasminFfiBoundaryHint? {
  for h in self.ffi_hints {
    if h.symbol_name == symbol {
      return Some(h)
    }
  }
  None
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with adapter_id(_self) {
  "silverfire-jasmin-adapter/1"
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with target_language(_self) {
  "jasmin"
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with supported_extensions(
  _self,
) {
  [".jazz", ".jinc"]
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with compute_interface_digest(
  _self,
  source_path,
  symbol,
  signature,
) {
  if is_blank_string(source_path) ||
    is_blank_string(symbol) ||
    is_blank_string(signature) {
    return Err(
      MissingIdentityField(
        "JasminLanguageAdapter.compute_interface_digest requires non-empty source_path, symbol, signature",
      ),
    )
  }
  Ok(compute_interface_digest_canonical("jasmin", source_path, symbol, signature))
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with parse_contract_rows(
  self,
  source_path,
  source_text,
  tree_oid,
) {
  let src_has_whyml = detect_whyml_contract_format(source_text) ||
    q07_contains_whyml_token(source_path)
  if !@proofs.whyml_format_rejected_kernel(true, src_has_whyml) {
    return Err(
      WhymlContractRowForbidden(
        "JasminLanguageAdapter rejects WhyML source/format in '" +
        source_path +
        "'",
      ),
    )
  }
  if !is_valid_git_tree_sha(tree_oid) {
    return Err(InvalidDigestFormat("tree_oid must be 40-hex or 64-hex git OID"))
  }
  let src_digest = sha256_utf8_hex(source_text)
  let lines = q07_split_lines(source_text)
  let n = lines.length()
  let rows : Array[ContractRowIR] = []
  let seen_row_ids : Map[String, Bool] = Map([])
  let seen_goal_aliases : Map[String, Bool] = Map([])
  let seen_symbols : Map[String, Bool] = Map([])
  let mut comment_lines : Array[String] = []
  let mut i = 0
  while i < n {
    let raw_line = lines[i]
    let trimmed = q07_trim(raw_line)
    if trimmed == "" {
      comment_lines = []
      i = i + 1
      continue
    }
    if trimmed.has_prefix("//") {
      comment_lines.push(q07_trim(trimmed[2:trimmed.length()].to_owned()))
      i = i + 1
      continue
    }
    if !trimmed.has_prefix("export fn ") {
      comment_lines = []
      i = i + 1
      continue
    }
    let sym = q07_extract_ident_after(trimmed, "export fn ")
    if sym == "" {
      comment_lines = []
      i = i + 1
      continue
    }
    // Collect multiline export signature up to `{`
    let sig_sb = StringBuilder()
    let mut j = i
    while j < n {
      let ln = q07_trim(lines[j])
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
        sig_sb.write_string(q07_trim(ln[0:bpos].to_owned()))
        break
      } else {
        if sig_sb.to_string().length() > 0 {
          sig_sb.write_char(' ')
        }
        sig_sb.write_string(ln)
      }
      j = j + 1
    }
    let signature = q07_normalize_ws(sig_sb.to_string())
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
    let dependencies : Array[CallerDependencyRef] = []
    let seen_dep_callees : Map[String, CallerDependencyRef] = Map([])
    let uses : Array[String] = []
    let uses_any : Array[String] = []

    match hint {
      Some(h) => {
        match q07_verify_jasmin_export_against_hint(source_path, sym, signature, h) {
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
        preconditions.push("abi(" + h.abi_calling_convention + ") && arch(" + h.target_arch + ")")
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
        let v = if c.length() > 13 { q07_trim(c[13:c.length()].to_owned()) } else { "" }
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
        let v = if c.length() > 12 { q07_trim(c[12:c.length()].to_owned()) } else { "" }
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
        let v = if c.length() > 7 { q07_trim(c[7:c.length()].to_owned()) } else { "" }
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
              "Q07[ambiguous-annotation]: duplicate @semantic-profile on Jasmin export '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 18 { q07_trim(c[18:c.length()].to_owned()) } else { "" }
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
              "Q07[ambiguous-annotation]: duplicate @abi/@semantic-profile on Jasmin export '" +
              sym +
              "'",
            ),
          )
        }
        let v = if c.length() > 5 { q07_trim(c[5:c.length()].to_owned()) } else { "" }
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
        preconditions.push(q07_trim(c[10:c.length()].to_owned()))
      } else if c.has_prefix("@ensures ") {
        postconditions.push(q07_trim(c[9:c.length()].to_owned()))
      } else if c.has_prefix("@invariant ") {
        invariants.push(q07_trim(c[11:c.length()].to_owned()))
      } else if c.has_prefix("@effects ") {
        effects.push(q07_trim(c[9:c.length()].to_owned()))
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
          q07_trim(c[pfx_len:c.length()].to_owned())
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
        let v = if c.length() > 18 { q07_trim(c[18:c.length()].to_owned()) } else { "" }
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
          q07_trim(c[pfx_len:c.length()].to_owned())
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
        let v = if c.length() > 18 { q07_trim(c[18:c.length()].to_owned()) } else { "" }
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
        named_assumptions.push(q07_trim(c[12:c.length()].to_owned()))
      } else if c.has_prefix("@uses-any ") {
        uses_any.push(q07_trim(c[10:c.length()].to_owned()))
      } else if c.has_prefix("@uses ") {
        uses.push(q07_trim(c[6:c.length()].to_owned()))
      } else if c.has_prefix("@dep ") || c == "@dep" {
        let raw_dep = if c.length() > 5 { c[5:c.length()].to_owned() } else { "" }
        match q07_parse_dep_annotation(raw_dep) {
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
    let iface_digest = compute_interface_digest_canonical(
      "jasmin",
      source_path,
      sym,
      signature,
      memory_footprint~,
      alias_discipline~,
      representation_layout~,
      foreign_contract_ref~,
    )
    let row = make_contract_row_ir(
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
    match validate_contract_row_ir(row) {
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
pub impl LanguageAdapter for JasminLanguageAdapter with emit_contract_row_ir(
  _self,
  row,
) {
  match validate_contract_row_ir(row) {
    Ok(_) => Ok(row.to_canonical_json())
    Err(e) => Err(e)
  }
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with project_prover_goal(
  _self,
  row,
  backend,
) {
  project_contract_row_to_prover_goal(row, backend)
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with check_definition_translation(
  _self,
  row,
  projected,
) {
  verify_definition_translation(row, projected)
}

///|
pub impl LanguageAdapter for JasminLanguageAdapter with self_check(self) {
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
    LanguageAdapter::parse_contract_rows(self, "selfcheck/sample.jazz", sample, tree) {
    Ok(rs) => rs
    Err(e) => return Err(e)
  }
  if rows.length() != 1 {
    return Err(AdapterParseError("Jasmin self_check expected 1 row"))
  }
  let encoded = match LanguageAdapter::emit_contract_row_ir(self, rows[0]) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let decoded = match parse_contract_row_ir_json(encoded) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let goal = match
    LanguageAdapter::project_prover_goal(self, decoded, ProverEasyCrypt) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let tr = LanguageAdapter::check_definition_translation(self, decoded, goal)
  if tr.verdict != VerdictPassed {
    return Err(
      TranslationCheckFailed("Jasmin self_check translation check failed"),
    )
  }
  Ok({
    adapter_id: LanguageAdapter::adapter_id(self),
    target_language: LanguageAdapter::target_language(self),
    verdict: VerdictPassed,
    rows_checked: rows.length(),
    detail: "jasmin adapter parse/emit/project/translate round-trip passed",
  })
}

///|
/// Fail-closed builder for the default v1.0.0 release `LanguageAdapterRegistry`
/// shipping BOTH `MoonBitLanguageAdapter` AND `JasminLanguageAdapter` (`Q07-03`).
/// Rejects malformed non-empty `ffi_contracts_json` instead of falling back silently.
pub fn try_default_release_language_adapter_registry(
  ffi_contracts_json? : String = "",
) -> Result[LanguageAdapterRegistry, ContractIrError] {
  let reg = LanguageAdapterRegistry::new()
  match reg.register(MoonBitLanguageAdapter::new()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let jasmin = if is_blank_string(ffi_contracts_json) {
    JasminLanguageAdapter::new()
  } else {
    match JasminLanguageAdapter::from_ffi_contracts_json(ffi_contracts_json) {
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
/// Build the default v1.0.0 release `LanguageAdapterRegistry` shipping BOTH
/// `MoonBitLanguageAdapter` AND `JasminLanguageAdapter` (`Q07-03`).
pub fn default_release_language_adapter_registry(
  ffi_contracts_json? : String = "",
) -> LanguageAdapterRegistry {
  match try_default_release_language_adapter_registry(ffi_contracts_json~) {
    Ok(reg) => reg
    Err(_) => {
      let reg = LanguageAdapterRegistry::new()
      let _ = reg.register(MoonBitLanguageAdapter::new())
      let _ = reg.register(JasminLanguageAdapter::new())
      reg
    }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ReleaseAdapterCheckResult {
  verdict : EvidenceVerdict
  has_moonbit : Bool
  moonbit_self_check_ok : Bool
  has_jasmin : Bool
  jasmin_self_check_ok : Bool
  reasons : Array[String]
}

///|
/// Verify that a v1.0.0 release registry ships BOTH the MoonBit adapter AND the
/// Jasmin adapter and that BOTH pass their self-checks (`Q07-03`).
/// Governed directly by `@proofs.release_adapters_admissible`.
pub fn verify_release_adapters(
  registry : LanguageAdapterRegistry,
) -> ReleaseAdapterCheckResult {
  let reasons : Array[String] = []
  let has_moonbit = registry.has_adapter("moonbit")
  let moonbit_ok = if has_moonbit {
    match registry.run_self_check("moonbit") {
      Ok(rep) =>
        if rep.verdict == VerdictPassed {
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
        if rep.verdict == VerdictPassed {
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

  let ok = @proofs.release_adapters_admissible(
    has_moonbit, moonbit_ok, has_jasmin, jasmin_ok,
  )
  let verdict = if ok { VerdictPassed } else { VerdictFailed }
  {
    verdict,
    has_moonbit,
    moonbit_self_check_ok: moonbit_ok,
    has_jasmin,
    jasmin_self_check_ok: jasmin_ok,
    reasons,
  }
}
