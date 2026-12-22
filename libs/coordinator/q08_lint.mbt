///|
/// Silverfire Q08 native lint checks: Tick-0 Receipt bytes & tree (`Q08-24`),
/// Int64 epoch seconds timestamps (`Q08-25`), acyclic blocker graph (`Q08-26`),
/// self-blocking hold rejection (`Q08-28`), and proved-kernel binding audit
/// (`Q08-29`).

///|
/// Maximum Tick-0 Receipt age in seconds (15 minutes, per coordinator skill).
pub const TICK0_MAX_AGE_SEC : Int64 = 900L

///|
/// Canonical versioned nested Tick-0 Receipt schema (`selune-coordinator-tick0/2`).
pub const TICK0_RECEIPT_SCHEMA : String = "selune-coordinator-tick0/2"

///|
/// Canonical native Warden tick report schema (`selune.warden.tick.v1`).
pub const WARDEN_TICK_REPORT_SCHEMA : String = "selune.warden.tick.v1"

///|
/// Canonical list of proved Q08 kernels cited by the Silverfire plan (`Q08-29`).
pub let proved_q08_kernels : Array[String] = [
  "proofs/q08_prove.mbt::q08_cell_state_pair_allowed",
  "proofs/q08_prove.mbt::q08_canonical_runtime_for_plan",
  "proofs/q08_prove.mbt::q08_can_close_cell",
  "proofs/q08_prove.mbt::q08_effective_in_scope",
  "proofs/q08_prove.mbt::q08_dispatch_decision",
  "proofs/q08_prove.mbt::q08_can_clear_hold",
  "proofs/q08_prove.mbt::q08_hang_cutoff_exact_i64",
  "proofs/q08_prove.mbt::q08_heartbeat_overdue_exact_i64",
  "proofs/q08_prove.mbt::q08_warden_heartbeat_fresh",
  "proofs/q08_prove.mbt::q08_can_clear_invalid_arming",
  "proofs/q08_prove.mbt::q08_ruling_unexpired",
  "proofs/q08_prove.mbt::q08_can_release_merge_hold",
  "proofs/q08_prove.mbt::q08_hold_repair_viable",
]

///|
fn parse_ascii_digits_range(
  s : String,
  start : Int32,
  len : Int32,
) -> Int32? {
  if start < 0 || len <= 0 || start + len > s.length() {
    return None
  }
  let mut val = 0
  for i in start..<(start + len) {
    let d = s[i].to_int() - 48
    if d < 0 || d > 9 {
      return None
    }
    val = val * 10 + d
  }
  Some(val)
}

///|
fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Parses a strict UTC ISO-8601 timestamp (`YYYY-MM-DDTHH:MM:SSZ`) into `Int64`
/// Unix epoch seconds (post-2038 safe, Howard Hinnant civil-to-days formula).
pub fn parse_utc_iso8601_s(raw : String) -> Result[Int64, String] {
  if raw.length() != 20 ||
    raw[4].to_int() != 45 ||
    raw[7].to_int() != 45 ||
    raw[10].to_int() != 84 ||
    raw[13].to_int() != 58 ||
    raw[16].to_int() != 58 ||
    raw[19].to_int() != 90 {
    return Err("timestamp_utc must match YYYY-MM-DDTHH:MM:SSZ, got: " + raw)
  }
  let year = match parse_ascii_digits_range(raw, 0, 4) {
    Some(v) if v >= 1970 => v
    _ => return Err("invalid year in timestamp_utc: " + raw)
  }
  let month = match parse_ascii_digits_range(raw, 5, 2) {
    Some(v) if v >= 1 && v <= 12 => v
    _ => return Err("invalid month in timestamp_utc: " + raw)
  }
  let max_day = days_in_month(year, month)
  let day = match parse_ascii_digits_range(raw, 8, 2) {
    Some(v) if v >= 1 && v <= max_day => v
    _ => return Err("invalid day in timestamp_utc: " + raw)
  }
  let hour = match parse_ascii_digits_range(raw, 11, 2) {
    Some(v) if v >= 0 && v <= 23 => v
    _ => return Err("invalid hour in timestamp_utc: " + raw)
  }
  let min = match parse_ascii_digits_range(raw, 14, 2) {
    Some(v) if v >= 0 && v <= 59 => v
    _ => return Err("invalid minute in timestamp_utc: " + raw)
  }
  let sec = match parse_ascii_digits_range(raw, 17, 2) {
    Some(v) if v >= 0 && v <= 59 => v
    _ => return Err("invalid second in timestamp_utc: " + raw)
  }
  let y_adj : Int64 = if month <= 2 {
    year.to_int64() - 1L
  } else {
    year.to_int64()
  }
  let era : Int64 = if y_adj >= 0L {
    y_adj / 400L
  } else {
    (y_adj - 399L) / 400L
  }
  let yoe : Int64 = y_adj - era * 400L
  let m_adj : Int64 = if month > 2 {
    (month - 3).to_int64()
  } else {
    (month + 9).to_int64()
  }
  let doy : Int64 = (153L * m_adj + 2L) / 5L + day.to_int64() - 1L
  let doe : Int64 = yoe * 365L + yoe / 4L - yoe / 100L + doy
  let days : Int64 = era * 146097L + doe - 719468L
  let epoch_s = days * 86400L +
    hour.to_int64() * 3600L +
    min.to_int64() * 60L +
    sec.to_int64()
  if epoch_s < 0L {
    Err("timestamp_utc precedes Unix epoch: " + raw)
  } else {
    Ok(epoch_s)
  }
}

///|
fn write_zero_padded(sb : StringBuilder, value : Int32, width : Int32) -> Unit {
  let s = value.to_string()
  for _ in s.length()..<width {
    sb.write_char('0')
  }
  sb.write_string(s)
}

