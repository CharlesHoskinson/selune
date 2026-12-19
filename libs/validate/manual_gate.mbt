///|
/// Silverfire v1.0.0 Pure MoonBit Manual Generator and Release-Gate Verifier
/// (`Q14-16`, `Q14-17`, `Q14-18`, `W2-09`).
///
/// Builds release manual Markdown exclusively from resolved repository source
/// anchors (`path:line` + symbol + file SHA-256) and cryptographically verified
/// `ReceiptV2` bytes (`@ev.GateVerifier::ingest_receipt_bytes`) with concrete
/// non-empty `reads` bound to the measured git tree OID.
/// Every anchor, receipt read-set, and visible rendered prose/table claim is
/// governed directly by dual-prelude proved kernels in
/// `hoskinson/agentic_validate/proofs` (`@vproofs`).

///|
#derive(Eq, Debug)
pub(all) struct SourceAnchorSpec {
  id : String
  rel_path : String
  line_no : Int
  symbol : String
  description : String
}

///|
#derive(Eq, Debug)
pub(all) struct ManualMetricBinding {
  id : String
  label : String
  metric_key : String
  expected_envelope_sha256 : String
  raw_receipt_bytes : Bytes
}

///|
pub(all) struct ManualBuildInput {
  title : String
  release_version : String
  tree_oid : String
  anchors : Array[SourceAnchorSpec]
  metrics : Array[ManualMetricBinding]
  hand_typed_metrics : Array[String]
  repo_files : Map[String, String]
  issuers : @ev.IssuerRegistry
  trust_catalog : @ev.TrustCatalog
  attachment_store : @ev.AttachmentStore
  read_store : @ev.ReadStore?
}

///|
#derive(Eq, Debug)
pub(all) enum ManualGateError {
  UnbackedHandTypedMetric(String)
  UnresolvedManualAnchor(anchor_id~ : String, path~ : String, detail~ : String)
  UnverifiedManualMetric(metric_id~ : String, detail~ : String)
  InvalidManualInput(String)
}

///|
#derive(Eq, Debug)
pub(all) struct ManualGateReport {
  passed : Bool
  anchors_verified : Int
  metrics_verified : Int
  violations : Array[String]
}

///|
fn mg_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let b = @utf8.encode(s)
  for i = 0; i < b.length(); i = i + 1 {
    let ch = b[i]
    if ch == b'\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != b'\r' {
      sb.write_char(ch.to_int().unsafe_to_char())
    }
  }
  if sb.to_string().length() > 0 || out.length() == 0 {
    out.push(sb.to_string())
  }
  out
}

