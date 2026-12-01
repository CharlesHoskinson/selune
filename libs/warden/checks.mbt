///| Deterministic pure-MoonBit detectors for Selune Warden (4-target portable).

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
  0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
  0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
  0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
  0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
fn hex_nibble(n : UInt) -> Char {
  match n & 0xFU {
    0U => '0'
    1U => '1'
    2U => '2'
    3U => '3'
    4U => '4'
    5U => '5'
    6U => '6'
    7U => '7'
    8U => '8'
    9U => '9'
    10U => 'a'
    11U => 'b'
    12U => 'c'
    13U => 'd'
    14U => 'e'
    _ => 'f'
  }
}

///| Pure-MoonBit FIPS 180-4 SHA-256 returning 64-char lowercase hex.
pub fn sha256_hex(data : Bytes) -> String {
  let len = data.length()
  let bit_len : UInt64 = len.to_uint64() * 8UL
  let rem = (len + 9) % 64
  let pad_zero = if rem == 0 { 0 } else { 64 - rem }
  let total = len + 1 + pad_zero + 8
  let buf = FixedArray::make(total, b'\x00')
  for i = 0; i < len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }
  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U
  let w = FixedArray::make(64, 0U)
  for off = 0; off < total; off = off + 64 {
    for i = 0; i < 16; i = i + 1 {
      let p = off + i * 4
      w[i] = (buf[p].to_uint() << 24) |
        (buf[p + 1].to_uint() << 16) |
        (buf[p + 2].to_uint() << 8) |
        buf[p + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + sha256_k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
  }
  let words : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let sb = StringBuilder()
  for i = 0; i < 8; i = i + 1 {
    let v = words[i]
    for s = 7; s >= 0; s = s - 1 {
      sb.write_char(hex_nibble(v >> (s * 4)))
    }
  }
  sb.to_string()
}

///| SHA-256 of UTF-8 encoded string.
pub fn sha256_utf8_hex(s : String) -> String {
  sha256_hex(@utf8.encode(s))
}

///| Decode an ASCII byte-code array into a String.
pub fn decode_ascii_codes(codes : Array[Int]) -> String {
  let bytes = FixedArray::make(codes.length(), b'\x00')
  for i = 0; i < codes.length(); i = i + 1 {
    bytes[i] = (codes[i] & 0xFF).to_byte()
  }
  @utf8.decode_lossy(Bytes::from_array(bytes[:]))
}

///|
fn is_ascii_alpha(b : Byte) -> Bool {
  (b >= b'a' && b <= b'z') || (b >= b'A' && b <= b'Z')
}

///|
fn is_ascii_digit(b : Byte) -> Bool {
  b >= b'0' && b <= b'9'
}

///|
fn is_word_byte(b : Byte) -> Bool {
  is_ascii_alpha(b) || is_ascii_digit(b) || b == b'_'
}

///|
fn to_lower_byte(b : Byte) -> Byte {
  if b >= b'A' && b <= b'Z' {
    (b.to_int() + 32).to_byte()
  } else {
    b
  }
}

///|
fn ascii_lower_bytes(s : String) -> FixedArray[Byte] {
  let raw = @utf8.encode(s)
  let out = FixedArray::make(raw.length(), b'\x00')
  for i = 0; i < raw.length(); i = i + 1 {
    out[i] = to_lower_byte(raw[i])
  }
  out
}

///|
fn bytes_match_at(
  hay : FixedArray[Byte],
  pos : Int,
  needle : FixedArray[Byte],
) -> Bool {
  let nlen = needle.length()
  if pos < 0 || pos + nlen > hay.length() {
    return false
  }
  for i = 0; i < nlen; i = i + 1 {
    if hay[pos + i] != needle[i] {
      return false
    }
  }
  true
}

///|
fn find_word_boundary(
  hay : FixedArray[Byte],
  needle : FixedArray[Byte],
  start : Int,
) -> Int {
  let hlen = hay.length()
  let nlen = needle.length()
  if nlen == 0 || start + nlen > hlen {
    return -1
  }
  for i = start; i <= hlen - nlen; i = i + 1 {
    if bytes_match_at(hay, i, needle) {
      let left_ok = i == 0 || !is_word_byte(hay[i - 1])
      let right_ok = i + nlen == hlen || !is_word_byte(hay[i + nlen])
      if left_ok && right_ok {
        return i
      }
    }
  }
  -1
}

///|
fn bytes_contains(hay : FixedArray[Byte], needle : FixedArray[Byte]) -> Bool {
  let hlen = hay.length()
  let nlen = needle.length()
  if nlen == 0 || nlen > hlen {
    return false
  }
  for i = 0; i <= hlen - nlen; i = i + 1 {
    if bytes_match_at(hay, i, needle) {
      return true
    }
  }
  false
}

///|
fn next_word_lower(hay : FixedArray[Byte], after_pos : Int) -> String {
  let hlen = hay.length()
  let mut i = after_pos
  while i < hlen &&
        (hay[i] == b' ' || hay[i] == b'\t' || hay[i] == b'-' || hay[i] == b'.') {
    i = i + 1
  }
  let start = i
  while i < hlen && is_word_byte(hay[i]) {
    i = i + 1
  }
  if i <= start {
    return ""
  }
  let out = FixedArray::make(i - start, b'\x00')
  for k = start; k < i; k = k + 1 {
    out[k - start] = hay[k]
  }
  @utf8.decode_lossy(Bytes::from_array(out[:]))
}

///|
fn starts_with_any_prefix(path : String, prefixes : Array[String]) -> Bool {
  let norm = if path.has_prefix("./") {
    slice_bytes_from(path, 2)
  } else {
    path
  }
  for p in prefixes {
    if norm == p || norm.has_prefix(p) {
      return true
    }
  }
  false
}

///|
fn slice_bytes_from(s : String, start : Int) -> String {
  let raw = @utf8.encode(s)
  let s0 = if start < 0 { 0 } else { start }
  if s0 >= raw.length() {
    return ""
  }
  let out = FixedArray::make(raw.length() - s0, b'\x00')
  for i = s0; i < raw.length(); i = i + 1 {
    out[i - s0] = raw[i]
  }
  @utf8.decode_lossy(Bytes::from_array(out[:]))
}

///|
fn slice_ascii(s : String, start : Int, end_excl : Int) -> String {
  let raw = @utf8.encode(s)
  let s0 = if start < 0 { 0 } else { start }
  let e0 = if end_excl > raw.length() { raw.length() } else { end_excl }
  if e0 <= s0 {
    return ""
  }
  let out = FixedArray::make(e0 - s0, b'\x00')
  for i = s0; i < e0; i = i + 1 {
    out[i - s0] = raw[i]
  }
  @utf8.decode_lossy(Bytes::from_array(out[:]))
}

///|
fn split_lines(content : String) -> Array[String] {
  let raw = @utf8.encode(content)
  let lines : Array[String] = []
  let mut start = 0
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'\n' {
      let mut end_i = i
      if end_i > start && raw[end_i - 1] == b'\r' {
        end_i = end_i - 1
      }
      let seg = FixedArray::make(end_i - start, b'\x00')
      for k = start; k < end_i; k = k + 1 {
        seg[k - start] = raw[k]
      }
      lines.push(@utf8.decode_lossy(Bytes::from_array(seg[:])))
      start = i + 1
    }
  }
  if start <= raw.length() {
    let mut end_i = raw.length()
    if end_i > start && raw[end_i - 1] == b'\r' {
      end_i = end_i - 1
    }
    if end_i > start {
      let seg = FixedArray::make(end_i - start, b'\x00')
      for k = start; k < end_i; k = k + 1 {
        seg[k - start] = raw[k]
      }
      lines.push(@utf8.decode_lossy(Bytes::from_array(seg[:])))
    }
  }
  lines
}

