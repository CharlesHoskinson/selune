///| SeluneCraft complete QA gate (`WD-SCQA-001`, HIGH):
/// Enforces that `skills/selunecraftqa/SKILL.md` is present and actively
/// registered in `skills/MANIFEST.json`, all 10 required SeluneCraft QA scripts
/// (7 core suites + `compare_golden_scenes.mjs` + `glb_59_audit.mjs` +
/// `run_selunecraftqa.mjs`) exist on disk with exact SHA-256 match against the
/// master receipt, `.github/workflows/ci.yml` executes
/// `games/selunecraft/tests/run_selunecraftqa.mjs` with `--strict-clean`, and
/// the canonical master receipt `games/selunecraft/spec/receipts/selunecraftqa-latest.json`
/// passes canonical `receiptSelfSha256` verification, unconditionally verifies
/// all 9 committed child JSON receipts under `games/selunecraft/spec/receipts/children/`
/// on disk (exact SHA-256 + pass status + agreeing `servedAppSha256` matching
/// `site/play/selunecraft_app_mbt.mjs` across all 7 browser suites), and binds
/// cleanly to all 5 live git inputs (`games/selunecraft` excluding
/// `games/selunecraft/spec/receipts/`, `site/play`, `libs/jenevelle`,
/// `site/assets`, `scripts/verify-web-v3.mjs`) on a clean working tree.

///|
pub const SCQA_SKILL_PATH : String = "skills/selunecraftqa/SKILL.md"

///|
pub const SCQA_MANIFEST_PATH : String = "skills/MANIFEST.json"

///|
pub const SCQA_CI_YML_PATH : String = ".github/workflows/ci.yml"

///|
pub const SCQA_RECEIPT_PATH : String = "games/selunecraft/spec/receipts/selunecraftqa-latest.json"

///|
pub const SCQA_RECEIPTS_DIR_PREFIX : String = "games/selunecraft/spec/receipts/"

///|
pub const SCQA_CHILDREN_DIR_PREFIX : String = "games/selunecraft/spec/receipts/children/"

///|
pub const SCQA_ORCHESTRATOR_PATH : String = "games/selunecraft/tests/run_selunecraftqa.mjs"

///|
pub const SCQA_APP_BUNDLE_PATH : String = "site/play/selunecraft_app_mbt.mjs"

///|
pub const SCQA_MIN_BLOCKS : Int = 31

///|
pub const SCQA_MIN_BIOMES : Int = 5

///|
pub const SCQA_MIN_MUTANTS : Int = 10

///|
pub const SCQA_MIN_LIVE_MUTANTS : Int = 1

///|
pub fn scqa_suite_script_map() -> Array[(String, String)] {
  [
    ("verify_web_v3", "scripts/verify-web-v3.mjs"),
    ("fault_suite_f1_f9", "games/selunecraft/tests/live_harness/fault_suite.mjs"),
    ("kernel_bypass", "games/selunecraft/tests/live_harness/test_kernel_bypass.mjs"),
    ("playtest_bot", "games/selunecraft/tests/live_harness/playtest_bot.mjs"),
    ("visual_world_suite", "games/selunecraft/tests/visual_world_suite.mjs"),
    ("block_biome_qa", "games/selunecraft/tests/block_biome_qa_suite.mjs"),
    ("visual_world_mutants", "games/selunecraft/tests/visual_world_mutants.mjs"),
    ("compare_golden_scenes", "games/selunecraft/tests/compare_golden_scenes.mjs"),
    ("glb_59_audit", "games/selunecraft/tests/glb_59_audit.mjs"),
  ]
}

///| Canonical committed child receipt path for each of the 9 suites.
pub fn scqa_suite_canonical_child_map() -> Array[(String, String)] {
  [
    ("verify_web_v3", "games/selunecraft/spec/receipts/children/verify-web-v3.json"),
    ("fault_suite_f1_f9", "games/selunecraft/spec/receipts/children/fault-suite.json"),
    ("kernel_bypass", "games/selunecraft/spec/receipts/children/kernel-bypass.json"),
    ("playtest_bot", "games/selunecraft/spec/receipts/children/playtest-bot.json"),
    ("visual_world_suite", "games/selunecraft/spec/receipts/children/visual-world.json"),
    ("block_biome_qa", "games/selunecraft/spec/receipts/children/block-biome.json"),
    ("visual_world_mutants", "games/selunecraft/spec/receipts/children/visual-world-mutants.json"),
    ("compare_golden_scenes", "games/selunecraft/spec/receipts/children/golden-parity.json"),
    ("glb_59_audit", "games/selunecraft/spec/receipts/children/glb-59-audit.json"),
  ]
}

///| The 7 browser suites that fetch `/play/selunecraft_app_mbt.mjs` and must
/// report an agreeing 64-hex `servedAppSha256` matching the live shipped bundle.
pub fn scqa_browser_suites() -> Array[String] {
  [
    "verify_web_v3",
    "fault_suite_f1_f9",
    "kernel_bypass",
    "playtest_bot",
    "visual_world_suite",
    "block_biome_qa",
    "visual_world_mutants",
  ]
}

///|
pub fn scqa_required_scripts() -> Array[String] {
  let out : Array[String] = []
  for pair in scqa_suite_script_map() {
    out.push(pair.1)
  }
  out.push(SCQA_ORCHESTRATOR_PATH)
  out
}

///|
pub fn scqa_required_suites() -> Array[String] {
  let out : Array[String] = []
  for pair in scqa_suite_script_map() {
    out.push(pair.0)
  }
  out
}

///|
pub fn scqa_required_ci_markers() -> Array[String] {
  [SCQA_ORCHESTRATOR_PATH, "--strict-clean"]
}

///|
#derive(Eq, Debug)
pub(all) struct ScqaSnapshot {
  skill_doc_exists : Bool
  skill_doc_nonempty : Bool
  manifest_exists : Bool
  manifest_content : String
  /// `(repo_relative_path, exists_on_disk, live_sha256_hex)` for all 10 QA scripts.
  required_scripts : Array[(String, Bool, String)]
  ci_yml_exists : Bool
  ci_yml_content : String
  receipt_exists : Bool
  receipt_content : String
  /// Unconditional on-disk evidence for all 9 canonical child receipts:
  /// `(suite_name, canonical_rel_path, exists_on_disk, live_sha256_hex, raw_json_content)`.
  canonical_child_receipts : Array[(String, String, Bool, String, String)]
  /// Live on-disk SHA-256 of `site/play/selunecraft_app_mbt.mjs`.
  live_app_bundle_sha256 : String
  live_games_selunecraft_tree : String
  live_site_play_tree : String
  live_libs_jenevelle_tree : String
  live_site_assets_tree : String
  live_verify_web_v3_blob : String
  dirty_scqa_paths : Array[String]
  rec_head_is_ancestor : Bool
  rec_head_games_tree : String
  diff_games_since_rec_head_ok : Bool
  diff_games_since_rec_head : Array[String]
}

