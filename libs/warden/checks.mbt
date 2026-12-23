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
fn normalize_rel_path(path : String) -> String {
  if path.has_prefix("./") {
    slice_bytes_from(path, 2)
  } else {
    path
  }
}

///|
fn to_fixed_bytes(s : String) -> FixedArray[Byte] {
  let raw = @utf8.encode(s)
  let out = FixedArray::make(raw.length(), b'\x00')
  for i = 0; i < raw.length(); i = i + 1 {
    out[i] = raw[i]
  }
  out
}

///|
fn code_has_word(code : String, word : String) -> Bool {
  find_word_boundary(to_fixed_bytes(code), to_fixed_bytes(word), 0) >= 0
}

///|
fn path_contains_ignored_segment(path : String) -> Bool {
  let norm = normalize_rel_path(path)
  if norm.has_prefix(".lake/") ||
    norm.has_prefix("_build/") ||
    norm.has_prefix(".mooncakes/") ||
    norm.has_prefix(".git/") ||
    norm.has_prefix("node_modules/") ||
    norm.has_prefix("target/") {
    return true
  }
  let b = ascii_lower_bytes(norm)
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

///| Return true when path ends with a configured binary asset extension (case-insensitive).
pub fn is_binary_asset_path(path : String, cfg : PolicyConfig) -> Bool {
  let low = @utf8.decode_lossy(Bytes::from_array(ascii_lower_bytes(path)[:]))
  for ext in cfg.binary_asset_extensions {
    let ext_low = @utf8.decode_lossy(
      Bytes::from_array(ascii_lower_bytes(ext)[:]),
    )
    if ext_low != "" && low.has_suffix(ext_low) {
      return true
    }
  }
  false
}

///| Match a normalized relative path against an exact path, directory prefix (`dir/`),
/// or single-segment wildcard glob (`dir/prefix_*.ext`).
fn matches_attr_pattern(norm : String, pattern : String) -> Bool {
  if pattern == "" {
    return false
  }
  if pattern.has_suffix("/") {
    return norm.has_prefix(pattern)
  }
  let pb = @utf8.encode(pattern)
  let mut star = -1
  for i = 0; i < pb.length(); i = i + 1 {
    if pb[i] == b'*' {
      star = i
      break
    }
  }
  if star < 0 {
    return norm == pattern
  }
  let pre = slice_ascii(pattern, 0, star)
  let suf = slice_ascii(pattern, star + 1, pb.length())
  let nb = @utf8.encode(norm)
  let pre_len = star
  let suf_len = pb.length() - star - 1
  if nb.length() < pre_len + suf_len {
    return false
  }
  if !norm.has_prefix(pre) || !norm.has_suffix(suf) {
    return false
  }
  // Wildcard `*` matches within a single path component (no `/`).
  for i = pre_len; i < nb.length() - suf_len; i = i + 1 {
    if nb[i] == b'/' {
      return false
    }
  }
  true
}

///| Return true when path belongs to legitimate CLI adapter or harness infrastructure
/// that is exempt from standalone `WD-ATTR-002` checks (while still checked for `WD-ATTR-001`).
pub fn is_cli_adapter_infra_path(path : String, cfg : PolicyConfig) -> Bool {
  let norm = normalize_rel_path(path)
  for pat in cfg.cli_adapter_attr_prefixes {
    if matches_attr_pattern(norm, pat) {
      return true
    }
  }
  false
}

///|
fn is_warden_self_path(norm : String) -> Bool {
  norm == "libs/warden" || norm.has_prefix("libs/warden/")
}

///| Return true when path is a strict zero-tolerance deliverable where even
/// bare vendor/CLI names are forbidden under `WD-ATTR-002`.
pub fn is_strict_deliverable_path(path : String, cfg : PolicyConfig) -> Bool {
  starts_with_any_prefix(normalize_rel_path(path), cfg.strict_deliverable_prefixes)
}

///| The one place that names the `WD-PY-001` Blender exemption.
///
/// Exemption (owner ruling, 2026-12-11): the ten scripts listed here
/// run inside Blender's own interpreter. Blender executes only Python,
/// and its scene API is `bpy`, so those in-Blender scripts cannot be
/// ported to MoonBit. `WD-PY-001` therefore exempts exactly the ten
/// file paths in this list, and nothing else. There is no prefix rule,
/// no transitive treatment through imports, and no content sniffing:
/// file content is never consulted. Any other `.py` file, including a
/// new file in the same folder with or without `import bpy`, is HIGH.
/// Adding a new Blender script requires an edit to this list. No
/// other check uses this exemption.
pub fn blender_python_exempt_files() -> Array[String] {
  [
    "tools/jenevelle-v4-blender/export/blender_export_fixture.py",
    "tools/jenevelle-v4-blender/export/capture_blender_reference.py",
    "tools/jenevelle-v4-blender/jobs/scripts/author_pipeline.py",
    "tools/jenevelle-v4-blender/jobs/scripts/inspect_blend.py",
    "tools/jenevelle-v4-blender/jobs/scripts/stage_animate.py",
    "tools/jenevelle-v4-blender/jobs/scripts/stage_bake.py",
    "tools/jenevelle-v4-blender/jobs/scripts/stage_build.py",
    "tools/jenevelle-v4-blender/jobs/scripts/stage_export.py",
    "tools/jenevelle-v4-blender/jobs/scripts/stage_rig.py",
    "tools/jenevelle-v4-blender/jobs/scripts/verify_slotted_reopen.py",
  ]
}

///| Return true when `path` is exactly one of the ten approved paths.
pub fn is_blender_python_exempt_path(path : String) -> Bool {
  let norm = normalize_rel_path(path)
  for f in blender_python_exempt_files() {
    if norm == f {
      return true
    }
  }
  false
}

///| 1. Zero-Python repository hygiene detector.
///
/// `WD-PY-001` bans tracked `.py` files outside the ignored prefixes.
/// The single narrow exemption is the explicit ten-file list documented
/// on `blender_python_exempt_files`. File content is never consulted.
pub fn check_zero_python(
  paths : Array[String],
  cfg : PolicyConfig,
) -> Array[Finding] {
  let entries : Array[(String, String)] = []
  for p in paths {
    entries.push((p, ""))
  }
  check_zero_python_files(entries, cfg)
}

///| Form of `check_zero_python` that takes path and source pairs.
/// The source is ignored: `WD-PY-001` does no content sniffing, so the
/// exemption depends only on the exact path list. This form is kept so
/// existing callers and tests that pass sources keep working.
pub fn check_zero_python_files(
  entries : Array[(String, String)],
  cfg : PolicyConfig,
) -> Array[Finding] {
  let violations : Array[String] = []
  for entry in entries {
    let (raw_p, _content) = entry
    let p = normalize_rel_path(raw_p)
    if !p.has_suffix(".py") {
      continue
    }
    if starts_with_any_prefix(p, cfg.ignored_py_prefixes) ||
      path_contains_ignored_segment(p) {
      continue
    }
    if is_blender_python_exempt_path(p) {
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
fn is_round_token(word : String) -> Bool {
  let b = @utf8.encode(word)
  b.length() == 2 &&
  (b[0] == b'r' || b[0] == b'n') &&
  b[1] >= b'1' &&
  b[1] <= b'9'
}

///|
fn next_word_after_attr_sep(hay : FixedArray[Byte], after_pos : Int) -> String {
  let hlen = hay.length()
  let mut i = after_pos
  while i < hlen &&
        (
          hay[i] == b' ' ||
          hay[i] == b'\t' ||
          hay[i] == b'-' ||
          hay[i] == b'_' ||
          hay[i] == b'.' ||
          hay[i] == b':'
        ) {
    i = i + 1
  }
  let start = i
  while i < hlen && (is_ascii_alpha(hay[i]) || is_ascii_digit(hay[i])) {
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
fn has_immediate_sep_then_digit(
  hay : FixedArray[Byte],
  tok : FixedArray[Byte],
) -> Bool {
  let hlen = hay.length()
  let tlen = tok.length()
  let mut search = 0
  while true {
    let p = find_word_boundary(hay, tok, search)
    if p < 0 {
      return false
    }
    let after = p + tlen
    if after + 1 < hlen &&
      (hay[after] == b'-' || hay[after] == b'_' || hay[after] == b' ') &&
      is_ascii_digit(hay[after + 1]) {
      return true
    }
    search = after
  }
  false
}

///|
fn is_fable_seat_context(word : String) -> Bool {
  is_round_token(word) ||
  word == "n" ||
  word == "5" ||
  word == "seat" ||
  word == "audit" ||
  word == "auditor" ||
  word == "blinded" ||
  word == "blocker" ||
  word == "blockers" ||
  word == "review" ||
  word == "finding" ||
  word == "findings"
}

///|
fn is_muse_model_or_seat_context(word : String) -> Bool {
  let tok_wonder = decode_ascii_codes([119, 111, 110, 100, 101, 114])
  let tok_spark = decode_ascii_codes([115, 112, 97, 114, 107])
  word == tok_wonder ||
  word == tok_spark ||
  is_round_token(word) ||
  word == "seat" ||
  word == "audit" ||
  word == "auditor" ||
  word == "blinded"
}

///|
fn is_seat_or_model_context(word : String) -> Bool {
  is_fable_seat_context(word) ||
  is_muse_model_or_seat_context(word) ||
  word == "5_1" ||
  word == "5_2" ||
  word == "exec" ||
  word == "cli" ||
  word == "lane" ||
  word == "code" ||
  word == decode_ascii_codes([115, 111, 110, 110, 101, 116]) ||
  word == decode_ascii_codes([111, 112, 117, 115]) ||
  word == decode_ascii_codes([104, 97, 105, 107, 117])
}

///| 2. Word-boundary AI attribution & model-name leak detector.
/// Detector signatures are assembled from ASCII byte codes so this package
/// carries zero literal brand/model strings.
///
/// Classification tiers:
/// - `WD-ATTR-001` (CRITICAL): automated AI co-author trailers — enforced everywhere outside `libs/warden/`.
/// - `WD-ATTR-002` (HIGH, Tier 1): hard model-version, audit-seat, and authorship attribution leaks —
///   enforced across ALL non-archival, non-adapter-infra files (including root docs, site, openspec, games).
/// - `WD-ATTR-002` (HIGH, Tier 2): bare standalone vendor/brand/CLI tokens — strictly enforced on
///   zero-tolerance deliverables (`libs/crypto_*`, `libs/silverfire_*`, `libs/cardano_ledger/`,
///   `libs/formal_bridge/`, `spec/`, `proofs/`, `ffi/`, `bindings/`, `site/{silverfire,ecdsa-lab,cardano-lab,play}/`),
///   while allowing functional external-CLI mentions in general docs and top-level site pages.
pub fn check_ai_attribution_lines(
  path : String,
  content : String,
  cfg : PolicyConfig,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  if is_binary_asset_path(norm, cfg) || path_contains_ignored_segment(norm) {
    return []
  }
  // Self-exemption for `libs/warden/` detector literals & test fixtures (Tick 3).
  if is_warden_self_path(norm) {
    return []
  }
  // `WD-ATTR-001` (co-author trailers) stays enforced everywhere outside `libs/warden/`.
  // `WD-ATTR-002` exempts archival sources and bare external-CLI adapter infrastructure.
  let skip_attr_002 = starts_with_any_prefix(norm, cfg.excluded_attr_prefixes) ||
    is_cli_adapter_infra_path(norm, cfg)
  let strict_deliverable = is_strict_deliverable_path(norm, cfg)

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

  // Brand/model tokens decoded from ASCII bytes
  let tok_gemini = ascii_lower_bytes(
    decode_ascii_codes([103, 101, 109, 105, 110, 105]),
  )
  let tok_openai = ascii_lower_bytes(
    decode_ascii_codes([111, 112, 101, 110, 97, 105]),
  )
  let tok_anthropic = ascii_lower_bytes(
    decode_ascii_codes([97, 110, 116, 104, 114, 111, 112, 105, 99]),
  )
  let tok_chatgpt = ascii_lower_bytes(
    decode_ascii_codes([99, 104, 97, 116, 103, 112, 116]),
  )
  let tok_grok = ascii_lower_bytes(decode_ascii_codes([103, 114, 111, 107]))
  let tok_codex = ascii_lower_bytes(
    decode_ascii_codes([99, 111, 100, 101, 120]),
  )
  let direct_tokens : Array[FixedArray[Byte]] = [
    tok_gemini, tok_openai, tok_anthropic, tok_chatgpt, tok_grok, tok_codex,
  ]
  // Prefix token: "gpt-" followed by digit
  let gpt_prefix = ascii_lower_bytes(decode_ascii_codes([103, 112, 116, 45]))
  // First-name guarded token (exempts historical mathematicians/scientists)
  let name_guarded = ascii_lower_bytes(
    decode_ascii_codes([99, 108, 97, 117, 100, 101]),
  )
  // Model-family & seat tokens decoded from ASCII bytes
  let ctx_tok_a = ascii_lower_bytes(decode_ascii_codes([102, 97, 98, 108, 101]))
  let ctx_tok_b = ascii_lower_bytes(decode_ascii_codes([109, 117, 115, 101]))
  let str_opus = decode_ascii_codes([111, 112, 117, 115])
  let str_sonnet = decode_ascii_codes([115, 111, 110, 110, 101, 116])
  let str_haiku = decode_ascii_codes([104, 97, 105, 107, 117])
  let str_fable = decode_ascii_codes([102, 97, 98, 108, 101])
  let str_sol = decode_ascii_codes([115, 111, 108])
  let str_astra = decode_ascii_codes([97, 115, 116, 114, 97])
  let str_luna = decode_ascii_codes([108, 117, 110, 97])
  let str_neon = decode_ascii_codes([110, 101, 111, 110])
  let str_muse = decode_ascii_codes([109, 117, 115, 101])
  let tok_opus = ascii_lower_bytes(str_opus)
  let tok_sol = ascii_lower_bytes(str_sol)
  let tok_astra = ascii_lower_bytes(str_astra)
  let tok_luna = ascii_lower_bytes(str_luna)
  let tok_neon = ascii_lower_bytes(str_neon)

  // Unconditional hard compound seat/audit markers (Tier 1)
  let hard_compounds : Array[FixedArray[Byte]] = [
    ascii_lower_bytes("audit-" + str_fable),
    ascii_lower_bytes("audit:" + str_fable),
    ascii_lower_bytes("+" + str_fable),
    ascii_lower_bytes("audit-" + str_sol),
    ascii_lower_bytes("audit:" + str_sol),
    ascii_lower_bytes(str_sol + "+" + str_fable),
    ascii_lower_bytes("audit-" + str_muse),
    ascii_lower_bytes("audit:" + str_muse),
    ascii_lower_bytes("pfm-" + str_muse),
    ascii_lower_bytes(str_opus + "-authored"),
    ascii_lower_bytes("from " + str_sol + " and "),
    ascii_lower_bytes("by " + str_sol + " and "),
  ]

  // Authorship / generation / audit credit phrases (Tier 1 when immediately followed
  // in the same clause by a vendor/model token, excluding `.md` instruction filenames).
  let credit_phrases : Array[FixedArray[Byte]] = [
    ascii_lower_bytes("generated by"),
    ascii_lower_bytes("authored by"),
    ascii_lower_bytes("written by"),
    ascii_lower_bytes("reviewed by"),
    ascii_lower_bytes("audited by"),
    ascii_lower_bytes("created by"),
    ascii_lower_bytes("built by"),
    ascii_lower_bytes("produced by"),
    ascii_lower_bytes("illustrated by"),
    ascii_lower_bytes("designed by"),
  ]
  let written_for_pat = ascii_lower_bytes("written for")
  let audit_word = ascii_lower_bytes("audit")
  let seat_word = ascii_lower_bytes("seat")
  let credit_vendor_tokens : Array[FixedArray[Byte]] = [
    tok_gemini, tok_openai, tok_anthropic, tok_chatgpt, tok_grok, tok_codex,
    ctx_tok_a, ctx_tok_b, tok_opus, tok_sol, tok_astra, tok_luna, tok_neon,
    ascii_lower_bytes(str_sonnet),
    ascii_lower_bytes(str_haiku),
  ]

  fn find_bytes_from(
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
        return i
      }
    }
    -1
  }

  fn clause_after_has_vendor(
    low : FixedArray[Byte],
    after_pos : Int,
  ) -> Bool {
    let hlen = low.length()
    let mut end_pos = after_pos + 48
    if end_pos > hlen {
      end_pos = hlen
    }
    // Truncate clause at sentence boundaries (`. `, `;`, `|`, `\n`)
    for k = after_pos; k < end_pos; k = k + 1 {
      let b = low[k]
      if b == b';' || b == b'|' {
        end_pos = k
        break
      }
      if b == b'.' && (k + 1 >= hlen || low[k + 1] == b' ' || low[k + 1] == b'\t') {
        end_pos = k
        break
      }
    }
    if end_pos <= after_pos {
      return false
    }
    let slice = FixedArray::make(end_pos - after_pos, b'\x00')
    for k = after_pos; k < end_pos; k = k + 1 {
      slice[k - after_pos] = low[k]
    }
    for vtok in credit_vendor_tokens {
      let p = find_word_boundary(slice, vtok, 0)
      if p >= 0 {
        // Ignore `.md` instruction filenames right after token
        let after_t = p + vtok.length()
        let is_md_file = after_t + 3 <= slice.length() &&
          slice[after_t] == b'.' &&
          slice[after_t + 1] == b'm' &&
          slice[after_t + 2] == b'd'
        if !is_md_file {
          return true
        }
      }
    }
    let mut search = 0
    while true {
      let p = find_word_boundary(slice, name_guarded, search)
      if p < 0 {
        break
      }
      let after_t = p + name_guarded.length()
      let is_md_file = after_t + 3 <= slice.length() &&
        slice[after_t] == b'.' &&
        slice[after_t + 1] == b'm' &&
        slice[after_t + 2] == b'd'
      let nxt = next_word_lower(slice, after_t)
      if !is_md_file && !is_exempt_personal_surname(nxt) {
        return true
      }
      search = after_t
    }
    false
  }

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

    // Check automated co-author trailer (enforced everywhere except libs/warden/)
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

    if skip_attr_002 {
      continue
    }

    // Tier 1: Hard model-version / audit-seat / authorship attribution checks (ZERO exemptions).
    let mut line_flagged = false

    // 1a. Versioned model prefix followed by digit
    if bytes_contains(low, gpt_prefix) {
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

    // 1b. Hard compound audit-seat / model markers
    if !line_flagged {
      for comp in hard_compounds {
        if bytes_contains(low, comp) {
          line_flagged = true
          break
        }
      }
    }

    // 1c. Vendor token + model family or version digit
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, name_guarded, search)
        if p < 0 {
          break
        }
        let nxt = next_word_after_attr_sep(low, p + name_guarded.length())
        if nxt == str_opus ||
          nxt == str_fable ||
          nxt == str_sonnet ||
          nxt == str_haiku {
          line_flagged = true
          break
        }
        search = p + name_guarded.length()
      }
      if !line_flagged && has_immediate_sep_then_digit(low, name_guarded) {
        line_flagged = true
      }
    }

    // 1d. Versioned vendor tokens followed by separator + digit
    if !line_flagged &&
      (
        has_immediate_sep_then_digit(low, tok_grok) ||
        has_immediate_sep_then_digit(low, tok_gemini)
      ) {
      line_flagged = true
    }

    // 1e. CLI token paired with internal model codename
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, tok_codex, search)
        if p < 0 {
          break
        }
        let nxt = next_word_after_attr_sep(low, p + tok_codex.length())
        if nxt == str_sol || nxt == str_astra || nxt == str_luna {
          line_flagged = true
          break
        }
        search = p + tok_codex.length()
      }
    }

    // 1f. Context token A in seat/version/audit/round context
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, ctx_tok_a, search)
        if p < 0 {
          break
        }
        let nxt = next_word_after_attr_sep(low, p + ctx_tok_a.length())
        if is_fable_seat_context(nxt) {
          line_flagged = true
          break
        }
        search = p + ctx_tok_a.length()
      }
    }

    // 1g. Context token B in model-variant/seat/audit context
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, ctx_tok_b, search)
        if p < 0 {
          break
        }
        let nxt = next_word_after_attr_sep(low, p + ctx_tok_b.length())
        if is_muse_model_or_seat_context(nxt) {
          line_flagged = true
          break
        }
        search = p + ctx_tok_b.length()
      }
    }

    // 1h. Model-tier token paired with version digit or seat/audit context
    if !line_flagged {
      let mut search = 0
      while true {
        let p = find_word_boundary(low, tok_opus, search)
        if p < 0 {
          break
        }
        let nxt = next_word_after_attr_sep(low, p + tok_opus.length())
        if nxt == "4" || nxt == "5" || nxt == "audit" || nxt == "seat" {
          line_flagged = true
          break
        }
        search = p + tok_opus.length()
      }
    }

    // 1i. Authorship / generation / audit credit phrase + vendor/model token in same local clause
    if !line_flagged {
      for cp in credit_phrases {
        let mut search = 0
        while true {
          let p = find_bytes_from(low, cp, search)
          if p < 0 {
            break
          }
          if clause_after_has_vendor(low, p + cp.length()) {
            line_flagged = true
            break
          }
          search = p + cp.length()
        }
        if line_flagged {
          break
        }
      }
      if !line_flagged &&
        (
          find_word_boundary(low, audit_word, 0) >= 0 ||
          find_word_boundary(low, seat_word, 0) >= 0
        ) {
        let mut search = 0
        while true {
          let p = find_bytes_from(low, written_for_pat, search)
          if p < 0 {
            break
          }
          if clause_after_has_vendor(low, p + written_for_pat.length()) {
            line_flagged = true
            break
          }
          search = p + written_for_pat.length()
        }
      }
    }

    // Tier 2: Strict zero-tolerance standalone vendor/CLI brand tokens on strict deliverables only.
    if !line_flagged && strict_deliverable {
      for tok in direct_tokens {
        if find_word_boundary(low, tok, 0) >= 0 {
          line_flagged = true
          break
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
          let is_cap = p < raw.length() && raw[p] == b'M'
          if is_seat_or_model_context(nxt) || is_cap {
            line_flagged = true
            break
          }
          search = p + ctx_tok_b.length()
        }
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

///| Return true iff `s` is an exact 64-character lowercase hexadecimal SHA-256 digest.
pub fn is_exact_sha256_lower_hex(s : String) -> Bool {
  let raw = @utf8.encode(s)
  if raw.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let b = raw[i]
    let ok = (b >= b'0' && b <= b'9') || (b >= b'a' && b <= b'f')
    if !ok {
      return false
    }
  }
  true
}

///| Strip optional `#fragment` suffix from a MARS `trace` target path.
fn strip_fragment(p : String) -> String {
  let raw = @utf8.encode(p)
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'#' {
      return slice_ascii(p, 0, i)
    }
  }
  p
}

