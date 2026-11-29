///| Pure MoonBit 1.0 RC1 parser & trust-boundary validator for Selune Language & Library Adapters.

///|
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
fn push_err(
  errs : Array[ValidationError],
  code : String,
  field : String,
  message : String,
) -> Unit {
  errs.push({ code, field, message })
}

///|
fn get_req_string(
  obj : Map[String, Json],
  key : String,
  field_prefix : String,
  errs : Array[ValidationError],
) -> String {
  let path = if field_prefix.length() == 0 {
    key
  } else {
    field_prefix + "." + key
  }
  match obj.get(key) {
    Some(String(s)) => {
      if s.trim().length() == 0 {
        push_err(errs, "EMPTY_STRING", path, "must be a non-empty string")
        ""
      } else {
        s
      }
    }
    Some(_) => {
      push_err(errs, "TYPE_MISMATCH", path, "expected string")
      ""
    }
    None => {
      push_err(errs, "MISSING_FIELD", path, "required field missing")
      ""
    }
  }
}

///|
fn get_req_bool(
  obj : Map[String, Json],
  key : String,
  field_prefix : String,
  errs : Array[ValidationError],
) -> Bool? {
  let path = if field_prefix.length() == 0 {
    key
  } else {
    field_prefix + "." + key
  }
  match obj.get(key) {
    Some(True) => Some(true)
    Some(False) => Some(false)
    Some(_) => {
      push_err(errs, "TYPE_MISMATCH", path, "expected boolean")
      None
    }
    None => {
      push_err(errs, "MISSING_FIELD", path, "required boolean field missing")
      None
    }
  }
}

///|
fn get_req_object(
  obj : Map[String, Json],
  key : String,
  field_prefix : String,
  errs : Array[ValidationError],
) -> Map[String, Json]? {
  let path = if field_prefix.length() == 0 {
    key
  } else {
    field_prefix + "." + key
  }
  match obj.get(key) {
    Some(Object(m)) => Some(m)
    Some(_) => {
      push_err(errs, "TYPE_MISMATCH", path, "expected JSON object")
      None
    }
    None => {
      push_err(errs, "MISSING_FIELD", path, "required object missing")
      None
    }
  }
}

///|
fn get_req_string_array(
  obj : Map[String, Json],
  key : String,
  field_prefix : String,
  allow_empty : Bool,
  errs : Array[ValidationError],
) -> Array[String] {
  let path = if field_prefix.length() == 0 {
    key
  } else {
    field_prefix + "." + key
  }
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(items)) => {
      if !allow_empty && items.is_empty() {
        push_err(errs, "EMPTY_ARRAY", path, "array must contain at least one item")
      }
      for i = 0; i < items.length(); i = i + 1 {
        match items[i] {
          String(s) =>
            if s.trim().length() == 0 {
              push_err(errs, "EMPTY_STRING", path, "array element must be non-empty")
            } else {
              out.push(s)
            }
          _ => push_err(errs, "TYPE_MISMATCH", path, "array elements must be strings")
        }
      }
    }
    Some(_) => push_err(errs, "TYPE_MISMATCH", path, "expected array of strings")
    None => push_err(errs, "MISSING_FIELD", path, "required array missing")
  }
  out
}

///|
fn array_has_duplicates(items : Array[String]) -> String? {
  for i = 0; i < items.length(); i = i + 1 {
    for j = i + 1; j < items.length(); j = j + 1 {
      if items[i] == items[j] {
        return Some(items[i])
      }
    }
  }
  None
}

///|
fn is_valid_edit_op(op : String) -> Bool {
  match op {
    "Rename"
    | "ReplaceBody"
    | "ChangeSignature"
    | "ExtractFunction"
    | "AddDependency"
    | "RemoveDependency"
    | "ReplaceFileRegion" => true
    _ => false
  }
}

///|
fn is_valid_language_provenance(p : String) -> Bool {
  match p {
    "compiler_resolved" | "parser_extracted" | "build_metadata" => true
    _ => false
  }
}

///|
fn is_valid_library_provenance(p : String) -> Bool {
  match p {
    "human_asserted" | "llm_inferred" | "parser_extracted" | "build_metadata" =>
      true
    _ => false
  }
}

///|
fn is_valid_library_source_kind(k : String) -> Bool {
  match k {
    "llms_txt"
    | "context7_mcp"
    | "scip_index"
    | "local_stubs"
    | "compiler_mbti"
    | "hybrid" => true
    _ => false
  }
}

///|
fn is_valid_extractor_kind(k : String) -> Bool {
  match k {
    "compiler_native" | "scip_bridge" | "lsp_bridge" | "treesitter" => true
    _ => false
  }
}