///|
/// Formats a non-negative `Int64` Unix epoch timestamp into strict UTC ISO-8601
/// (`YYYY-MM-DDTHH:MM:SSZ`, post-2038 safe, Howard Hinnant civil-from-days).
pub fn format_utc_iso8601_s(epoch_s : Int64) -> Result[String, String] {
  if epoch_s < 0L {
    return Err("epoch_s must be non-negative Int64")
  }
  let days = epoch_s / 86400L
  let rem = epoch_s % 86400L
  let hour = (rem / 3600L).to_int()
  let min = (rem % 3600L / 60L).to_int()
  let sec = (rem % 60L).to_int()
  let z = days + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let day = (doy - (153L * mp + 2L) / 5L + 1L).to_int()
  let month = (if mp < 10L { mp + 3L } else { mp - 9L }).to_int()
  let year = (if month <= 2 { y + 1L } else { y }).to_int()
  if year < 1970 || year > 9999 {
    return Err("year out of 4-digit ISO-8601 range: " + year.to_string())
  }
  let sb = StringBuilder()
  write_zero_padded(sb, year, 4)
  sb.write_char('-')
  write_zero_padded(sb, month, 2)
  sb.write_char('-')
  write_zero_padded(sb, day, 2)
  sb.write_char('T')
  write_zero_padded(sb, hour, 2)
  sb.write_char(':')
  write_zero_padded(sb, min, 2)
  sb.write_char(':')
  write_zero_padded(sb, sec, 2)
  sb.write_char('Z')
  Ok(sb.to_string())
}

///|
/// Parses and verifies a raw Warden clearing tick JSON payload exclusively from
/// its SHA-256-checked raw bytes (`Q08-14`, `Q08-15`, `Q08-19`, `Q08-25`).
/// Never accepts separate caller-supplied struct fields alongside raw bytes.
pub fn parse_verified_tick_bytes(
  raw_tick_json : String,
  expected_sha256 : String,
) -> Result[TickReceipt, String] {
  if !is_sha256(expected_sha256) {
    return Err("tick expected_sha256 is not a valid 64-hex SHA-256")
  }
  let actual_sha = q08_sha256_utf8_hex(raw_tick_json)
  if actual_sha != expected_sha256 {
    return Err(
      "tick raw bytes SHA-256 mismatch: expected " +
      expected_sha256 +
      ", computed " +
      actual_sha,
    )
  }
  let time_findings = lint_json_time_fields_int64(raw_tick_json)
  if !time_findings.is_empty() {
    return Err("tick JSON failed Int64 time lint: " + time_findings[0].message)
  }
  let parsed = @json.parse(
    raw_tick_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err("invalid tick JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("tick JSON root must be object")
  }
  let tick_id = match j_req_str(obj, "tick_id") {
    Ok(s) if valid_identity(s) => s
    Ok(s) => return Err("invalid tick_id: " + s)
    Err(e) => return Err(e)
  }
  let started_at_s = match j_req_i64_epoch(obj, "started_at_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let finished_at_s = match j_req_i64_epoch(obj, "finished_at_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match j_req_str(obj, "tree") {
    Ok(s) if is_git_oid(s) => s
    Ok(s) => return Err("tick tree must be a valid 40..64-hex git OID, got: " + s)
    Err(e) => return Err(e)
  }
  match obj.get("tree_oid") {
    None => ()
    Some(String(alt_tree)) if alt_tree == tree_oid => ()
    Some(_) =>
      return Err("tick JSON has conflicting tree and tree_oid fields")
  }
  let toolchain_digest = match j_req_str(obj, "toolchain_digest") {
    Ok(s) if is_sha256(s) => s
    Ok(s) => return Err("invalid tick toolchain_digest: " + s)
    Err(e) => return Err(e)
  }
  let flat_stop : Bool? = match obj.get("host_stop_present") {
    None => None
    Some(True) => Some(true)
    Some(False) => Some(false)
    Some(_) => return Err("tick host_stop_present must be boolean")
  }
  let nested_stop : Bool? = match obj.get("host") {
    None => None
    Some(Object(host_obj)) =>
      match host_obj.get("stop_flag_present") {
        None => None
        Some(True) => Some(true)
        Some(False) => Some(false)
        Some(_) => return Err("tick host.stop_flag_present must be boolean")
      }
    Some(_) => return Err("tick host field must be JSON object")
  }
  let host_stop_present = match (flat_stop, nested_stop) {
    (Some(a), Some(b)) =>
      if a != b {
        return Err(
          "tick JSON has conflicting host_stop_present and host.stop_flag_present",
        )
      } else {
        a
      }
    (Some(a), None) => a
    (None, Some(b)) => b
    (None, None) =>
      return Err(
        "tick JSON missing required host_stop_present (or host.stop_flag_present)",
      )
  }
  let findings : Array[UnifiedWardenFinding] = []
  let mut decoded_crit = 0
  let mut decoded_high = 0
  match obj.get("findings") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(f_obj) =>
            match parse_tick_finding_obj(f_obj) {
              Ok(f) => {
                if f.severity == Critical {
                  decoded_crit += 1
                } else if f.severity == High {
                  decoded_high += 1
                }
                findings.push(f)
              }
              Err(e) => return Err("invalid finding in tick JSON: " + e)
            }
          _ => return Err("non-object entry in tick findings array")
        }
      }
    _ => return Err("missing or non-array field: findings")
  }
  match obj.get("counts") {
    None => ()
    Some(Object(cnt_obj)) => {
      match cnt_obj.get("critical") {
        None => ()
        Some(_) =>
          match j_req_int(cnt_obj, "critical") {
            Ok(c) if c == decoded_crit => ()
            Ok(c) =>
              return Err(
                "tick counts.critical (" +
                c.to_string() +
                ") contradicts decoded findings (" +
                decoded_crit.to_string() +
                ")",
              )
            Err(e) => return Err(e)
          }
      }
      match cnt_obj.get("high") {
        None => ()
        Some(_) =>
          match j_req_int(cnt_obj, "high") {
            Ok(h) if h == decoded_high => ()
            Ok(h) =>
              return Err(
                "tick counts.high (" +
                h.to_string() +
                ") contradicts decoded findings (" +
                decoded_high.to_string() +
                ")",
              )
            Err(e) => return Err(e)
          }
      }
    }
    Some(_) => return Err("tick counts field must be JSON object")
  }
  match obj.get("gate_pass") {
    None => ()
    Some(True) =>
      if host_stop_present || decoded_crit > 0 || decoded_high > 0 {
        return Err(
          "tick gate_pass=true contradicts host_stop_present or CRITICAL/HIGH findings",
        )
      }
    Some(False) =>
      if !host_stop_present && findings.is_empty() {
        return Err(
          "tick gate_pass=false contradicts empty findings and host_stop_present=false",
        )
      }
    Some(_) => return Err("tick gate_pass must be boolean")
  }
  Ok({
    tick_id,
    started_at_s,
    finished_at_s,
    tree_oid,
    toolchain_digest,
    raw_bytes: raw_tick_json,
    expected_sha256,
    host_stop_present,
    findings,
  })
}