///| Extract the first quoted string immediately following an unquoted word-bounded keyword `kw`.
fn extract_quoted_after_keyword(line : String, kw : String) -> String? {
  let lb = to_fixed_bytes(line)
  let kb = to_fixed_bytes(kw)
  let klen = kb.length()
  if klen == 0 || klen > lb.length() {
    return None
  }
  let mut idx = 0
  while idx < lb.length() {
    if lb[idx] == b'"' {
      idx = idx + 1
      while idx < lb.length() && lb[idx] != b'"' {
        if lb[idx] == b'\\' && idx + 1 < lb.length() {
          idx = idx + 2
        } else {
          idx = idx + 1
        }
      }
      if idx < lb.length() {
        idx = idx + 1
      }
      continue
    }
    if idx + klen <= lb.length() && bytes_match_at(lb, idx, kb) {
      let left_ok = idx == 0 || !is_word_byte(lb[idx - 1])
      let right_ok = idx + klen == lb.length() || !is_word_byte(lb[idx + klen])
      if left_ok && right_ok {
        let mut i = idx + klen
        while i < lb.length() && (lb[i] == b' ' || lb[i] == b'\t') {
          i = i + 1
        }
        if i < lb.length() && lb[i] == b'"' {
          let start = i + 1
          i = i + 1
          while i < lb.length() && lb[i] != b'"' {
            if lb[i] == b'\\' && i + 1 < lb.length() {
              i = i + 2
            } else {
              i = i + 1
            }
          }
          if i < lb.length() && lb[i] == b'"' {
            return Some(slice_ascii(line, start, i))
          }
          return None
        }
      }
    }
    idx = idx + 1
  }
  None
}

///| Extract the first whitespace-delimited token from a trimmed line.
fn first_ws_token(line : String) -> String {
  let raw = @utf8.encode(line)
  let mut i = 0
  while i < raw.length() && raw[i] != b' ' && raw[i] != b'\t' {
    i = i + 1
  }
  slice_ascii(line, 0, i)
}

///| 3. Parse a MARS 1.0 file for ALL pinned SHA-256 digests (`code_pin`, `x-code-pin`,
/// `lean-import`, `file`, `mutant ... file`, `ir`, `proofs`, `receipt`, `proof ... receipt`,
/// `x-input.sha256`, `x-receipt.sha256`, and `x-receipt.*-sha256`), plus `requirement`,
/// `drop`, and `witness` lines.
pub fn parse_mars_file(mars_path : String, content : String) -> MarsFileSummary {
  let lines = split_lines(content)
  let pins : Array[MarsCodePin] = []
  let mut reqs = 0
  let mut drops = 0
  let mut witnesses = 0
  // Per-requirement-block tracking for the spec rule "each WHERE p has its own drop p"
  // on stubbed rows (skills/spec/SKILL.md, MARS rows).
  let mut in_req = false
  let mut req_name = ""
  let mut req_stubbed = false
  let mut req_where = 0
  let mut req_drops = 0
  let mut undropped = 0
  let mut first_undropped = ""
  let blocks : Array[(String, Bool, Int, Int)] = []

  let mut in_evidence = false
  let mut ev_historical = false
  let mut ev_trace = ""
  let mut ev_file = ""
  let mut ev_x_receipts : Map[String, String] = Map([])
  let mut pending_x_hashes : Array[(Int, String, String)] = []

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let t = trim_ascii(lines[idx])
    if t == "" || t.has_prefix("--") || t.has_prefix("//") {
      continue
    }
    let line_no = idx + 1
    if t.has_prefix("evidence ") {
      in_evidence = true
      ev_historical = false
      ev_trace = ""
      ev_file = ""
      ev_x_receipts = Map([])
      pending_x_hashes = []
      continue
    }
    if in_evidence && (t == "end" || t.has_prefix("end ") || t.has_prefix("end\t")) {
      for item in pending_x_hashes {
        let (p_line, p_key, p_hash) = item
        let raw_target = if p_key == "x-input.sha256" {
          if ev_trace != "" { ev_trace } else { ev_file }
        } else if p_key == "x-receipt.sha256" {
          if ev_file != "" { ev_file } else { ev_trace }
        } else if p_key.has_prefix("x-receipt.") && p_key.has_suffix("-sha256") {
          let stem = slice_ascii(p_key, 10, p_key.length() - 7)
          match ev_x_receipts.get(stem) {
            Some(tgt) => tgt
            None =>
              match ev_x_receipts.get(stem + "-receipt") {
                Some(tgt) => tgt
                None => ""
              }
          }
        } else {
          ""
        }
        let resolved = if raw_target != "" {
          resolve_relative_path(mars_path, strip_fragment(raw_target))
        } else {
          "<unresolved:" + p_key + ">"
        }
        let pin_sym = if ev_historical && p_key == "x-input.sha256" {
          "x-input.sha256:historical"
        } else {
          p_key
        }
        pins.push({
          mars_path,
          line_no: p_line,
          raw_target,
          resolved_target: resolved,
          expected_sha256: p_hash,
          symbol: pin_sym,
        })
      }
      in_evidence = false
      ev_historical = false
      ev_trace = ""
      ev_file = ""
      ev_x_receipts = Map([])
      pending_x_hashes = []
      continue
    }
    if in_evidence && t == "label historical" {
      ev_historical = true
      continue
    }
    if in_req &&
      !in_evidence &&
      (t == "end" || t.has_prefix("end ") || t.has_prefix("end\t")) {
      blocks.push((req_name, req_stubbed, req_where, req_drops))
      in_req = false
      continue
    }
    if t.has_prefix("status ") && in_req {
      if first_ws_token(slice_bytes_from(t, 7)) == "stubbed" {
        req_stubbed = true
      }
    }
    if t.has_prefix("WHERE ") && in_req {
      req_where = req_where + 1
    }
    if t.has_prefix("requirement ") || t.has_prefix("obligation ") {
      reqs = reqs + 1
      if in_req {
        blocks.push((req_name, req_stubbed, req_where, req_drops))
      }
      in_req = true
      req_name = mars_block_name(t)
      req_stubbed = false
      req_where = 0
      req_drops = 0
    } else if t.has_prefix("drop ") || t.has_prefix("x-evidence.drop ") {
      drops = drops + 1
      if in_req {
        req_drops = req_drops + 1
      }
    } else if t.has_prefix("witness ") || t.has_prefix("x-evidence.witness ") {
      witnesses = witnesses + 1
    } else if t.has_prefix("code_pin ") || t.has_prefix("x-code-pin ") {
      let qs = extract_quoted_strings(t)
      if qs.length() >= 2 {
        let raw_target = qs[0]
        let expected_hash = match extract_quoted_after_keyword(t, "sha256") {
          Some(h) => h
          None => qs[1]
        }
        let sym = match extract_quoted_after_keyword(t, "symbol") {
          Some(s) => s
          None => if qs.length() >= 3 { qs[2] } else { "" }
        }
        if expected_hash != "" {
          let resolved = resolve_relative_path(mars_path, raw_target)
          pins.push({
            mars_path,
            line_no,
            raw_target,
            resolved_target: resolved,
            expected_sha256: expected_hash,
            symbol: sym,
          })
        }
      }
    } else if t.has_prefix("lean-import ") {
      match
        (
          extract_quoted_after_keyword(t, "from"),
          extract_quoted_after_keyword(t, "sha256"),
        ) {
        (Some(raw_target), Some(expected_hash)) =>
          pins.push({
            mars_path,
            line_no,
            raw_target,
            resolved_target: resolve_relative_path(mars_path, raw_target),
            expected_sha256: expected_hash,
            symbol: "lean-import",
          })
        _ => ()
      }
    } else if t.has_prefix("file ") ||
      t.has_prefix("ir ") ||
      t.has_prefix("proofs ") ||
      t.has_prefix("receipt ") {
      let directive = first_ws_token(t)
      let qs = extract_quoted_strings(t)
      if qs.length() >= 1 {
        let raw_target = qs[0]
        if in_evidence && directive == "file" {
          ev_file = raw_target
        }
        match extract_quoted_after_keyword(t, "sha256") {
          Some(expected_hash) =>
            pins.push({
              mars_path,
              line_no,
              raw_target,
              resolved_target: resolve_relative_path(mars_path, raw_target),
              expected_sha256: expected_hash,
              symbol: directive,
            })
          None => ()
        }
      }
    } else if t.has_prefix("mutant ") {
      match
        (
          extract_quoted_after_keyword(t, "file"),
          extract_quoted_after_keyword(t, "sha256"),
        ) {
        (Some(raw_target), Some(expected_hash)) =>
          pins.push({
            mars_path,
            line_no,
            raw_target,
            resolved_target: resolve_relative_path(mars_path, raw_target),
            expected_sha256: expected_hash,
            symbol: "mutant-file",
          })
        _ => ()
      }
    } else if t.has_prefix("proof ") {
      match
        (
          extract_quoted_after_keyword(t, "receipt"),
          extract_quoted_after_keyword(t, "sha256"),
        ) {
        (Some(raw_target), Some(expected_hash)) =>
          pins.push({
            mars_path,
            line_no,
            raw_target,
            resolved_target: resolve_relative_path(mars_path, raw_target),
            expected_sha256: expected_hash,
            symbol: "proof-receipt",
          })
        _ => ()
      }
    } else if in_evidence && t.has_prefix("trace ") {
      let qs = extract_quoted_strings(t)
      if qs.length() >= 1 {
        ev_trace = qs[0]
      }
    } else if in_evidence && t.has_prefix("x-input.sha256 ") {
      let qs = extract_quoted_strings(t)
      if qs.length() >= 1 {
        pending_x_hashes.push((line_no, "x-input.sha256", qs[0]))
      }
    } else if in_evidence && t.has_prefix("x-receipt.sha256 ") {
      let qs = extract_quoted_strings(t)
      if qs.length() >= 1 {
        pending_x_hashes.push((line_no, "x-receipt.sha256", qs[0]))
      }
    } else if in_evidence && t.has_prefix("x-receipt.") {
      let key = first_ws_token(t)
      let qs = extract_quoted_strings(t)
      if qs.length() >= 1 {
        if key.has_suffix("-sha256") {
          pending_x_hashes.push((line_no, key, qs[0]))
        } else if key.length() > 10 {
          let subkey = slice_bytes_from(key, 10)
          ev_x_receipts[subkey] = qs[0]
        }
      }
    }
  }
  if in_req {
    blocks.push((req_name, req_stubbed, req_where, req_drops))
  }
  for block in blocks {
    let (name, stubbed, where_n, drop_n) = block
    if stubbed && where_n > drop_n {
      undropped = undropped + (where_n - drop_n)
      if first_undropped == "" {
        first_undropped = name +
          " (WHERE=" +
          where_n.to_string() +
          ", drop=" +
          drop_n.to_string() +
          ")"
      }
    }
  }
  {
    mars_path,
    pins,
    requirement_count: reqs,
    drop_count: drops,
    witness_count: witnesses,
    undropped_premises: undropped,
    first_undropped_requirement: first_undropped,
  }
}

///| Name of a MARS requirement block from its header line, e.g. "requirement Foo:" -> "Foo".
fn mars_block_name(header : String) -> String {
  let kw = first_ws_token(header)
  let raw = first_ws_token(trim_ascii(slice_bytes_from(header, kw.length())))
  if raw.has_suffix(":") {
    slice_ascii(raw, 0, raw.length() - 1)
  } else {
    raw
  }
}

///| Count how many pins in `summary` match exact 64-char lowercase SHA-256 equality on disk.
pub fn count_verified_mars_pins(
  summary : MarsFileSummary,
  actual_hashes : Map[String, String],
) -> Int {
  let mut matched = 0
  for pin in summary.pins {
    match actual_hashes.get(pin.resolved_target) {
      Some(actual) =>
        if is_exact_sha256_lower_hex(pin.expected_sha256) &&
          is_exact_sha256_lower_hex(actual) &&
          pin.expected_sha256 == actual {
          matched = matched + 1
        }
      None => ()
    }
  }
  matched
}

///| Evaluate parsed MARS summary against actual file SHA-256 map.
/// Requires exact 64-character lowercase hexadecimal SHA-256 equality (rejects prefixes).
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
      None =>
        if pin.symbol != "x-input.sha256:historical" {
          missing_pins = missing_pins + 1
          if sample_missing == "" {
            sample_missing = pin.resolved_target +
              " (line " +
              pin.line_no.to_string() +
              ")"
          }
        }
      Some(actual) => {
        let act_low = @utf8.decode_lossy(
          Bytes::from_array(ascii_lower_bytes(actual)[:]),
        )
        let exact_match = is_exact_sha256_lower_hex(pin.expected_sha256) &&
          is_exact_sha256_lower_hex(act_low) &&
          pin.expected_sha256 == act_low
        if !exact_match {
          stale_pins = stale_pins + 1
          if sample_stale == "" {
            let reason = if !is_exact_sha256_lower_hex(pin.expected_sha256) {
              "non-64-lower-hex pin len=" +
              pin.expected_sha256.length().to_string() +
              " expected=" +
              pin.expected_sha256
            } else {
              "expected=" +
              slice_ascii(pin.expected_sha256, 0, 12) +
              ", actual=" +
              slice_ascii(act_low, 0, 12)
            }
            sample_stale = pin.resolved_target +
              " (line " +
              pin.line_no.to_string() +
              ", " +
              reason +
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
      title: "Missing file referenced by MARS SHA-256 pin",
      evidence: summary.mars_path +
      ": " +
      missing_pins.to_string() +
      "/" +
      summary.pins.length().to_string() +
      " missing; first=" +
      sample_missing,
      remediation: "Restore the missing source or receipt file and re-run ./bin/selune mars check --fresh.",
    })
  }
  if stale_pins > 0 {
    findings.push({
      id: "WD-MARS-002",
      category: "mars-code-pin",
      severity: Severity::High,
      title: "Stale or malformed MARS 64-hex SHA-256 pin",
      evidence: summary.mars_path +
      ": " +
      stale_pins.to_string() +
      "/" +
      summary.pins.length().to_string() +
      " stale/invalid; first=" +
      sample_stale,
      remediation: "Regenerate backing proof/CT receipts for the modified bytes, update full 64-char lowercase SHA-256 pins (never prefix pins), and re-verify with ./bin/selune mars check --fresh.",
    })
  }
  // Spec rule (skills/spec/SKILL.md, MARS rows): on stubbed rows, each WHERE p has its own drop p.
  if summary.undropped_premises > 0 {
    findings.push({
      id: "WD-MARS-003",
      category: "mars-vacuity",
      severity: Severity::High,
      title: "MARS stubbed row has WHERE premises without a matching drop",
      evidence: summary.mars_path +
      ": undropped_premises=" +
      summary.undropped_premises.to_string() +
      "; first=" +
      summary.first_undropped_requirement +
      "; requirements=" +
      summary.requirement_count.to_string() +
      ", drop=" +
      summary.drop_count.to_string(),
      remediation: "Add one drop per WHERE premise on each stubbed row (drop p for each WHERE p); never add a dummy premise to satisfy the count.",
    })
  }
  findings
}

///| Extract an embedded 64-char lowercase SHA-256 source digest marker for `source_path`
/// from a generated proof mirror file (e.g. `// source_sha256: libs/crypto_field/mont.mbt = <64-hex>`
/// or `/// MIRROR_SOURCE_SHA256 libs/crypto_field/mont.mbt <64-hex>`).
pub fn extract_mirror_header_sha256(
  mirror_content : String,
  source_path : String,
) -> String? {
  let norm_src = normalize_rel_path(source_path)
  let lines = split_lines(mirror_content)
  for line in lines {
    let t = trim_ascii(line)
    if !(t.has_prefix("//") || t.has_prefix("///")) {
      continue
    }
    let low = @utf8.decode_lossy(Bytes::from_array(ascii_lower_bytes(t)[:]))
    if !(low.contains("sha256") || low.contains("mirror_source")) {
      continue
    }
    if !t.contains(norm_src) {
      continue
    }
    // Scan for an exact 64-char lowercase hex token in this comment line
    let raw = @utf8.encode(t)
    let mut i = 0
    while i < raw.length() {
      let b = raw[i]
      let is_hex = (b >= b'0' && b <= b'9') || (b >= b'a' && b <= b'f')
      if is_hex {
        let start = i
        while i < raw.length() &&
              ((raw[i] >= b'0' && raw[i] <= b'9') || (raw[i] >= b'a' && raw[i] <= b'f')) {
          i = i + 1
        }
        if i - start == 64 {
          return Some(slice_ascii(t, start, i))
        }
      } else {
        i = i + 1
      }
    }
  }
  None
}

///| Parse `"production_sources": [ { "target_path": "...", "expected_sha256": "..." }, ... ]`
/// from `libs/formal_bridge/fixtures/release-manifest.json`.
pub fn extract_manifest_production_pins(
  manifest_json : String,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let raw = to_fixed_bytes(manifest_json)
  let len = raw.length()
  let mut i = skip_json_ws(raw, 0)
  if i >= len || raw[i] != b'{' {
    return out
  }
  i = i + 1
  while i < len {
    i = skip_json_ws(raw, i)
    if i >= len || raw[i] == b'}' {
      break
    }
    match parse_json_string_at(raw, i) {
      None => return out
      Some((key, after_key)) => {
        i = skip_json_ws(raw, after_key)
        if i >= len || raw[i] != b':' {
          return out
        }
        i = skip_json_ws(raw, i + 1)
        if key == "production_sources" {
          if i >= len || raw[i] != b'[' {
            return out
          }
          i = i + 1
          while i < len {
            i = skip_json_ws(raw, i)
            if i >= len || raw[i] == b']' {
              break
            }
            if raw[i] != b'{' {
              return out
            }
            i = i + 1
            let mut tgt = ""
            let mut sha = ""
            while i < len {
              i = skip_json_ws(raw, i)
              if i >= len {
                return out
              }
              if raw[i] == b'}' {
                i = i + 1
                break
              }
              match parse_json_string_at(raw, i) {
                None => return out
                Some((mkey, after_mkey)) => {
                  i = skip_json_ws(raw, after_mkey)
                  if i >= len || raw[i] != b':' {
                    return out
                  }
                  i = skip_json_ws(raw, i + 1)
                  if mkey == "target_path" {
                    match parse_json_string_at(raw, i) {
                      None => return out
                      Some((v, next_i)) => {
                        tgt = normalize_rel_path(v)
                        i = next_i
                      }
                    }
                  } else if mkey == "expected_sha256" {
                    match parse_json_string_at(raw, i) {
                      None => return out
                      Some((v, next_i)) => {
                        sha = v
                        i = next_i
                      }
                    }
                  } else {
                    let nv = skip_json_value(raw, i)
                    if nv < 0 {
                      return out
                    }
                    i = nv
                  }
                  i = skip_json_ws(raw, i)
                  if i < len && raw[i] == b',' {
                    i = i + 1
                  }
                }
              }
            }
            if tgt != "" && sha != "" {
              out[tgt] = sha
            }
            i = skip_json_ws(raw, i)
            if i < len && raw[i] == b',' {
              i = i + 1
            }
          }
          return out
        } else {
          let nv = skip_json_value(raw, i)
          if nv < 0 {
            return out
          }
          i = nv
          i = skip_json_ws(raw, i)
          if i < len && raw[i] == b',' {
            i = i + 1
          }
        }
      }
    }
  }
  out
}

///| 4a. Content-digest proof-mirror parity evaluator (`B2`).
/// Replaces mtime-based mirror staleness checks so editing a production source and running
/// `touch` on the mirror ALWAYS raises HIGH `WD-DRIFT-001`.
pub fn check_mirror_digest_parity(
  pairs : Array[MirrorDigestPair],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  for pair in pairs {
    if !pair.mirror_exists {
      findings.push({
        id: "WD-DRIFT-001",
        category: "formal-mirror-drift",
        severity: Severity::High,
        title: "Formal proof mirror file is missing",
        evidence: pair.mirror_path + " missing for source " + pair.source_path,
        remediation: "Regenerate proof mirrors (e.g. ./scripts/gen-crypto-mirrors.sh) and refresh pinned digests.",
      })
    } else if !is_exact_sha256_lower_hex(pair.source_sha256) {
      let title = if pair.pin_origin == "extracted-guard-body" {
        "Production guard function missing for formal proof mirror parity"
      } else {
        "Production source for formal proof mirror could not be hashed"
      }
      let ev = if pair.pin_origin == "extracted-guard-body" {
        pair.source_path +
        " missing advance_monotonic_counter_checked for mirror " +
        pair.mirror_path +
        " (origin=extracted-guard-body)"
      } else {
        pair.source_path +
        " missing/unreadable for mirror " +
        pair.mirror_path
      }
      findings.push({
        id: "WD-DRIFT-001",
        category: "formal-mirror-drift",
        severity: Severity::High,
        title,
        evidence: ev,
        remediation: "Restore the production source/guard implementation and verify mirror SHA-256 parity.",
      })
    } else if !is_exact_sha256_lower_hex(pair.expected_source_sha256) {
      findings.push({
        id: "WD-DRIFT-001",
        category: "formal-mirror-drift",
        severity: Severity::High,
        title: "Formal proof mirror lacks valid 64-hex SHA-256 source digest binding",
        evidence: pair.source_path +
        " -> " +
        pair.mirror_path +
        " (origin=" +
        pair.pin_origin +
        ", expected=" +
        pair.expected_source_sha256 +
        ")",
        remediation: "Pin a full 64-char lowercase SHA-256 source digest in the mirror header, release manifest, or MARS ledger.",
      })
    } else if pair.source_sha256 != pair.expected_source_sha256 {
      findings.push({
        id: "WD-DRIFT-001",
        category: "formal-mirror-drift",
        severity: Severity::High,
        title: "Formal proof mirror SHA-256 content-digest drift detected",
        evidence: pair.source_path +
        " actual=" +
        slice_ascii(pair.source_sha256, 0, 12) +
        " != pinned=" +
        slice_ascii(pair.expected_source_sha256, 0, 12) +
        " (mirror=" +
        pair.mirror_path +
        ", origin=" +
        pair.pin_origin +
        ")",
        remediation: "Regenerate proof mirrors (./scripts/gen-crypto-mirrors.sh), re-run moon prove / formal verify, and update pinned SHA-256 digests.",
      })
    }
  }
  findings
}

