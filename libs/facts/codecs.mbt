///|
/// Pure MoonBit canonical JSON codecs, Draft 2020-12 strict schema validators,
/// and typed JSON converters for all 4 authoritative v1 platform contracts:
/// - `moonbit-source-facts/1`
/// - `moonbit-graph-manifest/1`
/// - `moonbit-evidence/1`
/// - `moonbit-context-pack/1`

///|
pub fn all_evidence_methods() -> Array[String] {
  [
    "moon-check", "moon-test", "moon-prove", "moon-info", "quickcheck", "quint-verify",
    "policy-gate", "mutation-test", "held-out-test", "replay-check",
  ]
}

///|
fn is_hex_lower(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f')
}

///|
fn is_hex_str_len(s : String, min_len : Int, max_len : Int) -> Bool {
  let n = s.length()
  if n < min_len || n > max_len {
    return false
  }
  for ch in s {
    if !is_hex_lower(ch) {
      return false
    }
  }
  true
}

///|
fn is_alpha_num(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9')
}

///|
fn all_chars_in(s : String, extra : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for ch in s {
    if !is_alpha_num(ch) && !extra.contains_char(ch) {
      return false
    }
  }
  true
}

///|
fn has_prefix_and_hex64(s : String, prefix : String) -> Bool {
  if !s.has_prefix(prefix) {
    return false
  }
  is_hex_str_len(s[prefix.length():].to_owned(), 64, 64)
}

///|
pub fn is_sha256_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "sha256:")
}

///|
pub fn is_revision_id(s : String) -> Bool {
  if !s.has_prefix("rev:") {
    return false
  }
  is_hex_str_len(s[4:].to_owned(), 7, 64)
}

///|
pub fn is_toolchain_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "tc:sha256:")
}

///|
pub fn is_interface_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "if:sha256:")
}

///|
pub fn is_body_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "body:sha256:")
}

///|
pub fn is_closure_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "cl:sha256:")
}

///|
pub fn is_evidence_id(s : String) -> Bool {
  has_prefix_and_hex64(s, "ev:sha256:")
}

///|
pub fn is_context_pack_id(s : String) -> Bool {
  has_prefix_and_hex64(s, "ctx:sha256:")
}

///|
pub fn is_manifest_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "man:sha256:")
}

///|
pub fn is_candidate_id(s : String) -> Bool {
  s.has_prefix("cand:") && all_chars_in(s[5:].to_owned(), "_.:-")
}

///|
pub fn is_repo_id(s : String) -> Bool {
  s.has_prefix("repo:") && all_chars_in(s[5:].to_owned(), "_.:/-")
}

///|
pub fn is_service_id(s : String) -> Bool {
  s.has_prefix("svc:") && all_chars_in(s[4:].to_owned(), "_.:/-")
}

///|
pub fn is_spec_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "spec:sha256:") || has_prefix_and_hex64(s, "sha256:")
}

///|
pub fn is_obligation_id(s : String) -> Bool {
  all_chars_in(s, "_.:/@-")
}

///|
pub fn is_ffi_id(s : String) -> Bool {
  s.has_prefix("ffi:") && all_chars_in(s[4:].to_owned(), "_.:/@-")
}

///|
pub fn is_artifact_digest(s : String) -> Bool {
  has_prefix_and_hex64(s, "art:sha256:") || has_prefix_and_hex64(s, "sha256:")
}

///|
pub fn is_doc_hash(s : String) -> Bool {
  has_prefix_and_hex64(s, "doc:sha256:") || has_prefix_and_hex64(s, "sha256:")
}

///|
pub fn is_sig_hex(s : String) -> Bool {
  is_hex_str_len(s, 64, 128)
}

///|
pub fn is_exp_handle(s : String) -> Bool {
  s.has_prefix("exp:") && all_chars_in(s[4:].to_owned(), "_.:-")
}

///|
/// Matches `^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@$-]+$`.
pub fn is_logical_def_id(s : String) -> Bool {
  if !s.has_prefix("def:") {
    return false
  }
  let rest = s[4:].to_owned()
  let parts : Array[String] = []
  for seg in rest.split("/") {
    parts.push(seg.to_owned())
  }
  if parts.length() < 3 {
    return false
  }
  for i = 0; i < parts.length() - 1; i = i + 1 {
    if !all_chars_in(parts[i], "_.-") {
      return false
    }
  }
  all_chars_in(parts[parts.length() - 1], "_.:@$-")
}

///|
fn hex_digit(n : Int) -> Char {
  if n < 10 {
    ('0'.to_int() + n).unsafe_to_char()
  } else {
    ('a'.to_int() + (n - 10)).unsafe_to_char()
  }
}

///|
fn write_unicode_escape(sb : StringBuilder, code : Int) -> Unit {
  sb.write_string("\\u")
  sb.write_char(hex_digit((code >> 12) & 0xF))
  sb.write_char(hex_digit((code >> 8) & 0xF))
  sb.write_char(hex_digit((code >> 4) & 0xF))
  sb.write_char(hex_digit(code & 0xF))
}

///|
/// Strict RFC 8259 + ASCII-safe canonical JSON string escaping (matches Python `ensure_ascii=True`).
pub fn canonical_json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\b' => sb.write_string("\\b")
      '\u{0c}' => sb.write_string("\\f")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ =>
        if cp < 0x20 {
          write_unicode_escape(sb, cp)
        } else if cp <= 0x7E {
          sb.write_char(ch)
        } else if cp <= 0xFFFF {
          write_unicode_escape(sb, cp)
        } else {
          let adj = cp - 0x10000
          let hi = 0xD800 + (adj >> 10)
          let lo = 0xDC00 + (adj & 0x3FF)
          write_unicode_escape(sb, hi)
          write_unicode_escape(sb, lo)
        }
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn format_json_number(n : Double, repr : String?) -> String {
  match repr {
    Some(r) => if r.length() > 0 { return r }
    None => ()
  }
  let as_i64 = n.to_int64()
  if as_i64.to_double() == n && n >= -9007199254740992.0 && n <= 9007199254740992.0 {
    as_i64.to_string()
  } else {
    n.to_string()
  }
}

///|
/// True lexicographic (Unicode codepoint) string comparison matching Python/UTF-8 sort order.
pub fn lex_compare(a : String, b : String) -> Int {
  let ac = a.to_array()
  let bc = b.to_array()
  let min_len = if ac.length() < bc.length() { ac.length() } else { bc.length() }
  for i = 0; i < min_len; i = i + 1 {
    let ca = ac[i].to_int()
    let cb = bc[i].to_int()
    if ca < cb {
      return -1
    } else if ca > cb {
      return 1
    }
  }
  if ac.length() < bc.length() {
    -1
  } else if ac.length() > bc.length() {
    1
  } else {
    0
  }
}

///|
fn write_canonical_json_value(sb : StringBuilder, v : Json) -> Unit {
  match v {
    Null => sb.write_string("null")
    True => sb.write_string("true")
    False => sb.write_string("false")
    Number(n, repr~) => sb.write_string(format_json_number(n, repr))
    String(s) => sb.write_string(canonical_json_escape(s))
    Array(items) => {
      sb.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_canonical_json_value(sb, items[i])
      }
      sb.write_char(']')
    }
    Object(map) => {
      let keys : Array[String] = []
      for k, _ in map {
        keys.push(k)
      }
      keys.sort_by(lex_compare)
      sb.write_char('{')
      for i = 0; i < keys.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let k = keys[i]
        sb.write_string(canonical_json_escape(k))
        sb.write_char(':')
        match map.get(k) {
          Some(val) => write_canonical_json_value(sb, val)
          None => sb.write_string("null")
        }
      }
      sb.write_char('}')
    }
  }
}

///|
/// Deterministic canonical JSON serialization (sorted keys, compact `,`/`:`, ASCII-escaped).
/// Byte-identical to Python `json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)`.
pub fn canonical_json_string(v : Json) -> String {
  let sb = StringBuilder()
  write_canonical_json_value(sb, v)
  sb.to_string()
}