///|
/// Authoritative git repository tree resolver for live arming lint (`Q08-24`, `W1-11`).
/// Production code binds `HostRepoTreeResolver` backed by zero-shell POSIX `git rev-parse`.
pub(open) trait RepoTreeResolver {
  resolve_head_tree(Self, repo_root : String) -> Result[String, String]
  resolve_rev_tree(Self, repo_root : String, rev : String) -> Result[String, String]
}

///|
/// Coordinator-owned live git repository tree resolver backed by `resolve_repo_tree_oid`
/// and `resolve_repo_rev_tree_oid`.
pub struct HostRepoTreeResolver {
  priv _tag : Unit
}

///|
pub fn HostRepoTreeResolver::new() -> HostRepoTreeResolver {
  { _tag: () }
}

///|
pub impl RepoTreeResolver for HostRepoTreeResolver with resolve_head_tree(
  _self,
  repo_root,
) {
  resolve_repo_tree_oid(repo_root)
}

///|
pub impl RepoTreeResolver for HostRepoTreeResolver with resolve_rev_tree(
  _self,
  repo_root,
  rev,
) {
  resolve_repo_rev_tree_oid(repo_root, rev)
}

///|
/// Explicit native coordinator lint mode (`W1-11`).
#derive(Eq, Debug)
pub(all) enum LintMode {
  LiveArming
  PlanOnly
  HistoricalFixture
}

///|
pub fn LintMode::to_tag(self : LintMode) -> String {
  match self {
    LiveArming => "live-arming"
    PlanOnly => "plan-only"
    HistoricalFixture => "historical-fixture"
  }
}

///|
/// Public validator for a lowercase 40..64-hex non-zero git OID (`Q08-24`).
pub fn is_valid_git_oid(value : String) -> Bool {
  is_git_oid(value)
}