///| Count how many mirror pairs pass exact 64-hex SHA-256 content-digest parity.
pub fn count_verified_mirror_digests(pairs : Array[MirrorDigestPair]) -> Int {
  let mut ok = 0
  for pair in pairs {
    if pair.mirror_exists &&
      is_exact_sha256_lower_hex(pair.source_sha256) &&
      is_exact_sha256_lower_hex(pair.expected_source_sha256) &&
      pair.source_sha256 == pair.expected_source_sha256 {
      ok = ok + 1
    }
  }
  ok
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

///| Host scratch policy: `SELUNE_WARDEN_SCRATCH_DIR` (when set and non-empty)
/// or the default `/mnt/ai-scratch`. Returns `(path, configured, error)`.
/// A configured override must be absolute; otherwise `error` is non-empty.
pub fn resolve_scratch_dir(env_value : String?) -> (String, Bool, String) {
  match env_value {
    Some(p) if p != "" =>
      if p.has_prefix("/") {
        (p, true, "")
      } else {
        (
          p,
          true,
          "SELUNE_WARDEN_SCRATCH_DIR=" + p + " is not an absolute path",
        )
      }
    _ => ("/mnt/ai-scratch", false, "")
  }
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
      evidence: "The current user’s disk-governor/STOP flag is set. Halt heavy builds and worktree creation immediately.",
      remediation: "Free disk space on root btrfs filesystem and wait for disk-governor to clear STOP before continuing.",
    })
  }
  if host.scratch_probe_error != "" {
    findings.push({
      id: "WD-HOST-SCRATCH",
      category: "host-safety",
      severity: Severity::High,
      title: "RAM scratch " + host.scratch_path + " could not be measured",
      evidence: host.scratch_probe_error +
      " (device " +
      host.scratch_device +
      "); usage is unknown, not 0%",
      remediation: "Set SELUNE_WARDEN_SCRATCH_DIR to an existing absolute path on the host's RAM scratch, or unset it to use /mnt/ai-scratch.",
    })
  } else if host.scratch_used_pct >= cfg.max_scratch_pct {
    findings.push({
      id: "WD-HOST-SCRATCH",
      category: "host-safety",
      severity: Severity::High,
      title: "RAM scratch " + host.scratch_path + " at or above safety cap",
      evidence: host.scratch_path +
      " (device " +
      host.scratch_device +
      ") used=" +
      host.scratch_used_pct.to_string() +
      "% (limit=" +
      cfg.max_scratch_pct.to_string() +
      "%)",
      remediation: "Delete completed temporary cell targets under " +
      host.scratch_path +
      " using literal paths.",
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
fn bytes_array_to_string(arr : Array[Byte]) -> String {
  let exact = FixedArray::make(arr.length(), b'\x00')
  for i = 0; i < arr.length(); i = i + 1 {
    exact[i] = arr[i]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn skip_json_ws(raw : FixedArray[Byte], start : Int) -> Int {
  let mut i = start
  while i < raw.length() &&
        (
          raw[i] == b' ' ||
          raw[i] == b'\t' ||
          raw[i] == b'\r' ||
          raw[i] == b'\n'
        ) {
    i = i + 1
  }
  i
}

///|
fn parse_json_string_at(
  raw : FixedArray[Byte],
  quote_pos : Int,
) -> (String, Int)? {
  let len = raw.length()
  if quote_pos >= len || raw[quote_pos] != b'"' {
    return None
  }
  let out : Array[Byte] = []
  let mut i = quote_pos + 1
  while i < len {
    let b = raw[i]
    if b == b'\\' {
      if i + 1 >= len {
        return None
      }
      let next_b = raw[i + 1]
      match next_b {
        b'"' => out.push(b'"')
        b'\\' => out.push(b'\\')
        b'/' => out.push(b'/')
        b'n' => out.push(b'\n')
        b'r' => out.push(b'\r')
        b't' => out.push(b'\t')
        _ => out.push(next_b)
      }
      i = i + 2
    } else if b == b'"' {
      return Some((bytes_array_to_string(out), i + 1))
    } else if b.to_int() < 32 {
      return None
    } else {
      out.push(b)
      i = i + 1
    }
  }
  None
}

///|
fn skip_json_value(raw : FixedArray[Byte], start : Int) -> Int {
  let len = raw.length()
  let mut i = skip_json_ws(raw, start)
  if i >= len {
    return -1
  }
  let b = raw[i]
  if b == b'"' {
    match parse_json_string_at(raw, i) {
      None => -1
      Some((_, next_i)) => next_i
    }
  } else if b == b'{' || b == b'[' {
    let stack : Array[Byte] = [b]
    i = i + 1
    let mut in_str = false
    let mut esc = false
    while i < len && stack.length() > 0 {
      let c = raw[i]
      if in_str {
        if esc {
          esc = false
        } else if c == b'\\' {
          esc = true
        } else if c == b'"' {
          in_str = false
        } else if c.to_int() < 32 {
          return -1
        }
      } else if c == b'"' {
        in_str = true
      } else if c == b'{' || c == b'[' {
        stack.push(c)
      } else if c == b'}' {
        if stack.length() == 0 || stack[stack.length() - 1] != b'{' {
          return -1
        }
        let _ = stack.pop()
      } else if c == b']' {
        if stack.length() == 0 || stack[stack.length() - 1] != b'[' {
          return -1
        }
        let _ = stack.pop()
      }
      i = i + 1
    }
    if in_str || stack.length() != 0 {
      -1
    } else {
      i
    }
  } else {
    let val_start = i
    while i < len &&
          raw[i] != b',' &&
          raw[i] != b'}' &&
          raw[i] != b']' &&
          raw[i] != b' ' &&
          raw[i] != b'\t' &&
          raw[i] != b'\r' &&
          raw[i] != b'\n' {
      i = i + 1
    }
    if i == val_start { -1 } else { i }
  }
}

///| Parse top-level `"gates": [ { "id": "..." }, ... ]` from a validated JSON object.
/// Returns `(true, ids)` on clean structural parse, or `(false, [])` if missing/malformed.
fn extract_gates_array_ids(json_content : String) -> (Bool, Array[String]) {
  let raw = to_fixed_bytes(json_content)
  let len = raw.length()
  let mut i = skip_json_ws(raw, 0)
  if i >= len || raw[i] != b'{' {
    return (false, [])
  }
  i = i + 1
  while i < len {
    i = skip_json_ws(raw, i)
    if i >= len || raw[i] == b'}' {
      break
    }
    match parse_json_string_at(raw, i) {
      None => return (false, [])
      Some((key, after_key)) => {
        i = skip_json_ws(raw, after_key)
        if i >= len || raw[i] != b':' {
          return (false, [])
        }
        i = skip_json_ws(raw, i + 1)
        if key == "gates" {
          if i >= len || raw[i] != b'[' {
            return (false, [])
          }
          i = i + 1
          let ids : Array[String] = []
          while i < len {
            i = skip_json_ws(raw, i)
            if i >= len {
              return (false, [])
            }
            if raw[i] == b']' {
              return (true, ids)
            }
            if raw[i] != b'{' {
              return (false, [])
            }
            i = i + 1
            let mut saw_id = false
            while i < len {
              i = skip_json_ws(raw, i)
              if i >= len {
                return (false, [])
              }
              if raw[i] == b'}' {
                i = i + 1
                break
              }
              match parse_json_string_at(raw, i) {
                None => return (false, [])
                Some((mkey, after_mkey)) => {
                  i = skip_json_ws(raw, after_mkey)
                  if i >= len || raw[i] != b':' {
                    return (false, [])
                  }
                  i = skip_json_ws(raw, i + 1)
                  if mkey == "id" {
                    match parse_json_string_at(raw, i) {
                      None => return (false, [])
                      Some((id_val, after_id)) => {
                        ids.push(id_val)
                        saw_id = true
                        i = after_id
                      }
                    }
                  } else {
                    let next_v = skip_json_value(raw, i)
                    if next_v < 0 {
                      return (false, [])
                    }
                    i = next_v
                  }
                  i = skip_json_ws(raw, i)
                  if i < len && raw[i] == b',' {
                    i = i + 1
                  } else if i < len && raw[i] != b'}' {
                    return (false, [])
                  }
                }
              }
            }
            if !saw_id {
              ids.push("")
            }
            i = skip_json_ws(raw, i)
            if i < len && raw[i] == b',' {
              i = i + 1
            } else if i < len && raw[i] != b']' {
              return (false, [])
            }
          }
          return (false, [])
        } else {
          let next_v = skip_json_value(raw, i)
          if next_v < 0 {
            return (false, [])
          }
          i = next_v
          i = skip_json_ws(raw, i)
          if i < len && raw[i] == b',' {
            i = i + 1
          } else if i < len && raw[i] != b'}' {
            return (false, [])
          }
        }
      }
    }
  }
  (false, [])
}

///| 6. Permanent 36-gate cryptographic assurance checklist integrity check (CAG-01..CAG-36).
/// Validates JSON object structure, top-level `"gates"` array schema, and exact unique
/// `CAG-01..CAG-36` ID set (rejecting malformed JSON, duplicates, unknown IDs, and omissions).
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
  if !is_valid_json_object(json_content) {
    findings.push({
      id: "WD-CAG-003",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "Cryptographic hard-gate checklist JSON is malformed",
      evidence: "docs/crypto-assurance/crypto-hard-gate-checklist.json failed structural JSON object validation.",
      remediation: "Fix JSON syntax in docs/crypto-assurance/crypto-hard-gate-checklist.json so it parses cleanly with all 36 unique CAG-01..CAG-36 gates.",
    })
    return findings
  }
  let (gates_ok, extracted_ids) = extract_gates_array_ids(json_content)
  if !gates_ok {
    findings.push({
      id: "WD-CAG-003",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "Cryptographic hard-gate checklist lacks valid top-level gates array",
      evidence: "docs/crypto-assurance/crypto-hard-gate-checklist.json has missing or malformed top-level \"gates\" array.",
      remediation: "Ensure docs/crypto-assurance/crypto-hard-gate-checklist.json defines a top-level \"gates\" array containing exact unique CAG-01..CAG-36 objects.",
    })
    return findings
  }

  let canonical : Map[String, Bool] = Map([])
  for n = 1; n <= 36; n = n + 1 {
    canonical[two_digit_cag(n)] = true
  }
  let counts : Map[String, Int] = Map([])
  let duplicates : Array[String] = []
  let unexpected : Array[String] = []
  for gid in extracted_ids {
    match counts.get(gid) {
      None => counts[gid] = 1
      Some(c) => {
        counts[gid] = c + 1
        if c == 1 {
          duplicates.push(gid)
        }
      }
    }
    match canonical.get(gid) {
      None => unexpected.push(gid)
      Some(_) => ()
    }
  }
  let missing : Array[String] = []
  let mut present = 0
  for n = 1; n <= 36; n = n + 1 {
    let gid = two_digit_cag(n)
    match counts.get(gid) {
      Some(_) => present = present + 1
      None => missing.push(gid)
    }
  }
  if present < 36 ||
    duplicates.length() > 0 ||
    unexpected.length() > 0 ||
    extracted_ids.length() != 36 {
    let sb = StringBuilder()
    sb.write_string("docs/crypto-assurance/crypto-hard-gate-checklist.json contains ")
    sb.write_string(present.to_string())
    sb.write_string("/36 unique canonical gates (total=")
    sb.write_string(extracted_ids.length().to_string())
    sb.write_string(")")
    if missing.length() > 0 {
      sb.write_string("; missing: ")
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
    }
    if duplicates.length() > 0 {
      sb.write_string("; duplicate: ")
      let lim = if duplicates.length() > 8 { 8 } else { duplicates.length() }
      for i = 0; i < lim; i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        sb.write_string(duplicates[i])
      }
    }
    if unexpected.length() > 0 {
      sb.write_string("; unexpected: ")
      let lim = if unexpected.length() > 8 { 8 } else { unexpected.length() }
      for i = 0; i < lim; i = i + 1 {
        if i > 0 {
          sb.write_string(", ")
        }
        let u = if unexpected[i] == "" { "<missing-id>" } else { unexpected[i] }
        sb.write_string(u)
      }
    }
    findings.push({
      id: "WD-CAG-003",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "Cryptographic hard-gate checklist invalid (requires exact 36 unique CAG-01..CAG-36 gates)",
      evidence: sb.to_string(),
      remediation: "Restore exact 36 unique CAG-01..CAG-36 gates in docs/crypto-assurance/crypto-hard-gate-checklist.json and verify 1:1 parity with CRYPTO-AUDIT-CHECKLIST.md.",
    })
  }
  findings
}

///| Count how many unique canonical CAG-01..CAG-36 IDs are present in the checklist JSON
/// (schema identifier presence count ONLY — NOT proof closure status).
pub fn count_checklist_valid_ids(json_content : String) -> Int {
  if !is_valid_json_object(json_content) {
    return 0
  }
  let (ok, ids) = extract_gates_array_ids(json_content)
  if !ok {
    return 0
  }
  let canonical : Map[String, Bool] = Map([])
  for n = 1; n <= 36; n = n + 1 {
    canonical[two_digit_cag(n)] = true
  }
  let seen : Map[String, Bool] = Map([])
  let mut count = 0
  for gid in ids {
    match (canonical.get(gid), seen.get(gid)) {
      (Some(true), None) => {
        seen[gid] = true
        count = count + 1
      }
      _ => ()
    }
  }
  count
}

///| Parse a JSON array of strings starting at `[` and return `(strings, next_index)`.
fn parse_json_string_array_at(
  raw : FixedArray[Byte],
  bracket_pos : Int,
) -> (Array[String], Int)? {
  let len = raw.length()
  if bracket_pos >= len || raw[bracket_pos] != b'[' {
    return None
  }
  let out : Array[String] = []
  let mut i = bracket_pos + 1
  while i < len {
    i = skip_json_ws(raw, i)
    if i >= len {
      return None
    }
    if raw[i] == b']' {
      return Some((out, i + 1))
    }
    match parse_json_string_at(raw, i) {
      None => return None
      Some((s, next_i)) => {
        out.push(s)
        i = skip_json_ws(raw, next_i)
        if i < len && raw[i] == b',' {
          i = i + 1
        } else if i >= len || raw[i] != b']' {
          return None
        }
      }
    }
  }
  None
}

///| Strip `#fragment` or `:line` suffixes from an evidence/receipt path reference.
fn strip_evidence_loc_suffix(p : String) -> String {
  let no_frag = strip_fragment(p)
  let raw = @utf8.encode(no_frag)
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b':' && i + 1 < raw.length() && is_ascii_digit(raw[i + 1]) {
      return slice_ascii(no_frag, 0, i)
    }
  }
  no_frag
}

///| Return true if a path from `silverfire_evidence_paths` refers to a receipt/JSON artifact.
fn is_receipt_like_evidence_path(p : String) -> Bool {
  let clean = normalize_rel_path(strip_evidence_loc_suffix(p))
  clean.has_suffix(".json") || clean.contains("/receipts/")
}

///| Extract every receipt reference from `silverfire_evidence_paths` (JSON/receipt paths)
/// and `receipt_paths` (all entries) across all gates in `crypto-hard-gate-checklist.json`.
pub fn extract_checklist_receipt_refs(
  json_content : String,
) -> Array[ChecklistReceiptRef] {
  let refs : Array[ChecklistReceiptRef] = []
  let raw = to_fixed_bytes(json_content)
  let len = raw.length()
  let mut i = skip_json_ws(raw, 0)
  if i >= len || raw[i] != b'{' {
    return refs
  }
  i = i + 1
  while i < len {
    i = skip_json_ws(raw, i)
    if i >= len || raw[i] == b'}' {
      break
    }
    match parse_json_string_at(raw, i) {
      None => return refs
      Some((key, after_key)) => {
        i = skip_json_ws(raw, after_key)
        if i >= len || raw[i] != b':' {
          return refs
        }
        i = skip_json_ws(raw, i + 1)
        if key == "gates" {
          if i >= len || raw[i] != b'[' {
            return refs
          }
          i = i + 1
          while i < len {
            i = skip_json_ws(raw, i)
            if i >= len || raw[i] == b']' {
              break
            }
            if raw[i] != b'{' {
              return refs
            }
            i = i + 1
            let mut gid = ""
            let ev_paths : Array[String] = []
            let rcpt_paths : Array[String] = []
            while i < len {
              i = skip_json_ws(raw, i)
              if i >= len {
                return refs
              }
              if raw[i] == b'}' {
                i = i + 1
                break
              }
              match parse_json_string_at(raw, i) {
                None => return refs
                Some((mkey, after_mkey)) => {
                  i = skip_json_ws(raw, after_mkey)
                  if i >= len || raw[i] != b':' {
                    return refs
                  }
                  i = skip_json_ws(raw, i + 1)
                  if mkey == "id" {
                    match parse_json_string_at(raw, i) {
                      None => return refs
                      Some((v, next_i)) => {
                        gid = v
                        i = next_i
                      }
                    }
                  } else if mkey == "silverfire_evidence_paths" {
                    match parse_json_string_array_at(raw, i) {
                      None => {
                        let nv = skip_json_value(raw, i)
                        if nv < 0 {
                          return refs
                        }
                        i = nv
                      }
                      Some((arr, next_i)) => {
                        for p in arr {
                          if is_receipt_like_evidence_path(p) {
                            ev_paths.push(
                              normalize_rel_path(strip_evidence_loc_suffix(p)),
                            )
                          }
                        }
                        i = next_i
                      }
                    }
                  } else if mkey == "receipt_paths" {
                    match parse_json_string_array_at(raw, i) {
                      None => {
                        let nv = skip_json_value(raw, i)
                        if nv < 0 {
                          return refs
                        }
                        i = nv
                      }
                      Some((arr, next_i)) => {
                        for p in arr {
                          let clean = normalize_rel_path(
                            strip_evidence_loc_suffix(p),
                          )
                          if clean != "" {
                            rcpt_paths.push(clean)
                          }
                        }
                        i = next_i
                      }
                    }
                  } else {
                    let nv = skip_json_value(raw, i)
                    if nv < 0 {
                      return refs
                    }
                    i = nv
                  }
                  i = skip_json_ws(raw, i)
                  if i < len && raw[i] == b',' {
                    i = i + 1
                  }
                }
              }
            }
            let gate_label = if gid == "" { "<unknown-gate>" } else { gid }
            let seen_in_gate : Map[String, Bool] = Map([])
            for p in rcpt_paths {
              match seen_in_gate.get(p) {
                None => {
                  seen_in_gate[p] = true
                  refs.push({
                    gate_id: gate_label,
                    path: p,
                    from_receipt_paths: true,
                  })
                }
                Some(_) => ()
              }
            }
            for p in ev_paths {
              match seen_in_gate.get(p) {
                None => {
                  seen_in_gate[p] = true
                  refs.push({
                    gate_id: gate_label,
                    path: p,
                    from_receipt_paths: false,
                  })
                }
                Some(_) => ()
              }
            }
            i = skip_json_ws(raw, i)
            if i < len && raw[i] == b',' {
              i = i + 1
            }
          }
          return refs
        } else {
          let nv = skip_json_value(raw, i)
          if nv < 0 {
            return refs
          }
          i = nv
          i = skip_json_ws(raw, i)
          if i < len && raw[i] == b',' {
            i = i + 1
          }
        }
      }
    }
  }
  refs
}

///| Validate non-empty JSON object or JSON array document.
pub fn is_valid_json_document(content : String) -> Bool {
  let trimmed = trim_ascii(content)
  let raw = @utf8.encode(trimmed)
  let len = raw.length()
  if len < 2 {
    return false
  }
  if raw[0] == b'{' {
    return is_valid_json_object(trimmed)
  }
  if raw[0] != b'[' || raw[len - 1] != b']' {
    return false
  }
  let stack : Array[Byte] = []
  let mut in_string = false
  let mut escaped = false
  let mut root_closed = false
  for i = 0; i < len; i = i + 1 {
    let b = raw[i]
    if root_closed {
      if b != b' ' && b != b'\t' && b != b'\r' && b != b'\n' {
        return false
      }
      continue
    }
    if in_string {
      if escaped {
        escaped = false
      } else if b == b'\\' {
        escaped = true
      } else if b == b'"' {
        in_string = false
      } else if b.to_int() < 32 {
        return false
      }
    } else if b == b'"' {
      in_string = true
    } else if b == b'{' || b == b'[' {
      stack.push(b)
    } else if b == b'}' {
      if stack.length() == 0 || stack[stack.length() - 1] != b'{' {
        return false
      }
      let _ = stack.pop()
    } else if b == b']' {
      if stack.length() == 0 || stack[stack.length() - 1] != b'[' {
        return false
      }
      let _ = stack.pop()
      if stack.length() == 0 {
        root_closed = true
      }
    }
  }
  !in_string && !escaped && stack.length() == 0 && root_closed
}

///| 6b. Receipt-presence gate (`WD-CAG-005`, HIGH, `C7`):
/// Verify that every receipt path referenced in `docs/crypto-assurance/crypto-hard-gate-checklist.json`
/// (`silverfire_evidence_paths` JSON/receipt paths and `receipt_paths`) exists on disk and is
/// valid non-empty JSON. Removing or corrupting any cited receipt raises HIGH `WD-CAG-005`.
pub fn check_checklist_receipt_presence(
  refs : Array[ChecklistReceiptRef],
  receipt_files : Map[String, ReceiptEntry],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let reported : Map[String, Bool] = Map([])
  for r in refs {
    let norm = normalize_rel_path(r.path)
    let dedup_key = r.gate_id + "|" + norm
    match reported.get(dedup_key) {
      Some(true) => continue
      _ => reported[dedup_key] = true
    }
    match receipt_files.get(norm) {
      None =>
        findings.push({
          id: "WD-CAG-005",
          category: "crypto-checklist",
          severity: Severity::High,
          title: "Receipt cited by crypto hard-gate checklist is missing on disk",
          evidence: r.gate_id + ": " + norm + " does not exist on disk",
          remediation: "Restore or regenerate the missing receipt file cited in docs/crypto-assurance/crypto-hard-gate-checklist.json.",
        })
      Some(entry) =>
        if !entry.exists {
          findings.push({
            id: "WD-CAG-005",
            category: "crypto-checklist",
            severity: Severity::High,
            title: "Receipt cited by crypto hard-gate checklist is missing on disk",
            evidence: r.gate_id + ": " + norm + " does not exist on disk",
            remediation: "Restore or regenerate the missing receipt file cited in docs/crypto-assurance/crypto-hard-gate-checklist.json.",
          })
        } else if trim_ascii(entry.content) == "" {
          findings.push({
            id: "WD-CAG-005",
            category: "crypto-checklist",
            severity: Severity::High,
            title: "Receipt cited by crypto hard-gate checklist is empty",
            evidence: r.gate_id + ": " + norm + " is empty",
            remediation: "Regenerate the cited receipt with valid structured JSON evidence.",
          })
        } else if !is_valid_json_document(entry.content) {
          findings.push({
            id: "WD-CAG-005",
            category: "crypto-checklist",
            severity: Severity::High,
            title: "Receipt cited by crypto hard-gate checklist is not valid JSON",
            evidence: r.gate_id + ": " + norm + " is not a valid non-empty JSON document",
            remediation: "Fix or regenerate the cited receipt so it parses cleanly as non-empty JSON.",
          })
        }
    }
  }
  findings
}

///| Count `(verified_distinct, total_distinct)` receipt files cited in the crypto checklist.
pub fn count_verified_checklist_receipts(
  refs : Array[ChecklistReceiptRef],
  receipt_files : Map[String, ReceiptEntry],
) -> (Int, Int) {
  let seen : Map[String, Bool] = Map([])
  let mut total = 0
  let mut verified = 0
  for r in refs {
    let norm = normalize_rel_path(r.path)
    match seen.get(norm) {
      Some(true) => continue
      _ => {
        seen[norm] = true
        total = total + 1
        match receipt_files.get(norm) {
          Some(entry) =>
            if entry.exists &&
              trim_ascii(entry.content) != "" &&
              is_valid_json_document(entry.content) {
              verified = verified + 1
            }
          None => ()
        }
      }
    }
  }
  (verified, total)
}

///| Return true if a finding belongs to the `--scope crypto` gate (core attribution/catalog/MARS/receipt/mirror + crypto CAG/ABI).
pub fn is_crypto_scope_finding(f : Finding) -> Bool {
  f.category == "ai-attribution" ||
  f.category == "mars-code-pin" ||
  f.category == "mars-vacuity" ||
  f.category == "formal-mirror-drift" ||
  f.category == "crypto-checklist" ||
  f.category == "crypto-api-safety" ||
  f.category == "crypto-negative-api" ||
  f.category == "crypto-error-discard" ||
  f.category == "crypto-arena-hygiene" ||
  f.category == "crypto-ct-hygiene" ||
  f.category == "crypto-manifest" ||
  f.category == "quint-controls" ||
  f.category == "benchmark-provenance" ||
  f.category == "permanent-boundary" ||
  f.category == "receipt-integrity" ||
  f.category == "abi-parity" ||
  f.id.has_prefix("WD-ATTR-") ||
  f.id == "WD-CAT-001" ||
  f.id == "WD-STALE-001" ||
  f.id.has_prefix("WD-MARS-") ||
  f.id.has_prefix("WD-DRIFT-") ||
  f.id.has_prefix("WD-CAG-") ||
  f.id.has_prefix("WD-API-") ||
  f.id.has_prefix("WD-ERR-") ||
  f.id.has_prefix("WD-ARENA-") ||
  f.id.has_prefix("WD-MANIFEST-") ||
  f.id.has_prefix("WD-QUINT-") ||
  f.id.has_prefix("WD-BENCH-") ||
  f.id.has_prefix("WD-BOUNDARY-") ||
  f.id.has_prefix("WD-RCPT-") ||
  f.id.has_prefix("WD-ABI-") ||
  f.id == "WD-COLLECT-001" ||
  f.id == "WD-COLLECT-002"
}

///| Findings that only apply to the Selune product tree itself: SeluneCraft QA,
/// the Quint v0.3.2 receipt, graphify/KG and Diataxis docs, the Silverfire and
/// crypto product checklist (CAG, API, ERR, ARENA, MANIFEST, ABI), benchmark
/// provenance and zero-Python. `--scope project` drops exactly these; host
/// safety, attribution, MARS pins/vacuity and every other check stay.
pub fn is_selune_product_finding(f : Finding) -> Bool {
  f.category == "selunecraft-qa" ||
  f.category == "quint-controls" ||
  f.category == "graph-ontology-integrity" ||
  f.category == "doc-integrity" ||
  f.category == "crypto-checklist" ||
  f.category == "crypto-api-safety" ||
  f.category == "crypto-negative-api" ||
  f.category == "crypto-error-discard" ||
  f.category == "crypto-arena-hygiene" ||
  f.category == "crypto-ct-hygiene" ||
  f.category == "crypto-manifest" ||
  f.category == "abi-parity" ||
  f.category == "benchmark-provenance" ||
  f.category == "zero-python" ||
  f.id.has_prefix("WD-SCQA-") ||
  f.id.has_prefix("WD-QUINT-") ||
  f.id.has_prefix("WD-KG-") ||
  f.id.has_prefix("WD-DOC-") ||
  f.id.has_prefix("WD-CAG-") ||
  f.id.has_prefix("WD-API-") ||
  f.id.has_prefix("WD-ERR-") ||
  f.id.has_prefix("WD-ARENA-") ||
  f.id.has_prefix("WD-MANIFEST-") ||
  f.id.has_prefix("WD-ABI-") ||
  f.id.has_prefix("WD-BENCH-") ||
  f.id.has_prefix("WD-PY-")
}

///| Filter findings by scope (`"all"` returns all findings; `"crypto"` keeps
/// crypto/MARS/receipt checks; `"project"` drops only Selune-product checks,
/// see `is_selune_product_finding`). `"project"` is opt-in only: the CLI never
/// selects it on its own and refuses it on the Selune tree.
pub fn filter_findings_by_scope(
  findings : Array[Finding],
  scope : String,
) -> Array[Finding] {
  if scope == "project" {
    return findings.filter(fn(f) { !is_selune_product_finding(f) })
  }
  if scope != "crypto" {
    return findings
  }
  let out : Array[Finding] = []
  for f in findings {
    if is_crypto_scope_finding(f) {
      out.push(f)
    }
  }
  out
}

///| Strip MoonBit comments and string/char literal bodies from a single line
/// so brace tracking and API-safety token scans ignore comments and literals.
fn strip_mbt_literals_and_comments(line : String) -> String {
  let trimmed = trim_ascii(line)
  if trimmed.has_prefix("#|") || trimmed.has_prefix("$|") {
    return ""
  }
  let raw = @utf8.encode(line)
  let len = raw.length()
  let out : Array[Byte] = []
  let mut i = 0
  let mut in_str = false
  let mut in_chr = false
  let mut escaped = false
  while i < len {
    let b = raw[i]
    if in_str {
      if escaped {
        escaped = false
      } else if b == b'\\' {
        escaped = true
      } else if b == b'"' {
        in_str = false
      }
      out.push(b' ')
      i = i + 1
    } else if in_chr {
      if escaped {
        escaped = false
      } else if b == b'\\' {
        escaped = true
      } else if b == b'\'' {
        in_chr = false
      }
      out.push(b' ')
      i = i + 1
    } else {
      if b == b'/' && i + 1 < len && raw[i + 1] == b'/' {
        break
      }
      if b == b'"' {
        in_str = true
        out.push(b' ')
        i = i + 1
      } else if b == b'\'' {
        in_chr = true
        out.push(b' ')
        i = i + 1
      } else {
        out.push(b)
        i = i + 1
      }
    }
  }
  let exact = FixedArray::make(out.length(), b'\x00')
  for k = 0; k < out.length(); k = k + 1 {
    exact[k] = out[k]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn compact_ascii_ws(s : String) -> String {
  let raw = @utf8.encode(s)
  let out : Array[Byte] = []
  for i = 0; i < raw.length(); i = i + 1 {
    let b = raw[i]
    if b != b' ' && b != b'\t' && b != b'\r' && b != b'\n' {
      out.push(b)
    }
  }
  let exact = FixedArray::make(out.length(), b'\x00')
  for i = 0; i < out.length(); i = i + 1 {
    exact[i] = out[i]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn params_have_numeric_limb_fixed_array(param_text : String) -> Bool {
  let c = compact_ascii_ws(param_text)
  c.contains("FixedArray[UInt64]") ||
  c.contains("FixedArray[Int64]") ||
  c.contains("FixedArray[UInt]") ||
  c.contains("FixedArray[UInt32]") ||
  c.contains("FixedArray[Int]") ||
  c.contains("FixedArray[Int32]")
}

///| 7. SIM-5 (`WD-CAG-004`, HIGH): Static check on `libs/crypto_*/*.mbt` (non-test)
/// flagging transparent `pub type ... = FixedArray[...]` aliases and `pub fn`
/// entrypoints exposing unchecked raw `FixedArray` parameters or raw `.unsafe_get`/`.unsafe_set`.
pub fn check_crypto_unsafe_api(
  path : String,
  content : String,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  if !norm.has_prefix("libs/crypto_") ||
    !norm.has_suffix(".mbt") ||
    norm.has_suffix("_test.mbt") ||
    norm.has_suffix("_wbtest.mbt") ||
    path_contains_ignored_segment(norm) {
    return []
  }
  let lines = split_lines(content)
  let violations : Array[String] = []

  let mut brace_depth = 0
  let mut in_pub_fn = false
  let mut in_sig = false
  let mut in_params = false
  let mut params_done = false
  let mut bracket_depth = 0
  let mut paren_depth = 0
  let mut fn_start_line = 0
  let mut fn_name_bytes : Array[Byte] = []
  let mut param_bytes : Array[Byte] = []
  let mut body_has_unsafe = false
  let mut body_has_len_check = false

  fn evaluate_pub_fn(
    start_line : Int,
    fn_name_raw : String,
    param_text : String,
    has_unsafe : Bool,
    has_len : Bool,
    out : Array[String],
  ) -> Unit {
    let fn_name = trim_ascii(fn_name_raw)
    let param_has_fa = code_has_word(param_text, "FixedArray")
    let param_has_limb_fa = params_have_numeric_limb_fixed_array(param_text)
    let param_has_raw_buf = param_has_fa ||
      code_has_word(param_text, "Bytes") ||
      code_has_word(param_text, "Array") ||
      code_has_word(param_text, "ArrayView")
    let label = if fn_name == "" { "<anonymous>" } else { fn_name }
    if fn_name.contains("unsafe_get") || fn_name.contains("unsafe_set") {
      out.push(
        "line " +
        start_line.to_string() +
        " (`" +
        label +
        "`): exposes raw unsafe_get/unsafe_set pub fn entrypoint",
      )
    } else if param_has_fa && has_unsafe {
      out.push(
        "line " +
        start_line.to_string() +
        " (`" +
        label +
        "`): pub fn accepts raw FixedArray parameter and invokes .unsafe_get/.unsafe_set",
      )
    } else if param_has_limb_fa && !has_len {
      out.push(
        "line " +
        start_line.to_string() +
        " (`" +
        label +
        "`): pub fn accepts raw FixedArray limb parameter without length validation or opaque wrapper",
      )
    } else if param_has_raw_buf && has_unsafe && !has_len {
      out.push(
        "line " +
        start_line.to_string() +
        " (`" +
        label +
        "`): pub fn invokes .unsafe_get/.unsafe_set on raw buffer parameter without bounds check",
      )
    }
  }

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line_no = idx + 1
    let code = strip_mbt_literals_and_comments(lines[idx])
    let trimmed = trim_ascii(code)
    if trimmed == "" {
      continue
    }

    if !in_pub_fn && brace_depth == 0 {
      if (
          trimmed.has_prefix("pub type ") ||
          trimmed.has_prefix("pub(all) type ") ||
          trimmed.has_prefix("pub typealias ") ||
          trimmed.has_prefix("pub(all) typealias ")
        ) &&
        code_has_word(trimmed, "FixedArray") {
        violations.push(
          "line " +
          line_no.to_string() +
          ": transparent public FixedArray type alias without opaque wrapper",
        )
      }
      if trimmed.has_prefix("pub fn ") || trimmed.has_prefix("pub fn[") {
        in_pub_fn = true
        in_sig = true
        in_params = false
        params_done = false
        bracket_depth = 0
        paren_depth = 0
        fn_start_line = line_no
        fn_name_bytes = []
        param_bytes = []
        body_has_unsafe = false
        body_has_len_check = false
        // Start parsing right after "pub fn"
        let after_kw = slice_bytes_from(trimmed, 6)
        let ab = @utf8.encode(after_kw)
        let mut body_start = -1
        for k = 0; k < ab.length(); k = k + 1 {
          let ch = ab[k]
          if !in_params && !params_done {
            if ch == b'[' {
              bracket_depth = bracket_depth + 1
            } else if ch == b']' && bracket_depth > 0 {
              bracket_depth = bracket_depth - 1
            } else if ch == b'(' && bracket_depth == 0 {
              in_params = true
              paren_depth = 1
            } else if bracket_depth == 0 {
              fn_name_bytes.push(ch)
            }
          } else if in_params {
            if ch == b'(' {
              paren_depth = paren_depth + 1
              param_bytes.push(b'(')
            } else if ch == b')' {
              paren_depth = paren_depth - 1
              if paren_depth == 0 {
                in_params = false
                params_done = true
              } else {
                param_bytes.push(b')')
              }
            } else {
              param_bytes.push(ch)
            }
          } else if ch == b'{' {
            in_sig = false
            brace_depth = 1
            body_start = k + 1
            break
          }
        }
        if !in_sig && body_start >= 0 {
          let rest = slice_bytes_from(after_kw, body_start)
          if code_has_word(rest, "unsafe_get") ||
            code_has_word(rest, "unsafe_set") {
            body_has_unsafe = true
          }
          if rest.contains(".length()") {
            body_has_len_check = true
          }
          let rb = @utf8.encode(rest)
          for k = 0; k < rb.length(); k = k + 1 {
            if rb[k] == b'{' {
              brace_depth = brace_depth + 1
            } else if rb[k] == b'}' {
              brace_depth = brace_depth - 1
              if brace_depth <= 0 {
                brace_depth = 0
                evaluate_pub_fn(
                  fn_start_line,
                  bytes_array_to_string(fn_name_bytes),
                  bytes_array_to_string(param_bytes),
                  body_has_unsafe,
                  body_has_len_check,
                  violations,
                )
                in_pub_fn = false
                break
              }
            }
          }
        }
        continue
      }
    }

    if in_pub_fn && in_sig {
      let cb = @utf8.encode(code)
      let mut body_start = -1
      for k = 0; k < cb.length(); k = k + 1 {
        let ch = cb[k]
        if !in_params && !params_done {
          if ch == b'[' {
            bracket_depth = bracket_depth + 1
          } else if ch == b']' && bracket_depth > 0 {
            bracket_depth = bracket_depth - 1
          } else if ch == b'(' && bracket_depth == 0 {
            in_params = true
            paren_depth = 1
          } else if bracket_depth == 0 {
            fn_name_bytes.push(ch)
          }
        } else if in_params {
          if ch == b'(' {
            paren_depth = paren_depth + 1
            param_bytes.push(b'(')
          } else if ch == b')' {
            paren_depth = paren_depth - 1
            if paren_depth == 0 {
              in_params = false
              params_done = true
            } else {
              param_bytes.push(b')')
            }
          } else {
            param_bytes.push(ch)
          }
        } else if ch == b'{' {
          in_sig = false
          brace_depth = 1
          body_start = k + 1
          break
        }
      }
      if !in_sig && body_start >= 0 {
        let rest = slice_bytes_from(code, body_start)
        if code_has_word(rest, "unsafe_get") ||
          code_has_word(rest, "unsafe_set") {
          body_has_unsafe = true
        }
        if rest.contains(".length()") {
          body_has_len_check = true
        }
        let rb = @utf8.encode(rest)
        for k = 0; k < rb.length(); k = k + 1 {
          if rb[k] == b'{' {
            brace_depth = brace_depth + 1
          } else if rb[k] == b'}' {
            brace_depth = brace_depth - 1
            if brace_depth <= 0 {
              brace_depth = 0
              evaluate_pub_fn(
                fn_start_line,
                bytes_array_to_string(fn_name_bytes),
                bytes_array_to_string(param_bytes),
                body_has_unsafe,
                body_has_len_check,
                violations,
              )
              in_pub_fn = false
              break
            }
          }
        }
      }
    } else if in_pub_fn {
      if code_has_word(code, "unsafe_get") ||
        code_has_word(code, "unsafe_set") {
        body_has_unsafe = true
      }
      if code.contains(".length()") {
        body_has_len_check = true
      }
      let cb = @utf8.encode(code)
      for k = 0; k < cb.length(); k = k + 1 {
        if cb[k] == b'{' {
          brace_depth = brace_depth + 1
        } else if cb[k] == b'}' {
          brace_depth = brace_depth - 1
          if brace_depth <= 0 {
            brace_depth = 0
            evaluate_pub_fn(
              fn_start_line,
              bytes_array_to_string(fn_name_bytes),
              bytes_array_to_string(param_bytes),
              body_has_unsafe,
              body_has_len_check,
              violations,
            )
            in_pub_fn = false
            break
          }
        }
      }
    } else {
      let cb = @utf8.encode(code)
      for k = 0; k < cb.length(); k = k + 1 {
        if cb[k] == b'{' {
          brace_depth = brace_depth + 1
        } else if cb[k] == b'}' && brace_depth > 0 {
          brace_depth = brace_depth - 1
        }
      }
    }
  }

  if in_pub_fn && !in_sig {
    evaluate_pub_fn(
      fn_start_line,
      bytes_array_to_string(fn_name_bytes),
      bytes_array_to_string(param_bytes),
      body_has_unsafe,
      body_has_len_check,
      violations,
    )
  }

  if violations.length() == 0 {
    return []
  }
  let sb = StringBuilder()
  sb.write_string(norm)
  sb.write_string(": ")
  sb.write_string(violations.length().to_string())
  sb.write_string(" violation(s); first=")
  sb.write_string(violations[0])
  [
    {
      id: "WD-CAG-004",
      category: "crypto-api-safety",
      severity: Severity::High,
      title: "Unchecked raw FixedArray or .unsafe_get/.unsafe_set exposed in public crypto API",
      evidence: sb.to_string(),
      remediation: "Wrap fixed-size limb arrays in an opaque struct with priv fields (like Fe9/Fe9Table) and enforce bounds validation at every public entrypoint.",
    },
  ]
}

///| Match `openspec/changes/*/receipts/*.json` strictly (single change segment, single filename).
pub fn is_openspec_receipt_path(path : String) -> Bool {
  let norm = normalize_rel_path(path)
  let prefix = "openspec/changes/"
  if !norm.has_prefix(prefix) || !norm.has_suffix(".json") {
    return false
  }
  let rest = slice_bytes_from(norm, 17)
  let rb = @utf8.encode(rest)
  let mut first_slash = -1
  for i = 0; i < rb.length(); i = i + 1 {
    if rb[i] == b'/' {
      first_slash = i
      break
    }
  }
  if first_slash <= 0 {
    return false
  }
  let after_change = slice_bytes_from(rest, first_slash + 1)
  if !after_change.has_prefix("receipts/") {
    return false
  }
  let filename = slice_bytes_from(after_change, 9)
  let fb = @utf8.encode(filename)
  if fb.length() <= 5 {
    return false
  }
  for i = 0; i < fb.length(); i = i + 1 {
    if fb[i] == b'/' {
      return false
    }
  }
  true
}

///| Structural JSON object validator: non-empty, starts with `{`, ends with `}`,
/// balanced `{}`/`[]` nesting, properly terminated strings, and zero trailing tokens.
pub fn is_valid_json_object(content : String) -> Bool {
  let trimmed = trim_ascii(content)
  let raw = @utf8.encode(trimmed)
  let len = raw.length()
  if len < 2 || raw[0] != b'{' || raw[len - 1] != b'}' {
    return false
  }
  let stack : Array[Byte] = []
  let mut in_string = false
  let mut escaped = false
  let mut root_closed = false
  for i = 0; i < len; i = i + 1 {
    let b = raw[i]
    if root_closed {
      if b != b' ' && b != b'\t' && b != b'\r' && b != b'\n' {
        return false
      }
      continue
    }
    if in_string {
      if escaped {
        escaped = false
      } else if b == b'\\' {
        escaped = true
      } else if b == b'"' {
        in_string = false
      } else if b.to_int() < 32 {
        return false
      }
    } else if b == b'"' {
      in_string = true
    } else if b == b'{' || b == b'[' {
      stack.push(b)
    } else if b == b'}' {
      if stack.length() == 0 || stack[stack.length() - 1] != b'{' {
        return false
      }
      let _ = stack.pop()
      if stack.length() == 0 {
        root_closed = true
      }
    } else if b == b']' {
      if stack.length() == 0 || stack[stack.length() - 1] != b'[' {
        return false
      }
      let _ = stack.pop()
    }
  }
  !in_string && !escaped && stack.length() == 0 && root_closed
}

///| 8. SIM-6 (`WD-RCPT-001`, HIGH): Verify all `openspec/changes/*/receipts/*.json`
/// files exist, are non-empty, and parse structurally as balanced JSON objects.
pub fn check_receipt_integrity(entries : Array[ReceiptEntry]) -> Array[Finding] {
  if entries.length() == 0 {
    return [
      {
        id: "WD-RCPT-001",
        category: "receipt-integrity",
        severity: Severity::High,
        title: "OpenSpec verification receipts missing or structurally invalid",
        evidence: "openspec/changes/*/receipts/*.json: no receipt files found",
        remediation: "Restore or regenerate JSON verification receipts under openspec/changes/*/receipts/.",
      },
    ]
  }
  let findings : Array[Finding] = []
  for entry in entries {
    let norm = normalize_rel_path(entry.path)
    if !entry.exists {
      findings.push({
        id: "WD-RCPT-001",
        category: "receipt-integrity",
        severity: Severity::High,
        title: "OpenSpec verification receipt missing",
        evidence: norm + ": file does not exist",
        remediation: "Restore or regenerate the missing JSON receipt file under openspec/changes/*/receipts/.",
      })
    } else if trim_ascii(entry.content) == "" {
      findings.push({
        id: "WD-RCPT-001",
        category: "receipt-integrity",
        severity: Severity::High,
        title: "OpenSpec verification receipt is empty",
        evidence: norm + ": file is empty",
        remediation: "Regenerate the empty JSON receipt file with valid structured evidence.",
      })
    } else if !is_valid_json_object(entry.content) {
      findings.push({
        id: "WD-RCPT-001",
        category: "receipt-integrity",
        severity: Severity::High,
        title: "OpenSpec verification receipt is not a valid JSON object",
        evidence: norm + ": malformed or unbalanced JSON object",
        remediation: "Fix or regenerate the corrupted JSON receipt so it parses cleanly as a balanced JSON object.",
      })
    }
  }
  findings
}

///| Distinct change folder names under `openspec/changes/` taken from walked
/// repository paths (`openspec/changes/<name>/...`), in first-seen order.
pub fn openspec_change_names(paths : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for p in paths {
    let norm = normalize_rel_path(p)
    if !norm.has_prefix("openspec/changes/") {
      continue
    }
    let rest = @utf8.encode(slice_bytes_from(norm, 17))
    let mut slash = -1
    for i = 0; i < rest.length(); i = i + 1 {
      if rest[i] == b'/' {
        slash = i
        break
      }
    }
    if slash <= 0 {
      continue
    }
    let name = @utf8.decode_lossy(rest[0:slash])
    if !out.contains(name) {
      out.push(name)
    }
  }
  out
}

///| `WD-RCPT-001` with its subject rule. The check has a subject when receipts
/// were collected, when the root is the Selune tree (`selune_tree`), or when
/// `openspec/changes/` exists. Under `--scope project` an `openspec/changes/`
/// with no change folder that declares a `receipts/` directory
/// (`receipts_dir_count == 0`) has no subject either. With a subject, every rule
/// of `check_receipt_integrity` applies unchanged (an empty set stays HIGH).
pub fn check_receipt_integrity_scoped(
  entries : Array[ReceiptEntry],
  scope : String,
  selune_tree : Bool,
  changes_dir_exists : Bool,
  receipts_dir_count : Int,
) -> Array[Finding] {
  if entries.length() > 0 || selune_tree {
    return check_receipt_integrity(entries)
  }
  if !changes_dir_exists {
    return []
  }
  if scope == "project" && receipts_dir_count == 0 {
    return []
  }
  check_receipt_integrity(entries)
}

///|
pub const EXPECTED_SF_ABI_VERSION : UInt = 0x00010000U

///|
pub const EXPECTED_SFMT_MAGIC : UInt = 0x53464D54U

///|
fn hex_nibble_upper(n : UInt) -> Char {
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
    10U => 'A'
    11U => 'B'
    12U => 'C'
    13U => 'D'
    14U => 'E'
    _ => 'F'
  }
}

///|
fn format_hex_u32(v : UInt) -> String {
  let sb = StringBuilder()
  sb.write_string("0x")
  for s = 7; s >= 0; s = s - 1 {
    sb.write_char(hex_nibble_upper(v >> (s * 4)))
  }
  sb.to_string()
}

///| Strip C/Rust/JS/MoonBit (`//`, `/* ... */`) and Haskell (`--`) comments across lines.
fn strip_abi_comments(content : String) -> Array[String] {
  let lines = split_lines(content)
  let cleaned : Array[String] = []
  let mut in_block = false
  for line in lines {
    let raw = @utf8.encode(line)
    let len = raw.length()
    let out : Array[Byte] = []
    let mut i = 0
    let mut in_str = false
    let mut escaped = false
    while i < len {
      let b = raw[i]
      if in_block {
        if b == b'*' && i + 1 < len && raw[i + 1] == b'/' {
          in_block = false
          i = i + 2
        } else {
          i = i + 1
        }
      } else if in_str {
        out.push(b)
        if escaped {
          escaped = false
        } else if b == b'\\' {
          escaped = true
        } else if b == b'"' {
          in_str = false
        }
        i = i + 1
      } else if b == b'"' {
        in_str = true
        out.push(b)
        i = i + 1
      } else if b == b'/' && i + 1 < len && raw[i + 1] == b'*' {
        in_block = true
        i = i + 2
      } else if b == b'/' && i + 1 < len && raw[i + 1] == b'/' {
        break
      } else if b == b'-' &&
        i + 1 < len &&
        raw[i + 1] == b'-' &&
        (i == 0 || raw[i - 1] == b' ' || raw[i - 1] == b'\t') {
        break
      } else {
        out.push(b)
        i = i + 1
      }
    }
    let exact = FixedArray::make(out.length(), b'\x00')
    for k = 0; k < out.length(); k = k + 1 {
      exact[k] = out[k]
    }
    cleaned.push(@utf8.decode_lossy(Bytes::from_array(exact[:])))
  }
  cleaned
}

///| Parse an unsigned 32-bit hex (`0x...`) or decimal literal from `s` starting at `start`.
fn parse_uint_literal(s : String, start : Int) -> UInt? {
  let raw = @utf8.encode(s)
  let len = raw.length()
  let mut i = start
  while i < len &&
        (raw[i] == b' ' || raw[i] == b'\t' || raw[i] == b'(') {
    i = i + 1
  }
  if i >= len {
    return None
  }
  if raw[i] == b'0' &&
    i + 1 < len &&
    (raw[i + 1] == b'x' || raw[i + 1] == b'X') {
    i = i + 2
    let mut acc = 0U
    let mut digits = 0
    while i < len {
      let b = raw[i]
      if b == b'_' {
        i = i + 1
        continue
      }
      let d = if b >= b'0' && b <= b'9' {
        (b.to_int() - 48).reinterpret_as_uint()
      } else if b >= b'a' && b <= b'f' {
        (b.to_int() - 87).reinterpret_as_uint()
      } else if b >= b'A' && b <= b'F' {
        (b.to_int() - 55).reinterpret_as_uint()
      } else {
        break
      }
      acc = (acc << 4) | d
      digits = digits + 1
      i = i + 1
    }
    if digits > 0 {
      return Some(acc)
    }
    return None
  }
  if is_ascii_digit(raw[i]) {
    let mut acc = 0U
    let mut digits = 0
    while i < len {
      let b = raw[i]
      if b == b'_' {
        i = i + 1
        continue
      }
      if !is_ascii_digit(b) {
        break
      }
      acc = acc * 10U + (b.to_int() - 48).reinterpret_as_uint()
      digits = digits + 1
      i = i + 1
    }
    if digits > 0 {
      return Some(acc)
    }
  }
  None
}

///|
fn find_single_assign_eq(s : String) -> Int {
  let raw = @utf8.encode(s)
  let len = raw.length()
  for i = 0; i < len; i = i + 1 {
    if raw[i] == b'=' {
      let prev_bad = i > 0 &&
        (
          raw[i - 1] == b'=' ||
          raw[i - 1] == b'!' ||
          raw[i - 1] == b'<' ||
          raw[i - 1] == b'>' ||
          raw[i - 1] == b'/'
        )
      let next_bad = i + 1 < len && (raw[i + 1] == b'=' || raw[i + 1] == b'>')
      if !prev_bad && !next_bad {
        return i
      }
    }
  }
  -1
}

///|
fn lhs_defines_name(lhs : String, names : Array[String]) -> Bool {
  let fb = to_fixed_bytes(lhs)
  for name in names {
    let nb = to_fixed_bytes(name)
    let mut search = 0
    while true {
      let p = find_word_boundary(fb, nb, search)
      if p < 0 {
        break
      }
      // Reject field assignments like `info.SF_ABI_VERSION = ...`
      if p == 0 || fb[p - 1] != b'.' {
        return true
      }
      search = p + nb.length()
    }
  }
  false
}

///| Extract the RHS expression string of a macro (`#define NAME RHS`) or assignment (`... NAME ... = RHS`).
fn extract_def_rhs(line : String, names : Array[String]) -> String? {
  let t = trim_ascii(line)
  if t == "" {
    return None
  }
  if t.has_prefix("#define ") || t.has_prefix("#define\t") {
    let tb = @utf8.encode(t)
    let mut i = 7
    while i < tb.length() && (tb[i] == b' ' || tb[i] == b'\t') {
      i = i + 1
    }
    let name_start = i
    while i < tb.length() && is_word_byte(tb[i]) {
      i = i + 1
    }
    let ident = slice_ascii(t, name_start, i)
    for name in names {
      if ident == name {
        return Some(trim_ascii(slice_bytes_from(t, i)))
      }
    }
    return None
  }
  let eq_pos = find_single_assign_eq(t)
  if eq_pos > 0 {
    let lhs = slice_ascii(t, 0, eq_pos)
    if lhs_defines_name(lhs, names) {
      return Some(trim_ascii(slice_bytes_from(t, eq_pos + 1)))
    }
  }
  None
}

///|
fn extract_named_uint_def(
  clean_lines : Array[String],
  names : Array[String],
) -> UInt? {
  for line in clean_lines {
    match extract_def_rhs(line, names) {
      None => ()
      Some(rhs) =>
        match parse_uint_literal(rhs, 0) {
          Some(v) => return Some(v)
          None => ()
        }
    }
  }
  None
}

///|
fn line_defines_shift_abi_version(clean_lines : Array[String]) -> Bool {
  let ver_names : Array[String] = ["SF_ABI_VERSION", "sfAbiVersion"]
  for line in clean_lines {
    match extract_def_rhs(line, ver_names) {
      None => ()
      Some(rhs) => {
        let has_major = code_has_word(rhs, "SF_ABI_MAJOR") ||
          code_has_word(rhs, "sfAbiMajor")
        let has_minor = code_has_word(rhs, "SF_ABI_MINOR") ||
          code_has_word(rhs, "sfAbiMinor")
        let has_shift = rhs.contains("<<") || code_has_word(rhs, "shiftL")
        let has_16 = code_has_word(rhs, "16")
        if has_major && has_minor && has_shift && has_16 {
          return true
        }
      }
    }
  }
  false
}

///| 9. SIM-4 (`WD-ABI-001`, HIGH): Cross-check `SF_ABI_VERSION` (`0x00010000`)
/// and `SFMT_MAGIC` (`0x53464D54`) parity across C, MoonBit, Rust, TS, and Haskell surfaces.
pub fn check_abi_parity(surfaces : Array[AbiSurface]) -> Array[Finding] {
  let findings : Array[Finding] = []
  for surf in surfaces {
    let norm = normalize_rel_path(surf.path)
    if !surf.exists {
      findings.push({
        id: "WD-ABI-001",
        category: "abi-parity",
        severity: Severity::High,
        title: "Silverfire ABI/SFMT surface file missing",
        evidence: norm + ": file does not exist (kind=" + surf.kind + ")",
        remediation: "Restore the missing Silverfire ABI/binding surface and verify SF_ABI_VERSION=0x00010000 and SFMT_MAGIC=0x53464D54 parity.",
      })
      continue
    }
    let clean_lines = strip_abi_comments(surf.content)
    if surf.kind == "abi_version" {
      let major_opt = extract_named_uint_def(clean_lines, [
        "SF_ABI_MAJOR", "sfAbiMajor",
      ])
      let minor_opt = extract_named_uint_def(clean_lines, [
        "SF_ABI_MINOR", "sfAbiMinor",
      ])
      let ver_direct_opt = extract_named_uint_def(clean_lines, [
        "SF_ABI_VERSION", "sfAbiVersion",
      ])
      let has_shift = line_defines_shift_abi_version(clean_lines)
      match ver_direct_opt {
        Some(v) =>
          if v != EXPECTED_SF_ABI_VERSION {
            findings.push({
              id: "WD-ABI-001",
              category: "abi-parity",
              severity: Severity::High,
              title: "SF_ABI_VERSION parity mismatch across Silverfire surfaces",
              evidence: norm +
              ": expected=" +
              format_hex_u32(EXPECTED_SF_ABI_VERSION) +
              ", actual=" +
              format_hex_u32(v),
              remediation: "Align SF_ABI_VERSION to 0x00010000 across C, Rust, TS, and Haskell surfaces.",
            })
          } else {
            match (major_opt, minor_opt) {
              (Some(maj), Some(min)) => {
                let composed = (maj << 16) | (min & 0xFFFFU)
                if composed != EXPECTED_SF_ABI_VERSION {
                  findings.push({
                    id: "WD-ABI-001",
                    category: "abi-parity",
                    severity: Severity::High,
                    title: "SF_ABI_MAJOR/SF_ABI_MINOR drifted from SF_ABI_VERSION",
                    evidence: norm +
                    ": (major<<16)|minor=" +
                    format_hex_u32(composed) +
                    ", expected=" +
                    format_hex_u32(EXPECTED_SF_ABI_VERSION),
                    remediation: "Align SF_ABI_MAJOR=1, SF_ABI_MINOR=0, and SF_ABI_VERSION=0x00010000.",
                  })
                }
              }
              _ => ()
            }
          }
        None =>
          if has_shift {
            match (major_opt, minor_opt) {
              (Some(maj), Some(min)) => {
                let composed = (maj << 16) | (min & 0xFFFFU)
                if composed != EXPECTED_SF_ABI_VERSION {
                  findings.push({
                    id: "WD-ABI-001",
                    category: "abi-parity",
                    severity: Severity::High,
                    title: "SF_ABI_VERSION parity mismatch across Silverfire surfaces",
                    evidence: norm +
                    ": expected=" +
                    format_hex_u32(EXPECTED_SF_ABI_VERSION) +
                    ", actual=" +
                    format_hex_u32(composed),
                    remediation: "Align SF_ABI_MAJOR=1, SF_ABI_MINOR=0, and SF_ABI_VERSION=0x00010000 across C, Rust, TS, and Haskell surfaces.",
                  })
                }
              }
              _ =>
                findings.push({
                  id: "WD-ABI-001",
                  category: "abi-parity",
                  severity: Severity::High,
                  title: "SF_ABI_MAJOR/SF_ABI_MINOR missing for SF_ABI_VERSION definition",
                  evidence: norm +
                  ": SF_ABI_VERSION references major/minor constants that could not be parsed",
                  remediation: "Define SF_ABI_MAJOR=1 and SF_ABI_MINOR=0 cleanly alongside SF_ABI_VERSION.",
                })
            }
          } else {
            findings.push({
              id: "WD-ABI-001",
              category: "abi-parity",
              severity: Severity::High,
              title: "SF_ABI_VERSION definition missing or unparseable",
              evidence: norm +
              ": could not locate SF_ABI_VERSION/sfAbiVersion (expected " +
              format_hex_u32(EXPECTED_SF_ABI_VERSION) +
              ")",
              remediation: "Restore SF_ABI_VERSION=0x00010000 in " + norm + ".",
            })
          }
      }
    } else if surf.kind == "sfmt_magic" {
      let magic_opt = extract_named_uint_def(clean_lines, [
        "SFMT_MAGIC", "SFMT_MAGIC_U32",
      ])
      match magic_opt {
        None =>
          findings.push({
            id: "WD-ABI-001",
            category: "abi-parity",
            severity: Severity::High,
            title: "SFMT_MAGIC definition missing or unparseable",
            evidence: norm +
            ": could not locate SFMT_MAGIC (expected " +
            format_hex_u32(EXPECTED_SFMT_MAGIC) +
            ")",
            remediation: "Restore SFMT_MAGIC=0x53464D54 in " + norm + ".",
          })
        Some(v) =>
          if v != EXPECTED_SFMT_MAGIC {
            findings.push({
              id: "WD-ABI-001",
              category: "abi-parity",
              severity: Severity::High,
              title: "SFMT_MAGIC parity mismatch across Silverfire wire surfaces",
              evidence: norm +
              ": expected=" +
              format_hex_u32(EXPECTED_SFMT_MAGIC) +
              ", actual=" +
              format_hex_u32(v),
              remediation: "Align SFMT_MAGIC to 0x53464D54 across MoonBit, C client, and web codec surfaces.",
            })
          }
      }
    }
  }
  findings
}

///| 10. Collector completeness & I/O integrity guard (`WD-COLLECT-001..003`).
/// Ensures buffer/depth caps, truncated reads, or probe failures surface explicitly
/// as blocking findings rather than silently degrading into a clean pass.
pub fn check_collection_integrity(status : CollectionStatus) -> Array[Finding] {
  let findings : Array[Finding] = []
  if status.walk_truncated || status.walk_depth_capped || status.walk_io_error {
    let reasons : Array[String] = []
    if status.walk_truncated {
      reasons.push("buffer-truncated")
    }
    if status.walk_depth_capped {
      reasons.push("depth-cap-hit")
    }
    if status.walk_io_error {
      reasons.push("opendir-or-lstat-error")
    }
    let sb = StringBuilder()
    for i = 0; i < reasons.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(reasons[i])
    }
    findings.push({
      id: "WD-COLLECT-001",
      category: "collector-integrity",
      severity: Severity::High,
      title: "Repository walk incomplete (buffer/depth cap or I/O error)",
      evidence: "walk status flags: " + sb.to_string(),
      remediation: "Inspect directory permissions/depth or increase walk buffer capacity before trusting Warden gate coverage.",
    })
  }
  if status.truncated_reads.length() > 0 || status.failed_reads.length() > 0 {
    let sb = StringBuilder()
    sb.write_string("truncated=")
    sb.write_string(status.truncated_reads.length().to_string())
    sb.write_string(", failed=")
    sb.write_string(status.failed_reads.length().to_string())
    if status.truncated_reads.length() > 0 {
      sb.write_string("; first_truncated=")
      sb.write_string(status.truncated_reads[0])
    }
    if status.failed_reads.length() > 0 {
      sb.write_string("; first_failed=")
      sb.write_string(status.failed_reads[0])
    }
    findings.push({
      id: "WD-COLLECT-002",
      category: "collector-integrity",
      severity: Severity::High,
      title: "File read truncation or I/O failure during Warden scan",
      evidence: sb.to_string(),
      remediation: "Increase read ceiling or resolve file I/O errors so every required repository file is inspected completely.",
    })
  }
  if status.host_probe_errors.length() > 0 {
    let sb = StringBuilder()
    for i = 0; i < status.host_probe_errors.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(status.host_probe_errors[i])
    }
    findings.push({
      id: "WD-COLLECT-003",
      category: "collector-integrity",
      severity: Severity::Medium,
      title: "Host safety filesystem probe failed",
      evidence: "probe error(s): " + sb.to_string(),
      remediation: "Verify host mount accessibility for /tmp, /dev/shm, and /mnt/ai-scratch.",
    })
  }
  findings
}

///|
fn normalize_branch_short_name(raw : String) -> String {
  let trimmed = trim_ascii(raw)
  if trimmed.has_prefix("refs/heads/") {
    slice_bytes_from(trimmed, 11)
  } else {
    trimmed
  }
}

///| Parse short local branch names from `git for-each-ref --format=%(refname:short) refs/heads`.
pub fn parse_local_branches(for_each_ref_out : String) -> Array[String] {
  let branches : Array[String] = []
  for line in split_lines(for_each_ref_out) {
    let name = normalize_branch_short_name(line)
    if name != "" {
      branches.push(name)
    }
  }
  branches
}

///| Parse checked-out local branch names from `git worktree list --porcelain`.
pub fn parse_worktree_branches(porcelain : String) -> Array[String] {
  let branches : Array[String] = []
  for line in split_lines(porcelain) {
    let trimmed = trim_ascii(line)
    if trimmed.has_prefix("branch refs/heads/") {
      let name = slice_bytes_from(trimmed, 18)
      if name != "" {
        branches.push(name)
      }
    }
  }
  branches
}

///| 11. Stale local branch hygiene guard (`WD-GIT-001`).
/// Detects local branches beyond `master`/`main` that are NOT checked out in any active worktree.
/// Emits `Medium` for 1-5 stale branches and `High` for >5 stale branches.
pub fn check_stale_branches(
  local_branches : Array[String],
  active_worktree_branches : Array[String],
) -> Array[Finding] {
  let active : Map[String, Bool] = Map([])
  active["master"] = true
  active["main"] = true
  for b in active_worktree_branches {
    let name = normalize_branch_short_name(b)
    if name != "" {
      active[name] = true
    }
  }
  let seen : Map[String, Bool] = Map([])
  let stale : Array[String] = []
  for b in local_branches {
    let name = normalize_branch_short_name(b)
    if name == "" {
      continue
    }
    if active.get(name) is Some(_) || seen.get(name) is Some(_) {
      continue
    }
    seen[name] = true
    stale.push(name)
  }
  if stale.length() == 0 {
    return []
  }
  for i = 1; i < stale.length(); i = i + 1 {
    let key = stale[i]
    let mut j = i - 1
    while j >= 0 && stale[j] > key {
      stale[j + 1] = stale[j]
      j = j - 1
    }
    stale[j + 1] = key
  }
  let severity = if stale.length() > 5 {
    Severity::High
  } else {
    Severity::Medium
  }
  let sb = StringBuilder()
  sb.write_string(stale.length().to_string())
  sb.write_string(" stale local branch(es) outside active worktrees: ")
  let limit = if stale.length() > 24 { 24 } else { stale.length() }
  for i = 0; i < limit; i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(stale[i])
  }
  if stale.length() > limit {
    sb.write_string(" (+")
    sb.write_string((stale.length() - limit).to_string())
    sb.write_string(" more)")
  }
  [
    {
      id: "WD-GIT-001",
      category: "git-hygiene",
      severity,
      title: "Stale local git branches detected",
      evidence: sb.to_string(),
      remediation: "Delete landed stale branches with 'git branch -d <branch>' (never '-D'); report any unmerged branch that 'git branch -d' refuses.",
    },
  ]
}

///| Compose `parse_local_branches`, `parse_worktree_branches`, and `check_stale_branches`.
pub fn check_stale_branches_from_git_outputs(
  for_each_ref_out : String,
  worktree_porcelain : String,
) -> Array[Finding] {
  check_stale_branches(
    parse_local_branches(for_each_ref_out),
    parse_worktree_branches(worktree_porcelain),
  )
}

///|
fn is_ascii_ws_byte(b : Byte) -> Bool {
  b == b' ' || b == b'\t' || b == b'\r' || b == b'\n'
}

///| Extract the brace-delimited body of a top-level C function definition `fn_name`
/// from comment-stripped lines (`strip_abi_comments`), ignoring forward declarations.
fn extract_c_fn_body(lines : Array[String], fn_name : String) -> String? {
  let target = to_fixed_bytes(fn_name)
  let tlen = target.length()
  if tlen == 0 {
    return None
  }
  let mut top_depth = 0
  let mut state = 0 // 0=search, 1=expect '(', 2=in params, 3=expect '{', 4=capture
  let mut paren_depth = 0
  let mut cap_depth = 0
  let cap_bytes : Array[Byte] = []
  for line in lines {
    let trimmed = trim_ascii(line)
    if state == 0 && trimmed.has_prefix("#") {
      continue
    }
    let raw = to_fixed_bytes(line)
    let len = raw.length()
    let mut i = 0
    let mut in_str = false
    let mut in_chr = false
    let mut esc = false
    while i < len {
      let b = raw[i]
      if state == 4 {
        if in_str || in_chr {
          cap_bytes.push(b)
          if esc {
            esc = false
          } else if b == b'\\' {
            esc = true
          } else if in_str && b == b'"' {
            in_str = false
          } else if in_chr && b == b'\'' {
            in_chr = false
          }
          i = i + 1
          continue
        }
        if b == b'"' {
          in_str = true
          cap_bytes.push(b)
          i = i + 1
          continue
        }
        if b == b'\'' {
          in_chr = true
          cap_bytes.push(b)
          i = i + 1
          continue
        }
        if b == b'{' {
          cap_depth = cap_depth + 1
          cap_bytes.push(b)
          i = i + 1
          continue
        }
        if b == b'}' {
          cap_depth = cap_depth - 1
          if cap_depth == 0 {
            return Some(bytes_array_to_string(cap_bytes))
          }
          cap_bytes.push(b)
          i = i + 1
          continue
        }
        cap_bytes.push(b)
        i = i + 1
        continue
      }

      if in_str || in_chr {
        if esc {
          esc = false
        } else if b == b'\\' {
          esc = true
        } else if in_str && b == b'"' {
          in_str = false
        } else if in_chr && b == b'\'' {
          in_chr = false
        }
        i = i + 1
        continue
      }
      if b == b'"' {
        in_str = true
        i = i + 1
        continue
      }
      if b == b'\'' {
        in_chr = true
        i = i + 1
        continue
      }

      if state == 0 {
        if top_depth == 0 &&
          i + tlen <= len &&
          bytes_match_at(raw, i, target) &&
          (i == 0 || !is_word_byte(raw[i - 1])) &&
          (i + tlen == len || !is_word_byte(raw[i + tlen])) {
          state = 1
          i = i + tlen
          continue
        }
        if b == b'{' {
          top_depth = top_depth + 1
        } else if b == b'}' && top_depth > 0 {
          top_depth = top_depth - 1
        }
        i = i + 1
      } else if state == 1 {
        if is_ascii_ws_byte(b) {
          i = i + 1
        } else if b == b'(' {
          state = 2
          paren_depth = 1
          i = i + 1
        } else {
          state = 0
        }
      } else if state == 2 {
        if b == b'(' {
          paren_depth = paren_depth + 1
        } else if b == b')' {
          paren_depth = paren_depth - 1
          if paren_depth == 0 {
            state = 3
          }
        }
        i = i + 1
      } else if state == 3 {
        if is_ascii_ws_byte(b) {
          i = i + 1
        } else if b == b'{' {
          state = 4
          cap_depth = 1
          i = i + 1
        } else {
          state = 0
        }
      } else {
        i = i + 1
      }
    }
    if state == 4 {
      cap_bytes.push(b'\n')
    }
  }
  None
}

///| Extract the brace-delimited body of a top-level MoonBit function `fn_name`
/// from literal/comment-stripped lines (`strip_mbt_literals_and_comments`).
fn extract_mbt_fn_body(lines : Array[String], fn_name : String) -> String? {
  let target = to_fixed_bytes(fn_name)
  let tlen = target.length()
  if tlen == 0 {
    return None
  }
  let mut top_depth = 0
  let mut state = 0 // 0=search, 1=wait for opening '{' at paren_depth==0, 2=capture
  let mut paren_depth = 0
  let mut cap_depth = 0
  let cap_bytes : Array[Byte] = []
  for line in lines {
    let raw = to_fixed_bytes(line)
    let len = raw.length()
    let mut i = 0
    if state == 0 && top_depth == 0 && code_has_word(line, "fn") {
      // Locate `fn_name` followed by `(` or `[`
      let mut found_pos = -1
      for k = 0; k + tlen <= len; k = k + 1 {
        if bytes_match_at(raw, k, target) &&
          (k == 0 || !is_word_byte(raw[k - 1])) &&
          (k + tlen == len || !is_word_byte(raw[k + tlen])) {
          let mut p = k + tlen
          while p < len && is_ascii_ws_byte(raw[p]) {
            p = p + 1
          }
          if p < len && (raw[p] == b'(' || raw[p] == b'[') {
            found_pos = p
            break
          }
        }
      }
      if found_pos >= 0 {
        state = 1
        paren_depth = 0
        i = found_pos
      }
    }
    while i < len {
      let b = raw[i]
      if state == 0 {
        if b == b'{' {
          top_depth = top_depth + 1
        } else if b == b'}' && top_depth > 0 {
          top_depth = top_depth - 1
        }
      } else if state == 1 {
        if b == b'(' {
          paren_depth = paren_depth + 1
        } else if b == b')' && paren_depth > 0 {
          paren_depth = paren_depth - 1
        } else if b == b'{' && paren_depth == 0 {
          state = 2
          cap_depth = 1
        }
      } else if state == 2 {
        if b == b'{' {
          cap_depth = cap_depth + 1
          cap_bytes.push(b)
        } else if b == b'}' {
          cap_depth = cap_depth - 1
          if cap_depth == 0 {
            return Some(bytes_array_to_string(cap_bytes))
          }
          cap_bytes.push(b)
        } else {
          cap_bytes.push(b)
        }
      }
      i = i + 1
    }
    if state == 2 {
      cap_bytes.push(b'\n')
    }
  }
  None
}

///| Detect a C conditional branch on `valid`, e.g. `if (valid == 1ULL)` or `if (valid)`.
fn has_c_if_valid_branch(body : String) -> Bool {
  let raw = to_fixed_bytes(body)
  let len = raw.length()
  let kw_if = to_fixed_bytes("if")
  let kw_valid = to_fixed_bytes("valid")
  let mut i = 0
  while i + 2 <= len {
    if bytes_match_at(raw, i, kw_if) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + 2 == len || !is_word_byte(raw[i + 2])) {
      let mut p = i + 2
      while p < len && is_ascii_ws_byte(raw[p]) {
        p = p + 1
      }
      if p < len && raw[p] == b'(' {
        p = p + 1
        while p < len && is_ascii_ws_byte(raw[p]) {
          p = p + 1
        }
        if p + 5 <= len &&
          bytes_match_at(raw, p, kw_valid) &&
          (p + 5 == len || !is_word_byte(raw[p + 5])) {
          return true
        }
      }
    }
    i = i + 1
  }
  false
}

