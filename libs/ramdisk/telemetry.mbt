///|
/// Unified Memory Telemetry (`SRC-001`) for Dreamscape (`hoskinson/agentic_ramdisk`).
/// Parses Linux `/proc/meminfo`, `/proc/pressure/memory`, mount stats, and NVIDIA
/// compute-app / GPU observations with explicit availability tracking.

// ============================================================================
// Telemetry Threshold Constants (`research-synthesis.md` Section 1)
// ============================================================================

///|
pub const MEM_AVAILABLE_WARN_BYTES : Int64 = 25_769_803_776L // 24 GiB

///|
pub const MEM_AVAILABLE_CRIT_BYTES : Int64 = 17_179_869_184L // 16 GiB

///|
pub const SCRATCH_BYTES_WARN_PCT : Int64 = 75L

///|
pub const SCRATCH_BYTES_CRIT_PCT : Int64 = 90L

///|
pub const SCRATCH_INODES_CRIT_PCT : Int64 = 90L

///|
pub const PSI_SOME_AVG10_WARN_HUNDREDTHS : Int = 500 // 5.00%

///|
pub const PSI_SOME_AVG10_CRIT_HUNDREDTHS : Int = 1500 // 15.00%

///|
pub const PSI_FULL_AVG10_WARN_HUNDREDTHS : Int = 100 // 1.00%

///|
pub const PSI_FULL_AVG10_CRIT_HUNDREDTHS : Int = 1000 // 10.00%

///|
pub const GPU_TEMP_WARN_C : Int = 85

///|
pub const GPU_TEMP_CRIT_C : Int = 92

///|
pub const DEFAULT_TELEMETRY_MAX_AGE_MS : Int64 = 30_000L

///|
const TEL_INT64_MAX : Int64 = 9_223_372_036_854_775_807L

///|
const TEL_INT_MAX : Int = 2_147_483_647

// ============================================================================
// Domain Types
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum TelemetryObservation[T] {
  Available(T)
  Unavailable(String)
}