///| Check whether `s` is a valid lowercase hexadecimal git object hash (40 or 64 chars).
fn is_git_object_lower_hex(s : String) -> Bool {
  let raw = to_fixed_bytes(s)
  let len = raw.length()
  if len != 40 && len != 64 {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    let b = raw[i]
    let ok = (b >= b'0' && b <= b'9') || (b >= b'a' && b <= b'f')
    if !ok {
      return false
    }
  }
  true
}

///| Check whether a relative path is safe to resolve inside the repository root.
fn is_safe_repo_rel_path(p : String) -> Bool {
  let norm = normalize_rel_path(p)
  if norm == "" || norm.has_prefix("/") || norm.contains("..") {
    return false
  }
  true
}

///| Check whether a path is a valid canonical child receipt path under
/// `games/selunecraft/spec/receipts/children/*.json`.
fn is_canonical_child_receipt_path(p : String) -> Bool {
  let norm = normalize_rel_path(p)
  is_safe_repo_rel_path(norm) &&
  norm.has_prefix(SCQA_CHILDREN_DIR_PREFIX) &&
  norm.has_suffix(".json")
}

///| Check whether `suite_name` is one of the 7 browser suites requiring `servedAppSha256`.
fn is_browser_suite(suite_name : String) -> Bool {
  for s in scqa_browser_suites() {
    if s == suite_name {
      return true
    }
  }
  false
}

///| Escape a string as a compact RFC 8259 JSON string literal matching JS `JSON.stringify`.
fn write_canonical_json_string(sb : StringBuilder, s : String) -> Unit {
  let hex = "0123456789abcdef"
  sb.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if cp == 0x08 {
      sb.write_string("\\b")
    } else if cp == 0x0C {
      sb.write_string("\\f")
    } else if cp == 0x0A {
      sb.write_string("\\n")
    } else if cp == 0x0D {
      sb.write_string("\\r")
    } else if cp == 0x09 {
      sb.write_string("\\t")
    } else if cp < 0x20 {
      sb.write_string("\\u00")
      let hi = (cp >> 4) & 0x0F
      let lo = cp & 0x0F
      sb.write_char(hex[hi].to_int().unsafe_to_char())
      sb.write_char(hex[lo].to_int().unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
}

///| True iff `a` is strictly greater than `b` in UTF-16 code-unit lexicographical
/// order (matching JavaScript `Object.keys().sort()` — never shortlex!).
fn str_lex_gt(a : String, b : String) -> Bool {
  let la = a.length()
  let lb = b.length()
  let lim = if la < lb { la } else { lb }
  for i = 0; i < lim; i = i + 1 {
    let ca = a[i]
    let cb = b[i]
    if ca != cb {
      return ca > cb
    }
  }
  la > lb
}

///| Serialize a `WJson` value to deterministic compact sorted-key canonical JSON,
/// optionally omitting `exclude_top_key` at the top-level object.
fn write_canonical_wjson(
  sb : StringBuilder,
  val : WJson,
  exclude_top_key : String,
) -> Unit {
  match val {
    JNull => sb.write_string("null")
    JBool(true) => sb.write_string("true")
    JBool(false) => sb.write_string("false")
    JNum(raw) => sb.write_string(raw)
    JStr(s) => write_canonical_json_string(sb, s)
    JArr(items) => {
      sb.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_canonical_wjson(sb, items[i], "")
      }
      sb.write_char(']')
    }
    JObj(pairs) => {
      let sorted : Array[(String, WJson)] = []
      for p in pairs {
        if exclude_top_key != "" && p.0 == exclude_top_key {
          continue
        }
        sorted.push(p)
      }
      // Deterministic insertion sort by exact UTF-16 code-unit lexicographical order
      // (matches JS `Object.keys().sort()`, independent of MoonBit `String::compare`).
      for i = 1; i < sorted.length(); i = i + 1 {
        let cur = sorted[i]
        let mut j = i - 1
        while j >= 0 && str_lex_gt(sorted[j].0, cur.0) {
          sorted[j + 1] = sorted[j]
          j = j - 1
        }
        sorted[j + 1] = cur
      }
      sb.write_char('{')
      for i = 0; i < sorted.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_canonical_json_string(sb, sorted[i].0)
        sb.write_char(':')
        write_canonical_wjson(sb, sorted[i].1, "")
      }
      sb.write_char('}')
    }
  }
}

///| Compute the deterministic canonical `receiptSelfSha256` over a parsed `WJson`
/// root object (recursively key-sorted compact JSON excluding top-level
/// `"receiptSelfSha256"`).
fn compute_scqa_self_sha256_from_wjson(root : WJson) -> String {
  let sb = StringBuilder()
  write_canonical_wjson(sb, root, "receiptSelfSha256")
  sha256_utf8_hex(sb.to_string())
}

///| Public helper computing canonical `receiptSelfSha256` for a JSON receipt string.
/// Returns empty string if `receipt_content` is not a valid JSON object.
pub fn compute_scqa_receipt_self_sha256(receipt_content : String) -> String {
  if trim_ascii(receipt_content) == "" {
    return ""
  }
  match wjson_parse(receipt_content) {
    Ok(JObj(_) as root) => compute_scqa_self_sha256_from_wjson(root)
    _ => ""
  }
}

///| Extract the optional `"gitHead"` commit SHA recorded inside the SCQA receipt JSON.
pub fn extract_scqa_receipt_git_head(receipt_content : String) -> String {
  if trim_ascii(receipt_content) == "" {
    return ""
  }
  match wjson_parse(receipt_content) {
    Ok(root) =>
      match wjson_get_str(root, "gitHead") {
        Some(h) => {
          let t = trim_ascii(h)
          if is_git_object_lower_hex(t) { t } else { "" }
        }
        None => ""
      }
    Err(_) => ""
  }
}

