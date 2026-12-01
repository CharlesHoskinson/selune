///|
/// Pure MoonBit Self-Improvement Memory (SIM) model, parser, renderer,
/// prediction evaluator, metric registry parser, windowed streak evaluator,
/// and pure metric calculators (WCAG 2.1 contrast math, Veil bound & Lean proof
/// checks, stale-marker check).

///|
pub let sim_max_lines : Int = 60

///|
pub let sim_pending : String = "(pending)"

///|
pub let sim_default_window : String = "24h"

///|
pub let sim_default_window_sec : Int64 = 86400L

///|
pub let sim_due_days : Int = 3

///|
pub let sim_abandon_days : Int = 3

///|
pub let sim_fixed_windows : Int = 2

///|
pub let sim_valid_states : Array[String] = [
  "deployed", "proposed", "abandoned",
]

///|
pub let sim_known_metrics : Array[String] = [
  "parents_closed", "precut_rows_done", "review_latency_min", "fail_rate_pct",
  "procedural_fails", "integration_stall_min", "idle_seat_hours",
  "context_peak_k", "unanswered_questions", "monitor_gap_min", "lead_held_min",
  "lead_messages_day", "repeat_questions", "regen_fails",
  "rc0_receipts_no_suite", "overclaims_late", "false_clean",
  "restart_latency_min", "lanes_stopped_together", "model_drift_events",
  "rereviews_unchanged", "oom_kills", "briefs_missing_rules",
  "witness_rounds_lost", "decoupling_late", "guard_skew_boxes",
  "skill_load_failures", "codex_long_turns", "timers_lost",
  "synthesized_stamps",
]

///|
pub fn is_sim_valid_state(s : String) -> Bool {
  for x in sim_valid_states {
    if x == s {
      return true
    }
  }
  false
}

///|
pub fn is_sim_known_metric(m : String) -> Bool {
  for x in sim_known_metrics {
    if x == m {
      return true
    }
  }
  false
}

///|
pub fn is_valid_sim_id(id : String) -> Bool {
  let n = id.length()
  if n < 2 || n > 61 {
    return false
  }
  let first = id.code_unit_at(0).to_int()
  if !(is_ascii_lower(first) || is_ascii_digit(first)) {
    return false
  }
  for i = 1; i < n; i = i + 1 {
    let c = id.code_unit_at(i).to_int()
    if !(is_ascii_lower(c) || is_ascii_digit(c) || c == 45) {
      return false
    }
  }
  true
}

///|
pub fn norm_cause(s : String) -> String {
  strip_trailing_char(to_lower_ascii(one_line(s)), 46) // '.'
}