///|
fn trim_ascii(s : String) -> String {
  let raw = @utf8.encode(s)
  let mut l = 0
  let mut r = raw.length()
  while l < r &&
        (
          raw[l] == b' ' ||
          raw[l] == b'\t' ||
          raw[l] == b'\r' ||
          raw[l] == b'\n'
        ) {
    l = l + 1
  }
  while r > l &&
        (
          raw[r - 1] == b' ' ||
          raw[r - 1] == b'\t' ||
          raw[r - 1] == b'\r' ||
          raw[r - 1] == b'\n'
        ) {
    r = r - 1
  }
  if r <= l {
    return ""
  }
  let out = FixedArray::make(r - l, b'\x00')
  for i = l; i < r; i = i + 1 {
    out[i - l] = raw[i]
  }
  @utf8.decode_lossy(Bytes::from_array(out[:]))
}

///|
fn path_contains_ignored_segment(path : String) -> Bool {
  let b = ascii_lower_bytes(path)
  let segs : Array[String] = [
    "/.lake/", "/_build/", "/.mooncakes/", "/.git/", "/node_modules/", "/target/",
  ]
  for seg in segs {
    if bytes_contains(b, ascii_lower_bytes(seg)) {
      return true
    }
  }
  false
}

///| 1. Zero-Python repository hygiene detector.
pub fn check_zero_python(
  paths : Array[String],
  cfg : PolicyConfig,
) -> Array[Finding] {
  let violations : Array[String] = []
  for raw_p in paths {
    let p = if raw_p.has_prefix("./") {
      slice_bytes_from(raw_p, 2)
    } else {
      raw_p
    }
    if !p.has_suffix(".py") {
      continue
    }
    if starts_with_any_prefix(p, cfg.ignored_py_prefixes) ||
      path_contains_ignored_segment(p) {
      continue
    }
    violations.push(p)
  }
  if violations.length() == 0 {
    return []
  }
  let sb = StringBuilder()
  sb.write_string(violations.length().to_string())
  sb.write_string(" non-ignored .py file(s): ")
  let limit = if violations.length() > 8 { 8 } else { violations.length() }
  for i = 0; i < limit; i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(violations[i])
  }
  if violations.length() > limit {
    sb.write_string(" (+")
    sb.write_string((violations.length() - limit).to_string())
    sb.write_string(" more)")
  }
  [
    {
      id: "WD-PY-001",
      category: "zero-python",
      severity: Severity::High,
      title: "Zero-Python repository policy violated",
      evidence: sb.to_string(),
      remediation: "Port or remove non-ignored .py files into pure MoonBit or move vendored trees outside tracked repository paths.",
    },
  ]
}