///| Extract `(suite_name, canonical_rel_path)` pairs for all 9 canonical child
/// receipts. Prefers `suites[k].canonicalReceiptPath` when safe under
/// `games/selunecraft/spec/receipts/children/*.json`, falling back to the
/// canonical default path so every child receipt is unconditionally probed.
pub fn extract_scqa_child_receipt_paths(
  receipt_content : String,
) -> Array[(String, String)] {
  let overrides : Map[String, String] = Map([])
  if trim_ascii(receipt_content) != "" {
    match wjson_parse(receipt_content) {
      Ok(root) =>
        match wjson_get(root, "suites") {
          Some(suites_obj) =>
            for pair in scqa_suite_canonical_child_map() {
              let suite_name = pair.0
              match wjson_get(suites_obj, suite_name) {
                Some(entry) =>
                  match wjson_get_str(entry, "canonicalReceiptPath") {
                    Some(rp) => {
                      let norm = normalize_rel_path(rp)
                      if is_canonical_child_receipt_path(norm) {
                        overrides[suite_name] = norm
                      }
                    }
                    None => ()
                  }
                None => ()
              }
            }
          None => ()
        }
      Err(_) => ()
    }
  }
  let out : Array[(String, String)] = []
  for pair in scqa_suite_canonical_child_map() {
    let resolved = match overrides.get(pair.0) {
      Some(ov) => ov
      None => pair.1
    }
    out.push((pair.0, resolved))
  }
  out
}

///| Return true when `.github/workflows/ci.yml` contains an active (non-comment)
/// command invoking `games/selunecraft/tests/run_selunecraftqa.mjs` with `--strict-clean`.
/// Supports shell line continuations (`\`) across consecutive non-comment lines.
fn ci_yml_runs_strict_master(ci_yml : String) -> Bool {
  let lines = split_lines(ci_yml)
  let logical = StringBuilder()
  let mut in_cont = false
  for raw_line in lines {
    let trimmed = trim_ascii(raw_line)
    if trimmed == "" || trimmed.has_prefix("#") {
      if in_cont {
        let cmd = logical.to_string()
        if cmd.contains(SCQA_ORCHESTRATOR_PATH) && cmd.contains("--strict-clean") {
          return true
        }
        logical.reset()
        in_cont = false
      }
      continue
    }
    if in_cont {
      logical.write_string(" ")
    }
    if trimmed.has_suffix("\\") {
      let bytes = to_fixed_bytes(trimmed)
      let keep = bytes.length() - 1
      let prefix = FixedArray::make(keep, b'\x00')
      for i = 0; i < keep; i = i + 1 {
        prefix[i] = bytes[i]
      }
      logical.write_string(@utf8.decode_lossy(Bytes::from_array(prefix[:])))
      in_cont = true
    } else {
      logical.write_string(trimmed)
      let cmd = logical.to_string()
      if cmd.contains(SCQA_ORCHESTRATOR_PATH) && cmd.contains("--strict-clean") {
        return true
      }
      logical.reset()
      in_cont = false
    }
  }
  if in_cont {
    let cmd = logical.to_string()
    if cmd.contains(SCQA_ORCHESTRATOR_PATH) && cmd.contains("--strict-clean") {
      return true
    }
  }
  false
}

///| Return true when every changed path under `games/selunecraft/` lies strictly
/// inside `games/selunecraft/spec/receipts/` (master receipt + canonical child
/// receipts under `games/selunecraft/spec/receipts/children/`).
fn only_scqa_receipt_changed_in_games(paths : Array[String]) -> Bool {
  let mut saw_any = false
  for raw_p in paths {
    let p = normalize_rel_path(raw_p)
    if p == "" {
      continue
    }
    if p == "games/selunecraft" || p.has_prefix("games/selunecraft/") {
      saw_any = true
      if p != SCQA_RECEIPT_PATH && !p.has_prefix(SCQA_RECEIPTS_DIR_PREFIX) {
        return false
      }
    }
  }
  saw_any
}

///| Extract `servedAppSha256` from a parsed child receipt JSON object, supporting
/// direct `servedAppSha256`, nested `servedModules["/play/selunecraft_app_mbt.mjs"].sha256`,
/// `live.servedAppSha256`, or `artifacts.appMjsSha256`.
fn extract_child_served_app_sha256(child_root : WJson) -> String {
  match wjson_get_str(child_root, "servedAppSha256") {
    Some(s) => {
      let t = trim_ascii(s)
      if t != "" {
        return t
      }
    }
    None => ()
  }
  match wjson_get(child_root, "servedModules") {
    Some(sm) =>
      match wjson_get(sm, "/play/selunecraft_app_mbt.mjs") {
        Some(mod_obj) =>
          match wjson_get_str(mod_obj, "sha256") {
            Some(s) => {
              let t = trim_ascii(s)
              if t != "" {
                return t
              }
            }
            None => ()
          }
        None => ()
      }
    None => ()
  }
  match wjson_get(child_root, "live") {
    Some(lv) =>
      match wjson_get_str(lv, "servedAppSha256") {
        Some(s) => {
          let t = trim_ascii(s)
          if t != "" {
            return t
          }
        }
        None => ()
      }
    None => ()
  }
  ""
}

///| Check whether a parsed child receipt JSON object explicitly attests passing status.
/// Supports the exact canonical pass fields emitted by all 9 SeluneCraft QA suites:
/// `ok: true`, `overallPassed: true`, `passed: true`, `overall_status: "passed"`,
/// and `status: "pass" | "passed"`.
fn child_receipt_attests_pass(child_root : WJson) -> Bool {
  match wjson_get_bool(child_root, "ok") {
    Some(true) => return true
    Some(false) => return false
    None => ()
  }
  match wjson_get_bool(child_root, "overallPassed") {
    Some(true) => return true
    Some(false) => return false
    None => ()
  }
  match wjson_get_bool(child_root, "passed") {
    Some(true) => return true
    Some(false) => return false
    None => ()
  }
  match wjson_get_str(child_root, "overall_status") {
    Some("passed") => return true
    Some("pass") => return true
    Some(_) => return false
    None => ()
  }
  match wjson_get_str(child_root, "status") {
    Some("passed") => true
    Some("pass") => true
    _ => false
  }
}