///|
/// Package-private parser and verifier for a versioned nested `selune-coordinator-tick0/2`
/// receipt JSON paired with its referenced raw `selune.warden.tick.v1` report bytes
/// (`Q08-24`, `Q08-25`). Requires a mandatory `expected_tree_oid` (never skipped) and
/// constructs `Tick0Receipt` exclusively from verified bytes.
fn parse_and_verify_nested_tick0_bundle(
  raw_receipt_json : String,
  expected_receipt_sha256 : String,
  raw_tick_report_json : String,
  expected_tree_oid : String,
  live_rev_binding? : (&RepoTreeResolver, String),
) -> Result[Tick0Receipt, Array[CoordFinding]] {
  if !is_sha256(expected_receipt_sha256) {
    return Err([
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt expected SHA-256 is not a valid 64-hex SHA-256",
      ),
    ])
  }
  let actual_receipt_sha = q08_sha256_utf8_hex(raw_receipt_json)
  if actual_receipt_sha != expected_receipt_sha256 {
    return Err([
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt bytes SHA-256 mismatch: expected " +
        expected_receipt_sha256 +
        ", computed " +
        actual_receipt_sha,
      ),
    ])
  }
  let rcpt_time_findings = lint_json_time_fields_int64(raw_receipt_json)
  if !rcpt_time_findings.is_empty() {
    return Err(rcpt_time_findings)
  }
  let parsed_rcpt = @json.parse(
    raw_receipt_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "invalid Tick-0 Receipt JSON: " + err.to_string(),
        ),
      ])
  }
  let obj = match parsed_rcpt {
    Object(m) => m
    _ =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Receipt root must be JSON object",
        ),
      ])
  }
  let schema = match j_req_str(obj, "schema") {
    Ok(s) => s
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  if schema != TICK0_RECEIPT_SCHEMA {
    return Err([
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt requires schema '" +
        TICK0_RECEIPT_SCHEMA +
        "', got '" +
        schema +
        "'",
      ),
    ])
  }
  let ok_flag = match j_req_bool(obj, "ok") {
    Ok(b) => b
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let run_id = match j_req_str(obj, "run_id") {
    Ok(s) => s
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let warden_id = match j_req_str(obj, "warden_id") {
    Ok(s) => s
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let observed_at_s = match j_req_i64_epoch(obj, "observed_at_s") {
    Ok(v) => v
    Err(e) => return Err([coord_finding("WD-TICK0-ARMING", Critical, e)])
  }
  let wt_obj = match obj.get("warden_tick") {
    Some(Object(m)) => m
    _ =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Receipt missing required nested warden_tick object",
        ),
      ])
  }
  let tick_report_path = match j_req_str(wt_obj, "path") {
    Ok(s) if !s.trim().is_empty() => s
    Ok(_) =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 warden_tick.path must be non-empty",
        ),
      ])
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }
  let tick_report_sha256 = match j_req_str(wt_obj, "sha256") {
    Ok(s) if is_sha256(s) => s
    Ok(s) =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 warden_tick.sha256 is not a valid 64-hex SHA-256: " + s,
        ),
      ])
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }
  let gate_pass = match j_req_bool(wt_obj, "gate_pass") {
    Ok(b) => b
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }
  let critical_count = match j_req_int(wt_obj, "critical") {
    Ok(v) => v
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }
  let high_count = match j_req_int(wt_obj, "high") {
    Ok(v) => v
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }
  let scope = match j_req_str(wt_obj, "scope") {
    Ok(s) if !s.trim().is_empty() => s
    Ok(_) =>
      return Err([
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 warden_tick.scope must be non-empty",
        ),
      ])
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }
  let tree_oid = match j_req_str(wt_obj, "tree") {
    Ok(s) => s
    Err(e) =>
      return Err([
        coord_finding("WD-TICK0-ARMING", Critical, "warden_tick." + e),
      ])
  }

  let findings : Array[CoordFinding] = []
  if !valid_identity(run_id) || !valid_identity(warden_id) {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt has invalid run_id or warden_id",
      ),
    )
  }
  if !ok_flag || !gate_pass || critical_count != 0 || high_count != 0 {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt requires ok=true, warden_tick.gate_pass=true, critical=0, high=0",
      ),
    )
  }
  if !is_git_oid(tree_oid) {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 warden_tick.tree is not a valid 40..64-hex git OID: " + tree_oid,
      ),
    )
  }
  if !is_git_oid(expected_tree_oid) || tree_oid != expected_tree_oid {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt tree mismatch: expected " +
        expected_tree_oid +
        ", got " +
        tree_oid,
      ),
    )
  }

  // Verify referenced raw Warden tick report bytes (SHA-256 parity + full field parity)
  let actual_report_sha = q08_sha256_utf8_hex(raw_tick_report_json)
  if actual_report_sha != tick_report_sha256 {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 referenced Warden report SHA-256 mismatch: expected " +
        tick_report_sha256 +
        ", computed " +
        actual_report_sha,
      ),
    )
    return Err(findings)
  }
  let report_time_findings = lint_json_time_fields_int64(raw_tick_report_json)
  if !report_time_findings.is_empty() {
    for tf in report_time_findings {
      findings.push(tf)
    }
    return Err(findings)
  }
  let parsed_report = @json.parse(
    raw_tick_report_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => {
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "invalid Tick-0 Warden report JSON: " + err.to_string(),
        ),
      )
      return Err(findings)
    }
  }
  let rep_obj = match parsed_report {
    Object(m) => m
    _ => {
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report root must be JSON object",
        ),
      )
      return Err(findings)
    }
  }
  let rep_schema = match j_req_str(rep_obj, "schema") {
    Ok(s) => s
    Err(e) => {
      findings.push(
        coord_finding("WD-TICK0-ARMING", Critical, "warden report " + e),
      )
      return Err(findings)
    }
  }
  if rep_schema != WARDEN_TICK_REPORT_SCHEMA {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Warden report requires schema '" +
        WARDEN_TICK_REPORT_SCHEMA +
        "', got '" +
        rep_schema +
        "'",
      ),
    )
  }
  let rep_gate_pass = match j_req_bool(rep_obj, "gate_pass") {
    Ok(b) => b
    Err(e) => {
      findings.push(
        coord_finding("WD-TICK0-ARMING", Critical, "warden report " + e),
      )
      return Err(findings)
    }
  }
  if !rep_gate_pass || rep_gate_pass != gate_pass {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Warden report gate_pass must be true and match warden_tick.gate_pass",
      ),
    )
  }
  let counts_obj = match rep_obj.get("counts") {
    Some(Object(m)) => m
    _ => {
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report missing required counts object",
        ),
      )
      return Err(findings)
    }
  }
  let rep_crit = match j_req_int(counts_obj, "critical") {
    Ok(v) => v
    Err(e) => {
      findings.push(
        coord_finding("WD-TICK0-ARMING", Critical, "warden report counts." + e),
      )
      return Err(findings)
    }
  }
  let rep_high = match j_req_int(counts_obj, "high") {
    Ok(v) => v
    Err(e) => {
      findings.push(
        coord_finding("WD-TICK0-ARMING", Critical, "warden report counts." + e),
      )
      return Err(findings)
    }
  }
  if rep_crit != 0 ||
    rep_high != 0 ||
    rep_crit != critical_count ||
    rep_high != high_count {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Warden report counts.critical/high must be 0 and match warden_tick",
      ),
    )
  }
  let host_obj = match rep_obj.get("host") {
    Some(Object(m)) => m
    _ => {
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report missing required host object",
        ),
      )
      return Err(findings)
    }
  }
  let dirty_count = match j_req_int(host_obj, "dirty_count") {
    Ok(v) => v
    Err(e) => {
      findings.push(
        coord_finding("WD-TICK0-ARMING", Critical, "warden report host." + e),
      )
      return Err(findings)
    }
  }
  if dirty_count != 0 {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Warden report requires clean checkout (host.dirty_count == 0)",
      ),
    )
  }
  match host_obj.get("stop_flag_present") {
    Some(False) => ()
    Some(True) =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report has host.stop_flag_present=true",
        ),
      )
    None =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report missing required host.stop_flag_present boolean",
        ),
      )
    Some(_) =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report host.stop_flag_present must be boolean",
        ),
      )
  }
  let rep_scope = match rep_obj.get("scope") {
    None => "all"
    Some(String(s)) => s
    Some(_) => {
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report scope must be string",
        ),
      )
      ""
    }
  }
  if rep_scope != scope {
    findings.push(
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Warden report scope '" +
        rep_scope +
        "' differs from warden_tick.scope '" +
        scope +
        "'",
      ),
    )
  }
  let mut report_explicit_tree_verified = false
  match rep_obj.get("tree") {
    None => ()
    Some(String(rt)) if rt == tree_oid && rt == expected_tree_oid =>
      report_explicit_tree_verified = true
    Some(_) =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report tree differs from expected tree / warden_tick.tree",
        ),
      )
  }
  match host_obj.get("tree") {
    None => ()
    Some(String(ht)) if ht == tree_oid && ht == expected_tree_oid =>
      report_explicit_tree_verified = true
    Some(_) =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report host.tree differs from expected tree / warden_tick.tree",
        ),
      )
  }
  match host_obj.get("git_tree") {
    None => ()
    Some(String(gt)) if gt == tree_oid && gt == expected_tree_oid =>
      report_explicit_tree_verified = true
    Some(_) =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report host.git_tree differs from expected tree / warden_tick.tree",
        ),
      )
  }
  match live_rev_binding {
    None => ()
    Some((resolver, repo_root)) =>
      match host_obj.get("git_head") {
        Some(String(git_head)) =>
          if git_head.trim().is_empty() {
            findings.push(
              coord_finding(
                "WD-TICK0-ARMING",
                Critical,
                "Tick-0 Warden report host.git_head must be non-empty in live-arming mode",
              ),
            )
          } else {
            match resolver.resolve_rev_tree(repo_root, git_head) {
              Err(e) =>
                findings.push(
                  coord_finding(
                    "WD-TICK0-ARMING",
                    Critical,
                    "Tick-0 Warden report host.git_head '" +
                    git_head +
                    "' failed live tree resolution: " +
                    e,
                  ),
                )
              Ok(resolved_head_tree) =>
                if resolved_head_tree != expected_tree_oid {
                  findings.push(
                    coord_finding(
                      "WD-TICK0-ARMING",
                      Critical,
                      "Tick-0 Warden report host.git_head '" +
                      git_head +
                      "' resolves to tree " +
                      resolved_head_tree +
                      ", expected live repository tree " +
                      expected_tree_oid,
                    ),
                  )
                }
            }
          }
        Some(_) =>
          findings.push(
            coord_finding(
              "WD-TICK0-ARMING",
              Critical,
              "Tick-0 Warden report host.git_head must be a string",
            ),
          )
        None =>
          if !report_explicit_tree_verified {
            findings.push(
              coord_finding(
                "WD-TICK0-ARMING",
                Critical,
                "Tick-0 Warden report lacks host.git_head and host.git_tree/tree to bind report to live repository tree",
              ),
            )
          }
      }
  }
  match rep_obj.get("findings") {
    None => ()
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(f_obj) =>
            match parse_tick_finding_obj(f_obj) {
              Ok(f) =>
                if f.severity == Critical || f.severity == High {
                  findings.push(
                    coord_finding(
                      "WD-TICK0-ARMING",
                      Critical,
                      "Tick-0 Warden report findings contains blocking CRITICAL/HIGH entry: " +
                      f.finding_id,
                    ),
                  )
                }
              Err(e) =>
                findings.push(
                  coord_finding(
                    "WD-TICK0-ARMING",
                    Critical,
                    "Tick-0 Warden report contains invalid finding entry: " + e,
                  ),
                )
            }
          _ =>
            findings.push(
              coord_finding(
                "WD-TICK0-ARMING",
                Critical,
                "Tick-0 Warden report findings array contains non-object entry",
              ),
            )
        }
      }
    Some(_) =>
      findings.push(
        coord_finding(
          "WD-TICK0-ARMING",
          Critical,
          "Tick-0 Warden report findings field must be JSON array",
        ),
      )
  }
  match j_req_str(rep_obj, "timestamp_utc") {
    Err(e) =>
      findings.push(
        coord_finding("WD-TICK0-ARMING", Critical, "warden report " + e),
      )
    Ok(ts_raw) =>
      match parse_utc_iso8601_s(ts_raw) {
        Err(e) =>
          findings.push(coord_finding("WD-TICK0-ARMING", Critical, e))
        Ok(tick_s) =>
          if tick_s > observed_at_s + 300L || observed_at_s - tick_s > 900L {
            findings.push(
              coord_finding(
                "WD-TICK0-ARMING",
                Critical,
                "Tick-0 Warden report timestamp_utc is outside 15-minute window of receipt observed_at_s",
              ),
            )
          }
      }
  }
  if !findings.is_empty() {
    return Err(findings)
  }
  Ok({
    schema,
    run_id,
    warden_id,
    observed_at_s,
    tree_oid,
    tick_report_path,
    tick_report_sha256,
    scope,
    raw_bytes: raw_receipt_json,
    recorded_sha256: expected_receipt_sha256,
    gate_pass,
    critical_count,
    high_count,
    dirty_count,
  })
}

