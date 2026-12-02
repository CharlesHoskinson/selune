///| V032-H-040: Versioned primitive-manifest schema validation, package inventory
/// ownership guard (`WD-MANIFEST-001`), and manifest-driven negative invariants
/// (`WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`, `WD-CAG-006`, retry rules, and
/// bounds-safe public types `WD-CAG-004`).

///|
#derive(Eq, Debug)
pub(all) struct ManifestFileInput {
  path : String
  content : String
}

///|
priv struct MbtNoDiscardRule {
  path_pattern : String
  call_needle : String
  label : String
}

///|
priv struct CNoDiscardRule {
  path : String
  fn_name : String
}

///|
priv struct MakefileLoopRule {
  path : String
}

///|
priv struct GuardedCFnRule {
  fn_name : String
  required : Bool
  required_ws_calls : Array[String]
  forbidden_calls : Array[String]
}

///|
priv struct CtHygieneRule {
  language : String
  path : String
  fn_name : String
  required_tokens : Array[String]
  allowlist_tokens : Array[String]
  allowlist_helper_arg : String
}

///|
priv struct RetryBoundRule {
  language : String
  path : String
  fn_name : String
  bound_tokens : Array[String]
}

///|
priv struct ParsedPrimitiveManifest {
  manifest_id : String
  owned_packages : Array[String]
  // secret_api_rules
  mbti_paths : Array[String]
  secret_handle_prefixes : Array[String]
  forbidden_return_types : Array[String]
  redacted_scalar_files : Array[String]
  redacted_scalar_types : Array[String]
  immutable_precomp_files : Array[String]
  immutable_precomp_structs : Array[String]
  immutable_precomp_element_types : Array[String]
  // error_propagation_rules
  mbt_no_discard : Array[MbtNoDiscardRule]
  c_no_discard : Array[CNoDiscardRule]
  makefile_checked_loops : Array[MakefileLoopRule]
  // workspace_residency_rules
  ws_header_path : String
  ws_slot_bytes_macro : String
  ws_min_slot_bytes : Int
  ws_source_path : String
  ws_guarded_c_fns : Array[GuardedCFnRule]
  ws_forbidden_stack_structs : Array[String]
  ws_allowed_public_arrays : Array[String]
  // ct_hygiene_rules & retry_rules
  ct_rules : Array[CtHygieneRule]
  retry_rules : Array[RetryBoundRule]
  // bounds_safe_public_types
  bounds_scan_packages : Array[String]
  ban_pub_fixed_array : Bool
  ban_unsafe_indexing : Bool
  forbidden_pub_types : Array[String]
}

///| Match a path against a simple single-`*` glob or exact relative path.
fn match_simple_path_pattern(path : String, pattern : String) -> Bool {
  let norm_p = normalize_rel_path(path)
  let norm_pat = normalize_rel_path(pattern)
  let raw = to_fixed_bytes(norm_pat)
  let mut star = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'*' {
      star = i
      break
    }
  }
  if star < 0 {
    return norm_p == norm_pat
  }
  let pre = slice_ascii(norm_pat, 0, star)
  let suf = slice_bytes_from(norm_pat, star + 1)
  norm_p.has_prefix(pre) &&
  norm_p.has_suffix(suf) &&
  norm_p.length() >= pre.length() + suf.length()
}

///|
fn is_valid_semver_ascii(s : String) -> Bool {
  let raw = to_fixed_bytes(s)
  let mut dots = 0
  let mut seg_digits = 0
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'.' {
      if seg_digits == 0 {
        return false
      }
      dots = dots + 1
      seg_digits = 0
    } else if is_ascii_digit(raw[i]) {
      seg_digits = seg_digits + 1
    } else {
      return false
    }
  }
  dots == 2 && seg_digits > 0
}