///|
fn validate_language_object(
  path : String,
  obj : Map[String, Json],
  raw_sha : String,
) -> (ValidationReport, LanguageAdapter?) {
  let errs : Array[ValidationError] = []
  let schema = get_req_string(obj, "schema", "", errs)
  if schema != "selune-language-adapter/1" {
    push_err(
      errs,
      "INVALID_SCHEMA",
      "schema",
      "expected 'selune-language-adapter/1', got '" + schema + "'",
    )
  }

  let adapter_id = get_req_string(obj, "adapter_id", "", errs)
  if adapter_id.length() > 0 && !adapter_id.has_prefix("lang:") {
    push_err(
      errs,
      "INVALID_ADAPTER_ID",
      "adapter_id",
      "language adapter_id must start with 'lang:'",
    )
  }

  let language = get_req_string(obj, "language", "", errs)
  let display_name = get_req_string(obj, "display_name", "", errs)
  let version = get_req_string(obj, "version", "", errs)

  let extensions = get_req_string_array(obj, "extensions", "", false, errs)
  for i = 0; i < extensions.length(); i = i + 1 {
    let ext = extensions[i]
    if !ext.has_prefix(".") || ext.length() < 2 {
      push_err(
        errs,
        "INVALID_EXTENSION",
        "extensions",
        "extension '" + ext + "' must start with '.' and have length >= 2",
      )
    }
  }
  match array_has_duplicates(extensions) {
    Some(dup) =>
      push_err(
        errs,
        "DUPLICATE_EXTENSION",
        "extensions",
        "duplicate extension '" + dup + "'",
      )
    None => ()
  }

  let manifest_files = get_req_string_array(obj, "manifest_files", "", false, errs)

  let trust_tier_raw = get_req_string(obj, "trust_tier", "", errs)
  let trust_tier = match parse_trust_tier(trust_tier_raw) {
    Some(t) => t
    None => {
      if trust_tier_raw.length() > 0 {
        push_err(
          errs,
          "INVALID_TRUST_TIER",
          "trust_tier",
          "must be tier_a_compiler, tier_b_lsp_scip, or tier_c_treesitter",
        )
      }
      TierCTreesitter
    }
  }

  let default_provenance = get_req_string(obj, "default_provenance", "", errs)
  if default_provenance.length() > 0 &&
    !is_valid_language_provenance(default_provenance) {
    push_err(
      errs,
      "INVALID_PROVENANCE",
      "default_provenance",
      "language adapter provenance must be compiler_resolved, parser_extracted, or build_metadata",
    )
  }
  if trust_tier == TierCTreesitter && default_provenance == "compiler_resolved" {
    push_err(
      errs,
      "TRUST_TIER_PROVENANCE_CONFLICT",
      "default_provenance",
      "tier_c_treesitter adapter cannot claim compiler_resolved provenance",
    )
  }

  // Required identity_mapping (logical_def_id, interface_digest, body_digest)
  let mut logical_scheme = ""
  let mut logical_example = ""
  let mut logical_det = false
  let mut if_prefix = ""
  let mut if_source = ""
  let mut body_prefix = ""
  let mut body_source = ""
  let mut body_ws = false
  let mut body_nominal = false

  match get_req_object(obj, "identity_mapping", "", errs) {
    Some(id_map) => {
      match get_req_object(id_map, "logical_def_id", "identity_mapping", errs) {
        Some(ld) => {
          logical_scheme = get_req_string(
            ld,
            "scheme",
            "identity_mapping.logical_def_id",
            errs,
          )
          if logical_scheme.length() > 0 && !logical_scheme.has_prefix("def:") {
            push_err(
              errs,
              "INVALID_IDENTITY_MAPPING",
              "identity_mapping.logical_def_id.scheme",
              "logical_def_id scheme must start with 'def:'",
            )
          }
          logical_example = get_req_string(
            ld,
            "example",
            "identity_mapping.logical_def_id",
            errs,
          )
          if logical_example.length() > 0 && !logical_example.has_prefix("def:") {
            push_err(
              errs,
              "INVALID_IDENTITY_MAPPING",
              "identity_mapping.logical_def_id.example",
              "logical_def_id example must start with 'def:'",
            )
          }
          match get_req_bool(
            ld,
            "deterministic",
            "identity_mapping.logical_def_id",
            errs,
          ) {
            Some(true) => logical_det = true
            Some(false) =>
              push_err(
                errs,
                "NON_DETERMINISTIC_IDENTITY",
                "identity_mapping.logical_def_id.deterministic",
                "logical_def_id mapping must be deterministic",
              )
            None => ()
          }
        }
        None => ()
      }
      match get_req_object(id_map, "interface_digest", "identity_mapping", errs) {
        Some(ifd) => {
          if_prefix = get_req_string(
            ifd,
            "prefix",
            "identity_mapping.interface_digest",
            errs,
          )
          if if_prefix.length() > 0 && if_prefix != "if:sha256:" {
            push_err(
              errs,
              "INVALID_DIGEST_PREFIX",
              "identity_mapping.interface_digest.prefix",
              "interface_digest prefix must be 'if:sha256:'",
            )
          }
          if_source = get_req_string(
            ifd,
            "source",
            "identity_mapping.interface_digest",
            errs,
          )
          ignore(
            get_req_string(
              ifd,
              "canonicalization",
              "identity_mapping.interface_digest",
              errs,
            ),
          )
        }
        None => ()
      }
      match get_req_object(id_map, "body_digest", "identity_mapping", errs) {
        Some(bd) => {
          body_prefix = get_req_string(
            bd,
            "prefix",
            "identity_mapping.body_digest",
            errs,
          )
          if body_prefix.length() > 0 && body_prefix != "body:sha256:" {
            push_err(
              errs,
              "INVALID_DIGEST_PREFIX",
              "identity_mapping.body_digest.prefix",
              "body_digest prefix must be 'body:sha256:'",
            )
          }
          body_source = get_req_string(
            bd,
            "source",
            "identity_mapping.body_digest",
            errs,
          )
          match get_req_bool(
            bd,
            "ignores_whitespace_comments",
            "identity_mapping.body_digest",
            errs,
          ) {
            Some(v) => body_ws = v
            None => ()
          }
          match get_req_bool(
            bd,
            "preserves_nominal_types",
            "identity_mapping.body_digest",
            errs,
          ) {
            Some(v) => body_nominal = v
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }

  // Required tooling
  let mut lsp_command = ""
  let mut lsp_args : Array[String] = []
  let mut lsp_optional = true
  let mut fact_extractor_kind = ""
  let mut fact_extractor_command = ""
  let mut check_cmd : Array[String] = []
  let mut test_cmd : Array[String] = []

  match get_req_object(obj, "tooling", "", errs) {
    Some(tooling) => {
      match get_req_object(tooling, "lsp", "tooling", errs) {
        Some(lsp) => {
          lsp_command = get_req_string(lsp, "command", "tooling.lsp", errs)
          lsp_args = get_req_string_array(lsp, "args", "tooling.lsp", true, errs)
          match get_req_bool(lsp, "optional", "tooling.lsp", errs) {
            Some(v) => lsp_optional = v
            None => ()
          }
        }
        None => ()
      }
      match get_req_object(tooling, "fact_extractor", "tooling", errs) {
        Some(fe) => {
          fact_extractor_kind = get_req_string(
            fe,
            "kind",
            "tooling.fact_extractor",
            errs,
          )
          if fact_extractor_kind.length() > 0 &&
            !is_valid_extractor_kind(fact_extractor_kind) {
            push_err(
              errs,
              "INVALID_EXTRACTOR_KIND",
              "tooling.fact_extractor.kind",
              "invalid fact_extractor.kind '" + fact_extractor_kind + "'",
            )
          }
          fact_extractor_command = get_req_string(
            fe,
            "command",
            "tooling.fact_extractor",
            errs,
          )
          ignore(
            get_req_string_array(
              fe,
              "args",
              "tooling.fact_extractor",
              true,
              errs,
            ),
          )
        }
        None => ()
      }
      match get_req_object(tooling, "validator", "tooling", errs) {
        Some(val) => {
          check_cmd = get_req_string_array(
            val,
            "check_cmd",
            "tooling.validator",
            false,
            errs,
          )
          test_cmd = get_req_string_array(
            val,
            "test_cmd",
            "tooling.validator",
            false,
            errs,
          )
        }
        None => ()
      }
    }
    None => ()
  }

  // Required edit_capabilities
  let mut supported_ops : Array[String] = []
  let mut read_set_supported = false
  match get_req_object(obj, "edit_capabilities", "", errs) {
    Some(ec) => {
      supported_ops = get_req_string_array(
        ec,
        "supported_ops",
        "edit_capabilities",
        false,
        errs,
      )
      for i = 0; i < supported_ops.length(); i = i + 1 {
        if !is_valid_edit_op(supported_ops[i]) {
          push_err(
            errs,
            "INVALID_EDIT_OP",
            "edit_capabilities.supported_ops",
            "unsupported EditOp '" + supported_ops[i] + "'",
          )
        }
      }
      match get_req_bool(ec, "read_set_supported", "edit_capabilities", errs) {
        Some(v) => read_set_supported = v
        None => ()
      }
    }
    None => ()
  }

  // Required evidence_mapping (Sec 8 non-upgradable statuses)
  let mut pass_status = ""
  let mut no_silent_upgrades = false
  match get_req_object(obj, "evidence_mapping", "", errs) {
    Some(em) => {
      pass_status = get_req_string(em, "pass_status", "evidence_mapping", errs)
      if pass_status.length() > 0 &&
        pass_status != "passed" &&
        pass_status != "proved" {
        push_err(
          errs,
          "INVALID_EVIDENCE_STATUS",
          "evidence_mapping.pass_status",
          "pass_status must be 'passed' or 'proved'",
        )
      }
      let fail_status = get_req_string(em, "fail_status", "evidence_mapping", errs)
      if fail_status.length() > 0 && fail_status != "failed" {
        push_err(
          errs,
          "INVALID_EVIDENCE_STATUS",
          "evidence_mapping.fail_status",
          "fail_status must be 'failed'",
        )
      }
      let timeout_status = get_req_string(
        em,
        "timeout_status",
        "evidence_mapping",
        errs,
      )
      if timeout_status.length() > 0 && timeout_status != "timeout" {
        push_err(
          errs,
          "INVALID_EVIDENCE_STATUS",
          "evidence_mapping.timeout_status",
          "timeout_status must be 'timeout'",
        )
      }
      let missing_tool_status = get_req_string(
        em,
        "missing_tool_status",
        "evidence_mapping",
        errs,
      )
      if missing_tool_status.length() > 0 && missing_tool_status != "tool-error" {
        push_err(
          errs,
          "INVALID_EVIDENCE_STATUS",
          "evidence_mapping.missing_tool_status",
          "missing_tool_status must be 'tool-error'",
        )
      }
      match get_req_bool(em, "no_silent_upgrades", "evidence_mapping", errs) {
        Some(true) => no_silent_upgrades = true
        Some(false) =>
          push_err(
            errs,
            "EVIDENCE_UPGRADE_FORBIDDEN",
            "evidence_mapping.no_silent_upgrades",
            "Sec 8 forbids silent evidence status upgrades; must be true",
          )
        None => ()
      }
    }
    None => ()
  }

  let ok = errs.is_empty()
  let report : ValidationReport = {
    ok,
    path,
    kind: "language",
    adapter_id,
    digest: "sha256:" + raw_sha,
    errors: errs,
  }
  if !ok {
    return (report, None)
  }
  let adapter : LanguageAdapter = {
    adapter_id,
    language,
    display_name,
    version,
    extensions,
    manifest_files,
    trust_tier,
    default_provenance,
    identity_mapping: {
      logical_def_id_scheme: logical_scheme,
      logical_def_id_example: logical_example,
      logical_def_id_deterministic: logical_det,
      interface_digest_prefix: if_prefix,
      interface_digest_source: if_source,
      body_digest_prefix: body_prefix,
      body_digest_source: body_source,
      body_ignores_whitespace_comments: body_ws,
      body_preserves_nominal_types: body_nominal,
    },
    lsp_command,
    lsp_args,
    lsp_optional,
    fact_extractor_kind,
    fact_extractor_command,
    check_cmd,
    test_cmd,
    supported_ops,
    read_set_supported,
    pass_status,
    no_silent_upgrades,
    raw_sha256: "sha256:" + raw_sha,
  }
  (report, Some(adapter))
}

///|
fn validate_library_object(
  path : String,
  obj : Map[String, Json],
  raw_sha : String,
) -> (ValidationReport, LibraryAdapter?) {
  let errs : Array[ValidationError] = []
  let schema = get_req_string(obj, "schema", "", errs)
  if schema != "selune-library-adapter/1" {
    push_err(
      errs,
      "INVALID_SCHEMA",
      "schema",
      "expected 'selune-library-adapter/1', got '" + schema + "'",
    )
  }

  // Defensive top-level trust-boundary checks (even if misplaced outside trust_boundary)
  match obj.get("authoritative_commit_gate") {
    Some(True) =>
      push_err(
        errs,
        "TRUST_BOUNDARY_AUTHORITATIVE_GATE",
        "authoritative_commit_gate",
        "TRUST BOUNDARY VIOLATION: library adapter cannot claim authoritative_commit_gate: true",
      )
    Some(_) =>
      push_err(
        errs,
        "UNEXPECTED_TOP_LEVEL_FIELD",
        "authoritative_commit_gate",
        "authoritative_commit_gate must reside inside trust_boundary and be false",
      )
    None => ()
  }
  match obj.get("prompt_injection_filter") {
    Some(False) =>
      push_err(
        errs,
        "TRUST_BOUNDARY_INJECTION_FILTER",
        "prompt_injection_filter",
        "TRUST BOUNDARY VIOLATION: library adapter cannot disable prompt_injection_filter",
      )
    Some(_) =>
      push_err(
        errs,
        "UNEXPECTED_TOP_LEVEL_FIELD",
        "prompt_injection_filter",
        "prompt_injection_filter must reside inside trust_boundary and be true",
      )
    None => ()
  }

  let adapter_id = get_req_string(obj, "adapter_id", "", errs)
  if adapter_id.length() > 0 && !adapter_id.has_prefix("lib:") {
    push_err(
      errs,
      "INVALID_ADAPTER_ID",
      "adapter_id",
      "library adapter_id must start with 'lib:'",
    )
  }

  let library = get_req_string(obj, "library", "", errs)
  let display_name = get_req_string(obj, "display_name", "", errs)
  let version = get_req_string(obj, "version", "", errs)
  let library_version_pin = get_req_string(obj, "library_version_pin", "", errs)
  let languages = get_req_string_array(obj, "languages", "", false, errs)

  let source_kind = get_req_string(obj, "source_kind", "", errs)
  if source_kind.length() > 0 && !is_valid_library_source_kind(source_kind) {
    push_err(
      errs,
      "INVALID_SOURCE_KIND",
      "source_kind",
      "invalid library source_kind '" + source_kind + "'",
    )
  }

  // Required retrieval block
  let mut channels_count = 0
  let mut max_tokens_per_query = 0
  match get_req_object(obj, "retrieval", "", errs) {
    Some(ret) => {
      match ret.get("channels") {
        Some(Array(chans)) => {
          if chans.is_empty() {
            push_err(
              errs,
              "EMPTY_ARRAY",
              "retrieval.channels",
              "retrieval.channels must contain at least one channel",
            )
          }
          channels_count = chans.length()
          for i = 0; i < chans.length(); i = i + 1 {
            match chans[i] {
              Object(cm) => {
                ignore(get_req_string(cm, "kind", "retrieval.channels", errs))
                ignore(get_req_string(cm, "locator", "retrieval.channels", errs))
                ignore(
                  get_req_bool(
                    cm,
                    "offline_capable",
                    "retrieval.channels",
                    errs,
                  ),
                )
              }
              _ =>
                push_err(
                  errs,
                  "TYPE_MISMATCH",
                  "retrieval.channels",
                  "channel entry must be a JSON object",
                )
            }
          }
        }
        Some(_) =>
          push_err(
            errs,
            "TYPE_MISMATCH",
            "retrieval.channels",
            "expected array of channels",
          )
        None =>
          push_err(
            errs,
            "MISSING_FIELD",
            "retrieval.channels",
            "required array missing",
          )
      }
      match ret.get("max_tokens_per_query") {
        Some(Number(n, ..)) => {
          let v = n.to_int()
          if v < 128 || v > 32768 {
            push_err(
              errs,
              "OUT_OF_RANGE",
              "retrieval.max_tokens_per_query",
              "must be between 128 and 32768",
            )
          } else {
            max_tokens_per_query = v
          }
        }
        Some(_) =>
          push_err(
            errs,
            "TYPE_MISMATCH",
            "retrieval.max_tokens_per_query",
            "expected integer",
          )
        None =>
          push_err(
            errs,
            "MISSING_FIELD",
            "retrieval.max_tokens_per_query",
            "required integer missing",
          )
      }
    }
    None => ()
  }

  // Required Trust Boundary block — hard security invariant!
  let mut tb_untrusted = false
  let mut tb_advisory = false
  let mut tb_auth_gate = true
  let mut tb_injection_filter = false
  let mut tb_source_wins = false
  let mut tb_provenance = ""
  let mut tb_channel = ""

  match get_req_object(obj, "trust_boundary", "", errs) {
    Some(tb) => {
      match get_req_bool(tb, "untrusted", "trust_boundary", errs) {
        Some(true) => tb_untrusted = true
        Some(false) =>
          push_err(
            errs,
            "TRUST_BOUNDARY_UNTRUSTED",
            "trust_boundary.untrusted",
            "TRUST BOUNDARY VIOLATION: library adapters must set untrusted: true",
          )
        None => ()
      }
      match get_req_bool(tb, "advisory_only", "trust_boundary", errs) {
        Some(true) => tb_advisory = true
        Some(false) =>
          push_err(
            errs,
            "TRUST_BOUNDARY_ADVISORY",
            "trust_boundary.advisory_only",
            "TRUST BOUNDARY VIOLATION: library adapters must set advisory_only: true",
          )
        None => ()
      }
      match get_req_bool(tb, "authoritative_commit_gate", "trust_boundary", errs) {
        Some(false) => tb_auth_gate = false
        Some(true) =>
          push_err(
            errs,
            "TRUST_BOUNDARY_AUTHORITATIVE_GATE",
            "trust_boundary.authoritative_commit_gate",
            "TRUST BOUNDARY VIOLATION: library adapter MUST NOT claim authoritative_commit_gate: true",
          )
        None => ()
      }
      match get_req_bool(tb, "prompt_injection_filter", "trust_boundary", errs) {
        Some(true) => tb_injection_filter = true
        Some(false) =>
          push_err(
            errs,
            "TRUST_BOUNDARY_INJECTION_FILTER",
            "trust_boundary.prompt_injection_filter",
            "TRUST BOUNDARY VIOLATION: library adapter MUST NOT disable prompt_injection_filter",
          )
        None => ()
      }
      match get_req_bool(tb, "source_wins_on_conflict", "trust_boundary", errs) {
        Some(true) => tb_source_wins = true
        Some(false) =>
          push_err(
            errs,
            "TRUST_BOUNDARY_SOURCE_WINS",
            "trust_boundary.source_wins_on_conflict",
            "TRUST BOUNDARY VIOLATION: source_wins_on_conflict must be true",
          )
        None => ()
      }
      tb_provenance = get_req_string(tb, "provenance", "trust_boundary", errs)
      if tb_provenance.length() > 0 && !is_valid_library_provenance(tb_provenance) {
        push_err(
          errs,
          "TRUST_BOUNDARY_PROVENANCE",
          "trust_boundary.provenance",
          "TRUST BOUNDARY VIOLATION: library adapter cannot claim provenance '" +
            tb_provenance +
            "' (allowed: human_asserted, llm_inferred, parser_extracted, build_metadata)",
        )
      }
      tb_channel = get_req_string(
        tb,
        "context_pack_channel",
        "trust_boundary",
        errs,
      )
      if tb_channel.length() > 0 && tb_channel != "knowledge" {
        push_err(
          errs,
          "TRUST_BOUNDARY_CHANNEL",
          "trust_boundary.context_pack_channel",
          "TRUST BOUNDARY VIOLATION: library chunks must route to context_pack_channel 'knowledge'",
        )
      }
    }
    None => ()
  }

  let ok = errs.is_empty()
  let report : ValidationReport = {
    ok,
    path,
    kind: "library",
    adapter_id,
    digest: "sha256:" + raw_sha,
    errors: errs,
  }
  if !ok {
    return (report, None)
  }
  let adapter : LibraryAdapter = {
    adapter_id,
    library,
    display_name,
    version,
    library_version_pin,
    languages,
    source_kind,
    channels_count,
    max_tokens_per_query,
    trust_boundary: {
      untrusted: tb_untrusted,
      advisory_only: tb_advisory,
      authoritative_commit_gate: tb_auth_gate,
      prompt_injection_filter: tb_injection_filter,
      source_wins_on_conflict: tb_source_wins,
      provenance: tb_provenance,
      context_pack_channel: tb_channel,
    },
    raw_sha256: "sha256:" + raw_sha,
  }
  (report, Some(adapter))
}

///|
pub fn validate_language_adapter_json(
  path : String,
  raw : String,
) -> (ValidationReport, LanguageAdapter?) {
  let raw_sha = sha256_utf8_hex(raw)
  let parsed = @json.parse(raw) catch {
    err =>
      return (
        {
          ok: false,
          path,
          kind: "language",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "JSON_PARSE_ERROR",
              field: "$",
              message: "invalid JSON: " + err.to_string(),
            },
          ],
        },
        None,
      )
  }
  match parsed {
    Object(obj) => validate_language_object(path, obj, raw_sha)
    _ =>
      (
        {
          ok: false,
          path,
          kind: "language",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "TYPE_MISMATCH",
              field: "$",
              message: "adapter manifest root must be a JSON object",
            },
          ],
        },
        None,
      )
  }
}