///| Collect function names called in `body` whose balanced argument list references `arg_word`.
fn extract_callees_with_arg(body : String, arg_word : String) -> Array[String] {
  let raw = @utf8.encode(body)
  let len = raw.length()
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let mut i = 0
  while i < len {
    if is_word_byte(raw[i]) && !is_ascii_digit(raw[i]) {
      let start = i
      while i < len && is_word_byte(raw[i]) {
        i = i + 1
      }
      let ident = slice_ascii(body, start, i)
      if ident == "if" ||
        ident == "for" ||
        ident == "while" ||
        ident == "switch" ||
        ident == "sizeof" ||
        ident == "return" {
        continue
      }
      let mut p = i
      while p < len && (raw[p] == b' ' || raw[p] == b'\t') {
        p = p + 1
      }
      if p < len && raw[p] == b'(' {
        let arg_start = p + 1
        let mut depth = 1
        let mut q = arg_start
        while q < len && depth > 0 {
          if raw[q] == b'(' {
            depth = depth + 1
          } else if raw[q] == b')' {
            depth = depth - 1
          }
          q = q + 1
        }
        if depth == 0 {
          let args_str = slice_ascii(body, arg_start, q - 1)
          if code_has_word(args_str, arg_word) && seen.get(ident) is None {
            seen[ident] = true
            out.push(ident)
          }
        }
      }
    } else {
      i = i + 1
    }
  }
  out
}

