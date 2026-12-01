///|
/// Core string, path, JSON, and civil datetime helpers (pure MoonBit, multi-target).

///|
pub fn slice(s : String, start : Int, end : Int) -> String {
  let n = s.length()
  let lo = if start < 0 { 0 } else if start > n { n } else { start }
  let hi = if end < lo { lo } else if end > n { n } else { end }
  if lo >= hi {
    return ""
  }
  s.clamped_view(start=lo, end=hi).to_owned()
}

///|
pub fn is_ws_code(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13 || c == 11 || c == 12
}

///|
pub fn trim(s : String) -> String {
  let n = s.length()
  let mut lo = 0
  while lo < n && is_ws_code(s.code_unit_at(lo).to_int()) {
    lo = lo + 1
  }
  let mut hi = n
  while hi > lo && is_ws_code(s.code_unit_at(hi - 1).to_int()) {
    hi = hi - 1
  }
  slice(s, lo, hi)
}

///|
pub fn trim_start(s : String) -> String {
  let n = s.length()
  let mut lo = 0
  while lo < n && is_ws_code(s.code_unit_at(lo).to_int()) {
    lo = lo + 1
  }
  slice(s, lo, n)
}

///|
pub fn trim_end(s : String) -> String {
  let mut hi = s.length()
  while hi > 0 && is_ws_code(s.code_unit_at(hi - 1).to_int()) {
    hi = hi - 1
  }
  slice(s, 0, hi)
}

///|
pub fn trim_end_newlines(s : String) -> String {
  let mut hi = s.length()
  while hi > 0 {
    let c = s.code_unit_at(hi - 1).to_int()
    if c == 10 || c == 13 {
      hi = hi - 1
    } else {
      break
    }
  }
  slice(s, 0, hi)
}

///|
pub fn strip_quotes(s : String) -> String {
  let n = s.length()
  let mut lo = 0
  while lo < n && s.code_unit_at(lo).to_int() == 34 {
    lo = lo + 1
  }
  let mut hi = n
  while hi > lo && s.code_unit_at(hi - 1).to_int() == 34 {
    hi = hi - 1
  }
  slice(s, lo, hi)
}

///|
pub fn strip_trailing_char(s : String, target : Int) -> String {
  let mut hi = s.length()
  while hi > 0 && s.code_unit_at(hi - 1).to_int() == target {
    hi = hi - 1
  }
  slice(s, 0, hi)
}

///|
pub fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let n = s.length()
  if n == 0 {
    return out
  }
  let mut start = 0
  let mut i = 0
  while i < n {
    let c = s.code_unit_at(i).to_int()
    if c == 10 {
      let line_end = if i > start && s.code_unit_at(i - 1).to_int() == 13 {
        i - 1
      } else {
        i
      }
      out.push(slice(s, start, line_end))
      start = i + 1
    }
    i = i + 1
  }
  if start < n {
    let line_end = if n > start && s.code_unit_at(n - 1).to_int() == 13 {
      n - 1
    } else {
      n
    }
    out.push(slice(s, start, line_end))
  }
  out
}

///|
pub fn split_by_code(s : String, sep : Int) -> Array[String] {
  let out : Array[String] = []
  let n = s.length()
  let mut start = 0
  for i = 0; i < n; i = i + 1 {
    if s.code_unit_at(i).to_int() == sep {
      out.push(slice(s, start, i))
      start = i + 1
    }
  }
  out.push(slice(s, start, n))
  out
}

///|
pub fn split_by_str(s : String, sep : String) -> Array[String] {
  let out : Array[String] = []
  let sep_len = sep.length()
  if sep_len == 0 {
    out.push(s)
    return out
  }
  let mut start = 0
  while true {
    let pos = index_of(s, sep, start)
    if pos < 0 {
      out.push(slice(s, start, s.length()))
      break
    }
    out.push(slice(s, start, pos))
    start = pos + sep_len
  }
  out
}