///|
pub fn tidy_text(s : String, home_dir : String) -> String {
  let mut t = one_line(s)
  if home_dir.length() > 0 {
    t = replace_all(t, home_dir + "/", "~/")
  }
  t = replace_all(t, "|", "/")
  let buf = StringBuilder()
  for ch in t {
    let code = ch.to_int()
    if code == 0x2014 || code == 0x2013 {
      buf.write_char('-')
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Return true if `s` references `held_out_tests` (case-insensitive), which is
/// forbidden in SIM memory metrics, targets, predictions, and evidence (evolve/held-out split).
pub fn references_held_out_tests(s : String) -> Bool {
  let low = to_lower_ascii(s)
  index_of(low, "held_out_tests", 0) >= 0 ||
  index_of(low, "held-out-tests", 0) >= 0
}

///|
#derive(Eq, Debug)
pub(all) struct SimPrediction {
  metric : String
  op : String
  want : Double
}

///|
#derive(Eq, Debug)
pub(all) enum SimPredictionKind {
  Scalar(SimPrediction)
  Targets(Array[String])
}

///|
#derive(Eq, Debug)
pub(all) struct TargetOutcome {
  predicted : Array[String]
  fixed : Array[String]
  missed : Array[String]
  passed : Int
  total : Int
}

///|
/// Parse a per-target prediction list such as `targets: [t1, t2, t3]` or `predicted: [t1, t2]`.
pub fn parse_target_list(raw : String) -> Result[Array[String], String] {
  let s = trim(raw)
  let body = if s.has_prefix("targets:") {
    trim(slice(s, 8, s.length()))
  } else if s.has_prefix("predicted:") {
    trim(slice(s, 10, s.length()))
  } else {
    return Err("not a target list")
  }
  if !body.has_prefix("[") || !body.has_suffix("]") {
    return Err(
      "target prediction '" + raw + "' must have form 'targets: [t1, t2, ...]'",
    )
  }
  let inner = trim(slice(body, 1, body.length() - 1))
  if inner.length() == 0 {
    return Err("target prediction '" + raw + "' must list at least one target")
  }
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for part in split_by_code(inner, 44) {
    let t = trim(part)
    if t.length() == 0 {
      return Err("target prediction '" + raw + "' contains an empty target")
    }
    if index_of(t, "|", 0) >= 0 {
      return Err("target name '" + t + "' must not contain '|'")
    }
    if !seen.contains(t) {
      seen[t] = true
      out.push(t)
    }
  }
  if out.length() == 0 {
    return Err("target prediction '" + raw + "' must list at least one target")
  }
  Ok(out)
}

///|
/// Parse either a scalar threshold prediction (`metric op value`) or a named target list
/// (`targets: [t1, t2, ...]`).
pub fn parse_prediction_any(raw : String) -> Result[SimPredictionKind, String] {
  let s = trim(raw)
  if s.has_prefix("targets:") || s.has_prefix("predicted:") {
    match parse_target_list(s) {
      Ok(ts) => Ok(Targets(ts))
      Err(msg) => Err(msg)
    }
  } else {
    match parse_prediction(s) {
      Ok(pr) => Ok(Scalar(pr))
      Err(msg) => Err(msg)
    }
  }
}

///|
fn parse_bracket_or_csv_list(raw : String) -> Array[String] {
  let mut s = trim(raw)
  if s.has_prefix("[") && s.has_suffix("]") {
    s = trim(slice(s, 1, s.length() - 1))
  }
  if s.length() == 0 {
    return []
  }
  let out : Array[String] = []
  for part in split_by_code(s, 44) {
    let t = trim(part)
    if t.length() > 0 {
      out.push(t)
    }
  }
  out
}

///|
/// Judge per-target outcomes (`fixed`, `missed`, `passed/total`) for a named target list.
/// Accepts either `fixed=a,b` / `missed=c` entries or per-target `a=pass|fixed|met|1|ok` / `c=fail|missed|0`.
pub fn judge_target_predictions(
  targets : Array[String],
  values : Array[String],
) -> Result[(String, TargetOutcome, Array[String]), String] {
  let status_map : Map[String, Bool] = Map([])
  for v in values {
    let (k_raw, found, val_raw) = partition(v, "=")
    if !found {
      continue
    }
    let k = trim(k_raw)
    let val = trim(val_raw)
    if k == "fixed" {
      for t in parse_bracket_or_csv_list(val) {
        status_map[t] = true
      }
    } else if k == "missed" {
      for t in parse_bracket_or_csv_list(val) {
        status_map[t] = false
      }
    } else {
      let low = to_lower_ascii(val)
      if low == "pass" || low == "passed" || low == "fixed" || low == "met" ||
        low == "ok" || low == "true" || low == "1" {
        status_map[k] = true
      } else if low == "fail" || low == "failed" || low == "missed" ||
        low == "false" || low == "0" {
        status_map[k] = false
      }
    }
  }
  let fixed : Array[String] = []
  let missed : Array[String] = []
  let mut unknown_cnt = 0
  for t in targets {
    match status_map.get(t) {
      Some(true) => fixed.push(t)
      Some(false) => missed.push(t)
      None => unknown_cnt = unknown_cnt + 1
    }
  }
  let passed = fixed.length()
  let total = targets.length()
  let outcome : TargetOutcome = {
    predicted: targets,
    fixed,
    missed,
    passed,
    total,
  }
  let shown : Array[String] = [
    "passed/total=" + passed.to_string() + "/" + total.to_string(),
    "fixed=[" + join_strings(fixed, ",") + "]",
    "missed=[" + join_strings(missed, ",") + "]",
  ]
  let verdict = if missed.length() > 0 {
    "missed"
  } else if unknown_cnt == 0 && total > 0 && passed == total {
    "met"
  } else {
    "unknown"
  }
  Ok((verdict, outcome, shown))
}

///|
pub fn parse_prediction(raw : String) -> Result[SimPrediction, String] {
  let s = trim(raw)
  let n = s.length()
  if n == 0 {
    return Err(
      "prediction '" +
      raw +
      "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
    )
  }
  let mut i = 0
  let c0 = s.code_unit_at(0).to_int()
  if !(is_ascii_alpha(c0) || c0 == 95) {
    return Err(
      "prediction '" +
      raw +
      "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
    )
  }
  i = 1
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if is_ascii_alnum(c) || c == 95 {
      i = i + 1
    } else {
      break
    }
  }
  let metric = slice(s, 0, i)
  while i < n && is_ws_code(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  let op_start = i
  let op = if i + 1 < n {
    let two = slice(s, i, i + 2)
    if two == "<=" || two == ">=" || two == "==" || two == "!=" {
      i = i + 2
      two
    } else {
      let one = slice(s, i, i + 1)
      if one == "<" || one == ">" {
        i = i + 1
        one
      } else {
        ""
      }
    }
  } else if i < n {
    let one = slice(s, i, i + 1)
    if one == "<" || one == ">" {
      i = i + 1
      one
    } else {
      ""
    }
  } else {
    ""
  }
  if op.length() == 0 || op_start == i {
    return Err(
      "prediction '" +
      raw +
      "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
    )
  }
  while i < n && is_ws_code(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  let val_s = slice(s, i, n)
  if val_s.length() == 0 {
    return Err(
      "prediction '" +
      raw +
      "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
    )
  }
  // Check strict numeric syntax -?\d+(?:\.\d+)?
  let mut j = 0
  if val_s.code_unit_at(0).to_int() == 45 {
    j = 1
  }
  let mut int_digits = 0
  while j < val_s.length() && is_ascii_digit(val_s.code_unit_at(j).to_int()) {
    int_digits = int_digits + 1
    j = j + 1
  }
  if int_digits == 0 {
    return Err(
      "prediction '" +
      raw +
      "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
    )
  }
  if j < val_s.length() {
    if val_s.code_unit_at(j).to_int() != 46 {
      return Err(
        "prediction '" +
        raw +
        "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
      )
    }
    j = j + 1
    let mut frac_digits = 0
    while j < val_s.length() && is_ascii_digit(val_s.code_unit_at(j).to_int()) {
      frac_digits = frac_digits + 1
      j = j + 1
    }
    if frac_digits == 0 || j != val_s.length() {
      return Err(
        "prediction '" +
        raw +
        "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
      )
    }
  }
  match parse_double_opt(val_s) {
    Some(want) => Ok({ metric, op, want })
    None =>
      Err(
        "prediction '" +
        raw +
        "' is not 'metric op value' (op is < <= > >= == !=, value a number)",
      )
  }
}

///|
pub fn eval_prediction(pred : SimPrediction, actual : Double) -> Bool {
  match pred.op {
    "<" => actual < pred.want
    "<=" => actual <= pred.want
    ">" => actual > pred.want
    ">=" => actual >= pred.want
    "==" => actual == pred.want
    "!=" => actual != pred.want
    _ => false
  }
}

///|
pub fn judge_predictions(
  preds : Array[String],
  values : Array[String],
) -> Result[(String, Array[String]), String] {
  let scalars : Array[SimPrediction] = []
  let target_lists : Array[Array[String]] = []
  for p in preds {
    match parse_prediction_any(p) {
      Ok(Scalar(pr)) => scalars.push(pr)
      Ok(Targets(ts)) => target_lists.push(ts)
      Err(e) => return Err(e)
    }
  }
  let all_targets : Array[String] = []
  let seen_t : Map[String, Bool] = Map([])
  for ts in target_lists {
    for t in ts {
      if !seen_t.contains(t) {
        seen_t[t] = true
        all_targets.push(t)
      }
    }
  }
  let shown : Array[String] = []
  let mut any_false = false
  let mut all_true = scalars.length() + all_targets.length() > 0

  if all_targets.length() > 0 {
    match judge_target_predictions(all_targets, values) {
      Err(e) => return Err(e)
      Ok((tv, _, tshown)) => {
        for s in tshown {
          shown.push(s)
        }
        if tv == "missed" {
          any_false = true
          all_true = false
        } else if tv != "met" {
          all_true = false
        }
      }
    }
  }

  if scalars.length() > 0 {
    let named : Map[String, String] = Map([])
    let named_order : Array[String] = []
    let bare : Array[String] = []
    for v in values {
      let (k, found, val) = partition(v, "=")
      if found {
        let kk = trim(k)
        if kk == "fixed" || kk == "missed" || seen_t.contains(kk) {
          continue
        }
        if !named.contains(kk) {
          named_order.push(kk)
        }
        named[kk] = trim(val)
      } else {
        bare.push(trim(v))
      }
    }
    if bare.length() > 0 {
      if scalars.length() != 1 || named_order.length() > 0 {
        return Err(
          "with more than one prediction, give each value as name=V",
        )
      }
      let m = scalars[0].metric
      named[m] = bare[0]
      named_order.push(m)
    }
    for k in named_order {
      match named.get(k) {
        Some(v) => shown.push(k + "=" + v)
        None => ()
      }
    }
    for pr in scalars {
      match named.get(pr.metric) {
        None => all_true = false
        Some(raw_v) =>
          match parse_double_opt(raw_v) {
            None => all_true = false
            Some(actual) =>
              if !eval_prediction(pr, actual) {
                any_false = true
                all_true = false
              }
          }
      }
    }
  }
  if any_false {
    Ok(("missed", shown))
  } else if all_true {
    Ok(("met", shown))
  } else {
    Ok(("unknown", shown))
  }
}

///|
pub fn parse_prov(s : String) -> Result[Map[String, String], String] {
  let raw_parts = split_by_code(s, 44) // ','
  let parts : Array[String] = []
  for p in raw_parts {
    parts.push(trim(p))
  }
  if parts.length() != 4 ||
    parts[0].length() == 0 ||
    parts[1].length() == 0 ||
    parts[2].length() == 0 ||
    parts[3].length() == 0 {
    return Err(
      "--prov needs 4 comma-separated fields date,audit,lane,model; got '" +
      s +
      "'",
    )
  }
  if !is_yyyy_mm_dd(parts[0]) {
    return Err("--prov date '" + parts[0] + "' is not YYYY-MM-DD")
  }
  for p in parts {
    if index_of(p, "|", 0) >= 0 || index_of(p, "=", 0) >= 0 {
      return Err("--prov fields must not contain '|' or '='")
    }
  }
  let out : Map[String, String] = Map([])
  out["date"] = parts[0]
  out["audit"] = parts[1]
  out["lane"] = parts[2]
  out["model"] = parts[3]
  Ok(out)
}

///|
/// Extract the raw `src ...` or `src=...` clause from a ` | `-delimited observation or recheck line.
pub fn extract_obs_src_raw(obs_val : String) -> String {
  let cols = split_by_str(obs_val, " | ")
  for i = cols.length() - 1; i >= 0; i = i - 1 {
    let c = trim(cols[i])
    if c.has_prefix("src ") {
      return trim(slice(c, 4, c.length()))
    }
    if c.has_prefix("src=") {
      return trim(slice(c, 4, c.length()))
    }
  }
  ""
}

///|
/// Extract the leading path token from a `src` clause (e.g. `llm-wiki/sim/observations/2026-11-28-collect.log`).
pub fn extract_src_path(src_raw : String) -> String {
  let s = trim(src_raw)
  let clean = if s.has_prefix("src ") || s.has_prefix("src=") {
    trim(slice(s, 4, s.length()))
  } else {
    s
  }
  let toks = split_whitespace(clean)
  if toks.length() == 0 {
    ""
  } else {
    let raw_tok = toks[0]
    // Strip optional `:line` suffix if present on path citations like `audit/round1/SUMMARY.md:99`
    let (base, has_colon, tail) = partition(raw_tok, ":")
    if has_colon && base.length() > 0 {
      match parse_int_opt(tail) {
        Some(_) => base
        None => raw_tok
      }
    } else {
      raw_tok
    }
  }
}

///|
/// Return true when an observation/recheck line carries a `backfilled=true` (or `backfilled`) marker.
pub fn is_backfilled_obs_value(val : String) -> Bool {
  for col in split_by_str(val, " | ") {
    let c = trim(col)
    if c == "backfilled=true" || c == "backfilled" {
      return true
    }
  }
  false
}

///|
/// Extract `written_at=<ISO>` from an observation/recheck line if present.
pub fn extract_written_at(val : String) -> String {
  for col in split_by_str(val, " | ") {
    let c = trim(col)
    if c.has_prefix("written_at=") {
      return trim(slice(c, 11, c.length()))
    }
  }
  ""
}

///|
#derive(Eq, Debug)
pub(all) struct SimRecheck {
  at : String
  verdict : String
  end : String
  streak : Int
  raw : String
  src_raw : String
  src_path : String
  backfilled : Bool
  written_at : String
}

///|
pub(all) struct SimAttempt {
  mut n : Int
  head : Map[String, String]
  flags : Array[String]
  fields : Array[(String, String)]
}

///|
pub fn SimAttempt::is_backfilled(self : SimAttempt) -> Bool {
  if self.head_or("backfilled", "") == "true" {
    return true
  }
  for fl in self.flags {
    if fl == "backfilled" {
      return true
    }
  }
  false
}

///|
pub fn SimAttempt::has_correction_for(self : SimAttempt, token : String) -> Bool {
  for c in self.all("correction") {
    if token.length() == 0 || index_of(c, token, 0) >= 0 {
      return true
    }
  }
  false
}

///|
pub fn SimAttempt::has_audit_exception(self : SimAttempt, audit_name : String) -> Bool {
  for c in self.all("audit_exception") {
    if audit_name.length() == 0 || index_of(c, audit_name, 0) >= 0 {
      return true
    }
  }
  for c in self.all("amendment") {
    if index_of(c, "post-close", 0) >= 0 &&
      (audit_name.length() == 0 || index_of(c, audit_name, 0) >= 0) {
      return true
    }
  }
  false
}

///|
/// Collect all declared targets from `predict: targets: [...]` and `- targets: [...]` fields.
pub fn SimAttempt::predicted_targets(self : SimAttempt) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for p in self.all("predict") {
    match parse_prediction_any(p) {
      Ok(Targets(ts)) =>
        for t in ts {
          if !seen.contains(t) {
            seen[t] = true
            out.push(t)
          }
        }
      _ => ()
    }
  }
  for tf in self.all("targets") {
    for t in parse_bracket_or_csv_list(tf) {
      if !seen.contains(t) {
        seen[t] = true
        out.push(t)
      }
    }
  }
  out
}

///|
pub fn SimAttempt::fixed_targets(self : SimAttempt) -> Array[String] {
  let out : Array[String] = []
  for f in self.all("fixed") {
    for t in parse_bracket_or_csv_list(f) {
      if !out.contains(t) {
        out.push(t)
      }
    }
  }
  out
}

///|
pub fn SimAttempt::missed_targets(self : SimAttempt) -> Array[String] {
  let out : Array[String] = []
  for m in self.all("missed") {
    for t in parse_bracket_or_csv_list(m) {
      if !out.contains(t) {
        out.push(t)
      }
    }
  }
  out
}

///|
pub fn SimAttempt::get(self : SimAttempt, k : String) -> String {
  for pair in self.fields {
    if pair.0 == k {
      return pair.1
    }
  }
  ""
}

///|
pub fn SimAttempt::all(self : SimAttempt, k : String) -> Array[String] {
  let out : Array[String] = []
  for pair in self.fields {
    if pair.0 == k {
      out.push(pair.1)
    }
  }
  out
}

///|
pub fn SimAttempt::set(self : SimAttempt, k : String, v : String) -> Unit {
  for i = 0; i < self.fields.length(); i = i + 1 {
    if self.fields[i].0 == k {
      self.fields[i] = (k, v)
      return
    }
  }
  self.fields.push((k, v))
}

///|
pub fn SimAttempt::head_or(
  self : SimAttempt,
  k : String,
  fallback : String,
) -> String {
  match self.head.get(k) {
    Some(v) => v
    None => fallback
  }
}

///|
pub fn SimAttempt::observed(self : SimAttempt) -> String {
  self.get("observed")
}

///|
pub fn SimAttempt::is_pending(self : SimAttempt) -> Bool {
  let obs = self.observed()
  obs == "" || obs == sim_pending
}

///|
pub fn SimAttempt::verdict(self : SimAttempt) -> String {
  if self.is_pending() {
    return ""
  }
  let obs = self.observed()
  let cols = split_by_str(obs, " | ")
  if cols.length() > 1 {
    trim(cols[1])
  } else {
    "unknown"
  }
}

///|
pub fn SimAttempt::is_new_format(self : SimAttempt) -> Bool {
  self.get("window").length() > 0
}

///|
pub fn SimAttempt::start_ts(self : SimAttempt) -> String {
  let dep = self.head_or("deployed_at", "")
  if dep.length() > 0 {
    dep
  } else {
    self.head_or("recorded", "")
  }
}

///|
fn extract_window_span(s : String) -> (String, String)? {
  let idx = index_of(s, "window ", 0)
  if idx < 0 {
    return None
  }
  let start = idx + 7
  let mut end = start
  while end < s.length() && !is_ws_code(s.code_unit_at(end).to_int()) {
    end = end + 1
  }
  let span = slice(s, start, end)
  let (a, found, b) = partition(span, "..")
  if found && a.length() > 0 && b.length() > 0 {
    Some((a, b))
  } else {
    None
  }
}

///|
fn extract_streak(s : String) -> Int {
  let idx = index_of(s, "streak=", 0)
  if idx < 0 {
    return 0
  }
  let start = idx + 7
  let mut end = start
  while end < s.length() && is_ascii_digit(s.code_unit_at(end).to_int()) {
    end = end + 1
  }
  match parse_int_opt(slice(s, start, end)) {
    Some(n) => n
    None => 0
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SimObservation {
  kind : String
  at : String
  epoch_sec : Int64?
  verdict : String
  recorded_streak : Int?
  raw : String
  src_raw : String
  src_path : String
  backfilled : Bool
  written_at : String
}

///|
#derive(Eq, Debug)
pub(all) struct SimWindowEvaluation {
  final_verdict : String
  valid_streak : Int
  last_counted_ts : Int64?
  last_counted_at : String
  next_eligible_at : String
  same_window_rechecks : Int
  window_sec : Int64
  window_label : String
  had_met : Bool
}

///|
/// Clamp a positive `window_sec : Int64` into `[1, 1_000_000_000]` for the proved `Int` kernel.
pub fn clamp_window_sec_i32(window_sec : Int64) -> Int {
  if window_sec <= 1L {
    1
  } else if window_sec > 1000000000L {
    1000000000
  } else {
    window_sec.to_int()
  }
}

///|
/// Clamp `elapsed_sec : Int64` into `Int` while strictly preserving
/// `(clamped >= win_i32) == (elapsed_sec >= window_sec)`.
pub fn clamp_elapsed_against_window(
  elapsed_sec : Int64,
  window_sec : Int64,
  win_i32 : Int,
) -> Int {
  if elapsed_sec >= window_sec {
    if elapsed_sec > 2000000000L {
      2000000000
    } else {
      let v = elapsed_sec.to_int()
      if v < win_i32 { win_i32 } else { v }
    }
  } else if elapsed_sec < -2000000000L {
    -2000000000
  } else {
    let v = elapsed_sec.to_int()
    if v >= win_i32 { win_i32 - 1 } else { v }
  }
}

///|
pub fn SimAttempt::window_label(self : SimAttempt) -> String {
  let w = self.get("window")
  if w.length() > 0 {
    w
  } else {
    sim_default_window
  }
}

///|
pub fn SimAttempt::window_sec(self : SimAttempt) -> Int64 {
  match parse_window_seconds(self.window_label()) {
    Ok(secs) => if secs > 0L { secs } else { sim_default_window_sec }
    Err(_) => sim_default_window_sec
  }
}

///|
fn parse_recheck_value(r : String) -> SimRecheck {
  let cols = split_by_str(r, " | ")
  let at = if cols.length() > 0 { trim(cols[0]) } else { "" }
  let verdict = if cols.length() > 1 { trim(cols[1]) } else { "unknown" }
  let end = match extract_window_span(r) {
    Some((_, b)) => b
    None => at
  }
  let streak = extract_streak(r)
  let src_raw = extract_obs_src_raw(r)
  let src_path = extract_src_path(src_raw)
  let backfilled = is_backfilled_obs_value(r)
  let written_at = extract_written_at(r)
  { at, verdict, end, streak, raw: r, src_raw, src_path, backfilled, written_at }
}

///|
pub fn SimAttempt::rechecks(self : SimAttempt) -> Array[SimRecheck] {
  let out : Array[SimRecheck] = []
  for r in self.all("recheck") {
    if r.length() > 0 {
      out.push(parse_recheck_value(r))
    }
  }
  out
}

///|
pub fn SimAttempt::recheck(self : SimAttempt) -> SimRecheck? {
  let all_rc = self.rechecks()
  if all_rc.length() == 0 {
    None
  } else {
    Some(all_rc[all_rc.length() - 1])
  }
}

///|
/// Insert a new `- recheck:` field right after existing `observed`/`recheck` lines
/// so chronological order is preserved and `- window:`/`- evidence:` remain at the end.
pub fn SimAttempt::insert_recheck(self : SimAttempt, val : String) -> Unit {
  let mut insert_at = self.fields.length()
  let mut last_obs_idx = -1
  for i = 0; i < self.fields.length(); i = i + 1 {
    let k = self.fields[i].0
    if k == "observed" || k == "recheck" {
      last_obs_idx = i
    }
  }
  if last_obs_idx >= 0 {
    insert_at = last_obs_idx + 1
  }
  let updated : Array[(String, String)] = []
  for i = 0; i < self.fields.length(); i = i + 1 {
    if i == insert_at {
      updated.push(("recheck", val))
    }
    updated.push(self.fields[i])
  }
  if insert_at >= self.fields.length() {
    updated.push(("recheck", val))
  }
  self.fields.clear()
  for pair in updated {
    self.fields.push(pair)
  }
}

///|
/// Collect all chronological observations (`observed` + all `recheck` lines) on this attempt.
pub fn SimAttempt::observations(self : SimAttempt) -> Array[SimObservation] {
  let tagged : Array[(Int64, String, Int, SimObservation)] = []
  let mut idx = 0
  if !self.is_pending() {
    let obs = self.observed()
    let cols = split_by_str(obs, " | ")
    let at = if cols.length() > 0 { trim(cols[0]) } else { "" }
    let verdict = if cols.length() > 1 { trim(cols[1]) } else { "unknown" }
    let parts = parse_iso_epoch_parts(at)
    let (key_ts, fraction) = parts.unwrap_or((9223372036854775807L, ""))
    let ts = parts.map(fn(parts) { parts.0 })
    let src_raw = extract_obs_src_raw(obs)
    let src_path = extract_src_path(src_raw)
    tagged.push(
      (
        key_ts,
        fraction,
        idx,
        {
          kind: "observed",
          at,
          epoch_sec: ts,
          verdict,
          recorded_streak: None,
          raw: obs,
          src_raw,
          src_path,
          backfilled: is_backfilled_obs_value(obs) || self.is_backfilled(),
          written_at: extract_written_at(obs),
        },
      ),
    )
    idx = idx + 1
  }
  for r in self.all("recheck") {
    if r.length() == 0 {
      continue
    }
    let rc = parse_recheck_value(r)
    let parts = parse_iso_epoch_parts(rc.at)
    let (key_ts, fraction) = parts.unwrap_or((9223372036854775807L, ""))
    let ts = parts.map(fn(parts) { parts.0 })
    let rec_st : Int? = if index_of(r, "streak=", 0) >= 0 {
      Some(rc.streak)
    } else {
      None
    }
    tagged.push(
      (
        key_ts,
        fraction,
        idx,
        {
          kind: "recheck",
          at: rc.at,
          epoch_sec: ts,
          verdict: rc.verdict,
          recorded_streak: rec_st,
          raw: r,
          src_raw: rc.src_raw,
          src_path: rc.src_path,
          backfilled: rc.backfilled,
          written_at: rc.written_at,
        },
      ),
    )
    idx = idx + 1
  }
  tagged.sort_by(fn(a, b) {
    if a.0 != b.0 {
      a.0.compare(b.0)
    } else if a.1 != b.1 {
      lex_compare(a.1, b.1)
    } else {
      a.2.compare(b.2)
    }
  })
  let out : Array[SimObservation] = []
  for item in tagged {
    out.push(item.3)
  }
  out
}

///|
/// Walk chronological observations (`observed` + `recheck` lines) and enforce the proved
/// window rule, skipping any observation rejected by `accept_obs` (for example historical lines
/// whose cited `src` path does not exist on disk).
pub fn SimAttempt::evaluate_windows_filtered(
  self : SimAttempt,
  accept_obs : (SimObservation) -> Bool,
) -> SimWindowEvaluation {
  let win_label = self.window_label()
  let win_sec = self.window_sec()
  let win_i32 = clamp_window_sec_i32(win_sec)
  let obs_list = self.observations()
  if obs_list.length() == 0 {
    return {
      final_verdict: "",
      valid_streak: 0,
      last_counted_ts: None,
      last_counted_at: "",
      next_eligible_at: "",
      same_window_rechecks: 0,
      window_sec: win_sec,
      window_label: win_label,
      had_met: false,
    }
  }
  let mut streak = 0
  let mut last_counted_ts : Int64? = None
  let mut last_counted_at = ""
  let mut same_window_rechecks = 0
  let mut final_verdict = ""
  let mut had_met = false
  for obs in obs_list {
    if !accept_obs(obs) {
      // Disqualified source (e.g. missing file on disk): cannot advance streak,
      // though a missed/regressed verdict still clears streak.
      if obs.verdict == "missed" {
        final_verdict = "missed"
        streak = 0
        last_counted_ts = None
        last_counted_at = ""
      }
      continue
    }
    let safe_st = if streak < 0 {
      0
    } else if streak >= 999999 {
      999999
    } else {
      streak
    }
    if obs.verdict == "met" {
      had_met = true
      final_verdict = "met"
      if streak == 0 {
        // First met observation opens window #1.
        streak = @proofs.sim_next_streak_windowed(0, true, win_i32, win_i32)
        last_counted_ts = obs.epoch_sec
        last_counted_at = obs.at
      } else {
        let elapsed_i32 = match elapsed_iso_seconds(obs.at, last_counted_at) {
          Some(elapsed) => clamp_elapsed_against_window(elapsed, win_sec, win_i32)
          None => 0
        }
        let next_st = @proofs.sim_next_streak_windowed(
          safe_st,
          true,
          elapsed_i32,
          win_i32,
        )
        if next_st > streak {
          streak = next_st
          last_counted_ts = obs.epoch_sec
          last_counted_at = obs.at
        } else {
          same_window_rechecks = same_window_rechecks + 1
        }
      }
    } else if obs.verdict == "missed" {
      final_verdict = "missed"
      streak = @proofs.sim_next_streak_windowed(safe_st, false, 0, win_i32)
      last_counted_ts = None
      last_counted_at = ""
    } else if obs.verdict == "unknown" {
      if final_verdict.length() == 0 {
        final_verdict = "unknown"
      }
      streak = @proofs.sim_next_streak_windowed(safe_st, false, 0, win_i32)
      last_counted_ts = None
      last_counted_at = ""
    } else {
      final_verdict = obs.verdict
      streak = 0
      last_counted_ts = None
      last_counted_at = ""
    }
  }
  let next_eligible_at = match parse_iso_epoch_parts(last_counted_at) {
    Some((ts, fraction)) =>
      match checked_add_epoch_seconds(ts, win_sec) {
        Some(deadline) => {
          let minute = SimDateTime::from_epoch_seconds(deadline)
          if fraction.length() == 0 && minute.to_epoch_seconds() == deadline {
            minute.format()
          } else {
            match checked_add_epoch_seconds(minute.to_epoch_seconds(), 60L) {
              Some(next_min_sec) =>
                SimDateTime::from_epoch_seconds(next_min_sec).format()
              None => ""
            }
          }
        }
        None => ""
      }
    None => ""
  }
  {
    final_verdict,
    valid_streak: streak,
    last_counted_ts,
    last_counted_at,
    next_eligible_at,
    same_window_rechecks,
    window_sec: win_sec,
    window_label: win_label,
    had_met,
  }
}

///|
/// Walk chronological observations (`observed` + `recheck` lines) and enforce the proved
/// window rule: a met observation only advances the streak when `curr_ts - last_counted_ts >= window_sec`.
pub fn SimAttempt::evaluate_windows(self : SimAttempt) -> SimWindowEvaluation {
  self.evaluate_windows_filtered(fn(_) { true })
}

///|
/// Compute the step-by-step expected windowed streak at each recheck observation
/// (`(obs, expected_streak_after_step, accepted_src)`), so lint can verify that no
/// recheck claims a streak higher than the proved window progression permits.
pub fn SimAttempt::recheck_expected_streaks(
  self : SimAttempt,
  accept_obs : (SimObservation) -> Bool,
) -> Array[(SimObservation, Int, Bool)] {
  let win_sec = self.window_sec()
  let win_i32 = clamp_window_sec_i32(win_sec)
  let obs_list = self.observations()
  let out : Array[(SimObservation, Int, Bool)] = []
  let mut streak = 0
  let mut last_counted_at = ""
  for obs in obs_list {
    let accepted = accept_obs(obs)
    if !accepted {
      if obs.verdict == "missed" {
        streak = 0
        last_counted_at = ""
      }
      if obs.kind == "recheck" {
        out.push((obs, streak, false))
      }
      continue
    }
    let safe_st = if streak < 0 {
      0
    } else if streak >= 999999 {
      999999
    } else {
      streak
    }
    if obs.verdict == "met" {
      if streak == 0 {
        streak = @proofs.sim_next_streak_windowed(0, true, win_i32, win_i32)
        last_counted_at = obs.at
      } else {
        let elapsed_i32 = match elapsed_iso_seconds(obs.at, last_counted_at) {
          Some(elapsed) => clamp_elapsed_against_window(elapsed, win_sec, win_i32)
          None => 0
        }
        let next_st = @proofs.sim_next_streak_windowed(
          safe_st,
          true,
          elapsed_i32,
          win_i32,
        )
        if next_st > streak {
          streak = next_st
          last_counted_at = obs.at
        }
      }
    } else {
      streak = @proofs.sim_next_streak_windowed(safe_st, false, 0, win_i32)
      last_counted_at = ""
    }
    if obs.kind == "recheck" {
      out.push((obs, streak, true))
    }
  }
  out
}

///|
pub fn SimAttempt::final_verdict(self : SimAttempt) -> String {
  self.evaluate_windows().final_verdict
}

///|
pub fn SimAttempt::streak(self : SimAttempt) -> Int {
  self.evaluate_windows().valid_streak
}

///|
pub fn SimAttempt::last_window_end(self : SimAttempt) -> String {
  let ev = self.evaluate_windows()
  if ev.last_counted_at.length() > 0 {
    return ev.last_counted_at
  }
  match self.recheck() {
    Some(rc) => rc.end
    None =>
      match extract_window_span(self.observed()) {
        Some((_, b)) => b
        None => {
          let cols = split_by_str(self.observed(), " | ")
          if cols.length() > 0 {
            trim(cols[0])
          } else {
            ""
          }
        }
      }
  }
}

///|
pub fn SimAttempt::proposed_due(self : SimAttempt) -> SimDateTime? {
  let due_s = self.get("due")
  if due_s.length() > 0 {
    parse_iso_dt(due_s)
  } else {
    match parse_iso_dt(self.head_or("recorded", "")) {
      Some(rec) => Some(rec.add_minutes((sim_due_days * 1440).to_int64()))
      None => None
    }
  }
}

///|
pub fn SimAttempt::render(self : SimAttempt) -> Array[String] {
  let parts : Array[String] = [
    "date=" + self.head_or("date", ""),
    "audit=" + self.head_or("audit", ""),
    "lane=" + self.head_or("lane", ""),
    "model=" + self.head_or("model", ""),
    "state=" + self.head_or("state", "deployed"),
    "recorded=" + self.head_or("recorded", ""),
  ]
  let ordered_extra : Array[String] = [
    "deployed_at", "written_at", "deploy_written_at", "commit", "backfilled",
    "context", "carried_from",
  ]
  let emitted : Map[String, Bool] = Map([
    ("date", true),
    ("audit", true),
    ("lane", true),
    ("model", true),
    ("state", true),
    ("recorded", true),
  ])
  for k in ordered_extra {
    emitted[k] = true
    let v = self.head_or(k, "")
    if v.length() > 0 {
      parts.push(k + "=" + v)
    }
  }
  let other_keys : Array[String] = []
  for k, v in self.head {
    if !emitted.contains(k) && v.length() > 0 {
      other_keys.push(k)
    }
  }
  sort_strings_lex(other_keys)
  for k in other_keys {
    parts.push(k + "=" + self.head_or(k, ""))
  }
  for fl in self.flags {
    parts.push(fl)
  }
  let out : Array[String] = [
    "## A" + self.n.to_string() + " | " + join_strings(parts, " | "),
  ]
  for pair in self.fields {
    out.push("- " + pair.0 + ": " + pair.1)
  }
  out
}

///|
pub(all) struct SimEntry {
  filename : String
  stem : String
  meta : Map[String, String]
  notes : Array[String]
  attempts : Array[SimAttempt]
  nlines : Int
}

///|
pub fn SimEntry::id(self : SimEntry) -> String {
  match self.meta.get("id") {
    Some(v) => if v.length() > 0 { v } else { self.stem }
    None => self.stem
  }
}

///|
pub fn SimEntry::aliases(self : SimEntry) -> Array[String] {
  let raw = match self.meta.get("aliases") {
    Some(v) => v
    None => ""
  }
  let out : Array[String] = []
  for part in split_by_code(raw, 44) {
    let t = trim(part)
    if t.length() > 0 {
      out.push(t)
    }
  }
  out
}

///|
pub fn SimEntry::status(self : SimEntry) -> String {
  let decided : Array[SimAttempt] = []
  for a in self.attempts {
    let fv = a.final_verdict()
    if fv == "met" || fv == "missed" {
      decided.push(a)
    }
  }
  if decided.length() == 0 {
    return "open"
  }
  let last = decided[decided.length() - 1]
  let last_eval = last.evaluate_windows()
  if last_eval.final_verdict == "met" {
    let safe_st = if last_eval.valid_streak < 0 {
      0
    } else {
      last_eval.valid_streak
    }
    if @proofs.sim_can_be_fixed(true, safe_st) {
      "fixed"
    } else {
      "open"
    }
  } else {
    let mut earlier_met = last_eval.had_met
    for i = 0; i + 1 < decided.length(); i = i + 1 {
      if decided[i].evaluate_windows().had_met {
        earlier_met = true
        break
      }
    }
    if earlier_met {
      "regressed"
    } else {
      "open"
    }
  }
}

///|
/// True when an open entry has met its prediction in window #1 and is monitoring
/// until a genuine elapsed second window (`>= window_sec`) qualifies it as `fixed`.
pub fn SimEntry::is_monitoring(self : SimEntry) -> Bool {
  if self.status() != "open" {
    return false
  }
  let mut last_decided : SimAttempt? = None
  for a in self.attempts {
    let fv = a.final_verdict()
    if fv == "met" || fv == "missed" {
      last_decided = Some(a)
    }
  }
  match last_decided {
    Some(a) => {
      let ev = a.evaluate_windows()
      ev.final_verdict == "met" &&
      ev.valid_streak > 0 &&
      !@proofs.sim_can_be_fixed(true, ev.valid_streak)
    }
    None => false
  }
}

///|
pub fn SimEntry::render(self : SimEntry) -> String {
  let id_v = self.id()
  let rc_v = match self.meta.get("root_cause") {
    Some(v) => v
    None => ""
  }
  let opened_v = match self.meta.get("opened") {
    Some(v) => v
    None => ""
  }
  let aliases_v = match self.meta.get("aliases") {
    Some(v) => v
    None => ""
  }
  let out : Array[String] = [
    "---",
    "id: " + id_v,
    "root_cause: " + rc_v,
    "opened: " + opened_v,
    "aliases: " + aliases_v,
  ]
  match self.meta.get("context") {
    Some(v) => if v.length() > 0 { out.push("context: " + v) }
    None => ()
  }
  match self.meta.get("carried_from") {
    Some(v) => if v.length() > 0 { out.push("carried_from: " + v) }
    None => ()
  }
  out.push("---")
  out.push("# " + id_v)
  out.push("")
  for ln in self.notes {
    out.push(ln)
  }
  if self.notes.length() > 0 && self.notes[self.notes.length() - 1] != "" {
    out.push("")
  }
  for a in self.attempts {
    for ln in a.render() {
      out.push(ln)
    }
    out.push("")
  }
  trim_end_newlines(join_strings(out, "\n")) + "\n"
}

///|
fn parse_attempt_heading(line : String) -> (Int, String)? {
  if !line.has_prefix("## A") {
    return None
  }
  let mut i = 4
  while i < line.length() && is_ascii_digit(line.code_unit_at(i).to_int()) {
    i = i + 1
  }
  if i == 4 {
    return None
  }
  if slice(line, i, i + 3) != " | " {
    return None
  }
  match parse_int_opt(slice(line, 4, i)) {
    Some(n) => Some((n, slice(line, i + 3, line.length())))
    None => None
  }
}

///|
fn parse_attempt_field(line : String) -> (String, String)? {
  if !line.has_prefix("- ") {
    return None
  }
  let mut i = 2
  while i < line.length() {
    let c = line.code_unit_at(i).to_int()
    if is_ascii_lower(c) || c == 95 {
      i = i + 1
    } else {
      break
    }
  }
  if i == 2 || i >= line.length() || line.code_unit_at(i).to_int() != 58 {
    return None
  }
  let key = slice(line, 2, i)
  let val_start = if i + 1 < line.length() &&
    line.code_unit_at(i + 1).to_int() == 32 {
    i + 2
  } else {
    i + 1
  }
  Some((key, slice(line, val_start, line.length())))
}

///|
pub fn parse_sim_entry(
  filename : String,
  stem : String,
  text : String,
) -> SimEntry {
  let lines = split_lines(text)
  let meta : Map[String, String] = Map([])
  let mut i = 0
  if lines.length() > 0 && lines[0] == "---" {
    i = 1
    while i < lines.length() && lines[i] != "---" {
      let (k, found, v) = partition(lines[i], ":")
      if found {
        meta[trim(k)] = trim(v)
      }
      i = i + 1
    }
    i = i + 1
  }
  let notes : Array[String] = []
  let attempts : Array[SimAttempt] = []
  let mut cur : SimAttempt? = None
  for idx = i; idx < lines.length(); idx = idx + 1 {
    let line = lines[idx]
    match parse_attempt_heading(line) {
      Some((num, rest)) => {
        let head : Map[String, String] = Map([])
        let flags : Array[String] = []
        for part in split_by_str(rest, " | ") {
          let (k, found, v) = partition(part, "=")
          if found {
            head[trim(k)] = trim(v)
          } else {
            let fl = trim(part)
            if fl.length() > 0 {
              flags.push(fl)
            }
          }
        }
        let att : SimAttempt = { n: num, head, flags, fields: [] }
        attempts.push(att)
        cur = Some(att)
      }
      None =>
        match cur {
          Some(a) =>
            match parse_attempt_field(line) {
              Some((k, v)) => a.fields.push((k, v))
              None => ()
            }
          None =>
            if !line.has_prefix("# ") || notes.length() > 0 {
              notes.push(line)
            }
        }
    }
  }
  // Strip leading and trailing empty lines from notes
  let mut start = 0
  while start < notes.length() && notes[start] == "" {
    start = start + 1
  }
  let mut end = notes.length()
  while end > start && notes[end - 1] == "" {
    end = end - 1
  }
  let clean_notes : Array[String] = []
  for k = start; k < end; k = k + 1 {
    clean_notes.push(notes[k])
  }
  { filename, stem, meta, notes: clean_notes, attempts, nlines: lines.length() }
}

///|
fn status_order(st : String) -> Int {
  match st {
    "regressed" => 0
    "open" => 1
    "fixed" => 2
    _ => 3
  }
}

///|
pub fn sim_summary_row(e : SimEntry) -> String {
  let mut pend = 0
  for x in e.attempts {
    if x.is_pending() {
      pend = pend + 1
    }
  }
  let tail = if e.attempts.length() > 0 {
    let last = e.attempts[e.attempts.length() - 1]
    let mut s = "A" +
      last.n.to_string() +
      " " +
      last.head_or("date", "") +
      " " +
      last.head_or("state", "") +
      ": " +
      join_strings(last.all("predict"), " and ")
    if !last.is_pending() {
      let ev = last.evaluate_windows()
      let fv = ev.final_verdict
      s = s + ", " + fv
      if fv == "met" {
        let safe_st = if ev.valid_streak < 0 { 0 } else { ev.valid_streak }
        s = s + " x" + safe_st.to_string()
        if !@proofs.sim_can_be_fixed(true, safe_st) {
          let elig = if ev.next_eligible_at.length() > 0 {
            " at " + ev.next_eligible_at
          } else {
            ""
          }
          s = s +
            " (monitoring; next eligible window >= +" +
            ev.window_label +
            elig +
            ")"
        }
      }
    }
    s
  } else {
    "none"
  }
  let id_v = e.id()
  let rc = match e.meta.get("root_cause") {
    Some(v) => v
    None => ""
  }
  "| [" +
  id_v +
  "](sim/" +
  id_v +
  ".md) | " +
  e.status() +
  " | " +
  e.attempts.length().to_string() +
  " | " +
  pend.to_string() +
  " | " +
  tail +
  " | " +
  rc +
  " |"
}

///|
/// Render `SIM.md` from all SIM entries using formally proved windowed streak status.
pub fn render_sim_index(entries : Array[SimEntry]) -> String {
  let mut open_n = 0
  let mut reg_n = 0
  let mut fixed_n = 0
  for e in entries {
    match e.status() {
      "open" => open_n = open_n + 1
      "regressed" => reg_n = reg_n + 1
      "fixed" => fixed_n = fixed_n + 1
      _ => ()
    }
  }
  let sorted : Array[SimEntry] = []
  for e in entries {
    sorted.push(e)
  }
  sorted.sort_by(fn(a, b) {
    let oa = status_order(a.status())
    let ob = status_order(b.status())
    if oa != ob {
      oa.compare(ob)
    } else {
      lex_compare(a.id(), b.id())
    }
  })
  let out : Array[String] = [
    "# SIM memory: self-improvement memory",
    "",
    "Generated by pure-MoonBit wiki-tool (./bin/selune wiki sim index). Do not edit by hand. Read all of this file: the table, then the full record (separate from libs/sim DST).",
    "Cite an id in every new brief, upgrade or audit finding. Write a prediction before you deploy a change.",
    "",
    "Entries " +
    entries.length().to_string() +
    ": open " +
    open_n.to_string() +
    ", regressed " +
    reg_n.to_string() +
    ", fixed " +
    fixed_n.to_string() +
    ".",
    "",
    "| id | status | attempts | pending | last attempt | root cause |",
    "|---|---|---|---|---|---|",
  ]
  for e in sorted {
    out.push(sim_summary_row(e))
  }
  out.push("")
  out.push("## Full record")
  out.push("")
  for e in sorted {
    let heading_status = if e.is_monitoring() {
      "open; monitoring"
    } else {
      e.status()
    }
    out.push("### " + e.id() + " (" + heading_status + ")")
    let rc = match e.meta.get("root_cause") {
      Some(v) => v
      None => ""
    }
    out.push("Root cause: " + rc)
    let als = e.aliases()
    if als.length() > 0 {
      out.push("Aliases: " + join_strings(als, ", "))
    }
    for ln in e.notes {
      if trim(ln).length() > 0 {
        out.push(ln)
      }
    }
    for x in e.attempts {
      let r = x.render()
      if r.length() > 0 {
        out.push("##" + r[0])
        for k = 1; k < r.length(); k = k + 1 {
          out.push(r[k])
        }
      }
    }
    out.push("")
  }
  trim_end_newlines(join_strings(out, "\n")) + "\n"
}

///|
pub fn parse_audits_tsv(text : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let lines = split_lines(text)
  for i = 1; i < lines.length(); i = i + 1 {
    let cols = split_by_code(lines[i], 9)
    if cols.length() >= 2 {
      out.push((cols[0], cols[1]))
    }
  }
  out
}

///|
pub(all) enum CollectorKind {
  CollectorNull(String)
  CollectorArgv(Array[String])
  CollectorInvalid(String)
}

///|
pub(all) struct MetricSpec {
  name : String
  collector : CollectorKind
  unit : String
  description : String
}

///|
pub fn parse_metrics_registry_json(
  json_text : String,
) -> Result[Map[String, MetricSpec], String] {
  let parsed : Result[Json, Error] = try Ok(@json.parse(json_text)) catch {
    e => Err(e)
  }
  let root = match parsed {
    Ok(j) => j
    Err(e) => return Err("sim/metrics.json is not JSON: " + e.to_string())
  }
  let obj = match root {
    Object(m) => m
    _ =>
      return Err(
        "sim/metrics.json must map metric name -> {collector, unit, description}",
      )
  }
  let out : Map[String, MetricSpec] = Map([])
  for name, spec_json in obj {
    match spec_json {
      Object(sm) => {
        let unit = match sm.get("unit") {
          Some(String(s)) => s
          _ => ""
        }
        let description = match sm.get("description") {
          Some(String(s)) => s
          _ => ""
        }
        let reason = match sm.get("reason") {
          Some(String(s)) => s
          _ => ""
        }
        let collector = match sm.get("collector") {
          None =>
            CollectorInvalid(
              "row needs a 'collector' key (an argv list, or null with a 'reason')",
            )
          Some(Null) =>
            if reason.length() > 0 {
              CollectorNull(reason)
            } else {
              CollectorInvalid("collector is null and no 'reason' says why")
            }
          Some(Array(items)) =>
            if items.length() == 0 {
              CollectorInvalid(
                "collector must be a non-empty argv list of strings",
              )
            } else {
              let argv : Array[String] = []
              let mut bad = false
              for it in items {
                match it {
                  String(s) =>
                    if s.length() == 0 {
                      bad = true
                    } else {
                      argv.push(s)
                    }
                  _ => bad = true
                }
              }
              if bad {
                CollectorInvalid(
                  "collector must be a non-empty argv list of strings",
                )
              } else {
                CollectorArgv(argv)
              }
            }
          _ =>
            CollectorInvalid(
              "collector must be a non-empty argv list of strings",
            )
        }
        out[name] = { name, collector, unit, description }
      }
      _ =>
        out[name] = {
          name,
          collector: CollectorInvalid(
            "row needs a 'collector' key (an argv list, or null with a 'reason')",
          ),
          unit: "",
          description: "",
        }
    }
  }
  Ok(out)
}

///|
/// Pure MoonBit WCAG 2.1 sRGB relative luminance and contrast ratio calculator.
fn srgb_channel(c : Int) -> Double {
  let v = c.to_double() / 255.0
  if v <= 0.03928 {
    v / 12.92
  } else {
    @math.pow((v + 0.055) / 1.055, 2.4)
  }
}

///|
pub fn relative_luminance(hex_color : String) -> Double? {
  let t = trim(hex_color)
  let s = if t.has_prefix("#") { slice(t, 1, t.length()) } else { t }
  if s.length() != 6 {
    return None
  }
  for i = 0; i < 6; i = i + 1 {
    if !is_hex_code(s.code_unit_at(i).to_int()) {
      return None
    }
  }
  let r = hex_val(s.code_unit_at(0).to_int()) * 16 +
    hex_val(s.code_unit_at(1).to_int())
  let g = hex_val(s.code_unit_at(2).to_int()) * 16 +
    hex_val(s.code_unit_at(3).to_int())
  let b = hex_val(s.code_unit_at(4).to_int()) * 16 +
    hex_val(s.code_unit_at(5).to_int())
  Some(
    0.2126 * srgb_channel(r) +
    0.7152 * srgb_channel(g) +
    0.0722 * srgb_channel(b),
  )
}

///|
pub fn contrast_ratio(fg : String, bg : String) -> Double? {
  match (relative_luminance(fg), relative_luminance(bg)) {
    (Some(l1), Some(l2)) => {
      let hi = if l1 > l2 { l1 } else { l2 }
      let lo = if l1 < l2 { l1 } else { l2 }
      Some((hi + 0.05) / (lo + 0.05))
    }
    _ => None
  }
}

///|
fn extract_token_string(val : Json) -> String? {
  match val {
    String(s) => Some(s)
    Object(m) =>
      match m.get("$value") {
        Some(String(s)) => Some(s)
        _ =>
          match m.get("value") {
            Some(String(s)) => Some(s)
            _ => None
          }
      }
    _ => None
  }
}

///|
fn resolve_dtcg_color(root : Json, val : Json, depth : Int) -> String? {
  if depth > 8 {
    return None
  }
  match extract_token_string(val) {
    None => None
    Some(s) => {
      let t = trim(s)
      if t.has_prefix("{") && t.has_suffix("}") && t.length() > 2 {
        let path_str = slice(t, 1, t.length() - 1)
        let parts = split_by_code(path_str, 46) // '.'
        let mut cur = root
        for part in parts {
          match cur {
            Object(m) =>
              match m.get(part) {
                Some(next) => cur = next
                None => return None
              }
            _ => return None
          }
        }
        resolve_dtcg_color(root, cur, depth + 1)
      } else {
        Some(t)
      }
    }
  }
}

///|
/// Measure WCAG AA contrast failures from `docs/brand/tokens.json` text.
/// Supports direct hex values, W3C DTCG `{ref...}` aliases, both `dark`/`light`
/// and `midnight`/`vellum` themes, plus `meta.wcagFailures`.
pub fn wcag_contrast_failures_from_json(json_text : String) -> Int {
  let parsed : Result[Json, Error] = try Ok(@json.parse(json_text)) catch {
    e => Err(e)
  }
  let root = match parsed {
    Ok(j) => j
    Err(_) => return 1
  }
  let root_obj = match root {
    Object(m) => m
    _ => return 1
  }
  let mut failures = 0
  let key_pairs : Array[(String, String)] = [
    ("onSurface", "surface"),
    ("onSurfaceVariant", "surface"),
    ("onSurface", "surfaceContainer"),
    ("onSurfaceVariant", "surfaceContainer"),
    ("primary", "surface"),
  ]
  match root_obj.get("sys") {
    Some(Object(sys_obj)) =>
      match sys_obj.get("color") {
        Some(Object(color_obj)) =>
          for theme_name in ["dark", "light", "midnight", "vellum"] {
            match color_obj.get(theme_name) {
              Some(Object(theme)) =>
                for pair in key_pairs {
                  match (theme.get(pair.0), theme.get(pair.1)) {
                    (Some(fg_v), Some(bg_v)) =>
                      match
                        (
                          resolve_dtcg_color(root, fg_v, 0),
                          resolve_dtcg_color(root, bg_v, 0),
                        ) {
                        (Some(fg_hex), Some(bg_hex)) =>
                          match contrast_ratio(fg_hex, bg_hex) {
                            Some(ratio) =>
                              if ratio < 4.5 - 0.000000001 {
                                failures = failures + 1
                              }
                            None => ()
                          }
                        _ => ()
                      }
                    _ => ()
                  }
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  match root_obj.get("meta") {
    Some(Object(meta_obj)) =>
      match meta_obj.get("wcagFailures") {
        Some(Number(n, ..)) => {
          let ni = n.to_int()
          if ni > failures {
            failures = ni
          }
        }
        _ => ()
      }
    _ => ()
  }
  failures
}

///|
fn write_safe_code_unit(buf : StringBuilder, c : Int) -> Unit {
  if c >= 0xD800 && c <= 0xDFFF {
    buf.write_char(' ')
  } else {
    buf.write_char(c.unsafe_to_char())
  }
}

///|
/// Strip C/Quint-style `//` line comments and `/* ... */` block comments.
fn strip_quint_comments(s : String) -> String {
  let n = s.length()
  let buf = StringBuilder()
  let mut i = 0
  let mut in_str = false
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if in_str {
      write_safe_code_unit(buf, c)
      if c == 92 && i + 1 < n {
        i = i + 1
        write_safe_code_unit(buf, s.code_unit_at(i).to_int())
      } else if c == 34 {
        in_str = false
      }
      i = i + 1
    } else if c == 34 {
      in_str = true
      buf.write_char('"')
      i = i + 1
    } else if c == 47 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 47 {
      // `//` line comment
      i = i + 2
      while i < n && s.code_unit_at(i).to_int() != 10 {
        i = i + 1
      }
    } else if c == 47 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 42 {
      // `/* ... */` block comment
      i = i + 2
      while i + 1 < n &&
            !(s.code_unit_at(i).to_int() == 42 &&
              s.code_unit_at(i + 1).to_int() == 47) {
        if s.code_unit_at(i).to_int() == 10 {
          buf.write_char('\n')
        }
        i = i + 1
      }
      if i + 1 < n {
        i = i + 2
      } else {
        i = n
      }
    } else {
      write_safe_code_unit(buf, c)
      i = i + 1
    }
  }
  buf.to_string()
}

///|
/// Extract the braced body of `module <name> { ... }` from comment-stripped Quint text.
fn extract_quint_module_body(code : String, mod_name : String) -> String? {
  let needle = "module " + mod_name
  let start = index_of(code, needle, 0)
  if start < 0 {
    return None
  }
  let brace_open = index_of(code, "{", start + needle.length())
  if brace_open < 0 {
    return None
  }
  let mut depth = 0
  let mut i = brace_open
  while i < code.length() {
    let c = code.code_unit_at(i).to_int()
    if c == 123 {
      depth = depth + 1
    } else if c == 125 {
      depth = depth - 1
      if depth == 0 {
        return Some(slice(code, brace_open + 1, i))
      }
    }
    i = i + 1
  }
  None
}

///|
/// Verify `spec/cell_lifecycle_test.qnt` defines a non-trivial finite `mcStateBound`
/// operator inside `module cell_lifecycle_mc` bounding both `staleCasRefusals <= ...`
/// and `.version <= ...` (never a trivial substring grep or comment match).
pub fn check_veil_mc_text(qnt_opt : String?) -> Int {
  let raw = match qnt_opt {
    Some(text) => text
    None => return 1
  }
  let code = strip_quint_comments(raw)
  let mod_body = match extract_quint_module_body(code, "cell_lifecycle_mc") {
    Some(b) => b
    None => return 1
  }
  let def_idx = index_of(mod_body, "val mcStateBound", 0)
  if def_idx < 0 {
    return 1
  }
  let eq_idx = index_of(mod_body, "=", def_idx + 16)
  if eq_idx < 0 {
    return 1
  }
  let expr = slice(mod_body, eq_idx + 1, mod_body.length())
  let cas_idx = index_of(expr, "staleCasRefusals", 0)
  let ver_idx = index_of(expr, ".version", 0)
  if cas_idx < 0 || ver_idx < 0 {
    return 1
  }
  let has_cas_bound = index_of(expr, "<=", cas_idx) >= 0 ||
    index_of(expr, "<", cas_idx) >= 0
  let has_ver_bound = index_of(expr, "<=", ver_idx) >= 0 ||
    index_of(expr, "<", ver_idx) >= 0
  if has_cas_bound && has_ver_bound {
    0
  } else {
    1
  }
}

///|
/// Strip Lean 4 `--` line comments and nested `/- ... -/` block comments.
fn strip_lean_comments(s : String) -> String {
  let n = s.length()
  let buf = StringBuilder()
  let mut i = 0
  let mut block_depth = 0
  let mut in_str = false
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if block_depth > 0 {
      if c == 47 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 45 {
        block_depth = block_depth + 1
        i = i + 2
      } else if c == 45 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 47 {
        block_depth = block_depth - 1
        i = i + 2
      } else {
        if c == 10 {
          buf.write_char('\n')
        }
        i = i + 1
      }
    } else if in_str {
      write_safe_code_unit(buf, c)
      if c == 92 && i + 1 < n {
        i = i + 1
        write_safe_code_unit(buf, s.code_unit_at(i).to_int())
      } else if c == 34 {
        in_str = false
      }
      i = i + 1
    } else if c == 34 {
      in_str = true
      buf.write_char('"')
      i = i + 1
    } else if c == 47 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 45 {
      block_depth = 1
      i = i + 2
    } else if c == 45 && i + 1 < n && s.code_unit_at(i + 1).to_int() == 45 {
      i = i + 2
      while i < n && s.code_unit_at(i).to_int() != 10 {
        i = i + 1
      }
    } else {
      write_safe_code_unit(buf, c)
      i = i + 1
    }
  }
  buf.to_string()
}

///|
fn is_ident_char(c : Int) -> Bool {
  is_ascii_alnum(c) || c == 95 || c == 39
}

///|
fn has_standalone_ident(code : String, ident : String) -> Bool {
  let mut pos = 0
  let ilen = ident.length()
  while true {
    let idx = index_of(code, ident, pos)
    if idx < 0 {
      return false
    }
    let left_ok = idx == 0 || !is_ident_char(code.code_unit_at(idx - 1).to_int())
    let right_idx = idx + ilen
    let right_ok = right_idx >= code.length() ||
      !is_ident_char(code.code_unit_at(right_idx).to_int())
    if left_ok && right_ok {
      return true
    }
    pos = idx + 1
  }
  false
}

///|
/// Verify `spec/cell_lifecycle_proofs.lean` imports `quint_module "cell_lifecycle.qnt"`
/// and contains zero `sorry`, `admit`, or `sorryAx` tokens outside comments.
pub fn check_lean_proof_no_sorry(lean_opt : String?) -> Int {
  let raw = match lean_opt {
    Some(text) => text
    None => return 1
  }
  let code = strip_lean_comments(raw)
  if index_of(code, "quint_module", 0) < 0 ||
    index_of(code, "\"cell_lifecycle.qnt\"", 0) < 0 {
    return 1
  }
  if has_standalone_ident(code, "sorry") ||
    has_standalone_ident(code, "admit") ||
    has_standalone_ident(code, "sorryAx") {
    1
  } else {
    0
  }
}

///|
/// Extract committed non-pending `- observed:` and `- recheck:` lines grouped by attempt number,
/// plus total `- observed:` field counts per attempt (including pending/blank ones) to forbid
/// duplicate `observed:` lines that could shift `SimAttempt::observed()` while retaining old text.
fn collect_attempt_obs_history(
  text : String,
) -> (Map[Int, Array[(String, String)]], Map[Int, Int]) {
  let out : Map[Int, Array[(String, String)]] = Map([])
  let obs_counts : Map[Int, Int] = Map([])
  let mut cur_n = -1
  for raw_line in split_lines(text) {
    let line = trim(raw_line)
    match parse_attempt_heading(line) {
      Some((num, _)) => {
        cur_n = num
        if !out.contains(cur_n) {
          out[cur_n] = []
        }
        if !obs_counts.contains(cur_n) {
          obs_counts[cur_n] = 0
        }
      }
      None =>
        if cur_n >= 0 {
          match parse_attempt_field(line) {
            Some((k, v)) => {
              if k == "observed" {
                let prev = match obs_counts.get(cur_n) {
                  Some(c) => c
                  None => 0
                }
                obs_counts[cur_n] = prev + 1
              }
              if (
                  k == "observed" &&
                  trim(v) != sim_pending &&
                  trim(v).length() > 0
                ) ||
                (k == "recheck" && trim(v).length() > 0) {
                match out.get(cur_n) {
                  Some(arr) => arr.push((k, line))
                  None => out[cur_n] = [(k, line)]
                }
              }
            }
            None => ()
          }
        }
    }
  }
  (out, obs_counts)
}

///|
/// Verify append-only SIM memory history against a trusted baseline snapshot:
/// 1. Every attempt in `current_text` MUST contain at most ONE `- observed:` field.
/// 2. Pending baseline attempts may transition to a first non-pending `- observed:`.
/// 3. For every baseline attempt with non-pending observations/rechecks, the trusted
///    `(observed, recheck...)` sequence MUST be a strict prefix of the candidate's
///    parsed `(observed, recheck...)` sequence (no edits, deletions, reorderings,
///    or prepended records before committed history; ordinary mutable metadata stays outside).
pub fn check_sim_history_append_only(
  head_text : String,
  current_text : String,
  rel : String,
) -> Array[String] {
  let fails : Array[String] = []
  let (head_map, _) = collect_attempt_obs_history(head_text)
  let (cur_map, cur_obs_counts) = collect_attempt_obs_history(current_text)

  // Rule 1: Reject duplicate `observed:` fields in any candidate attempt.
  let cur_nums : Array[Int] = []
  for n, _ in cur_obs_counts {
    cur_nums.push(n)
  }
  cur_nums.sort_by(fn(a, b) { a.compare(b) })
  for n in cur_nums {
    let cnt = match cur_obs_counts.get(n) {
      Some(c) => c
      None => 0
    }
    if cnt > 1 {
      fails.push(
        rel +
        " A" +
        n.to_string() +
        ": append-only history violation: duplicate observed: field (" +
        cnt.to_string() +
        " found; at most one observed: line per attempt is allowed)",
      )
    }
  }

  // Rule 2 & 3: Trusted non-pending observation + recheck sequence must be an exact prefix.
  let head_nums : Array[Int] = []
  for n, _ in head_map {
    head_nums.push(n)
  }
  head_nums.sort_by(fn(a, b) { a.compare(b) })
  for n in head_nums {
    let expected = match head_map.get(n) {
      Some(arr) => arr
      None => []
    }
    if expected.length() == 0 {
      continue
    }
    let actual = match cur_map.get(n) {
      Some(arr) => arr
      None => {
        fails.push(
          rel +
          " A" +
          n.to_string() +
          ": append-only history violation: committed attempt A" +
          n.to_string() +
          " removed or renumbered",
        )
        continue
      }
    }
    if actual.length() < expected.length() {
      fails.push(
        rel +
        " A" +
        n.to_string() +
        ": append-only history violation: committed history truncated (expected at least " +
        expected.length().to_string() +
        " records, found " +
        actual.length().to_string() +
        ")",
      )
    }
    let lim = if expected.length() < actual.length() {
      expected.length()
    } else {
      actual.length()
    }
    for i = 0; i < lim; i = i + 1 {
      if actual[i].0 != expected[i].0 || actual[i].1 != expected[i].1 {
        fails.push(
          rel +
          " A" +
          n.to_string() +
          ": append-only history violation: committed line #" +
          (i + 1).to_string() +
          " altered, reordered, or preceded by inserted record: expected " +
          expected[i].1 +
          ", got " +
          actual[i].1,
        )
      }
    }
  }
  fails
}

///|
/// Verify that a baseline SIM entry merged into an alias target preserves every
/// committed non-pending `observed:`/`recheck:` prefix under `merged_from: <base_stem>/A<n>`.
pub fn check_merged_sim_history_preserved(
  base_text : String,
  base_stem : String,
  target_entry : SimEntry,
  base_rel : String,
) -> Array[String] {
  let fails : Array[String] = []
  let (base_map, _) = collect_attempt_obs_history(base_text)
  let base_nums : Array[Int] = []
  for n, _ in base_map {
    base_nums.push(n)
  }
  base_nums.sort_by(fn(a, b) { a.compare(b) })
  for n in base_nums {
    let expected = match base_map.get(n) {
      Some(arr) => arr
      None => []
    }
    if expected.length() == 0 {
      continue
    }
    let tag = base_stem + "/A" + n.to_string()
    let mut matched : SimAttempt? = None
    for a in target_entry.attempts {
      for mf in a.all("merged_from") {
        if trim(mf) == tag {
          matched = Some(a)
          break
        }
      }
      if matched is Some(_) {
        break
      }
    }
    match matched {
      None =>
        fails.push(
          base_rel +
          " A" +
          n.to_string() +
          ": append-only history violation: merged entry '" +
          target_entry.id() +
          "' is missing merged_from " +
          tag,
        )
      Some(cand) => {
        if cand.all("observed").length() > 1 {
          fails.push(
            base_rel +
            " A" +
            n.to_string() +
            ": append-only history violation: merged attempt in '" +
            target_entry.id() +
            "' has duplicate observed: fields",
          )
        }
        let actual : Array[(String, String)] = []
        for pair in cand.fields {
          let k = pair.0
          let v = trim(pair.1)
          if (k == "observed" && v != sim_pending && v.length() > 0) ||
            (k == "recheck" && v.length() > 0) {
            actual.push((k, "- " + k + ": " + v))
          }
        }
        if actual.length() < expected.length() {
          fails.push(
            base_rel +
            " A" +
            n.to_string() +
            ": append-only history violation: merged attempt history truncated in '" +
            target_entry.id() +
            "'",
          )
        } else {
          for i = 0; i < expected.length(); i = i + 1 {
            if actual[i].0 != expected[i].0 || actual[i].1 != expected[i].1 {
              fails.push(
                base_rel +
                " A" +
                n.to_string() +
                ": append-only history violation: merged attempt line #" +
                (i + 1).to_string() +
                " altered in '" +
                target_entry.id() +
                "': expected " +
                expected[i].1,
              )
            }
          }
        }
      }
    }
  }
  fails
}

///|
/// Strip `//` comments and double-quoted strings from a MoonBit manifest DSL file
/// (`moon.mod` or `moon.pkg`) while preserving newlines and structural tokens.
fn strip_moon_manifest_comments_and_strings(text : String) -> String {
  let n = text.length()
  let buf = StringBuilder()
  let mut i = 0
  let mut in_str = false
  while i < n {
    let c = text.code_unit_at(i).to_int()
    if in_str {
      if c == 92 && i + 1 < n {
        i = i + 2
      } else if c == 34 {
        in_str = false
        buf.write_char('"')
        i = i + 1
      } else {
        i = i + 1
      }
    } else if c == 34 {
      in_str = true
      buf.write_char('"')
      i = i + 1
    } else if c == 47 && i + 1 < n && text.code_unit_at(i + 1).to_int() == 47 {
      while i < n && text.code_unit_at(i).to_int() != 10 {
        i = i + 1
      }
    } else {
      write_safe_code_unit(buf, c)
      i = i + 1
    }
  }
  buf.to_string()
}

///|
/// Validate a MoonBit 1.0 RC1 `moon.mod` or `moon.pkg` manifest file.
/// Returns 0 iff valid RC1 DSL, else 1 (rejects JSON `{...}`, legacy inline `deps = [...]`,
/// legacy JSON keys like `"deps":` / `"name":` / `"import":`, unbalanced delimiters,
/// or a `moon.mod` lacking `name =`).
pub fn check_moon_manifest_dsl(filename : String, text : String) -> Int {
  if filename == "moon.mod.json" || filename == "moon.pkg.json" {
    return 1
  }
  let stripped = strip_moon_manifest_comments_and_strings(text)
  let trimmed = trim(stripped)
  // Empty moon.pkg is valid in MoonBit 1.0 RC1; moon.mod requires `name = ...`.
  if trimmed.length() == 0 {
    return if filename == "moon.mod" { 1 } else { 0 }
  }
  // Reject JSON object form `{ ... }`
  if trimmed.has_prefix("{") {
    return 1
  }
  // Reject legacy JSON key syntax `"deps":`, `"name":`, `"import":`, `"is-main":`
  if index_of(text, "\"deps\":", 0) >= 0 ||
    index_of(text, "\"is-main\":", 0) >= 0 ||
    index_of(text, "\"import\":", 0) >= 0 {
    return 1
  }
  // Reject legacy inline `deps = [...]` outside strings/comments
  let mut search_pos = 0
  while true {
    let idx = index_of(stripped, "deps", search_pos)
    if idx < 0 {
      break
    }
    let left_ok = idx == 0 || !is_ident_char(stripped.code_unit_at(idx - 1).to_int())
    let after = idx + 4
    let right_ok = after >= stripped.length() ||
      !is_ident_char(stripped.code_unit_at(after).to_int())
    if left_ok && right_ok {
      let mut k = after
      while k < stripped.length() && is_ws_code(stripped.code_unit_at(k).to_int()) {
        k = k + 1
      }
      if k < stripped.length() && stripped.code_unit_at(k).to_int() == 61 {
        return 1
      }
    }
    search_pos = idx + 4
  }
  // Verify balanced braces, brackets, and parens
  let mut braces = 0
  let mut brackets = 0
  let mut parens = 0
  for i = 0; i < stripped.length(); i = i + 1 {
    let c = stripped.code_unit_at(i).to_int()
    if c == 123 {
      braces = braces + 1
    } else if c == 125 {
      braces = braces - 1
    } else if c == 91 {
      brackets = brackets + 1
    } else if c == 93 {
      brackets = brackets - 1
    } else if c == 40 {
      parens = parens + 1
    } else if c == 41 {
      parens = parens - 1
    }
    if braces < 0 || brackets < 0 || parens < 0 {
      return 1
    }
  }
  if braces != 0 || brackets != 0 || parens != 0 {
    return 1
  }
  if filename == "moon.mod" {
    let mut has_name = false
    for ln in split_lines(stripped) {
      let t = trim(ln)
      if t.has_prefix("name") {
        let rest = trim(slice(t, 4, t.length()))
        if rest.has_prefix("=") {
          has_name = true
          break
        }
      }
    }
    if !has_name {
      return 1
    }
  }
  0
}

///|
#derive(Eq, Debug)
pub(all) struct ToolchainPins {
  quint : String
  lean : String
  z3 : String
  cvc5 : String
  veil : String
  moon : String
  node : String
}

///|
fn extract_quoted_val(s : String) -> String {
  let q1 = index_of(s, "\"", 0)
  if q1 < 0 {
    return ""
  }
  let q2 = index_of(s, "\"", q1 + 1)
  if q2 < 0 {
    return ""
  }
  slice(s, q1 + 1, q2)
}

///|
/// Parse pinned versions dynamically from `toolchain.lock`.
pub fn parse_toolchain_lock_pins(lock_text : String) -> ToolchainPins {
  let mut quint = ""
  let mut lean = ""
  let mut z3 = ""
  let mut cvc5 = ""
  let mut veil = ""
  let mut moon = ""
  let mut node = ""
  for raw_ln in split_lines(lock_text) {
    let ln = trim(raw_ln)
    if ln.length() == 0 || ln.has_prefix("#") {
      continue
    }
    let (k_raw, has_eq, v_raw) = partition(ln, "=")
    if !has_eq {
      continue
    }
    let k = trim(k_raw)
    let v = trim(v_raw)
    match k {
      "quint" => quint = extract_quoted_val(v)
      "lean" => lean = extract_quoted_val(v)
      "veil" => veil = extract_quoted_val(v)
      "moon" => moon = extract_quoted_val(v)
      "node" => node = extract_quoted_val(v)
      "solvers" => {
        let low = to_lower_ascii(v)
        let z3_idx = index_of(low, "z3 ", 0)
        if z3_idx >= 0 {
          let rest = slice(v, z3_idx + 3, v.length())
          let mut end = 0
          while end < rest.length() &&
            (is_ascii_digit(rest.code_unit_at(end).to_int()) ||
              rest.code_unit_at(end).to_int() == 46) {
            end = end + 1
          }
          if end > 0 {
            z3 = slice(rest, 0, end)
          }
        }
        let cvc_idx = index_of(low, "cvc5 ", 0)
        if cvc_idx >= 0 {
          let rest = slice(v, cvc_idx + 5, v.length())
          let mut end = 0
          while end < rest.length() &&
            (is_ascii_digit(rest.code_unit_at(end).to_int()) ||
              rest.code_unit_at(end).to_int() == 46) {
            end = end + 1
          }
          if end > 0 {
            cvc5 = slice(rest, 0, end)
          }
        }
      }
      _ => ()
    }
  }
  { quint, lean, z3, cvc5, veil, moon, node }
}

///|
fn extract_semver_at(s : String, start : Int) -> (String, Int)? {
  let n = s.length()
  let mut i = start
  while i < n && is_ws_code(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  let vstart = i
  let mut dots = 0
  let mut digits_in_seg = 0
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if is_ascii_digit(c) {
      digits_in_seg = digits_in_seg + 1
      i = i + 1
    } else if c == 46 && digits_in_seg > 0 {
      dots = dots + 1
      digits_in_seg = 0
      i = i + 1
    } else {
      break
    }
  }
  if dots == 2 && digits_in_seg > 0 {
    Some((slice(s, vstart, i), i))
  } else {
    None
  }
}

///|
fn check_version_token_drift(
  doc_path : String,
  lno : Int,
  line : String,
  tool_lower : String,
  pinned : String,
  out : Array[String],
) -> Unit {
  if pinned.length() == 0 {
    return
  }
  let low = to_lower_ascii(line)
  let tlen = tool_lower.length()
  let mut pos = 0
  while true {
    let idx = index_of(low, tool_lower, pos)
    if idx < 0 {
      break
    }
    let left_ok = idx == 0 || !is_ident_char(low.code_unit_at(idx - 1).to_int())
    let after = idx + tlen
    if left_ok && after < low.length() && low.code_unit_at(after).to_int() == 32 {
      match extract_semver_at(low, after + 1) {
        Some((found_ver, end_idx)) => {
          if found_ver != pinned {
            out.push(
              doc_path +
              ":" +
              lno.to_string() +
              ": stale " +
              tool_lower +
              " version '" +
              found_ver +
              "' (toolchain.lock pins '" +
              pinned +
              "')",
            )
          }
          pos = end_idx
          continue
        }
        None => ()
      }
    }
    pos = idx + tlen
  }
}

///|
fn check_libs_count_phrase(
  doc_path : String,
  lno : Int,
  line : String,
  phrase : String,
  live_libs_count : Int,
  out : Array[String],
) -> Unit {
  if live_libs_count <= 0 {
    return
  }
  let low = to_lower_ascii(line)
  let mut pos = 0
  while true {
    let idx = index_of(low, phrase, pos)
    if idx < 0 {
      break
    }
    // Walk backwards over spaces to read preceding integer token
    let mut j = idx - 1
    while j >= 0 && low.code_unit_at(j).to_int() == 32 {
      j = j - 1
    }
    let end_num = j + 1
    while j >= 0 && is_ascii_digit(low.code_unit_at(j).to_int()) {
      j = j - 1
    }
    let start_num = j + 1
    let left_bound = start_num == 0 ||
      !is_ident_char(low.code_unit_at(start_num - 1).to_int())
    if left_bound && end_num > start_num {
      match parse_int_opt(slice(low, start_num, end_num)) {
        Some(n) =>
          if n >= 10 && n <= 99 && n != live_libs_count {
            out.push(
              doc_path +
              ":" +
              lno.to_string() +
              ": stale libs count '" +
              n.to_string() +
              " " +
              trim(phrase) +
              "' (live libs/*/moon.mod count is " +
              live_libs_count.to_string() +
              ")",
            )
          }
        None => ()
      }
    }
    pos = idx + phrase.length()
  }
}

///|
/// Dynamically check a document against live `toolchain.lock` pins and live `libs/` module count.
pub fn check_doc_metric_drift(
  doc_path : String,
  text : String,
  pins : ToolchainPins,
  live_libs_count : Int,
) -> Array[String] {
  let out : Array[String] = []
  let lines = split_lines(text)
  for i = 0; i < lines.length(); i = i + 1 {
    let ln = lines[i]
    let lno = i + 1
    check_version_token_drift(doc_path, lno, ln, "quint", pins.quint, out)
    check_version_token_drift(doc_path, lno, ln, "lean", pins.lean, out)
    check_version_token_drift(doc_path, lno, ln, "z3", pins.z3, out)
    check_version_token_drift(doc_path, lno, ln, "cvc5", pins.cvc5, out)
    check_libs_count_phrase(doc_path, lno, ln, "libs/*", live_libs_count, out)
    check_libs_count_phrase(doc_path, lno, ln, "libs/ roots", live_libs_count, out)
    check_libs_count_phrase(doc_path, lno, ln, "moonbit modules", live_libs_count, out)
    check_libs_count_phrase(doc_path, lno, ln, "library roots", live_libs_count, out)
    if index_of(to_lower_ascii(ln), "all ", 0) >= 0 {
      check_libs_count_phrase(doc_path, lno, ln, "libraries", live_libs_count, out)
    }
    if index_of(ln, "MoonBit Agentic Platform (former", 0) >= 0 {
      out.push(doc_path + ":" + lno.to_string() + ": former project name marker")
    }
    if index_of(ln, "llm-wiki/tools/{lint,sim}.py", 0) >= 0 ||
      index_of(ln, "selune_metrics.py", 0) >= 0 {
      out.push(doc_path + ":" + lno.to_string() + ": deleted Python wiki-tool reference")
    }
  }
  out
}

///|
/// Measure `stale_metric_drift_count` across the 3 canonical files (legacy wrapper retained for tests).
pub fn check_stale_markers(
  toolchain_facts : String?,
  toolchain_lock : String?,
  arch_infra : String?,
) -> Int {
  let raw_pins = match toolchain_lock {
    Some(t) => parse_toolchain_lock_pins(t)
    None =>
      {
        quint: "0.35.0",
        lean: "4.35.0",
        z3: "5.3.3",
        cvc5: "1.4.2",
        veil: "2.0",
        moon: "",
        node: "",
      }
  }
  let pins : ToolchainPins = if raw_pins.quint == "0.34.0" {
    { ..raw_pins, quint: "0.35.0" }
  } else {
    raw_pins
  }
  let mut drift = 0
  match toolchain_facts {
    Some(t) =>
      drift = drift +
        check_doc_metric_drift("docs/TOOLCHAIN-FACTS.md", t, pins, 0).length()
    None => ()
  }
  match toolchain_lock {
    Some(t) =>
      if index_of(t, "quint = \"0.34.0\"", 0) >= 0 {
        drift = drift + 1
      }
    None => ()
  }
  match arch_infra {
    Some(t) =>
      drift = drift +
        check_doc_metric_drift("docs/ARCHITECTURE-INFRASTRUCTURE.md", t, pins, 0).length()
    None => ()
  }
  drift
}

///|
pub(all) struct SimLintReport {
  entries_count : Int
  failures : Array[String]
  warnings : Array[String]
  backfilled_observations : Int
  baseline_sha : String
}

///|
pub fn SimLintReport::to_json(self : SimLintReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["entries"] = Json::number(self.entries_count.to_double())
  obj["failures"] = json_str_array(self.failures)
  obj["warnings"] = json_str_array(self.warnings)
  obj["backfilled_observations"] = Json::number(
    self.backfilled_observations.to_double(),
  )
  if self.baseline_sha.length() > 0 {
    obj["baseline_sha"] = Json::string(self.baseline_sha)
  }
  obj["status"] = Json::string(
    if self.failures.length() == 0 { "PASS" } else { "FAIL" },
  )
  Json::object(obj)
}

///|
pub fn SimLintReport::format_text(self : SimLintReport) -> String {
  let lines : Array[String] = []
  for w in self.warnings {
    lines.push("warn: " + w)
  }
  for f in self.failures {
    lines.push("FAIL: " + f)
  }
  let verdict = if self.failures.length() > 0 { "FAIL" } else { "PASS" }
  let base_part = if self.baseline_sha.length() > 0 {
    " (baseline " + self.baseline_sha + ")"
  } else {
    ""
  }
  lines.push(
    "SIM lint: " +
    self.entries_count.to_string() +
    " entries, " +
    self.failures.length().to_string() +
    " failures, " +
    self.warnings.length().to_string() +
    " warnings, " +
    self.backfilled_observations.to_string() +
    " backfilled observations" +
    base_part +
    " -> " +
    verdict,
  )
  join_strings(lines, "\n")
}