///| Parse and validate a versioned primitive manifest against `schema.json`.
fn parse_and_validate_primitive_manifest(
  input : ManifestFileInput,
) -> Result[ParsedPrimitiveManifest, String] {
  let norm_path = normalize_rel_path(input.path)
  let root = match wjson_parse(input.content) {
    Ok(v) => v
    Err(e) => return Err(norm_path + ": invalid JSON (" + e + ")")
  }
  match wjson_get_str(root, "schema_version") {
    Some("selune.primitive-manifest.v1") => ()
    _ =>
      return Err(
        norm_path +
        ": schema_version must be \"selune.primitive-manifest.v1\"",
      )
  }
  let manifest_id = match wjson_get_str(root, "manifest_id") {
    Some(s) if trim_ascii(s) != "" => s
    _ => return Err(norm_path + ": missing non-empty manifest_id")
  }
  let version = match wjson_get_str(root, "version") {
    Some(s) if is_valid_semver_ascii(s) => s
    _ => return Err(norm_path + ": version must be semver X.Y.Z")
  }
  let primitive_family = match wjson_get_str(root, "primitive_family") {
    Some(s) if s == "weierstrass-ecdsa" ||
      s == "edwards" ||
      s == "pairing" ||
      s == "lattice" ||
      s == "wasm-linear-signer" ||
      s == "multicore-verifier" ||
      s == "crypto-platform" => s
    _ => return Err(norm_path + ": invalid or missing primitive_family")
  }
  let evidence_ceiling = match wjson_get_str(root, "evidence_ceiling") {
    Some(s) if s == "L0" || s == "L1" || s == "L2" => s
    _ =>
      return Err(
        norm_path +
        ": evidence_ceiling must be L0, L1, or L2 (native ceiling <= L2)",
      )
  }
  let owned_packages = match wjson_get_str_array(root, "owned_packages") {
    Some(xs) if xs.length() > 0 => xs
    _ => return Err(norm_path + ": owned_packages must be a non-empty array")
  }
  for pkg in owned_packages {
    if !pkg.has_prefix("libs/") {
      return Err(
        norm_path + ": owned_packages entry '" + pkg + "' must start with libs/",
      )
    }
  }

  let secret_obj = match wjson_get(root, "secret_api_rules") {
    Some(o) => o
    None => return Err(norm_path + ": missing secret_api_rules object")
  }
  let mbti_paths = match wjson_get_str_array(secret_obj, "mbti_paths") {
    Some(xs) => xs
    None => return Err(norm_path + ": secret_api_rules.mbti_paths invalid")
  }
  let secret_handle_prefixes = match
    wjson_get_str_array(secret_obj, "secret_handle_prefixes") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": secret_api_rules.secret_handle_prefixes invalid",
      )
  }
  let forbidden_return_types = match
    wjson_get_str_array(secret_obj, "forbidden_return_types") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": secret_api_rules.forbidden_return_types invalid",
      )
  }
  let redacted_scalar_files = match
    wjson_get_str_array(secret_obj, "redacted_scalar_files") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": secret_api_rules.redacted_scalar_files invalid",
      )
  }
  let redacted_scalar_types = match
    wjson_get_str_array(secret_obj, "redacted_scalar_types") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": secret_api_rules.redacted_scalar_types invalid",
      )
  }
  let immutable_precomp_files = match
    wjson_get_str_array(secret_obj, "immutable_precomp_files") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": secret_api_rules.immutable_precomp_files invalid",
      )
  }
  let immutable_precomp_structs = match
    wjson_get_str_array(secret_obj, "immutable_precomp_structs") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": secret_api_rules.immutable_precomp_structs invalid",
      )
  }
  let immutable_precomp_element_types = match
    wjson_get_str_array(secret_obj, "immutable_precomp_element_types") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path +
        ": secret_api_rules.immutable_precomp_element_types invalid",
      )
  }

  let err_obj = match wjson_get(root, "error_propagation_rules") {
    Some(o) => o
    None => return Err(norm_path + ": missing error_propagation_rules object")
  }
  let mbt_no_discard : Array[MbtNoDiscardRule] = []
  match wjson_get(err_obj, "mbt_no_discard") {
    Some(JArr(items)) =>
      for it in items {
        let pp = match wjson_get_str(it, "path_pattern") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid mbt_no_discard.path_pattern")
        }
        let cn = match wjson_get_str(it, "call_needle") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid mbt_no_discard.call_needle")
        }
        let lb = match wjson_get_str(it, "label") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid mbt_no_discard.label")
        }
        mbt_no_discard.push({ path_pattern: pp, call_needle: cn, label: lb })
      }
    _ =>
      return Err(norm_path + ": error_propagation_rules.mbt_no_discard invalid")
  }
  let c_no_discard : Array[CNoDiscardRule] = []
  match wjson_get(err_obj, "c_no_discard") {
    Some(JArr(items)) =>
      for it in items {
        let p = match wjson_get_str(it, "path") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid c_no_discard.path")
        }
        let fn_n = match wjson_get_str(it, "fn_name") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid c_no_discard.fn_name")
        }
        c_no_discard.push({ path: p, fn_name: fn_n })
      }
    _ => return Err(norm_path + ": error_propagation_rules.c_no_discard invalid")
  }
  let makefile_checked_loops : Array[MakefileLoopRule] = []
  match wjson_get(err_obj, "makefile_checked_loops") {
    Some(JArr(items)) =>
      for it in items {
        let p = match wjson_get_str(it, "path") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid makefile_checked_loops.path")
        }
        let _ = match wjson_get_str(it, "target_prefix") {
          Some(s) if s != "" => s
          _ =>
            return Err(
              norm_path + ": invalid makefile_checked_loops.target_prefix",
            )
        }
        makefile_checked_loops.push({ path: p })
      }
    _ =>
      return Err(
        norm_path + ": error_propagation_rules.makefile_checked_loops invalid",
      )
  }

  let ws_obj = match wjson_get(root, "workspace_residency_rules") {
    Some(o) => o
    None => return Err(norm_path + ": missing workspace_residency_rules object")
  }
  let ws_header_path = match wjson_get_str(ws_obj, "header_path") {
    Some(s) => s
    None =>
      return Err(norm_path + ": workspace_residency_rules.header_path invalid")
  }
  let ws_slot_bytes_macro = match wjson_get_str(ws_obj, "slot_bytes_macro") {
    Some(s) => s
    None =>
      return Err(
        norm_path + ": workspace_residency_rules.slot_bytes_macro invalid",
      )
  }
  let ws_min_slot_bytes = match wjson_get_int(ws_obj, "min_slot_bytes") {
    Some(n) if n >= 0 => n
    _ =>
      return Err(
        norm_path + ": workspace_residency_rules.min_slot_bytes invalid",
      )
  }
  let ws_source_path = match wjson_get_str(ws_obj, "source_path") {
    Some(s) => s
    None =>
      return Err(norm_path + ": workspace_residency_rules.source_path invalid")
  }
  let ws_guarded_c_fns : Array[GuardedCFnRule] = []
  match wjson_get(ws_obj, "guarded_c_fns") {
    Some(JArr(items)) =>
      for it in items {
        let fn_n = match wjson_get_str(it, "fn_name") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid guarded_c_fns.fn_name")
        }
        let req = match wjson_get_bool(it, "required") {
          Some(b) => b
          None => return Err(norm_path + ": invalid guarded_c_fns.required")
        }
        let req_ws = match wjson_get_str_array(it, "required_ws_calls") {
          Some(xs) => xs
          None =>
            return Err(norm_path + ": invalid guarded_c_fns.required_ws_calls")
        }
        let forb = match wjson_get_str_array(it, "forbidden_calls") {
          Some(xs) => xs
          None =>
            return Err(norm_path + ": invalid guarded_c_fns.forbidden_calls")
        }
        ws_guarded_c_fns.push({
          fn_name: fn_n,
          required: req,
          required_ws_calls: req_ws,
          forbidden_calls: forb,
        })
      }
    _ =>
      return Err(
        norm_path + ": workspace_residency_rules.guarded_c_fns invalid",
      )
  }
  let ws_forbidden_stack_structs = match
    wjson_get_str_array(ws_obj, "forbidden_stack_structs") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path +
        ": workspace_residency_rules.forbidden_stack_structs invalid",
      )
  }
  let ws_allowed_public_arrays = match
    wjson_get_str_array(ws_obj, "allowed_public_arrays") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": workspace_residency_rules.allowed_public_arrays invalid",
      )
  }

  let ct_rules : Array[CtHygieneRule] = []
  match wjson_get(root, "ct_hygiene_rules") {
    Some(JArr(items)) =>
      for it in items {
        let lang = match wjson_get_str(it, "language") {
          Some(s) if s == "c11" || s == "moonbit" => s
          _ => return Err(norm_path + ": invalid ct_hygiene_rules.language")
        }
        let p = match wjson_get_str(it, "path") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid ct_hygiene_rules.path")
        }
        let fn_n = match wjson_get_str(it, "fn_name") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid ct_hygiene_rules.fn_name")
        }
        let req_toks = match wjson_get_str_array(it, "required_tokens") {
          Some(xs) => xs
          None =>
            return Err(norm_path + ": invalid ct_hygiene_rules.required_tokens")
        }
        let allow_toks = match wjson_get_str_array(it, "allowlist_tokens") {
          Some(xs) => xs
          None =>
            return Err(
              norm_path + ": invalid ct_hygiene_rules.allowlist_tokens",
            )
        }
        let helper_arg = match wjson_get_str(it, "allowlist_helper_arg") {
          Some(s) => s
          None =>
            return Err(
              norm_path + ": invalid ct_hygiene_rules.allowlist_helper_arg",
            )
        }
        ct_rules.push({
          language: lang,
          path: p,
          fn_name: fn_n,
          required_tokens: req_toks,
          allowlist_tokens: allow_toks,
          allowlist_helper_arg: helper_arg,
        })
      }
    _ => return Err(norm_path + ": missing or invalid ct_hygiene_rules array")
  }

  let retry_rules : Array[RetryBoundRule] = []
  match wjson_get(root, "retry_rules") {
    Some(JArr(items)) =>
      for it in items {
        let lang = match wjson_get_str(it, "language") {
          Some(s) if s == "c11" || s == "moonbit" => s
          _ => return Err(norm_path + ": invalid retry_rules.language")
        }
        let p = match wjson_get_str(it, "path") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid retry_rules.path")
        }
        let fn_n = match wjson_get_str(it, "fn_name") {
          Some(s) if s != "" => s
          _ => return Err(norm_path + ": invalid retry_rules.fn_name")
        }
        let bt = match wjson_get_str_array(it, "bound_tokens") {
          Some(xs) if xs.length() > 0 => xs
          _ => return Err(norm_path + ": invalid retry_rules.bound_tokens")
        }
        retry_rules.push({
          language: lang,
          path: p,
          fn_name: fn_n,
          bound_tokens: bt,
        })
      }
    _ => return Err(norm_path + ": missing or invalid retry_rules array")
  }

  let bounds_obj = match wjson_get(root, "bounds_safe_public_types") {
    Some(o) => o
    None => return Err(norm_path + ": missing bounds_safe_public_types object")
  }
  let bounds_scan_packages = match
    wjson_get_str_array(bounds_obj, "scan_packages") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": bounds_safe_public_types.scan_packages invalid",
      )
  }
  let ban_pub_fixed_array = match
    wjson_get_bool(bounds_obj, "ban_pub_fixed_array") {
    Some(b) => b
    None =>
      return Err(
        norm_path + ": bounds_safe_public_types.ban_pub_fixed_array invalid",
      )
  }
  let ban_unsafe_indexing = match
    wjson_get_bool(bounds_obj, "ban_unsafe_indexing") {
    Some(b) => b
    None =>
      return Err(
        norm_path + ": bounds_safe_public_types.ban_unsafe_indexing invalid",
      )
  }
  let forbidden_pub_types = match
    wjson_get_str_array(bounds_obj, "forbidden_pub_types") {
    Some(xs) => xs
    None =>
      return Err(
        norm_path + ": bounds_safe_public_types.forbidden_pub_types invalid",
      )
  }

  let _ = (version, primitive_family, evidence_ceiling)
  Ok({
    manifest_id,
    owned_packages,
    mbti_paths,
    secret_handle_prefixes,
    forbidden_return_types,
    redacted_scalar_files,
    redacted_scalar_types,
    immutable_precomp_files,
    immutable_precomp_structs,
    immutable_precomp_element_types,
    mbt_no_discard,
    c_no_discard,
    makefile_checked_loops,
    ws_header_path,
    ws_slot_bytes_macro,
    ws_min_slot_bytes,
    ws_source_path,
    ws_guarded_c_fns,
    ws_forbidden_stack_structs,
    ws_allowed_public_arrays,
    ct_rules,
    retry_rules,
    bounds_scan_packages,
    ban_pub_fixed_array,
    ban_unsafe_indexing,
    forbidden_pub_types,
  })
}

