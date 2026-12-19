///|
/// Silverfire v1.0.0 Pure MoonBit Manual Generator and Release-Gate Verifier
/// (`Q14-16`, `Q14-17`, `Q14-18`).
///
/// Builds release manual Markdown exclusively from resolved repository source
/// anchors (`path:line` + symbol + file SHA-256) and cryptographically verified
/// `ReceiptV2` bytes (`@ev.GateVerifier::ingest_receipt_bytes`).
/// Every anchor and metric decision is governed directly by dual-prelude proved
/// kernels in `hoskinson/agentic_validate/proofs` (`@vproofs`).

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
fn mg_normalize_rel_path(path : String) -> String {
  let t = mg_trim(path)
  if t.has_prefix("./") {
    t[2:].to_owned()
  } else {
    t
  }
}

///|
fn mg_line_contains_unbacked_metric_claim(line : String) -> Bool {
  let trimmed = mg_trim(line)
  if trimmed == "" ||
    trimmed.has_prefix("<!--") ||
    trimmed.has_prefix("#") ||
    trimmed.has_prefix(">") ||
    trimmed.has_prefix("| ---") {
    return false
  }
  // Detect explicit prose metric/verdict/level assertions lacking a preceding verified sf-metric tag
  trimmed.contains("count=") ||
  trimmed.contains("verdict=") ||
  trimmed.contains("level=L0") ||
  trimmed.contains("level=L1") ||
  trimmed.contains("level=L2") ||
  trimmed.contains("level=L3") ||
  trimmed.contains("evidence_level=")
}

///|
/// Q14-16: Generate a release manual Markdown document strictly from resolved
/// source anchors and cryptographically verified `ReceiptV2` bytes.
/// Rejects any hand-typed count/metric detached from a verified Receipt.
pub fn generate_release_manual(
  input : ManualBuildInput,
) -> Result[String, ManualGateError] {
  if mg_trim(input.title) == "" ||
    mg_trim(input.release_version) == "" ||
    mg_trim(input.tree_oid) == "" {
    return Err(
      InvalidManualInput(
        "manual title, release_version, and tree_oid must be non-empty",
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
    sb.write_string(" — [`")
    sb.write_string(rel)
    sb.write_string(":")
    sb.write_string(anchor.line_no.to_string())
    sb.write_string("`](../../")
    sb.write_string(rel)
    sb.write_string("#L")
    sb.write_string(anchor.line_no.to_string())
    sb.write_string("-L")
    sb.write_string(anchor.line_no.to_string())
    sb.write_string(") (`")
    sb.write_string(anchor.symbol)
    sb.write_string("`)\n")
  }

  // 2. Receipt-Backed Metrics, Verdicts, and Levels (`Q14-16`, `Q14-18`)
  sb.write_string("\n## Receipt-Backed Metrics, Verdicts, and Evidence Levels\n\n")
  let verifier = @ev.GateVerifier::new(
    issuers=input.issuers,
    trust_catalog=input.trust_catalog,
  )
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
        read_store=input.read_store,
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
    if !@vproofs.q14_manual_metric_admissible(
        true, true, tree_matches, true, true, has_value,
      ) {
      return Err(
        UnverifiedManualMetric(
          metric_id=metric.id,
          detail="Receipt tree mismatch or missing metric extension '" +
          metric.metric_key +
          "'",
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
/// Q14-17 & Q14-18: Release-gate auditor for generated release manuals.
/// - Rejects any manual code-fact anchor whose target file is missing, whose
///   line number is out of bounds, whose symbol does not appear on that line,
///   or whose file SHA-256 drifted (`Q14-17`).
/// - Rejects any manual count, verdict, or level statement lacking a verified
///   `ReceiptV2` on `current_tree_oid`, or any unbacked prose metric statement
///   without an accompanying verified `sf-metric` binding (`Q14-18`).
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
  let lines = mg_split_lines(manual_md)
  let verifier = @ev.GateVerifier::new(issuers~, trust_catalog~)
  let mut prev_line_verified_metric = false

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line = lines[idx]
    let trimmed = mg_trim(line)

    if trimmed.has_prefix("<!-- sf-anchor ") {
      prev_line_verified_metric = false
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
        (expected_sha == "" || actual_sha == expected_sha)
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
              read_store~,
            ) {
            Err(_) => bytes_verified = false
            Ok(verified) => {
              let rec = verified.receipt()
              bytes_verified = rcpt_sha == "" || rec.receipt_sha256() == rcpt_sha
              tree_matches = rec.tree() == current_tree_oid
              verdict_matches = rec.result().as_str() == stated_verdict
              level_matches = rec.evidence_level().as_str() == stated_level
              value_matches = match mg_extract_ext_metric_value(rec, key) {
                Some(v) => v == stated_val
                None => false
              }
            }
          }
        }
      }
      if !@vproofs.q14_manual_metric_admissible(
          has_receipt, bytes_verified, tree_matches, verdict_matches, level_matches,
          value_matches,
        ) {
        prev_line_verified_metric = false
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
          ")",
        )
      } else {
        metrics_verified = metrics_verified + 1
        prev_line_verified_metric = true
      }
      continue
    }

    // Any prose line making a count/verdict/level claim MUST immediately follow a verified `sf-metric` binding!
    if mg_line_contains_unbacked_metric_claim(trimmed) {
      if !prev_line_verified_metric {
        let admissible = @vproofs.q14_manual_metric_admissible(
          false, false, false, false, false, false,
        )
        if !admissible {
          violations.push(
            "Q14-18 violation: unverified prose metric/verdict/level statement at line " +
            (idx + 1).to_string() +
            " without verified Receipt: " +
            trimmed,
          )
        }
      }
    }
    prev_line_verified_metric = false
  }

  {
    passed: violations.length() == 0,
    anchors_verified,
    metrics_verified,
    violations,
  }
}