///| Detect a secret-candidate early branch in MoonBit RFC 6979 loops
/// (e.g., `if is_nonzero.bit_and(is_lt_order).to_bool()` or `if valid.to_bool()`).
fn has_mbt_secret_candidate_branch(body : String) -> Bool {
  let raw = to_fixed_bytes(body)
  let len = raw.length()
  let kw_if = to_fixed_bytes("if")
  let mut i = 0
  while i + 2 <= len {
    if bytes_match_at(raw, i, kw_if) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + 2 == len || !is_word_byte(raw[i + 2])) {
      let cond_bytes : Array[Byte] = []
      let mut p = i + 2
      while p < len && raw[p] != b'{' && cond_bytes.length() < 96 {
        let b = raw[p]
        if !is_ascii_ws_byte(b) {
          cond_bytes.push(b)
        }
        p = p + 1
      }
      let cond = bytes_array_to_string(cond_bytes)
      if cond.has_prefix("is_nonzero.bit_and(is_lt_order).to_bool()") ||
        cond.has_prefix("(is_nonzero.bit_and(is_lt_order).to_bool())") ||
        cond.has_prefix("valid.to_bool()") ||
        cond.has_prefix("(valid.to_bool())") {
        return true
      }
    }
    i = i + 1
  }
  false
}