///|
pub fn partition(s : String, sep : String) -> (String, Bool, String) {
  let pos = index_of(s, sep, 0)
  if pos < 0 {
    (s, false, "")
  } else {
    (slice(s, 0, pos), true, slice(s, pos + sep.length(), s.length()))
  }
}

///|
pub fn index_of(haystack : String, needle : String, from : Int) -> Int {
  let hlen = haystack.length()
  let nlen = needle.length()
  let start = if from < 0 { 0 } else { from }
  if nlen == 0 {
    return if start <= hlen { start } else { -1 }
  }
  if start + nlen > hlen {
    return -1
  }
  let first = needle.code_unit_at(0)
  let limit = hlen - nlen
  for i = start; i <= limit; i = i + 1 {
    if haystack.code_unit_at(i) == first {
      let mut ok = true
      for j = 1; j < nlen; j = j + 1 {
        if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
          ok = false
          break
        }
      }
      if ok {
        return i
      }
    }
  }
  -1
}

///|
pub fn last_index_of_code(s : String, code : Int) -> Int {
  let mut i = s.length() - 1
  while i >= 0 {
    if s.code_unit_at(i).to_int() == code {
      return i
    }
    i = i - 1
  }
  -1
}

///|
pub fn replace_all(s : String, old : String, repl : String) -> String {
  if old.length() == 0 {
    return s
  }
  let buf = StringBuilder()
  let mut pos = 0
  while true {
    let idx = index_of(s, old, pos)
    if idx < 0 {
      buf.write_string(slice(s, pos, s.length()))
      break
    }
    buf.write_string(slice(s, pos, idx))
    buf.write_string(repl)
    pos = idx + old.length()
  }
  buf.to_string()
}

///|
pub fn count_non_overlapping(haystack : String, needle : String) -> Int {
  let nlen = needle.length()
  if nlen == 0 {
    return 0
  }
  let mut count = 0
  let mut pos = 0
  while true {
    let idx = index_of(haystack, needle, pos)
    if idx < 0 {
      break
    }
    count = count + 1
    pos = idx + nlen
  }
  count
}

///|
pub fn to_lower_ascii(s : String) -> String {
  let buf = StringBuilder()
  let n = s.length()
  let mut seg_start = 0
  for i = 0; i < n; i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    if c >= 65 && c <= 90 {
      if i > seg_start {
        buf.write_string(slice(s, seg_start, i))
      }
      buf.write_char((c + 32).unsafe_to_char())
      seg_start = i + 1
    }
  }
  if seg_start == 0 {
    s
  } else {
    if seg_start < n {
      buf.write_string(slice(s, seg_start, n))
    }
    buf.to_string()
  }
}

///|
pub fn split_whitespace(s : String) -> Array[String] {
  let out : Array[String] = []
  let n = s.length()
  let mut i = 0
  while i < n {
    while i < n && is_ws_code(s.code_unit_at(i).to_int()) {
      i = i + 1
    }
    let start = i
    while i < n && !is_ws_code(s.code_unit_at(i).to_int()) {
      i = i + 1
    }
    if i > start {
      out.push(slice(s, start, i))
    }
  }
  out
}

///|
pub fn one_line(s : String) -> String {
  join_strings(split_whitespace(s), " ")
}

///|
pub fn join_strings(items : Array[String], sep : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_string(sep)
    }
    buf.write_string(items[i])
  }
  buf.to_string()
}

///|
pub fn is_ascii_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
pub fn is_ascii_upper(c : Int) -> Bool {
  c >= 65 && c <= 90
}

///|
pub fn is_ascii_lower(c : Int) -> Bool {
  c >= 97 && c <= 122
}

///|
pub fn is_ascii_alpha(c : Int) -> Bool {
  is_ascii_upper(c) || is_ascii_lower(c)
}

///|
pub fn is_ascii_alnum(c : Int) -> Bool {
  is_ascii_alpha(c) || is_ascii_digit(c)
}