///| Validate a single suite object inside `"suites"` for:
/// - `"passed": true`
/// - `"scriptSha256"` valid 64-hex lowercase matching the live on-disk script SHA-256
/// - `"canonicalReceiptPath"` pointing inside `games/selunecraft/spec/receipts/children/*.json`
/// - `"receiptSha256"` present, valid 64-hex lowercase, distinct from `scriptSha256`
/// - `"sha256"` (if present) matching `receiptSha256`
/// - UNCONDITIONAL on-disk existence, exact byte SHA-256 match, JSON parse, and pass
///   attestation of the canonical child receipt
/// - For all 7 browser suites: non-empty 64-hex `servedAppSha256` matching the live
///   on-disk `site/play/selunecraft_app_mbt.mjs` SHA-256 across master & child receipt.
fn validate_scqa_suite_entry(
  suite_name : String,
  entry : WJson,
  live_script_sha : String,
  child_disk_opt : (String, Bool, String, String)?,
  live_app_bundle_sha : String,
  digests_obj : WJson?,
) -> String? {
  match entry {
    JObj(_) => ()
    _ => return Some("suites." + suite_name + " must be a JSON object")
  }
  match wjson_get_bool(entry, "passed") {
    Some(true) => ()
    Some(false) => return Some("suites." + suite_name + ".passed=false")
    None => return Some("suites." + suite_name + ".passed missing or non-boolean")
  }

  // Exact live script SHA-256 verification
  let rec_script_sha = match wjson_get_str(entry, "scriptSha256") {
    Some(h) => trim_ascii(h)
    None => return Some("suites." + suite_name + ".scriptSha256 missing or non-string")
  }
  if !is_exact_sha256_lower_hex(rec_script_sha) {
    return Some("suites." + suite_name + ".scriptSha256 is not a 64-char lowercase hex SHA-256")
  }
  if !is_exact_sha256_lower_hex(live_script_sha) {
    return Some("live on-disk SHA-256 unavailable for suites." + suite_name)
  }
  if rec_script_sha != live_script_sha {
    return Some(
      "suites." +
      suite_name +
      ".scriptSha256 drifted (receipt=" +
      rec_script_sha +
      " != live=" +
      live_script_sha +
      ")",
    )
  }

  // Optional digests[suite_name] consistency check
  match digests_obj {
    Some(dobj) =>
      match wjson_get(dobj, suite_name) {
        Some(JStr(dh)) => {
          let trimmed = trim_ascii(dh)
          if trimmed != live_script_sha {
            return Some(
              "digests." +
              suite_name +
              " drifted (receipt=" +
              trimmed +
              " != live=" +
              live_script_sha +
              ")",
            )
          }
        }
        Some(_) => return Some("digests." + suite_name + " must be a string")
        None => ()
      }
    None => ()
  }

  // Mandatory canonical child receipt path under games/selunecraft/spec/receipts/children/*.json
  let rec_canon_path = match wjson_get_str(entry, "canonicalReceiptPath") {
    Some(p) => normalize_rel_path(p)
    None => ""
  }
  if !is_canonical_child_receipt_path(rec_canon_path) {
    return Some(
      "suites." +
      suite_name +
      ".canonicalReceiptPath missing or outside " +
      SCQA_CHILDREN_DIR_PREFIX,
    )
  }

  // Mandatory distinct child receipt SHA-256 verification
  let rec_receipt_sha = match wjson_get_str(entry, "receiptSha256") {
    Some(h) => trim_ascii(h)
    None => return Some("suites." + suite_name + ".receiptSha256 missing or non-string")
  }
  if !is_exact_sha256_lower_hex(rec_receipt_sha) {
    return Some("suites." + suite_name + ".receiptSha256 is not a 64-char lowercase hex SHA-256")
  }
  if rec_receipt_sha == rec_script_sha {
    return Some(
      "suites." +
      suite_name +
      ".receiptSha256 equals scriptSha256 (placeholder or missing child receipt)",
    )
  }

  // If `sha256` field is present on suite entry, require it to match `receiptSha256`
  match wjson_get(entry, "sha256") {
    Some(JStr(sh)) => {
      let trimmed = trim_ascii(sh)
      if !is_exact_sha256_lower_hex(trimmed) {
        return Some("suites." + suite_name + ".sha256 is not a 64-char lowercase hex SHA-256")
      }
      if trimmed != rec_receipt_sha {
        return Some(
          "suites." +
          suite_name +
          ".sha256 (" +
          trimmed +
          ") != receiptSha256 (" +
          rec_receipt_sha +
          ")",
        )
      }
    }
    Some(_) => return Some("suites." + suite_name + ".sha256 must be a string")
    None => ()
  }

  // UNCONDITIONAL on-disk child receipt verification (NEVER silently skip absent children!)
  let (disk_path, disk_exists, live_rsha, child_raw_json) = match child_disk_opt {
    Some(tup) => tup
    None =>
      return Some(
        "suites." +
        suite_name +
        ": canonical child receipt missing from snapshot (" +
        rec_canon_path +
        ")",
      )
  }
  if normalize_rel_path(disk_path) != rec_canon_path {
    return Some(
      "suites." +
      suite_name +
      ": canonicalReceiptPath mismatch (declared=" +
      rec_canon_path +
      " != probed=" +
      disk_path +
      ")",
    )
  }
  if !disk_exists || !is_exact_sha256_lower_hex(live_rsha) {
    return Some(
      "suites." +
      suite_name +
      ": canonical child receipt missing or unreadable on disk (" +
      rec_canon_path +
      ")",
    )
  }
  if rec_receipt_sha != live_rsha {
    return Some(
      "suites." +
      suite_name +
      ".receiptSha256 drifted against on-disk child receipt (receipt=" +
      rec_receipt_sha +
      " != live=" +
      live_rsha +
      ")",
    )
  }

  let child_root = match wjson_parse(child_raw_json) {
    Ok(JObj(_) as cr) => cr
    Ok(_) =>
      return Some(
        "suites." + suite_name + ": canonical child receipt root is not a JSON object",
      )
    Err(e) =>
      return Some(
        "suites." + suite_name + ": canonical child receipt JSON parse error: " + e,
      )
  }
  if !child_receipt_attests_pass(child_root) {
    return Some(
      "suites." +
      suite_name +
      ": canonical child receipt on disk does not attest passing status",
    )
  }

  // Browser suites MUST carry their OWN 64-hex `servedAppSha256` inside BOTH
  // the on-disk canonical child receipt AND the master suite entry (no inheritance!),
  // and both MUST equal the live on-disk `site/play/selunecraft_app_mbt.mjs` SHA-256.
  if is_browser_suite(suite_name) {
    let master_app_sha = match wjson_get_str(entry, "servedAppSha256") {
      Some(s) => trim_ascii(s)
      None => ""
    }
    let child_app_sha = extract_child_served_app_sha256(child_root)
    if !is_exact_sha256_lower_hex(master_app_sha) {
      return Some(
        "suites." +
        suite_name +
        ".servedAppSha256 missing or not a 64-hex SHA-256 in master receipt",
      )
    }
    if !is_exact_sha256_lower_hex(child_app_sha) {
      return Some(
        "suites." +
        suite_name +
        ": canonical child receipt missing valid 64-hex servedAppSha256 (cannot inherit from master)",
      )
    }
    if master_app_sha != child_app_sha {
      return Some(
        "suites." +
        suite_name +
        ": servedAppSha256 mismatch between master (" +
        master_app_sha +
        ") and child receipt (" +
        child_app_sha +
        ")",
      )
    }
    if !is_exact_sha256_lower_hex(live_app_bundle_sha) {
      return Some("live on-disk SHA-256 unavailable for " + SCQA_APP_BUNDLE_PATH)
    }
    if child_app_sha != live_app_bundle_sha {
      return Some(
        "suites." +
        suite_name +
        ".servedAppSha256 drifted against " +
        SCQA_APP_BUNDLE_PATH +
        " (receipt=" +
        child_app_sha +
        " != live=" +
        live_app_bundle_sha +
        ")",
      )
    }
  }
  None
}