///| Detect a post-window secret-dependent RFC 6979 tail loop (e.g.,
/// `for (uint32_t step = fixed_steps; ...)`, `for _step = fixed_steps`,
/// `*_MAX_DRBG_STEPS` inside the Step h body, or secret-gated `if (...) { for ... }`).
fn has_rfc6979_post_window_tail_loop(body : String) -> Bool {
  if code_has_word(body, "MBCRYPTO_RFC6979_MAX_DRBG_STEPS") ||
    code_has_word(body, "SECRET_RFC6979_MAX_DRBG_STEPS") ||
    code_has_word(body, "HEDGED_RFC6979_MAX_DRBG_STEPS") {
    return true
  }
  let compact_bytes : Array[Byte] = []
  let raw = to_fixed_bytes(body)
  let len = raw.length()
  for i = 0; i < len; i = i + 1 {
    let b = raw[i]
    if !is_ascii_ws_byte(b) {
      compact_bytes.push(b)
    }
  }
  let compact = bytes_array_to_string(compact_bytes)
  let c_raw = to_fixed_bytes(compact)
  let n_raw = to_fixed_bytes("=fixed_steps")
  let c_len = c_raw.length()
  let n_len = n_raw.length()
  let mut i = 0
  while i + n_len <= c_len {
    if bytes_match_at(c_raw, i, n_raw) {
      let prev_ok = i > 0 && is_word_byte(c_raw[i - 1])
      let next_ok = i + n_len == c_len || !is_word_byte(c_raw[i + n_len])
      if prev_ok && next_ok {
        return true
      }
    }
    i = i + 1
  }
  compact.contains("if(!found_choice.to_bool()){for") ||
  compact.contains("if!found_choice.to_bool(){for") ||
  compact.contains("found_mask)==0ULL){for") ||
  compact.contains("found_mask)==0){for") ||
  compact.contains("found_mask==0ULL){for") ||
  compact.contains("found_mask==0){for")
}

///| 12. SF-01 (`WD-CAG-006`, HIGH): Fast static source-hygiene guard on RFC 6979 CT
/// invariants across C11 (`libs/crypto_ffi/csrc/mbcrypto.c`), MoonBit
/// (`libs/crypto_field/secret_rfc6979.mbt`), and WASM (`libs/crypto_wasm_signer/hedged_nonce.mbt`).
/// Scope: fast syntactic/structural regression hygiene ONLY — complements (and never
/// replaces) compiled multi-compiler assembly & LLVM-IR verification (`check_ct_asm.sh`),
/// linked binary `objdump` scanning (`libs/silverfire_ct`), empirical `dudect` timing
/// receipts, bounded model checking (`CBMC`), and differential fuzzing (`Tribble`).
/// Fails closed on secret-dependent candidate branches (`if (valid`,
/// `if is_nonzero.bit_and(is_lt_order).to_bool()`), post-window secret-dependent tail
/// loops (`step = fixed_steps` / `_step = fixed_steps`), omission of fixed-window CT
/// selection (`mbcrypto_rfc6979_select_candidate_ct` / `FIXED_EXTRA_ROUNDS`), or removal
/// of supported-curve order allowlist validation (secp256k1 & P-256).
pub fn check_rfc6979_ct_hygiene(
  path : String,
  content : String,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  let violations : Array[String] = []

  if norm == "libs/crypto_ffi/csrc/mbcrypto.c" {
    let c_lines = strip_abi_comments(content)
    match
      extract_c_fn_body(c_lines, "mbcrypto_rfc6979_sha256_derive_k_domain_impl") {
      None =>
        violations.push(
          "missing mbcrypto_rfc6979_sha256_derive_k_domain_impl definition",
        )
      Some(impl_body) => {
        if has_c_if_valid_branch(impl_body) {
          violations.push(
            "mbcrypto_rfc6979_sha256_derive_k_domain_impl contains secret-dependent `if (valid` branch",
          )
        }
        if has_rfc6979_post_window_tail_loop(impl_body) {
          violations.push(
            "mbcrypto_rfc6979_sha256_derive_k_domain_impl contains forbidden post-window secret-dependent tail loop (step = fixed_steps)",
          )
        }
        if !code_has_word(impl_body, "mbcrypto_rfc6979_select_candidate_ct") {
          violations.push(
            "mbcrypto_rfc6979_sha256_derive_k_domain_impl omits mbcrypto_rfc6979_select_candidate_ct",
          )
        }
        let has_inline_allowlist = code_has_word(impl_body, "order_be32") &&
          code_has_word(impl_body, "CURVE_ORDER_SECP256K1") &&
          code_has_word(impl_body, "CURVE_ORDER_P256")
        let mut has_helper_allowlist = false
        if !has_inline_allowlist {
          let callees = extract_callees_with_arg(impl_body, "order_be32")
          for callee in callees {
            match extract_c_fn_body(c_lines, callee) {
              Some(helper_body) =>
                if code_has_word(helper_body, "CURVE_ORDER_SECP256K1") &&
                  code_has_word(helper_body, "CURVE_ORDER_P256") {
                  has_helper_allowlist = true
                  break
                }
              None => ()
            }
          }
        }
        if !has_inline_allowlist && !has_helper_allowlist {
          violations.push(
            "mbcrypto_rfc6979_sha256_derive_k_domain_impl omits supported-curve allowlist check (CURVE_ORDER_SECP256K1 and CURVE_ORDER_P256) on order_be32",
          )
        }
      }
    }
    // V032-H-040: Explicitly cover accelerated vault signing RFC 6979 CT path
    // (`sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl`) so omissions or regressions
    // in the accelerator path fail closed under WD-CAG-006.
    match
      extract_c_fn_body(c_lines, "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl") {
      None =>
        violations.push(
          "missing sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl definition",
        )
      Some(accel_body) => {
        if has_c_if_valid_branch(accel_body) {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl contains secret-dependent `if (valid` branch",
          )
        }
        if has_rfc6979_post_window_tail_loop(accel_body) {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl contains forbidden post-window secret-dependent tail loop (step = fixed_steps)",
          )
        }
        if !code_has_word(accel_body, "mbcrypto_rfc6979_select_candidate_ct") {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl omits mbcrypto_rfc6979_select_candidate_ct",
          )
        }
        if !code_has_word(accel_body, "MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS") {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl omits MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS fixed-window constant",
          )
        }
        if !code_has_word(accel_body, "MBCRYPTO_RFC6979_MAX_RETRY_IDX") {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl omits MBCRYPTO_RFC6979_MAX_RETRY_IDX retry-ceiling guard",
          )
        }
        let has_inline_curve = code_has_word(accel_body, "CURVE_ORDER_SECP256K1") &&
          code_has_word(accel_body, "CURVE_ORDER_P256")
        let mut has_helper_curve = false
        if !has_inline_curve {
          let callees = extract_callees_with_arg(accel_body, "curve_id")
          for callee in callees {
            match extract_c_fn_body(c_lines, callee) {
              Some(helper_body) =>
                if code_has_word(helper_body, "CURVE_ORDER_SECP256K1") &&
                  code_has_word(helper_body, "CURVE_ORDER_P256") {
                  has_helper_curve = true
                  break
                }
              None => ()
            }
          }
        }
        if !has_inline_curve && !has_helper_curve {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl omits supported-curve allowlist check (CURVE_ORDER_SECP256K1 and CURVE_ORDER_P256) on curve_id",
          )
        }
      }
    }
  } else if norm == "libs/crypto_field/secret_rfc6979.mbt" {
    let raw_lines = split_lines(content)
    let mbt_lines : Array[String] = []
    for line in raw_lines {
      mbt_lines.push(strip_mbt_literals_and_comments(line))
    }
    match extract_mbt_fn_body(mbt_lines, "secret_derive_rfc6979_u256") {
      None => violations.push("missing secret_derive_rfc6979_u256 definition")
      Some(fn_body) => {
        if has_mbt_secret_candidate_branch(fn_body) {
          violations.push(
            "secret_derive_rfc6979_u256 contains secret-candidate early branch `if is_nonzero.bit_and(is_lt_order).to_bool()`",
          )
        }
        if has_rfc6979_post_window_tail_loop(fn_body) {
          violations.push(
            "secret_derive_rfc6979_u256 contains forbidden post-window secret-dependent tail loop (_step = fixed_steps)",
          )
        }
        if !fn_body.contains("FIXED_EXTRA_ROUNDS") {
          violations.push(
            "secret_derive_rfc6979_u256 omits FIXED_EXTRA_ROUNDS fixed-window constant",
          )
        }
        let has_inline_order = code_has_word(fn_body, "k_secp256k1_n") &&
          code_has_word(fn_body, "k_p256_n")
        let mut has_helper_order = false
        if !has_inline_order {
          let callees = extract_callees_with_arg(fn_body, "order")
          for callee in callees {
            match extract_mbt_fn_body(mbt_lines, callee) {
              Some(helper_body) =>
                if code_has_word(helper_body, "k_secp256k1_n") &&
                  code_has_word(helper_body, "k_p256_n") {
                  has_helper_order = true
                  break
                }
              None => ()
            }
          }
        }
        if !has_inline_order && !has_helper_order {
          violations.push(
            "secret_derive_rfc6979_u256 omits supported-curve order validation (k_secp256k1_n and k_p256_n)",
          )
        }
      }
    }
  } else if norm == "libs/crypto_wasm_signer/hedged_nonce.mbt" {
    let raw_lines = split_lines(content)
    let mbt_lines : Array[String] = []
    for line in raw_lines {
      mbt_lines.push(strip_mbt_literals_and_comments(line))
    }
    match extract_mbt_fn_body(mbt_lines, "rfc6979_sha256_core_internal") {
      None => violations.push("missing rfc6979_sha256_core_internal definition")
      Some(fn_body) => {
        if has_mbt_secret_candidate_branch(fn_body) {
          violations.push(
            "rfc6979_sha256_core_internal contains secret-candidate early branch `if is_nonzero.bit_and(is_lt_order).to_bool()`",
          )
        }
        if has_rfc6979_post_window_tail_loop(fn_body) {
          violations.push(
            "rfc6979_sha256_core_internal contains forbidden post-window secret-dependent tail loop (_step = fixed_steps)",
          )
        }
        if !fn_body.contains("FIXED_EXTRA_ROUNDS") {
          violations.push(
            "rfc6979_sha256_core_internal omits FIXED_EXTRA_ROUNDS fixed-window constant",
          )
        }
        let has_inline_order = code_has_word(fn_body, "secp256k1_n") &&
          code_has_word(fn_body, "p256_n")
        let mut has_helper_order = false
        if !has_inline_order {
          let callees = extract_callees_with_arg(fn_body, "order")
          for callee in callees {
            match extract_mbt_fn_body(mbt_lines, callee) {
              Some(helper_body) =>
                if code_has_word(helper_body, "secp256k1_n") &&
                  code_has_word(helper_body, "p256_n") {
                  has_helper_order = true
                  break
                }
              None => ()
            }
          }
        }
        if !has_inline_order && !has_helper_order {
          violations.push(
            "rfc6979_sha256_core_internal omits supported-curve order validation (secp256k1_n and p256_n)",
          )
        }
      }
    }
  } else {
    return []
  }

  if violations.length() == 0 {
    return []
  }
  let sb = StringBuilder()
  sb.write_string(norm)
  sb.write_string(": ")
  sb.write_string(violations.length().to_string())
  sb.write_string(" violation(s); ")
  for idx = 0; idx < violations.length(); idx = idx + 1 {
    if idx > 0 {
      sb.write_string("; ")
    }
    sb.write_string(violations[idx])
  }
  [
    {
      id: "WD-CAG-006",
      category: "crypto-ct-hygiene",
      severity: Severity::High,
      title: "RFC 6979 constant-time candidate selection or curve-order allowlist regression",
      evidence: sb.to_string(),
      remediation: "Enforce branchless fixed-window RFC 6979 selection (mbcrypto_rfc6979_select_candidate_ct / FIXED_EXTRA_ROUNDS) and strict supported-curve order allowlist validation (secp256k1, P-256).",
    },
  ]
}

// ============================================================================
// 13. Formal Proof-Mirror Registry & Coordinator Fence Guard Parity (WD-DRIFT-001)
// ============================================================================