///|
pub fn is_hex_code(c : Int) -> Bool {
  is_ascii_digit(c) || (c >= 65 && c <= 70) || (c >= 97 && c <= 102)
}

///|
pub fn hex_val(c : Int) -> Int {
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 65 && c <= 70 {
    c - 55
  } else if c >= 97 && c <= 102 {
    c - 87
  } else {
    -1
  }
}

///|
pub fn parse_int_opt(s : String) -> Int? {
  let t = trim(s)
  if t.length() == 0 {
    return None
  }
  let mut neg = false
  let mut i = 0
  let first = t.code_unit_at(0).to_int()
  if first == 45 {
    neg = true
    i = 1
  } else if first == 43 {
    i = 1
  }
  if i >= t.length() {
    return None
  }
  let mut acc : Int64 = 0L
  while i < t.length() {
    let c = t.code_unit_at(i).to_int()
    if !is_ascii_digit(c) {
      return None
    }
    acc = acc * 10L + (c - 48).to_int64()
    if acc > 2147483648L {
      return None
    }
    i = i + 1
  }
  let val = if neg { -acc } else { acc }
  if val < -2147483648L || val > 2147483647L {
    None
  } else {
    Some(val.to_int())
  }
}

///|
pub fn parse_double_opt(s : String) -> Double? {
  let t = trim(s)
  if t.length() == 0 {
    return None
  }
  let res : Result[Double, Error] = try Ok(@string.parse_double(t)) catch {
    e => Err(e)
  }
  match res {
    Ok(v) => if v.is_nan() { None } else { Some(v) }
    Err(_) => None
  }
}

///|
pub fn is_yyyy_mm_dd(s : String) -> Bool {
  if s.length() != 10 {
    return false
  }
  for i in [0, 1, 2, 3, 5, 6, 8, 9] {
    if !is_ascii_digit(s.code_unit_at(i).to_int()) {
      return false
    }
  }
  s.code_unit_at(4).to_int() == 45 && s.code_unit_at(7).to_int() == 45
}

///|
pub fn is_yyyy_mm_dd_hh_mm(s : String) -> Bool {
  if s.length() != 16 {
    return false
  }
  if !is_yyyy_mm_dd(slice(s, 0, 10)) {
    return false
  }
  let sep = s.code_unit_at(10).to_int()
  if sep != 32 && sep != 84 {
    return false
  }
  is_ascii_digit(s.code_unit_at(11).to_int()) &&
  is_ascii_digit(s.code_unit_at(12).to_int()) &&
  s.code_unit_at(13).to_int() == 58 &&
  is_ascii_digit(s.code_unit_at(14).to_int()) &&
  is_ascii_digit(s.code_unit_at(15).to_int())
}