///| Check whether a string contains any identifier matching one of `prefixes`.
fn has_ident_with_any_prefix(s : String, prefixes : Array[String]) -> Bool {
  let raw = to_fixed_bytes(s)
  let len = raw.length()
  let mut i = 0
  while i < len {
    if is_word_byte(raw[i]) && !is_ascii_digit(raw[i]) {
      let start = i
      while i < len && is_word_byte(raw[i]) {
        i = i + 1
      }
      let ident = slice_ascii(s, start, i)
      for pref in prefixes {
        if ident == pref || ident.has_prefix(pref) {
          return true
        }
      }
    } else {
      i = i + 1
    }
  }
  false
}

///| Parameterized `.mbti` secret-handle escape check (handles `-> Bytes` / `-> String`).
fn mbti_line_leaks_secret_by_manifest(
  line : String,
  handle_prefixes : Array[String],
  forbidden_returns : Array[String],
) -> Bool {
  let t = trim_ascii(line)
  if !t.has_prefix("pub fn ") {
    return false
  }
  let raw = to_fixed_bytes(t)
  let len = raw.length()
  let mut arrow = -1
  let mut paren = 0
  for i = 0; i + 1 < len; i = i + 1 {
    if raw[i] == b'(' {
      paren = paren + 1
    } else if raw[i] == b')' && paren > 0 {
      paren = paren - 1
    } else if paren == 0 && raw[i] == b'-' && raw[i + 1] == b'>' {
      arrow = i
    }
  }
  if arrow < 0 {
    return false
  }
  let lhs = slice_ascii(t, 0, arrow)
  let rhs = trim_ascii(slice_bytes_from(t, arrow + 2))
  if !has_ident_with_any_prefix(lhs, handle_prefixes) {
    return false
  }
  for ret_ty in forbidden_returns {
    if code_has_word(rhs, ret_ty) {
      return true
    }
  }
  false
}