///| Enforce `WD-SCQA-001` (HIGH): SeluneCraft complete QA gate across skill
/// registration, all 10 QA scripts (existence + live SHA-256), strict CI wiring,
/// canonical `receiptSelfSha256` integrity, coverage & mutant counts,
/// unconditional on-disk verification of all 9 canonical child JSON receipts,
/// cross-suite `servedAppSha256` agreement with live `site/play/selunecraft_app_mbt.mjs`,
/// and live git binding across `games/selunecraft` (excluding
/// `games/selunecraft/spec/receipts/`), `site/play`, `libs/jenevelle`,
/// `site/assets`, and `scripts/verify-web-v3.mjs`.
pub fn check_selunecraft_qa_gate(snap : ScqaSnapshot) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail_scqa = fn(title : String, ev : String, rem : String) {
    findings.push({
      id: "WD-SCQA-001",
      category: "selunecraft-qa",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: rem,
    })
  }

  // 1. Skill doc and skills/MANIFEST.json active registration
  if !snap.skill_doc_exists || !snap.skill_doc_nonempty {
    fail_scqa(
      "SeluneCraft QA skill missing or empty",
      SCQA_SKILL_PATH + " is absent or empty",
      "Land and register " + SCQA_SKILL_PATH + " in " + SCQA_MANIFEST_PATH + ".",
    )
  }
  if !snap.manifest_exists || trim_ascii(snap.manifest_content) == "" {
    fail_scqa(
      "Skills manifest missing or empty for selunecraftqa registration",
      SCQA_MANIFEST_PATH + " is absent or empty",
      "Restore " + SCQA_MANIFEST_PATH + " with an active selunecraftqa entry.",
    )
  } else {
    match wjson_parse(snap.manifest_content) {
      Err(e) =>
        fail_scqa(
          "Skills manifest failed JSON validation",
          SCQA_MANIFEST_PATH + ": " + e,
          "Fix JSON syntax in " + SCQA_MANIFEST_PATH + ".",
        )
      Ok(mroot) => {
        let mut tracked_ok = false
        match wjson_get(mroot, "summary") {
          Some(sum) =>
            match wjson_get_int(sum, "tracked_skills") {
              Some(n) => if n >= 1 { tracked_ok = true }
              None => ()
            }
          None => ()
        }
        let mut found_entry = false
        let mut path_ok = false
        let mut status_ok = false
        match wjson_get(mroot, "skills") {
          Some(JArr(items)) =>
            for item in items {
              match wjson_get_str(item, "id") {
                Some("selunecraftqa") => {
                  found_entry = true
                  match wjson_get_str(item, "path") {
                    Some(p) =>
                      if normalize_rel_path(p) == SCQA_SKILL_PATH {
                        path_ok = true
                      }
                    None => ()
                  }
                  match wjson_get_str(item, "status") {
                    Some("active") => status_ok = true
                    _ => ()
                  }
                }
                _ => ()
              }
            }
          _ => ()
        }
        if !tracked_ok || !found_entry || !path_ok || !status_ok {
          fail_scqa(
            "selunecraftqa skill not registered in skills/MANIFEST.json",
            SCQA_MANIFEST_PATH +
            ": tracked_skills_ok=" +
            tracked_ok.to_string() +
            ", found_id=" +
            found_entry.to_string() +
            ", path_ok=" +
            path_ok.to_string() +
            ", status_ok=" +
            status_ok.to_string(),
            "Register active id=\"selunecraftqa\" with path=\"" +
            SCQA_SKILL_PATH +
            "\" and updated summary.tracked_skills in " +
            SCQA_MANIFEST_PATH +
            ".",
          )
        }
      }
    }
  }

  // 2. All 10 required QA scripts exist on disk with valid live SHA-256
  let present_map : Map[String, Bool] = Map([])
  let live_script_sha_map : Map[String, String] = Map([])
  for entry in snap.required_scripts {
    let norm = normalize_rel_path(entry.0)
    present_map[norm] = entry.1
    live_script_sha_map[norm] = trim_ascii(entry.2)
  }
  let missing_scripts : Array[String] = []
  let req_list = scqa_required_scripts()
  for req_script in req_list {
    match present_map.get(req_script) {
      Some(true) => ()
      _ => missing_scripts.push(req_script)
    }
  }
  if missing_scripts.length() > 0 {
    let sb = StringBuilder()
    sb.write_string("missing ")
    sb.write_string(missing_scripts.length().to_string())
    sb.write_string("/")
    sb.write_string(req_list.length().to_string())
    sb.write_string(" required SeluneCraft QA script(s): ")
    for i = 0; i < missing_scripts.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(missing_scripts[i])
    }
    fail_scqa(
      "Required SeluneCraft QA harness scripts missing",
      sb.to_string(),
      "Restore all 10 required SeluneCraft QA scripts before passing Warden gate.",
    )
  }

  // 3. .github/workflows/ci.yml must invoke games/selunecraft/tests/run_selunecraftqa.mjs with --strict-clean
  if !snap.ci_yml_exists || trim_ascii(snap.ci_yml_content) == "" {
    fail_scqa(
      "CI workflow missing for SeluneCraft QA enforcement",
      SCQA_CI_YML_PATH + " is absent or empty",
      "Invoke " +
      SCQA_ORCHESTRATOR_PATH +
      " --strict-clean in " +
      SCQA_CI_YML_PATH +
      ".",
    )
  } else if !ci_yml_runs_strict_master(snap.ci_yml_content) {
    fail_scqa(
      "CI workflow missing strict SeluneCraft QA master invocation",
      SCQA_CI_YML_PATH +
      " does not run " +
      SCQA_ORCHESTRATOR_PATH +
      " with --strict-clean on a non-comment command",
      "Run `node " +
      SCQA_ORCHESTRATOR_PATH +
      " --strict-clean --no-write-canonical` in " +
      SCQA_CI_YML_PATH +
      ".",
    )
  }

  // 4. Canonical master receipt games/selunecraft/spec/receipts/selunecraftqa-latest.json
  if !snap.receipt_exists || trim_ascii(snap.receipt_content) == "" {
    fail_scqa(
      "Canonical SeluneCraft QA master receipt missing",
      SCQA_RECEIPT_PATH + " is absent or empty",
      "Run `node " +
      SCQA_ORCHESTRATOR_PATH +
      " --strict-clean` on a clean tree to emit " +
      SCQA_RECEIPT_PATH +
      " and " +
      SCQA_CHILDREN_DIR_PREFIX +
      "*.json.",
    )
    return findings
  }

  let root = match wjson_parse(snap.receipt_content) {
    Ok(v) =>
      match v {
        JObj(_) => v
        _ => {
          fail_scqa(
            "Canonical SeluneCraft QA master receipt is not a JSON object",
            SCQA_RECEIPT_PATH + " root value must be a JSON object",
            "Regenerate " + SCQA_RECEIPT_PATH + " via " + SCQA_ORCHESTRATOR_PATH + ".",
          )
          return findings
        }
      }
    Err(e) => {
      fail_scqa(
        "Canonical SeluneCraft QA master receipt failed JSON parsing",
        SCQA_RECEIPT_PATH + ": " + e,
        "Fix or regenerate " + SCQA_RECEIPT_PATH + ".",
      )
      return findings
    }
  }

  let schema_issues : Array[String] = []
  let live_app_sha = trim_ascii(snap.live_app_bundle_sha256)
  if !is_exact_sha256_lower_hex(live_app_sha) {
    schema_issues.push("live on-disk SHA-256 unavailable for " + SCQA_APP_BUNDLE_PATH)
  }

  // Top-level servedAppSha256 consistency (when present)
  match wjson_get(root, "servedAppSha256") {
    Some(JStr(sa)) => {
      let t = trim_ascii(sa)
      if !is_exact_sha256_lower_hex(t) {
        schema_issues.push("servedAppSha256 is not a 64-char lowercase hex SHA-256")
      } else if is_exact_sha256_lower_hex(live_app_sha) && t != live_app_sha {
        schema_issues.push(
          "servedAppSha256 drifted against " +
          SCQA_APP_BUNDLE_PATH +
          " (receipt=" +
          t +
          " != live=" +
          live_app_sha +
          ")",
        )
      }
    }
    Some(_) => schema_issues.push("servedAppSha256 must be a string")
    None => ()
  }

  // Canonical self-hash verification (`receiptSelfSha256`, Seat 1 N9)
  let expected_self_sha = compute_scqa_self_sha256_from_wjson(root)
  match wjson_get_str(root, "receiptSelfSha256") {
    Some(rec_self_raw) => {
      let rec_self = trim_ascii(rec_self_raw)
      if !is_exact_sha256_lower_hex(rec_self) {
        schema_issues.push("receiptSelfSha256 is not a 64-char lowercase hex SHA-256")
      } else if rec_self != expected_self_sha {
        schema_issues.push(
          "receiptSelfSha256 mismatch (recorded=" +
          rec_self +
          " != computed=" +
          expected_self_sha +
          ")",
        )
      }
    }
    None => schema_issues.push("receiptSelfSha256 missing/non-string")
  }

  match wjson_get_bool(root, "ok") {
    Some(true) => ()
    Some(false) => schema_issues.push("ok=false")
    None => schema_issues.push("ok missing/non-bool")
  }
  match wjson_get_bool(root, "strictClean") {
    Some(true) => ()
    Some(false) => schema_issues.push("strictClean=false")
    None => schema_issues.push("strictClean missing/non-bool")
  }
  match wjson_get_bool(root, "gitDirty") {
    Some(false) => ()
    Some(true) => schema_issues.push("gitDirty=true")
    None => schema_issues.push("gitDirty missing/non-bool")
  }

  // Exact 31-block coverage check (`blockCoverage` and/or `blocksTested`)
  let block_cov = wjson_get_int(root, "blockCoverage")
  let blocks_tested = wjson_get_int(root, "blocksTested")
  match (block_cov, blocks_tested) {
    (None, None) => schema_issues.push("blockCoverage/blocksTested missing")
    (Some(bc), None) =>
      if bc != SCQA_MIN_BLOCKS {
        schema_issues.push(
          "blockCoverage=" + bc.to_string() + " != " + SCQA_MIN_BLOCKS.to_string(),
        )
      }
    (None, Some(bt)) =>
      if bt != SCQA_MIN_BLOCKS {
        schema_issues.push(
          "blocksTested=" + bt.to_string() + " != " + SCQA_MIN_BLOCKS.to_string(),
        )
      }
    (Some(bc), Some(bt)) => {
      if bc != SCQA_MIN_BLOCKS {
        schema_issues.push(
          "blockCoverage=" + bc.to_string() + " != " + SCQA_MIN_BLOCKS.to_string(),
        )
      }
      if bt != SCQA_MIN_BLOCKS {
        schema_issues.push(
          "blocksTested=" + bt.to_string() + " != " + SCQA_MIN_BLOCKS.to_string(),
        )
      }
    }
  }

  // Exact 5-biome coverage check (`biomeCoverage` and/or `biomesTested`)
  let biome_cov = wjson_get_int(root, "biomeCoverage")
  let biomes_tested = wjson_get_int(root, "biomesTested")
  match (biome_cov, biomes_tested) {
    (None, None) => schema_issues.push("biomeCoverage/biomesTested missing")
    (Some(bc), None) =>
      if bc != SCQA_MIN_BIOMES {
        schema_issues.push(
          "biomeCoverage=" + bc.to_string() + " != " + SCQA_MIN_BIOMES.to_string(),
        )
      }
    (None, Some(bt)) =>
      if bt != SCQA_MIN_BIOMES {
        schema_issues.push(
          "biomesTested=" + bt.to_string() + " != " + SCQA_MIN_BIOMES.to_string(),
        )
      }
    (Some(bc), Some(bt)) => {
      if bc != SCQA_MIN_BIOMES {
        schema_issues.push(
          "biomeCoverage=" + bc.to_string() + " != " + SCQA_MIN_BIOMES.to_string(),
        )
      }
      if bt != SCQA_MIN_BIOMES {
        schema_issues.push(
          "biomesTested=" + bt.to_string() + " != " + SCQA_MIN_BIOMES.to_string(),
        )
      }
    }
  }

  // Mutant coverage: `mutantsKilled >= 10` AND `liveMutantsKilled >= 1`
  let suites_opt = wjson_get(root, "suites")
  let mut_suite_opt = match suites_opt {
    Some(so) => wjson_get(so, "visual_world_mutants")
    None => None
  }
  let top_mutants = wjson_get_int(root, "mutantsKilled")
  let suite_mutants = match mut_suite_opt {
    Some(ms) => wjson_get_int(ms, "killedCount")
    None => None
  }
  match (top_mutants, suite_mutants) {
    (None, None) =>
      schema_issues.push("mutantsKilled / suites.visual_world_mutants.killedCount missing")
    (Some(n), None) =>
      if n < SCQA_MIN_MUTANTS {
        schema_issues.push(
          "mutantsKilled=" + n.to_string() + " < " + SCQA_MIN_MUTANTS.to_string(),
        )
      }
    (None, Some(n)) =>
      if n < SCQA_MIN_MUTANTS {
        schema_issues.push(
          "suites.visual_world_mutants.killedCount=" +
          n.to_string() +
          " < " +
          SCQA_MIN_MUTANTS.to_string(),
        )
      }
    (Some(a), Some(b)) => {
      if a < SCQA_MIN_MUTANTS {
        schema_issues.push(
          "mutantsKilled=" + a.to_string() + " < " + SCQA_MIN_MUTANTS.to_string(),
        )
      }
      if b < SCQA_MIN_MUTANTS {
        schema_issues.push(
          "suites.visual_world_mutants.killedCount=" +
          b.to_string() +
          " < " +
          SCQA_MIN_MUTANTS.to_string(),
        )
      }
    }
  }

  let top_live_mut = wjson_get_int(root, "liveMutantsKilled")
  let suite_live_mut = match mut_suite_opt {
    Some(ms) => wjson_get_int(ms, "liveMutantsKilled")
    None => None
  }
  match (top_live_mut, suite_live_mut) {
    (None, None) => schema_issues.push("liveMutantsKilled missing")
    (Some(n), None) =>
      if n < SCQA_MIN_LIVE_MUTANTS {
        schema_issues.push(
          "liveMutantsKilled=" + n.to_string() + " < " + SCQA_MIN_LIVE_MUTANTS.to_string(),
        )
      }
    (None, Some(n)) =>
      if n < SCQA_MIN_LIVE_MUTANTS {
        schema_issues.push(
          "suites.visual_world_mutants.liveMutantsKilled=" +
          n.to_string() +
          " < " +
          SCQA_MIN_LIVE_MUTANTS.to_string(),
        )
      }
    (Some(a), Some(b)) => {
      if a < SCQA_MIN_LIVE_MUTANTS {
        schema_issues.push(
          "liveMutantsKilled=" + a.to_string() + " < " + SCQA_MIN_LIVE_MUTANTS.to_string(),
        )
      }
      if b < SCQA_MIN_LIVE_MUTANTS {
        schema_issues.push(
          "suites.visual_world_mutants.liveMutantsKilled=" +
          b.to_string() +
          " < " +
          SCQA_MIN_LIVE_MUTANTS.to_string(),
        )
      }
    }
  }

  // Orchestrator live SHA-256 verification (`digests.orchestrator` or `orchestratorSha256`)
  let digests_opt = wjson_get(root, "digests")
  let rec_orch_sha = match digests_opt {
    Some(dobj) =>
      match wjson_get_str(dobj, "orchestrator") {
        Some(h) => trim_ascii(h)
        None =>
          match wjson_get_str(root, "orchestratorSha256") {
            Some(h2) => trim_ascii(h2)
            None => ""
          }
      }
    None =>
      match wjson_get_str(root, "orchestratorSha256") {
        Some(h2) => trim_ascii(h2)
        None => ""
      }
  }
  let live_orch_sha = match live_script_sha_map.get(SCQA_ORCHESTRATOR_PATH) {
    Some(h) => h
    None => ""
  }
  if !is_exact_sha256_lower_hex(rec_orch_sha) {
    schema_issues.push("digests.orchestrator missing/invalid 64-hex SHA-256")
  } else if !is_exact_sha256_lower_hex(live_orch_sha) {
    schema_issues.push("live on-disk SHA-256 unavailable for " + SCQA_ORCHESTRATOR_PATH)
  } else if rec_orch_sha != live_orch_sha {
    schema_issues.push(
      "digests.orchestrator drifted (receipt=" +
      rec_orch_sha +
      " != live=" +
      live_orch_sha +
      ")",
    )
  }

  // Unconditional on-disk child receipt map keyed by suite name
  let child_disk_map : Map[String, (String, Bool, String, String)] = Map([])
  for entry in snap.canonical_child_receipts {
    child_disk_map[entry.0] = (entry.1, entry.2, trim_ascii(entry.3), entry.4)
  }

  // Validate all 9 required suites against live on-disk scripts, canonical child receipts, and servedAppSha256
  match suites_opt {
    Some(suites_obj) =>
      for pair in scqa_suite_script_map() {
        let suite_name = pair.0
        let script_rel = pair.1
        let live_script_sha = match live_script_sha_map.get(script_rel) {
          Some(h) => h
          None => ""
        }
        let child_disk_opt = child_disk_map.get(suite_name)
        match wjson_get(suites_obj, suite_name) {
          Some(entry) =>
            match
              validate_scqa_suite_entry(
                suite_name,
                entry,
                live_script_sha,
                child_disk_opt,
                live_app_sha,
                digests_opt,
              ) {
              Some(err) => schema_issues.push(err)
              None => ()
            }
          None => schema_issues.push("suites." + suite_name + " missing")
        }
      }
    None => schema_issues.push("suites object missing")
  }

  if schema_issues.length() > 0 {
    let sb = StringBuilder()
    sb.write_string(SCQA_RECEIPT_PATH)
    sb.write_string(": ")
    for i = 0; i < schema_issues.length(); i = i + 1 {
      if i > 0 {
        sb.write_string("; ")
      }
      sb.write_string(schema_issues[i])
    }
    fail_scqa(
      "SeluneCraft QA master receipt failed validation",
      sb.to_string(),
      "Re-run `node " +
      SCQA_ORCHESTRATOR_PATH +
      " --strict-clean` with all 9 suites green and all 9 canonical child receipts committed under " +
      SCQA_CHILDREN_DIR_PREFIX +
      " (31 blocks, 5 biomes, >=10 evaluator + >=1 live mutants, canonical receiptSelfSha256, agreeing servedAppSha256, and matching live script and child receipt SHA-256 digests).",
    )
  }

  // 4b. Clean working tree under all 5 pinned SeluneCraft QA inputs
  if snap.dirty_scqa_paths.length() > 0 {
    let sb = StringBuilder()
    sb.write_string(snap.dirty_scqa_paths.length().to_string())
    sb.write_string(
      " dirty path(s) under pinned SeluneCraft QA inputs (first: ",
    )
    sb.write_string(snap.dirty_scqa_paths[0])
    sb.write_string(")")
    fail_scqa(
      "SeluneCraft/Jenevelle/assets/verifier working tree dirty since QA receipt",
      sb.to_string(),
      "Commit changes in games/selunecraft, site/play, libs/jenevelle, site/assets, and scripts/verify-web-v3.mjs, then re-run `node " +
      SCQA_ORCHESTRATOR_PATH +
      " --strict-clean` to refresh " +
      SCQA_RECEIPT_PATH +
      " and " +
      SCQA_CHILDREN_DIR_PREFIX +
      "*.json.",
    )
  }

  // 4c. Live git object hash parity across all 5 pinned inputs
  let subtree_issues : Array[String] = []
  match wjson_get(root, "subtreeHashes") {
    Some(sub_obj) => {
      let rec_games = match wjson_get_str(sub_obj, "games_selunecraft") {
        Some(s) => trim_ascii(s)
        None => ""
      }
      let rec_site = match wjson_get_str(sub_obj, "site_play") {
        Some(s) => trim_ascii(s)
        None => ""
      }
      let rec_jen = match wjson_get_str(sub_obj, "libs_jenevelle") {
        Some(s) => trim_ascii(s)
        None => ""
      }
      let rec_assets = match wjson_get_str(sub_obj, "site_assets") {
        Some(s) => trim_ascii(s)
        None => ""
      }
      let rec_verify = match wjson_get_str(sub_obj, "scripts_verify_web_v3") {
        Some(s) => trim_ascii(s)
        None => ""
      }

      if !is_git_object_lower_hex(rec_games) {
        subtree_issues.push("subtreeHashes.games_selunecraft missing/invalid")
      } else {
        let live_g = trim_ascii(snap.live_games_selunecraft_tree)
        let direct_match = live_g != "" && rec_games == live_g
        let rec_head = extract_scqa_receipt_git_head(snap.receipt_content)
        let merkle_receipt_only = rec_head != "" &&
          snap.rec_head_is_ancestor &&
          trim_ascii(snap.rec_head_games_tree) != "" &&
          trim_ascii(snap.rec_head_games_tree) == rec_games &&
          snap.diff_games_since_rec_head_ok &&
          only_scqa_receipt_changed_in_games(snap.diff_games_since_rec_head)
        if !direct_match && !merkle_receipt_only {
          subtree_issues.push(
            "games_selunecraft drifted (receipt=" +
            rec_games +
            " != live=" +
            live_g +
            ")",
          )
        }
      }
      if !is_git_object_lower_hex(rec_site) {
        subtree_issues.push("subtreeHashes.site_play missing/invalid")
      } else {
        let live_s = trim_ascii(snap.live_site_play_tree)
        if live_s == "" || rec_site != live_s {
          subtree_issues.push(
            "site_play drifted (receipt=" + rec_site + " != live=" + live_s + ")",
          )
        }
      }
      if !is_git_object_lower_hex(rec_jen) {
        subtree_issues.push("subtreeHashes.libs_jenevelle missing/invalid")
      } else {
        let live_j = trim_ascii(snap.live_libs_jenevelle_tree)
        if live_j == "" || rec_jen != live_j {
          subtree_issues.push(
            "libs_jenevelle drifted (receipt=" +
            rec_jen +
            " != live=" +
            live_j +
            ")",
          )
        }
      }
      if !is_git_object_lower_hex(rec_assets) {
        subtree_issues.push("subtreeHashes.site_assets missing/invalid")
      } else {
        let live_a = trim_ascii(snap.live_site_assets_tree)
        if live_a == "" || rec_assets != live_a {
          subtree_issues.push(
            "site_assets drifted (receipt=" +
            rec_assets +
            " != live=" +
            live_a +
            ")",
          )
        }
      }
      if !is_git_object_lower_hex(rec_verify) {
        subtree_issues.push("subtreeHashes.scripts_verify_web_v3 missing/invalid")
      } else {
        let live_v = trim_ascii(snap.live_verify_web_v3_blob)
        if live_v == "" || rec_verify != live_v {
          subtree_issues.push(
            "scripts_verify_web_v3 drifted (receipt=" +
            rec_verify +
            " != live=" +
            live_v +
            ")",
          )
        }
      }
    }
    None => subtree_issues.push("subtreeHashes object missing")
  }

  if subtree_issues.length() > 0 {
    let sb = StringBuilder()
    sb.write_string(SCQA_RECEIPT_PATH)
    sb.write_string(": ")
    for i = 0; i < subtree_issues.length(); i = i + 1 {
      if i > 0 {
        sb.write_string("; ")
      }
      sb.write_string(subtree_issues[i])
    }
    fail_scqa(
      "SeluneCraft QA master receipt stale against live git inputs",
      sb.to_string(),
      "Re-run `node " +
      SCQA_ORCHESTRATOR_PATH +
      " --strict-clean` on clean HEAD to bind " +
      SCQA_RECEIPT_PATH +
      " to current games/selunecraft, site/play, libs/jenevelle, site/assets, and scripts/verify-web-v3.mjs.",
    )
  }

  findings
}