///|
/// Native lint check for a versioned nested `selune-coordinator-tick0/2` receipt
/// paired with its referenced raw `selune.warden.tick.v1` tick report bytes (`Q08-24`, `Q08-25`).
/// Verifies receipt SHA-256, Int64 timestamps, nested `warden_tick` fields, referenced
/// tick report bytes SHA-256 parity, clean verdict (`gate_pass=true, critical=0, high=0,
/// dirty_count=0`), matching `tree`, and freshness against `clock_now_s` (`<= 900s`).
pub fn lint_tick0_receipt_json(
  raw_receipt_json : String,
  expected_receipt_sha256 : String,
  raw_tick_report_json : String,
  expected_tree_oid : String,
  clock_now_s : Int64,
) -> Result[Tick0Receipt, Array[CoordFinding]] {
  let receipt = match
    parse_and_verify_nested_tick0_bundle(
      raw_receipt_json,
      expected_receipt_sha256,
      raw_tick_report_json,
      expected_tree_oid,
    ) {
    Ok(r) => r
    Err(fs) => return Err(fs)
  }
  if receipt.observed_at_s < 0L ||
    clock_now_s < 0L ||
    receipt.observed_at_s > clock_now_s ||
    clock_now_s - receipt.observed_at_s > TICK0_MAX_AGE_SEC {
    return Err([
      coord_finding(
        "WD-TICK0-ARMING",
        Critical,
        "Tick-0 Receipt observed_at_s invalid or outside freshness window (900s)",
      ),
    ])
  }
  Ok(receipt)
}

