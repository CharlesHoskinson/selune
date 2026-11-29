///|
/// Pure MoonBit Self-Improvement Memory (SIM) model, parser, renderer,
/// prediction evaluator, metric registry parser, and pure metric calculators
/// (WCAG 2.1 contrast math, Veil bound check, stale-marker check).
/// Matches `llm-wiki/tools/sim.py` and `selune_metrics.py` 100%.

///|
pub let sim_max_lines : Int = 60

///|
pub let sim_pending : String = "(pending)"

///|
pub let sim_default_window : String = "24h"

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
#derive(Eq, Debug)
pub(all) struct SimPrediction {
  metric : String
  op : String
  want : Double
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
  let parsed : Array[SimPrediction] = []
  for p in preds {
    match parse_prediction(p) {
      Ok(pr) => parsed.push(pr)
      Err(e) => return Err(e)
    }
  }
  let named : Map[String, String] = Map([])
  let named_order : Array[String] = []
  let bare : Array[String] = []
  for v in values {
    let (k, found, val) = partition(v, "=")
    if found {
      let kk = trim(k)
      if !named.contains(kk) {
        named_order.push(kk)
      }
      named[kk] = trim(val)
    } else {
      bare.push(trim(v))
    }
  }
  if bare.length() > 0 {
    if parsed.length() != 1 || named_order.length() > 0 {
      return Err(
        "with more than one prediction, give each value as name=V",
      )
    }
    let m = parsed[0].metric
    named[m] = bare[0]
    named_order.push(m)
  }
  let shown : Array[String] = []
  for k in named_order {
    match named.get(k) {
      Some(v) => shown.push(k + "=" + v)
      None => ()
    }
  }
  let mut any_false = false
  let mut all_true = parsed.length() > 0
  for pr in parsed {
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
#derive(Eq, Debug)
pub(all) struct SimRecheck {
  at : String
  verdict : String
  end : String
  streak : Int
}

///|
pub(all) struct SimAttempt {
  mut n : Int
  head : Map[String, String]
  flags : Array[String]
  fields : Array[(String, String)]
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
pub fn SimAttempt::recheck(self : SimAttempt) -> SimRecheck? {
  let r = self.get("recheck")
  if r.length() == 0 {
    return None
  }
  let cols = split_by_str(r, " | ")
  let at = if cols.length() > 0 { trim(cols[0]) } else { "" }
  let verdict = if cols.length() > 1 { trim(cols[1]) } else { "unknown" }
  let end = match extract_window_span(r) {
    Some((_, b)) => b
    None => at
  }
  let streak = extract_streak(r)
  Some({ at, verdict, end, streak })
}

///|
pub fn SimAttempt::final_verdict(self : SimAttempt) -> String {
  let v = self.verdict()
  match self.recheck() {
    Some(rc) => if v == "met" && rc.verdict == "missed" { "missed" } else { v }
    None => v
  }
}

///|
pub fn SimAttempt::streak(self : SimAttempt) -> Int {
  match self.recheck() {
    Some(rc) => rc.streak
    None => if self.verdict() == "met" { 1 } else { 0 }
  }
}

///|
pub fn SimAttempt::last_window_end(self : SimAttempt) -> String {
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
  let dep = self.head_or("deployed_at", "")
  if dep.length() > 0 {
    parts.push("deployed_at=" + dep)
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
  let last_final = last.final_verdict()
  if last_final == "met" {
    let st = last.streak()
    let safe_st = if st < 0 { 0 } else { st }
    if @proofs.sim_is_fixed(true, safe_st) {
      "fixed"
    } else {
      "open"
    }
  } else {
    let mut earlier_met = last.verdict() == "met"
    for i = 0; i + 1 < decided.length(); i = i + 1 {
      if decided[i].verdict() == "met" {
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
    "---",
    "# " + id_v,
    "",
  ]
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
      let fv = last.final_verdict()
      s = s + ", " + fv
      if fv == "met" {
        s = s + " x" + last.streak().to_string()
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
/// Render `SIM.md` byte-identically to `sim.py index`.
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
    "# SIM: self-improvement memory",
    "",
    "Generated by `sim.py index`. Do not edit by hand. Read all of this file: the table, then the full record.",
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
    out.push("### " + e.id() + " (" + e.status() + ")")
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
/// Measure `veil_mc_unbounded_oom` from `spec/cell_lifecycle_test.qnt` contents.
pub fn check_veil_mc_text(qnt_opt : String?) -> Int {
  match qnt_opt {
    Some(text) => if index_of(text, "mcStateBound", 0) >= 0 { 0 } else { 1 }
    None => 1
  }
}

///|
/// Measure `stale_metric_drift_count` across the 3 canonical files.
pub fn check_stale_markers(
  toolchain_facts : String?,
  toolchain_lock : String?,
  arch_infra : String?,
) -> Int {
  let mut drift = 0
  match toolchain_facts {
    Some(t) =>
      if index_of(t, "Quint 0.34.0", 0) >= 0 {
        drift = drift + 1
      }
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
      if index_of(t, "MoonBit Agentic Platform (former", 0) >= 0 {
        drift = drift + 1
      }
    None => ()
  }
  drift
}

///|
pub(all) struct SimLintReport {
  entries_count : Int
  failures : Array[String]
  warnings : Array[String]
}

///|
pub fn SimLintReport::to_json(self : SimLintReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["entries"] = Json::number(self.entries_count.to_double())
  obj["failures"] = json_str_array(self.failures)
  obj["warnings"] = json_str_array(self.warnings)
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
  lines.push(
    "SIM lint: " +
    self.entries_count.to_string() +
    " entries, " +
    self.failures.length().to_string() +
    " failures, " +
    self.warnings.length().to_string() +
    " warnings -> " +
    verdict,
  )
  join_strings(lines, "\n")
}
