///|
/// Pure MoonBit Draft 2020-12 structural JSON Schema validators for:
/// - `moonbit-graph-manifest/1` (`schemas/moonbit-graph-manifest.v1.schema.json`)
/// - `moonbit-context-pack/1` (`schemas/moonbit-context-pack.v1.schema.json`)
/// - `moonbit-evidence/1` (`schemas/moonbit-evidence.v1.schema.json`)

///|
fn is_lower_hex(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn is_ascii_alpha(c : Int) -> Bool {
  (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
fn is_ascii_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
fn is_hex_slice(s : String, start : Int, min_len : Int, max_len : Int) -> Bool {
  let rem = s.length() - start
  if rem < min_len || rem > max_len {
    return false
  }
  for i = start; i < s.length(); i = i + 1 {
    if !is_lower_hex(s[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn is_sha256_prefixed(s : String, prefix : String) -> Bool {
  if !s.has_prefix(prefix) {
    return false
  }
  is_hex_slice(s, prefix.length(), 64, 64)
}

///|
fn is_re_sha256(s : String) -> Bool {
  is_sha256_prefixed(s, "sha256:")
}

///|
fn is_re_rev(s : String) -> Bool {
  s.has_prefix("rev:") && is_hex_slice(s, 4, 7, 64)
}

///|
fn is_re_tc(s : String) -> Bool {
  is_sha256_prefixed(s, "tc:sha256:")
}

///|
fn is_re_man(s : String) -> Bool {
  is_sha256_prefixed(s, "man:sha256:")
}

///|
fn is_re_ctx(s : String) -> Bool {
  is_sha256_prefixed(s, "ctx:sha256:")
}

///|
fn is_re_ev(s : String) -> Bool {
  is_sha256_prefixed(s, "ev:sha256:")
}

///|
fn is_re_cl(s : String) -> Bool {
  is_sha256_prefixed(s, "cl:sha256:")
}

///|
fn is_re_if(s : String) -> Bool {
  is_sha256_prefixed(s, "if:sha256:")
}

///|
fn is_re_body(s : String) -> Bool {
  is_sha256_prefixed(s, "body:sha256:")
}

///|
fn is_re_spec(s : String) -> Bool {
  is_sha256_prefixed(s, "spec:sha256:") || is_sha256_prefixed(s, "sha256:")
}

///|
fn is_re_doc(s : String) -> Bool {
  is_sha256_prefixed(s, "doc:sha256:") || is_sha256_prefixed(s, "sha256:")
}

///|
fn is_re_prefix_digest(s : String) -> Bool {
  is_sha256_prefixed(s, "tc:sha256:") ||
  is_sha256_prefixed(s, "if:sha256:") ||
  is_sha256_prefixed(s, "man:sha256:") ||
  is_sha256_prefixed(s, "sha256:")
}

///|
fn is_re_sig_hex(s : String) -> Bool {
  is_hex_slice(s, 0, 64, 128)
}

///|
fn is_ident_char_cand(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == 95 || c == 46 || c == 58 || c == 45
}

///|
fn is_re_cand(s : String) -> Bool {
  if !s.has_prefix("cand:") || s.length() <= 5 {
    return false
  }
  for i = 5; i < s.length(); i = i + 1 {
    if !is_ident_char_cand(s[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn is_re_exp_handle(s : String) -> Bool {
  if !s.has_prefix("exp:") || s.length() <= 4 {
    return false
  }
  for i = 4; i < s.length(); i = i + 1 {
    if !is_ident_char_cand(s[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn is_def_seg_char(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c) || c == 95 || c == 46 || c == 45
}

///|
fn is_def_tail_char(c : Int) -> Bool {
  is_def_seg_char(c) || c == 58 || c == 64 || c == 36 || c == 35
}

///|
/// Matches `^def:[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+/[A-Za-z0-9_.:@#$-]+$`
fn is_re_def(s : String) -> Bool {
  if !s.has_prefix("def:") {
    return false
  }
  let n = s.length()
  let mut slash_count = 0
  let mut seg_start = 4
  let mut last_slash = -1
  for i = 4; i < n; i = i + 1 {
    if s[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 || last_slash == n - 1 {
    return false
  }
  for i = 4; i <= last_slash; i = i + 1 {
    let c = s[i].to_int()
    if c == 47 {
      if i == seg_start {
        return false
      }
      slash_count = slash_count + 1
      seg_start = i + 1
    } else if !is_def_seg_char(c) {
      return false
    }
  }
  // Need at least 2 slashes: `def:seg0/seg1/tail`
  if slash_count < 2 {
    return false
  }
  for i = last_slash + 1; i < n; i = i + 1 {
    if !is_def_tail_char(s[i].to_int()) {
      return false
    }
  }
  true
}

///|
fn is_in_list(s : String, allowed : Array[String]) -> Bool {
  for a in allowed {
    if s == a {
      return true
    }
  }
  false
}

///|
fn is_valid_provenance(s : String) -> Bool {
  is_in_list(s, [
    "compiler_resolved", "parser_extracted", "build_metadata", "ffi_manifest",
    "runtime_observed", "formal_evidence", "human_asserted", "llm_inferred",
  ])
}

///|
fn is_valid_evidence_status(s : String) -> Bool {
  is_in_list(s, [
    "proved", "passed", "failed", "disproved", "counterexample", "timeout",
    "unknown", "unsupported", "cancelled", "tool-error",
  ])
}

///|
fn is_valid_evidence_method(s : String) -> Bool {
  is_in_list(s, [
    "moon-check", "moon-test", "moon-prove", "moon-info", "quickcheck",
    "quint-verify", "policy-gate", "mutation-test", "held-out-test",
    "replay-check",
  ])
}

///|
fn json_as_int64(v : Json) -> Int64? {
  match v {
    Number(d, ..) => {
      let i = d.to_int64()
      if i.to_double() == d {
        Some(i)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn check_obj_keys(
  doc : Json,
  required : Array[String],
  allowed : Array[String],
  path : String,
  errors : Array[String],
) -> Map[String, Json]? {
  match doc {
    Object(map) => {
      let mut ok = true
      for req in required {
        if !map.contains(req) {
          errors.push("\{path}: missing required field '\{req}'")
          ok = false
        }
      }
      map.each((k, _v) => {
        if !is_in_list(k, allowed) {
          errors.push("\{path}: unexpected additional field '\{k}'")
          ok = false
        }
      })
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
fn check_str_bounds(
  v : Json,
  min_len : Int,
  max_len : Int,
  path : String,
  errors : Array[String],
) -> String? {
  match v {
    String(s) => {
      if s.length() < min_len || s.length() > max_len {
        errors.push(
          "\{path}: string length \{s.length()} out of bounds [\{min_len}, \{max_len}]",
        )
        None
      } else {
        Some(s)
      }
    }
    _ => {
      errors.push("\{path}: expected string")
      None
    }
  }
}

///|
fn check_str_pred(
  v : Json,
  pred : (String) -> Bool,
  desc : String,
  path : String,
  errors : Array[String],
) -> Unit {
  match v {
    String(s) =>
      if !pred(s) {
        errors.push("\{path}: value '\{s}' does not match \{desc}")
      }
    _ => errors.push("\{path}: expected string matching \{desc}")
  }
}

///|
fn check_int_min(
  v : Json,
  min_val : Int64,
  path : String,
  errors : Array[String],
) -> Unit {
  match json_as_int64(v) {
    Some(n) =>
      if n < min_val {
        errors.push("\{path}: integer \{n} < minimum \{min_val}")
      }
    None => errors.push("\{path}: expected integer >= \{min_val}")
  }
}

///|
fn check_bool(v : Json, path : String, errors : Array[String]) -> Bool? {
  match v {
    True => Some(true)
    False => Some(false)
    _ => {
      errors.push("\{path}: expected boolean")
      None
    }
  }
}

///|
fn format_schema_errors(schema_id : String, errors : Array[String]) -> Result[Unit, String] {
  if errors.is_empty() {
    Ok(())
  } else {
    Err("\{schema_id} schema validation failed (\{errors.length()} error(s)): \{errors[0]}")
  }
}

///|
/// Validate `moonbit-graph-manifest/1` against `schemas/moonbit-graph-manifest.v1.schema.json`.
pub fn validate_graph_manifest_schema(doc : Json) -> Result[Unit, String] {
  let errors : Array[String] = []
  let req = [
    "schema", "revision", "toolchain_digest", "fact_schema", "shards",
    "knowledge_layer",
  ]
  let allowed = [
    "schema", "revision", "toolchain_digest", "fact_schema", "shards",
    "knowledge_layer", "manifest_digest", "parent_revision", "signature",
    "overlay",
  ]
  let map = match check_obj_keys(doc, req, allowed, "manifest", errors) {
    Some(m) => m
    None => return format_schema_errors("moonbit-graph-manifest/1", errors)
  }

  match map.get("schema") {
    Some(String("moonbit-graph-manifest/1")) => ()
    _ => errors.push("manifest.schema: expected 'moonbit-graph-manifest/1'")
  }
  match map.get("fact_schema") {
    Some(String("moonbit-source-facts/1")) => ()
    _ => errors.push("manifest.fact_schema: expected 'moonbit-source-facts/1'")
  }
  match map.get("revision") {
    Some(v) => check_str_pred(v, is_re_rev, "^rev:[0-9a-f]{7,64}$", "manifest.revision", errors)
    None => ()
  }
  match map.get("toolchain_digest") {
    Some(v) =>
      check_str_pred(
        v,
        is_re_tc,
        "^tc:sha256:[0-9a-f]{64}$",
        "manifest.toolchain_digest",
        errors,
      )
    None => ()
  }
  match map.get("shards") {
    Some(Object(shards)) =>
      shards.each((pkg, dig) => {
        if pkg.length() < 1 || pkg.length() > 256 {
          errors.push("manifest.shards: invalid package name '\{pkg}'")
        }
        check_str_pred(
          dig,
          is_re_sha256,
          "^sha256:[0-9a-f]{64}$",
          "manifest.shards[\{pkg}]",
          errors,
        )
      })
    _ => errors.push("manifest.shards: expected object")
  }
  match map.get("knowledge_layer") {
    Some(Null) => ()
    Some(v) =>
      check_str_pred(
        v,
        is_re_sha256,
        "^sha256:[0-9a-f]{64}$",
        "manifest.knowledge_layer",
        errors,
      )
    None => ()
  }
  match map.get("manifest_digest") {
    Some(v) =>
      check_str_pred(
        v,
        is_re_man,
        "^man:sha256:[0-9a-f]{64}$",
        "manifest.manifest_digest",
        errors,
      )
    None => ()
  }
  match map.get("parent_revision") {
    Some(Null) | None => ()
    Some(v) =>
      check_str_pred(
        v,
        is_re_rev,
        "^rev:[0-9a-f]{7,64}$",
        "manifest.parent_revision",
        errors,
      )
  }
  match map.get("signature") {
    Some(sig) => {
      let sreq = ["algorithm", "key_id", "signature_hex"]
      match check_obj_keys(sig, sreq, sreq, "manifest.signature", errors) {
        Some(sm) => {
          match sm.get("algorithm") {
            Some(String("hmac-sha256")) | Some(String("ed25519")) => ()
            _ => errors.push("manifest.signature.algorithm: invalid algorithm")
          }
          match sm.get("key_id") {
            Some(v) => {
              let _ = check_str_bounds(v, 1, 128, "manifest.signature.key_id", errors)
            }
            None => ()
          }
          match sm.get("signature_hex") {
            Some(v) =>
              check_str_pred(
                v,
                is_re_sig_hex,
                "^[0-9a-f]{64,128}$",
                "manifest.signature.signature_hex",
                errors,
              )
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }
  match map.get("overlay") {
    Some(ov) => {
      let oreq = ["candidate_id", "base_manifest_digest", "expires_at_unix_s"]
      match check_obj_keys(ov, oreq, oreq, "manifest.overlay", errors) {
        Some(om) => {
          match om.get("candidate_id") {
            Some(v) =>
              check_str_pred(
                v,
                is_re_cand,
                "^cand:[A-Za-z0-9_.:-]+$",
                "manifest.overlay.candidate_id",
                errors,
              )
            None => ()
          }
          match om.get("base_manifest_digest") {
            Some(v) =>
              check_str_pred(
                v,
                is_re_man,
                "^man:sha256:[0-9a-f]{64}$",
                "manifest.overlay.base_manifest_digest",
                errors,
              )
            None => ()
          }
          match om.get("expires_at_unix_s") {
            Some(v) => check_int_min(v, 0L, "manifest.overlay.expires_at_unix_s", errors)
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }
  format_schema_errors("moonbit-graph-manifest/1", errors)
}

///|
fn check_authoritative_entry(
  item : Json,
  path : String,
  errors : Array[String],
) -> Unit {
  let req = ["definition", "signature"]
  let allowed = [
    "definition", "signature", "interface_digest", "body_digest", "body",
    "file_path", "provenance", "depth",
  ]
  match check_obj_keys(item, req, allowed, path, errors) {
    Some(m) => {
      match m.get("definition") {
        Some(v) => check_str_pred(v, is_re_def, "LogicalDefId", "\{path}.definition", errors)
        None => ()
      }
      match m.get("signature") {
        Some(v) => {
          let _ = check_str_bounds(v, 1, 8192, "\{path}.signature", errors)
        }
        None => ()
      }
      match m.get("interface_digest") {
        Some(v) => check_str_pred(v, is_re_if, "^if:sha256:[0-9a-f]{64}$", "\{path}.interface_digest", errors)
        None => ()
      }
      match m.get("body_digest") {
        Some(v) => check_str_pred(v, is_re_body, "^body:sha256:[0-9a-f]{64}$", "\{path}.body_digest", errors)
        None => ()
      }
      match m.get("body") {
        Some(v) => {
          let _ = check_str_bounds(v, 0, 65536, "\{path}.body", errors)
        }
        None => ()
      }
      match m.get("file_path") {
        Some(v) => {
          let _ = check_str_bounds(v, 0, 1024, "\{path}.file_path", errors)
        }
        None => ()
      }
      match m.get("provenance") {
        Some(String(p)) =>
          if !is_valid_provenance(p) {
            errors.push("\{path}.provenance: invalid provenance '\{p}'")
          }
        Some(_) => errors.push("\{path}.provenance: expected string")
        None => ()
      }
      match m.get("depth") {
        Some(v) => check_int_min(v, 0L, "\{path}.depth", errors)
        None => ()
      }
    }
    None => ()
  }
}

///|
/// Validate `moonbit-context-pack/1` against `schemas/moonbit-context-pack.v1.schema.json`.
pub fn validate_context_pack_schema(doc : Json) -> Result[Unit, String] {
  let errors : Array[String] = []
  let req = [
    "schema", "pack_id", "revision", "toolchain_digest", "task", "shared_prefix",
    "authoritative", "dependencies", "dependents", "tests", "obligations",
    "knowledge", "excluded", "unsupported", "flagged", "expansion_handles",
    "limits",
  ]
  let map = match check_obj_keys(doc, req, req, "context_pack", errors) {
    Some(m) => m
    None => return format_schema_errors("moonbit-context-pack/1", errors)
  }

  match map.get("schema") {
    Some(String("moonbit-context-pack/1")) => ()
    _ => errors.push("context_pack.schema: expected 'moonbit-context-pack/1'")
  }
  match map.get("pack_id") {
    Some(v) => check_str_pred(v, is_re_ctx, "^ctx:sha256:[0-9a-f]{64}$", "context_pack.pack_id", errors)
    None => ()
  }
  match map.get("revision") {
    Some(v) => check_str_pred(v, is_re_rev, "^rev:[0-9a-f]{7,64}$", "context_pack.revision", errors)
    None => ()
  }
  match map.get("toolchain_digest") {
    Some(v) => check_str_pred(v, is_re_tc, "^tc:sha256:[0-9a-f]{64}$", "context_pack.toolchain_digest", errors)
    None => ()
  }

  // task
  match map.get("task") {
    Some(t) =>
      match check_obj_keys(t, ["kind", "target"], ["kind", "target", "summary"], "context_pack.task", errors) {
        Some(tm) => {
          match tm.get("kind") {
            Some(v) => {
              let _ = check_str_bounds(v, 1, 128, "context_pack.task.kind", errors)
            }
            None => ()
          }
          match tm.get("target") {
            Some(v) => {
              let _ = check_str_bounds(v, 1, 512, "context_pack.task.target", errors)
            }
            None => ()
          }
          match tm.get("summary") {
            Some(v) => {
              let _ = check_str_bounds(v, 0, 1024, "context_pack.task.summary", errors)
            }
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }

  // shared_prefix
  match map.get("shared_prefix") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let p = "context_pack.shared_prefix[\{i}]"
        match items[i] {
          String(s) =>
            if s.length() > 8192 {
              errors.push("\{p}: string exceeds maxLength 8192")
            }
          Object(_) => {
            let preq = ["kind", "digest", "content"]
            match check_obj_keys(items[i], preq, preq, p, errors) {
              Some(pm) => {
                match pm.get("kind") {
                  Some(v) => {
                    let _ = check_str_bounds(v, 1, 128, "\{p}.kind", errors)
                  }
                  None => ()
                }
                match pm.get("digest") {
                  Some(v) => check_str_pred(v, is_re_prefix_digest, "^(tc:|if:|man:)?sha256:[0-9a-f]{64}$", "\{p}.digest", errors)
                  None => ()
                }
                match pm.get("content") {
                  Some(v) => {
                    let _ = check_str_bounds(v, 0, 65536, "\{p}.content", errors)
                  }
                  None => ()
                }
              }
              None => ()
            }
          }
          _ => errors.push("\{p}: expected string or PrefixItem object")
        }
      }
    _ => errors.push("context_pack.shared_prefix: expected array")
  }

  // authoritative, dependencies, dependents
  for sec in ["authoritative", "dependencies", "dependents"] {
    match map.get(sec) {
      Some(Array(items)) =>
        for i = 0; i < items.length(); i = i + 1 {
          check_authoritative_entry(items[i], "context_pack.\{sec}[\{i}]", errors)
        }
      _ => errors.push("context_pack.\{sec}: expected array")
    }
  }

  // tests
  match map.get("tests") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let p = "context_pack.tests[\{i}]"
        match check_obj_keys(items[i], ["test_id", "file_path"], ["test_id", "file_path", "summary", "protected"], p, errors) {
          Some(tm) => {
            match tm.get("test_id") {
              Some(v) => {
                let _ = check_str_bounds(v, 1, 256, "\{p}.test_id", errors)
              }
              None => ()
            }
            match tm.get("file_path") {
              Some(v) => {
                let _ = check_str_bounds(v, 1, 1024, "\{p}.file_path", errors)
              }
              None => ()
            }
            match tm.get("summary") {
              Some(v) => {
                let _ = check_str_bounds(v, 0, 2048, "\{p}.summary", errors)
              }
              None => ()
            }
            match tm.get("protected") {
              Some(v) => {
                let _ = check_bool(v, "\{p}.protected", errors)
              }
              None => ()
            }
          }
          None => ()
        }
      }
    _ => errors.push("context_pack.tests: expected array")
  }

  // obligations
  match map.get("obligations") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let p = "context_pack.obligations[\{i}]"
        let oreq = ["obligation_id", "kind", "protected"]
        let oall = ["obligation_id", "kind", "protected", "specification_digest", "latest_status"]
        match check_obj_keys(items[i], oreq, oall, p, errors) {
          Some(om) => {
            match om.get("obligation_id") {
              Some(v) => {
                let _ = check_str_bounds(v, 1, 256, "\{p}.obligation_id", errors)
              }
              None => ()
            }
            match om.get("kind") {
              Some(v) => {
                let _ = check_str_bounds(v, 1, 64, "\{p}.kind", errors)
              }
              None => ()
            }
            match om.get("protected") {
              Some(v) => {
                let _ = check_bool(v, "\{p}.protected", errors)
              }
              None => ()
            }
            match om.get("specification_digest") {
              Some(v) => check_str_pred(v, is_re_spec, "^(spec:)?sha256:[0-9a-f]{64}$", "\{p}.specification_digest", errors)
              None => ()
            }
            match om.get("latest_status") {
              Some(String(st)) =>
                if !is_valid_evidence_status(st) {
                  errors.push("\{p}.latest_status: invalid status '\{st}'")
                }
              Some(_) => errors.push("\{p}.latest_status: expected string")
              None => ()
            }
          }
          None => ()
        }
      }
    _ => errors.push("context_pack.obligations: expected array")
  }

  // knowledge
  match map.get("knowledge") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let p = "context_pack.knowledge[\{i}]"
        let kreq = ["source_hash", "provenance", "untrusted", "content"]
        let kall = ["source_hash", "path", "linked_definition", "provenance", "untrusted", "content"]
        match check_obj_keys(items[i], kreq, kall, p, errors) {
          Some(km) => {
            match km.get("source_hash") {
              Some(v) => check_str_pred(v, is_re_doc, "^(doc:)?sha256:[0-9a-f]{64}$", "\{p}.source_hash", errors)
              None => ()
            }
            match km.get("path") {
              Some(v) => {
                let _ = check_str_bounds(v, 0, 1024, "\{p}.path", errors)
              }
              None => ()
            }
            match km.get("linked_definition") {
              Some(v) => check_str_pred(v, is_re_def, "LogicalDefId", "\{p}.linked_definition", errors)
              None => ()
            }
            match km.get("provenance") {
              Some(String("human_asserted")) | Some(String("llm_inferred")) => ()
              _ => errors.push("\{p}.provenance: expected 'human_asserted' or 'llm_inferred'")
            }
            match km.get("untrusted") {
              Some(True) => ()
              _ => errors.push("\{p}.untrusted: must be true")
            }
            match km.get("content") {
              Some(v) => {
                let _ = check_str_bounds(v, 0, 16384, "\{p}.content", errors)
              }
              None => ()
            }
          }
          None => ()
        }
      }
    _ => errors.push("context_pack.knowledge: expected array")
  }

  // excluded & unsupported
  for sec in ["excluded", "unsupported"] {
    match map.get(sec) {
      Some(Array(items)) =>
        for i = 0; i < items.length(); i = i + 1 {
          let p = "context_pack.\{sec}[\{i}]"
          match check_obj_keys(items[i], ["target", "reason"], ["target", "reason", "expansion_handle"], p, errors) {
            Some(gm) => {
              match gm.get("target") {
                Some(v) => {
                  let _ = check_str_bounds(v, 1, 512, "\{p}.target", errors)
                }
                None => ()
              }
              match gm.get("reason") {
                Some(v) => {
                  let _ = check_str_bounds(v, 1, 512, "\{p}.reason", errors)
                }
                None => ()
              }
              match gm.get("expansion_handle") {
                Some(v) => {
                  let _ = check_str_bounds(v, 0, 256, "\{p}.expansion_handle", errors)
                }
                None => ()
              }
            }
            None => ()
          }
        }
      _ => errors.push("context_pack.\{sec}: expected array")
    }
  }

  // flagged
  match map.get("flagged") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let p = "context_pack.flagged[\{i}]"
        let freq = ["source", "category", "action_taken", "grants_permissions"]
        let fall = ["source", "category", "action_taken", "grants_permissions", "snippet_digest"]
        match check_obj_keys(items[i], freq, fall, p, errors) {
          Some(fm) => {
            match fm.get("source") {
              Some(v) => {
                let _ = check_str_bounds(v, 1, 512, "\{p}.source", errors)
              }
              None => ()
            }
            match fm.get("category") {
              Some(String(c)) =>
                if !is_in_list(c, ["prompt_injection", "secret_redacted", "untrusted_directive"]) {
                  errors.push("\{p}.category: invalid category '\{c}'")
                }
              _ => errors.push("\{p}.category: expected string")
            }
            match fm.get("action_taken") {
              Some(String(a)) =>
                if !is_in_list(a, ["quarantined_data_only", "redacted", "dropped"]) {
                  errors.push("\{p}.action_taken: invalid action_taken '\{a}'")
                }
              _ => errors.push("\{p}.action_taken: expected string")
            }
            match fm.get("grants_permissions") {
              Some(False) => ()
              _ => errors.push("\{p}.grants_permissions: must be false")
            }
            match fm.get("snippet_digest") {
              Some(v) => check_str_pred(v, is_re_sha256, "^sha256:[0-9a-f]{64}$", "\{p}.snippet_digest", errors)
              None => ()
            }
          }
          None => ()
        }
      }
    _ => errors.push("context_pack.flagged: expected array")
  }

  // expansion_handles
  match map.get("expansion_handles") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let p = "context_pack.expansion_handles[\{i}]"
        match check_obj_keys(items[i], ["handle", "kind", "target"], ["handle", "kind", "target", "estimated_tokens"], p, errors) {
          Some(em) => {
            match em.get("handle") {
              Some(v) => check_str_pred(v, is_re_exp_handle, "^exp:[A-Za-z0-9_.:-]+$", "\{p}.handle", errors)
              None => ()
            }
            match em.get("kind") {
              Some(String(k)) =>
                if !is_in_list(k, ["body", "dependencies", "dependents", "tests", "obligations", "neighborhood"]) {
                  errors.push("\{p}.kind: invalid kind '\{k}'")
                }
              _ => errors.push("\{p}.kind: expected string")
            }
            match em.get("target") {
              Some(v) => {
                let _ = check_str_bounds(v, 1, 512, "\{p}.target", errors)
              }
              None => ()
            }
            match em.get("estimated_tokens") {
              Some(v) => check_int_min(v, 0L, "\{p}.estimated_tokens", errors)
              None => ()
            }
          }
          None => ()
        }
      }
    _ => errors.push("context_pack.expansion_handles: expected array")
  }

  // limits
  match map.get("limits") {
    Some(lim) =>
      match check_obj_keys(lim, ["max_depth", "max_entities", "token_budget"], ["max_depth", "max_entities", "token_budget", "estimated_tokens"], "context_pack.limits", errors) {
        Some(lm) => {
          match lm.get("max_depth") {
            Some(v) => check_int_min(v, 0L, "context_pack.limits.max_depth", errors)
            None => ()
          }
          match lm.get("max_entities") {
            Some(v) => check_int_min(v, 1L, "context_pack.limits.max_entities", errors)
            None => ()
          }
          match lm.get("token_budget") {
            Some(v) => check_int_min(v, 1L, "context_pack.limits.token_budget", errors)
            None => ()
          }
          match lm.get("estimated_tokens") {
            Some(v) => check_int_min(v, 0L, "context_pack.limits.estimated_tokens", errors)
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }

  format_schema_errors("moonbit-context-pack/1", errors)
}

///|
/// Validate `moonbit-evidence/1` against `schemas/moonbit-evidence.v1.schema.json`.
pub fn validate_evidence_schema(doc : Json) -> Result[Unit, String] {
  let errors : Array[String] = []
  let req = [
    "schema", "evidence_id", "subject", "claim", "method", "toolchain_digest",
    "limits", "assumptions", "result", "receipt_digest",
  ]
  let allowed = [
    "schema", "evidence_id", "subject", "claim", "method", "toolchain_digest",
    "limits", "assumptions", "result", "receipt_digest", "cache_key",
    "cacheable", "superseded", "superseded_by", "sarif_digest", "attestation",
  ]
  let map = match check_obj_keys(doc, req, allowed, "evidence", errors) {
    Some(m) => m
    None => return format_schema_errors("moonbit-evidence/1", errors)
  }

  match map.get("schema") {
    Some(String("moonbit-evidence/1")) => ()
    _ => errors.push("evidence.schema: expected 'moonbit-evidence/1'")
  }
  match map.get("evidence_id") {
    Some(v) => check_str_pred(v, is_re_ev, "^ev:sha256:[0-9a-f]{64}$", "evidence.evidence_id", errors)
    None => ()
  }
  match map.get("toolchain_digest") {
    Some(v) => check_str_pred(v, is_re_tc, "^tc:sha256:[0-9a-f]{64}$", "evidence.toolchain_digest", errors)
    None => ()
  }
  match map.get("receipt_digest") {
    Some(v) => check_str_pred(v, is_re_sha256, "^sha256:[0-9a-f]{64}$", "evidence.receipt_digest", errors)
    None => ()
  }
  match map.get("method") {
    Some(String(m)) =>
      if !is_valid_evidence_method(m) {
        errors.push("evidence.method: invalid method '\{m}'")
      }
    _ => errors.push("evidence.method: expected string")
  }

  let mut result_str = ""
  match map.get("result") {
    Some(String(r)) => {
      result_str = r
      if !is_valid_evidence_status(r) {
        errors.push("evidence.result: invalid status '\{r}'")
      }
    }
    _ => errors.push("evidence.result: expected string")
  }

  match map.get("cacheable") {
    Some(v) =>
      match check_bool(v, "evidence.cacheable", errors) {
        Some(true) =>
          if result_str == "timeout" || result_str == "tool-error" || result_str == "cancelled" {
            errors.push("evidence.cacheable: result '\{result_str}' cannot be cacheable")
          }
        _ => ()
      }
    None => ()
  }

  // subject
  match map.get("subject") {
    Some(subj) => {
      let sreq = ["candidate", "closure_digest", "definitions"]
      match check_obj_keys(subj, sreq, sreq, "evidence.subject", errors) {
        Some(sm) => {
          match sm.get("candidate") {
            Some(v) => check_str_pred(v, is_re_cand, "^cand:[A-Za-z0-9_.:-]+$", "evidence.subject.candidate", errors)
            None => ()
          }
          match sm.get("closure_digest") {
            Some(v) => check_str_pred(v, is_re_cl, "^cl:sha256:[0-9a-f]{64}$", "evidence.subject.closure_digest", errors)
            None => ()
          }
          match sm.get("definitions") {
            Some(Array(defs)) =>
              if defs.is_empty() {
                errors.push("evidence.subject.definitions: expected non-empty array")
              } else {
                let seen : Map[String, Bool] = Map([])
                for i = 0; i < defs.length(); i = i + 1 {
                  match defs[i] {
                    String(d) => {
                      if seen.contains(d) {
                        errors.push("evidence.subject.definitions: duplicate definition '\{d}'")
                      } else {
                        seen[d] = true
                      }
                      if !is_re_def(d) {
                        errors.push("evidence.subject.definitions[\{i}]: invalid LogicalDefId '\{d}'")
                      }
                    }
                    _ => errors.push("evidence.subject.definitions[\{i}]: expected string")
                  }
                }
              }
            _ => errors.push("evidence.subject.definitions: expected non-empty array")
          }
        }
        None => ()
      }
    }
    None => ()
  }

  // claim
  match map.get("claim") {
    Some(claim) => {
      let creq = ["obligation", "specification_digest"]
      match check_obj_keys(claim, creq, creq, "evidence.claim", errors) {
        Some(cm) => {
          match cm.get("obligation") {
            Some(v) => {
              let _ = check_str_bounds(v, 1, 256, "evidence.claim.obligation", errors)
            }
            None => ()
          }
          match cm.get("specification_digest") {
            Some(v) => check_str_pred(v, is_re_spec, "^(spec:)?sha256:[0-9a-f]{64}$", "evidence.claim.specification_digest", errors)
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }

  // limits
  match map.get("limits") {
    Some(lim) =>
      match check_obj_keys(lim, ["timeout_s"], ["timeout_s", "memory_mb", "max_steps", "seed"], "evidence.limits", errors) {
        Some(lm) => {
          match lm.get("timeout_s") {
            Some(v) => check_int_min(v, 1L, "evidence.limits.timeout_s", errors)
            None => ()
          }
          match lm.get("memory_mb") {
            Some(v) => check_int_min(v, 1L, "evidence.limits.memory_mb", errors)
            None => ()
          }
          match lm.get("max_steps") {
            Some(v) => check_int_min(v, 1L, "evidence.limits.max_steps", errors)
            None => ()
          }
          match lm.get("seed") {
            Some(v) =>
              if json_as_int64(v) is None {
                errors.push("evidence.limits.seed: expected integer")
              }
            None => ()
          }
        }
        None => ()
      }
    None => ()
  }

  // assumptions
  match map.get("assumptions") {
    Some(Array(items)) =>
      for i = 0; i < items.length(); i = i + 1 {
        let _ = check_str_bounds(items[i], 1, 512, "evidence.assumptions[\{i}]", errors)
      }
    _ => errors.push("evidence.assumptions: expected array")
  }

  // optional fields
  match map.get("cache_key") {
    Some(v) => check_str_pred(v, is_re_sha256, "^sha256:[0-9a-f]{64}$", "evidence.cache_key", errors)
    None => ()
  }
  match map.get("superseded") {
    Some(v) => {
      let _ = check_bool(v, "evidence.superseded", errors)
    }
    None => ()
  }
  match map.get("superseded_by") {
    Some(Null) | None => ()
    Some(String(s)) =>
      if !is_re_ev(s) && !is_re_rev(s) {
        errors.push("evidence.superseded_by: invalid ref '\{s}'")
      }
    Some(_) => errors.push("evidence.superseded_by: expected string or null")
  }
  match map.get("sarif_digest") {
    Some(v) => check_str_pred(v, is_re_sha256, "^sha256:[0-9a-f]{64}$", "evidence.sarif_digest", errors)
    None => ()
  }
  match map.get("attestation") {
    Some(att) => {
      let areq = ["predicate_type", "builder_id", "digest"]
      let aall = ["predicate_type", "builder_id", "digest", "signature_hex"]
      match check_obj_keys(att, areq, aall, "evidence.attestation", errors) {
        Some(am) => {
          match am.get("predicate_type") {
            Some(v) => {
              let _ = check_str_bounds(v, 1, 256, "evidence.attestation.predicate_type", errors)
            }
            None => ()
          }
          match am.get("builder_id") {
            Some(v) => {
              let _ = check_str_bounds(v, 1, 256, "evidence.attestation.builder_id", errors)
            }
            None => ()
          }
          match am.get("digest") {
            Some(v) => check_str_pred(v, is_re_sha256, "^sha256:[0-9a-f]{64}$", "evidence.attestation.digest", errors)
            None => ()
          }
          match am.get("signature_hex") {
            Some(v) => check_str_pred(v, is_re_sig_hex, "^[0-9a-f]{64,128}$", "evidence.attestation.signature_hex", errors)
            None => ()
          }
        }
        None => ()
      }
    }
    None => ()
  }

  format_schema_errors("moonbit-evidence/1", errors)
}