///|
pub fn pad2(n : Int) -> String {
  if n < 10 && n >= 0 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
pub fn pad4(n : Int) -> String {
  let s = n.to_string()
  if s.length() >= 4 {
    s
  } else {
    let buf = StringBuilder()
    for _i = s.length(); _i < 4; _i = _i + 1 {
      buf.write_char('0')
    }
    buf.write_string(s)
    buf.to_string()
  }
}

///|
pub fn pad_left(s : String, width : Int) -> String {
  if s.length() >= width {
    return s
  }
  let buf = StringBuilder()
  for _i = s.length(); _i < width; _i = _i + 1 {
    buf.write_char(' ')
  }
  buf.write_string(s)
  buf.to_string()
}

///|
/// Civil datetime in minute resolution (matching SIM naive local timestamps).
#derive(Eq, Debug)
pub(all) struct SimDateTime {
  year : Int
  month : Int
  day : Int
  hour : Int
  minute : Int
}

///|
fn is_leap_year(y : Int) -> Bool {
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

///|
fn days_in_month(y : Int, m : Int) -> Int {
  match m {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(y) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Howard Hinnant civil-to-days algorithm (days since 1970-01-01).
fn days_from_civil(year : Int, month : Int, day : Int) -> Int64 {
  let y = (if month <= 2 { year - 1 } else { year }).to_int64()
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let m = month.to_int64()
  let d = day.to_int64()
  let doy = (153L * (if m > 2L { m - 3L } else { m + 9L }) + 2L) / 5L + d - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
/// Exact inverse of `days_from_civil`.
fn civil_from_days(z_in : Int64) -> (Int, Int, Int) {
  let z = z_in + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if m <= 2L { y + 1L } else { y }
  (year.to_int(), m.to_int(), d.to_int())
}

///|
pub fn SimDateTime::to_epoch_minutes(self : SimDateTime) -> Int64 {
  let days = days_from_civil(self.year, self.month, self.day)
  days * 1440L + self.hour.to_int64() * 60L + self.minute.to_int64()
}

///|
pub fn SimDateTime::to_epoch_seconds(self : SimDateTime) -> Int64 {
  self.to_epoch_minutes() * 60L
}

///|
pub fn SimDateTime::from_epoch_minutes(mins : Int64) -> SimDateTime {
  let mut days = mins / 1440L
  let mut rem = mins % 1440L
  if rem < 0L {
    rem = rem + 1440L
    days = days - 1L
  }
  let (year, month, day) = civil_from_days(days)
  let hour = (rem / 60L).to_int()
  let minute = (rem % 60L).to_int()
  { year, month, day, hour, minute }
}

///|
pub fn SimDateTime::from_epoch_seconds(secs : Int64) -> SimDateTime {
  let mins = if secs >= 0L { secs / 60L } else { (secs - 59L) / 60L }
  SimDateTime::from_epoch_minutes(mins)
}

///|
pub fn SimDateTime::add_minutes(self : SimDateTime, delta : Int64) -> SimDateTime {
  SimDateTime::from_epoch_minutes(self.to_epoch_minutes() + delta)
}

///|
pub fn SimDateTime::diff_days(self : SimDateTime, earlier : SimDateTime) -> Int {
  let diff_min = self.to_epoch_minutes() - earlier.to_epoch_minutes()
  if diff_min >= 0L {
    (diff_min / 1440L).to_int()
  } else {
    ((diff_min - 1439L) / 1440L).to_int()
  }
}

///|
pub fn SimDateTime::format(self : SimDateTime) -> String {
  pad4(self.year) +
  "-" +
  pad2(self.month) +
  "-" +
  pad2(self.day) +
  "T" +
  pad2(self.hour) +
  ":" +
  pad2(self.minute)
}

///|
pub fn SimDateTime::format_date(self : SimDateTime) -> String {
  pad4(self.year) + "-" + pad2(self.month) + "-" + pad2(self.day)
}

///|
pub fn parse_iso_dt(raw : String) -> SimDateTime? {
  let mut s = replace_all(trim(raw), " ", "T")
  if s.length() < 10 {
    return None
  }
  if !is_yyyy_mm_dd(slice(s, 0, 10)) {
    return None
  }
  let year = match parse_int_opt(slice(s, 0, 4)) {
    Some(v) => v
    None => return None
  }
  let month = match parse_int_opt(slice(s, 5, 7)) {
    Some(v) => v
    None => return None
  }
  let day = match parse_int_opt(slice(s, 8, 10)) {
    Some(v) => v
    None => return None
  }
  if month < 1 || month > 12 || day < 1 || day > days_in_month(year, month) {
    return None
  }
  if s.length() == 10 {
    return Some({ year, month, day, hour: 0, minute: 0 })
  }
  if s.code_unit_at(10).to_int() != 84 {
    return None
  }
  // Strip optional Z or +HH:MM / -HH:MM timezone suffix
  if s.has_suffix("Z") {
    s = slice(s, 0, s.length() - 1)
  } else {
    let time_part = slice(s, 11, s.length())
    let plus_idx = index_of(time_part, "+", 0)
    let minus_idx = index_of(time_part, "-", 0)
    if plus_idx >= 0 {
      s = slice(s, 0, 11 + plus_idx)
    } else if minus_idx >= 0 {
      s = slice(s, 0, 11 + minus_idx)
    }
  }
  if s.length() < 16 {
    return None
  }
  if s.code_unit_at(13).to_int() != 58 {
    return None
  }
  let hour = match parse_int_opt(slice(s, 11, 13)) {
    Some(v) => v
    None => return None
  }
  let minute = match parse_int_opt(slice(s, 14, 16)) {
    Some(v) => v
    None => return None
  }
  if hour < 0 || hour > 23 || minute < 0 || minute > 59 {
    return None
  }
  if s.length() > 16 {
    // Allow :SS or :SS.ffffff
    if s.code_unit_at(16).to_int() != 58 || s.length() < 19 {
      return None
    }
    match parse_int_opt(slice(s, 17, 19)) {
      Some(sec) => if sec < 0 || sec > 59 { return None }
      None => return None
    }
  }
  Some({ year, month, day, hour, minute })
}

///|
/// Parse an ISO-8601 timestamp (`YYYY-MM-DD`, `YYYY-MM-DDTHH:MM`, `YYYY-MM-DDTHH:MM:SSZ`,
/// optional fractional seconds, and optional `Z` or `±HH:MM` timezone offset).
/// Naive timestamps are treated as UTC. Trailing zeros are removed so fractions sort as strings.
fn parse_iso_epoch_parts(raw : String) -> (Int64, String)? {
  let mut s = replace_all(trim(raw), " ", "T")
  if s.length() < 10 {
    return None
  }
  if !is_yyyy_mm_dd(slice(s, 0, 10)) {
    return None
  }
  let year = match parse_int_opt(slice(s, 0, 4)) {
    Some(v) => v
    None => return None
  }
  let month = match parse_int_opt(slice(s, 5, 7)) {
    Some(v) => v
    None => return None
  }
  let day = match parse_int_opt(slice(s, 8, 10)) {
    Some(v) => v
    None => return None
  }
  if month < 1 || month > 12 || day < 1 || day > days_in_month(year, month) {
    return None
  }
  let base_days = days_from_civil(year, month, day)
  if s.length() == 10 {
    return Some((base_days * 86400L, ""))
  }
  if s.code_unit_at(10).to_int() != 84 {
    return None
  }
  let mut tz_offset_sec : Int64 = 0L
  if s.has_suffix("Z") || s.has_suffix("z") {
    s = slice(s, 0, s.length() - 1)
  } else {
    let time_part = slice(s, 11, s.length())
    let plus_idx = index_of(time_part, "+", 0)
    let minus_idx = index_of(time_part, "-", 0)
    let tz_rel = if plus_idx >= 0 {
      plus_idx
    } else if minus_idx >= 0 {
      minus_idx
    } else {
      -1
    }
    if tz_rel >= 0 {
      let sign : Int64 = if plus_idx >= 0 { 1L } else { -1L }
      let tz_str = slice(time_part, tz_rel + 1, time_part.length())
      let (tz_h, tz_m) = if tz_str.length() == 5 &&
        tz_str.code_unit_at(2).to_int() == 58 {
        match
          (
            parse_int_opt(slice(tz_str, 0, 2)),
            parse_int_opt(slice(tz_str, 3, 5)),
          ) {
          (Some(h), Some(m)) => (h, m)
          _ => return None
        }
      } else if tz_str.length() == 4 {
        match
          (
            parse_int_opt(slice(tz_str, 0, 2)),
            parse_int_opt(slice(tz_str, 2, 4)),
          ) {
          (Some(h), Some(m)) => (h, m)
          _ => return None
        }
      } else {
        return None
      }
      if tz_h < 0 || tz_h > 23 || tz_m < 0 || tz_m > 59 {
        return None
      }
      tz_offset_sec = sign * (tz_h.to_int64() * 3600L + tz_m.to_int64() * 60L)
      s = slice(s, 0, 11 + tz_rel)
    }
  }
  if s.length() < 16 {
    return None
  }
  if s.code_unit_at(13).to_int() != 58 {
    return None
  }
  let hour = match parse_int_opt(slice(s, 11, 13)) {
    Some(v) => v
    None => return None
  }
  let minute = match parse_int_opt(slice(s, 14, 16)) {
    Some(v) => v
    None => return None
  }
  if hour < 0 || hour > 23 || minute < 0 || minute > 59 {
    return None
  }
  let mut second = 0
  let mut fraction = ""
  if s.length() > 16 {
    if s.code_unit_at(16).to_int() != 58 || s.length() < 19 {
      return None
    }
    match parse_int_opt(slice(s, 17, 19)) {
      Some(sec) => {
        if sec < 0 || sec > 59 {
          return None
        }
        second = sec
      }
      None => return None
    }
    if s.length() > 19 {
      if s.code_unit_at(19).to_int() != 46 || s.length() == 20 {
        return None
      }
      for i = 20; i < s.length(); i = i + 1 {
        if !is_ascii_digit(s.code_unit_at(i).to_int()) {
          return None
        }
      }
      let mut end = s.length()
      while end > 20 && s.code_unit_at(end - 1).to_int() == 48 {
        end = end - 1
      }
      fraction = slice(s, 20, end)
    }
  }
  Some((
    base_days * 86400L +
    hour.to_int64() * 3600L +
    minute.to_int64() * 60L +
    second.to_int64() -
    tz_offset_sec,
    fraction,
  ))
}

///|
/// Parse ISO-8601 into whole UTC epoch seconds.
pub fn parse_iso_epoch_sec(raw : String) -> Int64? {
  parse_iso_epoch_parts(raw).map(fn(parts) { parts.0 })
}

///|
/// Whole elapsed seconds, rounded down so a partially elapsed second cannot close a window.
pub fn elapsed_iso_seconds(end : String, start : String) -> Int64? {
  match (parse_iso_epoch_parts(end), parse_iso_epoch_parts(start)) {
    (Some((end_sec, end_frac)), Some((start_sec, start_frac))) =>
      Some(end_sec - start_sec - (if end_frac < start_frac { 1L } else { 0L }))
    _ => None
  }
}

///|
pub fn norm_ts(raw : String) -> Result[String, String] {
  match parse_iso_dt(raw) {
    Some(dt) => Ok(dt.format())
    None => Err("bad time '" + trim(raw) + "': use YYYY-MM-DDTHH:MM")
  }
}

///|
/// Parse a SIM window like `6h`, `24h`, `30m`, `2d`, `1.5h` into positive whole seconds.
pub fn parse_window_seconds(raw : String) -> Result[Int64, String] {
  let s = trim(raw)
  let n = s.length()
  if n < 2 {
    return Err(
      "window '" + s + "' is not N followed by m, h or d (for example 6h)",
    )
  }
  let unit = s.code_unit_at(n - 1).to_int()
  let mult : Double = match unit {
    109 => 60.0 // 'm'
    104 => 3600.0 // 'h'
    100 => 86400.0 // 'd'
    _ =>
      return Err(
        "window '" + s + "' is not N followed by m, h or d (for example 6h)",
      )
  }
  let num_s = slice(s, 0, n - 1)
  let mut dot_count = 0
  let mut digits = 0
  for i = 0; i < num_s.length(); i = i + 1 {
    let c = num_s.code_unit_at(i).to_int()
    if c == 46 {
      dot_count = dot_count + 1
      if dot_count > 1 || i == 0 || i == num_s.length() - 1 {
        return Err(
          "window '" + s + "' is not N followed by m, h or d (for example 6h)",
        )
      }
    } else if is_ascii_digit(c) {
      digits = digits + 1
    } else {
      return Err(
        "window '" + s + "' is not N followed by m, h or d (for example 6h)",
      )
    }
  }
  if digits == 0 {
    return Err(
      "window '" + s + "' is not N followed by m, h or d (for example 6h)",
    )
  }
  match parse_double_opt(num_s) {
    Some(v) => {
      let secs = (v * mult).to_int64()
      if secs <= 0L {
        Err("window '" + s + "' must be positive (for example 24h)")
      } else {
        Ok(secs)
      }
    }
    None =>
      Err("window '" + s + "' is not N followed by m, h or d (for example 6h)")
  }
}

///|
/// Parse a SIM window like `6h`, `24h`, `30m`, `2d`, `1.5h` into whole minutes.
pub fn parse_window_minutes(raw : String) -> Result[Int64, String] {
  match parse_window_seconds(raw) {
    Ok(secs) => Ok(secs / 60L)
    Err(msg) => Err(msg)
  }
}

///|
/// POSIX path helpers (`normpath`, `dirname`, `basename`, `join`).
pub fn path_join(a : String, b : String) -> String {
  if b.has_prefix("/") {
    return b
  }
  if a.length() == 0 || a == "." {
    return b
  }
  if b.length() == 0 {
    return a
  }
  if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
pub fn path_normalize(path : String) -> String {
  if path.length() == 0 {
    return "."
  }
  let is_abs = path.has_prefix("/")
  let parts = split_by_code(path, 47) // '/'
  let stack : Array[String] = []
  for part in parts {
    if part == "" || part == "." {
      continue
    }
    if part == ".." {
      if stack.length() > 0 && stack[stack.length() - 1] != ".." {
        ignore(stack.pop())
      } else if !is_abs {
        stack.push("..")
      }
    } else {
      stack.push(part)
    }
  }
  if is_abs {
    "/" + join_strings(stack, "/")
  } else if stack.length() == 0 {
    "."
  } else {
    join_strings(stack, "/")
  }
}

///|
pub fn path_dirname(path : String) -> String {
  let clean = strip_trailing_char(path, 47)
  if clean.length() == 0 {
    return if path.has_prefix("/") { "/" } else { "." }
  }
  let idx = last_index_of_code(clean, 47)
  if idx < 0 {
    "."
  } else if idx == 0 {
    "/"
  } else {
    slice(clean, 0, idx)
  }
}

///|
pub fn path_basename(path : String) -> String {
  let clean = strip_trailing_char(path, 47)
  if clean.length() == 0 {
    return if path.has_prefix("/") { "/" } else { "" }
  }
  let idx = last_index_of_code(clean, 47)
  if idx < 0 {
    clean
  } else {
    slice(clean, idx + 1, clean.length())
  }
}

///|
pub fn path_stem_md(filename : String) -> String {
  let base = path_basename(filename)
  if base.has_suffix(".md") {
    slice(base, 0, base.length() - 3)
  } else {
    base
  }
}

///|
pub fn path_rel_to(path : String, base : String) -> String? {
  let p = path_normalize(path)
  let b = path_normalize(base)
  if p == b {
    return Some(".")
  }
  let prefix = if b == "/" { "/" } else { b + "/" }
  if p.has_prefix(prefix) {
    Some(slice(p, prefix.length(), p.length()))
  } else {
    None
  }
}

///|
pub fn json_str_array(arr : Array[String]) -> Json {
  let items : Array[Json] = []
  for s in arr {
    items.push(Json::string(s))
  }
  Json::array(items)
}

///|
/// True lexicographical string comparison (unlike MoonBit `String::compare` which is shortlex).
pub fn lex_compare(a : String, b : String) -> Int {
  let na = a.length()
  let nb = b.length()
  let lim = if na < nb { na } else { nb }
  for i = 0; i < lim; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
pub fn sort_strings_lex(arr : Array[String]) -> Unit {
  arr.sort_by(fn(a, b) { lex_compare(a, b) })
}

///|
pub fn sort_strings_ci(arr : Array[String]) -> Unit {
  arr.sort_by(fn(a, b) {
    let cmp = lex_compare(to_lower_ascii(a), to_lower_ascii(b))
    if cmp != 0 {
      cmp
    } else {
      lex_compare(a, b)
    }
  })
}
