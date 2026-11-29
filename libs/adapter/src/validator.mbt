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
                  "' (expected selune-language-adapter/1 or selune-library-adapter/1)",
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