///| Check whether a string is in an array of strings.
fn str_array_contains(xs : Array[String], needle : String) -> Bool {
  for x in xs {
    if x == needle {
      return true
    }
  }
  false
}

///| Parameterized stack-escape scanner for manifest-declared guarded C functions.
fn scan_c_workspace_fn_by_manifest(
  fn_name : String,
  body : String,
  forbidden_structs : Array[String],
  allowed_public_arrays : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  let raw = to_fixed_bytes(body)
  let len = raw.length()
  let mut stmt_start = 0
  let mut brace_init_depth = 0
  let mut paren_depth = 0

  for i = 0; i <= len; i = i + 1 {
    let at_end = i == len
    if !at_end {
      let b = raw[i]
      if b == b'(' {
        paren_depth = paren_depth + 1
        continue
      }
      if b == b')' && paren_depth > 0 {
        paren_depth = paren_depth - 1
        continue
      }
      if b == b'{' {
        if brace_init_depth > 0 {
          brace_init_depth = brace_init_depth + 1
          continue
        }
        let mut prev_pos = i - 1
        while prev_pos >= stmt_start && is_ascii_ws_byte(raw[prev_pos]) {
          prev_pos = prev_pos - 1
        }
        if prev_pos >= stmt_start && raw[prev_pos] == b'=' {
          brace_init_depth = 1
          continue
        }
        stmt_start = i + 1
        continue
      }
      if b == b'}' {
        if brace_init_depth > 0 {
          brace_init_depth = brace_init_depth - 1
          continue
        }
        stmt_start = i + 1
        continue
      }
      if b != b';' || paren_depth > 0 || brace_init_depth > 0 {
        continue
      }
    }
    let stmt = trim_ascii(slice_ascii(body, stmt_start, i))
    stmt_start = i + 1
    if stmt == "" || stmt.has_prefix("#") {
      continue
    }
    let clean_stmt = strip_c_decl_qualifiers(stmt)
    let first = first_ws_token(clean_stmt)
    if str_array_contains(forbidden_structs, first) {
      let rest = trim_ascii(slice_bytes_from(clean_stmt, first.length()))
      if rest != "" && !rest.has_prefix("*") {
        out.push(
          fn_name +
          " declares stack workspace struct '" +
          first +
          "' instead of mlocked workspace pointer",
        )
      }
      continue
    }
    if first == "uint8_t" ||
      first == "uint16_t" ||
      first == "uint32_t" ||
      first == "uint64_t" ||
      first == "int32_t" ||
      first == "int64_t" {
      let rest = trim_ascii(slice_bytes_from(clean_stmt, first.length()))
      let rb = to_fixed_bytes(rest)
      let rlen = rb.length()
      let mut d_start = 0
      let mut pd = 0
      let mut bd = 0
      for k = 0; k <= rlen; k = k + 1 {
        let d_end = k == rlen
        if !d_end {
          if rb[k] == b'(' {
            pd = pd + 1
            continue
          }
          if rb[k] == b')' && pd > 0 {
            pd = pd - 1
            continue
          }
          if rb[k] == b'{' {
            bd = bd + 1
            continue
          }
          if rb[k] == b'}' && bd > 0 {
            bd = bd - 1
            continue
          }
          if rb[k] != b',' || pd > 0 || bd > 0 {
            continue
          }
        }
        let decl = trim_ascii(slice_ascii(rest, d_start, k))
        d_start = k + 1
        let db = to_fixed_bytes(decl)
        let mut p = 0
        let mut is_ptr = false
        while p < db.length() {
          if db[p] == b'*' {
            is_ptr = true
            p = p + 1
          } else if is_ascii_ws_byte(db[p]) {
            p = p + 1
          } else {
            break
          }
        }
        let id_start = p
        while p < db.length() && is_word_byte(db[p]) {
          p = p + 1
        }
        if p > id_start {
          let ident = slice_ascii(decl, id_start, p)
          while p < db.length() && is_ascii_ws_byte(db[p]) {
            p = p + 1
          }
          if !is_ptr && p < db.length() && db[p] == b'[' {
            let key = first + " " + ident
            if !str_array_contains(allowed_public_arrays, key) {
              out.push(
                fn_name +
                " declares stack secret array '" +
                first +
                " " +
                ident +
                "[...]'",
              )
            }
          }
        }
      }
    }
  }
  out
}