///|
/// Structural plan-only native lint (no Tick-0 bundle verification; NEVER counts
/// as live arming verification, `W1-11`).
pub fn lint_gameplan_plan_only_json(raw_plan_json : String) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  for tf in lint_json_time_fields_int64(raw_plan_json) {
    findings.push(tf)
  }
  let any_plan = match parse_any_gameplan_json(raw_plan_json) {
    Ok(g) => g
    Err(e) => {
      findings.push(coord_finding("WD-COORD-005", Critical, e))
      return findings
    }
  }
  for f in any_plan.lint() {
    findings.push(f)
  }
  findings
}

///|
/// Package-private shared verifier for gameplan + nested Tick-0/2 bundle bound
/// to a mandatory `expected_tree_oid` (plus optional live git rev resolver).
fn lint_gameplan_with_tick0_internal(
  raw_plan_json : String,
  raw_receipt_json : String,
  raw_tick_report_json : String,
  expected_tree_oid : String,
  clock_now_s : Int64?,
  live_rev_binding : (&RepoTreeResolver, String)?,
) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  for tf in lint_json_time_fields_int64(raw_plan_json) {
    findings.push(tf)
  }
  let any_plan = match parse_any_gameplan_json(raw_plan_json) {
    Ok(g) => g
    Err(e) => {
      findings.push(coord_finding("WD-COORD-005", Critical, e))
      return findings
    }
  }
  let gp = any_plan.plan()
  for f in any_plan.lint() {
    findings.push(f)
  }
  match
    parse_and_verify_nested_tick0_bundle(
      raw_receipt_json,
      gp.tick0_receipt_sha256,
      raw_tick_report_json,
      expected_tree_oid,
      live_rev_binding?=live_rev_binding,
    ) {
    Err(rcpt_findings) =>
      for rf in rcpt_findings {
        findings.push(rf)
      }
    Ok(receipt) => {
      if receipt.run_id != gp.run_id {
        findings.push(
          coord_finding(
            "WD-TICK0-ARMING",
            Critical,
            "Tick-0 Receipt run_id '" +
            receipt.run_id +
            "' differs from gameplan run_id '" +
            gp.run_id +
            "'",
          ),
        )
      }
      let has_matching_warden = gp.cells
        .iter()
        .any(fn(c) { c.role == Warden && c.id == receipt.warden_id })
      if !has_matching_warden {
        findings.push(
          coord_finding(
            "WD-TICK0-ARMING",
            Critical,
            "Tick-0 Receipt warden_id '" +
            receipt.warden_id +
            "' does not match any Warden cell in gameplan",
          ),
        )
      }
      if receipt.observed_at_s > gp.last_heartbeat_s {
        findings.push(
          coord_finding(
            "WD-TICK0-ARMING",
            Critical,
            "Tick-0 Receipt observed_at_s exceeds gameplan last_heartbeat_s",
          ),
        )
      }
      match clock_now_s {
        Some(now_s) =>
          if now_s < 0L || receipt.observed_at_s > now_s {
            findings.push(
              coord_finding(
                "WD-TICK0-ARMING",
                Critical,
                "Tick-0 Receipt observed_at_s is in the future relative to coordinator clock",
              ),
            )
          }
        None => ()
      }
    }
  }
  findings
}

///|
/// Historical fixture verification binding a `gameplan.json` payload to its nested
/// `selune-coordinator-tick0/2` receipt and referenced `selune.warden.tick.v1` report
/// against an explicit mandatory `historical_tree_oid` (`Q08-24`, `Q08-25`, `W1-11`).
/// Never counts as live arming verification.
pub fn lint_gameplan_historical_fixture_json(
  raw_plan_json : String,
  raw_receipt_json : String,
  raw_tick_report_json : String,
  historical_tree_oid : String,
  clock_now_s? : Int64,
) -> Array[CoordFinding] {
  lint_gameplan_with_tick0_internal(
    raw_plan_json,
    raw_receipt_json,
    raw_tick_report_json,
    historical_tree_oid,
    clock_now_s,
    None,
  )
}

///|
/// Native lint binding a `gameplan.json` payload to its nested `selune-coordinator-tick0/2`
/// receipt JSON and referenced `selune.warden.tick.v1` report bytes with a REQUIRED
/// `expected_tree_oid` (never optional / never skipped, `Q08-24`, `Q08-25`).
pub fn lint_gameplan_with_tick0_json(
  raw_plan_json : String,
  raw_receipt_json : String,
  raw_tick_report_json : String,
  expected_tree_oid : String,
  clock_now_s? : Int64,
) -> Array[CoordFinding] {
  lint_gameplan_historical_fixture_json(
    raw_plan_json,
    raw_receipt_json,
    raw_tick_report_json,
    expected_tree_oid,
    clock_now_s?,
  )
}