///|
fn is_exempt_personal_surname(word : String) -> Bool {
  word == "chevalley" ||
  word == "shannon" ||
  word == "berge" ||
  word == "elwood" ||
  word == "bernard" ||
  word == "monet" ||
  word == "debussy"
}

///|
fn is_seat_or_model_context(word : String) -> Bool {
  word == "5" ||
  word == "5_1" ||
  word == "5_2" ||
  word == "r1" ||
  word == "r2" ||
  word == "r3" ||
  word == "r4" ||
  word == "seat" ||
  word == "audit" ||
  word == "auditor" ||
  word == "spark" ||
  word == "wonder" ||
  word == "exec" ||
  word == "cli" ||
  word == "lane" ||
  word == "code" ||
  word == "sonnet" ||
  word == "opus" ||
  word == "haiku"
}

///| 2. Word-boundary AI attribution & model-name leak detector.
/// Detector signatures are assembled from ASCII byte codes so this package
/// carries zero literal brand/model strings.
pub fn check_ai_attribution_lines(
  path : String,
  content : String,
  cfg : PolicyConfig,
) -> Array[Finding] {
  let norm = if path.has_prefix("./") {
    slice_bytes_from(path, 2)
  } else {
    path
  }
  if starts_with_any_prefix(norm, cfg.excluded_attr_prefixes) ||
    path_contains_ignored_segment(norm) {
    return []
  }
  // Trailer prefix decoded from ASCII bytes
  let coauth_pat = ascii_lower_bytes(
    decode_ascii_codes([
      99, 111, 45, 97, 117, 116, 104, 111, 114, 101, 100, 45, 98, 121, 58,
    ]),
  )
  let noreply_pat = ascii_lower_bytes(
    decode_ascii_codes([110, 111, 114, 101, 112, 108, 121, 64]),
  )
  let bot_pat = ascii_lower_bytes(decode_ascii_codes([98, 111, 116, 64]))

  // Unconditional word-boundary brand/model tokens
  let direct_tokens : Array[FixedArray[Byte]] = [
    ascii_lower_bytes(decode_ascii_codes([103, 101, 109, 105, 110, 105])),
    ascii_lower_bytes(decode_ascii_codes([111, 112, 101, 110, 97, 105])),
    ascii_lower_bytes(
      decode_ascii_codes([97, 110, 116, 104, 114, 111, 112, 105, 99]),
    ),
    ascii_lower_bytes(decode_ascii_codes([99, 104, 97, 116, 103, 112, 116])),
    ascii_lower_bytes(decode_ascii_codes([103, 114, 111, 107])),
    ascii_lower_bytes(decode_ascii_codes([99, 111, 100, 101, 120])),
  ]
  // Prefix token: "gpt-" followed by digit
  let gpt_prefix = ascii_lower_bytes(decode_ascii_codes([103, 112, 116, 45]))
  // First-name guarded token (exempts historical mathematicians/scientists)
  let name_guarded = ascii_lower_bytes(
    decode_ascii_codes([99, 108, 97, 117, 100, 101]),
  )
  // Context-guarded English words (must appear in model/seat context or capitalized standalone)
  let ctx_tok_a = ascii_lower_bytes(decode_ascii_codes([102, 97, 98, 108, 101]))
  let ctx_tok_b = ascii_lower_bytes(decode_ascii_codes([109, 117, 115, 101]))

  let lines = split_lines(content)
  let mut coauth_hits = 0
  let mut coauth_first_line = 0
  let mut leak_hits = 0
  let mut leak_first_line = 0

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line = lines[idx]
    let low = ascii_lower_bytes(line)
    let raw = @utf8.encode(line)
    let line_no = idx + 1

    // Check automated co-author trailer
    if bytes_contains(low, coauth_pat) {
      let mut is_ai_trailer = bytes_contains(low, noreply_pat) ||
        bytes_contains(low, bot_pat)
      if !is_ai_trailer {
        if find_word_boundary(low, name_guarded, 0) >= 0 {
          is_ai_trailer = true
        }
        for tok in direct_tokens {
          if find_word_boundary(low, tok, 0) >= 0 {
            is_ai_trailer = true
          }
        }
      }
      if is_ai_trailer {
        coauth_hits = coauth_hits + 1
        if coauth_first_line == 0 {
          coauth_first_line = line_no
        }
        continue
      }
    }

    // Check standalone attribution leaks
    let mut line_flagged = false
    for tok in direct_tokens {
      if find_word_boundary(low, tok, 0) >= 0 {
        line_flagged = true
      }
    }
    if !line_flagged && bytes_contains(low, gpt_prefix) {
      // Check word boundary before gpt- and digit right after
      for pos = 0; pos <= low.length() - 5; pos = pos + 1 {
        if bytes_match_at(low, pos, gpt_prefix) {
          let left_ok = pos == 0 || !is_word_byte(low[pos - 1])
          if left_ok && is_ascii_digit(low[pos + 4]) {
            line_flagged = true
            break
          }
        }
      }
    }
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, name_guarded, search)
        if p < 0 {
          break
        }
        let nxt = next_word_lower(low, p + name_guarded.length())
        if !is_exempt_personal_surname(nxt) {
          line_flagged = true
          break
        }
        search = p + name_guarded.length()
      }
    }
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, ctx_tok_a, search)
        if p < 0 {
          break
        }
        let nxt = next_word_lower(low, p + ctx_tok_a.length())
        if is_seat_or_model_context(nxt) {
          line_flagged = true
          break
        }
        search = p + ctx_tok_a.length()
      }
    }
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, ctx_tok_b, search)
        if p < 0 {
          break
        }
        let nxt = next_word_lower(low, p + ctx_tok_b.length())
        // Flag if context matches OR uppercase standalone capitalized token
        let is_cap = p < raw.length() && raw[p] == b'M'
        if is_seat_or_model_context(nxt) || is_cap {
          line_flagged = true
          break
        }
        search = p + ctx_tok_b.length()
      }
    }
    if line_flagged {
      leak_hits = leak_hits + 1
      if leak_first_line == 0 {
        leak_first_line = line_no
      }
    }
  }

  let findings : Array[Finding] = []
  if coauth_hits > 0 {
    findings.push({
      id: "WD-ATTR-001",
      category: "ai-attribution",
      severity: Severity::Critical,
      title: "Automated AI co-author trailer detected in repository file",
      evidence: norm +
      ":" +
      coauth_first_line.to_string() +
      " (" +
      coauth_hits.to_string() +
      " hit(s))",
      remediation: "Remove all AI co-author trailers; authorship must carry human maintainer identity only.",
    })
  }
  if leak_hits > 0 {
    findings.push({
      id: "WD-ATTR-002",
      category: "ai-attribution",
      severity: Severity::High,
      title: "Disallowed model/brand attribution token detected",
      evidence: norm +
      ":" +
      leak_first_line.to_string() +
      " (" +
      leak_hits.to_string() +
      " hit(s))",
      remediation: "Replace model or vendor seat names with neutral engineering role or finding IDs (e.g. R1-01, Formal Methods Seat).",
    })
  }
  findings
}