///|
fn mg_trim(s : String) -> String {
  let b = @utf8.encode(s)
  let mut lo = 0
  let mut hi = b.length()
  while lo < hi &&
        (b[lo] == b' ' || b[lo] == b'\t' || b[lo] == b'\n' || b[lo] == b'\r') {
    lo = lo + 1
  }
  while hi > lo &&
        (
          b[hi - 1] == b' ' ||
          b[hi - 1] == b'\t' ||
          b[hi - 1] == b'\n' ||
          b[hi - 1] == b'\r'
        ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(b[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn mg_strip_backticks(s : String) -> String {
  let t = mg_trim(s)
  let b = @utf8.encode(t)
  if b.length() >= 2 && b[0] == b'`' && b[b.length() - 1] == b'`' {
    let sb = StringBuilder()
    for i = 1; i < b.length() - 1; i = i + 1 {
      sb.write_char(b[i].to_int().unsafe_to_char())
    }
    sb.to_string()
  } else {
    t
  }
}

///|
fn mg_is_hex_oid(s : String) -> Bool {
  let t = mg_trim(s)
  let b = @utf8.encode(t)
  if b.length() != 40 && b.length() != 64 {
    return false
  }
  for i = 0; i < b.length(); i = i + 1 {
    let c = b[i]
    let ok = (c >= b'0' && c <= b'9') || (c >= b'a' && c <= b'f')
    if !ok {
      return false
    }
  }
  true
}

///|
fn mg_parse_int(s : String) -> Int? {
  let t = mg_trim(s)
  let b = @utf8.encode(t)
  if b.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < b.length(); i = i + 1 {
    if b[i] < b'0' || b[i] > b'9' {
      return None
    }
    acc = acc * 10 + (b[i].to_int() - 48)
  }
  Some(acc)
}

///|
fn mg_extract_attr(tag_line : String, key : String) -> String? {
  let needle = key + "=\""
  let b = @utf8.encode(tag_line)
  let nb = @utf8.encode(needle)
  if nb.length() == 0 || b.length() < nb.length() {
    return None
  }
  for i = 0; i <= b.length() - nb.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        matched = false
        break
      }
    }
    if matched {
      let sb = StringBuilder()
      let mut k = i + nb.length()
      while k < b.length() && b[k] != b'"' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      if k < b.length() && b[k] == b'"' {
        return Some(sb.to_string())
      }
      return None
    }
  }
  None
}

///|
/// Extract ALL occurrences of visible `key=\`VALUE\`` or `key=VALUE` from a
/// rendered Markdown prose line.
fn mg_extract_prose_field_values(line : String, key : String) -> Array[String] {
  let out : Array[String] = []
  let needle = key + "="
  let b = @utf8.encode(line)
  let nb = @utf8.encode(needle)
  if nb.length() == 0 || b.length() < nb.length() {
    return out
  }
  let mut i = 0
  while i <= b.length() - nb.length() {
    let mut matched = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        matched = false
        break
      }
    }
    // Require word boundary before `key=` (not part of a longer identifier like `dirty_count=`)
    let boundary_ok = if i == 0 {
      true
    } else {
      let prev = b[i - 1]
      !(
        (prev >= b'a' && prev <= b'z') ||
        (prev >= b'A' && prev <= b'Z') ||
        (prev >= b'0' && prev <= b'9') ||
        prev == b'_' ||
        prev == b'-'
      )
    }
    if matched && boundary_ok {
      let mut k = i + nb.length()
      if k < b.length() && b[k] == b'`' {
        k = k + 1
        let sb = StringBuilder()
        while k < b.length() && b[k] != b'`' {
          sb.write_char(b[k].to_int().unsafe_to_char())
          k = k + 1
        }
        if k < b.length() && b[k] == b'`' {
          out.push(sb.to_string())
          i = k + 1
          continue
        }
      } else {
        let sb = StringBuilder()
        while k < b.length() &&
              b[k] != b' ' &&
              b[k] != b'\t' &&
              b[k] != b',' &&
              b[k] != b')' &&
              b[k] != b';' &&
              b[k] != b'|' {
          sb.write_char(b[k].to_int().unsafe_to_char())
          k = k + 1
        }
        let v = sb.to_string()
        if v != "" {
          out.push(v)
        }
        i = k
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
/// Extract a backtick-quoted token immediately after a literal prefix (e.g. `on tree \``).
fn mg_extract_backtick_after(line : String, prefix : String) -> String? {
  let b = @utf8.encode(line)
  let pb = @utf8.encode(prefix)
  if pb.length() == 0 || b.length() < pb.length() {
    return None
  }
  for i = 0; i <= b.length() - pb.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < pb.length(); j = j + 1 {
      if b[i + j] != pb[j] {
        matched = false
        break
      }
    }
    if matched {
      let mut k = i + pb.length()
      let sb = StringBuilder()
      while k < b.length() && b[k] != b'`' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      if k < b.length() && b[k] == b'`' {
        return Some(sb.to_string())
      }
      return None
    }
  }
  None
}

///|
/// Extract all standalone parenthesized integer counts like `(19)` from a line.
fn mg_extract_paren_ints(line : String) -> Array[String] {
  let out : Array[String] = []
  let b = @utf8.encode(line)
  let mut i = 0
  while i < b.length() {
    if b[i] == b'(' {
      let mut k = i + 1
      let sb = StringBuilder()
      while k < b.length() && b[k] >= b'0' && b[k] <= b'9' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      if k < b.length() && b[k] == b')' && sb.to_string().length() > 0 {
        out.push(sb.to_string())
        i = k + 1
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
/// Parse a Markdown table row `| c0 | c1 | ... |` into trimmed, backtick-stripped cells.
fn mg_parse_table_cells(line : String) -> Array[String]? {
  let t = mg_trim(line)
  if !t.has_prefix("|") || !t.has_suffix("|") {
    return None
  }
  let b = @utf8.encode(t)
  let cells : Array[String] = []
  let sb = StringBuilder()
  for i = 1; i < b.length() - 1; i = i + 1 {
    if b[i] == b'|' {
      cells.push(mg_strip_backticks(sb.to_string()))
      sb.reset()
    } else {
      sb.write_char(b[i].to_int().unsafe_to_char())
    }
  }
  cells.push(mg_strip_backticks(sb.to_string()))
  Some(cells)
}

///|
fn mg_extract_ext_metric_value(
  rec : @ev.ReceiptV2,
  metric_key : String,
) -> String? {
  for slot in rec.extensions() {
    if slot.key == metric_key {
      match slot.value {
        @ev.ExtensionValue::ExtInt(n) => return Some(n.to_string())
        @ev.ExtensionValue::ExtString(s) =>
          if mg_trim(s) != "" {
            return Some(s)
          } else {
            return None
          }
        @ev.ExtensionValue::ExtBool(b) =>
          return Some(if b { "true" } else { "false" })
        @ev.ExtensionValue::ExtStringArray(arr) =>
          return Some(arr.length().to_string())
      }
    }
  }
  None
}

///|
/// Strict lexicographical UTF-8 byte comparison (avoids MoonBit's shortlex `String::compare`).
fn mg_lex_gt(a : String, b : String) -> Bool {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let min_len = if ba.length() < bb.length() { ba.length() } else { bb.length() }
  for i = 0; i < min_len; i = i + 1 {
    if ba[i] != bb[i] {
      return ba[i] > bb[i]
    }
  }
  ba.length() > bb.length()
}

///|
/// Extract canonical sorted `(package_name, goals_proved)` pairs strictly from
/// verified `ReceiptV2` per-package extension slots (`x-sf.pkg.<pkg>.goals_proved`, `W2-09`).
pub fn extract_receipt_package_subtotals(
  rec : @ev.ReceiptV2,
) -> Array[(String, Int)] {
  let out : Array[(String, Int)] = []
  let seen : Map[String, Bool] = Map([])
  for slot in rec.extensions() {
    if slot.key.has_prefix("x-sf.pkg.") && slot.key.has_suffix(".goals_proved") {
      match slot.value {
        @ev.ExtensionValue::ExtInt(n) => {
          let pkg_len = slot.key.length() - 9 - 13
          if pkg_len > 0 {
            let pkg = mg_trim(slot.key[9 : 9 + pkg_len].to_owned())
            if pkg != "" && !seen.contains(pkg) {
              seen[pkg] = true
              out.push((pkg, n))
            }
          }
        }
        _ => ()
      }
    }
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && mg_lex_gt(out[j].0, key.0) {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
/// Format canonical sorted per-package subtotals as `<pkg1> (<n1>), <pkg2> (<n2>)` (`W2-09`).
pub fn format_package_subtotals(subtotals : Array[(String, Int)]) -> String {
  let sorted : Array[(String, Int)] = []
  for item in subtotals {
    sorted.push(item)
  }
  for i = 1; i < sorted.length(); i = i + 1 {
    let key = sorted[i]
    let mut j = i - 1
    while j >= 0 && mg_lex_gt(sorted[j].0, key.0) {
      sorted[j + 1] = sorted[j]
      j = j - 1
    }
    sorted[j + 1] = key
  }
  let sb = StringBuilder()
  for i = 0; i < sorted.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(sorted[i].0)
    sb.write_string(" (")
    sb.write_string(sorted[i].1.to_string())
    sb.write_string(")")
  }
  sb.to_string()
}

///|
fn mg_parse_nonneg_int(s : String) -> Int? {
  let t = mg_trim(s)
  let b = @utf8.encode(t)
  if b.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < b.length(); i = i + 1 {
    if b[i] < b'0' || b[i] > b'9' {
      return None
    }
    acc = acc * 10 + (b[i].to_int() - 48)
  }
  Some(acc)
}

///|
/// Parse a displayed package breakdown segment like
/// `libs/validate/proofs (7), libs/warden/proofs (9)` into `(package, count)` pairs.
fn mg_parse_package_subtotals_segment(
  segment : String,
) -> Result[Array[(String, Int)], String] {
  let trimmed = mg_trim(segment)
  if trimmed == "" {
    return Err("empty package breakdown segment")
  }
  let out : Array[(String, Int)] = []
  let seen : Map[String, Bool] = Map([])
  for part_view in trimmed.split(",") {
    let part = mg_trim(part_view.to_owned())
    if part == "" {
      return Err("empty entry in displayed package list")
    }
    let b = @utf8.encode(part)
    if b.length() < 4 || b[b.length() - 1] != b')' {
      return Err("malformed package subtotal entry '" + part + "' (expected '<pkg> (<n>)')")
    }
    let mut lparen = -1
    for i = b.length() - 2; i >= 0; i = i - 1 {
      if b[i] == b'(' {
        lparen = i
        break
      }
    }
    if lparen <= 0 {
      return Err("missing parenthesized subtotal in package entry '" + part + "'")
    }
    let pkg_sb = StringBuilder()
    for i = 0; i < lparen; i = i + 1 {
      pkg_sb.write_char(b[i].to_int().unsafe_to_char())
    }
    let num_sb = StringBuilder()
    for i = lparen + 1; i < b.length() - 1; i = i + 1 {
      num_sb.write_char(b[i].to_int().unsafe_to_char())
    }
    let pkg = mg_trim(pkg_sb.to_string())
    if pkg == "" {
      return Err("empty package name in entry '" + part + "'")
    }
    if seen.contains(pkg) {
      return Err("duplicate package '" + pkg + "' in displayed package list")
    }
    let n = match mg_parse_nonneg_int(num_sb.to_string()) {
      Some(v) => v
      None =>
        return Err(
          "invalid non-negative integer subtotal in package entry '" + part + "'",
        )
    }
    seen[pkg] = true
    out.push((pkg, n))
  }
  Ok(out)
}

///|
/// Scan a rendered line for any `libs/<...>/proofs` path token not present in `expected_map`.
fn mg_find_unrun_pkg_path_ref(
  line : String,
  expected_map : Map[String, Int],
) -> String? {
  let b = @utf8.encode(line)
  let prefix = b"libs/"
  let mut i = 0
  while i + prefix.length() <= b.length() {
    let mut matched = true
    for j = 0; j < prefix.length(); j = j + 1 {
      if b[i + j] != prefix[j] {
        matched = false
        break
      }
    }
    if matched {
      let mut k = i
      let sb = StringBuilder()
      while k < b.length() &&
            b[k] != b' ' &&
            b[k] != b'\t' &&
            b[k] != b',' &&
            b[k] != b')' &&
            b[k] != b'(' &&
            b[k] != b'`' &&
            b[k] != b';' &&
            b[k] != b':' &&
            b[k] != b'|' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      let tok = sb.to_string()
      if tok.contains("/proofs") && !expected_map.contains(tok) {
        return Some(tok)
      }
      i = k
      continue
    }
    i = i + 1
  }
  None
}

///|
/// Extract the displayed package breakdown segment from a rendered metric line.
/// Supports `packages: \`...\`` (canonical) and unquoted `packages: ...):` fallback detection.
fn mg_extract_rendered_packages_segment(line : String) -> String? {
  match mg_extract_backtick_after(line, "packages: `") {
    Some(s) => return Some(s)
    None => ()
  }
  let b = @utf8.encode(line)
  let prefix = b"packages:"
  if b.length() < prefix.length() {
    return None
  }
  for i = 0; i <= b.length() - prefix.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < prefix.length(); j = j + 1 {
      if b[i + j] != prefix[j] {
        matched = false
        break
      }
    }
    if matched {
      let mut k = i + prefix.length()
      while k < b.length() && (b[k] == b' ' || b[k] == b'\t') {
        k = k + 1
      }
      let sb = StringBuilder()
      while k < b.length() {
        if k + 1 < b.length() && b[k] == b')' && b[k + 1] == b':' {
          break
        }
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      let seg = mg_trim(sb.to_string())
      if seg != "" {
        return Some(seg)
      }
      return None
    }
  }
  None
}

///|
/// Verify displayed package list and every per-package subtotal directly against
/// verified per-package proof evidence (`W2-09`), governed by the dual-prelude
/// proved kernel `@vproofs.q14_manual_package_breakdown_admissible`.
fn mg_verify_rendered_package_breakdown(
  line : String,
  expected_subtotals : Array[(String, Int)],
  verified_total_str : String,
  explicit_segment_override? : String? = None,
) -> (Bool, String) {
  let expected_map : Map[String, Int] = Map([])
  let mut subtotal_sum = 0
  let mut all_positive = true
  for item in expected_subtotals {
    expected_map[item.0] = item.1
    if item.1 <= 0 {
      all_positive = false
    } else {
      subtotal_sum = subtotal_sum + item.1
    }
  }
  let total_goals = match mg_parse_nonneg_int(verified_total_str) {
    Some(v) => v
    None => 0
  }
  let unrun_ref_opt = if expected_subtotals.length() > 0 {
    mg_find_unrun_pkg_path_ref(line, expected_map)
  } else {
    None
  }
  let no_unrun_refs = unrun_ref_opt is None
  let seg_opt = match explicit_segment_override {
    Some(s) => Some(s)
    None => mg_extract_rendered_packages_segment(line)
  }
  if expected_subtotals.length() == 0 {
    match seg_opt {
      None => {
        let ok = @vproofs.q14_manual_package_breakdown_admissible(
          0, 0, 0, 0, total_goals, true, true,
        )
        return (ok, "")
      }
      Some(seg) => {
        let _ = @vproofs.q14_manual_package_breakdown_admissible(
          0, 1, 0, 0, total_goals, true, false,
        )
        return (
          false,
          "package-list/subtotal mismatch: rendered package list '" +
          seg +
          "' has no backing x-sf.pkg.*.goals_proved evidence in receipt",
        )
      }
    }
  }
  if !all_positive {
    let _ = @vproofs.q14_manual_package_breakdown_admissible(
      expected_subtotals.length(),
      0,
      0,
      subtotal_sum,
      total_goals,
      false,
      no_unrun_refs,
    )
    return (
      false,
      "package-list/subtotal mismatch: receipt contains non-positive per-package goal count",
    )
  }
  if subtotal_sum != total_goals {
    let _ = @vproofs.q14_manual_package_breakdown_admissible(
      expected_subtotals.length(),
      0,
      0,
      subtotal_sum,
      total_goals,
      all_positive,
      no_unrun_refs,
    )
    return (
      false,
      "package-list/subtotal mismatch: receipt per-package subtotal sum (" +
      subtotal_sum.to_string() +
      ") != total goals (" +
      total_goals.to_string() +
      ")",
    )
  }
  match unrun_ref_opt {
    Some(tok) => {
      let _ = @vproofs.q14_manual_package_breakdown_admissible(
        expected_subtotals.length(),
        0,
        0,
        subtotal_sum,
        total_goals,
        all_positive,
        false,
      )
      return (
        false,
        "package-list/subtotal mismatch: unrun package reference '" +
        tok +
        "' appears on rendered metric line",
      )
    }
    None => ()
  }
  let seg = match seg_opt {
    Some(s) => s
    None => {
      let _ = @vproofs.q14_manual_package_breakdown_admissible(
        expected_subtotals.length(),
        0,
        0,
        subtotal_sum,
        total_goals,
        all_positive,
        no_unrun_refs,
      )
      return (
        false,
        "package-list/subtotal mismatch: missing required packages breakdown (`packages: `" +
        format_package_subtotals(expected_subtotals) +
        "``)",
      )
    }
  }
  let parsed = match mg_parse_package_subtotals_segment(seg) {
    Ok(arr) => arr
    Err(e) => {
      let _ = @vproofs.q14_manual_package_breakdown_admissible(
        expected_subtotals.length(),
        0,
        0,
        subtotal_sum,
        total_goals,
        all_positive,
        no_unrun_refs,
      )
      return (false, "package-list/subtotal mismatch: " + e)
    }
  }
  let parsed_map : Map[String, Int] = Map([])
  let mut first_err = ""
  for item in parsed {
    parsed_map[item.0] = item.1
    match expected_map.get(item.0) {
      None =>
        if first_err == "" {
          first_err = "package-list/subtotal mismatch: unexpected unrun package '" +
            item.0 +
            "' (" +
            item.1.to_string() +
            ") in displayed package list"
        }
      Some(exp_n) =>
        if item.1 != exp_n && first_err == "" {
          first_err = "package-list/subtotal mismatch: package '" +
            item.0 +
            "' rendered subtotal " +
            item.1.to_string() +
            " != verified " +
            exp_n.to_string()
        }
    }
  }
  let mut matched = 0
  for item in expected_subtotals {
    match parsed_map.get(item.0) {
      Some(n) if n == item.1 => matched = matched + 1
      Some(_) => ()
      None =>
        if first_err == "" {
          first_err = "package-list/subtotal mismatch: missing run package '" +
            item.0 +
            "' (verified subtotal " +
            item.1.to_string() +
            ")"
        }
    }
  }
  let ok = @vproofs.q14_manual_package_breakdown_admissible(
    expected_subtotals.length(),
    parsed.length(),
    matched,
    subtotal_sum,
    total_goals,
    all_positive,
    no_unrun_refs,
  )
  if !ok {
    let msg = if first_err != "" {
      first_err
    } else {
      "package-list/subtotal mismatch: expected '" +
      format_package_subtotals(expected_subtotals) +
      "' got '" +
      seg +
      "'"
    }
    return (false, msg)
  }
  (true, "")
}

///|
fn mg_collect_receipt_ext_ints(rec : @ev.ReceiptV2) -> Map[String, Bool] {
  let allowed : Map[String, Bool] = Map([])
  for slot in rec.extensions() {
    match slot.value {
      @ev.ExtensionValue::ExtInt(n) => allowed[n.to_string()] = true
      _ => ()
    }
  }
  allowed
}

///|
fn mg_normalize_rel_path(path : String) -> String {
  let t = mg_trim(path)
  if t.has_prefix("./") {
    t[2:].to_owned()
  } else {
    t
  }
}

fn mg_effective_read_store(
  repo_files : Map[String, String],
  read_store : @ev.ReadStore?,
) -> @ev.ReadStore? {
  match read_store {
    Some(rs) => Some(rs)
    None => {
      let rs = @ev.ReadStore::new()
      repo_files.each(fn(k, v) {
        let _ = rs.store_utf8(path=mg_normalize_rel_path(k), v)
      })
      Some(rs)
    }
  }
}

///|
/// Verify that a `ReceiptV2` carries concrete non-empty `reads` AND that EVERY
/// read entry exists in `repo_files` with matching SHA-256 on the measured tree.
fn mg_verify_receipt_reads_on_tree(
  rec : @ev.ReceiptV2,
  repo_files : Map[String, String],
) -> (Bool, Bool, String) {
  let reads = rec.reads()
  if reads.length() == 0 {
    return (
      false,
      false,
      "receipt has empty reads array (must bind concrete proof/code/toolchain files on the measured tree)",
    )
  }
  for r in reads {
    let rel = mg_normalize_rel_path(r.path)
    if rel == "" || rel.has_prefix("/") || rel.contains("..") {
      return (
        true,
        false,
        "receipt read entry has invalid path '" + r.path + "'",
      )
    }
    match repo_files.get(rel) {
      None =>
        return (
          true,
          false,
          "receipt read path '" + rel + "' is absent from the measured tree",
        )
      Some(content) => {
        let actual_sha = @ev.sha256_utf8_hex(content)
        if actual_sha != r.sha256 {
          return (
            true,
            false,
            "receipt read SHA-256 mismatch for '" +
            rel +
            "': expected=" +
            r.sha256 +
            " actual=" +
            actual_sha,
          )
        }
      }
    }
  }
  (true, true, "")
}

///|
fn mg_line_contains_unbacked_metric_claim(line : String) -> Bool {
  let trimmed = mg_trim(line)
  if trimmed == "" ||
    trimmed.has_prefix("<!--") ||
    trimmed.has_prefix("#") ||
    trimmed.has_prefix(">") ||
    trimmed.has_prefix("| ---") ||
    trimmed.has_prefix("|---") {
    return false
  }
  // Detect explicit prose or table metric/verdict/level assertions lacking a verified sf-metric binding
  if trimmed.contains("count=") ||
    trimmed.contains("verdict=") ||
    trimmed.contains("level=L0") ||
    trimmed.contains("level=L1") ||
    trimmed.contains("level=L2") ||
    trimmed.contains("level=L3") ||
    trimmed.contains("level=`L0") ||
    trimmed.contains("level=`L1") ||
    trimmed.contains("level=`L2") ||
    trimmed.contains("level=`L3") ||
    trimmed.contains("evidence_level=") {
    return true
  }
  // Also catch Markdown table rows stating verdicts/levels without a verified sf-metric tag
  match mg_parse_table_cells(trimmed) {
    Some(cells) => {
      for c in cells {
        if c == "proved" ||
          c == "passed" ||
          c == "L0" ||
          c == "L1" ||
          c == "L2" ||
          c == "L3" {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
priv struct PendingAnchorExpectation {
  id : String
  rel_path : String
  line_no : Int
  symbol : String
}

///|
priv struct PendingMetricExpectation {
  id : String
  value : String
  verdict : String
  level : String
  receipt_sha256 : String
  reads_nonempty : Bool
  all_reads_match : Bool
  allowed_ext_ints : Map[String, Bool]
  expected_pkg_subtotals : Array[(String, Int)]
}

///|
/// Verify every rendered visible claim on the Markdown line following a verified
/// `<!-- sf-metric ... -->` marker directly against the verified receipt data,
/// including exact per-package list and per-package subtotals (`W2-09`).
fn mg_verify_rendered_metric_line(
  line : String,
  exp : PendingMetricExpectation,
) -> (Bool, Bool, Bool, Bool, Bool, String) {
  let trimmed = mg_trim(line)
  if trimmed == "" || trimmed.has_prefix("<!--") || trimmed.has_prefix("#") {
    return (
      false,
      false,
      false,
      false,
      false,
      "missing visible rendered metric line after sf-metric '" + exp.id + "'",
    )
  }
  // Support Markdown table row: | id | count | verdict | level | receipt [| packages] |
  match mg_parse_table_cells(trimmed) {
    Some(cells) => {
      if cells.length() < 5 {
        return (
          false,
          false,
          false,
          false,
          false,
          "rendered metric table row for '" +
          exp.id +
          "' has fewer than 5 columns",
        )
      }
      let id_ok = cells[0] == exp.id
      let count_ok = id_ok && cells[1] == exp.value
      let verdict_ok = cells[2] == exp.verdict
      let level_ok = cells[3] == exp.level
      let receipt_ok = cells[4] == exp.receipt_sha256
      let pkg_cell : String? = if cells.length() >= 6 &&
        mg_trim(cells[5]) != "" {
        Some(cells[5])
      } else {
        None
      }
      let (pkgs_ok, pkgs_err) = mg_verify_rendered_package_breakdown(
        trimmed,
        exp.expected_pkg_subtotals,
        exp.value,
        explicit_segment_override=pkg_cell,
      )
      let detail = if !id_ok {
        "rendered table id '" + cells[0] + "' != '" + exp.id + "'"
      } else if !count_ok {
        "rendered table count '" + cells[1] + "' != verified '" + exp.value + "'"
      } else if !verdict_ok {
        "rendered table verdict '" +
        cells[2] +
        "' != verified '" +
        exp.verdict +
        "'"
      } else if !level_ok {
        "rendered table level '" + cells[3] + "' != verified '" + exp.level + "'"
      } else if !receipt_ok {
        "rendered table receipt '" +
        cells[4] +
        "' != verified '" +
        exp.receipt_sha256 +
        "'"
      } else if !pkgs_ok {
        pkgs_err
      } else {
        ""
      }
      return (count_ok, verdict_ok, level_ok, receipt_ok, pkgs_ok, detail)
    }
    None => ()
  }
  // Standard bullet/prose line: must carry count, verdict, level, receipt, and
  // exact per-package list + subtotals (when receipt carries x-sf.pkg.*.goals_proved).
  if !trimmed.contains(exp.id) {
    return (
      false,
      false,
      false,
      false,
      false,
      "rendered prose line omits metric id '" + exp.id + "'",
    )
  }
  let counts = mg_extract_prose_field_values(trimmed, "count")
  let verdicts = mg_extract_prose_field_values(trimmed, "verdict")
  let levels = mg_extract_prose_field_values(trimmed, "level")
  let receipts = mg_extract_prose_field_values(trimmed, "receipt")

  let mut count_ok = counts.length() >= 1
  for c in counts {
    if c != exp.value {
      count_ok = false
    }
  }
  let (pkgs_ok, pkgs_err) = mg_verify_rendered_package_breakdown(
    trimmed,
    exp.expected_pkg_subtotals,
    exp.value,
  )
  // Also reject any edited parenthesized integer counts in the visible line
  // that are not backed by the verified receipt's ExtInt extensions or primary value!
  let paren_ints = mg_extract_paren_ints(trimmed)
  let mut paren_bad = ""
  for pi in paren_ints {
    if pi != exp.value && !(exp.allowed_ext_ints.get(pi) is Some(true)) {
      count_ok = false
      paren_bad = pi
    }
  }
  let mut verdict_ok = verdicts.length() >= 1
  for v in verdicts {
    if v != exp.verdict {
      verdict_ok = false
    }
  }
  let mut level_ok = levels.length() >= 1
  for l in levels {
    if l != exp.level {
      level_ok = false
    }
  }
  let mut receipt_ok = receipts.length() >= 1
  for r in receipts {
    if r != exp.receipt_sha256 {
      receipt_ok = false
    }
  }
  // Check package breakdown error BEFORE generic paren_bad so editing ONLY the
  // package list (e.g. adding `CLI (0)`) always reports exact package-list/subtotal mismatch!
  let detail = if !pkgs_ok {
    pkgs_err
  } else if !count_ok {
    if paren_bad != "" {
      "rendered parenthesized count '(" +
      paren_bad +
      ")' is not backed by verified receipt extensions"
    } else if counts.length() == 0 {
      "rendered prose line missing count= field"
    } else {
      "rendered prose count '" +
      counts[0] +
      "' disagrees with verified receipt value '" +
      exp.value +
      "'"
    }
  } else if !verdict_ok {
    "rendered prose verdict disagrees with verified receipt verdict '" +
    exp.verdict +
    "'"
  } else if !level_ok {
    "rendered prose level disagrees with verified receipt level '" +
    exp.level +
    "'"
  } else if !receipt_ok {
    "rendered prose receipt digest disagrees with verified receipt '" +
    exp.receipt_sha256 +
    "'"
  } else {
    ""
  }
  (count_ok, verdict_ok, level_ok, receipt_ok, pkgs_ok, detail)
}

///|
/// Q14-16: Generate a release manual Markdown document strictly from resolved
/// source anchors and cryptographically verified `ReceiptV2` bytes bound via
/// concrete non-empty `reads` to `input.tree_oid`.
/// Rejects any hand-typed count/metric detached from a verified Receipt.
pub fn generate_release_manual(
  input : ManualBuildInput,
) -> Result[String, ManualGateError] {
  if mg_trim(input.title) == "" ||
    mg_trim(input.release_version) == "" ||
    !mg_is_hex_oid(input.tree_oid) {
    return Err(
      InvalidManualInput(
        "manual title, release_version, and valid hex git tree_oid (40 or 64 hex chars) are required",
      ),
    )
  }
  // Q14-16 negative control: reject any hand-typed counts/metrics detached from a Receipt
  if input.hand_typed_metrics.length() > 0 {
    let admissible = @vproofs.q14_manual_metric_admissible(
      false, false, false, false, false, false,
    )
    if !admissible {
      return Err(
        UnbackedHandTypedMetric(
          "Q14-16 violation: rejected hand-typed metric detached from any verified Receipt: " +
          input.hand_typed_metrics[0],
        ),
      )
    }
  }

  let sb = StringBuilder()
  sb.write_string("# ")
  sb.write_string(input.title)
  sb.write_string("\n\n")
  sb.write_string(
    "> Generated deterministically by Silverfire manual generator (`Q14-16`) from resolved source anchors and verified `ReceiptV2` bytes on tree `",
  )
  sb.write_string(input.tree_oid)
  sb.write_string("` (`")
  sb.write_string(input.release_version)
  sb.write_string("`). Do not hand-edit counts, verdicts, or levels.\n\n")

  // 1. Source Anchors (`Q14-16`, `Q14-17`)
  sb.write_string("## Verified Source Anchors\n\n")
  for anchor in input.anchors {
    let rel = mg_normalize_rel_path(anchor.rel_path)
    if rel == "" || rel.has_prefix("/") || rel.contains("..") {
      return Err(
        UnresolvedManualAnchor(
          anchor_id=anchor.id,
          path=anchor.rel_path,
          detail="anchor path must be a safe repository-relative path",
        ),
      )
    }
    let (path_exists, lines, file_sha) = match input.repo_files.get(rel) {
      None => (false, ([] : Array[String]), "")
      Some(content) =>
        (true, mg_split_lines(content), @ev.sha256_utf8_hex(content))
    }
    let line_count = lines.length()
    let line_in_bounds = path_exists &&
      anchor.line_no >= 1 &&
      anchor.line_no <= line_count
    let symbol_matched = if !line_in_bounds {
      false
    } else if mg_trim(anchor.symbol) == "" {
      true
    } else {
      lines[anchor.line_no - 1].contains(anchor.symbol)
    }
    let safe_line = if anchor.line_no < 0 { 0 } else { anchor.line_no }
    if !@vproofs.q14_manual_anchor_admissible(
        path_exists, safe_line, line_count, symbol_matched, path_exists,
      ) {
      return Err(
        UnresolvedManualAnchor(
          anchor_id=anchor.id,
          path=rel,
          detail="failed to resolve source anchor at line " +
          anchor.line_no.to_string() +
          " symbol='" +
          anchor.symbol +
          "'",
        ),
      )
    }
    sb.write_string("<!-- sf-anchor id=\"")
    sb.write_string(anchor.id)
    sb.write_string("\" path=\"")
    sb.write_string(rel)
    sb.write_string("\" line=\"")
    sb.write_string(anchor.line_no.to_string())
    sb.write_string("\" symbol=\"")
    sb.write_string(anchor.symbol)
    sb.write_string("\" sha256=\"")
    sb.write_string(file_sha)
    sb.write_string("\" -->\n")
    sb.write_string("- **`")
    sb.write_string(anchor.id)
    sb.write_string("`**: ")
    sb.write_string(anchor.description)
    sb.write_string(" — `")
    sb.write_string(rel)
    sb.write_string(":")
    sb.write_string(anchor.line_no.to_string())
    sb.write_string("` (`")
    sb.write_string(anchor.symbol)
    sb.write_string("`)\n")
  }

  // 2. Receipt-Backed Metrics, Verdicts, and Levels (`Q14-16`, `Q14-18`)
  sb.write_string("\n## Receipt-Backed Metrics, Verdicts, and Evidence Levels\n\n")
  let verifier = @ev.GateVerifier::new(
    issuers=input.issuers,
    trust_catalog=input.trust_catalog,
  )
  let eff_read_store = mg_effective_read_store(input.repo_files, input.read_store)
  for metric in input.metrics {
    if metric.raw_receipt_bytes.length() == 0 ||
      mg_trim(metric.metric_key) == "" {
      let ok = @vproofs.q14_manual_metric_admissible(
        false, false, false, false, false, false,
      )
      if !ok {
        return Err(
          UnverifiedManualMetric(
            metric_id=metric.id,
            detail="metric lacks raw ReceiptV2 bytes or metric_key",
          ),
        )
      }
    }
    let verified = match
      verifier.ingest_receipt_bytes(
        metric.raw_receipt_bytes,
        attachment_store=input.attachment_store,
        expected_envelope_sha256=metric.expected_envelope_sha256,
        read_store=eff_read_store,
      ) {
      Ok(v) => v
      Err(err) =>
        return Err(
          UnverifiedManualMetric(
            metric_id=metric.id,
            detail="ReceiptV2 byte verification failed: " + @debug.to_string(err),
          ),
        )
    }
    let rec = verified.receipt()
    let tree_matches = rec.tree() == input.tree_oid
    let val_opt = mg_extract_ext_metric_value(rec, metric.metric_key)
    let value_str = match val_opt {
      Some(s) => s
      None => ""
    }
    let has_value = val_opt is Some(_)
    let marker_ok = @vproofs.q14_manual_metric_admissible(
      true, true, tree_matches, true, true, has_value,
    )
    let (reads_nonempty, reads_match, reads_err) = mg_verify_receipt_reads_on_tree(
      rec,
      input.repo_files,
    )
    let pkg_subtotals = extract_receipt_package_subtotals(rec)
    let mut pkg_ok = true
    let mut pkg_err = ""
    if pkg_subtotals.length() > 0 {
      if metric.label.contains("libs/") || metric.label.contains("packages:") {
        pkg_ok = false
        pkg_err = "metric label must not hardcode package paths or packages: breakdown (derived strictly from receipt evidence)"
      } else {
        let mut sub_sum = 0
        let mut all_pos = true
        for item in pkg_subtotals {
          if item.1 <= 0 {
            all_pos = false
          } else {
            sub_sum = sub_sum + item.1
          }
        }
        let tot = match mg_parse_nonneg_int(value_str) {
          Some(n) => n
          None => 0
        }
        if !@vproofs.q14_manual_package_breakdown_admissible(
            pkg_subtotals.length(),
            pkg_subtotals.length(),
            pkg_subtotals.length(),
            sub_sum,
            tot,
            all_pos,
            true,
          ) {
          pkg_ok = false
          pkg_err = "receipt per-package proof subtotals (" +
            sub_sum.to_string() +
            ") disagree with verified total (" +
            value_str +
            ") or contain non-positive count"
        }
      }
    }
    if !@vproofs.q14_manual_rendered_metric_admissible(
        marker_ok, reads_nonempty, reads_match, true, true, true, true, pkg_ok,
      ) {
      return Err(
        UnverifiedManualMetric(
          metric_id=metric.id,
          detail=if !marker_ok {
            "Receipt tree mismatch or missing metric extension '" +
            metric.metric_key +
            "'"
          } else if !pkg_ok {
            pkg_err
          } else {
            reads_err
          },
        ),
      )
    }
    let verdict_str = rec.result().as_str()
    let level_str = rec.evidence_level().as_str()
    let rcpt_sha = rec.receipt_sha256()
    let raw_sha = verified.raw_bytes_sha256()
    sb.write_string("<!-- sf-metric id=\"")
    sb.write_string(metric.id)
    sb.write_string("\" key=\"")
    sb.write_string(metric.metric_key)
    sb.write_string("\" value=\"")
    sb.write_string(value_str)
    sb.write_string("\" verdict=\"")
    sb.write_string(verdict_str)
    sb.write_string("\" level=\"")
    sb.write_string(level_str)
    sb.write_string("\" tree=\"")
    sb.write_string(rec.tree())
    sb.write_string("\" receipt_sha256=\"")
    sb.write_string(rcpt_sha)
    sb.write_string("\" raw_bytes_sha256=\"")
    sb.write_string(raw_sha)
    sb.write_string("\" -->\n")
    sb.write_string("- **`")
    sb.write_string(metric.id)
    sb.write_string("`** (")
    sb.write_string(metric.label)
    if pkg_subtotals.length() > 0 {
      sb.write_string(" — packages: `")
      sb.write_string(format_package_subtotals(pkg_subtotals))
      sb.write_string("`")
    }
    sb.write_string("): count=`")
    sb.write_string(value_str)
    sb.write_string("`, verdict=`")
    sb.write_string(verdict_str)
    sb.write_string("`, level=`")
    sb.write_string(level_str)
    sb.write_string("`, receipt=`")
    sb.write_string(rcpt_sha)
    sb.write_string("`\n")
  }
  Ok(sb.to_string())
}

///|
/// Q14-17, Q14-18 & W2-09: Release-gate auditor for generated release manuals.
/// - Rejects invalid/empty `current_tree_oid` or header tree OID drift.
/// - Rejects any manual code-fact anchor whose target file is missing, whose
///   line number is out of bounds, whose symbol does not appear on that line,
///   whose file SHA-256 drifted, or whose visible rendered line disagrees with
///   the marker (`Q14-17`).
/// - Rejects any manual metric whose Receipt has empty `reads`, whose `reads`
///   are absent or hash-mismatched on the measured tree, whose tree/verdict/
///   level/value disagrees, OR whose visible rendered prose/table line edits
///   ANY visible count, verdict, level, or receipt digest (`Q14-18`, `W2-09`).
pub fn verify_release_manual_gate(
  manual_md : String,
  current_tree_oid : String,
  repo_files : Map[String, String],
  receipts_by_sha : Map[String, Bytes],
  issuers : @ev.IssuerRegistry,
  trust_catalog : @ev.TrustCatalog,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
) -> ManualGateReport {
  let violations : Array[String] = []
  let mut anchors_verified = 0
  let mut metrics_verified = 0
  if !mg_is_hex_oid(current_tree_oid) {
    violations.push(
      "Q14-16 violation: current_tree_oid must be a valid 40- or 64-char hex git tree OID (got '" +
      current_tree_oid +
      "')",
    )
    return { passed: false, anchors_verified: 0, metrics_verified: 0, violations }
  }
  let lines = mg_split_lines(manual_md)
  let verifier = @ev.GateVerifier::new(issuers~, trust_catalog~)
  let eff_read_store = mg_effective_read_store(repo_files, read_store)
  let mut pending_metric : PendingMetricExpectation? = None
  let mut pending_anchor : PendingAnchorExpectation? = None

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line = lines[idx]
    let trimmed = mg_trim(line)

    // Verify visible header tree OID if stated in manual header blockquote
    if trimmed.has_prefix(">") && trimmed.contains("on tree `") {
      match mg_extract_backtick_after(trimmed, "on tree `") {
        Some(hdr_tree) =>
          if hdr_tree != current_tree_oid {
            violations.push(
              "Q14-18 violation: visible manual header tree `" +
              hdr_tree +
              "` does not match verified tree OID `" +
              current_tree_oid +
              "`",
            )
          }
        None => ()
      }
    }

    // If previous line was a verified `sf-metric` marker, THIS line MUST be its
    // rendered visible claim matching EVERY verified receipt field AND per-package breakdown!
    match pending_metric {
      Some(exp) => {
        pending_metric = None
        let (c_ok, v_ok, l_ok, r_ok, p_ok, detail) = mg_verify_rendered_metric_line(
          trimmed, exp,
        )
        if !@vproofs.q14_manual_rendered_metric_admissible(
            true,
            exp.reads_nonempty,
            exp.all_reads_match,
            c_ok,
            v_ok,
            l_ok,
            r_ok,
            p_ok,
          ) {
          violations.push(
            "Q14-18 violation: rendered prose/table claim for metric '" +
            exp.id +
            "' at line " +
            (idx + 1).to_string() +
            " failed verification: " +
            detail,
          )
        } else {
          metrics_verified = metrics_verified + 1
        }
        continue
      }
      None => ()
    }

    // If previous line was a verified `sf-anchor` marker, verify rendered visible line
    // matches the verified anchor path, line number, and symbol.
    match pending_anchor {
      Some(aexp) => {
        pending_anchor = None
        if trimmed != "" && !trimmed.has_prefix("<!--") {
          let expected_ref = aexp.rel_path + ":" + aexp.line_no.to_string()
          if !trimmed.contains(expected_ref) ||
            (aexp.symbol != "" && !trimmed.contains(aexp.symbol)) {
            violations.push(
              "Q14-17 violation: visible anchor line for '" +
              aexp.id +
              "' at line " +
              (idx + 1).to_string() +
              " disagrees with verified anchor " +
              expected_ref +
              " (" +
              aexp.symbol +
              ")",
            )
          }
        }
      }
      None => ()
    }

    if trimmed.has_prefix("<!-- sf-anchor ") {
      let aid = match mg_extract_attr(trimmed, "id") {
        Some(v) => v
        None => "line:" + (idx + 1).to_string()
      }
      let rel = match mg_extract_attr(trimmed, "path") {
        Some(v) => mg_normalize_rel_path(v)
        None => ""
      }
      let line_no = match mg_extract_attr(trimmed, "line") {
        Some(v) =>
          match mg_parse_int(v) {
            Some(n) => n
            None => 0
          }
        None => 0
      }
      let symbol = match mg_extract_attr(trimmed, "symbol") {
        Some(v) => v
        None => ""
      }
      let expected_sha = match mg_extract_attr(trimmed, "sha256") {
        Some(v) => v
        None => ""
      }
      let (path_exists, flines, actual_sha) = match repo_files.get(rel) {
        None => (false, ([] : Array[String]), "")
        Some(txt) => (true, mg_split_lines(txt), @ev.sha256_utf8_hex(txt))
      }
      let flen = flines.length()
      let in_bounds = path_exists && line_no >= 1 && line_no <= flen
      let sym_ok = if !in_bounds {
        false
      } else if mg_trim(symbol) == "" {
        true
      } else {
        flines[line_no - 1].contains(symbol)
      }
      let dig_ok = path_exists &&
        expected_sha != "" &&
        actual_sha == expected_sha
      let safe_line = if line_no < 0 { 0 } else { line_no }
      if !@vproofs.q14_manual_anchor_admissible(
          path_exists, safe_line, flen, sym_ok, dig_ok,
        ) {
        violations.push(
          "Q14-17 violation: unresolved source anchor '" +
          aid +
          "' -> " +
          rel +
          ":" +
          line_no.to_string() +
          " (exists=" +
          path_exists.to_string() +
          ", sym_ok=" +
          sym_ok.to_string() +
          ", digest_ok=" +
          dig_ok.to_string() +
          ")",
        )
      } else {
        anchors_verified = anchors_verified + 1
        pending_anchor = Some({ id: aid, rel_path: rel, line_no, symbol })
      }
      continue
    }

    if trimmed.has_prefix("<!-- sf-metric ") {
      let mid = match mg_extract_attr(trimmed, "id") {
        Some(v) => v
        None => "line:" + (idx + 1).to_string()
      }
      let key = match mg_extract_attr(trimmed, "key") {
        Some(v) => v
        None => ""
      }
      let stated_val = match mg_extract_attr(trimmed, "value") {
        Some(v) => v
        None => ""
      }
      let stated_verdict = match mg_extract_attr(trimmed, "verdict") {
        Some(v) => v
        None => ""
      }
      let stated_level = match mg_extract_attr(trimmed, "level") {
        Some(v) => v
        None => ""
      }
      let stated_tree = match mg_extract_attr(trimmed, "tree") {
        Some(v) => v
        None => ""
      }
      let rcpt_sha = match mg_extract_attr(trimmed, "receipt_sha256") {
        Some(v) => v
        None => ""
      }
      let raw_sha = match mg_extract_attr(trimmed, "raw_bytes_sha256") {
        Some(v) => v
        None => ""
      }
      let raw_bytes_opt = match receipts_by_sha.get(raw_sha) {
        Some(b) => Some(b)
        None => receipts_by_sha.get(rcpt_sha)
      }
      let has_receipt = raw_bytes_opt is Some(_)
      let mut bytes_verified = false
      let mut tree_matches = false
      let mut verdict_matches = false
      let mut level_matches = false
      let mut value_matches = false
      let mut reads_nonempty = false
      let mut reads_match = false
      let mut reads_err = ""
      let mut verified_rcpt_sha = rcpt_sha
      let mut allowed_ext_ints : Map[String, Bool] = Map([])
      let mut expected_pkg_subtotals : Array[(String, Int)] = []
      match raw_bytes_opt {
        None => ()
        Some(raw_bytes) => {
          let expected_env = if raw_sha != "" {
            raw_sha
          } else {
            @ev.sha256_bytes_hex(raw_bytes)
          }
          match
            verifier.ingest_receipt_bytes(
              raw_bytes,
              attachment_store~,
              expected_envelope_sha256=expected_env,
              read_store=eff_read_store,
            ) {
            Err(_) => bytes_verified = false
            Ok(verified) => {
              let rec = verified.receipt()
              verified_rcpt_sha = rec.receipt_sha256()
              bytes_verified = rcpt_sha != "" && verified_rcpt_sha == rcpt_sha
              tree_matches = rec.tree() == current_tree_oid &&
                (stated_tree == "" || stated_tree == current_tree_oid)
              verdict_matches = rec.result().as_str() == stated_verdict
              level_matches = rec.evidence_level().as_str() == stated_level
              value_matches = match mg_extract_ext_metric_value(rec, key) {
                Some(v) => v == stated_val
                None => false
              }
              let (rn, rm, re) = mg_verify_receipt_reads_on_tree(
                rec, repo_files,
              )
              reads_nonempty = rn
              reads_match = rm
              reads_err = re
              allowed_ext_ints = mg_collect_receipt_ext_ints(rec)
              expected_pkg_subtotals = extract_receipt_package_subtotals(rec)
            }
          }
        }
      }
      let marker_ok = @vproofs.q14_manual_metric_admissible(
        has_receipt, bytes_verified, tree_matches, verdict_matches, level_matches,
        value_matches,
      )
      if !@vproofs.q14_manual_rendered_metric_admissible(
          marker_ok, reads_nonempty, reads_match, true, true, true, true, true,
        ) {
        pending_metric = None
        violations.push(
          "Q14-18 violation: unverified manual metric '" +
          mid +
          "' (has_receipt=" +
          has_receipt.to_string() +
          ", bytes_verified=" +
          bytes_verified.to_string() +
          ", tree_matches=" +
          tree_matches.to_string() +
          ", verdict_matches=" +
          verdict_matches.to_string() +
          ", level_matches=" +
          level_matches.to_string() +
          ", value_matches=" +
          value_matches.to_string() +
          ", reads_nonempty=" +
          reads_nonempty.to_string() +
          ", reads_match=" +
          reads_match.to_string() +
          (if reads_err != "" { ", reads_err=" + reads_err } else { "" }) +
          ")",
        )
      } else {
        // Defer incrementing metrics_verified until the immediately following
        // visible rendered line is also verified against the receipt!
        pending_metric = Some({
          id: mid,
          value: stated_val,
          verdict: stated_verdict,
          level: stated_level,
          receipt_sha256: verified_rcpt_sha,
          reads_nonempty,
          all_reads_match: reads_match,
          allowed_ext_ints,
          expected_pkg_subtotals,
        })
      }
      continue
    }

    // Any prose or table line making a count/verdict/level claim outside a
    // verified `sf-metric` binding is rejected!
    if mg_line_contains_unbacked_metric_claim(trimmed) {
      let admissible = @vproofs.q14_manual_metric_admissible(
        false, false, false, false, false, false,
      )
      if !admissible {
        violations.push(
          "Q14-18 violation: unverified prose/table metric/verdict/level statement at line " +
          (idx + 1).to_string() +
          " without verified Receipt: " +
          trimmed,
        )
      }
    }
  }

  // Trailing sf-metric marker with no visible rendered line MUST fail!
  match pending_metric {
    Some(exp) =>
      violations.push(
        "Q14-18 violation: trailing sf-metric '" +
        exp.id +
        "' has no rendered visible claim line",
      )
    None => ()
  }

  {
    passed: violations.length() == 0,
    anchors_verified,
    metrics_verified,
    violations,
  }
}