///| Canonical production-to-proof mirror pairs checked by `WD-DRIFT-001`.
pub fn default_mirror_registry() -> Array[(String, String)] {
  [
    ("libs/crypto_field/mont.mbt", "proofs/crypto/mont_fe9_kernels.mbt"),
    ("libs/crypto_field/fe9.mbt", "proofs/crypto/mont_fe9_kernels.mbt"),
    ("libs/cardano_ledger/bbody_exec.mbt", "proofs/cardano/conway_kernels.mbt"),
    ("libs/crypto_execution/coordinator.mbt", "proofs/crypto/crypto_kernels.mbt"),
  ]
}

///| Replace all literal occurrences of `needle` in `src` with `replacement`.
fn replace_ascii_substr(
  src : String,
  needle : String,
  replacement : String,
) -> String {
  if needle == "" {
    return src
  }
  let raw = to_fixed_bytes(src)
  let nb = to_fixed_bytes(needle)
  let rb = to_fixed_bytes(replacement)
  let len = raw.length()
  let nlen = nb.length()
  let out : Array[Byte] = []
  let mut i = 0
  while i < len {
    if i + nlen <= len && bytes_match_at(raw, i, nb) {
      for k = 0; k < rb.length(); k = k + 1 {
        out.push(rb[k])
      }
      i = i + nlen
    } else {
      out.push(raw[i])
      i = i + 1
    }
  }
  bytes_array_to_string(out)
}

///| Compute normalized SHA-256 digests of `advance_monotonic_counter_checked` in
/// `coordinator_src` and `advance_ticket_fence` in `kernels_src` using the strict
/// V032-H-039 length-prefixed parsed-body token normalizer.
/// Returns `(prod_digest, proof_digest)`, with `""` if a function is missing,
/// ambiguous, or fails lex/parse validation.
pub fn compute_coordinator_fence_guard_digests(
  coordinator_src : String,
  kernels_src : String,
) -> (String, String) {
  let prod_res = normalize_mbt_fn_body_digest(
    coordinator_src,
    "advance_monotonic_counter_checked",
    true,
  )
  let proof_res = normalize_mbt_fn_body_digest(
    kernels_src,
    "advance_ticket_fence",
    true,
  )
  let prod_sha = if prod_res.ok { prod_res.sha256 } else { "" }
  let proof_sha = if proof_res.ok { proof_res.sha256 } else { "" }
  (prod_sha, proof_sha)
}

///| Verify extracted guard-body parity between `advance_monotonic_counter_checked`
/// (`libs/crypto_execution/coordinator.mbt`) and `advance_ticket_fence`
/// (`proofs/crypto/crypto_kernels.mbt`). Emits HIGH `WD-DRIFT-001` if either
/// function is absent or their normalized guard bodies diverge.
pub fn check_coordinator_fence_mirror_parity(
  coordinator_src : String,
  kernels_src : String,
) -> Array[Finding] {
  let (prod_sha, proof_sha) = compute_coordinator_fence_guard_digests(
    coordinator_src,
    kernels_src,
  )
  let findings : Array[Finding] = []
  let proof_ok = is_exact_sha256_lower_hex(proof_sha)
  let prod_ok = is_exact_sha256_lower_hex(prod_sha)
  if !proof_ok {
    findings.push({
      id: "WD-DRIFT-001",
      category: "formal-mirror-drift",
      severity: Severity::High,
      title: "Formal ticket-fence guard missing from proofs/crypto/crypto_kernels.mbt",
      evidence: "proofs/crypto/crypto_kernels.mbt missing advance_ticket_fence definition",
      remediation: "Restore advance_ticket_fence in proofs/crypto/crypto_kernels.mbt and keep libs/crypto_execution/coordinator.mbt synchronized.",
    })
  }
  if !prod_ok {
    findings.push({
      id: "WD-DRIFT-001",
      category: "formal-mirror-drift",
      severity: Severity::High,
      title: "Production monotonic-counter guard missing from libs/crypto_execution/coordinator.mbt",
      evidence: "libs/crypto_execution/coordinator.mbt missing advance_monotonic_counter_checked matching proofs/crypto/crypto_kernels.mbt::advance_ticket_fence",
      remediation: "Implement advance_monotonic_counter_checked in libs/crypto_execution/coordinator.mbt matching advance_ticket_fence statement-for-statement.",
    })
  }
  if proof_ok && prod_ok && prod_sha != proof_sha {
    findings.push({
      id: "WD-DRIFT-001",
      category: "formal-mirror-drift",
      severity: Severity::High,
      title: "Coordinator monotonic-counter guard drifted from proved advance_ticket_fence",
      evidence: "libs/crypto_execution/coordinator.mbt::advance_monotonic_counter_checked digest=" +
      slice_ascii(prod_sha, 0, 12) +
      " != proofs/crypto/crypto_kernels.mbt::advance_ticket_fence digest=" +
      slice_ascii(proof_sha, 0, 12),
      remediation: "Align advance_monotonic_counter_checked in libs/crypto_execution/coordinator.mbt with advance_ticket_fence in proofs/crypto/crypto_kernels.mbt and refresh mirror pins.",
    })
  }
  findings
}

// ============================================================================
// 14. Negative .mbti Secret-Escape, Scalar Debug & Mutable-Global Gate (WD-API-001)
// ============================================================================

///| Return true if `s` contains identifier `ScopedSecretBuffer` or any identifier
/// with prefix `VaultHandle` (e.g. `VaultHandle`, `VaultHandleP256`, `VaultHandleSecp256k1`).
fn has_secret_handle_ident(s : String) -> Bool {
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
      if ident == "ScopedSecretBuffer" || ident.has_prefix("VaultHandle") {
        return true
      }
    } else {
      i = i + 1
    }
  }
  false
}

///| Extract the type receiver immediately preceding `::` in a `pub fn` header, if any.
fn extract_mbti_receiver_type(head : String) -> String {
  let raw = to_fixed_bytes(head)
  let len = raw.length()
  let mut i = 0
  while i + 1 < len {
    if raw[i] == b':' && raw[i + 1] == b':' {
      let mut end = i
      while end > 0 && is_ascii_ws_byte(raw[end - 1]) {
        end = end - 1
      }
      let mut start = end
      while start > 0 && is_word_byte(raw[start - 1]) {
        start = start - 1
      }
      if end > start {
        return slice_ascii(head, start, end)
      }
    }
    i = i + 1
  }
  ""
}

///| Return true if a comment-stripped `.mbti` `pub fn` signature takes
/// `ScopedSecretBuffer` or `VaultHandle*` and returns `-> Bytes` (including `Bytes?`
/// / `Bytes raise ...` / container types holding `Bytes`).
fn mbti_fn_leaks_secret_to_bytes(line : String) -> Bool {
  let t = trim_ascii(line)
  if !(t.has_prefix("pub fn ") || t.has_prefix("pub fn[")) {
    return false
  }
  let raw = to_fixed_bytes(t)
  let len = raw.length()
  // Locate the opening '(' of the parameter list at bracket depth 0
  let mut i = 6
  let mut br_depth = 0
  let mut open_paren = -1
  while i < len {
    let b = raw[i]
    if b == b'[' {
      br_depth = br_depth + 1
    } else if b == b']' && br_depth > 0 {
      br_depth = br_depth - 1
    } else if b == b'(' && br_depth == 0 {
      open_paren = i
      break
    }
    i = i + 1
  }
  if open_paren < 0 {
    return false
  }
  let head = slice_ascii(t, 0, open_paren)
  let mut p_depth = 1
  let mut j = open_paren + 1
  while j < len && p_depth > 0 {
    if raw[j] == b'(' {
      p_depth = p_depth + 1
    } else if raw[j] == b')' {
      p_depth = p_depth - 1
    }
    j = j + 1
  }
  if p_depth != 0 {
    return false
  }
  let close_paren = j - 1
  let params = slice_ascii(t, open_paren + 1, close_paren)
  // Find top-level `->` after the parameter list
  let mut arrow_pos = -1
  let mut k = close_paren + 1
  while k + 1 < len {
    if raw[k] == b'-' && raw[k + 1] == b'>' {
      arrow_pos = k
      break
    }
    k = k + 1
  }
  if arrow_pos < 0 {
    return false
  }
  let ret_part = trim_ascii(slice_bytes_from(t, arrow_pos + 2))
  if !code_has_word(ret_part, "Bytes") {
    return false
  }
  let recv = extract_mbti_receiver_type(head)
  let recv_is_secret = recv == "ScopedSecretBuffer" ||
    recv.has_prefix("VaultHandle")
  let takes_secret = (recv_is_secret && code_has_word(params, "Self")) ||
    has_secret_handle_ident(params)
  takes_secret
}

///| Return true if a comment-stripped MoonBit line contains `derive(...Debug...)`
/// (covering `#derive(Debug)`, `#derive(Eq, Debug)`, `#derive(Eq, @debug.Debug)`,
/// and trailing `derive(Debug)`).
fn mbt_line_has_derive_debug(code : String) -> Bool {
  let raw = to_fixed_bytes(code)
  let len = raw.length()
  let kw = to_fixed_bytes("derive")
  let mut i = 0
  while i + 6 <= len {
    if bytes_match_at(raw, i, kw) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + 6 == len || !is_word_byte(raw[i + 6])) {
      let mut p = i + 6
      while p < len && is_ascii_ws_byte(raw[p]) {
        p = p + 1
      }
      if p < len && raw[p] == b'(' {
        let arg_start = p + 1
        let mut depth = 1
        let mut q = arg_start
        while q < len && depth > 0 {
          if raw[q] == b'(' {
            depth = depth + 1
          } else if raw[q] == b')' {
            depth = depth - 1
          }
          q = q + 1
        }
        let inner = slice_ascii(code, arg_start, if depth == 0 { q - 1 } else { q })
        if code_has_word(inner, "Debug") {
          return true
        }
      }
    }
    i = i + 1
  }
  false
}

///| Extract the struct identifier immediately following the keyword `struct`, if any.
fn extract_mbt_struct_name(code : String) -> String {
  let raw = to_fixed_bytes(code)
  let len = raw.length()
  let kw = to_fixed_bytes("struct")
  let mut i = 0
  while i + 6 <= len {
    if bytes_match_at(raw, i, kw) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + 6 == len || !is_word_byte(raw[i + 6])) {
      let mut p = i + 6
      while p < len && is_ascii_ws_byte(raw[p]) {
        p = p + 1
      }
      let start = p
      while p < len && is_word_byte(raw[p]) {
        p = p + 1
      }
      if p > start {
        return slice_ascii(code, start, p)
      }
    }
    i = i + 1
  }
  ""
}

///| Return true if `name` is one of the scalar types requiring redacted `Debug`.
fn is_redacted_scalar_struct(name : String) -> Bool {
  name == "FnSecp256k1" ||
  name == "NonZeroScalarSecp256k1" ||
  name == "FnP256" ||
  name == "NonZeroScalarP256"
}

///| Check a single MoonBit struct field line for a publicly exposed mutable
/// `Array[ChainOp]` or `FixedArray[ChainOp]` (not `priv`, not `ReadOnlyArray`).
fn field_exposes_mutable_chain_ops(field_stmt : String) -> Bool {
  let t = trim_ascii(field_stmt)
  if t == "" {
    return false
  }
  if first_ws_token(t) == "priv" {
    return false
  }
  // Find ':' separating field name and field type
  let raw = to_fixed_bytes(t)
  let mut colon = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b':' {
      colon = i
      break
    }
  }
  if colon < 0 {
    return false
  }
  let ty = trim_ascii(slice_bytes_from(t, colon + 1))
  let has_mut_array = code_has_word(ty, "Array") ||
    code_has_word(ty, "FixedArray")
  has_mut_array && code_has_word(ty, "ChainOp")
}

///| 14. Negative `.mbti` Secret-Escape, Scalar Debug & Mutable-Global Gate (`WD-API-001`, HIGH):
/// - `libs/crypto_ffi/pkg.generated.mbti`: rejects any public function taking
///   `ScopedSecretBuffer` or `VaultHandle*` and returning `-> Bytes` (catches `read_bytes`).
/// - `libs/crypto_field/{secp256k1,p256}.mbt`: rejects `#derive(...Debug...)` on
///   `FnSecp256k1`, `NonZeroScalarSecp256k1`, `FnP256`, `NonZeroScalarP256`.
/// - `libs/crypto_field/params.mbt`: rejects publicly exposed mutable `Array[ChainOp]`
///   on `pub(all) struct AdditionChain` / `pub struct AdditionChain`.
pub fn check_negative_crypto_api(
  path : String,
  content : String,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  let violations : Array[String] = []

  if norm == "libs/crypto_ffi/pkg.generated.mbti" {
    let lines = split_lines(content)
    for idx = 0; idx < lines.length(); idx = idx + 1 {
      let clean = strip_mbt_literals_and_comments(lines[idx])
      if mbti_fn_leaks_secret_to_bytes(clean) {
        violations.push(
          "line " +
          (idx + 1).to_string() +
          ": public secret handle API returns immutable Bytes (" +
          trim_ascii(clean) +
          ")",
        )
      }
    }
  } else if norm == "libs/crypto_field/secp256k1.mbt" ||
    norm == "libs/crypto_field/p256.mbt" {
    let lines = split_lines(content)
    let mut pending_derive_debug = false
    let mut i = 0
    while i < lines.length() {
      let code = trim_ascii(strip_mbt_literals_and_comments(lines[i]))
      if code == "" {
        i = i + 1
        continue
      }
      if code.has_prefix("#") && !code_has_word(code, "struct") {
        if mbt_line_has_derive_debug(code) {
          pending_derive_debug = true
        }
        i = i + 1
        continue
      }
      if code_has_word(code, "struct") {
        let sname = extract_mbt_struct_name(code)
        if is_redacted_scalar_struct(sname) {
          if pending_derive_debug || mbt_line_has_derive_debug(code) {
            violations.push(
              "line " +
              (i + 1).to_string() +
              ": " +
              sname +
              " uses #derive(...Debug...) instead of redacted Debug",
            )
          }
          // Also inspect the struct's closing '}' line for trailing `derive(Debug)`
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
                violations.push(
                  "line " +
                  (k + 1).to_string() +
                  ": " +
                  sname +
                  " uses trailing derive(...Debug...) instead of redacted Debug",
                )
              }
              break
            }
            k = k + 1
          }
        }
        pending_derive_debug = false
        i = i + 1
        continue
      }
      pending_derive_debug = false
      i = i + 1
    }
  } else if norm == "libs/crypto_field/params.mbt" {
    let lines = split_lines(content)
    let mut i = 0
    while i < lines.length() {
      let code = trim_ascii(strip_mbt_literals_and_comments(lines[i]))
      if code_has_word(code, "struct") &&
        extract_mbt_struct_name(code) == "AdditionChain" {
        let compact = compact_ascii_ws(code)
        let is_pub_exposed = compact.contains("pub(all)") ||
          code_has_word(code, "pub")
        if is_pub_exposed {
          // Collect struct body between matching '{' and '}'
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
          // Split collected body on '\n' and ';'
          let body_str = bytes_array_to_string(body_bytes)
          let b_raw = to_fixed_bytes(body_str)
          let mut seg_start = 0
          for p = 0; p <= b_raw.length(); p = p + 1 {
            if p == b_raw.length() || b_raw[p] == b'\n' || b_raw[p] == b';' {
              let seg = slice_ascii(body_str, seg_start, p)
              if field_exposes_mutable_chain_ops(seg) {
                violations.push(
                  "line " +
                  (i + 1).to_string() +
                  ": public struct AdditionChain exposes mutable Array[ChainOp] (" +
                  trim_ascii(seg) +
                  ")",
                )
              }
              seg_start = p + 1
            }
          }
        }
      }
      i = i + 1
    }
  } else {
    return []
  }

  if violations.length() == 0 {
    return []
  }
  let sb = StringBuilder()
  sb.write_string(norm)
  sb.write_string(": ")
  sb.write_string(violations.length().to_string())
  sb.write_string(" violation(s); ")
  let lim = if violations.length() > 6 { 6 } else { violations.length() }
  for idx = 0; idx < lim; idx = idx + 1 {
    if idx > 0 {
      sb.write_string("; ")
    }
    sb.write_string(violations[idx])
  }
  if violations.length() > lim {
    sb.write_string(" (+")
    sb.write_string((violations.length() - lim).to_string())
    sb.write_string(" more)")
  }
  [
    {
      id: "WD-API-001",
      category: "crypto-negative-api",
      severity: Severity::High,
      title: "Negative crypto API regression (secret Bytes escape, unredacted scalar Debug, or mutable AdditionChain)",
      evidence: sb.to_string(),
      remediation: "Keep guarded secret handles free of `-> Bytes` escape APIs, implement redacted `Debug` on secp256k1/P-256 scalar types, and keep `AdditionChain.ops` private or read-only.",
    },
  ]
}

// ============================================================================
// 15. Fail-Closed Error-Discard & Shell-Loop Gate (WD-ERR-001)
// ============================================================================

///| Return true if a comment-stripped MoonBit statement discards a call matching
/// `needle` via `let _ = ...` (including `let _ : T = ...` and line-wrapped `=`)
/// or `ignore(...)`.
fn mbt_discards_call(
  clean_line : String,
  next_clean_line : String,
  needle : String,
) -> Bool {
  let t = trim_ascii(clean_line)
  if t == "" {
    return false
  }
  let combined = if t.has_suffix("=") {
    t + " " + trim_ascii(next_clean_line)
  } else {
    t
  }
  if !combined.contains(needle) {
    return false
  }
  // Check `let _ = ...` / `let _ : Type = ...`
  let raw = to_fixed_bytes(combined)
  let len = raw.length()
  let kw_let = to_fixed_bytes("let")
  let kw_ignore = to_fixed_bytes("ignore")
  let mut i = 0
  while i < len {
    if i + 3 <= len &&
      bytes_match_at(raw, i, kw_let) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + 3 == len || !is_word_byte(raw[i + 3])) {
      let mut p = i + 3
      while p < len && is_ascii_ws_byte(raw[p]) {
        p = p + 1
      }
      if p < len &&
        raw[p] == b'_' &&
        (p + 1 == len || !is_word_byte(raw[p + 1])) {
        // Optional type annotation `: Type` before `=`
        let mut q = p + 1
        while q < len && raw[q] != b'=' && raw[q] != b';' {
          q = q + 1
        }
        if q < len &&
          raw[q] == b'=' &&
          (q + 1 == len || raw[q + 1] != b'=') {
          let rhs = slice_bytes_from(combined, q + 1)
          if rhs.contains(needle) {
            return true
          }
        }
      }
    }
    if i + 6 <= len &&
      bytes_match_at(raw, i, kw_ignore) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + 6 == len || !is_word_byte(raw[i + 6])) {
      let mut p = i + 6
      while p < len && is_ascii_ws_byte(raw[p]) {
        p = p + 1
      }
      if p < len && raw[p] == b'(' {
        let mut depth = 1
        let mut q = p + 1
        while q < len && depth > 0 {
          if raw[q] == b'(' {
            depth = depth + 1
          } else if raw[q] == b')' {
            depth = depth - 1
          }
          q = q + 1
        }
        let args = slice_ascii(combined, p + 1, if depth == 0 { q - 1 } else { q })
        if args.contains(needle) {
          return true
        }
      }
    }
    i = i + 1
  }
  false
}

///| Check if `compact` (whitespace-free C line) contains `(void)<ident>` with a
/// word boundary immediately after `<ident>`.
fn compact_c_has_void_cast(compact : String, ident : String) -> Bool {
  let needle = "(void)" + ident
  let raw = to_fixed_bytes(compact)
  let nb = to_fixed_bytes(needle)
  let len = raw.length()
  let nlen = nb.length()
  let mut i = 0
  while i + nlen <= len {
    if bytes_match_at(raw, i, nb) {
      let next_ok = i + nlen == len || !is_word_byte(raw[i + nlen])
      if next_ok {
        return true
      }
    }
    i = i + 1
  }
  false
}

///| Extract the LHS variable identifier if a C line assigns `ftruncate(...)` to a variable.
fn extract_c_ftruncate_assigned_var(line : String) -> String {
  if !code_has_word(line, "ftruncate") {
    return ""
  }
  let eq_pos = find_single_assign_eq(line)
  if eq_pos <= 0 {
    return ""
  }
  let rhs = trim_ascii(slice_bytes_from(line, eq_pos + 1))
  if !rhs.has_prefix("ftruncate") {
    return ""
  }
  let rhs_raw = to_fixed_bytes(rhs)
  let mut p = 9
  while p < rhs_raw.length() && is_ascii_ws_byte(rhs_raw[p]) {
    p = p + 1
  }
  if p >= rhs_raw.length() || rhs_raw[p] != b'(' {
    return ""
  }
  let lhs = trim_ascii(slice_ascii(line, 0, eq_pos))
  let lb = to_fixed_bytes(lhs)
  let mut end = lb.length()
  while end > 0 && is_ascii_ws_byte(lb[end - 1]) {
    end = end - 1
  }
  let mut start = end
  while start > 0 && is_word_byte(lb[start - 1]) {
    start = start - 1
  }
  if end > start {
    slice_ascii(lhs, start, end)
  } else {
    ""
  }
}

///| Return true if a comment-stripped C line is a bare unchecked `ftruncate(...)`
/// call statement (neither assigned, compared, nor nested inside `if`/`while`/`return`).
fn is_bare_unchecked_ftruncate_line(
  line : String,
  prev_nonempty_line : String,
) -> Bool {
  let t = trim_ascii(line)
  if !t.has_prefix("ftruncate") {
    return false
  }
  let raw = to_fixed_bytes(t)
  let mut p = 9
  while p < raw.length() && is_ascii_ws_byte(raw[p]) {
    p = p + 1
  }
  if p >= raw.length() || raw[p] != b'(' {
    return false
  }
  // If previous line ended with an unfinished condition/assignment, not a bare statement
  let prev = trim_ascii(prev_nonempty_line)
  if prev.has_suffix("(") ||
    prev.has_suffix("&&") ||
    prev.has_suffix("||") ||
    prev.has_suffix("=") ||
    prev.has_suffix("!") ||
    prev.has_suffix("?") {
    return false
  }
  // Find matching ')' for `ftruncate(...)`
  let mut depth = 1
  let mut q = p + 1
  while q < raw.length() && depth > 0 {
    if raw[q] == b'(' {
      depth = depth + 1
    } else if raw[q] == b')' {
      depth = depth - 1
    }
    q = q + 1
  }
  if depth != 0 {
    return false
  }
  let tail = trim_ascii(slice_bytes_from(t, q))
  tail == ";" || tail == ""
}