///|
/// Live arming lint with an explicit `RepoTreeResolver` (used by CLI dispatcher
/// with `HostRepoTreeResolver::new()` and by deterministic whitebox tests).
/// Independently resolves `HEAD^{tree}` at `repo_root` — NEVER trusts a caller-
/// supplied expected tree and NEVER skips tree verification (`Q08-24`, `W1-11`).
pub fn lint_gameplan_live_arming_with_resolver(
  raw_plan_json : String,
  raw_receipt_json : String,
  raw_tick_report_json : String,
  resolver : &RepoTreeResolver,
  repo_root? : String = ".",
  clock_now_s? : Int64,
) -> (String, Array[CoordFinding]) {
  let live_tree = match resolver.resolve_head_tree(repo_root) {
    Ok(t) if is_git_oid(t) => t
    Ok(bad) =>
      return (
        "",
        [
          coord_finding(
            "WD-TICK0-ARMING",
            Critical,
            "Resolved live repository tree is not a valid git OID: " + bad,
          ),
        ],
      )
    Err(e) =>
      return (
        "",
        [
          coord_finding(
            "WD-TICK0-ARMING",
            Critical,
            "Live arming lint failed to resolve independent repository HEAD^{tree} at '" +
            repo_root +
            "': " +
            e,
          ),
        ],
      )
  }
  let findings = lint_gameplan_with_tick0_internal(
    raw_plan_json,
    raw_receipt_json,
    raw_tick_report_json,
    live_tree,
    clock_now_s,
    Some((resolver, repo_root)),
  )
  (live_tree, findings)
}

///|
/// Live arming lint using the coordinator's authoritative `HostRepoTreeResolver`
/// to independently resolve `HEAD^{tree}` at `repo_root` (`Q08-24`, `W1-11`).
pub fn lint_gameplan_live_arming_json(
  raw_plan_json : String,
  raw_receipt_json : String,
  raw_tick_report_json : String,
  repo_root? : String = ".",
  clock_now_s? : Int64,
) -> (String, Array[CoordFinding]) {
  lint_gameplan_live_arming_with_resolver(
    raw_plan_json,
    raw_receipt_json,
    raw_tick_report_json,
    HostRepoTreeResolver::new(),
    repo_root~,
    clock_now_s?,
  )
}

///|
fn is_time_field_key(key : String) -> Bool {
  key.has_suffix("_s") ||
  key.has_suffix("_epoch_s") ||
  key == "timestamp" ||
  key == "observed_at" ||
  key == "expires_at" ||
  key == "started_at" ||
  key == "finished_at" ||
  key == "last_heartbeat" ||
  key == "last_progress" ||
  key == "created_at" ||
  key == "updated_at"
}

///|
fn walk_json_time_fields(
  value : Json,
  path : String,
  findings : Array[CoordFinding],
) -> Unit {
  match value {
    Object(map) =>
      for entry in map {
        let (k, v) = entry
        let child_path = if path.is_empty() { k } else { path + "." + k }
        if is_time_field_key(k) {
          match v {
            Number(_, repr=Some(raw_num)) =>
              match parse_i64_epoch_str(raw_num) {
                Ok(_) => ()
                Err(err) =>
                  findings.push(
                    coord_finding(
                      "WD-COORD-005",
                      Critical,
                      "Invalid Int64 epoch timestamp at " +
                      child_path +
                      ": " +
                      err,
                    ),
                  )
              }
            _ =>
              findings.push(
                coord_finding(
                  "WD-COORD-005",
                  Critical,
                  "Time field at " +
                  child_path +
                  " must be Int64 epoch seconds integer",
                ),
              )
          }
        } else {
          walk_json_time_fields(v, child_path, findings)
        }
      }
    Array(items) =>
      for i in 0..<items.length() {
        walk_json_time_fields(
          items[i],
          path + "[" + i.to_string() + "]",
          findings,
        )
      }
    _ => ()
  }
}

///|
/// Native lint checker verifying that every time field in a JSON gameplan or
/// receipt bundle uses Int64 epoch seconds (no date strings, no floats, no
/// scientific notation, no negatives, no Int64 overflow) (`Q08-25`).
pub fn lint_json_time_fields_int64(raw_json : String) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  let parsed = @json.parse(
    raw_json,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => {
      findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Invalid JSON during Int64 time lint: " + err.to_string(),
        ),
      )
      return findings
    }
  }
  walk_json_time_fields(parsed, "", findings)
  findings
}

///|
/// Node in the cell blocker graph (`Q08-26`).
#derive(Eq, Debug)
pub(all) struct BlockerNode {
  cell_id : String
  blocked_by : Array[String]
}

///|
/// Native lint checker verifying that the cell blocker graph is acyclic (`Q08-26`).
/// Uses deterministic Kahn topological ordering; catches self-loops, 2-cycles,
/// multi-node cycles, duplicate node ids, and dangling blocker references.
pub fn lint_blocker_graph(
  nodes : Array[BlockerNode],
) -> (Array[String], Array[CoordFinding]) {
  let findings : Array[CoordFinding] = []
  let n = nodes.length()
  let id_to_idx : Map[String, Int32] = Map([])
  for i in 0..<n {
    let cid = nodes[i].cell_id
    if !valid_identity(cid) {
      findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Invalid cell_id in blocker graph at index " + i.to_string(),
        ),
      )
      continue
    }
    if id_to_idx.contains(cid) {
      findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Duplicate cell_id in blocker graph: " + cid,
        ),
      )
    } else {
      id_to_idx[cid] = i
    }
  }
  let indeg = FixedArray::make(n, 0)
  let adj : Array[Array[Int32]] = Array::makei(n, fn(_) { [] })
  for i in 0..<n {
    let node = nodes[i]
    let seen : Map[String, Bool] = Map([])
    for dep in node.blocked_by {
      if seen.contains(dep) {
        findings.push(
          coord_finding(
            "WD-COORD-005",
            Critical,
            "Duplicate blocker edge " + dep + " on cell " + node.cell_id,
          ),
        )
        continue
      }
      seen[dep] = true
      if dep == node.cell_id {
        findings.push(
          coord_finding(
            "WD-COORD-005",
            Critical,
            "Self-blocking cycle on cell " + node.cell_id,
          ),
        )
        indeg[i] = indeg[i] + 1
      } else {
        match id_to_idx.get(dep) {
          None =>
            findings.push(
              coord_finding(
                "WD-COORD-005",
                Critical,
                "Dangling blocker " + dep + " on cell " + node.cell_id,
              ),
            )
          Some(dep_idx) => {
            adj[dep_idx].push(i)
            indeg[i] = indeg[i] + 1
          }
        }
      }
    }
  }
  let ready : Array[Int32] = []
  for i in 0..<n {
    if indeg[i] == 0 {
      ready.push(i)
    }
  }
  let topo : Array[String] = []
  while !ready.is_empty() {
    let mut best_pos = 0
    for k in 1..<ready.length() {
      if nodes[ready[k]].cell_id < nodes[ready[best_pos]].cell_id {
        best_pos = k
      }
    }
    let u = ready[best_pos]
    let last = ready.length() - 1
    ready[best_pos] = ready[last]
    let _ = ready.pop()
    topo.push(nodes[u].cell_id)
    for v in adj[u] {
      indeg[v] = indeg[v] - 1
      if indeg[v] == 0 {
        ready.push(v)
      }
    }
  }
  if topo.length() < n {
    let cyc = StringBuilder()
    let mut first = true
    for i in 0..<n {
      if indeg[i] > 0 {
        if !first {
          cyc.write_string(", ")
        }
        first = false
        cyc.write_string(nodes[i].cell_id)
      }
    }
    findings.push(
      coord_finding(
        "WD-COORD-005",
        Critical,
        "Blocker graph cycle detected involving cells: " + cyc.to_string(),
      ),
    )
  }
  (topo, findings)
}