///|
pub fn validate_library_adapter_json(
  path : String,
  raw : String,
) -> (ValidationReport, LibraryAdapter?) {
  let raw_sha = sha256_utf8_hex(raw)
  let parsed = @json.parse(raw) catch {
    err =>
      return (
        {
          ok: false,
          path,
          kind: "library",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "JSON_PARSE_ERROR",
              field: "$",
              message: "invalid JSON: " + err.to_string(),
            },
          ],
        },
        None,
      )
  }
  match parsed {
    Object(obj) => validate_library_object(path, obj, raw_sha)
    _ =>
      (
        {
          ok: false,
          path,
          kind: "library",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "TYPE_MISMATCH",
              field: "$",
              message: "adapter manifest root must be a JSON object",
            },
          ],
        },
        None,
      )
  }
}

///|
fn is_ascii_digit_code(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
fn is_ascii_lower_digit_code(c : Int) -> Bool {
  (c >= 97 && c <= 122) || (c >= 48 && c <= 57)
}

///|
fn is_ascii_lower_digit_dash_code(c : Int) -> Bool {
  is_ascii_lower_digit_code(c) || c == 45
}

///|
fn check_no_unknown_keys(
  obj : Map[String, Json],
  allowed : Array[String],
  field_prefix : String,
  errs : Array[ValidationError],
) -> Unit {
  for k, _ in obj {
    let mut found = false
    for a in allowed {
      if a == k {
        found = true
        break
      }
    }
    if !found {
      let path = if field_prefix.length() == 0 {
        k
      } else {
        field_prefix + "." + k
      }
      push_err(
        errs,
        "ADDITIONAL_PROPERTY",
        path,
        "unexpected property '" + k + "' not allowed by schema",
      )
    }
  }
}

///|
fn check_max_len(
  s : String,
  max_len : Int,
  path : String,
  errs : Array[ValidationError],
) -> Unit {
  if s.length() > max_len {
    push_err(
      errs,
      "MAX_LENGTH",
      path,
      "string length " +
      s.length().to_string() +
      " exceeds maxLength " +
      max_len.to_string(),
    )
  }
}

///|
fn is_valid_agent_id(id : String) -> Bool {
  // ^selune-[a-z0-9][a-z0-9-]{1,48}$  => length in [9, 56]
  if !id.has_prefix("selune-") || id.length() < 9 || id.length() > 56 {
    return false
  }
  if !is_ascii_lower_digit_code(id[7].to_int()) {
    return false
  }
  for i = 8; i < id.length(); i = i + 1 {
    if !is_ascii_lower_digit_dash_code(id[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn is_valid_semver(v : String) -> Bool {
  let parts : Array[String] = []
  for part in v.split(".") {
    parts.push(part.to_owned())
  }
  if parts.length() != 3 {
    return false
  }
  for p in parts {
    if p.length() == 0 {
      return false
    }
    for i = 0; i < p.length(); i = i + 1 {
      if !is_ascii_digit_code(p[i].to_int()) {
        return false
      }
    }
  }
  true
}

///|
fn is_valid_iso_date(v : String) -> Bool {
  if v.length() != 10 {
    return false
  }
  for i = 0; i < 10; i = i + 1 {
    let c = v[i].to_int()
    if i == 4 || i == 7 {
      if c != 45 {
        return false
      }
    } else if !is_ascii_digit_code(c) {
      return false
    }
  }
  true
}

///|
fn is_valid_agent_install_script(s : String) -> Bool {
  // ^adapters/[a-z0-9-]+/install\.sh$
  if !s.has_prefix("adapters/") || !s.has_suffix("/install.sh") {
    return false
  }
  let mid_len = s.length() - 9 - 11
  if mid_len < 1 {
    return false
  }
  for i = 9; i < 9 + mid_len; i = i + 1 {
    if !is_ascii_lower_digit_dash_code(s[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn validate_agent_object(
  path : String,
  obj : Map[String, Json],
  raw_sha : String,
) -> (ValidationReport, AgentAdapter?) {
  let errs : Array[ValidationError] = []
  check_no_unknown_keys(
    obj,
    [
      "schema", "id", "cli", "vendor", "display_name", "version", "config_files",
      "mcp_wiring", "hooks", "rules_discovery", "skills_discovery", "sandbox_profiles",
      "trust_requirements", "privacy_defaults", "install_script", "verification_command",
    ],
    "",
    errs,
  )

  let schema = get_req_string(obj, "schema", "", errs)
  if schema != "selune-agent-adapter/1" {
    push_err(
      errs,
      "INVALID_SCHEMA",
      "schema",
      "expected 'selune-agent-adapter/1', got '" + schema + "'",
    )
  }

  let id = get_req_string(obj, "id", "", errs)
  if id.length() > 0 && !is_valid_agent_id(id) {
    push_err(
      errs,
      "INVALID_ADAPTER_ID",
      "id",
      "agent adapter id must match ^selune-[a-z0-9][a-z0-9-]{1,48}$",
    )
  }

  let cli = get_req_string(obj, "cli", "", errs)
  if cli.length() > 0 {
    match cli {
      "grok" | "codex" | "claude" | "muse" | "agy" => ()
      _ =>
        push_err(
          errs,
          "INVALID_CLI",
          "cli",
          "unsupported agent cli '" +
          cli +
          "' (expected grok|codex|claude|muse|agy)",
        )
    }
  }

  let vendor = get_req_string(obj, "vendor", "", errs)
  check_max_len(vendor, 64, "vendor", errs)
  let display_name = get_req_string(obj, "display_name", "", errs)
  check_max_len(display_name, 120, "display_name", errs)

  let version = get_req_string(obj, "version", "", errs)
  if version.length() > 0 && !is_valid_semver(version) {
    push_err(
      errs,
      "INVALID_VERSION",
      "version",
      "version must match ^[0-9]+\\.[0-9]+\\.[0-9]+$",
    )
  }

  // config_files
  let mut config_files_count = 0
  match obj.get("config_files") {
    Some(Array(items)) => {
      config_files_count = items.length()
      if items.is_empty() {
        push_err(
          errs,
          "EMPTY_ARRAY",
          "config_files",
          "config_files must contain at least one entry",
        )
      }
      for i = 0; i < items.length(); i = i + 1 {
        let pfx = "config_files[" + i.to_string() + "]"
        match items[i] {
          Object(cf) => {
            check_no_unknown_keys(
              cf,
              ["path", "scope", "format", "purpose", "auto_discovered"],
              pfx,
              errs,
            )
            let cf_path = get_req_string(cf, "path", pfx, errs)
            if cf_path.length() > 0 &&
              (cf_path.has_prefix("/") || cf_path.contains("..")) {
              push_err(
                errs,
                "INVALID_PATH",
                pfx + ".path",
                "config_files path must be relative without '..' traversal",
              )
            }
            let scope = get_req_string(cf, "scope", pfx, errs)
            if scope.length() > 0 {
              match scope {
                "repo" | "user_template" | "profile" | "plugin" | "script" | "doc" =>
                  ()
                _ =>
                  push_err(
                    errs,
                    "INVALID_ENUM",
                    pfx + ".scope",
                    "invalid config_files scope '" + scope + "'",
                  )
              }
            }
            let fmt = get_req_string(cf, "format", pfx, errs)
            if fmt.length() > 0 {
              match fmt {
                "toml" | "json" | "markdown" | "rhai" | "shell" => ()
                _ =>
                  push_err(
                    errs,
                    "INVALID_ENUM",
                    pfx + ".format",
                    "invalid config_files format '" + fmt + "'",
                  )
              }
            }
            let purpose = get_req_string(cf, "purpose", pfx, errs)
            check_max_len(purpose, 240, pfx + ".purpose", errs)
            let _ = get_req_bool(cf, "auto_discovered", pfx, errs)
          }
          _ =>
            push_err(
              errs,
              "TYPE_MISMATCH",
              pfx,
              "config_files entry must be an object",
            )
        }
      }
    }
    Some(_) =>
      push_err(errs, "TYPE_MISMATCH", "config_files", "expected array")
    None =>
      push_err(
        errs,
        "MISSING_FIELD",
        "config_files",
        "required field missing",
      )
  }

  // mcp_wiring
  let mut mcp_server_name = ""
  let mut mcp_transports : Array[String] = []
  let mut mcp_mode = ""
  let mut mcp_protocol_version = ""
  match get_req_object(obj, "mcp_wiring", "", errs) {
    Some(mw) => {
      check_no_unknown_keys(
        mw,
        [
          "server_name", "transports", "command", "args", "config_path", "mode",
          "protocol_version", "http_endpoint_note", "cli_add_command",
        ],
        "mcp_wiring",
        errs,
      )
      mcp_server_name = get_req_string(mw, "server_name", "mcp_wiring", errs)
      check_max_len(mcp_server_name, 64, "mcp_wiring.server_name", errs)
      mcp_transports = get_req_string_array(
        mw, "transports", "mcp_wiring", false, errs,
      )
      for t in mcp_transports {
        if t != "stdio" && t != "streamable_http" {
          push_err(
            errs,
            "INVALID_ENUM",
            "mcp_wiring.transports",
            "invalid transport '" + t + "' (expected stdio|streamable_http)",
          )
        }
      }
      match array_has_duplicates(mcp_transports) {
        Some(dup) =>
          push_err(
            errs,
            "DUPLICATE_ITEM",
            "mcp_wiring.transports",
            "duplicate transport '" + dup + "'",
          )
        None => ()
      }
      let _ = get_req_string(mw, "command", "mcp_wiring", errs)
      let _ = get_req_string_array(mw, "args", "mcp_wiring", false, errs)
      let _ = get_req_string(mw, "config_path", "mcp_wiring", errs)
      mcp_mode = get_req_string(mw, "mode", "mcp_wiring", errs)
      if mcp_mode.length() > 0 &&
        mcp_mode != "optional" &&
        mcp_mode != "required" &&
        mcp_mode != "default" {
        push_err(
          errs,
          "INVALID_ENUM",
          "mcp_wiring.mode",
          "invalid mcp_wiring mode '" + mcp_mode + "'",
        )
      }
      mcp_protocol_version = get_req_string(
        mw, "protocol_version", "mcp_wiring", errs,
      )
      if mcp_protocol_version.length() > 0 &&
        !is_valid_iso_date(mcp_protocol_version) {
        push_err(
          errs,
          "INVALID_FORMAT",
          "mcp_wiring.protocol_version",
          "protocol_version must match YYYY-MM-DD",
        )
      }
      match mw.get("http_endpoint_note") {
        Some(String(s)) => {
          if s.trim().length() == 0 {
            push_err(
              errs,
              "EMPTY_STRING",
              "mcp_wiring.http_endpoint_note",
              "must be non-empty when present",
            )
          }
          check_max_len(s, 320, "mcp_wiring.http_endpoint_note", errs)
        }
        Some(_) =>
          push_err(
            errs,
            "TYPE_MISMATCH",
            "mcp_wiring.http_endpoint_note",
            "expected string",
          )
        None => ()
      }
      match mw.get("cli_add_command") {
        Some(String(s)) => {
          if s.trim().length() == 0 {
            push_err(
              errs,
              "EMPTY_STRING",
              "mcp_wiring.cli_add_command",
              "must be non-empty when present",
            )
          }
          check_max_len(s, 240, "mcp_wiring.cli_add_command", errs)
        }
        Some(_) =>
          push_err(
            errs,
            "TYPE_MISMATCH",
            "mcp_wiring.cli_add_command",
            "expected string",
          )
        None => ()
      }
    }
    None => ()
  }

  // hooks
  let mut hooks_supported = false
  let mut hooks_payload_casing = ""
  match get_req_object(obj, "hooks", "", errs) {
    Some(hk) => {
      check_no_unknown_keys(
        hk,
        [
          "supported", "config_path", "events", "payload_casing", "guard_script",
          "execution_model", "trust_model",
        ],
        "hooks",
        errs,
      )
      match get_req_bool(hk, "supported", "hooks", errs) {
        Some(b) => hooks_supported = b
        None => ()
      }
      let _ = get_req_string(hk, "config_path", "hooks", errs)
      let events = get_req_string_array(hk, "events", "hooks", false, errs)
      match array_has_duplicates(events) {
        Some(dup) =>
          push_err(
            errs,
            "DUPLICATE_ITEM",
            "hooks.events",
            "duplicate hook event '" + dup + "'",
          )
        None => ()
      }
      hooks_payload_casing = get_req_string(hk, "payload_casing", "hooks", errs)
      if hooks_payload_casing.length() > 0 &&
        hooks_payload_casing != "snake_case" &&
        hooks_payload_casing != "camelCase" &&
        hooks_payload_casing != "both" {
        push_err(
          errs,
          "INVALID_ENUM",
          "hooks.payload_casing",
          "invalid payload_casing '" + hooks_payload_casing + "'",
        )
      }
      let _ = get_req_string(hk, "guard_script", "hooks", errs)
      let em = get_req_string(hk, "execution_model", "hooks", errs)
      check_max_len(em, 280, "hooks.execution_model", errs)
      let tm = get_req_string(hk, "trust_model", "hooks", errs)
      check_max_len(tm, 280, "hooks.trust_model", errs)
    }
    None => ()
  }

  // rules_discovery
  match get_req_object(obj, "rules_discovery", "", errs) {
    Some(rd) => {
      check_no_unknown_keys(
        rd,
        ["files", "precedence", "size_limit_bytes", "notes"],
        "rules_discovery",
        errs,
      )
      let _ = get_req_string_array(rd, "files", "rules_discovery", false, errs)
      let prec = get_req_string(rd, "precedence", "rules_discovery", errs)
      check_max_len(prec, 320, "rules_discovery.precedence", errs)
      match rd.get("size_limit_bytes") {
        Some(Null) => ()
        Some(Number(n, ..)) =>
          if n < 1.0 || n.to_int().to_double() != n {
            push_err(
              errs,
              "INVALID_NUMBER",
              "rules_discovery.size_limit_bytes",
              "size_limit_bytes must be null or positive integer >= 1",
            )
          }
        Some(_) =>
          push_err(
            errs,
            "TYPE_MISMATCH",
            "rules_discovery.size_limit_bytes",
            "expected integer >= 1 or null",
          )
        None =>
          push_err(
            errs,
            "MISSING_FIELD",
            "rules_discovery.size_limit_bytes",
            "required field missing",
          )
      }
      let notes = get_req_string(rd, "notes", "rules_discovery", errs)
      check_max_len(notes, 400, "rules_discovery.notes", errs)
    }
    None => ()
  }

  // skills_discovery
  match get_req_object(obj, "skills_discovery", "", errs) {
    Some(sd) => {
      check_no_unknown_keys(
        sd,
        ["paths", "invocation", "progressive_disclosure", "notes"],
        "skills_discovery",
        errs,
      )
      let _ = get_req_string_array(
        sd, "paths", "skills_discovery", false, errs,
      )
      let inv = get_req_string(sd, "invocation", "skills_discovery", errs)
      check_max_len(inv, 160, "skills_discovery.invocation", errs)
      let _ = get_req_bool(sd, "progressive_disclosure", "skills_discovery", errs)
      let notes = get_req_string(sd, "notes", "skills_discovery", errs)
      check_max_len(notes, 400, "skills_discovery.notes", errs)
    }
    None => ()
  }

  // sandbox_profiles
  match obj.get("sandbox_profiles") {
    Some(Array(items)) => {
      if items.is_empty() {
        push_err(
          errs,
          "EMPTY_ARRAY",
          "sandbox_profiles",
          "sandbox_profiles must contain at least one profile",
        )
      }
      for i = 0; i < items.length(); i = i + 1 {
        let pfx = "sandbox_profiles[" + i.to_string() + "]"
        match items[i] {
          Object(sp) => {
            check_no_unknown_keys(
              sp,
              [
                "name", "mode", "filesystem", "network", "profile_file", "cli_flags",
                "use_case",
              ],
              pfx,
              errs,
            )
            let name = get_req_string(sp, "name", pfx, errs)
            check_max_len(name, 64, pfx + ".name", errs)
            let mode = get_req_string(sp, "mode", pfx, errs)
            check_max_len(mode, 64, pfx + ".mode", errs)
            let fs_s = get_req_string(sp, "filesystem", pfx, errs)
            check_max_len(fs_s, 200, pfx + ".filesystem", errs)
            let net = get_req_string(sp, "network", pfx, errs)
            check_max_len(net, 120, pfx + ".network", errs)
            match sp.get("profile_file") {
              Some(String(pf)) =>
                if pf.trim().length() == 0 {
                  push_err(
                    errs,
                    "EMPTY_STRING",
                    pfx + ".profile_file",
                    "must be non-empty when present",
                  )
                }
              Some(_) =>
                push_err(
                  errs,
                  "TYPE_MISMATCH",
                  pfx + ".profile_file",
                  "expected string",
                )
              None => ()
            }
            let _ = get_req_string_array(sp, "cli_flags", pfx, true, errs)
            let uc = get_req_string(sp, "use_case", pfx, errs)
            check_max_len(uc, 200, pfx + ".use_case", errs)
          }
          _ =>
            push_err(
              errs,
              "TYPE_MISMATCH",
              pfx,
              "sandbox_profiles entry must be an object",
            )
        }
      }
    }
    Some(_) =>
      push_err(errs, "TYPE_MISMATCH", "sandbox_profiles", "expected array")
    None =>
      push_err(
        errs,
        "MISSING_FIELD",
        "sandbox_profiles",
        "required field missing",
      )
  }

  // trust_requirements
  match get_req_object(obj, "trust_requirements", "", errs) {
    Some(tr) => {
      check_no_unknown_keys(
        tr,
        [
          "required_for_project_config", "mechanism", "untrusted_risks", "automation_flags",
        ],
        "trust_requirements",
        errs,
      )
      let _ = get_req_bool(
        tr, "required_for_project_config", "trust_requirements", errs,
      )
      let mech = get_req_string(tr, "mechanism", "trust_requirements", errs)
      check_max_len(mech, 280, "trust_requirements.mechanism", errs)
      let _ = get_req_string_array(
        tr, "untrusted_risks", "trust_requirements", true, errs,
      )
      let _ = get_req_string_array(
        tr, "automation_flags", "trust_requirements", true, errs,
      )
    }
    None => ()
  }

  // privacy_defaults
  match get_req_object(obj, "privacy_defaults", "", errs) {
    Some(pd) => {
      check_no_unknown_keys(
        pd,
        [
          "training_opt_out", "memory_default", "ephemeral_flag", "env_overrides",
          "notes",
        ],
        "privacy_defaults",
        errs,
      )
      let to = get_req_string(pd, "training_opt_out", "privacy_defaults", errs)
      check_max_len(to, 200, "privacy_defaults.training_opt_out", errs)
      let md = get_req_string(pd, "memory_default", "privacy_defaults", errs)
      check_max_len(md, 160, "privacy_defaults.memory_default", errs)
      let ef = get_req_string(pd, "ephemeral_flag", "privacy_defaults", errs)
      check_max_len(ef, 160, "privacy_defaults.ephemeral_flag", errs)
      match get_req_object(pd, "env_overrides", "privacy_defaults", errs) {
        Some(eo) =>
          for k, v in eo {
            match v {
              String(_) => ()
              _ =>
                push_err(
                  errs,
                  "TYPE_MISMATCH",
                  "privacy_defaults.env_overrides." + k,
                  "env_overrides values must be strings",
                )
            }
          }
        None => ()
      }
      let notes = get_req_string(pd, "notes", "privacy_defaults", errs)
      check_max_len(notes, 400, "privacy_defaults.notes", errs)
    }
    None => ()
  }

  // install_script & verification_command
  let install_script = get_req_string(obj, "install_script", "", errs)
  if install_script.length() > 0 && !is_valid_agent_install_script(install_script) {
    push_err(
      errs,
      "INVALID_INSTALL_SCRIPT",
      "install_script",
      "install_script must match ^adapters/[a-z0-9-]+/install\\.sh$",
    )
  }
  let verification_command = get_req_string(
    obj, "verification_command", "", errs,
  )
  check_max_len(verification_command, 280, "verification_command", errs)

  let digest = "sha256:" + raw_sha
  let ok = errs.is_empty()
  let report : ValidationReport = {
    ok,
    path,
    kind: "agent",
    adapter_id: id,
    digest,
    errors: errs,
  }
  if ok {
    (
      report,
      Some({
        adapter_id: id,
        cli,
        vendor,
        display_name,
        version,
        config_files_count,
        mcp_server_name,
        mcp_transports,
        mcp_mode,
        mcp_protocol_version,
        hooks_supported,
        hooks_payload_casing,
        install_script,
        verification_command,
        raw_sha256: digest,
      }),
    )
  } else {
    (report, None)
  }
}

///|
/// Validate a `selune-agent-adapter/1` JSON manifest string.
pub fn validate_agent_adapter_json(
  path : String,
  raw : String,
) -> (ValidationReport, AgentAdapter?) {
  let raw_sha = sha256_utf8_hex(raw)
  let parsed = @json.parse(raw) catch {
    err =>
      return (
        {
          ok: false,
          path,
          kind: "agent",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "JSON_PARSE_ERROR",
              field: "$",
              message: "invalid JSON: " + err.to_string(),
            },
          ],
        },
        None,
      )
  }
  match parsed {
    Object(obj) => validate_agent_object(path, obj, raw_sha)
    _ =>
      (
        {
          ok: false,
          path,
          kind: "agent",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "TYPE_MISMATCH",
              field: "$",
              message: "adapter manifest root must be a JSON object",
            },
          ],
        },
        None,
      )
  }
}

///|
/// Auto-detect adapter kind from its `"schema"` field and validate against all invariants.
pub fn validate_adapter_json(
  path : String,
  raw : String,
) -> (ValidationReport, ParsedAdapter?) {
  let raw_sha = sha256_utf8_hex(raw)
  let parsed = @json.parse(raw) catch {
    err =>
      return (
        {
          ok: false,
          path,
          kind: "unknown",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "JSON_PARSE_ERROR",
              field: "$",
              message: "invalid JSON: " + err.to_string(),
            },
          ],
        },
        None,
      )
  }
  match parsed {
    Object(obj) =>
      match obj.get("schema") {
        Some(String("selune-language-adapter/1")) => {
          let (rep, opt) = validate_language_object(path, obj, raw_sha)
          match opt {
            Some(la) => (rep, Some(Lang(la)))
            None => (rep, None)
          }
        }
        Some(String("selune-library-adapter/1")) => {
          let (rep, opt) = validate_library_object(path, obj, raw_sha)
          match opt {
            Some(lb) => (rep, Some(Lib(lb)))
            None => (rep, None)
          }
        }
        Some(String("selune-agent-adapter/1")) => {
          let (rep, opt) = validate_agent_object(path, obj, raw_sha)
          match opt {
            Some(ag) => (rep, Some(Agent(ag)))
            None => (rep, None)
          }
        }
        Some(String(other)) =>
          (
            {
              ok: false,
              path,
              kind: "unknown",
              adapter_id: "",
              digest: "sha256:" + raw_sha,
              errors: [
                {
                  code: "UNKNOWN_SCHEMA",
                  field: "schema",
                  message: "unsupported adapter schema '" +
                  other +
                  "' (expected selune-language-adapter/1, selune-library-adapter/1, or selune-agent-adapter/1)",
                },
              ],
            },
            None,
          )
        _ =>
          (
            {
              ok: false,
              path,
              kind: "unknown",
              adapter_id: "",
              digest: "sha256:" + raw_sha,
              errors: [
                {
                  code: "MISSING_SCHEMA",
                  field: "schema",
                  message: "missing string 'schema' field",
                },
              ],
            },
            None,
          )
      }
    _ =>
      (
        {
          ok: false,
          path,
          kind: "unknown",
          adapter_id: "",
          digest: "sha256:" + raw_sha,
          errors: [
            {
              code: "TYPE_MISMATCH",
              field: "$",
              message: "adapter manifest root must be a JSON object",
            },
          ],
        },
        None,
      )
  }
}

///|
/// Return true iff `status` belongs to the exact 10 canonical evidence verdicts
/// (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`,
/// `unknown`, `unsupported`, `cancelled`, `tool-error`).
pub fn is_canonical_verdict(status : String) -> Bool {
  match status {
    "proved"
    | "passed"
    | "failed"
    | "disproved"
    | "counterexample"
    | "timeout"
    | "unknown"
    | "unsupported"
    | "cancelled"
    | "tool-error" => true
    _ => false
  }
}

///|
/// Gap V2-2 / O3: Map a language-adapter check or test command execution outcome
/// onto the exact 10 canonical verdicts without ever silently upgrading a failure,
/// timeout, cancellation, or missing binary.
pub fn map_command_outcome_to_verdict(
  exit_code : Int,
  timed_out : Bool,
  missing_tool : Bool,
  cancelled : Bool,
  empty_cmd : Bool,
) -> String {
  if empty_cmd {
    "unsupported"
  } else if cancelled {
    "cancelled"
  } else if timed_out || exit_code == 124 {
    "timeout"
  } else if missing_tool || exit_code == 127 {
    "tool-error"
  } else if exit_code == 130 || exit_code == 143 {
    "cancelled"
  } else if exit_code == 0 {
    "passed"
  } else if exit_code < 0 {
    "tool-error"
  } else {
    "failed"
  }
}

///|
/// Combine per-command canonical verdicts into a single overall adapter verdict,
/// preserving the most severe non-passing terminal status (never upgrading).
pub fn aggregate_adapter_verdict(verdicts : Array[String]) -> String {
  if verdicts.is_empty() {
    return "unsupported"
  }
  let mut has_failed = false
  let mut has_disproved = false
  let mut has_counterexample = false
  let mut has_timeout = false
  let mut has_cancelled = false
  let mut has_tool_error = false
  let mut has_unsupported = false
  let mut has_unknown = false
  for v in verdicts {
    match v {
      "passed" | "proved" => ()
      "disproved" => has_disproved = true
      "counterexample" => has_counterexample = true
      "failed" => has_failed = true
      "timeout" => has_timeout = true
      "cancelled" => has_cancelled = true
      "tool-error" => has_tool_error = true
      "unsupported" => has_unsupported = true
      _ => has_unknown = true
    }
  }
  if has_disproved {
    "disproved"
  } else if has_counterexample {
    "counterexample"
  } else if has_failed {
    "failed"
  } else if has_timeout {
    "timeout"
  } else if has_cancelled {
    "cancelled"
  } else if has_tool_error {
    "tool-error"
  } else if has_unsupported {
    "unsupported"
  } else if has_unknown {
    "unknown"
  } else {
    "passed"
  }
}