///| Find the byte index of the first standalone word `word` in `s` at or after `from`, or -1.
fn find_word_from(s : String, word : String, from : Int) -> Int {
  let raw = to_fixed_bytes(s)
  let nb = to_fixed_bytes(word)
  let len = raw.length()
  let nlen = nb.length()
  if nlen == 0 || from < 0 {
    return -1
  }
  let mut i = from
  let mut in_sq = false
  let mut in_dq = false
  let mut esc = false
  while i < len {
    let b = raw[i]
    if in_sq {
      if b == b'\'' {
        in_sq = false
      }
      i = i + 1
      continue
    }
    if in_dq {
      if esc {
        esc = false
      } else if b == b'\\' {
        esc = true
      } else if b == b'"' {
        in_dq = false
      }
      i = i + 1
      continue
    }
    if b == b'\'' {
      in_sq = true
      i = i + 1
      continue
    }
    if b == b'"' {
      in_dq = true
      i = i + 1
      continue
    }
    if i + nlen <= len &&
      bytes_match_at(raw, i, nb) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + nlen == len || !is_word_byte(raw[i + nlen])) {
      return i
    }
    i = i + 1
  }
  -1
}

///| Check whether a Makefile target header defines at least one `check-*` target.
fn extract_check_target_name(line : String) -> String {
  let t = trim_ascii(line)
  if t == "" || t.has_prefix("#") || t.has_prefix(".") {
    return ""
  }
  let raw = to_fixed_bytes(t)
  let len = raw.length()
  let mut colon = -1
  for i = 0; i < len; i = i + 1 {
    if raw[i] == b'=' {
      return ""
    }
    if raw[i] == b':' {
      if i + 1 < len && raw[i + 1] == b'=' {
        return ""
      }
      colon = i
      break
    }
  }
  if colon <= 0 {
    return ""
  }
  let lhs = trim_ascii(slice_ascii(t, 0, colon))
  // Split target list on whitespace; return the first `check-*` target name if any
  let lb = to_fixed_bytes(lhs)
  let mut i = 0
  while i < lb.length() {
    while i < lb.length() && is_ascii_ws_byte(lb[i]) {
      i = i + 1
    }
    let start = i
    while i < lb.length() && !is_ascii_ws_byte(lb[i]) {
      i = i + 1
    }
    if i > start {
      let tok = slice_ascii(lhs, start, i)
      if tok.has_prefix("check-") {
        return tok
      }
    }
  }
  ""
}

///| Return true if a shell statement is purely a variable assignment `VAR=...`.
fn is_shell_var_assign_only(stmt : String) -> Bool {
  let t = trim_ascii(stmt)
  let raw = to_fixed_bytes(t)
  if raw.length() == 0 || !is_word_byte(raw[0]) || is_ascii_digit(raw[0]) {
    return false
  }
  let mut i = 0
  while i < raw.length() && is_word_byte(raw[i]) {
    i = i + 1
  }
  if i >= raw.length() || raw[i] != b'=' {
    return false
  }
  // Ensure there is no unquoted space after the assignment (which would mean `VAR=val cmd`)
  let mut in_sq = false
  let mut in_dq = false
  let mut esc = false
  for k = i + 1; k < raw.length(); k = k + 1 {
    let b = raw[k]
    if in_sq {
      if b == b'\'' {
        in_sq = false
      }
    } else if in_dq {
      if esc {
        esc = false
      } else if b == b'\\' {
        esc = true
      } else if b == b'"' {
        in_dq = false
      }
    } else if b == b'\'' {
      in_sq = true
    } else if b == b'"' {
      in_dq = true
    } else if b == b' ' || b == b'\t' {
      return false
    }
  }
  true
}

///| Return true if a shell statement guards failures with `|| exit 1` or `|| { ... exit 1`.
fn shell_stmt_has_or_exit(stmt : String) -> Bool {
  let raw = to_fixed_bytes(stmt)
  let len = raw.length()
  let mut i = 0
  while i + 1 < len {
    if raw[i] == b'|' && raw[i + 1] == b'|' {
      let tail = slice_bytes_from(stmt, i + 2)
      if code_has_word(tail, "exit") {
        return true
      }
    }
    i = i + 1
  }
  false
}

///| Inspect a joined Makefile shell recipe invocation inside a `check-*` target.
/// Returns true if it contains a `for ... in ... do ... done` loop that lacks
/// `set -euo pipefail` before the loop AND has at least one command inside the
/// loop body lacking `|| exit 1`.
fn check_makefile_recipe_unchecked_for_loop(cmd : String) -> Bool {
  let for_pos = find_word_from(cmd, "for", 0)
  if for_pos < 0 {
    return false
  }
  let do_pos = find_word_from(cmd, "do", for_pos + 3)
  if do_pos < 0 {
    return false
  }
  let done_pos = find_word_from(cmd, "done", do_pos + 2)
  if done_pos < 0 {
    return false
  }
  // Check whether `set -euo pipefail` is active before the first `for` loop
  let prefix = slice_ascii(cmd, 0, for_pos)
  if prefix.contains("set -euo pipefail") {
    return false
  }
  // Inspect every `for ... do ... done` loop in this recipe invocation
  let mut search_pos = for_pos
  while search_pos >= 0 {
    let cur_do = find_word_from(cmd, "do", search_pos + 3)
    if cur_do < 0 {
      break
    }
    let cur_done = find_word_from(cmd, "done", cur_do + 2)
    if cur_done < 0 {
      break
    }
    let body = slice_ascii(cmd, cur_do + 2, cur_done)
    let raw = to_fixed_bytes(body)
    let mut seg_start = 0
    let mut in_sq = false
    let mut in_dq = false
    let mut esc = false
    let mut brace_depth = 0
    for i = 0; i <= raw.length(); i = i + 1 {
      let at_end = i == raw.length()
      if !at_end {
        let b = raw[i]
        if in_sq {
          if b == b'\'' {
            in_sq = false
          }
          continue
        }
        if in_dq {
          if esc {
            esc = false
          } else if b == b'\\' {
            esc = true
          } else if b == b'"' {
            in_dq = false
          }
          continue
        }
        if b == b'\'' {
          in_sq = true
          continue
        }
        if b == b'"' {
          in_dq = true
          continue
        }
        if b == b'{' {
          brace_depth = brace_depth + 1
          continue
        }
        if b == b'}' && brace_depth > 0 {
          brace_depth = brace_depth - 1
          continue
        }
        if b != b';' || brace_depth > 0 {
          continue
        }
      }
      let stmt = trim_ascii(slice_ascii(body, seg_start, i))
      seg_start = i + 1
      if stmt == "" || is_shell_var_assign_only(stmt) {
        continue
      }
      if !shell_stmt_has_or_exit(stmt) {
        return true
      }
    }
    search_pos = find_word_from(cmd, "for", cur_done + 4)
  }
  false
}

///| 15. Fail-Closed Error-Discard & Shell-Loop Gate (`WD-ERR-001`, HIGH):
/// - `libs/crypto_ffi/secret_arena.mbt`: rejects silent discards (`let _ = ffi_secret_wipe*`
///   or `ignore(ffi_secret_wipe*)`).
/// - `libs/crypto_curve/fast_*.mbt` (non-test): rejects silent discards (`let _ = *.load_into(`
///   or `ignore(*.load_into()`).
/// - `libs/crypto_custody/custody_fs_stub.c`: rejects `(void)_tr`, `(void)ftruncate(`,
///   assigned-then-void-cast `ftruncate`, and bare unchecked `ftruncate(...)` calls.
/// - `libs/crypto_jasmin/Makefile`: rejects `for` loops in `check-*` targets lacking
///   `set -euo pipefail` or `|| exit 1` on loop commands.
pub fn check_error_discard_and_shell_loops(
  path : String,
  content : String,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  let violations : Array[String] = []

  if norm == "libs/crypto_ffi/secret_arena.mbt" {
    let lines = split_lines(content)
    let clean : Array[String] = []
    for line in lines {
      clean.push(strip_mbt_literals_and_comments(line))
    }
    for i = 0; i < clean.length(); i = i + 1 {
      let nxt = if i + 1 < clean.length() { clean[i + 1] } else { "" }
      if mbt_discards_call(clean[i], nxt, "ffi_secret_wipe") {
        violations.push(
          "line " +
          (i + 1).to_string() +
          ": silent discard of ffi_secret_wipe* return status",
        )
      }
    }
  } else if norm.has_prefix("libs/crypto_curve/fast_") &&
    norm.has_suffix(".mbt") &&
    !norm.has_suffix("_test.mbt") &&
    !norm.has_suffix("_wbtest.mbt") {
    let lines = split_lines(content)
    let clean : Array[String] = []
    for line in lines {
      clean.push(strip_mbt_literals_and_comments(line))
    }
    for i = 0; i < clean.length(); i = i + 1 {
      let nxt = if i + 1 < clean.length() { clean[i + 1] } else { "" }
      if mbt_discards_call(clean[i], nxt, ".load_into(") {
        violations.push(
          "line " +
          (i + 1).to_string() +
          ": silent discard of .load_into(...) boolean bounds status",
        )
      }
    }
  } else if norm == "libs/crypto_custody/custody_fs_stub.c" {
    let c_lines = strip_abi_comments(content)
    let assigned_vars : Array[(String, Int)] = []
    let mut prev_nonempty = ""
    for i = 0; i < c_lines.length(); i = i + 1 {
      let line = c_lines[i]
      let compact = compact_ascii_ws(line)
      if compact_c_has_void_cast(compact, "_tr") {
        violations.push(
          "line " + (i + 1).to_string() + ": discarded ftruncate status via (void)_tr",
        )
      }
      if compact.contains("(void)ftruncate(") {
        violations.push(
          "line " + (i + 1).to_string() + ": discarded ftruncate status via (void)ftruncate(...)",
        )
      }
      if is_bare_unchecked_ftruncate_line(line, prev_nonempty) {
        violations.push(
          "line " + (i + 1).to_string() + ": bare unchecked ftruncate(...) return value",
        )
      }
      let av = extract_c_ftruncate_assigned_var(line)
      if av != "" && av != "_tr" {
        assigned_vars.push((av, i + 1))
      }
      if trim_ascii(line) != "" {
        prev_nonempty = line
      }
    }
    for pair in assigned_vars {
      let (vname, def_line) = pair
      for i = 0; i < c_lines.length(); i = i + 1 {
        let compact = compact_ascii_ws(c_lines[i])
        if compact_c_has_void_cast(compact, vname) {
          violations.push(
            "line " +
            (i + 1).to_string() +
            ": ftruncate result '" +
            vname +
            "' (line " +
            def_line.to_string() +
            ") discarded via (void)" +
            vname,
          )
          break
        }
      }
    }
  } else if norm == "libs/crypto_jasmin/Makefile" {
    let lines = split_lines(content)
    let mut current_check_target = ""
    let mut i = 0
    while i < lines.length() {
      let line = lines[i]
      if line.has_prefix("\t") {
        let start_line = i + 1
        let sb_cmd = StringBuilder()
        let mut cur = line
        while true {
          let trimmed_end = trim_ascii(cur)
          if trimmed_end.has_suffix("\\") && i + 1 < lines.length() {
            // Strip trailing backslash and append next continuation line
            let rb = to_fixed_bytes(trimmed_end)
            sb_cmd.write_string(slice_ascii(trimmed_end, 0, rb.length() - 1))
            sb_cmd.write_char(' ')
            i = i + 1
            cur = lines[i]
          } else {
            sb_cmd.write_string(trimmed_end)
            break
          }
        }
        if current_check_target != "" {
          let cmd = sb_cmd.to_string()
          if check_makefile_recipe_unchecked_for_loop(cmd) {
            violations.push(
              "line " +
              start_line.to_string() +
              ": target '" +
              current_check_target +
              "' has for loop lacking 'set -euo pipefail' or '|| exit 1'",
            )
          }
        }
        i = i + 1
        continue
      }
      let t = trim_ascii(line)
      if t == "" ||
        t.has_prefix("#") ||
        t.has_prefix("ifeq") ||
        t.has_prefix("ifneq") ||
        t.has_prefix("ifdef") ||
        t.has_prefix("ifndef") ||
        t.has_prefix("else") ||
        t.has_prefix("endif") {
        i = i + 1
        continue
      }
      current_check_target = extract_check_target_name(line)
      i = i + 1
    }
  } else {
    return []
  }

  if violations.length() == 0 {
    return []
  }
  let sb = StringBuilder()
  sb.write_string(norm)
  sb.write_string(": ")
  sb.write_string(violations.length().to_string())
  sb.write_string(" violation(s); ")
  let lim = if violations.length() > 6 { 6 } else { violations.length() }
  for idx = 0; idx < lim; idx = idx + 1 {
    if idx > 0 {
      sb.write_string("; ")
    }
    sb.write_string(violations[idx])
  }
  if violations.length() > lim {
    sb.write_string(" (+")
    sb.write_string((violations.length() - lim).to_string())
    sb.write_string(" more)")
  }
  [
    {
      id: "WD-ERR-001",
      category: "crypto-error-discard",
      severity: Severity::High,
      title: "Fail-closed error-status discard or unchecked Makefile check-* shell loop detected",
      evidence: sb.to_string(),
      remediation: "Check and propagate every ffi_secret_wipe*, load_into, and ftruncate status fail-closed, and guard all Makefile check-* for loops with `set -euo pipefail` or `|| exit 1`.",
    },
  ]
}

// ============================================================================
// 16. Secret-Workspace Stack-Escape Static Check (WD-ARENA-001)
// ============================================================================

///| Return true if C code calls `fn_name(...)` (exact word followed by optional space and `(`).
fn c_code_has_call(body : String, fn_name : String) -> Bool {
  let raw = to_fixed_bytes(body)
  let nb = to_fixed_bytes(fn_name)
  let len = raw.length()
  let nlen = nb.length()
  let mut i = 0
  while i + nlen <= len {
    if bytes_match_at(raw, i, nb) &&
      (i == 0 || !is_word_byte(raw[i - 1])) &&
      (i + nlen == len || !is_word_byte(raw[i + nlen])) {
      let mut p = i + nlen
      while p < len && is_ascii_ws_byte(raw[p]) {
        p = p + 1
      }
      if p < len && raw[p] == b'(' {
        return true
      }
    }
    i = i + 1
  }
  false
}

///| Strip leading C storage/type qualifiers (`const`, `static`, `volatile`, `register`)
/// and return the remaining statement text.
fn strip_c_decl_qualifiers(stmt : String) -> String {
  let mut cur = trim_ascii(stmt)
  while true {
    let tok = first_ws_token(cur)
    if tok == "const" ||
      tok == "static" ||
      tok == "volatile" ||
      tok == "register" {
      cur = trim_ascii(slice_bytes_from(cur, tok.length()))
    } else {
      break
    }
  }
  cur
}

///| Scan a guarded C workspace function body for local stack-allocated secret arrays
/// (`uint8_t x[32]`, `K[32]`, `V[32]`, `k_out[32]`, `uint32_t w[64]`, `uint64_t d[4]`, etc.)
/// or local stack workspace structs (`sha256_ctx_t`, `sf_hmac_k32_scratch_t`, `sf_sign_workspace_t`).
fn scan_c_workspace_fn_stack_escapes(
  fn_name : String,
  body : String,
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
        // Initializer brace iff already inside an initializer or immediately preceded by '='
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
    // Strip leading labels or control keywords if any preceded a declaration on same segment
    let clean_stmt = strip_c_decl_qualifiers(stmt)
    let first = first_ws_token(clean_stmt)
    if first == "sha256_ctx_t" ||
      first == "sf_hmac_k32_scratch_t" ||
      first == "sf_sign_workspace_t" {
      let rest = trim_ascii(slice_bytes_from(clean_stmt, first.length()))
      if rest != "" && !rest.has_prefix("*") {
        out.push(
          fn_name +
          " declares stack workspace struct '" +
          first +
          "' instead of mlocked sf_sign_workspace_t pointer",
        )
      }
      continue
    }
    if first == "uint8_t" || first == "uint32_t" || first == "uint64_t" {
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
            // Allow only public curve order `uint64_t order[4]`
            let is_public_order = first == "uint64_t" && ident == "order"
            if !is_public_order {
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

///| 16. Secret-Workspace Stack-Escape Static Check (`WD-ARENA-001`, HIGH):
/// - `libs/crypto_ffi/csrc/mbcrypto.h`: requires `MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES >= 768U`.
/// - `libs/crypto_ffi/csrc/mbcrypto.c`: verifies guarded workspace functions
///   (`sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl`, `mbcrypto_hmac_sha256_k32_ws`,
///   and when present `mbcrypto_rfc6979_sha256_derive_k_domain_impl` and
///   `sha256_compress_sw_ws`) have ZERO local stack secret arrays
///   (`uint8_t x[32]`/`K[32]`/`V[32]`/`k_out[32]`, `uint32_t w[64]`, etc.),
///   ZERO local stack workspace structs (`sha256_ctx_t`, `sf_hmac_k32_scratch_t`,
///   `sf_sign_workspace_t`), and use only workspace-backed `*_ws` SHA/HMAC helpers.
pub fn check_secret_workspace_stack_escape(
  path : String,
  content : String,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  let violations : Array[String] = []

  if norm == "libs/crypto_ffi/csrc/mbcrypto.h" {
    let h_lines = strip_abi_comments(content)
    match
      extract_named_uint_def(h_lines, ["MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES"]) {
      None =>
        violations.push(
          "missing #define MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES (>= 768U)",
        )
      Some(v) =>
        if v < 768U {
          violations.push(
            "MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES=" +
            v.to_string() +
            "U is below required 768U guarded workspace floor",
          )
        }
    }
  } else if norm == "libs/crypto_ffi/csrc/mbcrypto.c" {
    let c_lines = strip_abi_comments(content)
    match
      extract_named_uint_def(c_lines, ["MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES"]) {
      Some(v) =>
        if v < 768U {
          violations.push(
            "MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES=" +
            v.to_string() +
            "U is below required 768U guarded workspace floor",
          )
        }
      None => ()
    }
    match
      extract_c_fn_body(c_lines, "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl") {
      None =>
        violations.push(
          "missing sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl definition",
        )
      Some(body) => {
        for v in scan_c_workspace_fn_stack_escapes(
          "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl",
          body,
        ) {
          violations.push(v)
        }
        if !c_code_has_call(body, "mbcrypto_hmac_sha256_k32_ws") {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl omits workspace-backed mbcrypto_hmac_sha256_k32_ws",
          )
        }
        if c_code_has_call(body, "mbcrypto_hmac_sha256_k32") ||
          c_code_has_call(body, "sha256_update") ||
          c_code_has_call(body, "sha256_final") {
          violations.push(
            "sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl calls non-workspace stack SHA/HMAC helper",
          )
        }
      }
    }
    match extract_c_fn_body(c_lines, "mbcrypto_hmac_sha256_k32_ws") {
      None => violations.push("missing mbcrypto_hmac_sha256_k32_ws definition")
      Some(body) => {
        for v in scan_c_workspace_fn_stack_escapes(
          "mbcrypto_hmac_sha256_k32_ws",
          body,
        ) {
          violations.push(v)
        }
        if !c_code_has_call(body, "sha256_update_ws") ||
          !c_code_has_call(body, "sha256_final_ws") {
          violations.push(
            "mbcrypto_hmac_sha256_k32_ws omits sha256_update_ws/sha256_final_ws",
          )
        }
        if c_code_has_call(body, "sha256_update") ||
          c_code_has_call(body, "sha256_final") ||
          c_code_has_call(body, "sha256_compress_sw") {
          violations.push(
            "mbcrypto_hmac_sha256_k32_ws calls non-workspace stack SHA-256 helper",
          )
        }
      }
    }
    match
      extract_c_fn_body(c_lines, "mbcrypto_rfc6979_sha256_derive_k_domain_impl") {
      None => ()
      Some(body) => {
        for v in scan_c_workspace_fn_stack_escapes(
          "mbcrypto_rfc6979_sha256_derive_k_domain_impl",
          body,
        ) {
          violations.push(v)
        }
        if !c_code_has_call(body, "mbcrypto_hmac_sha256_k32_ws") {
          violations.push(
            "mbcrypto_rfc6979_sha256_derive_k_domain_impl omits workspace-backed mbcrypto_hmac_sha256_k32_ws",
          )
        }
        if c_code_has_call(body, "mbcrypto_hmac_sha256_k32") ||
          c_code_has_call(body, "sha256_update") ||
          c_code_has_call(body, "sha256_final") {
          violations.push(
            "mbcrypto_rfc6979_sha256_derive_k_domain_impl calls non-workspace stack SHA/HMAC helper",
          )
        }
      }
    }
    match extract_c_fn_body(c_lines, "sha256_compress_sw_ws") {
      None => ()
      Some(body) =>
        for v in scan_c_workspace_fn_stack_escapes(
          "sha256_compress_sw_ws",
          body,
        ) {
          violations.push(v)
        }
    }
  } else {
    return []
  }

  if violations.length() == 0 {
    return []
  }
  let sb = StringBuilder()
  sb.write_string(norm)
  sb.write_string(": ")
  sb.write_string(violations.length().to_string())
  sb.write_string(" violation(s); ")
  let lim = if violations.length() > 6 { 6 } else { violations.length() }
  for idx = 0; idx < lim; idx = idx + 1 {
    if idx > 0 {
      sb.write_string("; ")
    }
    sb.write_string(violations[idx])
  }
  if violations.length() > lim {
    sb.write_string(" (+")
    sb.write_string((violations.length() - lim).to_string())
    sb.write_string(" more)")
  }
  [
    {
      id: "WD-ARENA-001",
      category: "crypto-arena-hygiene",
      severity: Severity::High,
      title: "Guarded secret-workspace stack-escape or scratch-slot floor regression",
      evidence: sb.to_string(),
      remediation: "Keep MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES >= 768U and store all signing/DRBG/HMAC/SHA-256 secret intermediates strictly in mlocked sf_sign_workspace_t.",
    },
  ]
}