///| Lexically resolve a relative path against a repo-relative file path.
pub fn resolve_relative_path(base_file : String, rel_path : String) -> String {
  let clean_rel = if rel_path.has_prefix("./") {
    slice_bytes_from(rel_path, 2)
  } else {
    rel_path
  }
  if clean_rel.has_prefix("/") {
    return clean_rel
  }
  // Extract directory components of base_file
  let parts : Array[String] = []
  let b_raw = @utf8.encode(base_file)
  let mut seg_start = 0
  let mut last_slash = -1
  for i = 0; i < b_raw.length(); i = i + 1 {
    if b_raw[i] == b'/' {
      last_slash = i
    }
  }
  if last_slash > 0 {
    for i = 0; i <= last_slash; i = i + 1 {
      if b_raw[i] == b'/' {
        let seg = slice_ascii(base_file, seg_start, i)
        if seg != "" && seg != "." {
          parts.push(seg)
        }
        seg_start = i + 1
      }
    }
  }
  // Apply rel_path components
  let r_raw = @utf8.encode(clean_rel)
  let mut r_start = 0
  for i = 0; i <= r_raw.length(); i = i + 1 {
    if i == r_raw.length() || r_raw[i] == b'/' {
      let seg = slice_ascii(clean_rel, r_start, i)
      if seg == ".." {
        if parts.length() > 0 {
          let _ = parts.pop()
        }
      } else if seg != "" && seg != "." {
        parts.push(seg)
      }
      r_start = i + 1
    }
  }
  let sb = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char('/')
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

///|
fn extract_quoted_strings(line : String) -> Array[String] {
  let raw = @utf8.encode(line)
  let out : Array[String] = []
  let mut i = 0
  while i < raw.length() {
    if raw[i] == b'"' {
      let start = i + 1
      i = i + 1
      while i < raw.length() && raw[i] != b'"' {
        if raw[i] == b'\\' && i + 1 < raw.length() {
          i = i + 2
        } else {
          i = i + 1
        }
      }
      if i < raw.length() && raw[i] == b'"' {
        out.push(slice_ascii(line, start, i))
        i = i + 1
      }
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn is_hex_string(s : String) -> Bool {
  let raw = @utf8.encode(s)
  if raw.length() < 8 {
    return false
  }
  for i = 0; i < raw.length(); i = i + 1 {
    let b = raw[i]
    let ok = (b >= b'0' && b <= b'9') ||
      (b >= b'a' && b <= b'f') ||
      (b >= b'A' && b <= b'F')
    if !ok {
      return false
    }
  }
  true
}

///| 3. Parse a MARS 1.0 file for `code_pin`, `requirement`, `drop`, and `witness` lines.
pub fn parse_mars_file(mars_path : String, content : String) -> MarsFileSummary {
  let lines = split_lines(content)
  let pins : Array[MarsCodePin] = []
  let mut reqs = 0
  let mut drops = 0
  let mut witnesses = 0

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let t = trim_ascii(lines[idx])
    if t == "" || t.has_prefix("--") || t.has_prefix("//") {
      continue
    }
    if t.has_prefix("requirement ") || t.has_prefix("obligation ") {
      reqs = reqs + 1
    } else if t.has_prefix("drop ") || t.has_prefix("x-evidence.drop ") {
      drops = drops + 1
    } else if t.has_prefix("witness ") || t.has_prefix("x-evidence.witness ") {
      witnesses = witnesses + 1
    } else if t.has_prefix("code_pin ") || t.has_prefix("x-code-pin ") {
      let qs = extract_quoted_strings(t)
      if qs.length() >= 2 {
        let raw_target = qs[0]
        let mut expected_hash = ""
        let mut sym = ""
        if is_hex_string(qs[1]) {
          expected_hash = qs[1]
          if qs.length() >= 3 {
            sym = qs[2]
          }
        } else if qs.length() >= 3 && is_hex_string(qs[2]) {
          sym = qs[1]
          expected_hash = qs[2]
        }
        if expected_hash != "" {
          let resolved = resolve_relative_path(mars_path, raw_target)
          pins.push({
            mars_path,
            line_no: idx + 1,
            raw_target,
            resolved_target: resolved,
            expected_sha256: expected_hash,
            symbol: sym,
          })
        }
      }
    }
  }
  {
    mars_path,
    pins,
    requirement_count: reqs,
    drop_count: drops,
    witness_count: witnesses,
  }
}

///| Evaluate parsed MARS summary against actual file SHA-256 map.
pub fn evaluate_mars_checks(
  summary : MarsFileSummary,
  actual_hashes : Map[String, String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let mut missing_pins = 0
  let mut stale_pins = 0
  let mut sample_stale = ""
  let mut sample_missing = ""

  for pin in summary.pins {
    match actual_hashes.get(pin.resolved_target) {
      None => {
        missing_pins = missing_pins + 1
        if sample_missing == "" {
          sample_missing = pin.resolved_target +
            " (line " +
            pin.line_no.to_string() +
            ")"
        }
      }
      Some(actual) => {
        let exp_low = @utf8.decode_lossy(
          Bytes::from_array(ascii_lower_bytes(pin.expected_sha256)[:]),
        )
        let act_low = @utf8.decode_lossy(
          Bytes::from_array(ascii_lower_bytes(actual)[:]),
        )
        if !act_low.has_prefix(exp_low) && exp_low != act_low {
          stale_pins = stale_pins + 1
          if sample_stale == "" {
            sample_stale = pin.resolved_target +
              " (line " +
              pin.line_no.to_string() +
              ", expected=" +
              slice_ascii(exp_low, 0, 12) +
              ", actual=" +
              slice_ascii(act_low, 0, 12) +
              ")"
          }
        }
      }
    }
  }

  if missing_pins > 0 {
    findings.push({
      id: "WD-MARS-001",
      category: "mars-code-pin",
      severity: Severity::High,
      title: "Missing file referenced by MARS code_pin",
      evidence: summary.mars_path +
      ": " +
      missing_pins.to_string() +
      "/" +
      summary.pins.length().to_string() +
      " missing; first=" +
      sample_missing,
      remediation: "Restore the missing source file or update the stale MARS code_pin and re-run ./bin/selune mars check --fresh.",
    })
  }
  if stale_pins > 0 {
    findings.push({
      id: "WD-MARS-002",
      category: "mars-code-pin",
      severity: Severity::High,
      title: "Stale MARS code_pin SHA-256 digest",
      evidence: summary.mars_path +
      ": " +
      stale_pins.to_string() +
      "/" +
      summary.pins.length().to_string() +
      " stale; first=" +
      sample_stale,
      remediation: "Re-sync MARS code_pin SHA-256 digests and re-verify obligations with ./bin/selune mars check --fresh.",
    })
  }
  if summary.requirement_count > 0 && summary.drop_count == 0 {
    findings.push({
      id: "WD-MARS-003",
      category: "mars-vacuity",
      severity: Severity::High,
      title: "MARS ledger lacks drop negative-control vacuity checks (drop=0)",
      evidence: summary.mars_path +
      ": requirements=" +
      summary.requirement_count.to_string() +
      ", witnesses=" +
      summary.witness_count.to_string() +
      ", drop=0",
      remediation: "Add explicit drop negative-control theorems to guard against vacuous requirement hypotheses.",
    })
  }
  findings
}

///| 4. Formal mirror drift & `.mbti` interface staleness evaluator.
pub fn check_mtime_staleness(pairs : Array[MtimePair]) -> Array[Finding] {
  let findings : Array[Finding] = []
  for pair in pairs {
    if pair.derived_mtime <= 0L {
      findings.push({
        id: "WD-STALE-001",
        category: "staleness",
        severity: Severity::Medium,
        title: "Missing derived " + pair.label + " artifact",
        evidence: pair.derived_path +
        " missing for source " +
        pair.source_path,
        remediation: "Regenerate the missing interface or proof mirror (e.g. run moon info or sync proofs/).",
      })
    } else if pair.source_mtime > pair.derived_mtime {
      let is_mirror = pair.label == "proof-mirror"
      findings.push({
        id: if is_mirror { "WD-DRIFT-001" } else { "WD-MBTI-001" },
        category: if is_mirror { "formal-mirror-drift" } else { "mbti-staleness" },
        severity: if is_mirror { Severity::High } else { Severity::Medium },
        title: if is_mirror {
          "Formal proof mirror older than implementation source"
        } else {
          "Generated .mbti interface older than MoonBit source"
        },
        evidence: pair.source_path +
        " (mtime=" +
        pair.source_mtime.to_string() +
        ") newer than " +
        pair.derived_path +
        " (mtime=" +
        pair.derived_mtime.to_string() +
        ")",
        remediation: if is_mirror {
          "Update proof kernels in proofs/ to match modified implementation or import proved kernels directly."
        } else {
          "Run moon info in the modified package to refresh pkg.generated.mbti."
        },
      })
    }
  }
  findings
}

///| 5. Host safety evaluator (disk-governor STOP, /mnt/ai-scratch, /tmp, /dev/shm, worktrees).
pub fn check_host_safety(
  host : HostSnapshot,
  cfg : PolicyConfig,
) -> Array[Finding] {
  let findings : Array[Finding] = []
  if host.stop_flag_present {
    findings.push({
      id: "WD-HOST-STOP",
      category: "host-safety",
      severity: Severity::Critical,
      title: "Disk governor STOP flag is active",
      evidence: "/run/user/1000/disk-governor/STOP exists; heavy builds and worktrees MUST halt immediately.",
      remediation: "Free disk space on root btrfs filesystem and wait for disk-governor to clear STOP before continuing.",
    })
  }
  if host.scratch_used_pct >= cfg.max_scratch_pct {
    findings.push({
      id: "WD-HOST-SCRATCH",
      category: "host-safety",
      severity: Severity::High,
      title: "RAM scratch /mnt/ai-scratch at or above safety cap",
      evidence: "/mnt/ai-scratch used=" +
      host.scratch_used_pct.to_string() +
      "% (limit=" +
      cfg.max_scratch_pct.to_string() +
      "%)",
      remediation: "Delete completed temporary cell targets under /mnt/ai-scratch using literal paths.",
    })
  }
  if host.tmp_used_mib > cfg.max_tmp_mib {
    findings.push({
      id: "WD-HOST-TMP",
      category: "host-safety",
      severity: Severity::Medium,
      title: "Host /tmp exceeds 1 GiB RAM/GPU-memory cap",
      evidence: "/tmp used=" +
      host.tmp_used_mib.to_string() +
      " MiB (limit=" +
      cfg.max_tmp_mib.to_string() +
      " MiB)",
      remediation: "Remove stale temporary directories in /tmp using literal paths.",
    })
  }
  if host.shm_used_mib > cfg.max_shm_mib {
    findings.push({
      id: "WD-HOST-SHM",
      category: "host-safety",
      severity: Severity::Medium,
      title: "Host /dev/shm exceeds 1 GiB RAM/GPU-memory cap",
      evidence: "/dev/shm used=" +
      host.shm_used_mib.to_string() +
      " MiB (limit=" +
      cfg.max_shm_mib.to_string() +
      " MiB)",
      remediation: "Clean stale shared-memory files in /dev/shm.",
    })
  }
  if host.worktree_count > cfg.max_worktrees {
    findings.push({
      id: "WD-HOST-WT",
      category: "host-safety",
      severity: Severity::Medium,
      title: "Git worktree count exceeds safety ceiling",
      evidence: "worktrees=" +
      host.worktree_count.to_string() +
      " (limit=" +
      cfg.max_worktrees.to_string() +
      ")",
      remediation: "Prune merged worktrees with git worktree remove and delete landed branches with git branch -d.",
    })
  }
  findings
}

///|
fn two_digit_cag(n : Int) -> String {
  if n < 10 {
    "CAG-0" + n.to_string()
  } else {
    "CAG-" + n.to_string()
  }
}

///|
fn json_has_gate_id(raw : FixedArray[Byte], gate_id : String) -> Bool {
  let id_key = ascii_lower_bytes("\"id\"")
  let val_pat = ascii_lower_bytes("\"" + gate_id + "\"")
  let len = raw.length()
  let mut pos = 0
  while pos <= len - id_key.length() {
    if bytes_match_at(raw, pos, id_key) {
      let mut k = pos + id_key.length()
      while k < len &&
            (
              raw[k] == b' ' ||
              raw[k] == b'\t' ||
              raw[k] == b'\r' ||
              raw[k] == b'\n'
            ) {
        k = k + 1
      }
      if k < len && raw[k] == b':' {
        k = k + 1
        while k < len &&
              (
                raw[k] == b' ' ||
                raw[k] == b'\t' ||
                raw[k] == b'\r' ||
                raw[k] == b'\n'
              ) {
          k = k + 1
        }
        if bytes_match_at(raw, k, val_pat) {
          return true
        }
      }
      pos = pos + id_key.length()
    } else {
      pos = pos + 1
    }
  }
  false
}

///| 6. Permanent 36-gate cryptographic assurance checklist integrity check (CAG-01..CAG-36).
pub fn check_crypto_checklist(
  json_exists : Bool,
  md_exists : Bool,
  json_content : String,
) -> Array[Finding] {
  let findings : Array[Finding] = []
  if !json_exists {
    findings.push({
      id: "WD-CAG-001",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "Missing 36-gate cryptographic assurance checklist JSON",
      evidence: "docs/crypto-assurance/crypto-hard-gate-checklist.json is absent.",
      remediation: "Restore docs/crypto-assurance/crypto-hard-gate-checklist.json with all 36 CAG-01..CAG-36 gates.",
    })
  }
  if !md_exists {
    findings.push({
      id: "WD-CAG-002",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "Missing 36-gate cryptographic assurance checklist Markdown",
      evidence: "docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md is absent.",
      remediation: "Restore docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md synchronized 1:1 with crypto-hard-gate-checklist.json.",
    })
  }
  if !json_exists {
    return findings
  }
  let low = ascii_lower_bytes(json_content)
  let missing : Array[String] = []
  let mut present = 0
  for n = 1; n <= 36; n = n + 1 {
    let gid = two_digit_cag(n)
    if json_has_gate_id(low, gid) {
      present = present + 1
    } else {
      missing.push(gid)
    }
  }
  if present < 36 {
    let sb = StringBuilder()
    sb.write_string("docs/crypto-assurance/crypto-hard-gate-checklist.json contains ")
    sb.write_string(present.to_string())
    sb.write_string("/36 gates; missing: ")
    let lim = if missing.length() > 8 { 8 } else { missing.length() }
    for i = 0; i < lim; i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(missing[i])
    }
    if missing.length() > lim {
      sb.write_string(" (+")
      sb.write_string((missing.length() - lim).to_string())
      sb.write_string(" more)")
    }
    findings.push({
      id: "WD-CAG-003",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "Cryptographic hard-gate checklist incomplete (< 36 CAG gates)",
      evidence: sb.to_string(),
      remediation: "Restore all 36 CAG-01..CAG-36 gates in docs/crypto-assurance/crypto-hard-gate-checklist.json and verify 1:1 parity with CRYPTO-AUDIT-CHECKLIST.md.",
    })
  }
  findings
}