///| Check public API bounds safety for a single MoonBit file driven by a manifest.
fn check_bounds_safe_mbt_file(
  norm : String,
  content : String,
  ban_pub_fixed_array : Bool,
  ban_unsafe_indexing : Bool,
  forbidden_pub_types : Array[String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  if ban_pub_fixed_array || ban_unsafe_indexing {
    // Reuse the core analyzer on any manifest-selected package (including non-`libs/crypto_*`
    // packages such as `libs/silverfire_mt` by mapping path through a crypto_ prefix).
    let synth_path = if norm.has_prefix("libs/crypto_") {
      norm
    } else {
      "libs/crypto_manifest_pkg/" + norm
    }
    for f in check_crypto_unsafe_api(synth_path, content) {
      findings.push({
        ..f,
        evidence: replace_ascii_substr(
          f.evidence,
          "libs/crypto_manifest_pkg/",
          "",
        ),
      })
    }
  }
  if forbidden_pub_types.length() > 0 {
    let lines = split_lines(content)
    let bad : Array[String] = []
    for idx = 0; idx < lines.length(); idx = idx + 1 {
      let clean = trim_ascii(strip_mbt_literals_and_comments(lines[idx]))
      if clean.has_prefix("pub ") || clean.has_prefix("pub(all) ") {
        for ft in forbidden_pub_types {
          if code_has_word(clean, ft) {
            bad.push(
              "line " +
              (idx + 1).to_string() +
              ": forbidden unchecked public type '" +
              ft +
              "'",
            )
          }
        }
      }
    }
    if bad.length() > 0 {
      let sb = StringBuilder()
      sb.write_string(norm)
      sb.write_string(": ")
      for i = 0; i < bad.length(); i = i + 1 {
        if i > 0 {
          sb.write_string("; ")
        }
        sb.write_string(bad[i])
      }
      findings.push({
        id: "WD-API-001",
        category: "crypto-negative-api",
        severity: Severity::High,
        title: "Forbidden unchecked public cryptographic type exposed",
        evidence: sb.to_string(),
        remediation: "Replace unchecked raw public types with bounded nominal wrapper types declared in the primitive manifest.",
      })
    }
  }
  findings
}

///| Evaluate ALL V032-H-040 manifest schema, inventory registration (`WD-MANIFEST-001`),
/// and manifest-driven negative-invariant gates (`WD-API-001`, `WD-ERR-001`,
/// `WD-ARENA-001`, `WD-CAG-006`, retry rules, and bounds-safe public types).
pub fn check_primitive_manifests_and_invariants(
  schema_exists : Bool,
  schema_content : String,
  manifests : Array[ManifestFileInput],
  crypto_packages_on_disk : Array[String],
  repo_files : Map[String, String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  if !schema_exists || !is_valid_json_object(schema_content) {
    findings.push({
      id: "WD-MANIFEST-001",
      category: "crypto-manifest",
      severity: Severity::High,
      title: "Primitive manifest schema missing or malformed",
      evidence: "docs/crypto-assurance/primitive-manifests/schema.json missing or invalid JSON object",
      remediation: "Restore valid JSON Schema at docs/crypto-assurance/primitive-manifests/schema.json.",
    })
  }
  if manifests.length() == 0 {
    findings.push({
      id: "WD-MANIFEST-001",
      category: "crypto-manifest",
      severity: Severity::High,
      title: "No versioned primitive manifests registered",
      evidence: "docs/crypto-assurance/primitive-manifests/*.json: 0 primitive manifests found",
      remediation: "Add versioned primitive manifests covering all shipped cryptographic packages.",
    })
    return findings
  }

  let parsed : Array[ParsedPrimitiveManifest] = []
  let owned_map : Map[String, String] = Map([])
  for mf in manifests {
    match parse_and_validate_primitive_manifest(mf) {
      Err(msg) =>
        findings.push({
          id: "WD-MANIFEST-001",
          category: "crypto-manifest",
          severity: Severity::High,
          title: "Primitive manifest failed schema validation",
          evidence: msg,
          remediation: "Fix the primitive manifest JSON to conform to docs/crypto-assurance/primitive-manifests/schema.json.",
        })
      Ok(pm) => {
        for pkg in pm.owned_packages {
          let norm_pkg = normalize_rel_path(pkg)
          owned_map[norm_pkg] = pm.manifest_id
        }
        parsed.push(pm)
      }
    }
  }

  // Inventory gate: every crypto package on disk MUST be registered in a manifest.
  let unregistered : Array[String] = []
  for pkg in crypto_packages_on_disk {
    let norm_pkg = normalize_rel_path(pkg)
    match owned_map.get(norm_pkg) {
      Some(_) => ()
      None => unregistered.push(norm_pkg)
    }
  }
  if unregistered.length() > 0 {
    let sb = StringBuilder()
    sb.write_string(unregistered.length().to_string())
    sb.write_string(" unregistered crypto package(s): ")
    for i = 0; i < unregistered.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(unregistered[i])
    }
    findings.push({
      id: "WD-MANIFEST-001",
      category: "crypto-manifest",
      severity: Severity::High,
      title: "Cryptographic package omitted from versioned primitive manifests",
      evidence: sb.to_string(),
      remediation: "Register every shipped libs/crypto_* and libs/silverfire_mt package in docs/crypto-assurance/primitive-manifests/*.json.",
    })
  }

  // Execute manifest-driven negative invariants for each validated manifest.
  for pm in parsed {
    // (A) WD-API-001: secret handle escapes in .mbti, scalar Debug, immutable precomp structs
    for mbti_p in pm.mbti_paths {
      let norm_p = normalize_rel_path(mbti_p)
      match repo_files.get(norm_p) {
        None => ()
        Some(src) => {
          let lines = split_lines(src)
          let viols : Array[String] = []
          for idx = 0; idx < lines.length(); idx = idx + 1 {
            let clean = strip_mbt_literals_and_comments(lines[idx])
            if mbti_line_leaks_secret_by_manifest(
              clean,
              pm.secret_handle_prefixes,
              pm.forbidden_return_types,
            ) {
              viols.push(
                "line " +
                (idx + 1).to_string() +
                ": secret handle API returns forbidden type (" +
                trim_ascii(clean) +
                ")",
              )
            }
          }
          if viols.length() > 0 {
            findings.push({
              id: "WD-API-001",
              category: "crypto-negative-api",
              severity: Severity::High,
              title: "Manifest secret-handle API escape detected (" +
              pm.manifest_id +
              ")",
              evidence: norm_p + ": " + viols[0],
              remediation: "Remove forbidden Bytes/String escape returns from guarded secret handle APIs.",
            })
          }
        }
      }
    }

    for sc_p in pm.redacted_scalar_files {
      let norm_p = normalize_rel_path(sc_p)
      match repo_files.get(norm_p) {
        None => ()
        Some(src) => {
          let lines = split_lines(src)
          let mut pending_dbg = false
          let viols : Array[String] = []
          for i = 0; i < lines.length(); i = i + 1 {
            let code = trim_ascii(strip_mbt_literals_and_comments(lines[i]))
            if code == "" {
              continue
            }
            if code.has_prefix("#") && !code_has_word(code, "struct") {
              if mbt_line_has_derive_debug(code) {
                pending_dbg = true
              }
              continue
            }
            if code_has_word(code, "struct") {
              let sname = extract_mbt_struct_name(code)
              if str_array_contains(pm.redacted_scalar_types, sname) {
                if pending_dbg || mbt_line_has_derive_debug(code) {
                  viols.push(
                    "line " +
                    (i + 1).to_string() +
                    ": " +
                    sname +
                    " uses #derive(...Debug...)",
                  )
                }
                let mut depth = 0
                let mut started = false
                let mut k = i
                while k < lines.length() {
                  let sc = trim_ascii(strip_mbt_literals_and_comments(lines[k]))
                  let sb_raw = to_fixed_bytes(sc)
                  for p = 0; p < sb_raw.length(); p = p + 1 {
                    if sb_raw[p] == b'{' {
                      depth = depth + 1
                      started = true
                    } else if sb_raw[p] == b'}' {
                      depth = depth - 1
                    }
                  }
                  if started && depth <= 0 {
                    if k > i && mbt_line_has_derive_debug(sc) {
                      viols.push(
                        "line " +
                        (k + 1).to_string() +
                        ": " +
                        sname +
                        " uses trailing derive(...Debug...)",
                      )
                    }
                    break
                  }
                  k = k + 1
                }
              }
              pending_dbg = false
              continue
            }
            pending_dbg = false
          }
          if viols.length() > 0 {
            findings.push({
              id: "WD-API-001",
              category: "crypto-negative-api",
              severity: Severity::High,
              title: "Manifest redacted-scalar Debug leak detected (" +
              pm.manifest_id +
              ")",
              evidence: norm_p + ": " + viols[0],
              remediation: "Implement manual redacted Debug for every secret scalar struct declared in the primitive manifest.",
            })
          }
        }
      }
    }

    for imp_p in pm.immutable_precomp_files {
      let norm_p = normalize_rel_path(imp_p)
      match repo_files.get(norm_p) {
        None => ()
        Some(src) => {
          let lines = split_lines(src)
          let viols : Array[String] = []
          for i = 0; i < lines.length(); i = i + 1 {
            let code = trim_ascii(strip_mbt_literals_and_comments(lines[i]))
            if code_has_word(code, "struct") {
              let sname = extract_mbt_struct_name(code)
              let compact = compact_ascii_ws(code)
              if str_array_contains(pm.immutable_precomp_structs, sname) &&
                (compact.contains("pub(all)") || code_has_word(code, "pub")) {
                let body_bytes : Array[Byte] = []
                let mut depth = 0
                let mut started = false
                let mut k = i
                while k < lines.length() {
                  let sc = strip_mbt_literals_and_comments(lines[k])
                  let raw = to_fixed_bytes(sc)
                  for p = 0; p < raw.length(); p = p + 1 {
                    let b = raw[p]
                    if !started {
                      if b == b'{' {
                        started = true
                        depth = 1
                      }
                    } else if b == b'{' {
                      depth = depth + 1
                      body_bytes.push(b)
                    } else if b == b'}' {
                      depth = depth - 1
                      if depth == 0 {
                        break
                      }
                      body_bytes.push(b)
                    } else {
                      body_bytes.push(b)
                    }
                  }
                  if started && depth == 0 {
                    break
                  }
                  if started {
                    body_bytes.push(b'\n')
                  }
                  k = k + 1
                }
                let body_str = bytes_array_to_string(body_bytes)
                for seg in split_lines(body_str) {
                  let t = trim_ascii(seg)
                  if t != "" &&
                    !t.has_prefix("priv ") &&
                    (code_has_word(t, "Array") || code_has_word(t, "FixedArray")) {
                    for elem in pm.immutable_precomp_element_types {
                      if code_has_word(t, elem) {
                        viols.push(
                          "line " +
                          (i + 1).to_string() +
                          ": public struct " +
                          sname +
                          " exposes mutable array of " +
                          elem,
                        )
                      }
                    }
                  }
                }
              }
            }
          }
          if viols.length() > 0 {
            findings.push({
              id: "WD-API-001",
              category: "crypto-negative-api",
              severity: Severity::High,
              title: "Manifest mutable precomputed-table exposure (" +
              pm.manifest_id +
              ")",
              evidence: norm_p + ": " + viols[0],
              remediation: "Keep precomputed table arrays private or immutable.",
            })
          }
        }
      }
    }

    // (B) WD-ERR-001: manifest-driven fail-closed error propagation
    for rule in pm.mbt_no_discard {
      repo_files.each(fn(fpath, fcontent) {
        let norm_p = normalize_rel_path(fpath)
        if !norm_p.has_suffix("_test.mbt") &&
          !norm_p.has_suffix("_wbtest.mbt") &&
          match_simple_path_pattern(norm_p, rule.path_pattern) {
          let lines = split_lines(fcontent)
          let clean : Array[String] = []
          for line in lines {
            clean.push(strip_mbt_literals_and_comments(line))
          }
          for i = 0; i < clean.length(); i = i + 1 {
            let nxt = if i + 1 < clean.length() { clean[i + 1] } else { "" }
            if mbt_discards_call(clean[i], nxt, rule.call_needle) {
              findings.push({
                id: "WD-ERR-001",
                category: "crypto-error-discard",
                severity: Severity::High,
                title: "Manifest error-propagation discard detected (" +
                pm.manifest_id +
                ")",
                evidence: norm_p +
                ": line " +
                (i + 1).to_string() +
                ": silent discard of " +
                rule.label,
                remediation: "Check and propagate every " +
                rule.label +
                " fail-closed.",
              })
            }
          }
        }
      })
    }

    for rule in pm.c_no_discard {
      let norm_p = normalize_rel_path(rule.path)
      match repo_files.get(norm_p) {
        None => ()
        Some(c_src) => {
          let c_lines = strip_abi_comments(c_src)
          let mut prev_nonempty = ""
          let viols : Array[String] = []
          for i = 0; i < c_lines.length(); i = i + 1 {
            let line = c_lines[i]
            let compact = compact_ascii_ws(line)
            if compact.contains("(void)" + rule.fn_name + "(") {
              viols.push(
                "line " +
                (i + 1).to_string() +
                ": discarded " +
                rule.fn_name +
                " return via (void)",
              )
            }
            if rule.fn_name == "ftruncate" &&
              (
                compact_c_has_void_cast(compact, "_tr") ||
                is_bare_unchecked_ftruncate_line(line, prev_nonempty)
              ) {
              viols.push(
                "line " +
                (i + 1).to_string() +
                ": unchecked or discarded ftruncate status",
              )
            }
            if trim_ascii(line) != "" {
              prev_nonempty = line
            }
          }
          if viols.length() > 0 {
            findings.push({
              id: "WD-ERR-001",
              category: "crypto-error-discard",
              severity: Severity::High,
              title: "Manifest C error-propagation discard detected (" +
              pm.manifest_id +
              ")",
              evidence: norm_p + ": " + viols[0],
              remediation: "Check and propagate every " +
              rule.fn_name +
              " return status fail-closed.",
            })
          }
        }
      }
    }

    for rule in pm.makefile_checked_loops {
      let norm_p = normalize_rel_path(rule.path)
      match repo_files.get(norm_p) {
        None => ()
        Some(mk_src) => {
          // Delegate to Makefile check-* recipe scanner
          for f in check_error_discard_and_shell_loops(
            "libs/crypto_jasmin/Makefile",
            mk_src,
          ) {
            findings.push({
              ..f,
              evidence: replace_ascii_substr(
                f.evidence,
                "libs/crypto_jasmin/Makefile",
                norm_p,
              ),
            })
          }
        }
      }
    }

    // (C) WD-ARENA-001: manifest-driven workspace residency
    if pm.ws_header_path != "" && pm.ws_slot_bytes_macro != "" {
      let norm_h = normalize_rel_path(pm.ws_header_path)
      match repo_files.get(norm_h) {
        None => ()
        Some(h_src) => {
          let h_lines = strip_abi_comments(h_src)
          match extract_named_uint_def(h_lines, [pm.ws_slot_bytes_macro]) {
            None =>
              findings.push({
                id: "WD-ARENA-001",
                category: "crypto-arena-hygiene",
                severity: Severity::High,
                title: "Manifest workspace scratch-slot macro missing (" +
                pm.manifest_id +
                ")",
                evidence: norm_h +
                ": missing #define " +
                pm.ws_slot_bytes_macro +
                " (>= " +
                pm.ws_min_slot_bytes.to_string() +
                "U)",
                remediation: "Define " +
                pm.ws_slot_bytes_macro +
                " >= " +
                pm.ws_min_slot_bytes.to_string() +
                "U in " +
                norm_h +
                ".",
              })
            Some(v) =>
              if v < pm.ws_min_slot_bytes.reinterpret_as_uint() {
                findings.push({
                  id: "WD-ARENA-001",
                  category: "crypto-arena-hygiene",
                  severity: Severity::High,
                  title: "Manifest workspace scratch-slot floor violated (" +
                  pm.manifest_id +
                  ")",
                  evidence: norm_h +
                  ": " +
                  pm.ws_slot_bytes_macro +
                  "=" +
                  v.to_string() +
                  "U < " +
                  pm.ws_min_slot_bytes.to_string() +
                  "U",
                  remediation: "Keep guarded workspace slot size at or above the manifest floor.",
                })
              }
          }
        }
      }
    }
    if pm.ws_source_path != "" && pm.ws_guarded_c_fns.length() > 0 {
      let norm_c = normalize_rel_path(pm.ws_source_path)
      match repo_files.get(norm_c) {
        None => ()
        Some(c_src) => {
          let c_lines = strip_abi_comments(c_src)
          let viols : Array[String] = []
          for gfn in pm.ws_guarded_c_fns {
            match extract_c_fn_body(c_lines, gfn.fn_name) {
              None =>
                if gfn.required {
                  viols.push("missing guarded function " + gfn.fn_name)
                }
              Some(body) => {
                for v in scan_c_workspace_fn_by_manifest(
                  gfn.fn_name,
                  body,
                  pm.ws_forbidden_stack_structs,
                  pm.ws_allowed_public_arrays,
                ) {
                  viols.push(v)
                }
                for req_call in gfn.required_ws_calls {
                  if !c_code_has_call(body, req_call) {
                    viols.push(
                      gfn.fn_name + " omits workspace helper " + req_call,
                    )
                  }
                }
                for bad_call in gfn.forbidden_calls {
                  if c_code_has_call(body, bad_call) {
                    viols.push(
                      gfn.fn_name +
                      " calls forbidden non-workspace helper " +
                      bad_call,
                    )
                  }
                }
              }
            }
          }
          if viols.length() > 0 {
            findings.push({
              id: "WD-ARENA-001",
              category: "crypto-arena-hygiene",
              severity: Severity::High,
              title: "Manifest secret-workspace stack-escape detected (" +
              pm.manifest_id +
              ")",
              evidence: norm_c + ": " + viols[0],
              remediation: "Keep all secret intermediates strictly inside mlocked workspace structures.",
            })
          }
        }
      }
    }

    // (D) WD-CAG-006: manifest-driven CT source hygiene (including accelerator path)
    for ctr in pm.ct_rules {
      let norm_p = normalize_rel_path(ctr.path)
      match repo_files.get(norm_p) {
        None => ()
        Some(src) => {
          let viols : Array[String] = []
          if ctr.language == "c11" {
            let c_lines = strip_abi_comments(src)
            match extract_c_fn_body(c_lines, ctr.fn_name) {
              None => viols.push("missing " + ctr.fn_name + " definition")
              Some(body) => {
                if has_c_if_valid_branch(body) {
                  viols.push(
                    ctr.fn_name +
                    " contains secret-dependent `if (valid` branch",
                  )
                }
                if has_rfc6979_post_window_tail_loop(body) {
                  viols.push(
                    ctr.fn_name +
                    " contains forbidden post-window secret-dependent tail loop",
                  )
                }
                for tok in ctr.required_tokens {
                  if !code_has_word(body, tok) && !body.contains(tok) {
                    viols.push(ctr.fn_name + " omits required token " + tok)
                  }
                }
                if ctr.allowlist_tokens.length() > 0 {
                  let mut all_inline = true
                  for atok in ctr.allowlist_tokens {
                    if !code_has_word(body, atok) {
                      all_inline = false
                    }
                  }
                  let mut helper_ok = false
                  if !all_inline && ctr.allowlist_helper_arg != "" {
                    let callees = extract_callees_with_arg(
                      body,
                      ctr.allowlist_helper_arg,
                    )
                    for callee in callees {
                      match extract_c_fn_body(c_lines, callee) {
                        Some(hbody) => {
                          let mut ok = true
                          for atok in ctr.allowlist_tokens {
                            if !code_has_word(hbody, atok) {
                              ok = false
                            }
                          }
                          if ok {
                            helper_ok = true
                            break
                          }
                        }
                        None => ()
                      }
                    }
                  }
                  if !all_inline && !helper_ok {
                    viols.push(
                      ctr.fn_name +
                      " omits supported-parameter allowlist check (" +
                      ctr.allowlist_tokens[0] +
                      ")",
                    )
                  }
                }
              }
            }
          } else {
            let mbt_lines : Array[String] = []
            for line in split_lines(src) {
              mbt_lines.push(strip_mbt_literals_and_comments(line))
            }
            match extract_mbt_fn_body(mbt_lines, ctr.fn_name) {
              None => viols.push("missing " + ctr.fn_name + " definition")
              Some(body) => {
                if has_mbt_secret_candidate_branch(body) {
                  viols.push(
                    ctr.fn_name +
                    " contains secret-candidate early branch",
                  )
                }
                if has_rfc6979_post_window_tail_loop(body) {
                  viols.push(
                    ctr.fn_name +
                    " contains forbidden post-window secret-dependent tail loop",
                  )
                }
                for tok in ctr.required_tokens {
                  if !body.contains(tok) {
                    viols.push(ctr.fn_name + " omits required token " + tok)
                  }
                }
                if ctr.allowlist_tokens.length() > 0 {
                  let mut all_inline = true
                  for atok in ctr.allowlist_tokens {
                    if !code_has_word(body, atok) {
                      all_inline = false
                    }
                  }
                  let mut helper_ok = false
                  if !all_inline && ctr.allowlist_helper_arg != "" {
                    let callees = extract_callees_with_arg(
                      body,
                      ctr.allowlist_helper_arg,
                    )
                    for callee in callees {
                      match extract_mbt_fn_body(mbt_lines, callee) {
                        Some(hbody) => {
                          let mut ok = true
                          for atok in ctr.allowlist_tokens {
                            if !code_has_word(hbody, atok) {
                              ok = false
                            }
                          }
                          if ok {
                            helper_ok = true
                            break
                          }
                        }
                        None => ()
                      }
                    }
                  }
                  if !all_inline && !helper_ok {
                    viols.push(
                      ctr.fn_name +
                      " omits supported-parameter allowlist check (" +
                      ctr.allowlist_tokens[0] +
                      ")",
                    )
                  }
                }
              }
            }
          }
          if viols.length() > 0 {
            findings.push({
              id: "WD-CAG-006",
              category: "crypto-ct-hygiene",
              severity: Severity::High,
              title: "Manifest CT source-hygiene violation (" +
              pm.manifest_id +
              ")",
              evidence: norm_p + ": " + viols[0],
              remediation: "Restore branchless fixed-window CT selection and strict curve-order allowlist validation in " +
              ctr.fn_name +
              ".",
            })
          }
        }
      }
    }

    // (E) Retry ceiling rules (`WD-CAG-006`)
    for rr in pm.retry_rules {
      let norm_p = normalize_rel_path(rr.path)
      match repo_files.get(norm_p) {
        None => ()
        Some(src) => {
          let body_opt = if rr.language == "c11" {
            extract_c_fn_body(strip_abi_comments(src), rr.fn_name)
          } else {
            let ml : Array[String] = []
            for line in split_lines(src) {
              ml.push(strip_mbt_literals_and_comments(line))
            }
            extract_mbt_fn_body(ml, rr.fn_name)
          }
          match body_opt {
            None =>
              findings.push({
                id: "WD-CAG-006",
                category: "crypto-ct-hygiene",
                severity: Severity::High,
                title: "Manifest retry-bound target function missing (" +
                pm.manifest_id +
                ")",
                evidence: norm_p + ": missing " + rr.fn_name,
                remediation: "Restore " + rr.fn_name + " with explicit bounded retry enforcement.",
              })
            Some(body) => {
              let mut missing_tok = ""
              for bt in rr.bound_tokens {
                if !code_has_word(body, bt) {
                  missing_tok = bt
                  break
                }
              }
              let has_upper_cmp = body.contains(">") || body.contains("<=")
              if missing_tok != "" || !has_upper_cmp {
                findings.push({
                  id: "WD-CAG-006",
                  category: "crypto-ct-hygiene",
                  severity: Severity::High,
                  title: "Manifest retry-ceiling guard bypassed (" +
                  pm.manifest_id +
                  ")",
                  evidence: norm_p +
                  ": " +
                  rr.fn_name +
                  " omits retry-ceiling enforcement (" +
                  (if missing_tok != "" { missing_tok } else { "upper-bound comparison" }) +
                  ")",
                  remediation: "Enforce explicit bounded retry_idx ceiling strictly before secret-domain DRBG execution.",
                })
              }
            }
          }
        }
      }
    }

    // (F) Bounds-safe public types across manifest scan_packages
    for scan_pkg in pm.bounds_scan_packages {
      let prefix = normalize_rel_path(scan_pkg) + "/"
      repo_files.each(fn(fpath, fcontent) {
        let norm_p = normalize_rel_path(fpath)
        if norm_p.has_prefix(prefix) &&
          norm_p.has_suffix(".mbt") &&
          !norm_p.has_suffix("_test.mbt") &&
          !norm_p.has_suffix("_wbtest.mbt") {
          for f in check_bounds_safe_mbt_file(
            norm_p,
            fcontent,
            pm.ban_pub_fixed_array,
            pm.ban_unsafe_indexing,
            pm.forbidden_pub_types,
          ) {
            findings.push(f)
          }
        }
      })
    }
  }
  findings
}