///|
/// Collects all transitive blocker dependencies of `start_id` using BFS.
fn transitive_blockers(
  start_id : String,
  cell_map : Map[String, UnifiedCell],
) -> Map[String, Bool] {
  let visited : Map[String, Bool] = Map([])
  let queue : Array[String] = []
  match cell_map.get(start_id) {
    Some(c) =>
      for dep in c.blocked_by {
        if !visited.contains(dep) {
          visited[dep] = true
          queue.push(dep)
        }
      }
    None => ()
  }
  let mut head = 0
  while head < queue.length() {
    let cur = queue[head]
    head = head + 1
    match cell_map.get(cur) {
      Some(c) =>
        for dep in c.blocked_by {
          if !visited.contains(dep) {
            visited[dep] = true
            queue.push(dep)
          }
        }
      None => ()
    }
  }
  visited
}

///|
/// Native lint checker rejecting any hold whose sole designated repair cell(s)
/// depend directly or transitively on held work (`Q08-28`, `Q08-29`).
/// Invokes proved kernel `@proofs.q08_hold_repair_viable`.
pub fn lint_self_blocking_holds(
  cells : Array[UnifiedCell],
  findings : Array[UnifiedWardenFinding],
) -> Array[CoordFinding] {
  let lint_findings : Array[CoordFinding] = []
  let cell_map : Map[String, UnifiedCell] = Map([])
  for c in cells {
    cell_map[c.cell_id] = c
  }
  for f in findings {
    let is_global_crit = f.scope_class.is_global() && f.severity == Critical
    let is_scoped_hold = !f.scope_class.is_global() &&
      (f.severity == Critical || f.severity == High) &&
      f.in_run_scope.effective_in_scope()
    if !is_global_crit && !is_scoped_hold {
      continue
    }
    // Identify cells directly held by `f` (every non-repair affected cell)
    let held : Map[String, Bool] = Map([])
    let repair_cells : Array[UnifiedCell] = []
    for c in cells {
      if c.repair_for == Some(f.finding_id) {
        repair_cells.push(c)
      } else if is_global_crit || finding_affects_paths(f.paths, c.owned_paths) {
        held[c.cell_id] = true
      }
    }
    // Check each designated repair cell's transitive blocker closure against `held`
    let mut viable_count : Int32 = 0
    for rc in repair_cells {
      let deps = transitive_blockers(rc.cell_id, cell_map)
      let mut depends_on_held = false
      for entry in deps {
        let (dep_id, _) = entry
        if held.contains(dep_id) {
          depends_on_held = true
          break
        }
      }
      if !depends_on_held {
        viable_count = viable_count + 1
      }
    }
    if !@proofs.q08_hold_repair_viable(repair_cells.length(), viable_count) {
      lint_findings.push(
        coord_finding(
          "WD-COORD-005",
          Critical,
          "Self-blocking hold detected (Q08-28): every designated repair cell for finding " +
          f.finding_id +
          " depends on held work",
        ),
      )
    }
  }
  lint_findings
}

///|
/// Extracts the function name after `::` from a cited kernel spec like
/// `"proofs/q08_prove.mbt::q08_dispatch_decision"`.
fn kernel_fn_name(cited : String) -> String {
  let len = cited.length()
  let mut sep = -1
  for i in 0..<(len - 1) {
    if cited[i].to_int() == 58 && cited[i + 1].to_int() == 58 {
      sep = i + 2
    }
  }
  if sep < 0 || sep >= len {
    return cited
  }
  let buf = StringBuilder()
  for i in sep..<len {
    buf.write_char(cited[i].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
/// Call-graph / source-binding audit verifying that production coordinator code
/// calls every proved kernel cited by the plan (`Q08-29`).
/// Detects bypassed proved kernels replaced with inline duplicate predicates.
pub fn verify_production_calls_cited_kernels(
  production_sources : Array[(String, String)],
  cited_kernels : Array[String],
) -> Array[CoordFinding] {
  let findings : Array[CoordFinding] = []
  for cited in cited_kernels {
    let fn_name = kernel_fn_name(cited)
    let call_needle = "@proofs." + fn_name + "("
    let mut found = false
    for entry in production_sources {
      let (_, src) = entry
      if src.contains(call_needle) {
        found = true
        break
      }
    }
    if !found {
      findings.push(
        coord_finding(
          "WD-SF-008",
          Critical,
          "Production coordinator code bypasses cited proved kernel " +
          cited +
          " (expected call site '" +
          call_needle +
          "')",
        ),
      )
    }
  }
  findings
}