///|
#derive(Eq, Debug)
pub(all) struct MemInfo {
  mem_total_bytes : Int64
  mem_available_bytes : Int64
  swap_total_bytes : Int64
  swap_free_bytes : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct PsiAverages {
  avg10_hundredths : Int
  avg60_hundredths : Int
  avg300_hundredths : Int
  total_us : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct MemoryPsi {
  some : PsiAverages
  full : PsiAverages
}

///|
#derive(Eq, Debug)
pub(all) struct GpuProcessEntry {
  pid : Int
  process_name : String
  used_memory_bytes : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct GpuAggregateMemory {
  total_bytes : Int64
  used_bytes : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct GpuObservation {
  aggregate_memory : TelemetryObservation[GpuAggregateMemory]
  processes : TelemetryObservation[Array[GpuProcessEntry]]
  temperature_c : TelemetryObservation[Int]
}

///|
#derive(Eq, Debug)
pub(all) struct HostTelemetry {
  sample_boottime_ms : Int64
  sample_realtime_ms : Int64
  max_sample_age_ms : Int64
  mount_path : String
  disk_governor_stop_path : String
  disk_governor_stop : Bool
  meminfo : MemInfo
  psi : TelemetryObservation[MemoryPsi]
  scratch : TelemetryObservation[MountStat]
  gpu : GpuObservation
  severity : Severity
  findings : Array[String]
}

// ============================================================================
// Private String, Integer, and Exact Ratio Helpers (`tel_` prefix)
// ============================================================================

///|
fn tel_is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

///|
fn tel_trim(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && tel_is_ws(chars[start]) {
    start = start + 1
  }
  while end > start && tel_is_ws(chars[end - 1]) {
    end = end - 1
  }
  if start == 0 && end == chars.length() {
    return s
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn tel_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    let code = c.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char((code + 32).unsafe_to_char())
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn tel_split_ws(s : String) -> Array[String] {
  let parts : Array[String] = []
  let chars = s.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    while i < n && tel_is_ws(chars[i]) {
      i = i + 1
    }
    if i >= n {
      break
    }
    let sb = StringBuilder()
    while i < n && !tel_is_ws(chars[i]) {
      sb.write_char(chars[i])
      i = i + 1
    }
    parts.push(sb.to_string())
  }
  parts
}

///|
fn tel_substr(chars : Array[Char], start : Int, end : Int) -> String {
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn tel_checked_add_i64(a : Int64, b : Int64) -> Int64? {
  if a < 0L || b < 0L {
    return None
  }
  if a > TEL_INT64_MAX - b {
    None
  } else {
    Some(a + b)
  }
}

///|
fn tel_checked_mul_i64(a : Int64, b : Int64) -> Int64? {
  if a < 0L || b < 0L {
    return None
  }
  if a == 0L || b == 0L {
    return Some(0L)
  }
  if a > TEL_INT64_MAX / b {
    None
  } else {
    Some(a * b)
  }
}

///|
fn tel_parse_nonneg_i64(raw : String) -> Int64? {
  let s = tel_trim(raw)
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc = 0L
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    let d = (c.to_int() - '0'.to_int()).to_int64()
    if acc > (TEL_INT64_MAX - d) / 10L {
      return None
    }
    acc = acc * 10L + d
  }
  Some(acc)
}

///|
fn tel_parse_nonneg_int(raw : String) -> Int? {
  let s = tel_trim(raw)
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc = 0
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    let d = c.to_int() - '0'.to_int()
    if acc > (TEL_INT_MAX - d) / 10 {
      return None
    }
    acc = acc * 10 + d
  }
  Some(acc)
}

///|
fn tel_parse_signed_int(raw : String) -> Int? {
  let s = tel_trim(raw)
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  if chars[0] == '-' {
    if chars.length() == 1 {
      return None
    }
    match tel_parse_nonneg_int(tel_substr(chars, 1, chars.length())) {
      Some(v) => Some(-v)
      None => None
    }
  } else {
    tel_parse_nonneg_int(s)
  }
}

///|
/// Parse a non-negative percentage string (0.00..=100.00) into exact hundredths.
fn tel_parse_pct_hundredths(raw : String) -> Int? {
  let s = tel_trim(raw)
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut dot_idx = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '.' {
      if dot_idx >= 0 {
        return None
      }
      dot_idx = i
    }
  }
  let whole_str = if dot_idx < 0 { s } else { tel_substr(chars, 0, dot_idx) }
  let frac_str = if dot_idx < 0 {
    ""
  } else {
    tel_substr(chars, dot_idx + 1, chars.length())
  }
  if whole_str.length() == 0 {
    return None
  }
  let whole = match tel_parse_nonneg_int(whole_str) {
    Some(v) => v
    None => return None
  }
  if whole > 100 {
    return None
  }
  let frac_chars = frac_str.to_array()
  if dot_idx >= 0 && (frac_chars.length() == 0 || frac_chars.length() > 2) {
    return None
  }
  let frac = if frac_chars.length() == 0 {
    0
  } else if frac_chars.length() == 1 {
    let c0 = frac_chars[0]
    if c0 < '0' || c0 > '9' {
      return None
    }
    (c0.to_int() - '0'.to_int()) * 10
  } else {
    let c0 = frac_chars[0]
    let c1 = frac_chars[1]
    if c0 < '0' || c0 > '9' || c1 < '0' || c1 > '9' {
      return None
    }
    (c0.to_int() - '0'.to_int()) * 10 + (c1.to_int() - '0'.to_int())
  }
  let total = whole * 100 + frac
  if total > 10000 {
    None
  } else {
    Some(total)
  }
}

///|
/// Format exact hundredths of a percent (e.g. 501 -> "5.01", 14 -> "0.14").
pub fn format_hundredths_pct(hundredths : Int) -> String {
  let neg = hundredths < 0
  let v = if neg { -hundredths } else { hundredths }
  let whole = v / 100
  let frac = v % 100
  let sb = StringBuilder()
  if neg {
    sb.write_char('-')
  }
  sb.write_string(whole.to_string())
  sb.write_char('.')
  if frac < 10 {
    sb.write_char('0')
  }
  sb.write_string(frac.to_string())
  sb.to_string()
}

///|
/// Overflow-free exact check for `used / total >= pct / 100` where `0 <= pct <= 100`.
/// Fails closed (`true`) on invalid `total <= 0` or `used < 0`.
pub fn ratio_ge_percent(used : Int64, total : Int64, pct : Int64) -> Bool {
  if total <= 0L || used < 0L || pct < 0L || pct > 100L {
    return true
  }
  if used >= total {
    return true
  }
  let q = total / 100L
  let r = total % 100L
  let threshold = q * pct + (r * pct + 99L) / 100L
  used >= threshold
}

///|
/// Compute floor percentage in hundredths (`0..=10000`) without Int64 overflow.
fn tel_pct_hundredths(used : Int64, total : Int64) -> Int {
  if total <= 0L || used <= 0L {
    return 0
  }
  if used >= total {
    return 10000
  }
  let raw = if used <= TEL_INT64_MAX / 10000L {
    used * 10000L / total
  } else {
    let scaled_den = total / 10000L
    if scaled_den <= 0L {
      10000L
    } else {
      used / scaled_den
    }
  }
  if raw > 10000L {
    10000
  } else {
    raw.to_int()
  }
}

///|
fn tel_max_severity(a : Severity, b : Severity) -> Severity {
  match (a, b) {
    (Critical, _) | (_, Critical) => Critical
    (Warning, _) | (_, Warning) => Warning
    _ => Healthy
  }
}

///|
fn tel_is_unavailable_token(raw : String) -> Bool {
  let lo = tel_ascii_lower(tel_trim(raw))
  lo.length() == 0 ||
  lo == "[n/a]" ||
  lo == "n/a" ||
  lo == "[not supported]" ||
  lo == "not supported" ||
  lo == "[unknown error]" ||
  lo == "unknown" ||
  lo == "none"
}

///|
fn tel_unit_multiplier(unit : String) -> Int64? {
  let lo = tel_ascii_lower(tel_trim(unit))
  if lo == "" || lo == "b" || lo == "bytes" {
    Some(1L)
  } else if lo == "kb" || lo == "kib" {
    Some(1024L)
  } else if lo == "mb" || lo == "mib" {
    Some(MIB)
  } else if lo == "gb" || lo == "gib" {
    Some(GIB)
  } else {
    None
  }
}

///|
fn tel_parse_gpu_mem_bytes(raw : String) -> Result[Int64, String] {
  let trimmed = tel_trim(raw)
  if tel_is_unavailable_token(trimmed) {
    return Err("GPU memory counter unavailable (\{trimmed})")
  }
  let tokens = tel_split_ws(trimmed)
  if tokens.length() == 0 || tokens.length() > 2 {
    return Err("invalid GPU memory token: \{trimmed}")
  }
  let num = match tel_parse_nonneg_i64(tokens[0]) {
    Some(v) => v
    None => return Err("non-integer GPU memory value: \{trimmed}")
  }
  let mult = if tokens.length() == 1 {
    MIB
  } else {
    match tel_unit_multiplier(tokens[1]) {
      Some(m) => m
      None => return Err("unknown GPU memory unit: \{tokens[1]}")
    }
  }
  match tel_checked_mul_i64(num, mult) {
    Some(bytes) => Ok(bytes)
    None => Err("GPU memory byte overflow: \{trimmed}")
  }
}

// ============================================================================
// Parsers (`/proc/meminfo`, `/proc/pressure/memory`, `nvidia-smi`)
// ============================================================================

///|
/// Parse Linux `/proc/meminfo` into exact byte counts.
/// Requires `MemTotal` and `MemAvailable`; parses `SwapTotal` and `SwapFree` when present.
pub fn parse_proc_meminfo(content : String) -> Result[MemInfo, DreamscapeError] {
  let mut mem_total : Int64? = None
  let mut mem_available : Int64? = None
  let mut swap_total : Int64? = None
  let mut swap_free : Int64? = None

  for raw_line in content.split("\n") {
    let line = tel_trim(raw_line.to_owned())
    if line.length() == 0 {
      continue
    }
    let chars = line.to_array()
    let mut colon = -1
    for i = 0; i < chars.length(); i = i + 1 {
      if chars[i] == ':' {
        colon = i
        break
      }
    }
    if colon <= 0 {
      continue
    }
    let key = tel_trim(tel_substr(chars, 0, colon))
    if key != "MemTotal" &&
      key != "MemAvailable" &&
      key != "SwapTotal" &&
      key != "SwapFree" {
      continue
    }
    let rest = tel_trim(tel_substr(chars, colon + 1, chars.length()))
    let tokens = tel_split_ws(rest)
    if tokens.length() == 0 || tokens.length() > 2 {
      return Err(InvalidInput("malformed /proc/meminfo line for \{key}"))
    }
    let raw_val = match tel_parse_nonneg_i64(tokens[0]) {
      Some(v) => v
      None => return Err(InvalidInput("invalid integer in /proc/meminfo for \{key}"))
    }
    let mult = if tokens.length() == 1 {
      1L
    } else {
      match tel_unit_multiplier(tokens[1]) {
        Some(m) => m
        None =>
          return Err(
            InvalidInput("unsupported unit \{tokens[1]} in /proc/meminfo for \{key}"),
          )
      }
    }
    let bytes = match tel_checked_mul_i64(raw_val, mult) {
      Some(b) => b
      None => return Err(InvalidInput("byte overflow in /proc/meminfo for \{key}"))
    }
    if key == "MemTotal" {
      mem_total = Some(bytes)
    } else if key == "MemAvailable" {
      mem_available = Some(bytes)
    } else if key == "SwapTotal" {
      swap_total = Some(bytes)
    } else if key == "SwapFree" {
      swap_free = Some(bytes)
    }
  }

  let total = match mem_total {
    Some(v) =>
      if v <= 0L {
        return Err(InvalidInput("MemTotal must be positive"))
      } else {
        v
      }
    None => return Err(InvalidInput("missing MemTotal in /proc/meminfo"))
  }
  let avail = match mem_available {
    Some(v) => v
    None => return Err(InvalidInput("missing MemAvailable in /proc/meminfo"))
  }
  let stotal = match swap_total {
    Some(v) => v
    None => 0L
  }
  let sfree = match swap_free {
    Some(v) => v
    None => 0L
  }
  Ok({
    mem_total_bytes: total,
    mem_available_bytes: avail,
    swap_total_bytes: stotal,
    swap_free_bytes: sfree,
  })
}

///|
fn tel_parse_psi_line(tokens : Array[String], label : String) -> Result[PsiAverages, DreamscapeError] {
  let mut avg10 : Int? = None
  let mut avg60 : Int? = None
  let mut avg300 : Int? = None
  let mut total : Int64? = None
  for i = 1; i < tokens.length(); i = i + 1 {
    let tok = tokens[i]
    let chars = tok.to_array()
    let mut eq_idx = -1
    for j = 0; j < chars.length(); j = j + 1 {
      if chars[j] == '=' {
        eq_idx = j
        break
      }
    }
    if eq_idx <= 0 || eq_idx + 1 >= chars.length() {
      return Err(InvalidInput("malformed PSI field '\{tok}' on \{label} line"))
    }
    let k = tel_substr(chars, 0, eq_idx)
    let v = tel_substr(chars, eq_idx + 1, chars.length())
    if k == "avg10" {
      match tel_parse_pct_hundredths(v) {
        Some(h) => avg10 = Some(h)
        None => return Err(InvalidInput("invalid PSI \{label} avg10: \{v}"))
      }
    } else if k == "avg60" {
      match tel_parse_pct_hundredths(v) {
        Some(h) => avg60 = Some(h)
        None => return Err(InvalidInput("invalid PSI \{label} avg60: \{v}"))
      }
    } else if k == "avg300" {
      match tel_parse_pct_hundredths(v) {
        Some(h) => avg300 = Some(h)
        None => return Err(InvalidInput("invalid PSI \{label} avg300: \{v}"))
      }
    } else if k == "total" {
      match tel_parse_nonneg_i64(v) {
        Some(t) => total = Some(t)
        None => return Err(InvalidInput("invalid PSI \{label} total: \{v}"))
      }
    }
  }
  let a10 = match avg10 {
    Some(v) => v
    None => return Err(InvalidInput("missing PSI \{label} avg10"))
  }
  let a60 = match avg60 {
    Some(v) => v
    None => return Err(InvalidInput("missing PSI \{label} avg60"))
  }
  let a300 = match avg300 {
    Some(v) => v
    None => return Err(InvalidInput("missing PSI \{label} avg300"))
  }
  let tot = match total {
    Some(v) => v
    None => 0L
  }
  Ok({
    avg10_hundredths: a10,
    avg60_hundredths: a60,
    avg300_hundredths: a300,
    total_us: tot,
  })
}

///|
/// Parse Linux `/proc/pressure/memory` into exact fixed-point hundredths of a percent.
pub fn parse_proc_memory_psi(content : String) -> Result[MemoryPsi, DreamscapeError] {
  let mut some_avg : PsiAverages? = None
  let mut full_avg : PsiAverages? = None

  for raw_line in content.split("\n") {
    let line = tel_trim(raw_line.to_owned())
    if line.length() == 0 {
      continue
    }
    let tokens = tel_split_ws(line)
    if tokens.length() == 0 {
      continue
    }
    if tokens[0] == "some" {
      match tel_parse_psi_line(tokens, "some") {
        Ok(p) => some_avg = Some(p)
        Err(e) => return Err(e)
      }
    } else if tokens[0] == "full" {
      match tel_parse_psi_line(tokens, "full") {
        Ok(p) => full_avg = Some(p)
        Err(e) => return Err(e)
      }
    }
  }

  let s = match some_avg {
    Some(v) => v
    None => return Err(InvalidInput("missing 'some' line in /proc/pressure/memory"))
  }
  let f = match full_avg {
    Some(v) => v
    None => return Err(InvalidInput("missing 'full' line in /proc/pressure/memory"))
  }
  Ok({ some: s, full: f })
}

///|
/// Parse `nvidia-smi --query-compute-apps=pid,process_name,used_gpu_memory --format=csv,noheader,nounits`.
/// Returns `Unavailable(reason)` if counters are missing, `[N/A]`, `[Not Supported]`, or unparseable.
/// Never guesses 0 for unavailable counters.
pub fn parse_nvidia_smi_compute_apps(csv : String) -> TelemetryObservation[Array[GpuProcessEntry]] {
  let entries : Array[GpuProcessEntry] = []
  let mut running_total = 0L

  for raw_line in csv.split("\n") {
    let line = tel_trim(raw_line.to_owned())
    if line.length() == 0 {
      continue
    }
    let lower = tel_ascii_lower(line)
    if lower == "no running processes found" {
      continue
    }
    if tel_is_unavailable_token(line) {
      return Unavailable("per-process GPU counters unavailable (\{line})")
    }
    let chars = line.to_array()
    let mut first_comma = -1
    let mut last_comma = -1
    for i = 0; i < chars.length(); i = i + 1 {
      if chars[i] == ',' {
        if first_comma < 0 {
          first_comma = i
        }
        last_comma = i
      }
    }
    if first_comma < 0 || last_comma <= first_comma {
      return Unavailable("malformed nvidia-smi compute-apps row: \{line}")
    }
    let pid_str = tel_trim(tel_substr(chars, 0, first_comma))
    if tel_ascii_lower(pid_str) == "pid" {
      // Optional CSV header row
      continue
    }
    let proc_name = tel_trim(tel_substr(chars, first_comma + 1, last_comma))
    let mem_str = tel_trim(tel_substr(chars, last_comma + 1, chars.length()))
    let pid = match tel_parse_nonneg_int(pid_str) {
      Some(p) =>
        if p <= 0 {
          return Unavailable("invalid GPU compute-app pid: \{pid_str}")
        } else {
          p
        }
      None => return Unavailable("unparseable GPU compute-app pid: \{pid_str}")
    }
    let used_bytes = match tel_parse_gpu_mem_bytes(mem_str) {
      Ok(b) => b
      Err(reason) => return Unavailable(reason)
    }
    running_total = match tel_checked_add_i64(running_total, used_bytes) {
      Some(sum) => sum
      None => return Unavailable("observed GPU process memory sum overflow")
    }
    entries.push({ pid, process_name: proc_name, used_memory_bytes: used_bytes })
  }
  Available(entries)
}

///|
/// Parse `nvidia-smi --query-gpu=memory.total,memory.used,temperature.gpu --format=csv,noheader,nounits`.
/// Returns `(aggregate_memory, temperature_c)`, preserving explicit `Unavailable(reason)` per field
/// (e.g. unified memory hosts where aggregate GPU memory is `[N/A]` while temperature is numeric).
pub fn parse_nvidia_smi_gpu_query(
  csv : String,
) -> (TelemetryObservation[GpuAggregateMemory], TelemetryObservation[Int]) {
  let mut saw_row = false
  let mut agg_total = 0L
  let mut agg_used = 0L
  let mut agg_unavailable : String? = None
  let mut max_temp : Int? = None
  let mut temp_unavailable : String? = None

  for raw_line in csv.split("\n") {
    let line = tel_trim(raw_line.to_owned())
    if line.length() == 0 {
      continue
    }
    let parts : Array[String] = []
    for p in line.split(",") {
      parts.push(tel_trim(p.to_owned()))
    }
    if parts.length() != 3 {
      let msg = "malformed nvidia-smi gpu query row: \{line}"
      return (Unavailable(msg), Unavailable(msg))
    }
    if tel_ascii_lower(parts[0]).has_prefix("memory.total") {
      continue
    }
    saw_row = true
    match (tel_parse_gpu_mem_bytes(parts[0]), tel_parse_gpu_mem_bytes(parts[1])) {
      (Ok(t), Ok(u)) =>
        match (tel_checked_add_i64(agg_total, t), tel_checked_add_i64(agg_used, u)) {
          (Some(nt), Some(nu)) => {
            agg_total = nt
            agg_used = nu
          }
          _ => agg_unavailable = Some("aggregate GPU memory counter overflow")
        }
      (Err(r), _) => agg_unavailable = Some("aggregate GPU memory counter unavailable: \{r}")
      (_, Err(r)) => agg_unavailable = Some("aggregate GPU memory counter unavailable: \{r}")
    }

    if tel_is_unavailable_token(parts[2]) {
      temp_unavailable = Some("GPU temperature counter unavailable (\{parts[2]})")
    } else {
      match tel_parse_signed_int(parts[2]) {
        Some(tc) =>
          match max_temp {
            Some(prev) => if tc > prev { max_temp = Some(tc) }
            None => max_temp = Some(tc)
          }
        None => temp_unavailable = Some("invalid GPU temperature value: \{parts[2]}")
      }
    }
  }

  if !saw_row {
    let msg = "nvidia-smi gpu query returned no rows"
    return (Unavailable(msg), Unavailable(msg))
  }
  let agg_obs = match agg_unavailable {
    Some(reason) => Unavailable(reason)
    None => Available({ total_bytes: agg_total, used_bytes: agg_used })
  }
  let temp_obs = match max_temp {
    Some(tc) => Available(tc)
    None =>
      match temp_unavailable {
        Some(reason) => Unavailable(reason)
        None => Unavailable("GPU temperature unavailable")
      }
  }
  (agg_obs, temp_obs)
}

///|
/// Return total observed per-process GPU bytes ONLY when per-process counters are available.
/// Returns `None` when unavailable (never fabricates 0).
pub fn observed_gpu_process_bytes(obs : TelemetryObservation[Array[GpuProcessEntry]]) -> Int64? {
  match obs {
    Unavailable(_) => None
    Available(entries) => {
      let mut sum = 0L
      for e in entries {
        match tel_checked_add_i64(sum, e.used_memory_bytes) {
          Some(next) => sum = next
          None => return None
        }
      }
      Some(sum)
    }
  }
}

// ============================================================================
// Severity Classification & Telemetry Construction
// ============================================================================

///|
/// Classify host telemetry severity against exact spec thresholds (`SRC-001`).
/// Unavailable GPU counters are explicitly excluded and never treated as 0 or critical.
pub fn classify_telemetry_severity(
  meminfo : MemInfo,
  psi : TelemetryObservation[MemoryPsi],
  scratch : TelemetryObservation[MountStat],
  gpu : GpuObservation,
  disk_governor_stop : Bool,
) -> (Severity, Array[String]) {
  let mut sev = Healthy
  let findings : Array[String] = []

  if disk_governor_stop {
    sev = tel_max_severity(sev, Critical)
    findings.push("disk_governor_stop: active")
  }

  // MemAvailable: crit < 16 GiB, warn < 24 GiB
  if meminfo.mem_available_bytes < MEM_AVAILABLE_CRIT_BYTES {
    sev = tel_max_severity(sev, Critical)
    findings.push(
      "mem_available_critical: \{meminfo.mem_available_bytes} B < \{MEM_AVAILABLE_CRIT_BYTES} B",
    )
  } else if meminfo.mem_available_bytes < MEM_AVAILABLE_WARN_BYTES {
    sev = tel_max_severity(sev, Warning)
    findings.push(
      "mem_available_warning: \{meminfo.mem_available_bytes} B < \{MEM_AVAILABLE_WARN_BYTES} B",
    )
  }

  // Scratch bytes (warn >= 75%, crit >= 90%) and inodes (crit >= 90%)
  match scratch {
    Unavailable(_) => ()
    Available(ms) => {
      if ms.total_bytes <= 0L || ms.used_bytes < 0L {
        sev = tel_max_severity(sev, Critical)
        findings.push("scratch_mount_invalid: non-positive total_bytes or negative used_bytes")
      } else if ratio_ge_percent(ms.used_bytes, ms.total_bytes, SCRATCH_BYTES_CRIT_PCT) {
        sev = tel_max_severity(sev, Critical)
        findings.push(
          "scratch_bytes_critical: \{format_hundredths_pct(tel_pct_hundredths(ms.used_bytes, ms.total_bytes))}% >= 90%",
        )
      } else if ratio_ge_percent(ms.used_bytes, ms.total_bytes, SCRATCH_BYTES_WARN_PCT) {
        sev = tel_max_severity(sev, Warning)
        findings.push(
          "scratch_bytes_warning: \{format_hundredths_pct(tel_pct_hundredths(ms.used_bytes, ms.total_bytes))}% >= 75%",
        )
      }
      if ms.total_inodes > 0L {
        if ms.used_inodes < 0L ||
          ratio_ge_percent(ms.used_inodes, ms.total_inodes, SCRATCH_INODES_CRIT_PCT) {
          sev = tel_max_severity(sev, Critical)
          findings.push(
            "scratch_inodes_critical: \{format_hundredths_pct(tel_pct_hundredths(ms.used_inodes, ms.total_inodes))}% >= 90%",
          )
        }
      }
    }
  }

  // PSI some avg10 (warn > 5.00%, crit > 15.00%) and full avg10 (warn > 1.00%, crit > 10.00%)
  match psi {
    Unavailable(_) => ()
    Available(p) => {
      if p.some.avg10_hundredths > PSI_SOME_AVG10_CRIT_HUNDREDTHS {
        sev = tel_max_severity(sev, Critical)
        findings.push(
          "psi_some_avg10_critical: \{format_hundredths_pct(p.some.avg10_hundredths)}% > 15.00%",
        )
      } else if p.some.avg10_hundredths > PSI_SOME_AVG10_WARN_HUNDREDTHS {
        sev = tel_max_severity(sev, Warning)
        findings.push(
          "psi_some_avg10_warning: \{format_hundredths_pct(p.some.avg10_hundredths)}% > 5.00%",
        )
      }
      if p.full.avg10_hundredths > PSI_FULL_AVG10_CRIT_HUNDREDTHS {
        sev = tel_max_severity(sev, Critical)
        findings.push(
          "psi_full_avg10_critical: \{format_hundredths_pct(p.full.avg10_hundredths)}% > 10.00%",
        )
      } else if p.full.avg10_hundredths > PSI_FULL_AVG10_WARN_HUNDREDTHS {
        sev = tel_max_severity(sev, Warning)
        findings.push(
          "psi_full_avg10_warning: \{format_hundredths_pct(p.full.avg10_hundredths)}% > 1.00%",
        )
      }
    }
  }

  // Observed GPU temperature (ONLY when available): warn >= 85 C, crit >= 92 C
  match gpu.temperature_c {
    Unavailable(_) => ()
    Available(temp_c) =>
      if temp_c >= GPU_TEMP_CRIT_C {
        sev = tel_max_severity(sev, Critical)
        findings.push("gpu_temp_critical: \{temp_c} C >= \{GPU_TEMP_CRIT_C} C")
      } else if temp_c >= GPU_TEMP_WARN_C {
        sev = tel_max_severity(sev, Warning)
        findings.push("gpu_temp_warning: \{temp_c} C >= \{GPU_TEMP_WARN_C} C")
      }
  }

  (sev, findings)
}

///|
/// Build a classified `HostTelemetry` snapshot from parsed components or test fixtures.
pub fn build_host_telemetry(
  sample_boottime_ms : Int64,
  sample_realtime_ms : Int64,
  max_sample_age_ms : Int64,
  mount_path : String,
  disk_governor_stop_path : String,
  disk_governor_stop : Bool,
  meminfo : MemInfo,
  psi : TelemetryObservation[MemoryPsi],
  scratch : TelemetryObservation[MountStat],
  gpu : GpuObservation,
) -> HostTelemetry {
  let (severity, findings) = classify_telemetry_severity(
    meminfo, psi, scratch, gpu, disk_governor_stop,
  )
  {
    sample_boottime_ms,
    sample_realtime_ms,
    max_sample_age_ms,
    mount_path,
    disk_governor_stop_path,
    disk_governor_stop,
    meminfo,
    psi,
    scratch,
    gpu,
    severity,
    findings,
  }
}

///|
/// Collect live host telemetry from Linux `/proc/meminfo`, `/proc/pressure/memory`,
/// mount stat, disk-governor STOP path, and optional `nvidia-smi` counters.
pub fn collect_host_telemetry(
  mount_path : String,
  disk_governor_stop_path : String,
  max_sample_age_ms : Int64,
  meminfo_path? : String = "/proc/meminfo",
  psi_path? : String = "/proc/pressure/memory",
  probe_gpu? : Bool = true,
) -> Result[HostTelemetry, DreamscapeError] {
  if max_sample_age_ms <= 0L {
    return Err(InvalidInput("max_sample_age_ms must be positive"))
  }
  // Sample timestamps before reading virtual files so age is never underestimated.
  let sample_boottime_ms = clock_boottime_ms()
  let sample_realtime_ms = clock_realtime_ms()

  let meminfo_raw = match read_file_text(meminfo_path) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let meminfo = match parse_proc_meminfo(meminfo_raw) {
    Ok(m) => m
    Err(e) => return Err(e)
  }

  let psi : TelemetryObservation[MemoryPsi] = match read_file_text(psi_path) {
    Ok(raw) =>
      match parse_proc_memory_psi(raw) {
        Ok(p) => Available(p)
        Err(e) => Unavailable(e.message())
      }
    Err(e) => Unavailable(e.message())
  }

  let scratch : TelemetryObservation[MountStat] = match stat_mount(mount_path) {
    Ok(ms) => Available(ms)
    Err(e) => Unavailable(e.message())
  }

  let disk_governor_stop = path_exists(disk_governor_stop_path)

  let gpu : GpuObservation = if !probe_gpu {
    {
      aggregate_memory: Unavailable("gpu probe disabled"),
      processes: Unavailable("gpu probe disabled"),
      temperature_c: Unavailable("gpu probe disabled"),
    }
  } else {
    let procs : TelemetryObservation[Array[GpuProcessEntry]] = match
      run_argv([
        "nvidia-smi",
        "--query-compute-apps=pid,process_name,used_gpu_memory",
        "--format=csv,noheader,nounits",
      ]) {
      Ok(res) =>
        if res.returncode == 0 {
          parse_nvidia_smi_compute_apps(res.stdout)
        } else {
          Unavailable("nvidia-smi compute-apps exited \{res.returncode}")
        }
      Err(e) => Unavailable(e.message())
    }
    let (agg_mem, temp_c) = match
      run_argv([
        "nvidia-smi",
        "--query-gpu=memory.total,memory.used,temperature.gpu",
        "--format=csv,noheader,nounits",
      ]) {
      Ok(res) =>
        if res.returncode == 0 {
          parse_nvidia_smi_gpu_query(res.stdout)
        } else {
          let msg = "nvidia-smi gpu query exited \{res.returncode}"
          (Unavailable(msg), Unavailable(msg))
        }
      Err(e) => (Unavailable(e.message()), Unavailable(e.message()))
    }
    { aggregate_memory: agg_mem, processes: procs, temperature_c: temp_c }
  }

  Ok(
    build_host_telemetry(
      sample_boottime_ms,
      sample_realtime_ms,
      max_sample_age_ms,
      mount_path,
      disk_governor_stop_path,
      disk_governor_stop,
      meminfo,
      psi,
      scratch,
      gpu,
    ),
  )
}

// ============================================================================
// Consistent Text and JSON Status Formatters (`SRC-001`)
// ============================================================================

///|
fn tel_bool_str(b : Bool) -> String {
  if b { "true" } else { "false" }
}

///|
/// Render human-readable host telemetry with exact amounts, units, sample times,
/// availability states, and severity identical to `format_telemetry_json`.
pub fn format_telemetry_text(t : HostTelemetry) -> String {
  let sb = StringBuilder()
  sb.write_string("severity: " + t.severity.label() + "\n")
  sb.write_string("sample_boottime_ms: " + t.sample_boottime_ms.to_string() + " ms\n")
  sb.write_string("sample_realtime_ms: " + t.sample_realtime_ms.to_string() + " ms\n")
  sb.write_string("max_sample_age_ms: " + t.max_sample_age_ms.to_string() + " ms\n")
  sb.write_string(
    "disk_governor_stop: " +
    tel_bool_str(t.disk_governor_stop) +
    " (path=" +
    t.disk_governor_stop_path +
    ")\n",
  )
  sb.write_string(
    "memory.mem_total_bytes: " + t.meminfo.mem_total_bytes.to_string() + " B\n",
  )
  sb.write_string(
    "memory.mem_available_bytes: " + t.meminfo.mem_available_bytes.to_string() + " B\n",
  )
  sb.write_string(
    "memory.swap_total_bytes: " + t.meminfo.swap_total_bytes.to_string() + " B\n",
  )
  sb.write_string(
    "memory.swap_free_bytes: " + t.meminfo.swap_free_bytes.to_string() + " B\n",
  )

  match t.psi {
    Unavailable(reason) => {
      sb.write_string("psi.status: unavailable\n")
      sb.write_string("psi.reason: " + reason + "\n")
    }
    Available(p) => {
      sb.write_string("psi.status: available\n")
      sb.write_string(
        "psi.some_avg10_pct: " + format_hundredths_pct(p.some.avg10_hundredths) + " %\n",
      )
      sb.write_string(
        "psi.some_avg60_pct: " + format_hundredths_pct(p.some.avg60_hundredths) + " %\n",
      )
      sb.write_string(
        "psi.some_avg300_pct: " + format_hundredths_pct(p.some.avg300_hundredths) + " %\n",
      )
      sb.write_string("psi.some_total_us: " + p.some.total_us.to_string() + " us\n")
      sb.write_string(
        "psi.full_avg10_pct: " + format_hundredths_pct(p.full.avg10_hundredths) + " %\n",
      )
      sb.write_string(
        "psi.full_avg60_pct: " + format_hundredths_pct(p.full.avg60_hundredths) + " %\n",
      )
      sb.write_string(
        "psi.full_avg300_pct: " + format_hundredths_pct(p.full.avg300_hundredths) + " %\n",
      )
      sb.write_string("psi.full_total_us: " + p.full.total_us.to_string() + " us\n")
    }
  }

  sb.write_string("scratch.mount_path: " + t.mount_path + "\n")
  match t.scratch {
    Unavailable(reason) => {
      sb.write_string("scratch.status: unavailable\n")
      sb.write_string("scratch.reason: " + reason + "\n")
    }
    Available(ms) => {
      let bytes_pct = format_hundredths_pct(tel_pct_hundredths(ms.used_bytes, ms.total_bytes))
      let inodes_pct = format_hundredths_pct(
        tel_pct_hundredths(ms.used_inodes, ms.total_inodes),
      )
      sb.write_string("scratch.status: available\n")
      sb.write_string("scratch.is_tmpfs: " + tel_bool_str(ms.is_tmpfs) + "\n")
      sb.write_string("scratch.total_bytes: " + ms.total_bytes.to_string() + " B\n")
      sb.write_string("scratch.used_bytes: " + ms.used_bytes.to_string() + " B\n")
      sb.write_string("scratch.free_bytes: " + ms.free_bytes.to_string() + " B\n")
      sb.write_string("scratch.used_bytes_pct: " + bytes_pct + " %\n")
      sb.write_string("scratch.total_inodes: " + ms.total_inodes.to_string() + " inodes\n")
      sb.write_string("scratch.used_inodes: " + ms.used_inodes.to_string() + " inodes\n")
      sb.write_string("scratch.free_inodes: " + ms.free_inodes.to_string() + " inodes\n")
      sb.write_string("scratch.used_inodes_pct: " + inodes_pct + " %\n")
      sb.write_string("scratch.dev_id: " + ms.dev_id.to_string() + "\n")
      sb.write_string("scratch.fs_magic: " + ms.fs_magic.to_string() + "\n")
    }
  }

  match t.gpu.aggregate_memory {
    Unavailable(reason) => {
      sb.write_string("gpu.aggregate_memory.status: unavailable\n")
      sb.write_string("gpu.aggregate_memory.reason: " + reason + "\n")
    }
    Available(am) => {
      sb.write_string("gpu.aggregate_memory.status: available\n")
      sb.write_string(
        "gpu.aggregate_memory.total_bytes: " + am.total_bytes.to_string() + " B\n",
      )
      sb.write_string(
        "gpu.aggregate_memory.used_bytes: " + am.used_bytes.to_string() + " B\n",
      )
    }
  }

  match t.gpu.processes {
    Unavailable(reason) => {
      sb.write_string("gpu.processes.status: unavailable\n")
      sb.write_string("gpu.processes.reason: " + reason + "\n")
    }
    Available(entries) => {
      sb.write_string("gpu.processes.status: available\n")
      sb.write_string("gpu.processes.count: " + entries.length().to_string() + "\n")
      match observed_gpu_process_bytes(t.gpu.processes) {
        Some(total_obs) =>
          sb.write_string(
            "gpu.processes.observed_used_bytes: " + total_obs.to_string() + " B\n",
          )
        None => sb.write_string("gpu.processes.observed_used_bytes: overflow\n")
      }
      for i = 0; i < entries.length(); i = i + 1 {
        let e = entries[i]
        sb.write_string(
          "gpu.process[" +
          i.to_string() +
          "]: pid=" +
          e.pid.to_string() +
          " used_memory_bytes=" +
          e.used_memory_bytes.to_string() +
          " B name=" +
          e.process_name +
          "\n",
        )
      }
    }
  }

  match t.gpu.temperature_c {
    Unavailable(reason) => {
      sb.write_string("gpu.temperature.status: unavailable\n")
      sb.write_string("gpu.temperature.reason: " + reason + "\n")
    }
    Available(tc) => {
      sb.write_string("gpu.temperature.status: available\n")
      sb.write_string("gpu.temperature_c: " + tc.to_string() + " C\n")
    }
  }

  if t.findings.length() == 0 {
    sb.write_string("findings: none\n")
  } else {
    for i = 0; i < t.findings.length(); i = i + 1 {
      sb.write_string("finding[" + i.to_string() + "]: " + t.findings[i] + "\n")
    }
  }
  sb.to_string()
}

///|
/// Render machine-readable JSON host telemetry with exact amounts, units, sample times,
/// availability states, and severity identical to `format_telemetry_text`.
pub fn format_telemetry_json(t : HostTelemetry) -> String {
  let units_json = json_kv_obj([
    ("memory", json_quote("B")),
    ("time", json_quote("ms")),
    ("psi_pct", json_quote("%")),
    ("psi_total", json_quote("us")),
    ("scratch_bytes", json_quote("B")),
    ("scratch_inodes", json_quote("inodes")),
    ("gpu_memory", json_quote("B")),
    ("gpu_temperature", json_quote("C")),
  ])

  let mem_json = json_kv_obj([
    ("mem_total_bytes", t.meminfo.mem_total_bytes.to_string()),
    ("mem_available_bytes", t.meminfo.mem_available_bytes.to_string()),
    ("swap_total_bytes", t.meminfo.swap_total_bytes.to_string()),
    ("swap_free_bytes", t.meminfo.swap_free_bytes.to_string()),
  ])

  let psi_json = match t.psi {
    Unavailable(reason) =>
      json_kv_obj([
        ("status", json_quote("unavailable")),
        ("reason", json_quote(reason)),
      ])
    Available(p) =>
      json_kv_obj([
        ("status", json_quote("available")),
        ("some_avg10_pct", format_hundredths_pct(p.some.avg10_hundredths)),
        ("some_avg60_pct", format_hundredths_pct(p.some.avg60_hundredths)),
        ("some_avg300_pct", format_hundredths_pct(p.some.avg300_hundredths)),
        ("some_total_us", p.some.total_us.to_string()),
        ("full_avg10_pct", format_hundredths_pct(p.full.avg10_hundredths)),
        ("full_avg60_pct", format_hundredths_pct(p.full.avg60_hundredths)),
        ("full_avg300_pct", format_hundredths_pct(p.full.avg300_hundredths)),
        ("full_total_us", p.full.total_us.to_string()),
      ])
  }

  let scratch_json = match t.scratch {
    Unavailable(reason) =>
      json_kv_obj([
        ("mount_path", json_quote(t.mount_path)),
        ("status", json_quote("unavailable")),
        ("reason", json_quote(reason)),
      ])
    Available(ms) =>
      json_kv_obj([
        ("mount_path", json_quote(t.mount_path)),
        ("status", json_quote("available")),
        ("is_tmpfs", tel_bool_str(ms.is_tmpfs)),
        ("total_bytes", ms.total_bytes.to_string()),
        ("used_bytes", ms.used_bytes.to_string()),
        ("free_bytes", ms.free_bytes.to_string()),
        (
          "used_bytes_pct",
          format_hundredths_pct(tel_pct_hundredths(ms.used_bytes, ms.total_bytes)),
        ),
        ("total_inodes", ms.total_inodes.to_string()),
        ("used_inodes", ms.used_inodes.to_string()),
        ("free_inodes", ms.free_inodes.to_string()),
        (
          "used_inodes_pct",
          format_hundredths_pct(tel_pct_hundredths(ms.used_inodes, ms.total_inodes)),
        ),
        ("dev_id", ms.dev_id.to_string()),
        ("fs_magic", ms.fs_magic.to_string()),
      ])
  }

  let gpu_agg_json = match t.gpu.aggregate_memory {
    Unavailable(reason) =>
      json_kv_obj([
        ("status", json_quote("unavailable")),
        ("reason", json_quote(reason)),
      ])
    Available(am) =>
      json_kv_obj([
        ("status", json_quote("available")),
        ("total_bytes", am.total_bytes.to_string()),
        ("used_bytes", am.used_bytes.to_string()),
      ])
  }

  let gpu_procs_json = match t.gpu.processes {
    Unavailable(reason) =>
      json_kv_obj([
        ("status", json_quote("unavailable")),
        ("reason", json_quote(reason)),
      ])
    Available(entries) => {
      let total_obs_json = match observed_gpu_process_bytes(t.gpu.processes) {
        Some(v) => v.to_string()
        None => "null"
      }
      let arr_sb = StringBuilder()
      arr_sb.write_char('[')
      for i = 0; i < entries.length(); i = i + 1 {
        if i > 0 {
          arr_sb.write_char(',')
        }
        let e = entries[i]
        arr_sb.write_string(
          json_kv_obj([
            ("pid", e.pid.to_string()),
            ("process_name", json_quote(e.process_name)),
            ("used_memory_bytes", e.used_memory_bytes.to_string()),
          ]),
        )
      }
      arr_sb.write_char(']')
      json_kv_obj([
        ("status", json_quote("available")),
        ("count", entries.length().to_string()),
        ("observed_used_bytes", total_obs_json),
        ("entries", arr_sb.to_string()),
      ])
    }
  }

  let gpu_temp_json = match t.gpu.temperature_c {
    Unavailable(reason) =>
      json_kv_obj([
        ("status", json_quote("unavailable")),
        ("reason", json_quote(reason)),
      ])
    Available(tc) =>
      json_kv_obj([
        ("status", json_quote("available")),
        ("temperature_c", tc.to_string()),
      ])
  }

  let gpu_json = json_kv_obj([
    ("aggregate_memory", gpu_agg_json),
    ("processes", gpu_procs_json),
    ("temperature", gpu_temp_json),
  ])

  json_kv_obj([
    ("severity", json_quote(t.severity.label())),
    ("sample_boottime_ms", t.sample_boottime_ms.to_string()),
    ("sample_realtime_ms", t.sample_realtime_ms.to_string()),
    ("max_sample_age_ms", t.max_sample_age_ms.to_string()),
    ("disk_governor_stop", tel_bool_str(t.disk_governor_stop)),
    ("disk_governor_stop_path", json_quote(t.disk_governor_stop_path)),
    ("units", units_json),
    ("memory", mem_json),
    ("psi", psi_json),
    ("scratch", scratch_json),
    ("gpu", gpu_json),
    ("findings", json_str_array(t.findings)),
  ])
}