///|
fn json_int_opt(v : Json) -> Int64? {
  match v {
    Number(n, repr~) => {
      match repr {
        Some(r) =>
          if r.contains(".") || r.contains("e") || r.contains("E") {
            return None
          }
        None => ()
      }
      let i = n.to_int64()
      if i.to_double() == n {
        Some(i)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn json_str_opt(v : Json) -> String? {
  match v {
    String(s) => Some(s)
    _ => None
  }
}

///|
fn json_bool_opt(v : Json) -> Bool? {
  match v {
    True => Some(true)
    False => Some(false)
    _ => None
  }
}

///|
fn str_in_array(needle : String, arr : Array[String]) -> Bool {
  for x in arr {
    if x == needle {
      return true
    }
  }
  false
}

///|
fn check_json_keys(
  v : Json,
  required : Array[String],
  allowed : Array[String],
  path : String,
  errors : Array[String],
) -> Map[String, Json]? {
  match v {
    Object(map) => {
      let mut ok = true
      for req in required {
        if !map.contains(req) {
          errors.push("\{path}: missing required field '\{req}'")
          ok = false
        }
      }
      for k, _ in map {
        if !str_in_array(k, allowed) {
          errors.push("\{path}: unexpected additional field '\{k}'")
          ok = false
        }
      }
      if ok {
        Some(map)
      } else {
        None
      }
    }
    _ => {
      errors.push("\{path}: expected JSON object")
      None
    }
  }
}

///|
fn check_str_pred(
  map : Map[String, Json],
  key : String,
  pred : (String) -> Bool,
  desc : String,
  path : String,
  errors : Array[String],
) -> Unit {
  match map.get(key) {
    Some(String(s)) =>
      if !pred(s) {
        errors.push("\{path}.\{key}: invalid \{desc} '\{s}'")
      }
    _ => errors.push("\{path}.\{key}: expected string (\{desc})")
  }
}

///|
fn check_opt_str_pred(
  map : Map[String, Json],
  key : String,
  pred : (String) -> Bool,
  desc : String,
  path : String,
  errors : Array[String],
) -> Unit {
  match map.get(key) {
    None => ()
    Some(String(s)) =>
      if !pred(s) {
        errors.push("\{path}.\{key}: invalid \{desc} '\{s}'")
      }
    Some(_) => errors.push("\{path}.\{key}: expected string (\{desc})")
  }
}

///|
fn check_span_json(v : Json, path : String, errors : Array[String]) -> Unit {
  let req = ["file_path", "start_line", "start_col", "end_line", "end_col"]
  match check_json_keys(v, req, req, path, errors) {
    None => ()
    Some(m) => {
      match m.get("file_path") {
        Some(String(fp)) =>
          if fp.length() == 0 || fp.length() > 1024 {
            errors.push("\{path}.file_path: expected non-empty string <= 1024")
          }
        _ => errors.push("\{path}.file_path: expected string")
      }
      for k in ["start_line", "start_col", "end_line", "end_col"] {
        match m.get(k) {
          Some(n) =>
            match json_int_opt(n) {
              Some(iv) =>
                if iv < 0L {
                  errors.push("\{path}.\{k}: expected non-negative integer")
                }
              None => errors.push("\{path}.\{k}: expected integer")
            }
          None => ()
        }
      }
    }
  }
}

///|
fn check_prov_meta_json(v : Json, path : String, errors : Array[String]) -> Unit {
  let allowed = [
    "extractor", "source_document_hash", "model_id", "prompt_version", "recorded_by",
  ]
  match check_json_keys(v, [], allowed, path, errors) {
    None => ()
    Some(m) => {
      check_opt_str_pred(m, "source_document_hash", is_doc_hash, "DocumentHash", path, errors)
      for k in ["extractor", "model_id", "prompt_version", "recorded_by"] {
        match m.get(k) {
          None => ()
          Some(String(s)) =>
            if s.length() == 0 {
              errors.push("\{path}.\{k}: expected non-empty string")
            }
          Some(_) => errors.push("\{path}.\{k}: expected string")
        }
      }
    }
  }
}

///|
fn check_no_forbidden_merged_json(
  v : Json,
  ctx : String,
) -> Unit raise FactError {
  match v {
    Object(map) =>
      for k, val in map {
        if is_forbidden_merged_key(k) {
          raise MergedProvenanceForbidden(
            "\{ctx}: forbidden merged provenance/confidence key '\{k}'",
          )
        }
        check_no_forbidden_merged_json(val, "\{ctx}.\{k}")
      }
    Array(items) =>
      for i = 0; i < items.length(); i = i + 1 {
        check_no_forbidden_merged_json(items[i], "\{ctx}[\{i}]")
      }
    _ => ()
  }
}

///|
fn entity_prop_spec(etype : String) -> (Array[String], Array[String])? {
  match etype {
    "Repository" =>
      Some((["repository_id", "name"], ["repository_id", "name", "default_branch", "root_uri"]))
    "Snapshot" =>
      Some((
        ["revision", "repository_id", "toolchain_digest"],
        [
          "revision", "repository_id", "toolchain_digest", "parent_revision", "manifest_digest",
          "is_candidate",
        ],
      ))
    "LogicalDefinition" =>
      Some((
        ["logical_id", "package", "kind", "name", "visibility"],
        ["logical_id", "package", "kind", "name", "visibility", "span"],
      ))
    "DefinitionVersion" =>
      Some((
        [
          "logical_id", "interface_digest", "body_digest", "closure_digest", "package",
          "signature",
        ],
        [
          "logical_id", "interface_digest", "body_digest", "closure_digest", "package",
          "signature", "doc_comment", "span", "target", "feature_flags",
        ],
      ))
    "Service" =>
      Some((
        ["service_id", "name", "deterministic"],
        ["service_id", "name", "trait_logical_id", "description", "deterministic"],
      ))
    "Specification" =>
      Some((
        ["specification_digest", "kind", "protected"],
        ["specification_digest", "spec_id", "kind", "file_path", "protected"],
      ))
    "ProofObligation" =>
      Some((
        ["obligation_id", "kind", "specification_digest", "protected"],
        [
          "obligation_id", "kind", "specification_digest", "target_logical_id",
          "required_statuses", "protected",
        ],
      ))
    "Evidence" =>
      Some((
        [
          "evidence_id", "candidate_id", "closure_digest", "obligation_id", "specification_digest",
          "method", "toolchain_digest", "result", "receipt_digest",
        ],
        [
          "evidence_id", "candidate_id", "closure_digest", "obligation_id", "specification_digest",
          "method", "toolchain_digest", "result", "receipt_digest", "superseded",
        ],
      ))
    "EditCandidate" =>
      Some((
        ["candidate_id", "base_revision", "toolchain_digest", "status"],
        [
          "candidate_id", "base_revision", "toolchain_digest", "status", "read_set_digest",
          "overlay_manifest_digest",
        ],
      ))
    "ContextPack" =>
      Some((
        ["pack_id", "revision", "toolchain_digest", "task_kind"],
        [
          "pack_id", "revision", "toolchain_digest", "task_kind", "task_target", "token_budget",
          "max_depth", "max_entities",
        ],
      ))
    "ForeignSymbol" =>
      Some((
        ["foreign_symbol_id", "abi", "extern_name"],
        ["foreign_symbol_id", "abi", "extern_name", "library", "safety_contract_digest"],
      ))
    "BuildArtifact" =>
      Some((
        ["artifact_digest", "kind", "package", "target", "toolchain_digest"],
        [
          "artifact_digest", "kind", "package", "target", "toolchain_digest", "relative_path",
        ],
      ))
    "Document" =>
      Some((
        ["content_hash", "path", "media_type", "untrusted"],
        [
          "content_hash", "path", "media_type", "title", "untrusted", "prompt_injection_flagged",
        ],
      ))
    _ => None
  }
}

///|
fn validate_entity_props_json(
  etype : String,
  props : Json,
  path : String,
  errors : Array[String],
) -> Unit {
  match entity_prop_spec(etype) {
    None => errors.push("\{path}: unknown entity type '\{etype}'")
    Some((req, allowed)) =>
      match check_json_keys(props, req, allowed, path, errors) {
        None => ()
        Some(m) => {
          match m.get("span") {
            Some(sp) => check_span_json(sp, "\{path}.span", errors)
            None => ()
          }
          match etype {
            "Repository" =>
              check_str_pred(m, "repository_id", is_repo_id, "RepositoryId", path, errors)
            "Snapshot" => {
              check_str_pred(m, "revision", is_revision_id, "RevisionId", path, errors)
              check_str_pred(m, "repository_id", is_repo_id, "RepositoryId", path, errors)
              check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", path, errors)
              check_opt_str_pred(m, "parent_revision", is_revision_id, "RevisionId", path, errors)
              check_opt_str_pred(m, "manifest_digest", is_manifest_digest, "ManifestDigest", path, errors)
            }
            "LogicalDefinition" => {
              check_str_pred(m, "logical_id", is_logical_def_id, "LogicalDefId", path, errors)
              let valid_kinds = [
                "fn", "method", "struct", "enum", "type", "trait", "trait_impl", "const",
                "let", "error", "typealias", "test", "package",
              ]
              match m.get("kind") {
                Some(String(k)) =>
                  if !str_in_array(k, valid_kinds) {
                    errors.push("\{path}.kind: invalid kind '\{k}'")
                  }
                _ => errors.push("\{path}.kind: expected string")
              }
              let valid_vis = ["pub", "pub_readonly", "pub_all", "pub_open", "priv"]
              match m.get("visibility") {
                Some(String(v)) =>
                  if !str_in_array(v, valid_vis) {
                    errors.push("\{path}.visibility: invalid visibility '\{v}'")
                  }
                _ => errors.push("\{path}.visibility: expected string")
              }
            }
            "DefinitionVersion" => {
              check_str_pred(m, "logical_id", is_logical_def_id, "LogicalDefId", path, errors)
              check_str_pred(m, "interface_digest", is_interface_digest, "InterfaceDigest", path, errors)
              check_str_pred(m, "body_digest", is_body_digest, "BodyDigest", path, errors)
              check_str_pred(m, "closure_digest", is_closure_digest, "ClosureDigest", path, errors)
              match m.get("signature") {
                Some(String(s)) =>
                  if s.length() == 0 {
                    errors.push("\{path}.signature: expected non-empty string")
                  }
                _ => errors.push("\{path}.signature: expected string")
              }
              match m.get("feature_flags") {
                None => ()
                Some(Array(items)) =>
                  for x in items {
                    match x {
                      String(s) =>
                        if s.length() == 0 {
                          errors.push("\{path}.feature_flags: empty string not allowed")
                        }
                      _ => errors.push("\{path}.feature_flags: expected array of strings")
                    }
                  }
                Some(_) => errors.push("\{path}.feature_flags: expected array")
              }
            }
            "Service" => {
              check_str_pred(m, "service_id", is_service_id, "ServiceId", path, errors)
              if json_bool_opt(m.get("deterministic").unwrap_or(Json::null())) is None {
                errors.push("\{path}.deterministic: expected boolean")
              }
              check_opt_str_pred(m, "trait_logical_id", is_logical_def_id, "LogicalDefId", path, errors)
            }
            "Specification" => {
              check_str_pred(m, "specification_digest", is_spec_digest, "SpecificationDigest", path, errors)
              let valid_spec = [
                "mbtp_predicate", "proof_contract", "quint_spec", "test_suite", "held_out_test",
                "policy_rule",
              ]
              match m.get("kind") {
                Some(String(k)) =>
                  if !str_in_array(k, valid_spec) {
                    errors.push("\{path}.kind: invalid spec kind '\{k}'")
                  }
                _ => errors.push("\{path}.kind: expected string")
              }
              if json_bool_opt(m.get("protected").unwrap_or(Json::null())) is None {
                errors.push("\{path}.protected: expected boolean")
              }
            }
            "ProofObligation" => {
              check_str_pred(m, "obligation_id", is_obligation_id, "ObligationId", path, errors)
              let valid_ob = [
                "compile", "test", "property_test", "proof", "quint_invariant", "policy_gate",
                "mutation_gate",
              ]
              match m.get("kind") {
                Some(String(k)) =>
                  if !str_in_array(k, valid_ob) {
                    errors.push("\{path}.kind: invalid obligation kind '\{k}'")
                  }
                _ => errors.push("\{path}.kind: expected string")
              }
              check_str_pred(m, "specification_digest", is_spec_digest, "SpecificationDigest", path, errors)
              if json_bool_opt(m.get("protected").unwrap_or(Json::null())) is None {
                errors.push("\{path}.protected: expected boolean")
              }
              check_opt_str_pred(m, "target_logical_id", is_logical_def_id, "LogicalDefId", path, errors)
              match m.get("required_statuses") {
                None => ()
                Some(Array(items)) =>
                  for x in items {
                    match x {
                      String(st) => {
                        let _ = parse_evidence_status(st) catch {
                          _ => {
                            errors.push("\{path}.required_statuses: invalid status '\{st}'")
                            EvidenceStatus::Unknown
                          }
                        }
                      }
                      _ => errors.push("\{path}.required_statuses: expected array of status strings")
                    }
                  }
                Some(_) => errors.push("\{path}.required_statuses: expected array")
              }
            }
            "Evidence" => {
              check_str_pred(m, "evidence_id", is_evidence_id, "EvidenceId", path, errors)
              check_str_pred(m, "candidate_id", is_candidate_id, "CandidateId", path, errors)
              check_str_pred(m, "closure_digest", is_closure_digest, "ClosureDigest", path, errors)
              check_str_pred(m, "obligation_id", is_obligation_id, "ObligationId", path, errors)
              check_str_pred(m, "specification_digest", is_spec_digest, "SpecificationDigest", path, errors)
              check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", path, errors)
              check_str_pred(m, "receipt_digest", is_sha256_digest, "Sha256Digest", path, errors)
              match m.get("result") {
                Some(String(st)) => {
                  let _ = parse_evidence_status(st) catch {
                    _ => {
                      errors.push("\{path}.result: invalid evidence status '\{st}'")
                      EvidenceStatus::Unknown
                    }
                  }
                }
                _ => errors.push("\{path}.result: expected string")
              }
            }
            "EditCandidate" => {
              check_str_pred(m, "candidate_id", is_candidate_id, "CandidateId", path, errors)
              check_str_pred(m, "base_revision", is_revision_id, "RevisionId", path, errors)
              check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", path, errors)
              let valid_cand = [
                "pending", "validating", "admitted", "committed", "rejected", "cancelled", "expired",
              ]
              match m.get("status") {
                Some(String(st)) =>
                  if !str_in_array(st, valid_cand) {
                    errors.push("\{path}.status: invalid candidate status '\{st}'")
                  }
                _ => errors.push("\{path}.status: expected string")
              }
              check_opt_str_pred(m, "read_set_digest", is_sha256_digest, "Sha256Digest", path, errors)
              check_opt_str_pred(m, "overlay_manifest_digest", is_manifest_digest, "ManifestDigest", path, errors)
            }
            "ContextPack" => {
              check_str_pred(m, "pack_id", is_context_pack_id, "ContextPackId", path, errors)
              check_str_pred(m, "revision", is_revision_id, "RevisionId", path, errors)
              check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", path, errors)
            }
            "ForeignSymbol" => {
              check_str_pred(m, "foreign_symbol_id", is_ffi_id, "ForeignSymbolId", path, errors)
              let valid_abi = ["c", "wasm", "js", "wit"]
              match m.get("abi") {
                Some(String(a)) =>
                  if !str_in_array(a, valid_abi) {
                    errors.push("\{path}.abi: invalid ABI '\{a}'")
                  }
                _ => errors.push("\{path}.abi: expected string")
              }
              check_opt_str_pred(m, "safety_contract_digest", is_sha256_digest, "Sha256Digest", path, errors)
            }
            "BuildArtifact" => {
              check_str_pred(m, "artifact_digest", is_artifact_digest, "BuildArtifactDigest", path, errors)
              let valid_art = [
                "mbti", "core", "wasm", "native_bin", "js", "scip", "ogs", "sarif", "attestation",
              ]
              match m.get("kind") {
                Some(String(k)) =>
                  if !str_in_array(k, valid_art) {
                    errors.push("\{path}.kind: invalid artifact kind '\{k}'")
                  }
                _ => errors.push("\{path}.kind: expected string")
              }
              check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", path, errors)
            }
            "Document" => {
              check_str_pred(m, "content_hash", is_doc_hash, "DocumentHash", path, errors)
              if json_bool_opt(m.get("untrusted").unwrap_or(Json::null())) is None {
                errors.push("\{path}.untrusted: expected boolean")
              }
            }
            _ => ()
          }
        }
      }
  }
}

///|
/// Validate a `moonbit-source-facts/1` shard JSON against strict Draft 2020-12 structural rules.
pub fn validate_fact_shard_json(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let req = ["schema", "revision", "toolchain_digest", "package", "entities", "edges"]
  let allowed = [
    "schema", "revision", "toolchain_digest", "package", "entities", "edges", "shard_key",
  ]
  match check_json_keys(doc, req, allowed, "shard", errors) {
    None => return errors
    Some(m) => {
      if m.get("schema") != Some(Json::string(fact_schema_v1)) {
        errors.push("shard.schema: expected '\{fact_schema_v1}'")
      }
      check_str_pred(m, "revision", is_revision_id, "RevisionId", "shard", errors)
      check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", "shard", errors)
      match m.get("package") {
        Some(String(p)) =>
          if p.length() == 0 || p.length() > 256 {
            errors.push("shard.package: expected non-empty string <= 256 chars")
          }
        _ => errors.push("shard.package: expected string")
      }
      match m.get("shard_key") {
        None => ()
        Some(sk) => {
          let sk_req = [
            "package_source_digest", "dependency_interface_digests", "toolchain_digest",
            "schema_version",
          ]
          match check_json_keys(sk, sk_req, sk_req, "shard.shard_key", errors) {
            None => ()
            Some(skm) => {
              check_str_pred(skm, "package_source_digest", is_sha256_digest, "Sha256Digest", "shard.shard_key", errors)
              check_str_pred(skm, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", "shard.shard_key", errors)
              if skm.get("schema_version") != Some(Json::string(fact_schema_v1)) {
                errors.push("shard.shard_key.schema_version: must equal '\{fact_schema_v1}'")
              }
              match skm.get("dependency_interface_digests") {
                Some(Object(deps)) =>
                  for dp, dv in deps {
                    match dv {
                      String(dif) =>
                        if !is_interface_digest(dif) {
                          errors.push("shard.shard_key.dependency_interface_digests[\{dp}]: invalid InterfaceDigest")
                        }
                      _ => errors.push("shard.shard_key.dependency_interface_digests[\{dp}]: expected string")
                    }
                  }
                _ => errors.push("shard.shard_key.dependency_interface_digests: expected object")
              }
            }
          }
        }
      }
      match m.get("entities") {
        Some(Array(ents)) =>
          for i = 0; i < ents.length(); i = i + 1 {
            let ep = "shard.entities[\{i}]"
            let er = ["entity_id", "entity_type", "revision", "provenance", "properties"]
            let ea = [
              "entity_id", "entity_type", "revision", "provenance", "properties", "provenance_meta",
            ]
            match check_json_keys(ents[i], er, ea, ep, errors) {
              None => continue
              Some(em) => {
                match em.get("entity_id") {
                  Some(String(eid)) =>
                    if eid.length() == 0 {
                      errors.push("\{ep}.entity_id: expected non-empty string")
                    }
                  _ => errors.push("\{ep}.entity_id: expected string")
                }
                match em.get("entity_type") {
                  Some(String(et)) => {
                    let parsed_ok = try {
                      let _ = parse_entity_type(et)
                      true
                    } catch {
                      _ => false
                    }
                    if !parsed_ok {
                      errors.push("\{ep}.entity_type: invalid entity type '\{et}'")
                    } else {
                      validate_entity_props_json(
                        et,
                        em.get("properties").unwrap_or(Json::null()),
                        "\{ep}.properties",
                        errors,
                      )
                    }
                  }
                  _ => errors.push("\{ep}.entity_type: expected string")
                }
                check_str_pred(em, "revision", is_revision_id, "RevisionId", ep, errors)
                match em.get("provenance") {
                  Some(String(p)) => {
                    let _ = parse_provenance_class(p) catch {
                      _ => {
                        errors.push("\{ep}.provenance: invalid provenance '\{p}'")
                        ProvenanceClass::LlmInferred
                      }
                    }
                  }
                  _ => errors.push("\{ep}.provenance: expected string")
                }
                match em.get("provenance_meta") {
                  Some(pm) => check_prov_meta_json(pm, "\{ep}.provenance_meta", errors)
                  None => ()
                }
              }
            }
          }
        _ => errors.push("shard.entities: expected array")
      }
      let edge_prop_keys = [
        "role", "call_site_file", "call_site_line", "call_site_col", "is_direct", "section",
      ]
      match m.get("edges") {
        Some(Array(edges)) =>
          for i = 0; i < edges.length(); i = i + 1 {
            let ep = "shard.edges[\{i}]"
            let er = [
              "edge_id", "rel_type", "revision", "from_revision", "from_id", "to_revision",
              "to_id", "provenance",
            ]
            let ea = [
              "edge_id", "rel_type", "revision", "from_revision", "from_id", "to_revision",
              "to_id", "provenance", "provenance_meta", "properties",
            ]
            match check_json_keys(edges[i], er, ea, ep, errors) {
              None => continue
              Some(em) => {
                match em.get("edge_id") {
                  Some(String(id)) =>
                    if id.length() == 0 {
                      errors.push("\{ep}.edge_id: expected non-empty string")
                    }
                  _ => errors.push("\{ep}.edge_id: expected string")
                }
                match em.get("rel_type") {
                  Some(String(rt)) => {
                    let _ = parse_relationship_type(rt) catch {
                      _ => {
                        errors.push("\{ep}.rel_type: invalid relationship type '\{rt}'")
                        RelationshipType::CONTAINS
                      }
                    }
                  }
                  _ => errors.push("\{ep}.rel_type: expected string")
                }
                check_str_pred(em, "revision", is_revision_id, "RevisionId", ep, errors)
                check_str_pred(em, "from_revision", is_revision_id, "RevisionId", ep, errors)
                check_str_pred(em, "to_revision", is_revision_id, "RevisionId", ep, errors)
                match em.get("provenance") {
                  Some(String(p)) => {
                    let _ = parse_provenance_class(p) catch {
                      _ => {
                        errors.push("\{ep}.provenance: invalid provenance '\{p}'")
                        ProvenanceClass::LlmInferred
                      }
                    }
                  }
                  _ => errors.push("\{ep}.provenance: expected string")
                }
                match em.get("provenance_meta") {
                  Some(pm) => check_prov_meta_json(pm, "\{ep}.provenance_meta", errors)
                  None => ()
                }
                match em.get("properties") {
                  None => ()
                  Some(eprops) =>
                    match check_json_keys(eprops, [], edge_prop_keys, "\{ep}.properties", errors) {
                      None => ()
                      Some(epm) => {
                        for ik in ["call_site_line", "call_site_col"] {
                          match epm.get(ik) {
                            None => ()
                            Some(n) =>
                              match json_int_opt(n) {
                                Some(iv) =>
                                  if iv < 0L {
                                    errors.push("\{ep}.properties.\{ik}: expected non-negative int")
                                  }
                                None => errors.push("\{ep}.properties.\{ik}: expected int")
                              }
                          }
                        }
                        match epm.get("is_direct") {
                          None => ()
                          Some(b) =>
                            if json_bool_opt(b) is None {
                              errors.push("\{ep}.properties.is_direct: expected bool")
                            }
                        }
                      }
                    }
                }
              }
            }
          }
        _ => errors.push("shard.edges: expected array")
      }
    }
  }
  errors
}

///|
/// Validate a `moonbit-graph-manifest/1` JSON document.
pub fn validate_graph_manifest_json(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let req = ["schema", "revision", "toolchain_digest", "fact_schema", "shards", "knowledge_layer"]
  let allowed = [
    "schema", "revision", "toolchain_digest", "fact_schema", "shards", "knowledge_layer",
    "manifest_digest", "parent_revision", "signature", "overlay",
  ]
  match check_json_keys(doc, req, allowed, "manifest", errors) {
    None => return errors
    Some(m) => {
      if m.get("schema") != Some(Json::string(manifest_schema_v1)) {
        errors.push("manifest.schema: expected '\{manifest_schema_v1}'")
      }
      if m.get("fact_schema") != Some(Json::string(fact_schema_v1)) {
        errors.push("manifest.fact_schema: expected '\{fact_schema_v1}'")
      }
      check_str_pred(m, "revision", is_revision_id, "RevisionId", "manifest", errors)
      check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", "manifest", errors)
      match m.get("shards") {
        Some(Object(shs)) =>
          for pkg, dig in shs {
            if pkg.length() == 0 || pkg.length() > 256 {
              errors.push("manifest.shards: invalid package name '\{pkg}'")
            }
            match dig {
              String(d) =>
                if !is_sha256_digest(d) {
                  errors.push("manifest.shards[\{pkg}]: invalid Sha256Digest '\{d}'")
                }
              _ => errors.push("manifest.shards[\{pkg}]: expected string")
            }
          }
        _ => errors.push("manifest.shards: expected object")
      }
      match m.get("knowledge_layer") {
        Some(Null) => ()
        Some(String(kl)) =>
          if !is_sha256_digest(kl) {
            errors.push("manifest.knowledge_layer: invalid Sha256Digest '\{kl}'")
          }
        _ => errors.push("manifest.knowledge_layer: expected null or Sha256Digest")
      }
      check_opt_str_pred(m, "manifest_digest", is_manifest_digest, "ManifestDigest", "manifest", errors)
      match m.get("parent_revision") {
        None | Some(Null) => ()
        Some(String(pr)) =>
          if !is_revision_id(pr) {
            errors.push("manifest.parent_revision: invalid RevisionId '\{pr}'")
          }
        Some(_) => errors.push("manifest.parent_revision: expected string or null")
      }
      match m.get("signature") {
        None => ()
        Some(sig) => {
          let sreq = ["algorithm", "key_id", "signature_hex"]
          match check_json_keys(sig, sreq, sreq, "manifest.signature", errors) {
            None => ()
            Some(sm) => {
              match sm.get("algorithm") {
                Some(String(a)) =>
                  if a != "hmac-sha256" && a != "ed25519" {
                    errors.push("manifest.signature.algorithm: invalid '\{a}'")
                  }
                _ => errors.push("manifest.signature.algorithm: expected string")
              }
              check_str_pred(sm, "signature_hex", is_sig_hex, "signature_hex", "manifest.signature", errors)
            }
          }
        }
      }
      match m.get("overlay") {
        None => ()
        Some(ov) => {
          let oreq = ["candidate_id", "base_manifest_digest", "expires_at_unix_s"]
          match check_json_keys(ov, oreq, oreq, "manifest.overlay", errors) {
            None => ()
            Some(om) => {
              check_str_pred(om, "candidate_id", is_candidate_id, "CandidateId", "manifest.overlay", errors)
              check_str_pred(om, "base_manifest_digest", is_manifest_digest, "ManifestDigest", "manifest.overlay", errors)
              match om.get("expires_at_unix_s") {
                Some(n) =>
                  match json_int_opt(n) {
                    Some(iv) =>
                      if iv < 0L {
                        errors.push("manifest.overlay.expires_at_unix_s: expected non-negative int")
                      }
                    None => errors.push("manifest.overlay.expires_at_unix_s: expected int")
                  }
                None => ()
              }
            }
          }
        }
      }
    }
  }
  errors
}

///|
/// Validate a `moonbit-evidence/1` JSON document.
pub fn validate_evidence_json(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let req = [
    "schema", "evidence_id", "subject", "claim", "method", "toolchain_digest", "limits",
    "assumptions", "result", "receipt_digest",
  ]
  let allowed = [
    "schema", "evidence_id", "subject", "claim", "method", "toolchain_digest", "limits",
    "assumptions", "result", "receipt_digest", "cache_key", "cacheable", "superseded",
    "superseded_by", "sarif_digest", "attestation",
  ]
  match check_json_keys(doc, req, allowed, "evidence", errors) {
    None => return errors
    Some(m) => {
      if m.get("schema") != Some(Json::string(evidence_schema_v1)) {
        errors.push("evidence.schema: expected '\{evidence_schema_v1}'")
      }
      check_str_pred(m, "evidence_id", is_evidence_id, "EvidenceId", "evidence", errors)
      check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", "evidence", errors)
      check_str_pred(m, "receipt_digest", is_sha256_digest, "Sha256Digest", "evidence", errors)
      match m.get("method") {
        Some(String(meth)) =>
          if !str_in_array(meth, all_evidence_methods()) {
            errors.push("evidence.method: invalid method '\{meth}'")
          }
        _ => errors.push("evidence.method: expected string")
      }
      match m.get("result") {
        Some(String(res)) => {
          let st_ok = try {
            let st = parse_evidence_status(res)
            if !st.is_cacheable() && m.get("cacheable") == Some(Json::boolean(true)) {
              errors.push("evidence.cacheable: result '\{res}' cannot be cacheable")
            }
            true
          } catch {
            _ => false
          }
          if !st_ok {
            errors.push("evidence.result: invalid status '\{res}'")
          }
        }
        _ => errors.push("evidence.result: expected string")
      }
      let sreq = ["candidate", "closure_digest", "definitions"]
      match check_json_keys(m.get("subject").unwrap_or(Json::null()), sreq, sreq, "evidence.subject", errors) {
        None => ()
        Some(sm) => {
          check_str_pred(sm, "candidate", is_candidate_id, "CandidateId", "evidence.subject", errors)
          check_str_pred(sm, "closure_digest", is_closure_digest, "ClosureDigest", "evidence.subject", errors)
          match sm.get("definitions") {
            Some(Array(defs)) =>
              if defs.length() < 1 {
                errors.push("evidence.subject.definitions: expected non-empty array")
              } else {
                let seen : Map[String, Bool] = Map([])
                for i = 0; i < defs.length(); i = i + 1 {
                  match defs[i] {
                    String(d) => {
                      if seen.contains(d) {
                        errors.push("evidence.subject.definitions: duplicate '\{d}'")
                      }
                      seen.set(d, true)
                      if !is_logical_def_id(d) {
                        errors.push("evidence.subject.definitions[\{i}]: invalid LogicalDefId '\{d}'")
                      }
                    }
                    _ => errors.push("evidence.subject.definitions[\{i}]: expected string")
                  }
                }
              }
            _ => errors.push("evidence.subject.definitions: expected array")
          }
        }
      }
      let creq = ["obligation", "specification_digest"]
      match check_json_keys(m.get("claim").unwrap_or(Json::null()), creq, creq, "evidence.claim", errors) {
        None => ()
        Some(cm) => {
          match cm.get("obligation") {
            Some(String(o)) =>
              if o.length() == 0 {
                errors.push("evidence.claim.obligation: expected non-empty string")
              }
            _ => errors.push("evidence.claim.obligation: expected string")
          }
          check_str_pred(cm, "specification_digest", is_spec_digest, "SpecificationDigest", "evidence.claim", errors)
        }
      }
      match check_json_keys(
        m.get("limits").unwrap_or(Json::null()),
        ["timeout_s"],
        ["timeout_s", "memory_mb", "max_steps", "seed"],
        "evidence.limits",
        errors,
      ) {
        None => ()
        Some(lm) =>
          match lm.get("timeout_s") {
            Some(n) =>
              match json_int_opt(n) {
                Some(iv) =>
                  if iv < 1L {
                    errors.push("evidence.limits.timeout_s: expected positive int")
                  }
                None => errors.push("evidence.limits.timeout_s: expected int")
              }
            None => ()
          }
      }
      match m.get("assumptions") {
        Some(Array(items)) =>
          for x in items {
            match x {
              String(s) =>
                if s.length() == 0 {
                  errors.push("evidence.assumptions: empty string not allowed")
                }
              _ => errors.push("evidence.assumptions: expected array of strings")
            }
          }
        _ => errors.push("evidence.assumptions: expected array")
      }
    }
  }
  errors
}

///|
/// Validate a `moonbit-context-pack/1` JSON document.
pub fn validate_context_pack_json(doc : Json) -> Array[String] {
  let errors : Array[String] = []
  let req = [
    "schema", "pack_id", "revision", "toolchain_digest", "task", "shared_prefix",
    "authoritative", "dependencies", "dependents", "tests", "obligations", "knowledge",
    "excluded", "unsupported", "flagged", "expansion_handles", "limits",
  ]
  match check_json_keys(doc, req, req, "context_pack", errors) {
    None => return errors
    Some(m) => {
      if m.get("schema") != Some(Json::string(context_pack_schema_v1)) {
        errors.push("context_pack.schema: expected '\{context_pack_schema_v1}'")
      }
      check_str_pred(m, "pack_id", is_context_pack_id, "ContextPackId", "context_pack", errors)
      check_str_pred(m, "revision", is_revision_id, "RevisionId", "context_pack", errors)
      check_str_pred(m, "toolchain_digest", is_toolchain_digest, "ToolchainDigest", "context_pack", errors)
      ignore(
        check_json_keys(
          m.get("task").unwrap_or(Json::null()),
          ["kind", "target"],
          ["kind", "target", "summary"],
          "context_pack.task",
          errors,
        ),
      )
      match m.get("shared_prefix") {
        Some(Array(_)) => ()
        _ => errors.push("context_pack.shared_prefix: expected array")
      }
      for k in ["authoritative", "dependencies", "dependents"] {
        match m.get(k) {
          Some(Array(items)) =>
            for i = 0; i < items.length(); i = i + 1 {
              match check_json_keys(
                items[i],
                ["definition", "signature"],
                [
                  "definition", "signature", "interface_digest", "body_digest", "body",
                  "file_path", "provenance", "depth",
                ],
                "context_pack.\{k}[\{i}]",
                errors,
              ) {
                None => ()
                Some(im) =>
                  check_str_pred(im, "definition", is_logical_def_id, "LogicalDefId", "context_pack.\{k}[\{i}]", errors)
              }
            }
          _ => errors.push("context_pack.\{k}: expected array")
        }
      }
      match m.get("knowledge") {
        Some(Array(items)) =>
          for i = 0; i < items.length(); i = i + 1 {
            let kp = "context_pack.knowledge[\{i}]"
            match check_json_keys(
              items[i],
              ["source_hash", "provenance", "untrusted", "content"],
              ["source_hash", "path", "linked_definition", "provenance", "untrusted", "content"],
              kp,
              errors,
            ) {
              None => ()
              Some(km) => {
                if km.get("untrusted") != Some(Json::boolean(true)) {
                  errors.push("\{kp}.untrusted: must be true")
                }
                match km.get("provenance") {
                  Some(String(p)) =>
                    if p != "human_asserted" && p != "llm_inferred" {
                      errors.push("\{kp}.provenance: invalid '\{p}'")
                    }
                  _ => errors.push("\{kp}.provenance: expected string")
                }
              }
            }
          }
        _ => errors.push("context_pack.knowledge: expected array")
      }
      match m.get("flagged") {
        Some(Array(items)) =>
          for i = 0; i < items.length(); i = i + 1 {
            let fp = "context_pack.flagged[\{i}]"
            match check_json_keys(
              items[i],
              ["source", "category", "action_taken", "grants_permissions"],
              ["source", "category", "action_taken", "grants_permissions", "snippet_digest"],
              fp,
              errors,
            ) {
              None => ()
              Some(fm) =>
                if fm.get("grants_permissions") != Some(Json::boolean(false)) {
                  errors.push("\{fp}.grants_permissions: must be false")
                }
            }
          }
        _ => errors.push("context_pack.flagged: expected array")
      }
      match m.get("expansion_handles") {
        Some(Array(items)) =>
          for i = 0; i < items.length(); i = i + 1 {
            let hp = "context_pack.expansion_handles[\{i}]"
            match check_json_keys(
              items[i],
              ["handle", "kind", "target"],
              ["handle", "kind", "target", "estimated_tokens"],
              hp,
              errors,
            ) {
              None => ()
              Some(hm) =>
                check_str_pred(hm, "handle", is_exp_handle, "ExpansionHandle", hp, errors)
            }
          }
        _ => errors.push("context_pack.expansion_handles: expected array")
      }
      ignore(
        check_json_keys(
          m.get("limits").unwrap_or(Json::null()),
          ["max_depth", "max_entities", "token_budget"],
          ["max_depth", "max_entities", "token_budget", "estimated_tokens"],
          "context_pack.limits",
          errors,
        ),
      )
    }
  }
  errors
}

///|
/// Validate any v1 platform JSON document (auto-detecting or enforcing `expected_schema`).
pub fn validate_v1_json(
  doc : Json,
  expected_schema? : String,
) -> String raise FactError {
  match doc {
    Object(map) => {
      let actual = match map.get("schema") {
        Some(String(s)) => s
        _ => raise UnsupportedSchemaVersion("Missing string 'schema' field")
      }
      let target = match expected_schema {
        Some(e) => e
        None => actual
      }
      if target != fact_schema_v1 &&
        target != manifest_schema_v1 &&
        target != evidence_schema_v1 &&
        target != context_pack_schema_v1 {
        raise UnsupportedSchemaVersion("Unsupported schema version: '\{target}'")
      }
      if actual != target {
        raise UnsupportedSchemaVersion(
          "Unsupported schema version '\{actual}'; expected '\{target}'",
        )
      }
      let errs = if target == fact_schema_v1 {
        validate_fact_shard_json(doc)
      } else if target == manifest_schema_v1 {
        validate_graph_manifest_json(doc)
      } else if target == evidence_schema_v1 {
        validate_evidence_json(doc)
      } else {
        validate_context_pack_json(doc)
      }
      if errs.length() > 0 {
        raise SchemaValidationFailed(
          "\{target} validation failed (\{errs.length()} error(s)): \{errs[0]}",
        )
      }
      target
    }
    _ => raise SchemaValidationFailed("Document must be a JSON object")
  }
}

///|
/// Enforce strict ingestion invariants on a raw shard JSON before storage.
pub fn validate_shard_json_invariants(
  doc : Json,
  strict_schema~ : Bool = true,
) -> Unit raise FactError {
  match doc {
    Object(map) => {
      match map.get("schema") {
        Some(String(ver)) => require_schema_version(ver, fact_schema_v1)
        _ => raise UnsupportedSchemaVersion("Missing string 'schema' field")
      }
      let revision = match map.get("revision") {
        Some(String(r)) => {
          validate_revision_id(r)
          r
        }
        _ => raise InvalidIdentifier("Missing or invalid shard revision")
      }
      match map.get("toolchain_digest") {
        Some(String(tc)) => validate_toolchain_digest(tc)
        _ => raise InvalidIdentifier("Missing or invalid toolchain_digest")
      }
      check_no_forbidden_merged_json(doc, "shard")
      match map.get("entities") {
        Some(Array(ents)) =>
          for ent in ents {
            match ent {
              Object(em) => {
                let eid = json_str_opt(em.get("entity_id").unwrap_or(Json::null())).unwrap_or("")
                let etype = json_str_opt(em.get("entity_type").unwrap_or(Json::null())).unwrap_or("")
                let _ = parse_entity_type(etype)
                let erev = json_str_opt(em.get("revision").unwrap_or(Json::null())).unwrap_or("")
                if erev != revision {
                  raise CrossRevisionEdge(
                    "Entity '\{eid}' revision '\{erev}' != shard revision '\{revision}'",
                  )
                }
                let eprov = match em.get("provenance") {
                  Some(String(p)) => p
                  _ =>
                    raise MergedProvenanceForbidden(
                      "Entity '\{eid}': provenance must be one of 8 distinct strings",
                    )
                }
                let _ = parse_provenance_class(eprov)
              }
              _ => raise ParseError("Entity entry must be a JSON object")
            }
          }
        _ => raise ParseError("Shard 'entities' must be an array")
      }
      match map.get("edges") {
        Some(Array(edges)) =>
          for edge in edges {
            match edge {
              Object(em) => {
                let edge_id = json_str_opt(em.get("edge_id").unwrap_or(Json::null())).unwrap_or("")
                let rel_type = json_str_opt(em.get("rel_type").unwrap_or(Json::null())).unwrap_or("")
                let _ = parse_relationship_type(rel_type)
                let e_rev = json_str_opt(em.get("revision").unwrap_or(Json::null())).unwrap_or("")
                let f_rev = json_str_opt(em.get("from_revision").unwrap_or(Json::null())).unwrap_or("")
                let t_rev = json_str_opt(em.get("to_revision").unwrap_or(Json::null())).unwrap_or("")
                if e_rev != revision || f_rev != revision || t_rev != revision {
                  raise CrossRevisionEdge(
                    "Edge '\{edge_id}' crosses revisions (shard=\{revision}, edge=\{e_rev}, from=\{f_rev}, to=\{t_rev})",
                  )
                }
                let prov = match em.get("provenance") {
                  Some(String(p)) => p
                  _ =>
                    raise MergedProvenanceForbidden(
                      "Edge '\{edge_id}': provenance must be one of 8 distinct strings",
                    )
                }
                let _ = parse_provenance_class(prov)
              }
              _ => raise ParseError("Edge entry must be a JSON object")
            }
          }
        _ => raise ParseError("Shard 'edges' must be an array")
      }
      if strict_schema {
        let _ = validate_v1_json(doc, expected_schema=fact_schema_v1)
      }
    }
    _ => raise ParseError("Shard must be a JSON object")
  }
}

///|
/// Deterministically sort entities and edges inside a shard JSON object.
pub fn canonicalize_shard_json(doc : Json) -> Json {
  match doc {
    Object(map) => {
      let out : Map[String, Json] = Map([])
      for k, v in map {
        if k == "entities" {
          match v {
            Array(ents) => {
              let sorted = ents.copy()
              sorted.sort_by(fn(a, b) {
                let (ai, ap) = match a {
                  Object(am) => (
                    json_str_opt(am.get("entity_id").unwrap_or(Json::null())).unwrap_or(""),
                    json_str_opt(am.get("provenance").unwrap_or(Json::null())).unwrap_or(""),
                  )
                  _ => ("", "")
                }
                let (bi, bp) = match b {
                  Object(bm) => (
                    json_str_opt(bm.get("entity_id").unwrap_or(Json::null())).unwrap_or(""),
                    json_str_opt(bm.get("provenance").unwrap_or(Json::null())).unwrap_or(""),
                  )
                  _ => ("", "")
                }
                let c1 = lex_compare(ai, bi)
                if c1 != 0 { c1 } else { lex_compare(ap, bp) }
              })
              out.set(k, Json::array(sorted))
            }
            _ => out.set(k, v)
          }
        } else if k == "edges" {
          match v {
            Array(edges) => {
              let sorted = edges.copy()
              sorted.sort_by(fn(a, b) {
                let (ai, ar, ap) = match a {
                  Object(am) => (
                    json_str_opt(am.get("edge_id").unwrap_or(Json::null())).unwrap_or(""),
                    json_str_opt(am.get("rel_type").unwrap_or(Json::null())).unwrap_or(""),
                    json_str_opt(am.get("provenance").unwrap_or(Json::null())).unwrap_or(""),
                  )
                  _ => ("", "", "")
                }
                let (bi, br, bp) = match b {
                  Object(bm) => (
                    json_str_opt(bm.get("edge_id").unwrap_or(Json::null())).unwrap_or(""),
                    json_str_opt(bm.get("rel_type").unwrap_or(Json::null())).unwrap_or(""),
                    json_str_opt(bm.get("provenance").unwrap_or(Json::null())).unwrap_or(""),
                  )
                  _ => ("", "", "")
                }
                let c1 = lex_compare(ai, bi)
                if c1 != 0 {
                  c1
                } else {
                  let c2 = lex_compare(ar, br)
                  if c2 != 0 { c2 } else { lex_compare(ap, bp) }
                }
              })
              out.set(k, Json::array(sorted))
            }
            _ => out.set(k, v)
          }
        } else {
          out.set(k, v)
        }
      }
      Json::object(out)
    }
    _ => doc
  }
}

///|
/// Strip volatile revision fields (`revision`, `from_revision`, `to_revision`)
/// from a canonicalized shard JSON so identical unchanged packages hash identically across revisions.
pub fn strip_volatile_revision_from_shard_json(doc : Json) -> Json {
  let canon = canonicalize_shard_json(doc)
  match canon {
    Object(map) => {
      let out : Map[String, Json] = Map([])
      for k, v in map {
        if k == "revision" {
          continue
        } else if k == "entities" {
          match v {
            Array(ents) => {
              let stripped : Array[Json] = []
              for ent in ents {
                match ent {
                  Object(em) => {
                    let eo : Map[String, Json] = Map([])
                    for ek, ev in em {
                      if ek != "revision" {
                        eo.set(ek, ev)
                      }
                    }
                    stripped.push(Json::object(eo))
                  }
                  _ => stripped.push(ent)
                }
              }
              out.set(k, Json::array(stripped))
            }
            _ => out.set(k, v)
          }
        } else if k == "edges" {
          match v {
            Array(edges) => {
              let stripped : Array[Json] = []
              for edge in edges {
                match edge {
                  Object(em) => {
                    let eo : Map[String, Json] = Map([])
                    for ek, ev in em {
                      if ek != "revision" &&
                        ek != "from_revision" &&
                        ek != "to_revision" {
                        eo.set(ek, ev)
                      }
                    }
                    stripped.push(Json::object(eo))
                  }
                  _ => stripped.push(edge)
                }
              }
              out.set(k, Json::array(stripped))
            }
            _ => out.set(k, v)
          }
        } else {
          out.set(k, v)
        }
      }
      Json::object(out)
    }
    _ => canon
  }
}

///|
/// Compute the legacy pre-upgrade full-JSON canonical `sha256:<hex>` digest of a fact shard.
pub fn compute_legacy_shard_json_digest(doc : Json) -> String {
  "sha256:" + sha256_utf8_hex(canonical_json_string(canonicalize_shard_json(doc)))
}

///|
/// Compute revision-agnostic canonical `sha256:<hex>` digest of a fact shard JSON,
/// keyed with `compute_shard_key_json_digest` so unchanged packages share one shard across revisions.
pub fn compute_shard_json_digest(doc : Json) -> String {
  let stripped = strip_volatile_revision_from_shard_json(doc)
  let body_hex = sha256_utf8_hex(canonical_json_string(stripped))
  match stripped {
    Object(m) =>
      match m.get("shard_key") {
        Some(sk) => {
          let key_dig = compute_shard_key_json_digest(sk)
          let pkg = json_str_opt(m.get("package").unwrap_or(Json::null())).unwrap_or(
            "",
          )
          "sha256:" + sha256_utf8_hex(key_dig + "|" + pkg + "|" + body_hex)
        }
        None => "sha256:" + body_hex
      }
    _ => "sha256:" + body_hex
  }
}

///|
/// Compute canonical `sha256:<hex>` digest of a `shard_key` JSON object.
pub fn compute_shard_key_json_digest(sk : Json) -> String {
  "sha256:" + sha256_utf8_hex(canonical_json_string(sk))
}

///|
/// Compute canonical `man:sha256:<hex>` digest over manifest core fields (excluding `manifest_digest` and `signature`).
pub fn compute_manifest_json_digest(manifest : Json) -> String raise FactError {
  match manifest {
    Object(m) => {
      let core : Map[String, Json] = Map([])
      core.set("schema", m.get("schema").unwrap_or(Json::null()))
      core.set("revision", m.get("revision").unwrap_or(Json::null()))
      core.set("toolchain_digest", m.get("toolchain_digest").unwrap_or(Json::null()))
      core.set("fact_schema", m.get("fact_schema").unwrap_or(Json::null()))
      core.set("shards", m.get("shards").unwrap_or(Json::object(Map([]))))
      core.set("knowledge_layer", m.get("knowledge_layer").unwrap_or(Json::null()))
      match m.get("parent_revision") {
        Some(Null) | None => ()
        Some(v) => core.set("parent_revision", v)
      }
      match m.get("overlay") {
        Some(Null) | None => ()
        Some(v) => core.set("overlay", v)
      }
      "man:sha256:" + sha256_utf8_hex(canonical_json_string(Json::object(core)))
    }
    _ => raise ParseError("Manifest must be a JSON object")
  }
}

///|
/// Sign a manifest JSON object with HMAC-SHA256.
pub fn sign_manifest_json_hmac(
  manifest : Json,
  secret_key : String,
  key_id : String,
) -> Json raise FactError {
  let digest = compute_manifest_json_digest(manifest)
  let sig_hex = hmac_sha256_utf8_hex(secret_key, digest)
  match manifest {
    Object(m) => {
      let out : Map[String, Json] = Map([])
      for k, v in m {
        out.set(k, v)
      }
      out.set("manifest_digest", Json::string(digest))
      let sig_map : Map[String, Json] = Map([])
      sig_map.set("algorithm", Json::string("hmac-sha256"))
      sig_map.set("key_id", Json::string(key_id))
      sig_map.set("signature_hex", Json::string(sig_hex))
      out.set("signature", Json::object(sig_map))
      Json::object(out)
    }
    _ => raise ParseError("Manifest must be a JSON object")
  }
}

///|
/// Verify manifest JSON schema version, content digest, and optional HMAC-SHA256 signature.
pub fn verify_manifest_json_integrity(
  manifest : Json,
  secret_key? : String,
) -> String raise FactError {
  match manifest {
    Object(m) => {
      let sc = json_str_opt(m.get("schema").unwrap_or(Json::null())).unwrap_or("")
      require_schema_version(sc, manifest_schema_v1)
      let fsc = json_str_opt(m.get("fact_schema").unwrap_or(Json::null())).unwrap_or("")
      require_schema_version(fsc, fact_schema_v1)
      let expected = compute_manifest_json_digest(manifest)
      match m.get("manifest_digest") {
        Some(String(declared)) =>
          if declared != expected {
            raise ManifestDigestMismatch(
              "Manifest digest mismatch: declared=\{declared}, computed=\{expected}",
            )
          }
        _ => ()
      }
      match secret_key {
        None => ()
        Some(key) =>
          match m.get("signature") {
            Some(Object(sm)) => {
              let alg = json_str_opt(sm.get("algorithm").unwrap_or(Json::null())).unwrap_or("")
              if alg != "hmac-sha256" {
                raise ManifestSignatureInvalid(
                  "Unsupported manifest signature algorithm: '\{alg}'",
                )
              }
              let sig_hex = json_str_opt(sm.get("signature_hex").unwrap_or(Json::null())).unwrap_or("")
              let expected_sig = hmac_sha256_utf8_hex(key, expected)
              if sig_hex != expected_sig {
                raise ManifestSignatureInvalid(
                  "Manifest HMAC-SHA256 signature verification failed",
                )
              }
            }
            _ =>
              raise ManifestSignatureInvalid(
                "Manifest signature required but missing",
              )
          }
      }
      expected
    }
    _ => raise ParseError("Manifest must be a JSON object")
  }
}

///|
/// Build a canonical, schema-validated `moonbit-graph-manifest/1` JSON object.
pub fn build_graph_manifest_json(
  revision : String,
  toolchain_digest : String,
  shards : Array[(String, String)],
  knowledge_layer? : String,
  parent_revision? : String,
  hmac_key? : String,
  key_id~ : String = "publish-pipeline-v1",
  overlay? : OverlayMeta,
  validate~ : Bool = true,
) -> Json raise FactError {
  let shards_map : Map[String, Json] = Map([])
  for pair in sort_pairs(shards) {
    shards_map.set(pair.0, Json::string(pair.1))
  }
  let m : Map[String, Json] = Map([])
  m.set("schema", Json::string(manifest_schema_v1))
  m.set("revision", Json::string(revision))
  m.set("toolchain_digest", Json::string(toolchain_digest))
  m.set("fact_schema", Json::string(fact_schema_v1))
  m.set("shards", Json::object(shards_map))
  match knowledge_layer {
    Some(kl) => m.set("knowledge_layer", Json::string(kl))
    None => m.set("knowledge_layer", Json::null())
  }
  match parent_revision {
    Some(pr) => m.set("parent_revision", Json::string(pr))
    None => ()
  }
  match overlay {
    Some(ov) => {
      let ovm : Map[String, Json] = Map([])
      ovm.set("candidate_id", Json::string(ov.candidate_id))
      ovm.set("base_manifest_digest", Json::string(ov.base_manifest_digest))
      ovm.set("expires_at_unix_s", Json::number(ov.expires_at_unix_s.to_double()))
      m.set("overlay", Json::object(ovm))
    }
    None => ()
  }
  let base = Json::object(m)
  let out = match hmac_key {
    Some(k) => sign_manifest_json_hmac(base, k, key_id)
    None => {
      let dig = compute_manifest_json_digest(base)
      m.set("manifest_digest", Json::string(dig))
      Json::object(m)
    }
  }
  if validate {
    let _ = validate_v1_json(out, expected_schema=manifest_schema_v1)
  }
  out
}

///|
/// Build an immutable, content-addressed, schema-validated `moonbit-evidence/1` JSON record.
pub fn build_evidence_record_json(
  candidate : String,
  closure_digest : String,
  definitions : Array[String],
  obligation : String,
  specification_digest : String,
  method_name : String,
  toolchain_digest : String,
  limits : Map[String, Json],
  assumptions : Array[String],
  result : String,
  receipt_digest : String,
  cache_key? : String,
  cacheable? : Bool,
  validate~ : Bool = true,
) -> Json raise FactError {
  let eff_cacheable = match cacheable {
    Some(b) => b
    None => result != "timeout" && result != "tool-error" && result != "cancelled"
  }
  let uniq_defs : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for d in definitions {
    if !seen.contains(d) {
      seen.set(d, true)
      uniq_defs.push(d)
    }
  }
  uniq_defs.sort_by(lex_compare)
  let defs_json : Array[Json] = []
  for d in uniq_defs {
    defs_json.push(Json::string(d))
  }
  let subj : Map[String, Json] = Map([])
  subj.set("candidate", Json::string(candidate))
  subj.set("closure_digest", Json::string(closure_digest))
  subj.set("definitions", Json::array(defs_json))

  let claim : Map[String, Json] = Map([])
  claim.set("obligation", Json::string(obligation))
  claim.set("specification_digest", Json::string(specification_digest))

  let assump_json : Array[Json] = []
  for a in assumptions {
    assump_json.push(Json::string(a))
  }

  let core : Map[String, Json] = Map([])
  core.set("schema", Json::string(evidence_schema_v1))
  core.set("subject", Json::object(subj))
  core.set("claim", Json::object(claim))
  core.set("method", Json::string(method_name))
  core.set("toolchain_digest", Json::string(toolchain_digest))
  core.set("limits", Json::object(limits))
  core.set("assumptions", Json::array(assump_json))
  core.set("result", Json::string(result))
  core.set("receipt_digest", Json::string(receipt_digest))
  core.set("cacheable", Json::boolean(eff_cacheable))
  match cache_key {
    Some(ck) => core.set("cache_key", Json::string(ck))
    None => ()
  }
  let ev_id = "ev:sha256:" + sha256_utf8_hex(canonical_json_string(Json::object(core)))
  core.set("evidence_id", Json::string(ev_id))
  let rec = Json::object(core)
  if validate {
    let _ = validate_v1_json(rec, expected_schema=evidence_schema_v1)
  }
  rec
}

///|
/// Build an immutable, content-addressed, schema-validated `moonbit-context-pack/1` JSON object.
pub fn build_context_pack_json(
  revision : String,
  toolchain_digest : String,
  task : Json,
  shared_prefix : Array[Json],
  authoritative : Array[Json],
  dependencies : Array[Json],
  dependents : Array[Json],
  tests : Array[Json],
  obligations : Array[Json],
  knowledge : Array[Json],
  excluded : Array[Json],
  unsupported : Array[Json],
  flagged : Array[Json],
  expansion_handles : Array[Json],
  limits : Json,
  validate~ : Bool = true,
) -> Json raise FactError {
  let core : Map[String, Json] = Map([])
  core.set("schema", Json::string(context_pack_schema_v1))
  core.set("revision", Json::string(revision))
  core.set("toolchain_digest", Json::string(toolchain_digest))
  core.set("task", task)
  core.set("shared_prefix", Json::array(shared_prefix))
  core.set("authoritative", Json::array(authoritative))
  core.set("dependencies", Json::array(dependencies))
  core.set("dependents", Json::array(dependents))
  core.set("tests", Json::array(tests))
  core.set("obligations", Json::array(obligations))
  core.set("knowledge", Json::array(knowledge))
  core.set("excluded", Json::array(excluded))
  core.set("unsupported", Json::array(unsupported))
  core.set("flagged", Json::array(flagged))
  core.set("expansion_handles", Json::array(expansion_handles))
  core.set("limits", limits)
  let pack_id = "ctx:sha256:" + sha256_utf8_hex(canonical_json_string(Json::object(core)))
  core.set("pack_id", Json::string(pack_id))
  let pack = Json::object(core)
  if validate {
    let _ = validate_v1_json(pack, expected_schema=context_pack_schema_v1)
  }
  pack
}

///|
fn parse_span_from_json(v : Json?) -> SourceSpan? {
  match v {
    Some(Object(sm)) => {
      let fp = json_str_opt(sm.get("file_path").unwrap_or(Json::null())).unwrap_or("")
      let sl = json_int_opt(sm.get("start_line").unwrap_or(Json::null())).unwrap_or(0L).to_int()
      let sc = json_int_opt(sm.get("start_col").unwrap_or(Json::null())).unwrap_or(0L).to_int()
      let el = json_int_opt(sm.get("end_line").unwrap_or(Json::null())).unwrap_or(0L).to_int()
      let ec = json_int_opt(sm.get("end_col").unwrap_or(Json::null())).unwrap_or(0L).to_int()
      if fp.length() > 0 {
        Some({ file_path: fp, start_line: sl, start_col: sc, end_line: el, end_col: ec })
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn parse_prov_meta_from_json(v : Json?) -> ProvenanceMeta? {
  match v {
    Some(Object(pm)) =>
      Some({
        extractor: json_str_opt(pm.get("extractor").unwrap_or(Json::null())),
        source_document_hash: json_str_opt(pm.get("source_document_hash").unwrap_or(Json::null())),
        model_id: json_str_opt(pm.get("model_id").unwrap_or(Json::null())),
        prompt_version: json_str_opt(pm.get("prompt_version").unwrap_or(Json::null())),
      })
    _ => None
  }
}

///|
/// Convert a canonical JSON entity record into a typed `EntityRecord`.
pub fn entity_from_json(v : Json, default_pkg : String) -> EntityRecord raise FactError {
  match v {
    Object(em) => {
      let entity_id = json_str_opt(em.get("entity_id").unwrap_or(Json::null())).unwrap_or("")
      let entity_type = parse_entity_type(
        json_str_opt(em.get("entity_type").unwrap_or(Json::null())).unwrap_or(""),
      )
      let revision = json_str_opt(em.get("revision").unwrap_or(Json::null())).unwrap_or("")
      let provenance = parse_provenance_class(
        json_str_opt(em.get("provenance").unwrap_or(Json::null())).unwrap_or(""),
      )
      let props_map : Map[String, Json] = match em.get("properties") {
        Some(Object(pm)) => pm
        _ => Map([])
      }
      let package_name = json_str_opt(props_map.get("package").unwrap_or(Json::null())).unwrap_or(
        default_pkg,
      )
      let extra_props : Array[(String, String)] = []
      let known = [
        "logical_id", "interface_digest", "body_digest", "closure_digest", "name", "kind",
        "visibility", "signature", "doc_comment", "span", "package",
      ]
      for k, pv in props_map {
        if !str_in_array(k, known) {
          match pv {
            String(s) => extra_props.push((k, s))
            _ => extra_props.push((k, canonical_json_string(pv)))
          }
        }
      }
      {
        entity_id,
        entity_type,
        revision,
        package_name,
        provenance,
        logical_id: json_str_opt(props_map.get("logical_id").unwrap_or(Json::null())),
        interface_digest: json_str_opt(props_map.get("interface_digest").unwrap_or(Json::null())),
        body_digest: json_str_opt(props_map.get("body_digest").unwrap_or(Json::null())),
        closure_digest: json_str_opt(props_map.get("closure_digest").unwrap_or(Json::null())),
        name: json_str_opt(props_map.get("name").unwrap_or(Json::null())),
        kind: json_str_opt(props_map.get("kind").unwrap_or(Json::null())),
        visibility: json_str_opt(props_map.get("visibility").unwrap_or(Json::null())),
        signature: json_str_opt(props_map.get("signature").unwrap_or(Json::null())),
        doc_comment: json_str_opt(props_map.get("doc_comment").unwrap_or(Json::null())),
        span: parse_span_from_json(props_map.get("span")),
        extra_props: sort_pairs(extra_props),
        provenance_meta: parse_prov_meta_from_json(em.get("provenance_meta")),
      }
    }
    _ => raise ParseError("Entity must be a JSON object")
  }
}

///|
/// Convert a canonical JSON edge record into a typed `EdgeRecord`.
pub fn edge_from_json(v : Json) -> EdgeRecord raise FactError {
  match v {
    Object(em) => {
      let edge_id = json_str_opt(em.get("edge_id").unwrap_or(Json::null())).unwrap_or("")
      let rel_type = parse_relationship_type(
        json_str_opt(em.get("rel_type").unwrap_or(Json::null())).unwrap_or(""),
      )
      let revision = json_str_opt(em.get("revision").unwrap_or(Json::null())).unwrap_or("")
      let from_revision = json_str_opt(em.get("from_revision").unwrap_or(Json::null())).unwrap_or(revision)
      let from_id = json_str_opt(em.get("from_id").unwrap_or(Json::null())).unwrap_or("")
      let to_revision = json_str_opt(em.get("to_revision").unwrap_or(Json::null())).unwrap_or(revision)
      let to_id = json_str_opt(em.get("to_id").unwrap_or(Json::null())).unwrap_or("")
      let provenance = parse_provenance_class(
        json_str_opt(em.get("provenance").unwrap_or(Json::null())).unwrap_or(""),
      )
      let props_map : Map[String, Json] = match em.get("properties") {
        Some(Object(pm)) => pm
        _ => Map([])
      }
      let call_site_file = json_str_opt(props_map.get("call_site_file").unwrap_or(Json::null()))
      let call_site_line = match props_map.get("call_site_line") {
        Some(n) => json_int_opt(n).map(fn(x) { x.to_int() })
        None => None
      }
      let call_site_col = match props_map.get("call_site_col") {
        Some(n) => json_int_opt(n).map(fn(x) { x.to_int() })
        None => None
      }
      let extra_props : Array[(String, String)] = []
      for k, pv in props_map {
        if k != "call_site_file" && k != "call_site_line" && k != "call_site_col" {
          match pv {
            String(s) => extra_props.push((k, s))
            _ => extra_props.push((k, canonical_json_string(pv)))
          }
        }
      }
      {
        edge_id,
        rel_type,
        revision,
        from_revision,
        from_id,
        to_revision,
        to_id,
        provenance,
        call_site_file,
        call_site_line,
        call_site_col,
        extra_props: sort_pairs(extra_props),
        provenance_meta: parse_prov_meta_from_json(em.get("provenance_meta")),
      }
    }
    _ => raise ParseError("Edge must be a JSON object")
  }
}
