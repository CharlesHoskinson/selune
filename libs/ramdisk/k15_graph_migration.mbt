///|
/// K15 Tree-Versioned ~80k-Node Graph Admission & RAM-Cap Partitioning (`SRC-065`),
/// Pure-MoonBit Versioned `ontology-v2.yaml` (v2.6.0) Parser & Validator (`SRC-066`),
/// Event-Derived K15 Instance State & Settled Program Queries (`SRC-067`),
/// Agent-Neutral Zero-Secret CLI Filter (`SRC-068`),
/// and Deterministic K15 Migration Preview, Parity Diff & Scratch Cutover (`SRC-069`, `SRC-070`).

// ============================================================================
// Constants & Shared Pure Helpers (`k15m_` prefix for all private helpers)
// ============================================================================

///|
pub const K15_DEFAULT_ONTOLOGY_VERSION : String = "2.6.0"

///|
pub const K15_GRAPH_HOT_BYTES_PER_NODE_EST : Int64 = 1024L

///|
pub const K15_GRAPH_HOT_BYTES_PER_EDGE_EST : Int64 = 256L

///|
pub const K15_GRAPH_DEFAULT_PAGE_SIZE : Int = 64

///|
pub const K15_GRAPH_MAX_PAGE_SIZE : Int = 2048

///|
pub const K15_CLI_CONTRACT_SCHEMA_VERSION : String = "k15-cli-contract/1"

///|
fn k15m_is_ascii_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn k15m_is_hex_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
}

///|
fn k15m_is_alnum_token_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') ||
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  c == '_' ||
  c == '-' ||
  c == '.'
}

///|
fn k15m_is_ascii_alnum(c : Char) -> Bool {
  (c >= '0' && c <= '9') ||
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z')
}

///|
fn k15m_is_word_char(c : Char) -> Bool {
  k15m_is_ascii_alnum(c) || c == '_'
}

///|
fn k15m_is_lower_alpha(c : Char) -> Bool {
  c >= 'a' && c <= 'z'
}

///|
fn k15m_to_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    if c >= 'A' && c <= 'Z' {
      sb.write_char(Int::unsafe_to_char(c.to_int() + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn k15m_trim(s : String) -> String {
  let cs = s.to_array()
  let mut start = 0
  let mut end = cs.length()
  while start < end && k15m_is_ascii_space(cs[start]) {
    start = start + 1
  }
  while end > start && k15m_is_ascii_space(cs[end - 1]) {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(cs[i])
  }
  sb.to_string()
}

///|
fn k15m_slice_chars(cs : Array[Char], start : Int, end : Int) -> String {
  let sb = StringBuilder()
  let mut i = if start < 0 { 0 } else { start }
  let lim = if end > cs.length() { cs.length() } else { end }
  while i < lim {
    sb.write_char(cs[i])
    i = i + 1
  }
  sb.to_string()
}

///|
fn k15m_starts_with(s : String, prefix : String) -> Bool {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if pc.length() > sc.length() {
    return false
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return false
    }
  }
  true
}

///|
fn k15m_ends_with(s : String, suffix : String) -> Bool {
  let sc = s.to_array()
  let xc = suffix.to_array()
  if xc.length() > sc.length() {
    return false
  }
  let off = sc.length() - xc.length()
  for i = 0; i < xc.length(); i = i + 1 {
    if sc[off + i] != xc[i] {
      return false
    }
  }
  true
}

///|
fn k15m_find_substr_from(
  hay : Array[Char],
  needle : Array[Char],
  from_idx : Int,
) -> Int {
  if needle.length() == 0 {
    return from_idx
  }
  if needle.length() > hay.length() || from_idx < 0 {
    return -1
  }
  let limit = hay.length() - needle.length()
  for i = from_idx; i <= limit; i = i + 1 {
    let mut ok = true
    for j = 0; j < needle.length(); j = j + 1 {
      if hay[i + j] != needle[j] {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
fn k15m_contains_substr(haystack : String, needle : String) -> Bool {
  k15m_find_substr_from(haystack.to_array(), needle.to_array(), 0) >= 0
}

///|
fn k15m_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let cs = s.to_array()
  let mut sb = StringBuilder()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if c == '\r' {
      if i + 1 < cs.length() && cs[i + 1] == '\n' {
        i = i + 1
      }
      out.push(sb.to_string())
      sb = StringBuilder()
    } else if c == '\n' {
      out.push(sb.to_string())
      sb = StringBuilder()
    } else {
      sb.write_char(c)
    }
    i = i + 1
  }
  out.push(sb.to_string())
  out
}

///|
fn k15m_split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let mut sb = StringBuilder()
  for c in s.to_array() {
    if c == sep {
      out.push(sb.to_string())
      sb = StringBuilder()
    } else {
      sb.write_char(c)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn k15m_join(items : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(items[i])
  }
  sb.to_string()
}

///|
fn k15m_lex_compare(a : String, b : String) -> Int {
  let ac = a.to_array()
  let bc = b.to_array()
  let n = if ac.length() < bc.length() { ac.length() } else { bc.length() }
  for i = 0; i < n; i = i + 1 {
    let ca = ac[i].to_int()
    let cb = bc[i].to_int()
    if ca < cb {
      return -1
    } else if ca > cb {
      return 1
    }
  }
  if ac.length() < bc.length() {
    -1
  } else if ac.length() > bc.length() {
    1
  } else {
    0
  }
}

///|
fn k15m_sort_unique(items : Array[String]) -> Array[String] {
  let copy : Array[String] = []
  for x in items {
    copy.push(x)
  }
  copy.sort_by(k15m_lex_compare)
  let out : Array[String] = []
  for i = 0; i < copy.length(); i = i + 1 {
    if i == 0 || copy[i] != copy[i - 1] {
      out.push(copy[i])
    }
  }
  out
}

///|
fn k15m_is_hex_sha(s : String, min_len : Int, max_len : Int) -> Bool {
  let cs = s.to_array()
  if cs.length() < min_len || cs.length() > max_len {
    return false
  }
  for c in cs {
    if !(k15m_is_hex_char(c)) {
      return false
    }
  }
  true
}

///|
fn k15m_has_disallowed_control_chars(s : String, allow_newlines : Bool) -> Bool {
  for c in s.to_array() {
    let code = c.to_int()
    if code == 0x7F {
      return true
    }
    if code < 0x20 {
      if allow_newlines && (c == '\n' || c == '\r' || c == '\t') {
        continue
      }
      return true
    }
  }
  false
}

///|
fn k15m_parse_i64(s : String) -> Result[Int64, DreamscapeError] {
  let t = k15m_trim(s)
  let cs = t.to_array()
  if cs.length() == 0 {
    return Err(InvalidInput("empty integer"))
  }
  let mut neg = false
  let mut idx = 0
  if cs[0] == '-' {
    neg = true
    idx = 1
  } else if cs[0] == '+' {
    idx = 1
  }
  if idx >= cs.length() {
    return Err(InvalidInput("invalid integer: " + s))
  }
  let mut acc : Int64 = 0L
  while idx < cs.length() {
    let c = cs[idx]
    if c < '0' || c > '9' {
      return Err(InvalidInput("invalid integer digit in: " + s))
    }
    let d = (c.to_int() - '0'.to_int()).to_int64()
    acc = acc * 10L + d
    idx = idx + 1
  }
  Ok(if neg { -acc } else { acc })
}

///|
fn k15m_sql_begin(db : SqlDb) -> Result[Unit, DreamscapeError] {
  db.exec("BEGIN IMMEDIATE;")
}

///|
fn k15m_sql_commit(db : SqlDb) -> Result[Unit, DreamscapeError] {
  db.exec("COMMIT;")
}

///|
fn k15m_sql_rollback(db : SqlDb) -> Unit {
  ignore(db.exec("ROLLBACK;"))
}

// ============================================================================
// Pure-MoonBit Recursive-Descent JSON Parser (`k15m_JsonVal`)
// ============================================================================

///|
priv enum K15mJsonVal {
  K15mJOther
  K15mJInt(Int64)
  K15mJStr(String)
  K15mJArr(Array[K15mJsonVal])
  K15mJObj(Map[String, K15mJsonVal], Array[String])
}

///|
fn k15m_json_skip_ws(cs : Array[Char], pos : Int) -> Int {
  let mut i = pos
  while i < cs.length() && k15m_is_ascii_space(cs[i]) {
    i = i + 1
  }
  i
}

///|
fn k15m_hex_digit_val(c : Char) -> Int {
  if c >= '0' && c <= '9' {
    c.to_int() - '0'.to_int()
  } else if c >= 'a' && c <= 'f' {
    10 + c.to_int() - 'a'.to_int()
  } else if c >= 'A' && c <= 'F' {
    10 + c.to_int() - 'A'.to_int()
  } else {
    -1
  }
}

///|
fn k15m_json_parse_string(
  cs : Array[Char],
  pos : Int,
) -> Result[(String, Int), DreamscapeError] {
  if pos >= cs.length() || cs[pos] != '"' {
    return Err(InvalidInput("expected JSON string"))
  }
  let sb = StringBuilder()
  let mut i = pos + 1
  while i < cs.length() {
    let c = cs[i]
    if c == '"' {
      return Ok((sb.to_string(), i + 1))
    }
    if c == '\\' {
      i = i + 1
      if i >= cs.length() {
        return Err(InvalidInput("unterminated JSON string escape"))
      }
      let esc = cs[i]
      if esc == '"' {
        sb.write_char('"')
      } else if esc == '\\' {
        sb.write_char('\\')
      } else if esc == '/' {
        sb.write_char('/')
      } else if esc == 'b' {
        sb.write_char('\b')
      } else if esc == 'f' {
        sb.write_char(Int::unsafe_to_char(12))
      } else if esc == 'n' {
        sb.write_char('\n')
      } else if esc == 'r' {
        sb.write_char('\r')
      } else if esc == 't' {
        sb.write_char('\t')
      } else if esc == 'u' {
        if i + 4 >= cs.length() {
          return Err(InvalidInput("incomplete JSON \\u escape"))
        }
        let h0 = k15m_hex_digit_val(cs[i + 1])
        let h1 = k15m_hex_digit_val(cs[i + 2])
        let h2 = k15m_hex_digit_val(cs[i + 3])
        let h3 = k15m_hex_digit_val(cs[i + 4])
        if h0 < 0 || h1 < 0 || h2 < 0 || h3 < 0 {
          return Err(InvalidInput("invalid hex in JSON \\u escape"))
        }
        let cp = (h0 << 12) | (h1 << 8) | (h2 << 4) | h3
        sb.write_char(Int::unsafe_to_char(cp))
        i = i + 4
      } else {
        return Err(InvalidInput("invalid JSON escape sequence"))
      }
      i = i + 1
    } else if c.to_int() < 0x20 {
      return Err(InvalidInput("unescaped control char in JSON string"))
    } else {
      sb.write_char(c)
      i = i + 1
    }
  }
  Err(InvalidInput("unterminated JSON string"))
}

///|
fn k15m_json_parse_number(
  cs : Array[Char],
  pos : Int,
) -> Result[(K15mJsonVal, Int), DreamscapeError] {
  let start = pos
  let mut i = pos
  let mut is_float = false
  if i < cs.length() && cs[i] == '-' {
    i = i + 1
  }
  if i >= cs.length() || cs[i] < '0' || cs[i] > '9' {
    return Err(InvalidInput("invalid JSON number"))
  }
  while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
    i = i + 1
  }
  if i < cs.length() && cs[i] == '.' {
    is_float = true
    i = i + 1
    if i >= cs.length() || cs[i] < '0' || cs[i] > '9' {
      return Err(InvalidInput("invalid JSON fractional number"))
    }
    while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
      i = i + 1
    }
  }
  if i < cs.length() && (cs[i] == 'e' || cs[i] == 'E') {
    is_float = true
    i = i + 1
    if i < cs.length() && (cs[i] == '+' || cs[i] == '-') {
      i = i + 1
    }
    if i >= cs.length() || cs[i] < '0' || cs[i] > '9' {
      return Err(InvalidInput("invalid JSON exponent"))
    }
    while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
      i = i + 1
    }
  }
  let raw = k15m_slice_chars(cs, start, i)
  if !(is_float) {
    match k15m_parse_i64(raw) {
      Ok(v) => Ok((K15mJInt(v), i))
      Err(e) => Err(e)
    }
  } else {
    // Parse simple decimal float safely without external deps
    let parts = k15m_split_char(raw, '.')
    let whole = match k15m_parse_i64(parts[0]) {
      Ok(w) => w.to_double()
      Err(_) => 0.0
    }
    let _ = whole
    Ok((K15mJOther, i))
  }
}

///|
fn k15m_json_parse_value(
  cs : Array[Char],
  pos : Int,
  depth : Int,
) -> Result[(K15mJsonVal, Int), DreamscapeError] {
  if depth > 32 {
    return Err(InvalidInput("JSON nesting depth exceeded"))
  }
  let i = k15m_json_skip_ws(cs, pos)
  if i >= cs.length() {
    return Err(InvalidInput("unexpected end of JSON"))
  }
  let c = cs[i]
  if c == '"' {
    match k15m_json_parse_string(cs, i) {
      Ok((s, next)) => Ok((K15mJStr(s), next))
      Err(e) => Err(e)
    }
  } else if c == '{' {
    let map : Map[String, K15mJsonVal] = Map([])
    let keys : Array[String] = []
    let mut cur = k15m_json_skip_ws(cs, i + 1)
    if cur < cs.length() && cs[cur] == '}' {
      return Ok((K15mJObj(map, keys), cur + 1))
    }
    while true {
      cur = k15m_json_skip_ws(cs, cur)
      let (k, after_k) = match k15m_json_parse_string(cs, cur) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      if map.contains(k) {
        return Err(InvalidInput("duplicate JSON key: " + k))
      }
      cur = k15m_json_skip_ws(cs, after_k)
      if cur >= cs.length() || cs[cur] != ':' {
        return Err(InvalidInput("expected ':' in JSON object"))
      }
      let (v, after_v) = match k15m_json_parse_value(cs, cur + 1, depth + 1) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      map.set(k, v)
      keys.push(k)
      cur = k15m_json_skip_ws(cs, after_v)
      if cur >= cs.length() {
        return Err(InvalidInput("unterminated JSON object"))
      }
      if cs[cur] == '}' {
        return Ok((K15mJObj(map, keys), cur + 1))
      }
      if cs[cur] != ',' {
        return Err(InvalidInput("expected ',' or '}' in JSON object"))
      }
      cur = cur + 1
    }
    Err(InvalidInput("unreachable JSON object"))
  } else if c == '[' {
    let items : Array[K15mJsonVal] = []
    let mut cur = k15m_json_skip_ws(cs, i + 1)
    if cur < cs.length() && cs[cur] == ']' {
      return Ok((K15mJArr(items), cur + 1))
    }
    while true {
      let (v, after_v) = match k15m_json_parse_value(cs, cur, depth + 1) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      items.push(v)
      cur = k15m_json_skip_ws(cs, after_v)
      if cur >= cs.length() {
        return Err(InvalidInput("unterminated JSON array"))
      }
      if cs[cur] == ']' {
        return Ok((K15mJArr(items), cur + 1))
      }
      if cs[cur] != ',' {
        return Err(InvalidInput("expected ',' or ']' in JSON array"))
      }
      cur = cur + 1
    }
    Err(InvalidInput("unreachable JSON array"))
  } else if c == 't' {
    if i + 4 <= cs.length() && k15m_slice_chars(cs, i, i + 4) == "true" {
      Ok((K15mJOther, i + 4))
    } else {
      Err(InvalidInput("invalid JSON token"))
    }
  } else if c == 'f' {
    if i + 5 <= cs.length() && k15m_slice_chars(cs, i, i + 5) == "false" {
      Ok((K15mJOther, i + 5))
    } else {
      Err(InvalidInput("invalid JSON token"))
    }
  } else if c == 'n' {
    if i + 4 <= cs.length() && k15m_slice_chars(cs, i, i + 4) == "null" {
      Ok((K15mJOther, i + 4))
    } else {
      Err(InvalidInput("invalid JSON token"))
    }
  } else if c == '-' || (c >= '0' && c <= '9') {
    k15m_json_parse_number(cs, i)
  } else {
    Err(InvalidInput("unexpected JSON character"))
  }
}

///|
fn k15m_parse_json(raw : String) -> Result[K15mJsonVal, DreamscapeError] {
  let cs = raw.to_array()
  let (val, end_pos) = match k15m_json_parse_value(cs, 0, 0) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let tail = k15m_json_skip_ws(cs, end_pos)
  if tail != cs.length() {
    return Err(InvalidInput("trailing characters after JSON document"))
  }
  Ok(val)
}

///|
fn k15m_json_get_str(obj : Map[String, K15mJsonVal], key : String) -> String? {
  match obj.get(key) {
    Some(K15mJStr(s)) => Some(s)
    Some(K15mJOther) => None
    _ => None
  }
}

///|
fn k15m_json_get_int64(obj : Map[String, K15mJsonVal], key : String) -> Int64? {
  match obj.get(key) {
    Some(K15mJInt(n)) => Some(n)
    _ => None
  }
}

///|
fn k15m_json_get_str_array(
  obj : Map[String, K15mJsonVal],
  key : String,
) -> Result[Array[String]?, DreamscapeError] {
  match obj.get(key) {
    None => Ok(None)
    Some(K15mJArr(arr)) => {
      let out : Array[String] = []
      for item in arr {
        match item {
          K15mJStr(s) => out.push(s)
          _ =>
            return Err(
              InvalidInput("expected string array element in field: " + key),
            )
        }
      }
      Ok(Some(out))
    }
    _ => Err(InvalidInput("expected JSON array in field: " + key))
  }
}

// ============================================================================
// SECTION 4 (Placed Early for Shared Enforcement):
// SRC-068 — Agent-Neutral Zero-Secret CLI Filter & Client Contract
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum K15CliFamily {
  Claude
  Codex
  Agy
  Grok
  Muse
}

///|
pub fn K15CliFamily::label(self : K15CliFamily) -> String {
  match self {
    Claude => "claude"
    Codex => "codex"
    Agy => "agy"
    Grok => "grok"
    Muse => "muse"
  }
}

///|
pub fn K15CliFamily::from_str(raw : String) -> K15CliFamily? {
  match k15m_to_lower(k15m_trim(raw)) {
    "claude" | "claude-code" | "claude_code" => Some(Claude)
    "codex" | "codex-cli" | "codex_cli" => Some(Codex)
    "agy" | "antigravity" | "antigravity-cli" => Some(Agy)
    "grok" | "grok-cli" | "grok_cli" => Some(Grok)
    "muse" | "muse-code" | "muse_code" => Some(Muse)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct K15SecretViolation {
  field_name : String
  rule_code : String
  summary : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15CliRequest {
  client : K15CliFamily
  workspace_id : String
  action : String
  tree_sha : String
  event_head : String
  params : Array[(String, String)]
  caller_authority : TrustClass
}

///|
#derive(Eq, Debug)
pub(all) struct K15CliResponse {
  schema_version : String
  status : String
  action : String
  workspace_id : String
  tree_sha : String
  event_head : String
  authorized : Bool
  canonical_payload_digest : String
  diagnostic : String
}

///|
fn k15m_is_safe_metadata_field_name(lower_key : String) -> Bool {
  lower_key == "key_id" ||
  lower_key == "key_ids" ||
  lower_key == "public_key_id" ||
  lower_key == "public_key_ids" ||
  lower_key == "key_set_id" ||
  lower_key == "tokens_used" ||
  lower_key == "token_budget" ||
  lower_key == "token_limit" ||
  lower_key == "lead_token_epoch" ||
  lower_key == "token_unit" ||
  lower_key == "token_units"
}

///|
fn k15m_split_key_segments(lower_key : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let mut has_chars = false
  for c in lower_key.to_array() {
    if c == '_' || c == '-' || c == '.' || c == '/' || c == ':' || c == ' ' {
      if has_chars {
        out.push(sb.to_string())
        sb.reset()
        has_chars = false
      }
    } else {
      sb.write_char(c)
      has_chars = true
    }
  }
  if has_chars {
    out.push(sb.to_string())
  }
  out
}

///|
/// Matches ONLY whole normalized key names or exact whole secret segment
/// compounds — never blind substrings that break harmless names such as
/// `tokenizer`, `token_count`, `seeded_corpus`, or `keyboard` (`Fable #23`).
fn k15m_detect_denied_field_name(field_name : String) -> String? {
  let lk = k15m_to_lower(k15m_trim(field_name))
  if lk.length() == 0 || k15m_is_safe_metadata_field_name(lk) {
    return None
  }
  let segs = k15m_split_key_segments(lk)
  if segs.length() == 0 {
    return None
  }
  let norm_key = k15m_join(segs, "_")
  if k15m_is_safe_metadata_field_name(norm_key) {
    return None
  }
  let exact_denied : Array[String] = [
    "password", "passwd", "secret", "api_key", "apikey", "private_key", "privkey",
    "signing_key", "signing_material", "key_material", "secret_material", "seed",
    "seed_phrase", "mnemonic", "passphrase", "auth_token", "access_token", "refresh_token",
    "session_token", "oauth_token", "id_token", "jwt", "bearer", "bearer_token",
    "authorization", "cookie", "set_cookie", "credential", "credentials", "browserstack_key",
    "browserstack_access_key", "browserstack_username", "ssh_key", "ssh_private_key",
    "wallet_seed", "gh_token", "github_token", "gitlab_token", "slack_token",
    "openai_api_key", "anthropic_api_key", "xai_api_key", "gemini_api_key", "sk_key",
    "xai_key", "token", "secret_key", "secret_token", "secret_value", "client_secret",
    "raw_key", "env_secret", "access_key", "aws_secret_access_key",
  ]
  for d in exact_denied {
    if norm_key == d {
      return Some("DENIED_SECRET_FIELD")
    }
  }
  // Exact whole trailing segment checks for unambiguous secret suffixes
  let n = segs.length()
  let last = segs[n - 1]
  if last == "secret" ||
    last == "password" ||
    last == "passwd" ||
    last == "passphrase" ||
    last == "mnemonic" ||
    last == "privkey" ||
    last == "apikey" {
    return Some("DENIED_SECRET_FIELD")
  }
  if n >= 2 {
    let prev = segs[n - 2]
    let pair = prev + "_" + last
    let denied_suffix_pairs : Array[String] = [
      "api_key", "private_key", "signing_key", "access_key", "secret_key", "ssh_key",
      "browserstack_key", "raw_key", "sk_key", "xai_key", "secret_token", "auth_token",
      "access_token", "refresh_token", "session_token", "oauth_token", "id_token",
      "bearer_token", "gh_token", "github_token", "gitlab_token", "slack_token",
      "wallet_seed", "seed_phrase", "key_material", "secret_material", "signing_material",
      "secret_value", "client_secret", "env_secret", "ssh_private",
    ]
    for p in denied_suffix_pairs {
      if pair == p {
        return Some("DENIED_SECRET_FIELD")
      }
    }
  }
  None
}

///|
fn k15m_has_prefixed_token(
  val : String,
  prefix : String,
  min_suffix_len : Int,
) -> Bool {
  let hay = val.to_array()
  let ndl = prefix.to_array()
  let mut from = 0
  while true {
    let idx = k15m_find_substr_from(hay, ndl, from)
    if idx < 0 {
      return false
    }
    // Check left boundary is not ASCII alnum (`Fable C3` / `Fable B4`): catches
    // delimiter-prefixed leaks like `key_sk-proj-...` and `foo-sk-...` while
    // avoiding false positives on words like `disk-governor` or `task-12`.
    let left_ok = idx == 0 || !(k15m_is_ascii_alnum(hay[idx - 1]))
    if left_ok {
      let start = idx + ndl.length()
      let mut len = 0
      while start + len < hay.length() &&
            k15m_is_alnum_token_char(hay[start + len]) {
        len = len + 1
      }
      if len >= min_suffix_len {
        return true
      }
    }
    from = idx + 1
  }
  false
}

///|
fn k15m_has_bearer_token(val : String) -> Bool {
  let low = k15m_to_lower(val)
  let hay = low.to_array()
  let ndl = "bearer ".to_array()
  let mut from = 0
  while true {
    let idx = k15m_find_substr_from(hay, ndl, from)
    if idx < 0 {
      return false
    }
    let left_ok = idx == 0 || !(k15m_is_word_char(hay[idx - 1]))
    if left_ok {
      let mut p = idx + ndl.length()
      while p < hay.length() && hay[p] == ' ' {
        p = p + 1
      }
      let mut len = 0
      while p + len < hay.length() &&
            (k15m_is_alnum_token_char(hay[p + len]) ||
            hay[p + len] == '+' ||
            hay[p + len] == '/' ||
            hay[p + len] == '=') {
        len = len + 1
      }
      if len >= 8 {
        return true
      }
    }
    from = idx + 1
  }
  false
}

///|
fn k15m_has_aws_access_key(val : String) -> Bool {
  let prefixes : Array[String] = ["AKIA", "ASIA"]
  let hay = val.to_array()
  for p in prefixes {
    let ndl = p.to_array()
    let mut from = 0
    while true {
      let idx = k15m_find_substr_from(hay, ndl, from)
      if idx < 0 {
        break
      }
      let left_ok = idx == 0 || !(k15m_is_ascii_alnum(hay[idx - 1]))
      if left_ok && idx + 20 <= hay.length() {
        let mut ok = true
        for j = 4; j < 20; j = j + 1 {
          let c = hay[idx + j]
          if !((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) {
            ok = false
            break
          }
        }
        if ok {
          return true
        }
      }
      from = idx + 1
    }
  }
  false
}

///|
fn k15m_has_secret_kv_assignment(low : String) -> Bool {
  let kv_markers : Array[String] = [
    "api_key=", "api_key:", "apikey=", "private_key=", "private_key:", "signing_key=",
    "signing_key:", "password=", "passwd=", "secret_key=", "secret_key:", "browserstack_access_key=",
    "browserstack_access_key:", "browserstack_key=", "browserstack_key:", "gh_token=",
    "github_token=", "xai_api_key=", "openai_api_key=", "anthropic_api_key=", "wallet_seed=",
    "wallet_seed:", "seed_phrase=", "seed_phrase:", "mnemonic=", "mnemonic:",
  ]
  let hay = low.to_array()
  for marker in kv_markers {
    let ndl = marker.to_array()
    let mut from = 0
    while true {
      let idx = k15m_find_substr_from(hay, ndl, from)
      if idx < 0 {
        break
      }
      let left_ok = idx == 0 || !(k15m_is_word_char(hay[idx - 1]))
      if left_ok {
        let mut p = idx + ndl.length()
        while p < hay.length() && (hay[p] == ' ' || hay[p] == '"' || hay[p] == '\'') {
          p = p + 1
        }
        // Ignore YAML schema-block markers where nothing follows on the same line
        if p < hay.length() && hay[p] != '\n' && hay[p] != '\r' && hay[p] != '}' {
          let mut vlen = 0
          while p + vlen < hay.length() &&
                hay[p + vlen] != '\n' &&
                hay[p + vlen] != '\r' &&
                hay[p + vlen] != ',' &&
                hay[p + vlen] != '"' &&
                hay[p + vlen] != '\'' {
            vlen = vlen + 1
          }
          if vlen >= 4 {
            return true
          }
        }
      }
      from = idx + 1
    }
  }
  false
}

///|
fn k15m_has_browserstack_auth_url(low : String) -> Bool {
  if !(k15m_contains_substr(low, "browserstack.com")) {
    return false
  }
  k15m_contains_substr(low, "@hub") ||
  k15m_contains_substr(low, "@api") ||
  k15m_contains_substr(low, "access_key") ||
  k15m_contains_substr(low, "browserstack_key")
}

///|
fn k15m_has_mnemonic_word_run(val : String) -> Bool {
  // Detect BIP-39 style 12/15/18/21/24-word lowercase seed phrases (common mnemonic words)
  let bip39_sample : Map[String, Bool] = Map([
    ("abandon", true),
    ("ability", true),
    ("able", true),
    ("about", true),
    ("above", true),
    ("absent", true),
    ("absorb", true),
    ("abstract", true),
    ("absurd", true),
    ("abuse", true),
    ("access", true),
    ("accident", true),
    ("account", true),
    ("accuse", true),
    ("achieve", true),
    ("acid", true),
    ("acoustic", true),
    ("acquire", true),
    ("across", true),
    ("act", true),
    ("action", true),
    ("actor", true),
    ("actual", true),
    ("art", true),
    ("cactus", true),
    ("canyon", true),
    ("diesel", true),
    ("gravity", true),
    ("hamster", true),
    ("jungle", true),
    ("letter", true),
    ("machine", true),
    ("midnight", true),
    ("noble", true),
    ("orbit", true),
    ("pioneer", true),
    ("quartz", true),
    ("river", true),
    ("satoshi", true),
    ("shadow", true),
    ("timber", true),
    ("velvet", true),
    ("winter", true),
    ("zoo", true),
    ("wrong", true),
  ])
  let words = k15m_split_char(k15m_trim(val), ' ')
  let mut clean_words = 0
  let mut bip_hits = 0
  let mut all_lower_short = true
  for w in words {
    if w.length() == 0 {
      continue
    }
    let cs = w.to_array()
    if cs.length() < 3 || cs.length() > 9 {
      all_lower_short = false
      break
    }
    for c in cs {
      if !(k15m_is_lower_alpha(c)) {
        all_lower_short = false
        break
      }
    }
    if !(all_lower_short) {
      break
    }
    clean_words = clean_words + 1
    if bip39_sample.contains(w) {
      bip_hits = bip_hits + 1
    }
  }
  all_lower_short &&
  (clean_words == 12 ||
  clean_words == 15 ||
  clean_words == 18 ||
  clean_words == 21 ||
  clean_words == 24) &&
  bip_hits >= 3
}

///|
fn k15m_has_nested_secret_ref(val : String) -> Bool {
  let low = k15m_to_lower(val)
  let patterns : Array[String] = [
    "${secret", "${api_key", "${gh_token", "${github_token", "${xai_api_key", "${openai_api_key",
    "${anthropic_api_key", "${browserstack_", "${private_key", "${wallet_seed", "${mnemonic",
    "$openai_api_key", "$anthropic_api_key", "$xai_api_key", "$gh_token", "$browserstack_access_key",
    "vault://secret", "vault://raw-secret", "secret://", "/.ssh/id_rsa", "/.ssh/id_ed25519",
  ]
  for p in patterns {
    if k15m_contains_substr(low, p) {
      return true
    }
  }
  false
}

///|
fn k15m_is_b64url_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') ||
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  c == '_' ||
  c == '-'
}

///|
/// Detects general 3-segment base64url JWT tokens starting with `eyJ` (`{"...`),
/// regardless of JSON header field order (`Fable #23`).
fn k15m_has_jwt_token(val : String) -> Bool {
  if k15m_has_prefixed_token(val, "eyJhbGciOi", 12) {
    return true
  }
  let hay = val.to_array()
  let ndl = "eyJ".to_array()
  let mut from = 0
  while true {
    let idx = k15m_find_substr_from(hay, ndl, from)
    if idx < 0 {
      return false
    }
    let left_ok = idx == 0 || !(k15m_is_word_char(hay[idx - 1]))
    if left_ok {
      // Segment 1 (header): starts with eyJ, at least 10 base64url chars
      let mut p = idx
      let mut seg1 = 0
      while p < hay.length() && k15m_is_b64url_char(hay[p]) {
        p = p + 1
        seg1 = seg1 + 1
      }
      if seg1 >= 10 && p < hay.length() && hay[p] == '.' {
        p = p + 1
        // Segment 2 (payload): at least 6 base64url chars
        let mut seg2 = 0
        while p < hay.length() && k15m_is_b64url_char(hay[p]) {
          p = p + 1
          seg2 = seg2 + 1
        }
        if seg2 >= 6 && p < hay.length() && hay[p] == '.' {
          p = p + 1
          // Segment 3 (signature): at least 3 base64url chars
          let mut seg3 = 0
          while p < hay.length() && k15m_is_b64url_char(hay[p]) {
            p = p + 1
            seg3 = seg3 + 1
          }
          if seg3 >= 3 {
            return true
          }
        }
      }
    }
    from = idx + 1
  }
  false
}

///|
fn k15m_scan_secret_value(val : String) -> String? {
  if val.length() == 0 {
    return None
  }
  // 1. PEM private key blocks
  let pem_markers : Array[String] = [
    "-----BEGIN PRIVATE KEY-----", "-----BEGIN RSA PRIVATE KEY-----", "-----BEGIN EC PRIVATE KEY-----",
    "-----BEGIN OPENSSH PRIVATE KEY-----", "-----BEGIN ENCRYPTED PRIVATE KEY-----",
    "-----BEGIN DSA PRIVATE KEY-----", "-----BEGIN PGP PRIVATE KEY BLOCK-----",
  ]
  for pm in pem_markers {
    if k15m_contains_substr(val, pm) {
      return Some("PEM_PRIVATE_KEY_BLOCK")
    }
  }
  // 2. Bearer tokens & JWTs (`eyJ...`)
  if k15m_has_bearer_token(val) {
    return Some("BEARER_TOKEN")
  }
  if k15m_has_jwt_token(val) {
    return Some("JWT_TOKEN")
  }
  // 3. GitHub tokens (ghp_, gho_, ghu_, ghs_, ghr_, github_pat_)
  if k15m_has_prefixed_token(val, "ghp_", 12) ||
    k15m_has_prefixed_token(val, "gho_", 12) ||
    k15m_has_prefixed_token(val, "ghu_", 12) ||
    k15m_has_prefixed_token(val, "ghs_", 12) ||
    k15m_has_prefixed_token(val, "ghr_", 12) ||
    k15m_has_prefixed_token(val, "github_pat_", 12) {
    return Some("GITHUB_TOKEN")
  }
  // 3b. GitLab tokens (`glpat-`, `gloas-`, `glptt-`, `gldt-`)
  if k15m_has_prefixed_token(val, "glpat-", 12) ||
    k15m_has_prefixed_token(val, "gloas-", 12) ||
    k15m_has_prefixed_token(val, "glptt-", 12) ||
    k15m_has_prefixed_token(val, "gldt-", 12) {
    return Some("GITLAB_TOKEN")
  }
  // 3c. Slack tokens (`xoxp-`, `xoxb-`, `xoxa-`, `xoxr-`, `xoxs-`, `xapp-`)
  if k15m_has_prefixed_token(val, "xoxp-", 10) ||
    k15m_has_prefixed_token(val, "xoxb-", 10) ||
    k15m_has_prefixed_token(val, "xoxa-", 10) ||
    k15m_has_prefixed_token(val, "xoxr-", 10) ||
    k15m_has_prefixed_token(val, "xoxs-", 10) ||
    k15m_has_prefixed_token(val, "xapp-", 10) {
    return Some("SLACK_TOKEN")
  }
  // 4. OpenAI / Anthropic / Stripe-style sk- keys
  if k15m_has_prefixed_token(val, "sk-ant-", 12) ||
    k15m_has_prefixed_token(val, "sk-proj-", 12) ||
    k15m_has_prefixed_token(val, "sk-live-", 12) ||
    k15m_has_prefixed_token(val, "sk_live_", 12) ||
    k15m_has_prefixed_token(val, "sk-", 16) {
    return Some("SK_API_KEY")
  }
  // 5. xAI / Grok tokens
  if k15m_has_prefixed_token(val, "xai-", 12) {
    return Some("XAI_TOKEN")
  }
  // 6. Google / Gemini API keys & AWS access keys
  if k15m_has_prefixed_token(val, "AIza", 20) {
    return Some("GOOGLE_API_KEY")
  }
  if k15m_has_aws_access_key(val) {
    return Some("AWS_ACCESS_KEY")
  }
  // 7. BrowserStack credentials & URLs
  let low = k15m_to_lower(val)
  if k15m_has_browserstack_auth_url(low) {
    return Some("BROWSERSTACK_KEY")
  }
  // 8. Inline secret key=value assignments (including browserstack_key=, mnemonic=, seed_phrase=, api_key=, private_key=)
  if k15m_has_secret_kv_assignment(low) {
    return Some("INLINE_SECRET_ASSIGNMENT")
  }
  // 9. BIP-39 / wallet mnemonic phrases
  if k15m_has_mnemonic_word_run(val) {
    return Some("MNEMONIC_SEED_PHRASE")
  }
  // 10. Unapproved nested secret env/file/vault references
  if k15m_has_nested_secret_ref(val) {
    return Some("UNAPPROVED_SECRET_REFERENCE")
  }
  None
}

///|
/// Checks a single `(field_name, value)` pair for any secret-bearing field name
/// or secret value pattern (`SRC-068`). Returns a FIXED non-echoing diagnostic
/// that never echoes either the supplied field name or value (`Sol Med #9`).
pub fn check_no_secrets(
  field_name : String,
  value : String,
) -> Result[Unit, DreamscapeError] {
  match k15m_detect_denied_field_name(field_name) {
    Some(rule) =>
      return Err(
        AuthorizationDenied(
          "secret rejected: rule=" + rule + " (input redacted, not persisted)",
        ),
      )
    None => ()
  }
  match k15m_scan_secret_value(value) {
    Some(rule) =>
      Err(
        AuthorizationDenied(
          "secret rejected: rule=" + rule + " (input redacted, not persisted)",
        ),
      )
    None => Ok(())
  }
}

///|
/// Agent-neutral zero-secret filter (`SRC-068`): rejects secret-bearing fields
/// (keys, seeds, mnemonics, Bearer/ghp/sk/xai tokens, BrowserStack keys, PEM blocks,
/// unapproved nested secret references) before persistence, export, or diagnostic output
/// across all 5 CLI families (Claude, Codex, agy, Grok, Muse).
/// Never retains or echoes rejected values in errors, logs, or receipts.
pub fn scrub_and_reject_secrets(
  fields : Array[(String, String)],
) -> Result[Array[(String, String)], DreamscapeError] {
  let out : Array[(String, String)] = []
  for pair in fields {
    let k = pair.0
    let v = pair.1
    match check_no_secrets(k, v) {
      Err(e) => return Err(e)
      Ok(_) => out.push((k, v))
    }
  }
  Ok(out)
}

///|
/// Evaluates a typed K15 orchestration CLI request under one agent-neutral contract
/// across Claude, Codex, agy, Grok, and Muse (`SRC-068`).
/// Client family NEVER grants privilege; secret-bearing inputs are rejected fail-closed
/// without echoing values.
pub fn evaluate_k15_cli_request(
  req : K15CliRequest,
) -> Result[K15CliResponse, DreamscapeError] {
  if k15m_trim(req.workspace_id).length() == 0 {
    return Err(InvalidInput("workspace_id is required"))
  }
  if k15m_trim(req.action).length() == 0 {
    return Err(InvalidInput("action is required"))
  }
  if k15m_has_disallowed_control_chars(req.workspace_id, false) ||
    k15m_has_disallowed_control_chars(req.action, false) ||
    k15m_has_disallowed_control_chars(req.tree_sha, false) ||
    k15m_has_disallowed_control_chars(req.event_head, false) {
    return Err(InvalidInput("control character in CLI request metadata"))
  }
  // Check top-level fields and all params through zero-secret filter FIRST
  let to_check : Array[(String, String)] = [
    ("workspace_id", req.workspace_id),
    ("action", req.action),
    ("tree_sha", req.tree_sha),
    ("event_head", req.event_head),
  ]
  for p in req.params {
    to_check.push(p)
  }
  let clean_fields = match scrub_and_reject_secrets(to_check) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let _ = clean_fields
  // Allowed typed actions; protected mutating actions require OwnerAuthenticated or VerifiedReceipt,
  // independent of which CLI family (Claude/Codex/Agy/Grok/Muse) submitted the request!
  let act = k15m_to_lower(k15m_trim(req.action))
  let is_protected = act == "cutover_activate" ||
    act == "admit_graph_tree" ||
    act == "publish_ontology" ||
    act == "ingest_ledger_event" ||
    act == "export_bundle"
  let is_query = act == "query_settled" ||
    act == "query_graph_tree" ||
    act == "query_handoff" ||
    act == "preview_migration" ||
    act == "diff_parity"
  if !(is_protected) && !(is_query) {
    return Err(UnsupportedOperation("unsupported K15 CLI action: " + act))
  }
  let authorized = if is_protected {
    match req.caller_authority {
      OwnerAuthenticated | VerifiedReceipt => true
      SystemCheckpoint | UntrustedEvidence | Quarantined => false
    }
  } else {
    match req.caller_authority {
      Quarantined => false
      OwnerAuthenticated
      | VerifiedReceipt
      | SystemCheckpoint
      | UntrustedEvidence => true
    }
  }
  if !(authorized) {
    return Err(
      AuthorizationDenied(
        "action '" +
        act +
        "' denied for trust=" +
        req.caller_authority.label() +
        " (client=" +
        req.client.label() +
        " does not grant authority)",
      ),
    )
  }
  // Canonical digest intentionally EXCLUDES client family name so all 5 CLI families
  // produce identical schema, status, and reference semantics for the same typed request!
  let sorted_params : Array[String] = []
  for p in req.params {
    sorted_params.push(p.0 + "=" + p.1)
  }
  sorted_params.sort_by(k15m_lex_compare)
  let canonical = json_kv_obj([
    ("schema", json_quote(K15_CLI_CONTRACT_SCHEMA_VERSION)),
    ("workspace_id", json_quote(req.workspace_id)),
    ("action", json_quote(act)),
    ("tree_sha", json_quote(req.tree_sha)),
    ("event_head", json_quote(req.event_head)),
    ("authority", json_quote(req.caller_authority.label())),
    ("params", json_str_array(sorted_params)),
  ])
  Ok({
    schema_version: K15_CLI_CONTRACT_SCHEMA_VERSION,
    status: "OK",
    action: act,
    workspace_id: req.workspace_id,
    tree_sha: req.tree_sha,
    event_head: req.event_head,
    authorized: true,
    canonical_payload_digest: sha256_hex(canonical),
    diagnostic: "accepted under agent-neutral contract",
  })
}

// ============================================================================
// SECTION 1: SRC-065 — Tree-Versioned ~80k-Node Graph Admission & RAM Partition
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct K15GraphProvenance {
  schema : String
  repo : String
  rev : String
  tree_sha : String
  label : String
  include_globs : Array[String]
  exclude_globs : Array[String]
  tool_version : String
  tool_digests : Array[(String, String)]
  node_count : Int64
  edge_count : Int64
  community_count : Int64
  selected_files : Int64
  selected_files_sha256 : String
  graph_json_sha256 : String
  provenance_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15GraphPartitionPlan {
  workspace_id : String
  tree_sha : String
  ram_cap_bytes : Int64
  estimated_full_bytes : Int64
  hot_subset_bytes : Int64
  hot_node_budget : Int64
  hot_edge_budget : Int64
  requires_ssd_backing : Bool
  page_size_nodes : Int
  total_pages : Int
  storage_origin : StorageOrigin
}

///|
#derive(Eq, Debug)
pub(all) struct K15GraphTreeRecord {
  workspace_id : String
  provenance : K15GraphProvenance
  ssd_backing_path : String
  ram_cap_bytes : Int64
  estimated_full_bytes : Int64
  hot_subset_bytes : Int64
  hot_node_budget : Int64
  hot_edge_budget : Int64
  requires_ssd_backing : Bool
  storage_origin : StorageOrigin
  context_tier : ContextTier
  trust_class : TrustClass
  admitted_at_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct K15GraphTreeNode {
  tree_sha : String
  node_id : String
  kind : String
  label : String
  community_id : String
  source_file : String
  god_rank : Double
  hot_cached : Bool
  trust_class : TrustClass
}

///|
#derive(Eq, Debug)
pub(all) struct K15GraphPageResult {
  workspace_id : String
  tree_sha : String
  rev : String
  page_index : Int
  page_size : Int
  total_nodes : Int64
  total_pages : Int
  estimated_page_bytes : Int64
  within_ram_cap : Bool
  storage_origin : StorageOrigin
  stale_legacy_rejected : Bool
  provenance_sha256 : String
  nodes : Array[K15GraphTreeNode]
}

///|
fn k15m_extract_include_globs_from_selection(
  sel_obj : Map[String, K15mJsonVal],
) -> Result[Array[String], DreamscapeError] {
  let globs : Array[String] = []
  match k15m_json_get_str_array(sel_obj, "include_globs") {
    Err(e) => return Err(e)
    Ok(Some(arr)) =>
      for g in arr {
        globs.push(g)
      }
    Ok(None) => ()
  }
  match k15m_json_get_str_array(sel_obj, "include_ext_ast") {
    Err(e) => return Err(e)
    Ok(Some(arr)) =>
      for ext in arr {
        globs.push("*" + ext)
      }
    Ok(None) => ()
  }
  match k15m_json_get_str_array(sel_obj, "include_ext_custom") {
    Err(e) => return Err(e)
    Ok(Some(arr)) =>
      for ext in arr {
        globs.push("*" + ext)
      }
    Ok(None) => ()
  }
  match k15m_json_get_str_array(sel_obj, "include_suite_json") {
    Err(e) => return Err(e)
    Ok(Some(arr)) =>
      for g in arr {
        globs.push(g)
      }
    Ok(None) => ()
  }
  match k15m_json_get_str(sel_obj, "include_patch_only_under") {
    Some(p) => if p.length() > 0 { globs.push(p) }
    None => ()
  }
  match sel_obj.get("fork_dirs") {
    Some(K15mJObj(fd_map, fd_keys)) =>
      for fk in fd_keys {
        match fd_map.get(fk) {
          Some(K15mJObj(sub_map, _)) =>
            match k15m_json_get_str_array(sub_map, "first_party_globs") {
              Err(e) => return Err(e)
              Ok(Some(fgs)) =>
                for fg in fgs {
                  globs.push(fk + fg)
                }
              Ok(None) => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
  Ok(k15m_sort_unique(globs))
}

///|
/// Parses and validates a K15 `PROVENANCE.json` document (`SRC-065`), supporting
/// both the real `seatL-graph-provenance/1` schema and direct flat provenance fields.
pub fn parse_k15_graph_provenance(
  raw_json : String,
) -> Result[K15GraphProvenance, DreamscapeError] {
  if k15m_trim(raw_json).length() == 0 {
    return Err(InvalidInput("empty PROVENANCE.json"))
  }
  match check_no_secrets("provenance_json", raw_json) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let root = match k15m_parse_json(raw_json) {
    Ok(K15mJObj(m, _)) => m
    Ok(_) => return Err(InvalidInput("PROVENANCE.json root must be a JSON object"))
    Err(e) => return Err(e)
  }
  let schema = match k15m_json_get_str(root, "schema") {
    Some(s) => s
    None => "seatL-graph-provenance/1"
  }
  let repo = match k15m_json_get_str(root, "repo") {
    Some(s) => k15m_trim(s)
    None => return Err(InvalidInput("PROVENANCE.json missing required 'repo'"))
  }
  if repo.length() == 0 || k15m_has_disallowed_control_chars(repo, false) {
    return Err(InvalidInput("invalid 'repo' in PROVENANCE.json"))
  }
  let rev = match k15m_json_get_str(root, "rev") {
    Some(s) => k15m_trim(s)
    None => return Err(InvalidInput("PROVENANCE.json missing required 'rev'"))
  }
  if !(k15m_is_hex_sha(rev, 7, 40)) {
    return Err(InvalidInput("invalid git 'rev' SHA in PROVENANCE.json: " + rev))
  }
  let tree_sha = match k15m_json_get_str(root, "tree_sha") {
    Some(s) => k15m_trim(s)
    None =>
      return Err(InvalidInput("PROVENANCE.json missing required 'tree_sha'"))
  }
  if !(k15m_is_hex_sha(tree_sha, 7, 40)) {
    return Err(
      InvalidInput("invalid git 'tree_sha' in PROVENANCE.json: " + tree_sha),
    )
  }
  let label = match k15m_json_get_str(root, "label") {
    Some(s) => sanitize_kg_label(s).label
    None => tree_sha
  }
  // Extract include_globs & exclude_globs (top-level or nested under `selection`)
  let mut include_globs : Array[String] = []
  let mut exclude_globs : Array[String] = []
  match k15m_json_get_str_array(root, "include_globs") {
    Err(e) => return Err(e)
    Ok(Some(arr)) => include_globs = k15m_sort_unique(arr)
    Ok(None) => ()
  }
  match k15m_json_get_str_array(root, "exclude_globs") {
    Err(e) => return Err(e)
    Ok(Some(arr)) => exclude_globs = k15m_sort_unique(arr)
    Ok(None) => ()
  }
  match root.get("selection") {
    Some(K15mJObj(sel_map, _)) => {
      if include_globs.length() == 0 {
        match k15m_extract_include_globs_from_selection(sel_map) {
          Ok(g) => include_globs = g
          Err(e) => return Err(e)
        }
      }
      if exclude_globs.length() == 0 {
        match k15m_json_get_str_array(sel_map, "exclude_globs") {
          Err(e) => return Err(e)
          Ok(Some(eg)) => exclude_globs = k15m_sort_unique(eg)
          Ok(None) => ()
        }
      }
    }
    Some(_) =>
      return Err(InvalidInput("PROVENANCE.json 'selection' must be an object"))
    None => ()
  }
  if include_globs.length() == 0 {
    return Err(
      InvalidInput(
        "PROVENANCE.json missing non-empty include_globs or selection globs",
      ),
    )
  }
  // Extract tool_version & tool_sha256 digests
  let tool_digests : Array[(String, String)] = []
  let tool_version = match k15m_json_get_str(root, "tool_version") {
    Some(tv) => k15m_trim(tv)
    None =>
      match root.get("tool") {
        Some(K15mJObj(tmap, _)) => {
          let g_ver = match k15m_json_get_str(tmap, "graphify") {
            Some(s) => k15m_trim(s)
            None => ""
          }
          let ext_ver = match k15m_json_get_str(tmap, "custom_extractor") {
            Some(s) => k15m_trim(s)
            None => ""
          }
          match tmap.get("tool_sha256") {
            Some(K15mJObj(dmap, dkeys)) => {
              let sorted_dk = k15m_sort_unique(dkeys)
              for dk in sorted_dk {
                match k15m_json_get_str(dmap, dk) {
                  Some(dig) => {
                    if !(k15m_is_hex_sha(dig, 64, 64)) {
                      return Err(
                        InvalidInput(
                          "invalid tool_sha256 digest for tool: " + dk,
                        ),
                      )
                    }
                    tool_digests.push((dk, k15m_to_lower(dig)))
                  }
                  None =>
                    return Err(
                      InvalidInput("non-string tool_sha256 for tool: " + dk),
                    )
                }
              }
            }
            Some(_) =>
              return Err(
                InvalidInput("PROVENANCE.json 'tool.tool_sha256' must be object"),
              )
            None => ()
          }
          if g_ver.length() > 0 && ext_ver.length() > 0 {
            g_ver + " + " + ext_ver
          } else if g_ver.length() > 0 {
            g_ver
          } else {
            ext_ver
          }
        }
        _ => ""
      }
  }
  if tool_version.length() == 0 {
    return Err(
      InvalidInput(
        "PROVENANCE.json missing required 'tool_version' or 'tool.graphify'",
      ),
    )
  }
  // Counts: accept both `node_count`/`edge_count`/`community_count` and `nodes`/`edges`/`communities`
  let node_count = match k15m_json_get_int64(root, "node_count") {
    Some(n) => n
    None =>
      match k15m_json_get_int64(root, "nodes") {
        Some(n) => n
        None =>
          return Err(
            InvalidInput(
              "PROVENANCE.json missing required 'node_count' or 'nodes'",
            ),
          )
      }
  }
  let edge_count = match k15m_json_get_int64(root, "edge_count") {
    Some(n) => n
    None =>
      match k15m_json_get_int64(root, "edges") {
        Some(n) => n
        None =>
          return Err(
            InvalidInput(
              "PROVENANCE.json missing required 'edge_count' or 'edges'",
            ),
          )
      }
  }
  let community_count = match k15m_json_get_int64(root, "community_count") {
    Some(n) => n
    None =>
      match k15m_json_get_int64(root, "communities") {
        Some(n) => n
        None =>
          return Err(
            InvalidInput(
              "PROVENANCE.json missing required 'community_count' or 'communities'",
            ),
          )
      }
  }
  if node_count <= 0L || edge_count < 0L || community_count < 0L {
    return Err(
      InvalidInput(
        "PROVENANCE.json counts invalid (require node_count>0, edge_count>=0, community_count>=0)",
      ),
    )
  }
  let selected_files = match k15m_json_get_int64(root, "selected_files") {
    Some(n) => if n < 0L { return Err(InvalidInput("negative selected_files")) } else { n }
    None => 0L
  }
  let selected_files_sha256 = match
    k15m_json_get_str(root, "selected_files_sha256") {
    Some(s) => {
      if !(k15m_is_hex_sha(s, 64, 64)) {
        return Err(InvalidInput("invalid selected_files_sha256 in PROVENANCE.json"))
      }
      k15m_to_lower(s)
    }
    None => ""
  }
  let graph_json_sha256 = match k15m_json_get_str(root, "graph_json_sha256") {
    Some(s) => {
      if !(k15m_is_hex_sha(s, 64, 64)) {
        return Err(InvalidInput("invalid graph_json_sha256 in PROVENANCE.json"))
      }
      k15m_to_lower(s)
    }
    None => ""
  }
  let canonical_prov = json_kv_obj([
    ("schema", json_quote(schema)),
    ("repo", json_quote(repo)),
    ("rev", json_quote(k15m_to_lower(rev))),
    ("tree_sha", json_quote(k15m_to_lower(tree_sha))),
    ("tool_version", json_quote(tool_version)),
    ("include_globs", json_str_array(include_globs)),
    ("exclude_globs", json_str_array(exclude_globs)),
    ("node_count", node_count.to_string()),
    ("edge_count", edge_count.to_string()),
    ("community_count", community_count.to_string()),
    ("selected_files_sha256", json_quote(selected_files_sha256)),
    ("graph_json_sha256", json_quote(graph_json_sha256)),
  ])
  Ok({
    schema,
    repo,
    rev: k15m_to_lower(rev),
    tree_sha: k15m_to_lower(tree_sha),
    label,
    include_globs,
    exclude_globs,
    tool_version,
    tool_digests,
    node_count,
    edge_count,
    community_count,
    selected_files,
    selected_files_sha256,
    graph_json_sha256,
    provenance_sha256: sha256_hex(canonical_prov),
  })
}

///|
/// Computes a bounded RAM-cap partition plan for a tree-versioned graph (`SRC-065`).
/// Enforces the per-workspace hot RAM cap (default `64 MiB`), ensuring ~80k-node trees
/// partition a bounded hot subset in RAM while requiring durable SSD backing for the full graph.
pub fn plan_k15_graph_ram_partition(
  workspace_id : String,
  prov : K15GraphProvenance,
  ram_cap_bytes? : Int64 = DEFAULT_WORKSPACE_RAM_CAP_BYTES,
  bytes_per_node_est? : Int64 = K15_GRAPH_HOT_BYTES_PER_NODE_EST,
  bytes_per_edge_est? : Int64 = K15_GRAPH_HOT_BYTES_PER_EDGE_EST,
  page_size_nodes? : Int = K15_GRAPH_DEFAULT_PAGE_SIZE,
) -> Result[K15GraphPartitionPlan, DreamscapeError] {
  if k15m_trim(workspace_id).length() == 0 {
    return Err(InvalidInput("workspace_id cannot be empty"))
  }
  if ram_cap_bytes <= 0L {
    return Err(InvalidInput("ram_cap_bytes must be positive"))
  }
  if ram_cap_bytes > DEFAULT_CONTEXT_RAM_CAP_BYTES {
    return Err(
      CapacityExceeded(
        "workspace graph ram_cap_bytes exceeds global 512 MiB context RAM cap",
      ),
    )
  }
  if bytes_per_node_est <= 0L || bytes_per_edge_est <= 0L {
    return Err(InvalidInput("byte cost estimates must be positive"))
  }
  if page_size_nodes <= 0 || page_size_nodes > K15_GRAPH_MAX_PAGE_SIZE {
    return Err(InvalidInput("page_size_nodes out of bounded range (1..2048)"))
  }
  let estimated_full_bytes = prov.node_count * bytes_per_node_est +
    prov.edge_count * bytes_per_edge_est
  let requires_ssd_backing = estimated_full_bytes > ram_cap_bytes
  let hot_subset_bytes = if requires_ssd_backing {
    ram_cap_bytes
  } else {
    estimated_full_bytes
  }
  let (hot_node_budget, hot_edge_budget) = if !(requires_ssd_backing) {
    (prov.node_count, prov.edge_count)
  } else {
    // Allocate 70% of hot RAM cap to highest-rank nodes, 30% to incident hot edges
    let node_budget_bytes = (ram_cap_bytes * 7L) / 10L
    let edge_budget_bytes = ram_cap_bytes - node_budget_bytes
    let nb = node_budget_bytes / bytes_per_node_est
    let eb = edge_budget_bytes / bytes_per_edge_est
    let eff_nb = if nb > prov.node_count { prov.node_count } else { nb }
    let eff_eb = if eb > prov.edge_count { prov.edge_count } else { eb }
    (eff_nb, eff_eb)
  }
  let ps64 = page_size_nodes.to_int64()
  let total_pages_64 = (prov.node_count + ps64 - 1L) / ps64
  let total_pages = total_pages_64.to_int()
  let storage_origin = if requires_ssd_backing {
    SsdAuthoritativeFallback
  } else {
    RamTmpfsProjection
  }
  Ok({
    workspace_id,
    tree_sha: prov.tree_sha,
    ram_cap_bytes,
    estimated_full_bytes,
    hot_subset_bytes,
    hot_node_budget,
    hot_edge_budget,
    requires_ssd_backing,
    page_size_nodes,
    total_pages,
    storage_origin,
  })
}

///|
fn k15m_is_volatile_ram_path(path : String) -> Bool {
  let p = k15m_trim(path)
  k15m_starts_with(p, "/mnt/ai-scratch") ||
  k15m_starts_with(p, "/tmp") ||
  k15m_starts_with(p, "/dev/shm") ||
  p == ":memory:"
}

///|
/// Initializes SQLite tables for tree-versioned K15 large graph metadata and nodes (`SRC-065`).
pub fn k15_graph_init_schema(db : SqlDb) -> Result[Unit, DreamscapeError] {
  let ddl =
    #|CREATE TABLE IF NOT EXISTS k15_graph_trees (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  schema_name TEXT NOT NULL,
    #|  repo TEXT NOT NULL,
    #|  rev TEXT NOT NULL,
    #|  label TEXT NOT NULL,
    #|  include_globs_json TEXT NOT NULL,
    #|  exclude_globs_json TEXT NOT NULL,
    #|  tool_version TEXT NOT NULL,
    #|  tool_digests_json TEXT NOT NULL,
    #|  node_count INTEGER NOT NULL,
    #|  edge_count INTEGER NOT NULL,
    #|  community_count INTEGER NOT NULL,
    #|  selected_files INTEGER NOT NULL,
    #|  selected_files_sha256 TEXT NOT NULL,
    #|  graph_json_sha256 TEXT NOT NULL,
    #|  provenance_sha256 TEXT NOT NULL,
    #|  ssd_backing_path TEXT NOT NULL,
    #|  ram_cap_bytes INTEGER NOT NULL,
    #|  estimated_full_bytes INTEGER NOT NULL,
    #|  hot_subset_bytes INTEGER NOT NULL,
    #|  hot_node_budget INTEGER NOT NULL,
    #|  hot_edge_budget INTEGER NOT NULL,
    #|  requires_ssd_backing INTEGER NOT NULL,
    #|  storage_origin TEXT NOT NULL,
    #|  context_tier INTEGER NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  admitted_at_ms INTEGER NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_graph_tree_nodes (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  node_id TEXT NOT NULL,
    #|  kind TEXT NOT NULL,
    #|  label TEXT NOT NULL,
    #|  community_id TEXT NOT NULL,
    #|  source_file TEXT NOT NULL,
    #|  god_rank REAL NOT NULL,
    #|  hot_cached INTEGER NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, node_id),
    #|  FOREIGN KEY(workspace_id, tree_sha) REFERENCES k15_graph_trees(workspace_id, tree_sha) ON DELETE CASCADE
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_k15_graph_nodes_hot ON k15_graph_tree_nodes(workspace_id, tree_sha, hot_cached, god_rank DESC, node_id ASC);
  db.exec(ddl)
}

///|
fn k15m_parse_json_str_list(raw : String) -> Array[String] {
  match k15m_parse_json(raw) {
    Ok(K15mJArr(arr)) => {
      let out : Array[String] = []
      for item in arr {
        match item {
          K15mJStr(s) => out.push(s)
          _ => ()
        }
      }
      out
    }
    _ => []
  }
}

///|
fn k15m_parse_tool_digests_json(raw : String) -> Array[(String, String)] {
  match k15m_parse_json(raw) {
    Ok(K15mJObj(m, keys)) => {
      let sorted = k15m_sort_unique(keys)
      let out : Array[(String, String)] = []
      for k in sorted {
        match m.get(k) {
          Some(K15mJStr(v)) => out.push((k, v))
          _ => ()
        }
      }
      out
    }
    _ => []
  }
}

///|
fn k15m_encode_tool_digests_json(digests : Array[(String, String)]) -> String {
  let pairs : Array[(String, String)] = []
  for d in digests {
    pairs.push((d.0, json_quote(d.1)))
  }
  json_kv_obj(pairs)
}

///|
fn k15m_storage_origin_from_label(lbl : String) -> StorageOrigin {
  if lbl == "ram_tmpfs_projection" {
    RamTmpfsProjection
  } else if lbl == "ssd_direct" {
    SsdDirect
  } else {
    SsdAuthoritativeFallback
  }
}

///|
fn k15m_trust_class_from_label(lbl : String) -> TrustClass {
  if lbl == "owner_authenticated" {
    OwnerAuthenticated
  } else if lbl == "verified_receipt" {
    VerifiedReceipt
  } else if lbl == "system_checkpoint" {
    SystemCheckpoint
  } else if lbl == "quarantined" {
    Quarantined
  } else {
    UntrustedEvidence
  }
}

///|
/// Admits a tree-versioned K15 graph snapshot into SQLite (`k15_graph_trees`) (`SRC-065`).
/// Distinct `tree_sha` values (e.g. cut `944adef18f` vs post-cut `c59a7cddd6`) coexist cleanly
/// without aliasing; conflicting provenance for the same `tree_sha` is rejected fail-closed;
/// graphs exceeding the workspace RAM cap (`64 MiB`) MUST supply a durable non-RAM SSD backing path.
pub fn admit_k15_graph_tree(
  db : SqlDb,
  workspace_id : String,
  prov : K15GraphProvenance,
  ssd_backing_path : String,
  ram_cap_bytes? : Int64 = DEFAULT_WORKSPACE_RAM_CAP_BYTES,
  admitted_at_ms? : Int64 = 0L,
) -> Result[K15GraphTreeRecord, DreamscapeError] {
  match
    scrub_and_reject_secrets([
      ("workspace_id", workspace_id),
      ("repo", prov.repo),
      ("rev", prov.rev),
      ("tree_sha", prov.tree_sha),
      ("label", prov.label),
      ("ssd_backing_path", ssd_backing_path),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let plan = match
    plan_k15_graph_ram_partition(workspace_id, prov, ram_cap_bytes~) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let clean_ssd = k15m_trim(ssd_backing_path)
  if clean_ssd.length() == 0 || k15m_has_disallowed_control_chars(clean_ssd, false) {
    return Err(InvalidInput("ssd_backing_path must be a clean non-empty path"))
  }
  if plan.requires_ssd_backing && k15m_is_volatile_ram_path(clean_ssd) {
    return Err(
      CapacityExceeded(
        "graph exceeds workspace RAM cap and requires durable SSD backing (got volatile RAM path: " +
        clean_ssd +
        ")",
      ),
    )
  }
  // Check existing row for aliasing / conflicting provenance on same (workspace_id, tree_sha)
  let check_stmt = match
    db.prepare(
      "SELECT provenance_sha256, rev, graph_json_sha256 FROM k15_graph_trees WHERE workspace_id = ?1 AND tree_sha = ?2;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer check_stmt.finalize()
  match check_stmt.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_stmt.bind_text(2, prov.tree_sha) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if check_stmt.step() == SQLITE_ROW {
    let existing_prov = check_stmt.col_text(0)
    let existing_rev = check_stmt.col_text(1)
    let existing_graph = check_stmt.col_text(2)
    if existing_prov != prov.provenance_sha256 ||
      existing_rev != prov.rev ||
      existing_graph != prov.graph_json_sha256 {
      return Err(
        ReceiptConflict(
          "tree_sha aliasing rejected: existing provenance differs for tree_sha=" +
          prov.tree_sha,
        ),
      )
    }
    return query_k15_graph_tree(db, workspace_id, prov.tree_sha)
  }
  let sanitized_label = sanitize_kg_label(prov.label)
  let eff_trust = enforce_kg_tier3_trust(
    UntrustedEvidence,
    sanitized_label.quarantined,
  )
  let ins = match
    db.prepare(
      (
      #|INSERT INTO k15_graph_trees (
      #|  workspace_id, tree_sha, schema_name, repo, rev, label,
      #|  include_globs_json, exclude_globs_json, tool_version, tool_digests_json,
      #|  node_count, edge_count, community_count, selected_files,
      #|  selected_files_sha256, graph_json_sha256, provenance_sha256,
      #|  ssd_backing_path, ram_cap_bytes, estimated_full_bytes, hot_subset_bytes,
      #|  hot_node_budget, hot_edge_budget, requires_ssd_backing, storage_origin,
      #|  context_tier, trust_class, admitted_at_ms
      #|) VALUES (
      #|  ?1, ?2, ?3, ?4, ?5, ?6,
      #|  ?7, ?8, ?9, ?10,
      #|  ?11, ?12, ?13, ?14,
      #|  ?15, ?16, ?17,
      #|  ?18, ?19, ?20, ?21,
      #|  ?22, ?23, ?24, ?25,
      #|  ?26, ?27, ?28
      #|);
      )
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer ins.finalize()
  let binds : Array[Result[Unit, DreamscapeError]] = [
    ins.bind_text(1, workspace_id),
    ins.bind_text(2, prov.tree_sha),
    ins.bind_text(3, prov.schema),
    ins.bind_text(4, prov.repo),
    ins.bind_text(5, prov.rev),
    ins.bind_text(6, sanitized_label.label),
    ins.bind_text(7, json_str_array(prov.include_globs)),
    ins.bind_text(8, json_str_array(prov.exclude_globs)),
    ins.bind_text(9, prov.tool_version),
    ins.bind_text(10, k15m_encode_tool_digests_json(prov.tool_digests)),
    ins.bind_int64(11, prov.node_count),
    ins.bind_int64(12, prov.edge_count),
    ins.bind_int64(13, prov.community_count),
    ins.bind_int64(14, prov.selected_files),
    ins.bind_text(15, prov.selected_files_sha256),
    ins.bind_text(16, prov.graph_json_sha256),
    ins.bind_text(17, prov.provenance_sha256),
    ins.bind_text(18, clean_ssd),
    ins.bind_int64(19, plan.ram_cap_bytes),
    ins.bind_int64(20, plan.estimated_full_bytes),
    ins.bind_int64(21, plan.hot_subset_bytes),
    ins.bind_int64(22, plan.hot_node_budget),
    ins.bind_int64(23, plan.hot_edge_budget),
    ins.bind_int64(24, if plan.requires_ssd_backing { 1L } else { 0L }),
    ins.bind_text(25, plan.storage_origin.label()),
    ins.bind_int64(26, Tier3Evidence.to_int().to_int64()),
    ins.bind_text(27, eff_trust.label()),
    ins.bind_int64(28, admitted_at_ms),
  ]
  for b in binds {
    match b {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  if ins.step() != SQLITE_DONE {
    return Err(StorageError("failed to insert k15_graph_trees: " + db.errmsg()))
  }
  Ok({
    workspace_id,
    provenance: { ..prov, label: sanitized_label.label },
    ssd_backing_path: clean_ssd,
    ram_cap_bytes: plan.ram_cap_bytes,
    estimated_full_bytes: plan.estimated_full_bytes,
    hot_subset_bytes: plan.hot_subset_bytes,
    hot_node_budget: plan.hot_node_budget,
    hot_edge_budget: plan.hot_edge_budget,
    requires_ssd_backing: plan.requires_ssd_backing,
    storage_origin: plan.storage_origin,
    context_tier: Tier3Evidence,
    trust_class: eff_trust,
    admitted_at_ms,
  })
}

///|
fn k15m_read_graph_tree_row(st : SqlStmt) -> K15GraphTreeRecord {
  let prov : K15GraphProvenance = {
    schema: st.col_text(2),
    repo: st.col_text(3),
    rev: st.col_text(4),
    tree_sha: st.col_text(1),
    label: st.col_text(5),
    include_globs: k15m_parse_json_str_list(st.col_text(6)),
    exclude_globs: k15m_parse_json_str_list(st.col_text(7)),
    tool_version: st.col_text(8),
    tool_digests: k15m_parse_tool_digests_json(st.col_text(9)),
    node_count: st.col_int64(10),
    edge_count: st.col_int64(11),
    community_count: st.col_int64(12),
    selected_files: st.col_int64(13),
    selected_files_sha256: st.col_text(14),
    graph_json_sha256: st.col_text(15),
    provenance_sha256: st.col_text(16),
  }
  {
    workspace_id: st.col_text(0),
    provenance: prov,
    ssd_backing_path: st.col_text(17),
    ram_cap_bytes: st.col_int64(18),
    estimated_full_bytes: st.col_int64(19),
    hot_subset_bytes: st.col_int64(20),
    hot_node_budget: st.col_int64(21),
    hot_edge_budget: st.col_int64(22),
    requires_ssd_backing: st.col_int64(23) != 0L,
    storage_origin: k15m_storage_origin_from_label(st.col_text(24)),
    context_tier: Tier3Evidence,
    trust_class: k15m_trust_class_from_label(st.col_text(26)),
    admitted_at_ms: st.col_int64(27),
  }
}

///|
/// Exact-tree lookup by `(workspace_id, tree_sha)`. Never aliases to an older tree.
pub fn query_k15_graph_tree(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
) -> Result[K15GraphTreeRecord, DreamscapeError] {
  let clean_tree = k15m_to_lower(k15m_trim(tree_sha))
  let st = match
    db.prepare(
      (
      #|SELECT workspace_id, tree_sha, schema_name, repo, rev, label,
      #|  include_globs_json, exclude_globs_json, tool_version, tool_digests_json,
      #|  node_count, edge_count, community_count, selected_files,
      #|  selected_files_sha256, graph_json_sha256, provenance_sha256,
      #|  ssd_backing_path, ram_cap_bytes, estimated_full_bytes, hot_subset_bytes,
      #|  hot_node_budget, hot_edge_budget, requires_ssd_backing, storage_origin,
      #|  context_tier, trust_class, admitted_at_ms
      #|FROM k15_graph_trees
      #|WHERE workspace_id = ?1 AND tree_sha = ?2;
      )
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(2, clean_tree) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if st.step() != SQLITE_ROW {
    return Err(
      StaleGeneration(
        "graph tree unavailable for tree_sha=" +
        clean_tree +
        " (no silent fallback to stale legacy branch)",
      ),
    )
  }
  Ok(k15m_read_graph_tree_row(st))
}

///|
/// Lists all admitted K15 graph trees for a workspace ordered by `tree_sha`.
pub fn list_k15_graph_trees(
  db : SqlDb,
  workspace_id : String,
) -> Result[Array[K15GraphTreeRecord], DreamscapeError] {
  let st = match
    db.prepare(
      (
      #|SELECT workspace_id, tree_sha, schema_name, repo, rev, label,
      #|  include_globs_json, exclude_globs_json, tool_version, tool_digests_json,
      #|  node_count, edge_count, community_count, selected_files,
      #|  selected_files_sha256, graph_json_sha256, provenance_sha256,
      #|  ssd_backing_path, ram_cap_bytes, estimated_full_bytes, hot_subset_bytes,
      #|  hot_node_budget, hot_edge_budget, requires_ssd_backing, storage_origin,
      #|  context_tier, trust_class, admitted_at_ms
      #|FROM k15_graph_trees
      #|WHERE workspace_id = ?1
      #|ORDER BY tree_sha ASC;
      )
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let out : Array[K15GraphTreeRecord] = []
  while st.step() == SQLITE_ROW {
    out.push(k15m_read_graph_tree_row(st))
  }
  Ok(out)
}

///|
/// Inserts tree-partitioned graph nodes while enforcing Tier 3 trust, label sanitation,
/// zero-secret filtering, and the tree's `hot_node_budget` RAM cap (`SRC-065`).
pub fn upsert_k15_graph_tree_nodes(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  nodes : Array[K15GraphTreeNode],
) -> Result[Int, DreamscapeError] {
  let clean_tree = k15m_to_lower(k15m_trim(tree_sha))
  let tree = match query_k15_graph_tree(db, workspace_id, clean_tree) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  // Count existing hot nodes for this tree so hot_node_budget is strictly respected
  let cnt_st = match
    db.prepare(
      "SELECT COUNT(*) FROM k15_graph_tree_nodes WHERE workspace_id = ?1 AND tree_sha = ?2 AND hot_cached = 1;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer cnt_st.finalize()
  match cnt_st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match cnt_st.bind_text(2, clean_tree) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut hot_used : Int64 = if cnt_st.step() == SQLITE_ROW {
    cnt_st.col_int64(0)
  } else {
    0L
  }
  match k15m_sql_begin(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ins = match
    db.prepare(
      (
      #|INSERT OR REPLACE INTO k15_graph_tree_nodes (
      #|  workspace_id, tree_sha, node_id, kind, label, community_id,
      #|  source_file, god_rank, hot_cached, trust_class
      #|) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10);
      )
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(db)
      return Err(e)
    }
  }
  defer ins.finalize()
  let mut inserted = 0
  for n in nodes {
    if k15m_to_lower(k15m_trim(n.tree_sha)) != clean_tree {
      k15m_sql_rollback(db)
      return Err(
        WorkspaceScopeError(
          "node tree_sha mismatch: node belongs to " +
          n.tree_sha +
          ", expected " +
          clean_tree,
        ),
      )
    }
    match
      scrub_and_reject_secrets([
        ("node_id", n.node_id),
        ("kind", n.kind),
        ("label", n.label),
        ("source_file", n.source_file),
      ]) {
      Err(e) => {
        k15m_sql_rollback(db)
        return Err(e)
      }
      Ok(_) => ()
    }
    let san = sanitize_kg_label(n.label)
    let eff_trust = enforce_kg_tier3_trust(n.trust_class, san.quarantined)
    let allow_hot = n.hot_cached && hot_used < tree.hot_node_budget
    if allow_hot {
      hot_used = hot_used + 1L
    }
    ins.reset()
    let binds : Array[Result[Unit, DreamscapeError]] = [
      ins.bind_text(1, workspace_id),
      ins.bind_text(2, clean_tree),
      ins.bind_text(3, n.node_id),
      ins.bind_text(4, n.kind),
      ins.bind_text(5, san.label),
      ins.bind_text(6, n.community_id),
      ins.bind_text(7, n.source_file),
      ins.bind_double(8, n.god_rank),
      ins.bind_int64(9, if allow_hot { 1L } else { 0L }),
      ins.bind_text(10, eff_trust.label()),
    ]
    for b in binds {
      match b {
        Err(e) => {
          k15m_sql_rollback(db)
          return Err(e)
        }
        Ok(_) => ()
      }
    }
    if ins.step() != SQLITE_DONE {
      k15m_sql_rollback(db)
      return Err(
        StorageError("failed to upsert k15_graph_tree_nodes: " + db.errmsg()),
      )
    }
    inserted = inserted + 1
  }
  match k15m_sql_commit(db) {
    Err(e) => {
      k15m_sql_rollback(db)
      Err(e)
    }
    Ok(_) => Ok(inserted)
  }
}

///|
/// Bounded selective paged read of a tree-versioned graph (`SRC-065`).
/// Rejects stale legacy branch caches (`legacy_cache_tree_sha != tree_sha`) and bounds
/// each page strictly within the workspace RAM cap.
pub fn query_k15_graph_tree_page(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  page_index : Int,
  page_size? : Int = K15_GRAPH_DEFAULT_PAGE_SIZE,
  hot_only? : Bool = false,
  legacy_cache_tree_sha? : String? = None,
) -> Result[K15GraphPageResult, DreamscapeError] {
  if page_index < 0 {
    return Err(InvalidInput("page_index must be >= 0"))
  }
  if page_size <= 0 || page_size > K15_GRAPH_MAX_PAGE_SIZE {
    return Err(InvalidInput("page_size out of bounded range (1..2048)"))
  }
  let clean_tree = k15m_to_lower(k15m_trim(tree_sha))
  let tree = match query_k15_graph_tree(db, workspace_id, clean_tree) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let stale_legacy_rejected = match legacy_cache_tree_sha {
    Some(legacy) => k15m_to_lower(k15m_trim(legacy)) != clean_tree
    None => false
  }
  let estimated_page_bytes = page_size.to_int64() *
    K15_GRAPH_HOT_BYTES_PER_NODE_EST
  if estimated_page_bytes > tree.ram_cap_bytes {
    return Err(
      CapacityExceeded(
        "requested graph page exceeds workspace RAM cap (" +
        tree.ram_cap_bytes.to_string() +
        " bytes)",
      ),
    )
  }
  let sql = if hot_only {
    (
    #|SELECT node_id, kind, label, community_id, source_file, god_rank, hot_cached, trust_class
    #|FROM k15_graph_tree_nodes
    #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND hot_cached = 1
    #|ORDER BY god_rank DESC, node_id ASC
    #|LIMIT ?3 OFFSET ?4;
    )
  } else {
    (
    #|SELECT node_id, kind, label, community_id, source_file, god_rank, hot_cached, trust_class
    #|FROM k15_graph_tree_nodes
    #|WHERE workspace_id = ?1 AND tree_sha = ?2
    #|ORDER BY god_rank DESC, node_id ASC
    #|LIMIT ?3 OFFSET ?4;
    )
  }
  let st = match db.prepare(sql) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  let offset = page_index.to_int64() * page_size.to_int64()
  let binds : Array[Result[Unit, DreamscapeError]] = [
    st.bind_text(1, workspace_id),
    st.bind_text(2, clean_tree),
    st.bind_int64(3, page_size.to_int64()),
    st.bind_int64(4, offset),
  ]
  for b in binds {
    match b {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let nodes : Array[K15GraphTreeNode] = []
  while st.step() == SQLITE_ROW {
    nodes.push({
      tree_sha: clean_tree,
      node_id: st.col_text(0),
      kind: st.col_text(1),
      label: st.col_text(2),
      community_id: st.col_text(3),
      source_file: st.col_text(4),
      god_rank: st.col_double(5),
      hot_cached: st.col_int64(6) != 0L,
      trust_class: k15m_trust_class_from_label(st.col_text(7)),
    })
  }
  let ps64 = page_size.to_int64()
  let total_pages = ((tree.provenance.node_count + ps64 - 1L) / ps64).to_int()
  let actual_page_bytes = nodes.length().to_int64() *
    K15_GRAPH_HOT_BYTES_PER_NODE_EST
  let origin = if stale_legacy_rejected || (!(hot_only) && tree.requires_ssd_backing) {
    SsdAuthoritativeFallback
  } else {
    RamTmpfsProjection
  }
  Ok({
    workspace_id,
    tree_sha: clean_tree,
    rev: tree.provenance.rev,
    page_index,
    page_size,
    total_nodes: tree.provenance.node_count,
    total_pages,
    estimated_page_bytes: actual_page_bytes,
    within_ram_cap: actual_page_bytes <= tree.ram_cap_bytes,
    storage_origin: origin,
    stale_legacy_rejected,
    provenance_sha256: tree.provenance.provenance_sha256,
    nodes,
  })
}

// ============================================================================
// SECTION 2: SRC-066 — Pure-MoonBit Versioned `ontology-v2.yaml` (v2.6.0)
// ============================================================================

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15OntologySourceManifest {
  source_path : String
  source_rev : String
  tree_sha : String
  expected_sha256 : String
  verified_signature_digest : String
  signer_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15OntologyPropertyDef {
  owner_kind : String // "class" | "relation" | "global"
  owner_id : String
  prop_name : String
  value_type : String
  is_key : Bool
  is_unique : Bool
  must_exist : Bool
  one_of : Array[String]
  description : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15OntologyClassDef {
  class_key : String
  label : String
  description : String
  aliases : Array[String]
  sub_class_of : Array[String]
  part_of : Array[String]
  properties : Array[K15OntologyPropertyDef]
}

///|
#derive(Eq, Debug)
pub(all) struct K15OntologyRelationDef {
  rel_key : String
  rel_type : String
  description : String
  from_class : String
  to_class : String
  properties : Array[K15OntologyPropertyDef]
}

///|
#derive(Eq, Debug)
pub(all) struct K15OntologyDisjointPair {
  class_a : String
  class_b : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15ParsedOntology {
  schema : String
  version : String
  ontology_id : String
  name : String
  description : String
  classes : Array[K15OntologyClassDef]
  relations : Array[K15OntologyRelationDef]
  global_properties : Array[K15OntologyPropertyDef]
  disjoint_pairs : Array[K15OntologyDisjointPair]
  source_sha256 : String
  canonical_digest : String
  context_tier : ContextTier
  trust_class : TrustClass
  preview_only : Bool
  signature_verified : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct K15OntologySummary {
  workspace_id : String
  tree_sha : String
  version : String
  ontology_id : String
  source_sha256 : String
  canonical_digest : String
  class_count : Int
  relation_count : Int
  property_count : Int
  disjoint_count : Int
  context_tier : ContextTier
  trust_class : TrustClass
  published_at_ms : Int64
  signature_verified : Bool
}

///|
/// Computes the canonical HMAC-SHA256 admission signature over a K15 ontology
/// source manifest and raw YAML payload (`Sol M8`).
pub fn k15_sign_ontology_manifest(
  hmac_signing_key : String,
  manifest : K15OntologySourceManifest,
  raw_yaml : String,
) -> String {
  let actual_sha = sha256_hex(raw_yaml)
  hmac_sha256_hex(
    hmac_signing_key,
    k15m_to_lower(k15m_trim(manifest.tree_sha)) +
    "|" +
    k15m_to_lower(k15m_trim(manifest.source_rev)) +
    "|" +
    manifest.source_path +
    "|" +
    manifest.signer_id +
    "|" +
    actual_sha,
  )
}

///|
fn k15m_yaml_unquote(raw : String) -> String {
  let t = k15m_trim(raw)
  let cs = t.to_array()
  if cs.length() >= 2 &&
    ((cs[0] == '\'' && cs[cs.length() - 1] == '\'') ||
    (cs[0] == '"' && cs[cs.length() - 1] == '"')) {
    k15m_slice_chars(cs, 1, cs.length() - 1)
  } else {
    t
  }
}

///|
fn k15m_yaml_strip_inline_comment(s : String) -> String {
  let cs = s.to_array()
  let mut in_single = false
  let mut in_double = false
  let sb = StringBuilder()
  for i = 0; i < cs.length(); i = i + 1 {
    let c = cs[i]
    if c == '\'' && !(in_double) {
      in_single = !(in_single)
      sb.write_char(c)
    } else if c == '"' && !(in_single) {
      in_double = !(in_double)
      sb.write_char(c)
    } else if c == '#' &&
      !(in_single) &&
      !(in_double) &&
      (i == 0 || cs[i - 1] == ' ') {
      break
    } else {
      sb.write_char(c)
    }
  }
  k15m_trim(sb.to_string())
}

///|
fn k15m_yaml_has_unsafe_construct(line : String) -> String? {
  // Reject tabs in leading indentation
  let cs = line.to_array()
  let mut ind = 0
  while ind < cs.length() && (cs[ind] == ' ' || cs[ind] == '\t') {
    if cs[ind] == '\t' {
      return Some("tab indentation is forbidden in strict K15 YAML")
    }
    ind = ind + 1
  }
  let trimmed = k15m_trim(line)
  if trimmed.length() == 0 || k15m_starts_with(trimmed, "#") {
    return None
  }
  // Scan outside quoted strings for YAML tags (! / !!), anchors (&), aliases (*), merge key (<<:)
  let mut in_single = false
  let mut in_double = false
  let tcs = trimmed.to_array()
  for i = 0; i < tcs.length(); i = i + 1 {
    let c = tcs[i]
    if c == '\'' && !(in_double) {
      in_single = !(in_single)
      continue
    }
    if c == '"' && !(in_single) {
      in_double = !(in_double)
      continue
    }
    if in_single || in_double {
      continue
    }
    if c == '#' && (i == 0 || tcs[i - 1] == ' ') {
      break
    }
    if c == '!' {
      let prev_sep = i == 0 || tcs[i - 1] == ' ' || tcs[i - 1] == ':' || tcs[i - 1] == '['
      if prev_sep && i + 1 < tcs.length() && tcs[i + 1] != ' ' {
        return Some("unsupported YAML tag detected")
      }
    }
    if c == '&' {
      let prev_sep = i == 0 || tcs[i - 1] == ' ' || tcs[i - 1] == ':'
      if prev_sep && i + 1 < tcs.length() && k15m_is_word_char(tcs[i + 1]) {
        return Some("unsupported YAML anchor (&) detected")
      }
    }
    if c == '*' {
      let prev_sep = i == 0 || tcs[i - 1] == ' ' || tcs[i - 1] == ':' || tcs[i - 1] == '[' || tcs[i - 1] == '-'
      if prev_sep && i + 1 < tcs.length() && k15m_is_word_char(tcs[i + 1]) {
        return Some("unsupported YAML alias expansion (*) detected")
      }
    }
  }
  if k15m_starts_with(trimmed, "<<:") || k15m_starts_with(trimmed, "<< :") {
    return Some("unsupported YAML merge key (<<) detected")
  }
  None
}

///|
fn k15m_yaml_split_kv(trimmed : String) -> (String, String)? {
  let cs = trimmed.to_array()
  let mut in_single = false
  let mut in_double = false
  for i = 0; i < cs.length(); i = i + 1 {
    let c = cs[i]
    if c == '\'' && !(in_double) {
      in_single = !(in_single)
    } else if c == '"' && !(in_single) {
      in_double = !(in_double)
    } else if c == ':' && !(in_single) && !(in_double) {
      if i + 1 == cs.length() || cs[i + 1] == ' ' {
        let k = k15m_yaml_unquote(k15m_slice_chars(cs, 0, i))
        let v = k15m_yaml_strip_inline_comment(
          k15m_slice_chars(cs, i + 1, cs.length()),
        )
        return Some((k, v))
      }
    }
  }
  None
}

///|
fn k15m_yaml_parse_inline_list(val : String) -> Array[String] {
  let t = k15m_trim(val)
  let cs = t.to_array()
  if cs.length() >= 2 && cs[0] == '[' && cs[cs.length() - 1] == ']' {
    let inner = k15m_slice_chars(cs, 1, cs.length() - 1)
    let parts = k15m_split_char(inner, ',')
    let out : Array[String] = []
    for p in parts {
      let clean = k15m_yaml_unquote(p)
      if clean.length() > 0 {
        out.push(clean)
      }
    }
    out
  } else {
    let clean = k15m_yaml_unquote(t)
    if clean.length() > 0 { [clean] } else { [] }
  }
}

///|
fn k15m_is_valid_ontology_prop_type(t : String) -> Bool {
  match k15m_trim(t) {
    "STRING"
    | "INTEGER"
    | "FLOAT"
    | "BOOLEAN"
    | "DATETIME"
    | "DATE"
    | "LIST"
    | "STRING_LIST"
    | "LIST<STRING>"
    | "LIST<INTEGER>"
    | "LIST<FLOAT>"
    | "JSON"
    | "BYTES" => true
    _ => false
  }
}

///|
fn k15m_is_allowed_ontology_schema(s : String) -> Bool {
  s == "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json" ||
  s == "k15-ontology/2.6.0" ||
  s == "k15-ontology/2"
}

///|
pub const K15_MAX_ONTOLOGY_YAML_BYTES : Int = 2_097_152

///|
pub const K15_MAX_ONTOLOGY_YAML_LINES : Int = 32_768

///|
pub const K15_MAX_ONTOLOGY_YAML_INDENT : Int = 32

///|
pub const K15_MAX_ONTOLOGY_CYCLE_WORK : Int = 200_000

///|
fn k15m_is_all_zero_hex(s : String) -> Bool {
  if s.length() == 0 {
    return true
  }
  for c in s.to_array() {
    if c != '0' {
      return false
    }
  }
  true
}

///|
/// Iterative bounded 3-color cycle detector (`Sol Med #8`): uses an explicit
/// heap stack (no unbounded recursion) and enforces a strict work budget across
/// visited nodes and examined edges.
fn k15m_detect_cycle_in_edges(
  nodes : Array[String],
  adj : Map[String, Array[String]],
  kind_label : String,
  work_budget? : Int = K15_MAX_ONTOLOGY_CYCLE_WORK,
) -> Result[Unit, DreamscapeError] {
  let color : Map[String, Int] = Map([])
  for n in nodes {
    color.set(n, 0)
  }
  let budget = if work_budget < 1 { 1 } else { work_budget }
  let mut work_used = 0
  for start in nodes {
    let st = match color.get(start) {
      Some(c) => c
      None => 0
    }
    if st != 0 {
      continue
    }
    let stack : Array[(String, Int)] = [(start, 0)]
    color.set(start, 1)
    while stack.length() > 0 {
      work_used = work_used + 1
      if work_used > budget {
        return Err(
          CapacityExceeded(
            "ontology " + kind_label + " cycle check exceeded work budget",
          ),
        )
      }
      let top_idx = stack.length() - 1
      let (u, next_i) = stack[top_idx]
      let nbrs = match adj.get(u) {
        Some(xs) => xs
        None => []
      }
      if next_i >= nbrs.length() {
        color.set(u, 2)
        ignore(stack.pop())
      } else {
        stack[top_idx] = (u, next_i + 1)
        let v = nbrs[next_i]
        let vst = match color.get(v) {
          Some(c) => c
          None => 0
        }
        if vst == 1 {
          return Err(
            CycleDetected(
              "cyclic " + kind_label + " hierarchy detected involving: " + u + " -> " + v,
            ),
          )
        }
        if vst == 0 {
          color.set(v, 1)
          stack.push((v, 0))
        }
      }
    }
  }
  Ok(())
}

///|
fn k15m_is_ancestor_bounded(
  start : String,
  target : String,
  parents : Map[String, Array[String]],
  work_budget : Int,
) -> Result[Bool, DreamscapeError] {
  let visited : Map[String, Bool] = Map([])
  let stack : Array[String] = [start]
  let budget = if work_budget < 1 { 1 } else { work_budget }
  let mut work_used = 0
  while stack.length() > 0 {
    work_used = work_used + 1
    if work_used > budget {
      return Err(
        CapacityExceeded("ontology ancestor check exceeded work budget"),
      )
    }
    let cur = stack.pop().unwrap()
    if visited.contains(cur) {
      continue
    }
    visited.set(cur, true)
    let ps = match parents.get(cur) {
      Some(xs) => xs
      None => []
    }
    for p in ps {
      work_used = work_used + 1
      if work_used > budget {
        return Err(
          CapacityExceeded("ontology ancestor check exceeded work budget"),
        )
      }
      if p == target {
        return Ok(true)
      }
      if !(visited.contains(p)) {
        stack.push(p)
      }
    }
  }
  Ok(false)
}

///|
priv struct K15mOntPropBuilder {
  owner_kind : String
  owner_id : String
  prop_name : String
  mut value_type : String
  mut is_key : Bool
  mut is_unique : Bool
  mut must_exist : Bool
  one_of : Array[String]
  mut description : String
}

///|
priv struct K15mOntClassBuilder {
  class_key : String
  mut label : String
  mut description : String
  aliases : Array[String]
  sub_class_of : Array[String]
  part_of : Array[String]
  disjoint_with : Array[String]
  properties : Array[K15mOntPropBuilder]
}

///|
priv struct K15mOntRelBuilder {
  rel_key : String
  mut rel_type : String
  mut description : String
  mut from_class : String
  mut to_class : String
  properties : Array[K15mOntPropBuilder]
}

///|
fn k15m_finalize_prop(p : K15mOntPropBuilder) -> Result[K15OntologyPropertyDef, DreamscapeError] {
  let vt = k15m_trim(p.value_type)
  if vt.length() == 0 {
    return Err(
      OntologyValidationFailed(
        "property '" + p.owner_id + "." + p.prop_name + "' missing declared type",
      ),
    )
  }
  if !(k15m_is_valid_ontology_prop_type(vt)) {
    return Err(
      OntologyValidationFailed(
        "unresolved property type '" +
        vt +
        "' on '" +
        p.owner_id +
        "." +
        p.prop_name +
        "'",
      ),
    )
  }
  Ok({
    owner_kind: p.owner_kind,
    owner_id: p.owner_id,
    prop_name: p.prop_name,
    value_type: vt,
    is_key: p.is_key,
    is_unique: p.is_unique,
    must_exist: p.must_exist,
    one_of: p.one_of,
    description: sanitize_kg_label(p.description).label,
  })
}

///|
/// Pure-MoonBit versioned `ontology-v2.yaml` (v2.6.0) parser and strict validator (`SRC-066`).
/// Validates provenance SHA-256 + signature digest, rejects unsupported YAML tags/aliases/merges,
/// rejects unknown semantic fields, resolves all class/property/relation/disjoint references,
/// rejects cyclic `subClassOf`/`implied` and `partOf` hierarchies, and tags output strictly
/// as advisory `Tier 3` (`Tier3Evidence`, `UntrustedEvidence`).
pub fn parse_and_validate_k15_ontology_yaml(
  raw_yaml : String,
  manifest : K15OntologySourceManifest,
  required_version? : String = K15_DEFAULT_ONTOLOGY_VERSION,
  hmac_signing_key? : String = "",
  allow_unverified_preview? : Bool = false,
  max_lines? : Int = K15_MAX_ONTOLOGY_YAML_LINES,
  max_indent? : Int = K15_MAX_ONTOLOGY_YAML_INDENT,
  cycle_work_budget? : Int = K15_MAX_ONTOLOGY_CYCLE_WORK,
) -> Result[K15ParsedOntology, DreamscapeError] {
  // 1. Bound raw input size & validate source provenance BEFORE parsing YAML
  if raw_yaml.length() > K15_MAX_ONTOLOGY_YAML_BYTES {
    return Err(
      CapacityExceeded(
        "ontology YAML exceeds maximum byte cap (" +
        K15_MAX_ONTOLOGY_YAML_BYTES.to_string() +
        ")",
      ),
    )
  }
  if k15m_trim(raw_yaml).length() == 0 {
    return Err(OntologyValidationFailed("empty ontology YAML"))
  }
  if !(k15m_is_hex_sha(manifest.source_rev, 7, 40)) {
    return Err(
      OntologyValidationFailed("ontology manifest has invalid source_rev"),
    )
  }
  if !(k15m_is_hex_sha(manifest.tree_sha, 7, 40)) {
    return Err(
      OntologyValidationFailed("ontology manifest has invalid tree_sha"),
    )
  }
  if !(k15m_is_hex_sha(manifest.expected_sha256, 64, 64)) ||
    k15m_is_all_zero_hex(manifest.expected_sha256) {
    return Err(
      OntologyValidationFailed(
        "ontology manifest expected_sha256 must be non-zero 64-char hex",
      ),
    )
  }
  let sig_trim = k15m_to_lower(k15m_trim(manifest.verified_signature_digest))
  if !(k15m_is_hex_sha(sig_trim, 64, 64)) ||
    k15m_is_all_zero_hex(sig_trim) ||
    k15m_trim(manifest.signer_id).length() == 0 ||
    k15m_trim(manifest.source_path).length() == 0 ||
    !(is_safe_relative_path(manifest.source_path)) {
    return Err(
      AuthorizationDenied(
        "ontology manifest requires valid 64-hex verified_signature_digest, signer_id, and safe relative source_path",
      ),
    )
  }
  // Verify actual computed SHA-256 content digest against manifest (never trust caller shape alone)
  let actual_sha = sha256_hex(raw_yaml)
  if !(
      constant_time_eq_str(actual_sha, k15m_to_lower(manifest.expected_sha256)),
    ) {
    return Err(
      OntologyValidationFailed(
        "ontology source SHA-256 mismatch against verified manifest",
      ),
    )
  }
  // Reject signature digest trivially copied from unsigned content hash
  if constant_time_eq_str(sig_trim, actual_sha) {
    return Err(
      AuthorizationDenied(
        "ontology manifest verified_signature_digest cannot equal unsigned content sha256",
      ),
    )
  }
  // Mandatory cryptographic HMAC verification for authoritative admission (`Sol M8`):
  // An absent verification key is REJECTED fail-closed unless caller explicitly
  // requests unverified preview mode (`allow_unverified_preview=true`), which
  // marks the result `preview_only=true, signature_verified=false`.
  let mut signature_verified = false
  let mut preview_only = false
  if k15m_trim(hmac_signing_key).length() > 0 {
    let expected_sig = hmac_sha256_hex(
      hmac_signing_key,
      k15m_to_lower(k15m_trim(manifest.tree_sha)) +
      "|" +
      k15m_to_lower(k15m_trim(manifest.source_rev)) +
      "|" +
      manifest.source_path +
      "|" +
      manifest.signer_id +
      "|" +
      actual_sha,
    )
    if !(constant_time_eq_str(sig_trim, expected_sig)) {
      return Err(
        AuthorizationDenied(
          "ontology manifest HMAC signature verification failed",
        ),
      )
    }
    signature_verified = true
    preview_only = false
  } else if allow_unverified_preview {
    signature_verified = false
    preview_only = true
  } else {
    return Err(
      AuthorizationDenied(
        "authoritative ontology admission requires a non-empty HMAC verification key",
      ),
    )
  }
  match
    scrub_and_reject_secrets([
      ("ontology_source_path", manifest.source_path),
      ("ontology_signer_id", manifest.signer_id),
      ("ontology_yaml", raw_yaml),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if k15m_has_disallowed_control_chars(raw_yaml, true) {
    return Err(OntologyValidationFailed("control character in ontology YAML"))
  }

  // 2. Preprocess lines: enforce line cap & fail-closed security scan
  let eff_max_lines = if max_lines < 1 { 1 } else { max_lines }
  let eff_max_indent = if max_indent < 2 { 2 } else { max_indent }
  let raw_lines = k15m_split_lines(raw_yaml)
  if raw_lines.length() > eff_max_lines {
    return Err(
      CapacityExceeded(
        "ontology YAML exceeds maximum line cap (" +
        eff_max_lines.to_string() +
        ")",
      ),
    )
  }
  for idx = 0; idx < raw_lines.length(); idx = idx + 1 {
    match k15m_yaml_has_unsafe_construct(raw_lines[idx]) {
      Some(reason) =>
        return Err(
          OntologyValidationFailed(
            "unsafe YAML at line " + (idx + 1).to_string() + ": " + reason,
          ),
        )
      None => ()
    }
  }

  let mut schema = ""
  let mut version = ""
  let mut ontology_id = ""
  let mut name = ""
  let mut description = ""
  let seen_top_keys : Map[String, Bool] = Map([])

  let class_builders : Array[K15mOntClassBuilder] = []
  let rel_builders : Array[K15mOntRelBuilder] = []
  let global_prop_builders : Array[K15mOntPropBuilder] = []
  let raw_disjoints : Array[(String, String)] = []

  // Top-level state machine
  let mut top_sec = ""
  let mut cur_class : K15mOntClassBuilder? = None
  let mut cur_rel : K15mOntRelBuilder? = None
  let mut cur_prop : K15mOntPropBuilder? = None
  let mut class_sub = "" // "aliases" | "labels" | "properties" | "subClassOf" | "partOf" | "disjoint"
  let mut labels_sub = "" // "implied"
  let mut rel_sub = "" // "from" | "to" | "properties"
  let mut prop_sub = "" // "one_of"
  let mut cur_disjoint_group : Array[String] = []
  let mut in_multiline_quote : Char? = None
  let mut block_scalar_indent = -1

  let mut i = 0
  while i < raw_lines.length() {
    let line = raw_lines[i]
    let cs = line.to_array()
    let mut ind = 0
    while ind < cs.length() && cs[ind] == ' ' {
      ind = ind + 1
    }
    let trimmed = k15m_trim(line)

    // Handle active multiline quoted string continuation
    match in_multiline_quote {
      Some(qch) => {
        // Scan until unescaped closing quote
        let mut closed = false
        let mut j = 0
        while j < cs.length() {
          if cs[j] == qch {
            if qch == '\'' && j + 1 < cs.length() && cs[j + 1] == '\'' {
              j = j + 2
              continue
            }
            closed = true
            break
          }
          j = j + 1
        }
        if closed {
          in_multiline_quote = None
        }
        i = i + 1
        continue
      }
      None => ()
    }

    // Handle active block scalar (`|` or `>`)
    if block_scalar_indent >= 0 {
      if trimmed.length() == 0 || ind > block_scalar_indent {
        i = i + 1
        continue
      } else {
        block_scalar_indent = -1
      }
    }

    if trimmed.length() == 0 || k15m_starts_with(trimmed, "#") {
      i = i + 1
      continue
    }

    if ind > eff_max_indent {
      return Err(
        OntologyValidationFailed(
          "ontology YAML nesting/indentation depth " +
          ind.to_string() +
          " exceeds max limit " +
          eff_max_indent.to_string() +
          " at line " +
          (i + 1).to_string(),
        ),
      )
    }

    // Helper: detect if a scalar value starts a multiline quote or block scalar
    fn check_multiline_start(val : String, key_indent : Int) -> (Char?, Int) {
      let vt = k15m_trim(val)
      if vt == "|" || vt == "|-" || vt == "|+" || vt == ">" || vt == ">-" || vt == ">+" {
        return (None, key_indent)
      }
      let vcs = vt.to_array()
      if vcs.length() >= 1 && (vcs[0] == '\'' || vcs[0] == '"') {
        let q = vcs[0]
        if vcs.length() == 1 || vcs[vcs.length() - 1] != q {
          return (Some(q), -1)
        }
      }
      (None, -1)
    }

    if ind == 0 {
      // Flush any open disjoint group
      if cur_disjoint_group.length() >= 2 {
        for a = 0; a < cur_disjoint_group.length(); a = a + 1 {
          for b = a + 1; b < cur_disjoint_group.length(); b = b + 1 {
            raw_disjoints.push((cur_disjoint_group[a], cur_disjoint_group[b]))
          }
        }
        cur_disjoint_group = []
      }
      cur_class = None
      cur_rel = None
      cur_prop = None
      class_sub = ""
      labels_sub = ""
      rel_sub = ""
      prop_sub = ""
      match k15m_yaml_split_kv(trimmed) {
        None =>
          return Err(
            OntologyValidationFailed(
              "invalid top-level YAML line " + (i + 1).to_string(),
            ),
          )
        Some((k, v)) => {
          let (mq, bs) = check_multiline_start(v, 0)
          in_multiline_quote = mq
          block_scalar_indent = bs
          let canon_top = match k {
            "nodes" | "classes" => "classes"
            "relationships" | "relations" => "relations"
            _ => k
          }
          if seen_top_keys.contains(canon_top) {
            return Err(
              OntologyValidationFailed(
                "duplicate top-level YAML key '" +
                k +
                "' at line " +
                (i + 1).to_string(),
              ),
            )
          }
          seen_top_keys.set(canon_top, true)
          match k {
            "schema" => {
              schema = k15m_yaml_unquote(v)
              top_sec = "header"
            }
            "version" => {
              version = k15m_yaml_unquote(v)
              top_sec = "header"
            }
            "id" => {
              ontology_id = k15m_yaml_unquote(v)
              top_sec = "header"
            }
            "name" => {
              name = k15m_yaml_unquote(v)
              top_sec = "header"
            }
            "description" => {
              description = k15m_yaml_unquote(v)
              top_sec = "header"
            }
            "nodes" | "classes" => top_sec = "classes"
            "relationships" | "relations" => top_sec = "relations"
            "properties" => top_sec = "properties"
            "disjoint" => top_sec = "disjoint"
            "extensions" => top_sec = "extensions"
            _ =>
              return Err(
                OntologyValidationFailed(
                  "unknown semantic top-level field in ontology YAML: " + k,
                ),
              )
          }
        }
      }
      i = i + 1
      continue
    }

    // Ignore body of `extensions:` (already scanned for unsafe tags/aliases/secrets)
    if top_sec == "extensions" {
      i = i + 1
      continue
    }

    if top_sec == "disjoint" {
      if k15m_starts_with(trimmed, "- ") {
        let item = k15m_trim(k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()))
        if k15m_starts_with(item, "[") {
          let pair = k15m_yaml_parse_inline_list(item)
          if pair.length() < 2 {
            return Err(
              OntologyValidationFailed(
                "disjoint entry requires at least 2 classes at line " +
                (i + 1).to_string(),
              ),
            )
          }
          for a = 0; a < pair.length(); a = a + 1 {
            for b = a + 1; b < pair.length(); b = b + 1 {
              raw_disjoints.push((pair[a], pair[b]))
            }
          }
        } else {
          cur_disjoint_group.push(k15m_yaml_unquote(item))
        }
      } else {
        match k15m_yaml_split_kv(trimmed) {
          Some((_, v)) => {
            if cur_disjoint_group.length() >= 2 {
              for a = 0; a < cur_disjoint_group.length(); a = a + 1 {
                for b = a + 1; b < cur_disjoint_group.length(); b = b + 1 {
                  raw_disjoints.push((cur_disjoint_group[a], cur_disjoint_group[b]))
                }
              }
              cur_disjoint_group = []
            }
            if v.length() > 0 {
              let items = k15m_yaml_parse_inline_list(v)
              for a = 0; a < items.length(); a = a + 1 {
                for b = a + 1; b < items.length(); b = b + 1 {
                  raw_disjoints.push((items[a], items[b]))
                }
              }
            }
          }
          None =>
            return Err(
              OntologyValidationFailed(
                "invalid disjoint entry at line " + (i + 1).to_string(),
              ),
            )
        }
      }
      i = i + 1
      continue
    }

    if top_sec == "properties" {
      if ind == 2 {
        prop_sub = ""
        match k15m_yaml_split_kv(trimmed) {
          Some((pk, _)) => {
            let pb : K15mOntPropBuilder = {
              owner_kind: "global",
              owner_id: "global",
              prop_name: pk,
              value_type: "",
              is_key: false,
              is_unique: false,
              must_exist: false,
              one_of: [],
              description: "",
            }
            global_prop_builders.push(pb)
            cur_prop = Some(pb)
          }
          None =>
            return Err(
              OntologyValidationFailed(
                "invalid top-level property at line " + (i + 1).to_string(),
              ),
            )
        }
      } else if ind >= 4 {
        match cur_prop {
          Some(pb) =>
            if k15m_starts_with(trimmed, "- ") && prop_sub == "one_of" {
              let item = k15m_yaml_unquote(
                k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
              )
              pb.one_of.push(item)
            } else {
              match k15m_yaml_split_kv(trimmed) {
                Some((k, v)) => {
                  let (mq, bs) = check_multiline_start(v, ind)
                  in_multiline_quote = mq
                  block_scalar_indent = bs
                  prop_sub = ""
                  match k {
                    "type" => pb.value_type = k15m_yaml_unquote(v)
                    "key" => pb.is_key = k15m_yaml_unquote(v) == "true"
                    "unique" => pb.is_unique = k15m_yaml_unquote(v) == "true"
                    "must_exist" | "required" =>
                      pb.must_exist = k15m_yaml_unquote(v) == "true"
                    "description" => pb.description = k15m_yaml_unquote(v)
                    "domain" | "class" => ()
                    "one_of" => {
                      prop_sub = "one_of"
                      if v.length() > 0 {
                        for it in k15m_yaml_parse_inline_list(v) {
                          pb.one_of.push(it)
                        }
                      }
                    }
                    _ =>
                      return Err(
                        OntologyValidationFailed(
                          "unknown property schema key '" +
                          k +
                          "' at line " +
                          (i + 1).to_string(),
                        ),
                      )
                  }
                }
                None => ()
              }
            }
          None => ()
        }
      }
      i = i + 1
      continue
    }

    if top_sec == "classes" {
      if ind == 2 {
        cur_prop = None
        class_sub = ""
        labels_sub = ""
        prop_sub = ""
        match k15m_yaml_split_kv(trimmed) {
          Some((ck, _)) => {
            let cb : K15mOntClassBuilder = {
              class_key: ck,
              label: ck,
              description: "",
              aliases: [],
              sub_class_of: [],
              part_of: [],
              disjoint_with: [],
              properties: [],
            }
            class_builders.push(cb)
            cur_class = Some(cb)
          }
          None =>
            return Err(
              OntologyValidationFailed(
                "invalid class declaration at line " + (i + 1).to_string(),
              ),
            )
        }
      } else if ind == 4 {
        cur_prop = None
        labels_sub = ""
        prop_sub = ""
        match cur_class {
          None =>
            return Err(
              OntologyValidationFailed(
                "orphaned class field at line " + (i + 1).to_string(),
              ),
            )
          Some(cb) =>
            if k15m_starts_with(trimmed, "- ") {
              let item = k15m_yaml_unquote(
                k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
              )
              if class_sub == "aliases" {
                cb.aliases.push(item)
              } else if class_sub == "subClassOf" {
                cb.sub_class_of.push(item)
              } else if class_sub == "partOf" {
                cb.part_of.push(item)
              } else if class_sub == "disjoint" {
                cb.disjoint_with.push(item)
              } else {
                return Err(
                  OntologyValidationFailed(
                    "unexpected list item in class '" +
                    cb.class_key +
                    "' at line " +
                    (i + 1).to_string(),
                  ),
                )
              }
            } else {
              match k15m_yaml_split_kv(trimmed) {
                None =>
                  return Err(
                    OntologyValidationFailed(
                      "invalid class attribute at line " + (i + 1).to_string(),
                    ),
                  )
                Some((k, v)) => {
                  let (mq, bs) = check_multiline_start(v, ind)
                  in_multiline_quote = mq
                  block_scalar_indent = bs
                  class_sub = ""
                  match k {
                    "label" => cb.label = k15m_yaml_unquote(v)
                    "labels" => class_sub = "labels"
                    "description" => cb.description = k15m_yaml_unquote(v)
                    "aliases" => {
                      class_sub = "aliases"
                      if v.length() > 0 {
                        for it in k15m_yaml_parse_inline_list(v) {
                          cb.aliases.push(it)
                        }
                      }
                    }
                    "subClassOf" | "subclass_of" | "parents" => {
                      class_sub = "subClassOf"
                      if v.length() > 0 {
                        for it in k15m_yaml_parse_inline_list(v) {
                          cb.sub_class_of.push(it)
                        }
                      }
                    }
                    "partOf" | "part_of" => {
                      class_sub = "partOf"
                      if v.length() > 0 {
                        for it in k15m_yaml_parse_inline_list(v) {
                          cb.part_of.push(it)
                        }
                      }
                    }
                    "disjoint" | "disjointWith" => {
                      class_sub = "disjoint"
                      if v.length() > 0 {
                        for it in k15m_yaml_parse_inline_list(v) {
                          cb.disjoint_with.push(it)
                        }
                      }
                    }
                    "properties" => class_sub = "properties"
                    _ =>
                      return Err(
                        OntologyValidationFailed(
                          "unknown semantic field '" +
                          k +
                          "' on class '" +
                          cb.class_key +
                          "'",
                        ),
                      )
                  }
                }
              }
            }
        }
      } else if ind == 6 {
        prop_sub = ""
        match cur_class {
          None => ()
          Some(cb) =>
            if class_sub == "labels" {
              if k15m_starts_with(trimmed, "- ") && labels_sub == "implied" {
                let item = k15m_yaml_unquote(
                  k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
                )
                cb.sub_class_of.push(item)
              } else {
                match k15m_yaml_split_kv(trimmed) {
                  Some((lk, lv)) => {
                    labels_sub = ""
                    match lk {
                      "identifier" => cb.label = k15m_yaml_unquote(lv)
                      "implied" => {
                        labels_sub = "implied"
                        if lv.length() > 0 {
                          for it in k15m_yaml_parse_inline_list(lv) {
                            cb.sub_class_of.push(it)
                          }
                        }
                      }
                      _ =>
                        return Err(
                          OntologyValidationFailed(
                            "unknown labels key '" + lk + "' on class '" + cb.class_key + "'",
                          ),
                        )
                    }
                  }
                  None =>
                    return Err(
                      OntologyValidationFailed(
                        "invalid labels entry at line " + (i + 1).to_string(),
                      ),
                    )
                }
              }
            } else if class_sub == "properties" {
              match k15m_yaml_split_kv(trimmed) {
                Some((pk, _)) => {
                  let pb : K15mOntPropBuilder = {
                    owner_kind: "class",
                    owner_id: cb.class_key,
                    prop_name: pk,
                    value_type: "",
                    is_key: false,
                    is_unique: false,
                    must_exist: false,
                    one_of: [],
                    description: "",
                  }
                  cb.properties.push(pb)
                  cur_prop = Some(pb)
                }
                None =>
                  return Err(
                    OntologyValidationFailed(
                      "invalid class property name at line " + (i + 1).to_string(),
                    ),
                  )
              }
            } else if k15m_starts_with(trimmed, "- ") {
              let item = k15m_yaml_unquote(
                k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
              )
              if class_sub == "aliases" {
                cb.aliases.push(item)
              } else if class_sub == "subClassOf" {
                cb.sub_class_of.push(item)
              } else if class_sub == "partOf" {
                cb.part_of.push(item)
              } else if class_sub == "disjoint" {
                cb.disjoint_with.push(item)
              }
            }
        }
      } else if ind >= 8 {
        match cur_class {
          None => ()
          Some(cb) =>
            if class_sub == "labels" && labels_sub == "implied" && k15m_starts_with(trimmed, "- ") {
              let item = k15m_yaml_unquote(
                k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
              )
              cb.sub_class_of.push(item)
            } else if class_sub == "properties" {
              match cur_prop {
                Some(pb) =>
                  if k15m_starts_with(trimmed, "- ") && prop_sub == "one_of" {
                    let item = k15m_yaml_unquote(
                      k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
                    )
                    pb.one_of.push(item)
                  } else {
                    match k15m_yaml_split_kv(trimmed) {
                      Some((pk, pv)) => {
                        let (mq, bs) = check_multiline_start(pv, ind)
                        in_multiline_quote = mq
                        block_scalar_indent = bs
                        prop_sub = ""
                        match pk {
                          "type" => pb.value_type = k15m_yaml_unquote(pv)
                          "key" => pb.is_key = k15m_yaml_unquote(pv) == "true"
                          "unique" => pb.is_unique = k15m_yaml_unquote(pv) == "true"
                          "must_exist" | "required" =>
                            pb.must_exist = k15m_yaml_unquote(pv) == "true"
                          "description" => pb.description = k15m_yaml_unquote(pv)
                          "one_of" => {
                            prop_sub = "one_of"
                            if pv.length() > 0 {
                              for it in k15m_yaml_parse_inline_list(pv) {
                                pb.one_of.push(it)
                              }
                            }
                          }
                          _ =>
                            return Err(
                              OntologyValidationFailed(
                                "unknown property attribute '" +
                                pk +
                                "' on '" +
                                cb.class_key +
                                "." +
                                pb.prop_name +
                                "'",
                              ),
                            )
                        }
                      }
                      None => ()
                    }
                  }
                None => ()
              }
            }
        }
      }
      i = i + 1
      continue
    }

    if top_sec == "relations" {
      if ind == 2 {
        cur_prop = None
        rel_sub = ""
        prop_sub = ""
        match k15m_yaml_split_kv(trimmed) {
          Some((rk, _)) => {
            let rb : K15mOntRelBuilder = {
              rel_key: rk,
              rel_type: rk,
              description: "",
              from_class: "",
              to_class: "",
              properties: [],
            }
            rel_builders.push(rb)
            cur_rel = Some(rb)
          }
          None =>
            return Err(
              OntologyValidationFailed(
                "invalid relation declaration at line " + (i + 1).to_string(),
              ),
            )
        }
      } else if ind == 4 {
        cur_prop = None
        prop_sub = ""
        match cur_rel {
          None =>
            return Err(
              OntologyValidationFailed(
                "orphaned relation field at line " + (i + 1).to_string(),
              ),
            )
          Some(rb) =>
            match k15m_yaml_split_kv(trimmed) {
              None =>
                return Err(
                  OntologyValidationFailed(
                    "invalid relation attribute at line " + (i + 1).to_string(),
                  ),
                )
              Some((k, v)) => {
                let (mq, bs) = check_multiline_start(v, ind)
                in_multiline_quote = mq
                block_scalar_indent = bs
                rel_sub = ""
                match k {
                  "type" => rb.rel_type = k15m_yaml_unquote(v)
                  "description" => rb.description = k15m_yaml_unquote(v)
                  "from" | "domain" => {
                    rel_sub = "from"
                    if v.length() > 0 {
                      rb.from_class = k15m_yaml_unquote(v)
                    }
                  }
                  "to" | "range" => {
                    rel_sub = "to"
                    if v.length() > 0 {
                      rb.to_class = k15m_yaml_unquote(v)
                    }
                  }
                  "properties" => rel_sub = "properties"
                  _ =>
                    return Err(
                      OntologyValidationFailed(
                        "unknown semantic field '" +
                        k +
                        "' on relation '" +
                        rb.rel_key +
                        "'",
                      ),
                    )
                }
              }
            }
        }
      } else if ind == 6 {
        prop_sub = ""
        match cur_rel {
          None => ()
          Some(rb) =>
            if rel_sub == "from" {
              match k15m_yaml_split_kv(trimmed) {
                Some(("node", v)) => rb.from_class = k15m_yaml_unquote(v)
                Some((bad, _)) =>
                  return Err(
                    OntologyValidationFailed(
                      "unknown 'from' key '" + bad + "' on relation '" + rb.rel_key + "'",
                    ),
                  )
                None => ()
              }
            } else if rel_sub == "to" {
              match k15m_yaml_split_kv(trimmed) {
                Some(("node", v)) => rb.to_class = k15m_yaml_unquote(v)
                Some((bad, _)) =>
                  return Err(
                    OntologyValidationFailed(
                      "unknown 'to' key '" + bad + "' on relation '" + rb.rel_key + "'",
                    ),
                  )
                None => ()
              }
            } else if rel_sub == "properties" {
              match k15m_yaml_split_kv(trimmed) {
                Some((pk, _)) => {
                  let pb : K15mOntPropBuilder = {
                    owner_kind: "relation",
                    owner_id: rb.rel_key,
                    prop_name: pk,
                    value_type: "",
                    is_key: false,
                    is_unique: false,
                    must_exist: false,
                    one_of: [],
                    description: "",
                  }
                  rb.properties.push(pb)
                  cur_prop = Some(pb)
                }
                None => ()
              }
            }
        }
      } else if ind >= 8 {
        match cur_rel {
          None => ()
          Some(rb) =>
            if rel_sub == "properties" {
              match cur_prop {
                Some(pb) =>
                  if k15m_starts_with(trimmed, "- ") && prop_sub == "one_of" {
                    let item = k15m_yaml_unquote(
                      k15m_slice_chars(trimmed.to_array(), 2, trimmed.to_array().length()),
                    )
                    pb.one_of.push(item)
                  } else {
                    match k15m_yaml_split_kv(trimmed) {
                      Some((pk, pv)) => {
                        let (mq, bs) = check_multiline_start(pv, ind)
                        in_multiline_quote = mq
                        block_scalar_indent = bs
                        prop_sub = ""
                        match pk {
                          "type" => pb.value_type = k15m_yaml_unquote(pv)
                          "key" => pb.is_key = k15m_yaml_unquote(pv) == "true"
                          "unique" => pb.is_unique = k15m_yaml_unquote(pv) == "true"
                          "must_exist" | "required" =>
                            pb.must_exist = k15m_yaml_unquote(pv) == "true"
                          "description" => pb.description = k15m_yaml_unquote(pv)
                          "one_of" => {
                            prop_sub = "one_of"
                            if pv.length() > 0 {
                              for it in k15m_yaml_parse_inline_list(pv) {
                                pb.one_of.push(it)
                              }
                            }
                          }
                          _ =>
                            return Err(
                              OntologyValidationFailed(
                                "unknown relation property key '" +
                                pk +
                                "' on '" +
                                rb.rel_key +
                                "." +
                                pb.prop_name +
                                "'",
                              ),
                            )
                        }
                      }
                      None => ()
                    }
                  }
                None => ()
              }
            }
        }
      }
      i = i + 1
      continue
    }

    i = i + 1
  }

  // Flush final disjoint group
  if cur_disjoint_group.length() >= 2 {
    for a = 0; a < cur_disjoint_group.length(); a = a + 1 {
      for b = a + 1; b < cur_disjoint_group.length(); b = b + 1 {
        raw_disjoints.push((cur_disjoint_group[a], cur_disjoint_group[b]))
      }
    }
  }

  // 3. Strict header & version checks (no network fetch!)
  if schema.length() > 0 && !(k15m_is_allowed_ontology_schema(schema)) {
    return Err(
      OntologyValidationFailed(
        "unsupported ontology schema identifier (offline allowlist enforced): " +
        schema,
      ),
    )
  }
  if version.length() == 0 {
    return Err(OntologyValidationFailed("ontology YAML missing 'version'"))
  }
  if required_version.length() > 0 && version != required_version {
    return Err(
      OntologyValidationFailed(
        "ontology version mismatch: got " +
        version +
        ", expected " +
        required_version,
      ),
    )
  }
  if class_builders.length() == 0 {
    return Err(
      OntologyValidationFailed("ontology YAML declares zero classes/nodes"),
    )
  }

  // 4. Build symbol table mapping BOTH class_key and label -> canonical class_key
  let key_lookup : Map[String, String] = Map([])
  let all_class_keys : Array[String] = []
  for cb in class_builders {
    if key_lookup.contains(cb.class_key) {
      return Err(
        OntologyValidationFailed("duplicate class key: " + cb.class_key),
      )
    }
    key_lookup.set(cb.class_key, cb.class_key)
    all_class_keys.push(cb.class_key)
  }
  for cb in class_builders {
    if cb.label.length() > 0 && !(key_lookup.contains(cb.label)) {
      key_lookup.set(cb.label, cb.class_key)
    }
  }

  // 5. Resolve & validate subClassOf, partOf, properties, relations, disjoint pairs
  let sub_adj : Map[String, Array[String]] = Map([])
  let part_adj : Map[String, Array[String]] = Map([])
  let classes : Array[K15OntologyClassDef] = []
  let all_disjoint_pairs : Array[K15OntologyDisjointPair] = []

  for cb in class_builders {
    let resolved_subs : Array[String] = []
    for raw_p in cb.sub_class_of {
      match key_lookup.get(raw_p) {
        None =>
          return Err(
            OntologyValidationFailed(
              "unresolved subClassOf/implied parent '" +
              raw_p +
              "' on class '" +
              cb.class_key +
              "'",
            ),
          )
        Some(canon) => {
          if canon == cb.class_key {
            return Err(
              CycleDetected("self-cycle in subClassOf on class: " + cb.class_key),
            )
          }
          resolved_subs.push(canon)
        }
      }
    }
    sub_adj.set(cb.class_key, k15m_sort_unique(resolved_subs))

    let resolved_parts : Array[String] = []
    for raw_w in cb.part_of {
      match key_lookup.get(raw_w) {
        None =>
          return Err(
            OntologyValidationFailed(
              "unresolved partOf parent '" +
              raw_w +
              "' on class '" +
              cb.class_key +
              "'",
            ),
          )
        Some(canon) => {
          if canon == cb.class_key {
            return Err(
              CycleDetected("self-cycle in partOf on class: " + cb.class_key),
            )
          }
          resolved_parts.push(canon)
        }
      }
    }
    part_adj.set(cb.class_key, k15m_sort_unique(resolved_parts))

    for d_other in cb.disjoint_with {
      raw_disjoints.push((cb.class_key, d_other))
    }

    let final_props : Array[K15OntologyPropertyDef] = []
    for pb in cb.properties {
      match k15m_finalize_prop(pb) {
        Ok(fp) => final_props.push(fp)
        Err(e) => return Err(e)
      }
    }
    let clean_aliases : Array[String] = []
    for al in cb.aliases {
      clean_aliases.push(sanitize_kg_label(al).label)
    }
    classes.push({
      class_key: cb.class_key,
      label: sanitize_kg_label(cb.label).label,
      description: sanitize_kg_label(cb.description).label,
      aliases: clean_aliases,
      sub_class_of: k15m_sort_unique(resolved_subs),
      part_of: k15m_sort_unique(resolved_parts),
      properties: final_props,
    })
  }

  // Reject cyclic subClassOf and partOf taxonomies within strict work budget!
  match
    k15m_detect_cycle_in_edges(
      all_class_keys,
      sub_adj,
      "subClassOf",
      work_budget=cycle_work_budget,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    k15m_detect_cycle_in_edges(
      all_class_keys,
      part_adj,
      "partOf",
      work_budget=cycle_work_budget,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Validate relations
  let relations : Array[K15OntologyRelationDef] = []
  let seen_rels : Map[String, Bool] = Map([])
  for rb in rel_builders {
    if seen_rels.contains(rb.rel_key) {
      return Err(OntologyValidationFailed("duplicate relation: " + rb.rel_key))
    }
    seen_rels.set(rb.rel_key, true)
    let from_canon = match key_lookup.get(rb.from_class) {
      Some(c) => c
      None =>
        return Err(
          OntologyValidationFailed(
            "unresolved relation domain/from class '" +
            rb.from_class +
            "' on relation '" +
            rb.rel_key +
            "'",
          ),
        )
    }
    let to_canon = match key_lookup.get(rb.to_class) {
      Some(c) => c
      None =>
        return Err(
          OntologyValidationFailed(
            "unresolved relation range/to class '" +
            rb.to_class +
            "' on relation '" +
            rb.rel_key +
            "'",
          ),
        )
    }
    let rprops : Array[K15OntologyPropertyDef] = []
    for pb in rb.properties {
      match k15m_finalize_prop(pb) {
        Ok(fp) => rprops.push(fp)
        Err(e) => return Err(e)
      }
    }
    relations.push({
      rel_key: rb.rel_key,
      rel_type: sanitize_kg_label(rb.rel_type).label,
      description: sanitize_kg_label(rb.description).label,
      from_class: from_canon,
      to_class: to_canon,
      properties: rprops,
    })
  }

  // Validate global properties
  let global_properties : Array[K15OntologyPropertyDef] = []
  for pb in global_prop_builders {
    match k15m_finalize_prop(pb) {
      Ok(fp) => global_properties.push(fp)
      Err(e) => return Err(e)
    }
  }

  // Validate disjoint pairs: both endpoints must resolve, cannot be equal, cannot be ancestor/descendant
  let seen_disjoint : Map[String, Bool] = Map([])
  for pair in raw_disjoints {
    let ca = match key_lookup.get(pair.0) {
      Some(c) => c
      None =>
        return Err(
          OntologyValidationFailed("unresolved disjoint class: " + pair.0),
        )
    }
    let cb = match key_lookup.get(pair.1) {
      Some(c) => c
      None =>
        return Err(
          OntologyValidationFailed("unresolved disjoint class: " + pair.1),
        )
    }
    if ca == cb {
      return Err(
        OntologyValidationFailed("class cannot be disjoint with itself: " + ca),
      )
    }
    let ca_anc_cb = match
      k15m_is_ancestor_bounded(ca, cb, sub_adj, cycle_work_budget) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let cb_anc_ca = match
      k15m_is_ancestor_bounded(cb, ca, sub_adj, cycle_work_budget) {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if ca_anc_cb || cb_anc_ca {
      return Err(
        OntologyValidationFailed(
          "disjoint classes cannot stand in subClassOf relationship: " +
          ca +
          " vs " +
          cb,
        ),
      )
    }
    let (lo, hi) = if k15m_lex_compare(ca, cb) <= 0 { (ca, cb) } else { (cb, ca) }
    let dk = lo + "|" + hi
    if !(seen_disjoint.contains(dk)) {
      seen_disjoint.set(dk, true)
      all_disjoint_pairs.push({ class_a: lo, class_b: hi })
    }
  }

  let canonical_summary = json_kv_obj([
    ("schema", json_quote(schema)),
    ("version", json_quote(version)),
    ("id", json_quote(ontology_id)),
    ("classes", classes.length().to_string()),
    ("relations", relations.length().to_string()),
    ("global_properties", global_properties.length().to_string()),
    ("disjoint_pairs", all_disjoint_pairs.length().to_string()),
    ("source_sha256", json_quote(actual_sha)),
    ("tier", Tier3Evidence.to_int().to_string()),
  ])
  Ok({
    schema: if schema.length() == 0 { "k15-ontology/2.6.0" } else { schema },
    version,
    ontology_id: if ontology_id.length() == 0 {
      "hoskinson-workspace-kg"
    } else {
      ontology_id
    },
    name: sanitize_kg_label(name).label,
    description: sanitize_kg_label(description).label,
    classes,
    relations,
    global_properties,
    disjoint_pairs: all_disjoint_pairs,
    source_sha256: actual_sha,
    canonical_digest: sha256_hex(canonical_summary),
    context_tier: Tier3Evidence,
    trust_class: UntrustedEvidence,
    preview_only,
    signature_verified,
  })
}

///|
fn k15_ontology_has_sig_verified_col(
  db : SqlDb,
) -> Result[(Bool, Bool), DreamscapeError] {
  let mut table_exists = false
  let mut has_col = false
  match db.prepare("PRAGMA table_info(k15_ontology_versions);") {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let mut rc = st.step()
      while rc == SQLITE_ROW {
        table_exists = true
        if st.col_text(1) == "signature_verified" {
          has_col = true
        }
        rc = st.step()
      }
      if rc != SQLITE_DONE {
        Err(
          StorageError(
            "PRAGMA table_info(k15_ontology_versions) failed (\{rc}): " +
            db.errmsg(),
          ),
        )
      } else {
        Ok((table_exists, has_col))
      }
    }
  }
}

///|
fn k15_ontology_ensure_sig_verified_col(
  db : SqlDb,
) -> Result[Unit, DreamscapeError] {
  let (table_exists, has_col) = match k15_ontology_has_sig_verified_col(db) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if table_exists && !has_col {
    return db.exec(
      "ALTER TABLE k15_ontology_versions ADD COLUMN signature_verified INTEGER NOT NULL DEFAULT 0;",
    )
  }
  Ok(())
}

///|
/// Initializes SQLite tables for versioned K15 advisory Tier 3 ontologies (`SRC-066`).
pub fn k15_ontology_init_schema(db : SqlDb) -> Result[Unit, DreamscapeError] {
  let ddl =
    #|CREATE TABLE IF NOT EXISTS k15_ontology_versions (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  schema_name TEXT NOT NULL,
    #|  version TEXT NOT NULL,
    #|  ontology_id TEXT NOT NULL,
    #|  name TEXT NOT NULL,
    #|  source_path TEXT NOT NULL,
    #|  source_rev TEXT NOT NULL,
    #|  source_sha256 TEXT NOT NULL,
    #|  canonical_digest TEXT NOT NULL,
    #|  signer_id TEXT NOT NULL,
    #|  class_count INTEGER NOT NULL,
    #|  relation_count INTEGER NOT NULL,
    #|  property_count INTEGER NOT NULL,
    #|  disjoint_count INTEGER NOT NULL,
    #|  context_tier INTEGER NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  published_at_ms INTEGER NOT NULL,
    #|  signature_verified INTEGER NOT NULL DEFAULT 0,
    #|  PRIMARY KEY(workspace_id, tree_sha)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_ontology_classes (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  class_key TEXT NOT NULL,
    #|  label TEXT NOT NULL,
    #|  aliases_json TEXT NOT NULL,
    #|  subclass_json TEXT NOT NULL,
    #|  partof_json TEXT NOT NULL,
    #|  context_tier INTEGER NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, class_key)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_ontology_relations (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  rel_key TEXT NOT NULL,
    #|  rel_type TEXT NOT NULL,
    #|  from_class TEXT NOT NULL,
    #|  to_class TEXT NOT NULL,
    #|  context_tier INTEGER NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, rel_key)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_ontology_disjoint (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  class_a TEXT NOT NULL,
    #|  class_b TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, class_a, class_b)
    #|);
  match db.exec(ddl) {
    Err(e) => Err(e)
    Ok(_) => k15_ontology_ensure_sig_verified_col(db)
  }
}

///|
/// Atomically validates and publishes a K15 YAML ontology strictly as advisory `Tier 3`
/// for `(workspace_id, manifest.tree_sha)` (`SRC-066`).
/// If parsing or validation fails, the candidate is rejected as a whole and any previous
/// verified ontology in SQLite remains completely untouched!
pub fn publish_k15_ontology_from_yaml(
  db : SqlDb,
  workspace_id : String,
  raw_yaml : String,
  manifest : K15OntologySourceManifest,
  required_version? : String = K15_DEFAULT_ONTOLOGY_VERSION,
  hmac_signing_key? : String = "",
  published_at_ms? : Int64 = 0L,
) -> Result[K15OntologySummary, DreamscapeError] {
  if k15m_trim(workspace_id).length() == 0 {
    return Err(InvalidInput("workspace_id is required"))
  }
  // Authoritative admission strictly requires a non-empty HMAC verification key (`Sol M8`).
  // Full validation happens BEFORE touching SQLite so previous verified ontology is never damaged!
  let parsed = match
    parse_and_validate_k15_ontology_yaml(
      raw_yaml,
      manifest,
      required_version~,
      hmac_signing_key~,
      allow_unverified_preview=false,
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let clean_tree = k15m_to_lower(k15m_trim(manifest.tree_sha))
  let mut prop_count = parsed.global_properties.length()
  for c in parsed.classes {
    prop_count = prop_count + c.properties.length()
  }
  for r in parsed.relations {
    prop_count = prop_count + r.properties.length()
  }
  match k15_ontology_ensure_sig_verified_col(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match k15m_sql_begin(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Replace tree-scoped advisory definitions atomically
  let del_sqls : Array[String] = [
    "DELETE FROM k15_ontology_classes WHERE workspace_id = ?1 AND tree_sha = ?2;",
    "DELETE FROM k15_ontology_relations WHERE workspace_id = ?1 AND tree_sha = ?2;",
    "DELETE FROM k15_ontology_disjoint WHERE workspace_id = ?1 AND tree_sha = ?2;",
  ]
  for ds in del_sqls {
    let st = match db.prepare(ds) {
      Ok(s) => s
      Err(e) => {
        k15m_sql_rollback(db)
        return Err(e)
      }
    }
    let b1 = st.bind_text(1, workspace_id)
    let b2 = st.bind_text(2, clean_tree)
    let rc = match (b1, b2) {
      (Ok(_), Ok(_)) => st.step()
      _ => -1
    }
    st.finalize()
    if rc != SQLITE_DONE {
      k15m_sql_rollback(db)
      return Err(StorageError("failed clearing prior ontology rows"))
    }
  }
  let ins_v = match
    db.prepare(
      (
      #|INSERT OR REPLACE INTO k15_ontology_versions (
      #|  workspace_id, tree_sha, schema_name, version, ontology_id, name,
      #|  source_path, source_rev, source_sha256, canonical_digest, signer_id,
      #|  class_count, relation_count, property_count, disjoint_count,
      #|  context_tier, trust_class, published_at_ms, signature_verified
      #|) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,?19);
      )
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(db)
      return Err(e)
    }
  }
  let vbinds : Array[Result[Unit, DreamscapeError]] = [
    ins_v.bind_text(1, workspace_id),
    ins_v.bind_text(2, clean_tree),
    ins_v.bind_text(3, parsed.schema),
    ins_v.bind_text(4, parsed.version),
    ins_v.bind_text(5, parsed.ontology_id),
    ins_v.bind_text(6, parsed.name),
    ins_v.bind_text(7, manifest.source_path),
    ins_v.bind_text(8, manifest.source_rev),
    ins_v.bind_text(9, parsed.source_sha256),
    ins_v.bind_text(10, parsed.canonical_digest),
    ins_v.bind_text(11, manifest.signer_id),
    ins_v.bind_int64(12, parsed.classes.length().to_int64()),
    ins_v.bind_int64(13, parsed.relations.length().to_int64()),
    ins_v.bind_int64(14, prop_count.to_int64()),
    ins_v.bind_int64(15, parsed.disjoint_pairs.length().to_int64()),
    ins_v.bind_int64(16, Tier3Evidence.to_int().to_int64()),
    ins_v.bind_text(17, UntrustedEvidence.label()),
    ins_v.bind_int64(18, published_at_ms),
    ins_v.bind_int64(19, if parsed.signature_verified { 1L } else { 0L }),
  ]
  for b in vbinds {
    match b {
      Err(e) => {
        ins_v.finalize()
        k15m_sql_rollback(db)
        return Err(e)
      }
      Ok(_) => ()
    }
  }
  let vrc = ins_v.step()
  ins_v.finalize()
  if vrc != SQLITE_DONE {
    k15m_sql_rollback(db)
    return Err(StorageError("failed to insert k15_ontology_versions"))
  }

  let ins_c = match
    db.prepare(
      (
      #|INSERT INTO k15_ontology_classes (
      #|  workspace_id, tree_sha, class_key, label, aliases_json, subclass_json, partof_json, context_tier, trust_class
      #|) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9);
      )
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(db)
      return Err(e)
    }
  }
  for c in parsed.classes {
    ins_c.reset()
    let cbs : Array[Result[Unit, DreamscapeError]] = [
      ins_c.bind_text(1, workspace_id),
      ins_c.bind_text(2, clean_tree),
      ins_c.bind_text(3, c.class_key),
      ins_c.bind_text(4, c.label),
      ins_c.bind_text(5, json_str_array(c.aliases)),
      ins_c.bind_text(6, json_str_array(c.sub_class_of)),
      ins_c.bind_text(7, json_str_array(c.part_of)),
      ins_c.bind_int64(8, Tier3Evidence.to_int().to_int64()),
      ins_c.bind_text(9, UntrustedEvidence.label()),
    ]
    for b in cbs {
      match b {
        Err(e) => {
          ins_c.finalize()
          k15m_sql_rollback(db)
          return Err(e)
        }
        Ok(_) => ()
      }
    }
    if ins_c.step() != SQLITE_DONE {
      ins_c.finalize()
      k15m_sql_rollback(db)
      return Err(StorageError("failed inserting k15_ontology_classes"))
    }
  }
  ins_c.finalize()

  let ins_r = match
    db.prepare(
      (
      #|INSERT INTO k15_ontology_relations (
      #|  workspace_id, tree_sha, rel_key, rel_type, from_class, to_class, context_tier, trust_class
      #|) VALUES (?1,?2,?3,?4,?5,?6,?7,?8);
      )
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(db)
      return Err(e)
    }
  }
  for r in parsed.relations {
    ins_r.reset()
    let rbs : Array[Result[Unit, DreamscapeError]] = [
      ins_r.bind_text(1, workspace_id),
      ins_r.bind_text(2, clean_tree),
      ins_r.bind_text(3, r.rel_key),
      ins_r.bind_text(4, r.rel_type),
      ins_r.bind_text(5, r.from_class),
      ins_r.bind_text(6, r.to_class),
      ins_r.bind_int64(7, Tier3Evidence.to_int().to_int64()),
      ins_r.bind_text(8, UntrustedEvidence.label()),
    ]
    for b in rbs {
      match b {
        Err(e) => {
          ins_r.finalize()
          k15m_sql_rollback(db)
          return Err(e)
        }
        Ok(_) => ()
      }
    }
    if ins_r.step() != SQLITE_DONE {
      ins_r.finalize()
      k15m_sql_rollback(db)
      return Err(StorageError("failed inserting k15_ontology_relations"))
    }
  }
  ins_r.finalize()

  let ins_d = match
    db.prepare(
      "INSERT INTO k15_ontology_disjoint (workspace_id, tree_sha, class_a, class_b) VALUES (?1,?2,?3,?4);",
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(db)
      return Err(e)
    }
  }
  for d in parsed.disjoint_pairs {
    ins_d.reset()
    let dbs : Array[Result[Unit, DreamscapeError]] = [
      ins_d.bind_text(1, workspace_id),
      ins_d.bind_text(2, clean_tree),
      ins_d.bind_text(3, d.class_a),
      ins_d.bind_text(4, d.class_b),
    ]
    for b in dbs {
      match b {
        Err(e) => {
          ins_d.finalize()
          k15m_sql_rollback(db)
          return Err(e)
        }
        Ok(_) => ()
      }
    }
    if ins_d.step() != SQLITE_DONE {
      ins_d.finalize()
      k15m_sql_rollback(db)
      return Err(StorageError("failed inserting k15_ontology_disjoint"))
    }
  }
  ins_d.finalize()

  match k15m_sql_commit(db) {
    Err(e) => {
      k15m_sql_rollback(db)
      Err(e)
    }
    Ok(_) =>
      Ok({
        workspace_id,
        tree_sha: clean_tree,
        version: parsed.version,
        ontology_id: parsed.ontology_id,
        source_sha256: parsed.source_sha256,
        canonical_digest: parsed.canonical_digest,
        class_count: parsed.classes.length(),
        relation_count: parsed.relations.length(),
        property_count: prop_count,
        disjoint_count: parsed.disjoint_pairs.length(),
        context_tier: Tier3Evidence,
        trust_class: UntrustedEvidence,
        published_at_ms,
        signature_verified: parsed.signature_verified,
      })
  }
}

///|
/// Reads the currently published advisory Tier 3 ontology summary for `(workspace_id, tree_sha)`.
/// Returns the persisted `signature_verified` boolean (`false` for legacy rows
/// lacking the column or persisted with `0`, never hardcoding `true` — `Sol M8`).
pub fn load_k15_ontology_for_tree(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
) -> Result[K15OntologySummary, DreamscapeError] {
  let clean_tree = k15m_to_lower(k15m_trim(tree_sha))
  let (table_exists, has_sig_col) = match
    k15_ontology_has_sig_verified_col(db) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if !table_exists {
    return Err(
      StaleGeneration("no verified ontology published for tree_sha=" + clean_tree),
    )
  }
  let sql = if has_sig_col {
    (
      #|SELECT version, ontology_id, source_sha256, canonical_digest,
      #|  class_count, relation_count, property_count, disjoint_count,
      #|  published_at_ms, signature_verified
      #|FROM k15_ontology_versions
      #|WHERE workspace_id = ?1 AND tree_sha = ?2;
    )
  } else {
    (
      #|SELECT version, ontology_id, source_sha256, canonical_digest,
      #|  class_count, relation_count, property_count, disjoint_count, published_at_ms
      #|FROM k15_ontology_versions
      #|WHERE workspace_id = ?1 AND tree_sha = ?2;
    )
  }
  let st = match db.prepare(sql) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(2, clean_tree) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rc = st.step()
  if rc == SQLITE_DONE {
    return Err(
      StaleGeneration("no verified ontology published for tree_sha=" + clean_tree),
    )
  }
  if rc != SQLITE_ROW {
    return Err(
      StorageError(
        "failed reading k15_ontology_versions (\{rc}): " + db.errmsg(),
      ),
    )
  }
  let sig_verified = if has_sig_col { st.col_int64(9) != 0L } else { false }
  Ok({
    workspace_id,
    tree_sha: clean_tree,
    version: st.col_text(0),
    ontology_id: st.col_text(1),
    source_sha256: st.col_text(2),
    canonical_digest: st.col_text(3),
    class_count: st.col_int64(4).to_int(),
    relation_count: st.col_int64(5).to_int(),
    property_count: st.col_int64(6).to_int(),
    disjoint_count: st.col_int64(7).to_int(),
    context_tier: Tier3Evidence,
    trust_class: UntrustedEvidence,
    published_at_ms: st.col_int64(8),
    signature_verified: sig_verified,
  })
}

// ============================================================================
// SECTION 3: SRC-067 — Event-Derived K15 Instance State & Settled Query
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum K15LedgerEventKind {
  ProgramSettled
  KeyBound
  ContractDeployed
  TxRecorded
  ReadbackVerified
  OracleVerdict
  GoalLinked
}

///|
pub fn K15LedgerEventKind::label(self : K15LedgerEventKind) -> String {
  match self {
    ProgramSettled => "ProgramSettled"
    KeyBound => "KeyBound"
    ContractDeployed => "ContractDeployed"
    TxRecorded => "TxRecorded"
    ReadbackVerified => "ReadbackVerified"
    OracleVerdict => "OracleVerdict"
    GoalLinked => "GoalLinked"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct K15LedgerEvent {
  event_id : String
  event_seq : Int64
  workspace_id : String
  tree_sha : String
  event_head : String
  receipt_id : String
  receipt_digest : String
  source_trust : TrustClass
  hand_edited : Bool
  kind : K15LedgerEventKind
  program_id : String
  key_id : String
  manifest_id : String
  contract_instance : String
  tx_hash : String
  proof_artifact_id : String
  verdict : String // "GREEN" | "RED" | "VERIFIED" | "FAILED" | "PENDING" | "UNKNOWN"
  goal_id : String
  oracle_modules_green : Int
  oracle_modules_total : Int
  recorded_at_ms : Int64
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15SettledProgramEntry {
  program_id : String
  key_ids : Array[String]
  manifest_id : String
  contract_instance : String
  tx_hash : String
  proof_artifact_id : String
  readback_receipt_id : String
  settlement_receipt_id : String
  oracle_verdict : String
  oracle_receipt_id : String
  linked_goals : Array[String]
  tree_sha : String
  event_head : String
  settled_at_seq : Int64
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15ExcludedProgramEntry {
  program_id : String
  reason : String
  latest_verdict : String
  latest_receipt_id : String
  latest_seq : Int64
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15SettledProgramsReport {
  workspace_id : String
  tree_sha : String
  event_head : String
  event_seq : Int64
  settled_count : Int
  settled_programs : Array[K15SettledProgramEntry]
  excluded_programs : Array[K15ExcludedProgramEntry]
  oracle_verdict : String
  oracle_receipt_id : String
  oracle_modules_green : Int
  oracle_modules_total : Int
  projection_fresh : Bool
  report_digest : String
}

///|
pub struct K15InstanceStore {
  db : SqlDb
  workspace_id : String
  verifier_hmac_key : String
}

///|
pub fn K15InstanceStore::init_schema(
  db : SqlDb,
) -> Result[Unit, DreamscapeError] {
  let ddl =
    #|CREATE TABLE IF NOT EXISTS k15_instance_heads (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  event_head TEXT NOT NULL,
    #|  last_seq INTEGER NOT NULL,
    #|  oracle_verdict TEXT NOT NULL,
    #|  oracle_receipt_id TEXT NOT NULL,
    #|  oracle_modules_green INTEGER NOT NULL,
    #|  oracle_modules_total INTEGER NOT NULL,
    #|  oracle_seq INTEGER NOT NULL,
    #|  oracle_verified INTEGER NOT NULL DEFAULT 0,
    #|  PRIMARY KEY(workspace_id, tree_sha)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_instance_events (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  event_id TEXT NOT NULL,
    #|  event_seq INTEGER NOT NULL,
    #|  event_head TEXT NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  receipt_digest TEXT NOT NULL,
    #|  source_trust TEXT NOT NULL,
    #|  kind TEXT NOT NULL,
    #|  program_id TEXT NOT NULL,
    #|  key_id TEXT NOT NULL,
    #|  manifest_id TEXT NOT NULL,
    #|  contract_instance TEXT NOT NULL,
    #|  tx_hash TEXT NOT NULL,
    #|  proof_artifact_id TEXT NOT NULL,
    #|  verdict TEXT NOT NULL,
    #|  goal_id TEXT NOT NULL,
    #|  oracle_modules_green INTEGER NOT NULL,
    #|  oracle_modules_total INTEGER NOT NULL,
    #|  payload_digest TEXT NOT NULL,
    #|  recorded_at_ms INTEGER NOT NULL,
    #|  receipt_verified INTEGER NOT NULL DEFAULT 0,
    #|  verifier_id TEXT NOT NULL DEFAULT '',
    #|  PRIMARY KEY(workspace_id, tree_sha, event_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_k15_events_seq ON k15_instance_events(workspace_id, tree_sha, event_seq ASC);
    #|CREATE TABLE IF NOT EXISTS k15_program_state (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  program_id TEXT NOT NULL,
    #|  manifest_id TEXT NOT NULL,
    #|  contract_instance TEXT NOT NULL,
    #|  tx_hash TEXT NOT NULL,
    #|  proof_artifact_id TEXT NOT NULL,
    #|  proof_tx_hash TEXT NOT NULL DEFAULT '',
    #|  proof_contract_instance TEXT NOT NULL DEFAULT '',
    #|  readback_verdict TEXT NOT NULL,
    #|  readback_receipt_id TEXT NOT NULL,
    #|  readback_seq INTEGER NOT NULL,
    #|  readback_tx_hash TEXT NOT NULL DEFAULT '',
    #|  readback_contract_instance TEXT NOT NULL DEFAULT '',
    #|  readback_verified INTEGER NOT NULL DEFAULT 0,
    #|  settlement_verdict TEXT NOT NULL,
    #|  settlement_receipt_id TEXT NOT NULL,
    #|  settlement_seq INTEGER NOT NULL,
    #|  settlement_tx_hash TEXT NOT NULL DEFAULT '',
    #|  settlement_contract_instance TEXT NOT NULL DEFAULT '',
    #|  settlement_verified INTEGER NOT NULL DEFAULT 0,
    #|  latest_verdict TEXT NOT NULL,
    #|  latest_receipt_id TEXT NOT NULL,
    #|  latest_seq INTEGER NOT NULL,
    #|  red_seq INTEGER NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, program_id)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_program_keys (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  program_id TEXT NOT NULL,
    #|  key_id TEXT NOT NULL,
    #|  manifest_id TEXT NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, program_id, key_id)
    #|);
    #|CREATE TABLE IF NOT EXISTS k15_program_goals (
    #|  workspace_id TEXT NOT NULL,
    #|  tree_sha TEXT NOT NULL,
    #|  program_id TEXT NOT NULL,
    #|  goal_id TEXT NOT NULL,
    #|  receipt_id TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, tree_sha, program_id, goal_id)
    #|);
  match db.exec(ddl) {
    Err(e) => Err(e)
    Ok(_) => k15m_ensure_program_state_binding_columns(db)
  }
}

///|
fn k15m_ensure_table_columns(
  db : SqlDb,
  table : String,
  additions : Array[(String, String)],
) -> Result[Unit, DreamscapeError] {
  let cols : Map[String, Bool] = Map([])
  match db.prepare("PRAGMA table_info(" + table + ");") {
    Err(e) => return Err(e)
    Ok(st) => {
      defer st.finalize()
      while st.step() == SQLITE_ROW {
        cols.set(st.col_text(1), true)
      }
    }
  }
  for pair in additions {
    let (col, decl) = pair
    if !(cols.contains(col)) {
      match db.exec("ALTER TABLE " + table + " ADD COLUMN " + col + " " + decl + ";") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    }
  }
  Ok(())
}

///|
fn k15m_ensure_program_state_binding_columns(
  db : SqlDb,
) -> Result[Unit, DreamscapeError] {
  match
    k15m_ensure_table_columns(db, "k15_program_state", [
      ("proof_tx_hash", "TEXT NOT NULL DEFAULT ''"),
      ("proof_contract_instance", "TEXT NOT NULL DEFAULT ''"),
      ("readback_tx_hash", "TEXT NOT NULL DEFAULT ''"),
      ("readback_contract_instance", "TEXT NOT NULL DEFAULT ''"),
      ("readback_verified", "INTEGER NOT NULL DEFAULT 0"),
      ("settlement_tx_hash", "TEXT NOT NULL DEFAULT ''"),
      ("settlement_contract_instance", "TEXT NOT NULL DEFAULT ''"),
      ("settlement_verified", "INTEGER NOT NULL DEFAULT 0"),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    k15m_ensure_table_columns(db, "k15_instance_heads", [
      ("oracle_verified", "INTEGER NOT NULL DEFAULT 0"),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  k15m_ensure_table_columns(db, "k15_instance_events", [
    ("receipt_verified", "INTEGER NOT NULL DEFAULT 0"),
    ("verifier_id", "TEXT NOT NULL DEFAULT ''"),
  ])
}

///|
pub fn K15InstanceStore::new(
  db : SqlDb,
  workspace_id : String,
  verifier_hmac_key? : String = "",
) -> Result[K15InstanceStore, DreamscapeError] {
  if k15m_trim(workspace_id).length() == 0 {
    return Err(InvalidInput("workspace_id is required for K15InstanceStore"))
  }
  match K15InstanceStore::init_schema(db) {
    Err(e) => Err(e)
    Ok(_) => Ok({ db, workspace_id, verifier_hmac_key })
  }
}

///|
/// Opens a `K15InstanceStore` requiring a non-empty cryptographic receipt
/// verifier HMAC key on every admitted event (`Sol H13`).
pub fn K15InstanceStore::new_verified(
  db : SqlDb,
  workspace_id : String,
  verifier_hmac_key : String,
) -> Result[K15InstanceStore, DreamscapeError] {
  if k15m_trim(verifier_hmac_key).length() == 0 {
    return Err(
      InvalidInput(
        "verifier_hmac_key must be non-empty for verified K15InstanceStore",
      ),
    )
  }
  K15InstanceStore::new(db, workspace_id, verifier_hmac_key~)
}

///|
/// Canonical signing input for K15 ledger event verifier HMAC proofs (`Sol H13`).
/// Binds every event identity and execution field (excluding `receipt_digest`
/// and caller-supplied `source_trust` label).
pub fn k15_ledger_event_receipt_signing_input(ev : K15LedgerEvent) -> String {
  json_kv_obj([
    ("schema", json_quote("k15-ledger-receipt-v1")),
    ("event_id", json_quote(ev.event_id)),
    ("event_seq", ev.event_seq.to_string()),
    ("workspace_id", json_quote(ev.workspace_id)),
    ("tree_sha", json_quote(k15m_to_lower(k15m_trim(ev.tree_sha)))),
    ("event_head", json_quote(ev.event_head)),
    ("receipt_id", json_quote(ev.receipt_id)),
    ("kind", json_quote(ev.kind.label())),
    ("program_id", json_quote(ev.program_id)),
    ("key_id", json_quote(ev.key_id)),
    ("manifest_id", json_quote(ev.manifest_id)),
    ("contract_instance", json_quote(ev.contract_instance)),
    ("tx_hash", json_quote(ev.tx_hash)),
    ("proof_artifact_id", json_quote(ev.proof_artifact_id)),
    ("verdict", json_quote(k15m_normalize_verdict(ev.verdict))),
    ("goal_id", json_quote(ev.goal_id)),
    ("oracle_modules_green", ev.oracle_modules_green.to_string()),
    ("oracle_modules_total", ev.oracle_modules_total.to_string()),
  ])
}

///|
/// Computes the cryptographic HMAC-SHA256 verifier receipt signature over a
/// `K15LedgerEvent` (`Sol H13`).
pub fn k15_sign_ledger_event_receipt(
  verifier_hmac_key : String,
  ev : K15LedgerEvent,
) -> String {
  hmac_sha256_hex(verifier_hmac_key, k15_ledger_event_receipt_signing_input(ev))
}

///|
fn k15m_normalize_verdict(raw : String) -> String {
  match k15m_to_lower(k15m_trim(raw)) {
    "green" | "pass" | "ok" => "GREEN"
    "verified" => "VERIFIED"
    "red" | "fail" | "failed" | "rejected" => "RED"
    "pending" => "PENDING"
    _ => "UNKNOWN"
  }
}

///|
fn k15m_is_verdict_green(v : String) -> Bool {
  v == "GREEN" || v == "VERIFIED"
}

///|
fn k15m_event_payload_digest(ev : K15LedgerEvent) -> String {
  let canonical = json_kv_obj([
    ("event_id", json_quote(ev.event_id)),
    ("event_seq", ev.event_seq.to_string()),
    ("workspace_id", json_quote(ev.workspace_id)),
    ("tree_sha", json_quote(k15m_to_lower(ev.tree_sha))),
    ("event_head", json_quote(ev.event_head)),
    ("receipt_id", json_quote(ev.receipt_id)),
    ("receipt_digest", json_quote(k15m_to_lower(ev.receipt_digest))),
    ("kind", json_quote(ev.kind.label())),
    ("program_id", json_quote(ev.program_id)),
    ("key_id", json_quote(ev.key_id)),
    ("manifest_id", json_quote(ev.manifest_id)),
    ("contract_instance", json_quote(ev.contract_instance)),
    ("tx_hash", json_quote(ev.tx_hash)),
    ("proof_artifact_id", json_quote(ev.proof_artifact_id)),
    ("verdict", json_quote(k15m_normalize_verdict(ev.verdict))),
    ("goal_id", json_quote(ev.goal_id)),
    ("oracle_modules_green", ev.oracle_modules_green.to_string()),
    ("oracle_modules_total", ev.oracle_modules_total.to_string()),
  ])
  sha256_hex(canonical)
}

///|
fn k15m_ensure_program_row(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  program_id : String,
) -> Result[Unit, DreamscapeError] {
  let st = match
    db.prepare(
      (
      #|INSERT OR IGNORE INTO k15_program_state (
      #|  workspace_id, tree_sha, program_id, manifest_id, contract_instance,
      #|  tx_hash, proof_artifact_id, proof_tx_hash, proof_contract_instance,
      #|  readback_verdict, readback_receipt_id, readback_seq,
      #|  readback_tx_hash, readback_contract_instance, readback_verified,
      #|  settlement_verdict, settlement_receipt_id, settlement_seq,
      #|  settlement_tx_hash, settlement_contract_instance, settlement_verified,
      #|  latest_verdict, latest_receipt_id, latest_seq, red_seq
      #|) VALUES (?1, ?2, ?3, '', '', '', '', '', '', 'UNKNOWN', '', 0, '', '', 0, 'UNKNOWN', '', 0, '', '', 0, 'UNKNOWN', '', 0, 0);
      )
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(2, tree_sha) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(3, program_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if st.step() != SQLITE_DONE {
    Err(StorageError("failed ensuring k15_program_state row"))
  } else {
    Ok(())
  }
}

///|
fn k15m_load_program_identity(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  program_id : String,
) -> Result[(String, String), DreamscapeError] {
  let st = match
    db.prepare(
      "SELECT contract_instance, tx_hash FROM k15_program_state WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;",
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer st.finalize()
  let _ = st.bind_text(1, workspace_id)
  let _ = st.bind_text(2, tree_sha)
  let _ = st.bind_text(3, program_id)
  if st.step() == SQLITE_ROW {
    Ok((st.col_text(0), st.col_text(1)))
  } else {
    Ok(("", ""))
  }
}

///|
/// Ingests one verified K15 ledger event into the append-only SQLite event store
/// and atomically updates the derived instance state (`SRC-067`).
/// Rejects hand-edited events, unverified trust classes, secret-bearing fields,
/// out-of-order/stale event sequences, and conflicting duplicate event IDs.
pub fn K15InstanceStore::ingest_event(
  self : K15InstanceStore,
  ev : K15LedgerEvent,
  receipt_signature? : String = "",
  verifier_id? : String = "",
) -> Result[Unit, DreamscapeError] {
  if ev.workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "event workspace_id mismatch: got " +
        ev.workspace_id +
        ", expected " +
        self.workspace_id,
      ),
    )
  }
  if ev.hand_edited {
    return Err(
      AuthorizationDenied(
        "hand-edited instance state is forbidden; only verified ledger events may mutate K15 instance state",
      ),
    )
  }
  match ev.source_trust {
    VerifiedReceipt | OwnerAuthenticated => ()
    SystemCheckpoint | UntrustedEvidence | Quarantined =>
      return Err(
        AuthorizationDenied(
          "unverified event rejected for K15InstanceStore: trust=" +
          ev.source_trust.label(),
        ),
      )
  }
  let rcpt_dig_lower = k15m_to_lower(k15m_trim(ev.receipt_digest))
  if k15m_trim(ev.event_id).length() == 0 ||
    ev.event_seq <= 0L ||
    !(k15m_is_hex_sha(ev.tree_sha, 7, 40)) ||
    k15m_trim(ev.event_head).length() == 0 ||
    k15m_trim(ev.receipt_id).length() == 0 ||
    !(k15m_is_hex_sha(rcpt_dig_lower, 64, 64)) ||
    k15m_is_all_zero_hex(rcpt_dig_lower) {
    return Err(
      InvalidInput(
        "K15 ledger event missing valid event_id, event_seq>0, tree_sha, event_head, receipt_id, or non-zero 64-hex receipt_digest",
      ),
    )
  }
  match
    scrub_and_reject_secrets([
      ("event_id", ev.event_id),
      ("tree_sha", ev.tree_sha),
      ("event_head", ev.event_head),
      ("receipt_id", ev.receipt_id),
      ("program_id", ev.program_id),
      ("key_id", ev.key_id),
      ("manifest_id", ev.manifest_id),
      ("contract_instance", ev.contract_instance),
      ("tx_hash", ev.tx_hash),
      ("proof_artifact_id", ev.proof_artifact_id),
      ("goal_id", ev.goal_id),
      ("verifier_id", verifier_id),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let clean_tree = k15m_to_lower(k15m_trim(ev.tree_sha))
  let norm_verdict = k15m_normalize_verdict(ev.verdict)
  let payload_digest = k15m_event_payload_digest(ev)
  if constant_time_eq_str(rcpt_dig_lower, payload_digest) ||
    constant_time_eq_str(rcpt_dig_lower, sha256_hex(ev.receipt_id)) ||
    constant_time_eq_str(rcpt_dig_lower, sha256_hex(ev.event_id)) {
    return Err(
      AuthorizationDenied(
        "K15 ledger event receipt_digest cannot be a trivial unsigned hash of event/receipt id",
      ),
    )
  }

  // Validate required kind-specific fields BEFORE cryptographic admission (`Sol H13`):
  // ReadbackVerified and ProgramSettled MUST supply explicit `(tx_hash, contract_instance)`
  // and NEVER implicitly inherit the current transaction or contract instance!
  match ev.kind {
    ProgramSettled =>
      if k15m_trim(ev.program_id).length() == 0 ||
        k15m_trim(ev.tx_hash).length() == 0 ||
        k15m_trim(ev.contract_instance).length() == 0 {
        return Err(
          InvalidInput(
            "ProgramSettled requires explicit program_id, tx_hash, and contract_instance",
          ),
        )
      }
    KeyBound =>
      if k15m_trim(ev.program_id).length() == 0 || k15m_trim(ev.key_id).length() == 0 {
        return Err(InvalidInput("KeyBound requires program_id and public key_id"))
      }
    ContractDeployed =>
      if k15m_trim(ev.program_id).length() == 0 ||
        k15m_trim(ev.contract_instance).length() == 0 {
        return Err(
          InvalidInput("ContractDeployed requires program_id and contract_instance"),
        )
      }
    TxRecorded =>
      if k15m_trim(ev.program_id).length() == 0 || k15m_trim(ev.tx_hash).length() == 0 {
        return Err(InvalidInput("TxRecorded requires program_id and tx_hash"))
      }
    ReadbackVerified =>
      if k15m_trim(ev.program_id).length() == 0 ||
        k15m_trim(ev.tx_hash).length() == 0 ||
        k15m_trim(ev.contract_instance).length() == 0 {
        return Err(
          InvalidInput(
            "ReadbackVerified requires explicit program_id, tx_hash, and contract_instance",
          ),
        )
      }
    OracleVerdict =>
      if ev.oracle_modules_total <= 0 ||
        ev.oracle_modules_green < 0 ||
        ev.oracle_modules_green > ev.oracle_modules_total {
        return Err(
          InvalidInput(
            "OracleVerdict requires valid 0 <= oracle_modules_green <= oracle_modules_total",
          ),
        )
      }
    GoalLinked =>
      if k15m_trim(ev.program_id).length() == 0 || k15m_trim(ev.goal_id).length() == 0 {
        return Err(InvalidInput("GoalLinked requires program_id and goal_id"))
      }
  }

  // Require explicit cryptographic receipt/signature evidence verified strictly
  // against the store's own configured trust root (`self.verifier_hmac_key`),
  // never allowing per-event caller key override (`Sol H13`).
  let eff_key = self.verifier_hmac_key
  let mut receipt_verified = false
  if k15m_trim(eff_key).length() > 0 {
    let expected_mac = k15_sign_ledger_event_receipt(eff_key, ev)
    let presented_mac = if k15m_trim(receipt_signature).length() > 0 {
      k15m_to_lower(k15m_trim(receipt_signature))
    } else {
      rcpt_dig_lower
    }
    if !(k15m_is_hex_sha(presented_mac, 64, 64)) ||
      !(constant_time_eq_str(presented_mac, expected_mac)) {
      return Err(
        AuthorizationDenied(
          "K15 ledger event cryptographic receipt HMAC verification failed; caller trust label alone is insufficient",
        ),
      )
    }
    receipt_verified = true
  } else {
    // Without a verifier key, reject all program/settlement execution events
    // fail-closed (`Sol H13`). Non-settlement metadata events record
    // `receipt_verified=0` and can NEVER authorize a settled program.
    match ev.kind {
      ProgramSettled | ReadbackVerified | TxRecorded | ContractDeployed | KeyBound =>
        return Err(
          AuthorizationDenied(
            "K15 execution/settlement event admission requires explicit cryptographic verifier key and verified receipt signature",
          ),
        )
      OracleVerdict | GoalLinked => receipt_verified = false
    }
  }
  let verified_int : Int64 = if receipt_verified { 1L } else { 0L }

  match k15m_sql_begin(self.db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Check duplicate event_id (idempotent on exact match, conflict on payload mismatch)
  let dup_st = match
    self.db.prepare(
      "SELECT payload_digest FROM k15_instance_events WHERE workspace_id = ?1 AND tree_sha = ?2 AND event_id = ?3;",
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(self.db)
      return Err(e)
    }
  }
  let _ = dup_st.bind_text(1, self.workspace_id)
  let _ = dup_st.bind_text(2, clean_tree)
  let _ = dup_st.bind_text(3, ev.event_id)
  if dup_st.step() == SQLITE_ROW {
    let existing = dup_st.col_text(0)
    dup_st.finalize()
    k15m_sql_rollback(self.db)
    if existing == payload_digest {
      return Ok(())
    } else {
      return Err(
        ReceiptConflict(
          "duplicate event_id with modified payload rejected: " + ev.event_id,
        ),
      )
    }
  }
  dup_st.finalize()

  // Enforce strictly monotonic event_seq per (workspace_id, tree_sha) — blocks replay of older GREEN over later RED!
  let head_st = match
    self.db.prepare(
      "SELECT last_seq, oracle_verdict, oracle_receipt_id, oracle_modules_green, oracle_modules_total, oracle_seq, oracle_verified FROM k15_instance_heads WHERE workspace_id = ?1 AND tree_sha = ?2;",
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(self.db)
      return Err(e)
    }
  }
  let _ = head_st.bind_text(1, self.workspace_id)
  let _ = head_st.bind_text(2, clean_tree)
  let mut cur_seq : Int64 = 0L
  let mut cur_oracle_verdict = "UNKNOWN"
  let mut cur_oracle_receipt = ""
  let mut cur_oracle_green = 0
  let mut cur_oracle_total = 0
  let mut cur_oracle_seq : Int64 = 0L
  let mut cur_oracle_verified : Int64 = 0L
  if head_st.step() == SQLITE_ROW {
    cur_seq = head_st.col_int64(0)
    cur_oracle_verdict = head_st.col_text(1)
    cur_oracle_receipt = head_st.col_text(2)
    cur_oracle_green = head_st.col_int64(3).to_int()
    cur_oracle_total = head_st.col_int64(4).to_int()
    cur_oracle_seq = head_st.col_int64(5)
    cur_oracle_verified = head_st.col_int64(6)
  }
  head_st.finalize()
  if ev.event_seq <= cur_seq {
    k15m_sql_rollback(self.db)
    return Err(
      StaleGeneration(
        "stale or replayed event_seq=" +
        ev.event_seq.to_string() +
        " <= committed seq=" +
        cur_seq.to_string() +
        " (cannot mask newer state)",
      ),
    )
  }

  // Append event record
  let ins_ev = match
    self.db.prepare(
      (
      #|INSERT INTO k15_instance_events (
      #|  workspace_id, tree_sha, event_id, event_seq, event_head, receipt_id,
      #|  receipt_digest, source_trust, kind, program_id, key_id, manifest_id,
      #|  contract_instance, tx_hash, proof_artifact_id, verdict, goal_id,
      #|  oracle_modules_green, oracle_modules_total, payload_digest, recorded_at_ms,
      #|  receipt_verified, verifier_id
      #|) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17,?18,?19,?20,?21,?22,?23);
      )
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(self.db)
      return Err(e)
    }
  }
  let ev_binds : Array[Result[Unit, DreamscapeError]] = [
    ins_ev.bind_text(1, self.workspace_id),
    ins_ev.bind_text(2, clean_tree),
    ins_ev.bind_text(3, ev.event_id),
    ins_ev.bind_int64(4, ev.event_seq),
    ins_ev.bind_text(5, ev.event_head),
    ins_ev.bind_text(6, ev.receipt_id),
    ins_ev.bind_text(7, rcpt_dig_lower),
    ins_ev.bind_text(8, ev.source_trust.label()),
    ins_ev.bind_text(9, ev.kind.label()),
    ins_ev.bind_text(10, ev.program_id),
    ins_ev.bind_text(11, ev.key_id),
    ins_ev.bind_text(12, ev.manifest_id),
    ins_ev.bind_text(13, ev.contract_instance),
    ins_ev.bind_text(14, ev.tx_hash),
    ins_ev.bind_text(15, ev.proof_artifact_id),
    ins_ev.bind_text(16, norm_verdict),
    ins_ev.bind_text(17, ev.goal_id),
    ins_ev.bind_int64(18, ev.oracle_modules_green.to_int64()),
    ins_ev.bind_int64(19, ev.oracle_modules_total.to_int64()),
    ins_ev.bind_text(20, payload_digest),
    ins_ev.bind_int64(21, ev.recorded_at_ms),
    ins_ev.bind_int64(22, verified_int),
    ins_ev.bind_text(23, verifier_id),
  ]
  for b in ev_binds {
    match b {
      Err(e) => {
        ins_ev.finalize()
        k15m_sql_rollback(self.db)
        return Err(e)
      }
      Ok(_) => ()
    }
  }
  let erc = ins_ev.step()
  ins_ev.finalize()
  if erc != SQLITE_DONE {
    k15m_sql_rollback(self.db)
    return Err(StorageError("failed inserting k15_instance_events"))
  }

  // Materialize derived views for this event kind
  match ev.kind {
    KeyBound => {
      match k15m_ensure_program_row(self.db, self.workspace_id, clean_tree, ev.program_id) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(_) => ()
      }
      let st = match
        self.db.prepare(
          "INSERT OR REPLACE INTO k15_program_keys (workspace_id, tree_sha, program_id, key_id, manifest_id, receipt_id) VALUES (?1,?2,?3,?4,?5,?6);",
        ) {
        Ok(s) => s
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
      }
      let _ = st.bind_text(1, self.workspace_id)
      let _ = st.bind_text(2, clean_tree)
      let _ = st.bind_text(3, ev.program_id)
      let _ = st.bind_text(4, ev.key_id)
      let _ = st.bind_text(5, ev.manifest_id)
      let _ = st.bind_text(6, ev.receipt_id)
      let rc = st.step()
      st.finalize()
      if rc != SQLITE_DONE {
        k15m_sql_rollback(self.db)
        return Err(StorageError("failed updating k15_program_keys"))
      }
      if ev.manifest_id.length() > 0 {
        let ust = match
          self.db.prepare(
            "UPDATE k15_program_state SET manifest_id = ?4, latest_receipt_id = ?5, latest_seq = ?6 WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;",
          ) {
          Ok(s) => s
          Err(e) => {
            k15m_sql_rollback(self.db)
            return Err(e)
          }
        }
        let _ = ust.bind_text(1, self.workspace_id)
        let _ = ust.bind_text(2, clean_tree)
        let _ = ust.bind_text(3, ev.program_id)
        let _ = ust.bind_text(4, ev.manifest_id)
        let _ = ust.bind_text(5, ev.receipt_id)
        let _ = ust.bind_int64(6, ev.event_seq)
        ignore(ust.step())
        ust.finalize()
      }
    }
    ContractDeployed => {
      match k15m_ensure_program_row(self.db, self.workspace_id, clean_tree, ev.program_id) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(_) => ()
      }
      let (cur_ci, _cur_tx) = match
        k15m_load_program_identity(
          self.db,
          self.workspace_id,
          clean_tree,
          ev.program_id,
        ) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(id_pair) => id_pair
      }
      let ci_changed = cur_ci.length() > 0 && cur_ci != ev.contract_instance
      let st = match
        self.db.prepare(
          if ci_changed {
            // Deploying a new contract_instance invalidates all tx/proof/readback/settlement
            // evidence bound to the previous contract instance (`Sol High #13`).
            (
            #|UPDATE k15_program_state
            #|SET contract_instance = ?4,
            #|    manifest_id = CASE WHEN ?5 <> '' THEN ?5 ELSE manifest_id END,
            #|    tx_hash = '',
            #|    proof_artifact_id = '',
            #|    proof_tx_hash = '',
            #|    proof_contract_instance = '',
            #|    readback_verdict = 'UNKNOWN',
            #|    readback_receipt_id = '',
            #|    readback_seq = 0,
            #|    readback_tx_hash = '',
            #|    readback_contract_instance = '',
            #|    readback_verified = 0,
            #|    settlement_verdict = 'UNKNOWN',
            #|    settlement_receipt_id = '',
            #|    settlement_seq = 0,
            #|    settlement_tx_hash = '',
            #|    settlement_contract_instance = '',
            #|    settlement_verified = 0,
            #|    latest_verdict = 'PENDING',
            #|    latest_receipt_id = ?6,
            #|    latest_seq = ?7
            #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
            )
          } else {
            (
            #|UPDATE k15_program_state
            #|SET contract_instance = ?4,
            #|    manifest_id = CASE WHEN ?5 <> '' THEN ?5 ELSE manifest_id END,
            #|    latest_receipt_id = ?6,
            #|    latest_seq = ?7
            #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
            )
          },
        ) {
        Ok(s) => s
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
      }
      let _ = st.bind_text(1, self.workspace_id)
      let _ = st.bind_text(2, clean_tree)
      let _ = st.bind_text(3, ev.program_id)
      let _ = st.bind_text(4, ev.contract_instance)
      let _ = st.bind_text(5, ev.manifest_id)
      let _ = st.bind_text(6, ev.receipt_id)
      let _ = st.bind_int64(7, ev.event_seq)
      let rc = st.step()
      st.finalize()
      if rc != SQLITE_DONE {
        k15m_sql_rollback(self.db)
        return Err(StorageError("failed updating contract_instance"))
      }
    }
    TxRecorded => {
      match k15m_ensure_program_row(self.db, self.workspace_id, clean_tree, ev.program_id) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(_) => ()
      }
      let (cur_ci, cur_tx) = match
        k15m_load_program_identity(
          self.db,
          self.workspace_id,
          clean_tree,
          ev.program_id,
        ) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(id_pair) => id_pair
      }
      let eff_ci = if ev.contract_instance.length() > 0 {
        ev.contract_instance
      } else {
        cur_ci
      }
      let tx_or_ci_changed = cur_tx != ev.tx_hash ||
        (ev.contract_instance.length() > 0 && cur_ci != ev.contract_instance)
      let is_red = norm_verdict == "RED"
      let proof_tx = if ev.proof_artifact_id.length() > 0 {
        ev.tx_hash
      } else {
        ""
      }
      let proof_ci = if ev.proof_artifact_id.length() > 0 {
        eff_ci
      } else {
        ""
      }
      let st = match
        self.db.prepare(
          if tx_or_ci_changed {
            // A new tx_hash (or contract_instance) strictly invalidates all prior
            // transaction's readback, settlement, and proof evidence (`Sol High #13`).
            (
            #|UPDATE k15_program_state
            #|SET contract_instance = ?4,
            #|    tx_hash = ?5,
            #|    proof_artifact_id = ?6,
            #|    proof_tx_hash = ?7,
            #|    proof_contract_instance = ?8,
            #|    readback_verdict = 'UNKNOWN',
            #|    readback_receipt_id = '',
            #|    readback_seq = 0,
            #|    readback_tx_hash = '',
            #|    readback_contract_instance = '',
            #|    readback_verified = 0,
            #|    settlement_verdict = 'UNKNOWN',
            #|    settlement_receipt_id = '',
            #|    settlement_seq = 0,
            #|    settlement_tx_hash = '',
            #|    settlement_contract_instance = '',
            #|    settlement_verified = 0,
            #|    latest_verdict = CASE WHEN ?9 = 1 THEN 'RED' ELSE 'PENDING' END,
            #|    latest_receipt_id = ?10,
            #|    latest_seq = ?11,
            #|    red_seq = CASE WHEN ?9 = 1 THEN ?11 ELSE red_seq END
            #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
            )
          } else {
            (
            #|UPDATE k15_program_state
            #|SET contract_instance = ?4,
            #|    tx_hash = ?5,
            #|    proof_artifact_id = CASE WHEN ?6 <> '' THEN ?6 ELSE proof_artifact_id END,
            #|    proof_tx_hash = CASE WHEN ?6 <> '' THEN ?7 ELSE proof_tx_hash END,
            #|    proof_contract_instance = CASE WHEN ?6 <> '' THEN ?8 ELSE proof_contract_instance END,
            #|    latest_verdict = CASE WHEN ?9 = 1 THEN 'RED' ELSE latest_verdict END,
            #|    latest_receipt_id = ?10,
            #|    latest_seq = ?11,
            #|    red_seq = CASE WHEN ?9 = 1 THEN ?11 ELSE red_seq END
            #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
            )
          },
        ) {
        Ok(s) => s
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
      }
      let _ = st.bind_text(1, self.workspace_id)
      let _ = st.bind_text(2, clean_tree)
      let _ = st.bind_text(3, ev.program_id)
      let _ = st.bind_text(4, eff_ci)
      let _ = st.bind_text(5, ev.tx_hash)
      let _ = st.bind_text(6, ev.proof_artifact_id)
      let _ = st.bind_text(7, proof_tx)
      let _ = st.bind_text(8, proof_ci)
      let _ = st.bind_int64(9, if is_red { 1L } else { 0L })
      let _ = st.bind_text(10, ev.receipt_id)
      let _ = st.bind_int64(11, ev.event_seq)
      let rc = st.step()
      st.finalize()
      if rc != SQLITE_DONE {
        k15m_sql_rollback(self.db)
        return Err(StorageError("failed updating TxRecorded state"))
      }
    }
    ReadbackVerified => {
      match k15m_ensure_program_row(self.db, self.workspace_id, clean_tree, ev.program_id) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(_) => ()
      }
      let (cur_ci, cur_tx) = match
        k15m_load_program_identity(
          self.db,
          self.workspace_id,
          clean_tree,
          ev.program_id,
        ) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(id_pair) => id_pair
      }
      // Strictly require active program (tx_hash, contract_instance) to match
      // the explicit (ev.tx_hash, ev.contract_instance) on ReadbackVerified (`Sol H13`);
      // NEVER implicitly inherit current tx_hash or contract_instance!
      if cur_tx.length() == 0 || cur_ci.length() == 0 {
        k15m_sql_rollback(self.db)
        return Err(
          StaleGeneration(
            "ReadbackVerified rejected: no active deployed contract_instance and tx_hash for program",
          ),
        )
      }
      if ev.tx_hash != cur_tx {
        k15m_sql_rollback(self.db)
        return Err(
          StaleGeneration(
            "ReadbackVerified tx_hash does not match active program tx_hash",
          ),
        )
      }
      if ev.contract_instance != cur_ci {
        k15m_sql_rollback(self.db)
        return Err(
          StaleGeneration(
            "ReadbackVerified contract_instance does not match active contract_instance",
          ),
        )
      }
      let is_red = norm_verdict == "RED"
      let st = match
        self.db.prepare(
          (
          #|UPDATE k15_program_state
          #|SET readback_verdict = ?4,
          #|    readback_receipt_id = ?5,
          #|    readback_seq = ?6,
          #|    readback_tx_hash = ?8,
          #|    readback_contract_instance = ?9,
          #|    readback_verified = ?10,
          #|    latest_verdict = CASE WHEN ?7 = 1 THEN 'RED' ELSE ?4 END,
          #|    latest_receipt_id = ?5,
          #|    latest_seq = ?6,
          #|    red_seq = CASE WHEN ?7 = 1 THEN ?6 ELSE red_seq END
          #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
          )
        ) {
        Ok(s) => s
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
      }
      let _ = st.bind_text(1, self.workspace_id)
      let _ = st.bind_text(2, clean_tree)
      let _ = st.bind_text(3, ev.program_id)
      let _ = st.bind_text(4, norm_verdict)
      let _ = st.bind_text(5, ev.receipt_id)
      let _ = st.bind_int64(6, ev.event_seq)
      let _ = st.bind_int64(7, if is_red { 1L } else { 0L })
      let _ = st.bind_text(8, ev.tx_hash)
      let _ = st.bind_text(9, ev.contract_instance)
      let _ = st.bind_int64(10, verified_int)
      let rc = st.step()
      st.finalize()
      if rc != SQLITE_DONE {
        k15m_sql_rollback(self.db)
        return Err(StorageError("failed updating ReadbackVerified state"))
      }
    }
    ProgramSettled => {
      match k15m_ensure_program_row(self.db, self.workspace_id, clean_tree, ev.program_id) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(_) => ()
      }
      let (cur_ci, cur_tx) = match
        k15m_load_program_identity(
          self.db,
          self.workspace_id,
          clean_tree,
          ev.program_id,
        ) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(id_pair) => id_pair
      }
      // Explicit `(tx_hash, contract_instance)` required on ProgramSettled too (`Sol H13`).
      let next_tx = ev.tx_hash
      let next_ci = ev.contract_instance
      let identity_changed = (cur_tx.length() > 0 && ev.tx_hash != cur_tx) ||
        (cur_ci.length() > 0 && ev.contract_instance != cur_ci)
      let is_red = norm_verdict == "RED"
      let proof_tx = if ev.proof_artifact_id.length() > 0 {
        next_tx
      } else {
        ""
      }
      let proof_ci = if ev.proof_artifact_id.length() > 0 {
        next_ci
      } else {
        ""
      }
      let st = match
        self.db.prepare(
          if identity_changed {
            // If ProgramSettled changes (tx_hash, contract_instance), invalidate prior
            // readback and proof so settlement can NEVER inherit stale readback (`Sol High #13`).
            (
            #|UPDATE k15_program_state
            #|SET settlement_verdict = ?4,
            #|    settlement_receipt_id = ?5,
            #|    settlement_seq = ?6,
            #|    settlement_tx_hash = ?7,
            #|    settlement_contract_instance = ?8,
            #|    settlement_verified = ?14,
            #|    tx_hash = ?7,
            #|    contract_instance = ?8,
            #|    manifest_id = CASE WHEN ?9 <> '' THEN ?9 ELSE manifest_id END,
            #|    proof_artifact_id = ?10,
            #|    proof_tx_hash = ?12,
            #|    proof_contract_instance = ?13,
            #|    readback_verdict = 'UNKNOWN',
            #|    readback_receipt_id = '',
            #|    readback_seq = 0,
            #|    readback_tx_hash = '',
            #|    readback_contract_instance = '',
            #|    readback_verified = 0,
            #|    latest_verdict = ?4,
            #|    latest_receipt_id = ?5,
            #|    latest_seq = ?6,
            #|    red_seq = CASE WHEN ?11 = 1 THEN ?6 ELSE red_seq END
            #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
            )
          } else {
            (
            #|UPDATE k15_program_state
            #|SET settlement_verdict = ?4,
            #|    settlement_receipt_id = ?5,
            #|    settlement_seq = ?6,
            #|    settlement_tx_hash = ?7,
            #|    settlement_contract_instance = ?8,
            #|    settlement_verified = ?14,
            #|    tx_hash = ?7,
            #|    contract_instance = ?8,
            #|    manifest_id = CASE WHEN ?9 <> '' THEN ?9 ELSE manifest_id END,
            #|    proof_artifact_id = CASE WHEN ?10 <> '' THEN ?10 ELSE proof_artifact_id END,
            #|    proof_tx_hash = CASE WHEN ?10 <> '' THEN ?12 ELSE proof_tx_hash END,
            #|    proof_contract_instance = CASE WHEN ?10 <> '' THEN ?13 ELSE proof_contract_instance END,
            #|    latest_verdict = ?4,
            #|    latest_receipt_id = ?5,
            #|    latest_seq = ?6,
            #|    red_seq = CASE WHEN ?11 = 1 THEN ?6 ELSE red_seq END
            #|WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3;
            )
          },
        ) {
        Ok(s) => s
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
      }
      let _ = st.bind_text(1, self.workspace_id)
      let _ = st.bind_text(2, clean_tree)
      let _ = st.bind_text(3, ev.program_id)
      let _ = st.bind_text(4, norm_verdict)
      let _ = st.bind_text(5, ev.receipt_id)
      let _ = st.bind_int64(6, ev.event_seq)
      let _ = st.bind_text(7, next_tx)
      let _ = st.bind_text(8, next_ci)
      let _ = st.bind_text(9, ev.manifest_id)
      let _ = st.bind_text(10, ev.proof_artifact_id)
      let _ = st.bind_int64(11, if is_red { 1L } else { 0L })
      let _ = st.bind_text(12, proof_tx)
      let _ = st.bind_text(13, proof_ci)
      let _ = st.bind_int64(14, verified_int)
      let rc = st.step()
      st.finalize()
      if rc != SQLITE_DONE {
        k15m_sql_rollback(self.db)
        return Err(StorageError("failed updating ProgramSettled state"))
      }
    }
    OracleVerdict => {
      // Partial oracle coverage (< total modules) can NEVER be GREEN (SRC-062/SRC-067)
      cur_oracle_verdict = if k15m_is_verdict_green(norm_verdict) &&
        ev.oracle_modules_green == ev.oracle_modules_total {
        "GREEN"
      } else if norm_verdict == "RED" {
        "RED"
      } else {
        "RED"
      }
      cur_oracle_receipt = ev.receipt_id
      cur_oracle_green = ev.oracle_modules_green
      cur_oracle_total = ev.oracle_modules_total
      cur_oracle_seq = ev.event_seq
      cur_oracle_verified = verified_int
    }
    GoalLinked => {
      match k15m_ensure_program_row(self.db, self.workspace_id, clean_tree, ev.program_id) {
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
        Ok(_) => ()
      }
      let st = match
        self.db.prepare(
          "INSERT OR REPLACE INTO k15_program_goals (workspace_id, tree_sha, program_id, goal_id, receipt_id) VALUES (?1,?2,?3,?4,?5);",
        ) {
        Ok(s) => s
        Err(e) => {
          k15m_sql_rollback(self.db)
          return Err(e)
        }
      }
      let _ = st.bind_text(1, self.workspace_id)
      let _ = st.bind_text(2, clean_tree)
      let _ = st.bind_text(3, ev.program_id)
      let _ = st.bind_text(4, ev.goal_id)
      let _ = st.bind_text(5, ev.receipt_id)
      let rc = st.step()
      st.finalize()
      if rc != SQLITE_DONE {
        k15m_sql_rollback(self.db)
        return Err(StorageError("failed updating k15_program_goals"))
      }
    }
  }

  // Update tree event head atomically
  let up_head = match
    self.db.prepare(
      (
      #|INSERT OR REPLACE INTO k15_instance_heads (
      #|  workspace_id, tree_sha, event_head, last_seq,
      #|  oracle_verdict, oracle_receipt_id, oracle_modules_green, oracle_modules_total, oracle_seq, oracle_verified
      #|) VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10);
      )
    ) {
    Ok(s) => s
    Err(e) => {
      k15m_sql_rollback(self.db)
      return Err(e)
    }
  }
  let _ = up_head.bind_text(1, self.workspace_id)
  let _ = up_head.bind_text(2, clean_tree)
  let _ = up_head.bind_text(3, ev.event_head)
  let _ = up_head.bind_int64(4, ev.event_seq)
  let _ = up_head.bind_text(5, cur_oracle_verdict)
  let _ = up_head.bind_text(6, cur_oracle_receipt)
  let _ = up_head.bind_int64(7, cur_oracle_green.to_int64())
  let _ = up_head.bind_int64(8, cur_oracle_total.to_int64())
  let _ = up_head.bind_int64(9, cur_oracle_seq)
  let _ = up_head.bind_int64(10, cur_oracle_verified)
  let hrc = up_head.step()
  up_head.finalize()
  if hrc != SQLITE_DONE {
    k15m_sql_rollback(self.db)
    return Err(StorageError("failed updating k15_instance_heads"))
  }

  match k15m_sql_commit(self.db) {
    Err(e) => {
      k15m_sql_rollback(self.db)
      Err(e)
    }
    Ok(_) => Ok(())
  }
}

///|
/// Ingests an ordered batch of verified K15 ledger events.
pub fn K15InstanceStore::ingest_batch(
  self : K15InstanceStore,
  events : Array[K15LedgerEvent],
) -> Result[Int, DreamscapeError] {
  let mut count = 0
  for ev in events {
    match self.ingest_event(ev) {
      Err(e) => return Err(e)
      Ok(_) => count = count + 1
    }
  }
  Ok(count)
}

///|
fn k15m_load_program_keys(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  program_id : String,
) -> Array[String] {
  let out : Array[String] = []
  match
    db.prepare(
      "SELECT key_id FROM k15_program_keys WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3 ORDER BY key_id ASC;",
    ) {
    Ok(st) => {
      defer st.finalize()
      let _ = st.bind_text(1, workspace_id)
      let _ = st.bind_text(2, tree_sha)
      let _ = st.bind_text(3, program_id)
      while st.step() == SQLITE_ROW {
        out.push(st.col_text(0))
      }
    }
    Err(_) => ()
  }
  out
}

///|
fn k15m_load_program_goals(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  program_id : String,
) -> Array[String] {
  let out : Array[String] = []
  match
    db.prepare(
      "SELECT goal_id FROM k15_program_goals WHERE workspace_id = ?1 AND tree_sha = ?2 AND program_id = ?3 ORDER BY goal_id ASC;",
    ) {
    Ok(st) => {
      defer st.finalize()
      let _ = st.bind_text(1, workspace_id)
      let _ = st.bind_text(2, tree_sha)
      let _ = st.bind_text(3, program_id)
      while st.step() == SQLITE_ROW {
        out.push(st.col_text(0))
      }
    }
    Err(_) => ()
  }
  out
}

///|
/// Event-derived settled-program query (`SRC-067`):
/// Answers directly *"which programs are settled, with which keys, on which contract instance,
/// with which receipt, and oracle verdict"*, strictly bound to `(tree_sha, event_head)`.
/// Rejects stale/mismatched `event_head` and NEVER allows an earlier GREEN to mask a later RED!
pub fn query_settled_programs(
  db : SqlDb,
  workspace_id : String,
  tree_sha : String,
  event_head : String,
) -> Result[K15SettledProgramsReport, DreamscapeError] {
  let clean_tree = k15m_to_lower(k15m_trim(tree_sha))
  if k15m_trim(workspace_id).length() == 0 || !(k15m_is_hex_sha(clean_tree, 7, 40)) {
    return Err(InvalidInput("invalid workspace_id or tree_sha"))
  }
  if k15m_trim(event_head).length() == 0 {
    return Err(InvalidInput("event_head is required"))
  }
  let hst = match
    db.prepare(
      (
      #|SELECT event_head, last_seq, oracle_verdict, oracle_receipt_id,
      #|       oracle_modules_green, oracle_modules_total, oracle_verified
      #|FROM k15_instance_heads
      #|WHERE workspace_id = ?1 AND tree_sha = ?2;
      )
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer hst.finalize()
  let _ = hst.bind_text(1, workspace_id)
  let _ = hst.bind_text(2, clean_tree)
  if hst.step() != SQLITE_ROW {
    return Err(
      StaleGeneration(
        "no verified ledger instance state for tree_sha=" + clean_tree,
      ),
    )
  }
  let current_head = hst.col_text(0)
  let current_seq = hst.col_int64(1)
  let oracle_verdict = hst.col_text(2)
  let oracle_receipt_id = hst.col_text(3)
  let oracle_green = hst.col_int64(4).to_int()
  let oracle_total = hst.col_int64(5).to_int()
  let oracle_verified = hst.col_int64(6) != 0L
  if current_head != event_head {
    return Err(
      StaleGeneration(
        "instance projection stale: requested event_head=" +
        event_head +
        " does not match committed head=" +
        current_head,
      ),
    )
  }

  let pst = match
    db.prepare(
      (
      #|SELECT program_id, manifest_id, contract_instance, tx_hash, proof_artifact_id,
      #|       readback_verdict, readback_receipt_id, readback_seq,
      #|       settlement_verdict, settlement_receipt_id, settlement_seq,
      #|       latest_verdict, latest_receipt_id, latest_seq, red_seq,
      #|       proof_tx_hash, proof_contract_instance,
      #|       readback_tx_hash, readback_contract_instance,
      #|       settlement_tx_hash, settlement_contract_instance,
      #|       readback_verified, settlement_verified
      #|FROM k15_program_state
      #|WHERE workspace_id = ?1 AND tree_sha = ?2
      #|ORDER BY program_id ASC;
      )
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  defer pst.finalize()
  let _ = pst.bind_text(1, workspace_id)
  let _ = pst.bind_text(2, clean_tree)

  let settled : Array[K15SettledProgramEntry] = []
  let excluded : Array[K15ExcludedProgramEntry] = []
  let digest_parts : Array[String] = []

  while pst.step() == SQLITE_ROW {
    let program_id = pst.col_text(0)
    let manifest_id = pst.col_text(1)
    let contract_instance = pst.col_text(2)
    let tx_hash = pst.col_text(3)
    let proof_artifact_id = pst.col_text(4)
    let readback_verdict = pst.col_text(5)
    let readback_receipt_id = pst.col_text(6)
    let settlement_verdict = pst.col_text(8)
    let settlement_receipt_id = pst.col_text(9)
    let settlement_seq = pst.col_int64(10)
    let latest_verdict = pst.col_text(11)
    let latest_receipt_id = pst.col_text(12)
    let latest_seq = pst.col_int64(13)
    let red_seq = pst.col_int64(14)
    let proof_tx_hash = pst.col_text(15)
    let proof_contract_instance = pst.col_text(16)
    let readback_tx_hash = pst.col_text(17)
    let readback_contract_instance = pst.col_text(18)
    let settlement_tx_hash = pst.col_text(19)
    let settlement_contract_instance = pst.col_text(20)
    let readback_verified = pst.col_int64(21) != 0L
    let settlement_verified = pst.col_int64(22) != 0L

    let key_ids = k15m_load_program_keys(db, workspace_id, clean_tree, program_id)
    let goals = k15m_load_program_goals(db, workspace_id, clean_tree, program_id)

    // Strict settlement lineage, cryptographic receipt verification,
    // (tx_hash, contract_instance) binding & late-RED enforcement (`Sol H13`)!
    let mut exclusion_reason = ""
    if latest_verdict == "RED" || (red_seq > 0L && red_seq >= settlement_seq) {
      exclusion_reason = "later_red_receipt"
    } else if oracle_verdict == "RED" {
      exclusion_reason = "oracle_verdict_red"
    } else if oracle_verdict == "GREEN" && !oracle_verified {
      exclusion_reason = "unverified_oracle_receipt"
    } else if key_ids.length() == 0 {
      exclusion_reason = "missing_key_binding"
    } else if contract_instance.length() == 0 {
      exclusion_reason = "missing_contract_deployment"
    } else if tx_hash.length() == 0 {
      exclusion_reason = "missing_tx_record"
    } else if !(k15m_is_verdict_green(readback_verdict)) ||
      readback_receipt_id.length() == 0 {
      exclusion_reason = "unverified_readback"
    } else if !readback_verified {
      exclusion_reason = "unverified_readback_signature"
    } else if readback_tx_hash != tx_hash ||
      readback_contract_instance != contract_instance {
      exclusion_reason = "stale_readback_binding"
    } else if !(k15m_is_verdict_green(settlement_verdict)) ||
      settlement_receipt_id.length() == 0 {
      exclusion_reason = "missing_verified_settlement"
    } else if !settlement_verified {
      exclusion_reason = "unverified_settlement_signature"
    } else if settlement_tx_hash != tx_hash ||
      settlement_contract_instance != contract_instance {
      exclusion_reason = "stale_settlement_binding"
    } else if proof_artifact_id.length() > 0 &&
      (proof_tx_hash != tx_hash || proof_contract_instance != contract_instance) {
      exclusion_reason = "stale_proof_binding"
    }

    if exclusion_reason.length() > 0 {
      excluded.push({
        program_id,
        reason: exclusion_reason,
        latest_verdict,
        latest_receipt_id,
        latest_seq,
      })
      digest_parts.push("EX:" + program_id + ":" + exclusion_reason)
    } else {
      settled.push({
        program_id,
        key_ids,
        manifest_id,
        contract_instance,
        tx_hash,
        proof_artifact_id,
        readback_receipt_id,
        settlement_receipt_id,
        oracle_verdict,
        oracle_receipt_id,
        linked_goals: goals,
        tree_sha: clean_tree,
        event_head: current_head,
        settled_at_seq: settlement_seq,
      })
      digest_parts.push(
        "OK:" +
        program_id +
        ":" +
        k15m_join(key_ids, ",") +
        ":" +
        contract_instance +
        ":" +
        tx_hash +
        ":" +
        settlement_receipt_id +
        ":" +
        oracle_verdict,
      )
    }
  }

  let report_canonical = json_kv_obj([
    ("workspace_id", json_quote(workspace_id)),
    ("tree_sha", json_quote(clean_tree)),
    ("event_head", json_quote(current_head)),
    ("event_seq", current_seq.to_string()),
    ("oracle_verdict", json_quote(oracle_verdict)),
    ("oracle_green", oracle_green.to_string()),
    ("oracle_total", oracle_total.to_string()),
    ("entries", json_str_array(digest_parts)),
  ])
  Ok({
    workspace_id,
    tree_sha: clean_tree,
    event_head: current_head,
    event_seq: current_seq,
    settled_count: settled.length(),
    settled_programs: settled,
    excluded_programs: excluded,
    oracle_verdict,
    oracle_receipt_id,
    oracle_modules_green: oracle_green,
    oracle_modules_total: oracle_total,
    projection_fresh: true,
    report_digest: sha256_hex(report_canonical),
  })
}

// ============================================================================
// SECTION 5: SRC-069 & SRC-070 — Deterministic K15 Migration Preview,
// Handoff Parity Diff & Scratch Cutover Activation Plan
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct K15ImportedGoal {
  goal_id : String
  goal_text : String
  source_ref : String
  metric : String
  value : String
  target : String
  blocked_on : String
  next_step : String
  lane : String
  retired : Bool
  source_path : String
  line_number : Int
  row_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15ImportedWorkstream {
  workstream_id : String
  owner : String
  goal_id : String
  channels : String
  per_tick_check : String
  last_activity_source : String
  state : String
  source_path : String
  line_number : Int
  row_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15ImportedRuling {
  ruling_id : String
  rule_text : String
  source_ref : String
  supersedes_ids : Array[String]
  source_path : String
  line_number : Int
  row_sha256 : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15LegacySourceInput {
  goals_tsv_path : String
  goals_tsv_content : String
  workstreams_tsv_path : String
  workstreams_tsv_content : String
  rulings_md_path : String
  rulings_md_content : String
  provenance_json_path : String
  provenance_json_content : String
  ontology_yaml_path : String
  ontology_yaml_content : String
  ontology_manifest : K15OntologySourceManifest
  source_rev : String
  tree_sha : String
  superseded_rulings : Array[(String, String)] // (superseded_item_id, superseding_ruling_id)
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15MigrationSourceBinding {
  source_kind : String
  source_path : String
  source_rev : String
  content_sha256 : String
  record_count : Int
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15StagedMigrationEvent {
  event_id : String
  kind : String
  item_id : String
  summary : String
  state : String
  source_path : String
  source_rev : String
  source_sha256 : String
  payload_sha256 : String
  superseded_by : String?
  active : Bool
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15MigrationConflict {
  item_id : String
  source_path : String
  reason : String
  blocking : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct K15MigrationPreviewManifest {
  workspace_id : String
  tree_sha : String
  source_rev : String
  preview_only : Bool
  signature_verified : Bool
  source_bindings : Array[K15MigrationSourceBinding]
  staged_events : Array[K15StagedMigrationEvent]
  conflicts : Array[K15MigrationConflict]
  superseded_ids : Array[String]
  provenance : K15GraphProvenance
  ontology_version : String
  ontology_digest : String
  blocking_conflict_count : Int
  manifest_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15HandoffItem {
  item_id : String
  category : String
  summary : String
  state : String
  source_ref : String
  is_volatile_scratch : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct K15HandoffParityDiff {
  dropped : Array[String]
  stale_prose : Array[String]
  mismatched : Array[String]
  extra_in_dreamscape : Array[String]
  volatile_scratch_rejected : Array[String]
  matched_count : Int
  parity_ok : Bool
  diff_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15CutoverActivationPlan {
  approved_for_cutover : Bool
  owner_approved : Bool
  parity_ok : Bool
  scratch_recovery_policy_explicit : Bool
  unresolved_conflicts : Int
  volatile_edits_pending : Bool
  owner_approval_ref : String
  blocking_reasons : Array[String]
  cutover_steps : Array[String]
  restart_survival_guarantees : Array[String]
  plan_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15ScratchRestartSurvivalReport {
  durable_commits_intact : Bool
  durable_events_intact : Bool
  verified_checkpoints_intact : Bool
  volatile_ram_items : Array[String]
  scratch_only_rejected_for_parity : Bool
  recovery_ok : Bool
  report_digest : String
}

///|
fn k15m_col_idx(headers : Array[String], name : String) -> Int {
  let target = k15m_to_lower(name)
  for i = 0; i < headers.length(); i = i + 1 {
    if k15m_to_lower(k15m_trim(headers[i])) == target {
      return i
    }
  }
  -1
}

///|
fn k15m_cell(cols : Array[String], idx : Int) -> String {
  if idx >= 0 && idx < cols.length() {
    k15m_trim(cols[idx])
  } else {
    ""
  }
}

///|
/// Deterministically parses K15 `GOALS.tsv` rows with verified SHA-256 bindings (`SRC-069`).
pub fn parse_k15_goals_tsv(
  path : String,
  content : String,
  source_rev : String,
) -> Result[Array[K15ImportedGoal], DreamscapeError] {
  match
    scrub_and_reject_secrets([
      ("goals_tsv_path", path),
      ("goals_tsv_content", content),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lines = k15m_split_lines(content)
  let mut header : Array[String] = []
  let mut header_line = -1
  for i = 0; i < lines.length(); i = i + 1 {
    let t = k15m_trim(lines[i])
    if t.length() == 0 || k15m_starts_with(t, "#") {
      continue
    }
    header = k15m_split_char(lines[i], '\t')
    header_line = i
    break
  }
  if header_line < 0 {
    return Err(InvalidInput("GOALS.tsv has no header row"))
  }
  let idx_id = k15m_col_idx(header, "id")
  let idx_goal = k15m_col_idx(header, "goal")
  if idx_id < 0 || idx_goal < 0 {
    return Err(InvalidInput("GOALS.tsv missing required 'id' or 'goal' column"))
  }
  let idx_source = k15m_col_idx(header, "source")
  let idx_metric = k15m_col_idx(header, "metric")
  let idx_value = k15m_col_idx(header, "value")
  let idx_target = k15m_col_idx(header, "target")
  let idx_blocked = k15m_col_idx(header, "blocked_on")
  let idx_next = k15m_col_idx(header, "next_step")
  let idx_lane = k15m_col_idx(header, "lane")

  let out : Array[K15ImportedGoal] = []
  let seen : Map[String, Bool] = Map([])
  for i = header_line + 1; i < lines.length(); i = i + 1 {
    let raw = lines[i]
    let t = k15m_trim(raw)
    if t.length() == 0 || k15m_starts_with(t, "#") {
      continue
    }
    let cols = k15m_split_char(raw, '\t')
    let gid = k15m_cell(cols, idx_id)
    let gtext = k15m_cell(cols, idx_goal)
    if gid.length() == 0 || gtext.length() == 0 {
      return Err(
        InvalidInput(
          "malformed GOALS.tsv row at line " + (i + 1).to_string(),
        ),
      )
    }
    if seen.contains(gid) {
      return Err(InvalidInput("duplicate goal id in GOALS.tsv: " + gid))
    }
    seen.set(gid, true)
    let blocked_on = k15m_cell(cols, idx_blocked)
    let retired = k15m_to_lower(blocked_on) == "retired" ||
      k15m_starts_with(k15m_to_lower(gtext), "retired")
    let row_hash = sha256_hex(
      source_rev + "|" + path + ":" + (i + 1).to_string() + "|" + raw,
    )
    out.push({
      goal_id: gid,
      goal_text: gtext,
      source_ref: k15m_cell(cols, idx_source),
      metric: k15m_cell(cols, idx_metric),
      value: k15m_cell(cols, idx_value),
      target: k15m_cell(cols, idx_target),
      blocked_on,
      next_step: k15m_cell(cols, idx_next),
      lane: k15m_cell(cols, idx_lane),
      retired,
      source_path: path,
      line_number: i + 1,
      row_sha256: row_hash,
    })
  }
  Ok(out)
}

///|
/// Deterministically parses K15 `WORKSTREAMS.tsv` rows with verified SHA-256 bindings (`SRC-069`).
pub fn parse_k15_workstreams_tsv(
  path : String,
  content : String,
  source_rev : String,
) -> Result[Array[K15ImportedWorkstream], DreamscapeError] {
  match
    scrub_and_reject_secrets([
      ("workstreams_tsv_path", path),
      ("workstreams_tsv_content", content),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lines = k15m_split_lines(content)
  let mut header : Array[String] = []
  let mut header_line = -1
  for i = 0; i < lines.length(); i = i + 1 {
    let t = k15m_trim(lines[i])
    if t.length() == 0 || k15m_starts_with(t, "#") {
      continue
    }
    header = k15m_split_char(lines[i], '\t')
    header_line = i
    break
  }
  if header_line < 0 {
    return Err(InvalidInput("WORKSTREAMS.tsv has no header row"))
  }
  let idx_id = k15m_col_idx(header, "id")
  let idx_owner = k15m_col_idx(header, "owner")
  let idx_goal = k15m_col_idx(header, "goal")
  if idx_id < 0 || idx_owner < 0 || idx_goal < 0 {
    return Err(
      InvalidInput(
        "WORKSTREAMS.tsv missing required 'id', 'owner', or 'goal' column",
      ),
    )
  }
  let idx_channels = k15m_col_idx(header, "channels")
  let idx_tick = k15m_col_idx(header, "per_tick_check")
  let idx_act = k15m_col_idx(header, "last_activity_source")
  let idx_state = k15m_col_idx(header, "state")

  let out : Array[K15ImportedWorkstream] = []
  let seen : Map[String, Bool] = Map([])
  for i = header_line + 1; i < lines.length(); i = i + 1 {
    let raw = lines[i]
    let t = k15m_trim(raw)
    if t.length() == 0 || k15m_starts_with(t, "#") {
      continue
    }
    let cols = k15m_split_char(raw, '\t')
    let wid = k15m_cell(cols, idx_id)
    let owner = k15m_cell(cols, idx_owner)
    if wid.length() == 0 || owner.length() == 0 {
      return Err(
        InvalidInput(
          "malformed WORKSTREAMS.tsv row at line " + (i + 1).to_string(),
        ),
      )
    }
    if seen.contains(wid) {
      return Err(
        InvalidInput("duplicate workstream id in WORKSTREAMS.tsv: " + wid),
      )
    }
    seen.set(wid, true)
    let row_hash = sha256_hex(
      source_rev + "|" + path + ":" + (i + 1).to_string() + "|" + raw,
    )
    out.push({
      workstream_id: wid,
      owner,
      goal_id: k15m_cell(cols, idx_goal),
      channels: k15m_cell(cols, idx_channels),
      per_tick_check: k15m_cell(cols, idx_tick),
      last_activity_source: k15m_cell(cols, idx_act),
      state: k15m_cell(cols, idx_state),
      source_path: path,
      line_number: i + 1,
      row_sha256: row_hash,
    })
  }
  Ok(out)
}

///|
fn k15m_extract_supersedes_from_rule(rule_text : String) -> Array[String] {
  let out : Array[String] = []
  let low = k15m_to_lower(rule_text)
  let hay = low.to_array()
  let markers : Array[String] = ["supersedes ", "retires "]
  for mk in markers {
    let ndl = mk.to_array()
    let mut from = 0
    while true {
      let idx = k15m_find_substr_from(hay, ndl, from)
      if idx < 0 {
        break
      }
      let start = idx + ndl.length()
      let raw_cs = rule_text.to_array()
      let mut end = start
      while end < raw_cs.length() &&
            (k15m_is_alnum_token_char(raw_cs[end]) || raw_cs[end] == '/') {
        end = end + 1
      }
      if end > start {
        let tok = k15m_slice_chars(raw_cs, start, end)
        if tok.length() > 0 {
          out.push(tok)
        }
      }
      from = idx + 1
    }
  }
  k15m_sort_unique(out)
}

///|
/// Deterministically parses K15 `RULINGS.md` markdown table rows (`| Id | Rule | Source |`)
/// and bullet ruling lines (`- **ID**: ...`) with line-pinned SHA-256 bindings (`SRC-069`).
pub fn parse_k15_rulings_md(
  path : String,
  content : String,
  source_rev : String,
) -> Result[Array[K15ImportedRuling], DreamscapeError] {
  match
    scrub_and_reject_secrets([
      ("rulings_md_path", path),
      ("rulings_md_content", content),
    ]) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lines = k15m_split_lines(content)
  let out : Array[K15ImportedRuling] = []
  let seen : Map[String, Bool] = Map([])
  for i = 0; i < lines.length(); i = i + 1 {
    let raw = lines[i]
    let t = k15m_trim(raw)
    if k15m_starts_with(t, "|") && k15m_ends_with(t, "|") {
      let parts = k15m_split_char(t, '|')
      if parts.length() >= 4 {
        let rid = k15m_trim(parts[1])
        let rtext = k15m_trim(parts[2])
        let rsrc = if parts.length() >= 5 { k15m_trim(parts[3]) } else { "" }
        // Skip header and separator rows
        if rid.length() == 0 ||
          k15m_to_lower(rid) == "id" ||
          k15m_starts_with(rid, "---") {
          continue
        }
        if seen.contains(rid) {
          return Err(
            InvalidInput("duplicate ruling id in RULINGS.md: " + rid),
          )
        }
        seen.set(rid, true)
        out.push({
          ruling_id: rid,
          rule_text: rtext,
          source_ref: rsrc,
          supersedes_ids: k15m_extract_supersedes_from_rule(rtext),
          source_path: path,
          line_number: i + 1,
          row_sha256: sha256_hex(
            source_rev + "|" + path + ":" + (i + 1).to_string() + "|" + raw,
          ),
        })
      }
    } else if k15m_starts_with(t, "- **") {
      let cs = t.to_array()
      let close = k15m_find_substr_from(cs, "**".to_array(), 4)
      if close > 4 {
        let rid = k15m_trim(k15m_slice_chars(cs, 4, close))
        let mut rest_start = close + 2
        if rest_start < cs.length() && cs[rest_start] == ':' {
          rest_start = rest_start + 1
        }
        let rtext = k15m_trim(k15m_slice_chars(cs, rest_start, cs.length()))
        if rid.length() > 0 && rtext.length() > 0 {
          if seen.contains(rid) {
            return Err(
              InvalidInput("duplicate ruling id in RULINGS.md: " + rid),
            )
          }
          seen.set(rid, true)
          out.push({
            ruling_id: rid,
            rule_text: rtext,
            source_ref: path + ":" + (i + 1).to_string(),
            supersedes_ids: k15m_extract_supersedes_from_rule(rtext),
            source_path: path,
            line_number: i + 1,
            row_sha256: sha256_hex(
              source_rev + "|" + path + ":" + (i + 1).to_string() + "|" + raw,
            ),
          })
        }
      }
    }
  }
  Ok(out)
}

///|
/// Builds a deterministic, reproducible K15 migration preview manifest from legacy files
/// (`GOALS.tsv`, `WORKSTREAMS.tsv`, `RULINGS.md`, `PROVENANCE.json`, `ontology-v2.yaml`)
/// with verified SHA-256 source bindings and seeded supersession/conflict detection (`SRC-069`).
/// Runs purely in preview mode without mutating legacy state!
pub fn build_k15_migration_preview(
  workspace_id : String,
  input : K15LegacySourceInput,
  ontology_hmac_key? : String = "",
) -> Result[K15MigrationPreviewManifest, DreamscapeError] {
  if k15m_trim(workspace_id).length() == 0 {
    return Err(InvalidInput("workspace_id is required"))
  }
  if !(k15m_is_hex_sha(input.source_rev, 7, 40)) ||
    !(k15m_is_hex_sha(input.tree_sha, 7, 40)) {
    return Err(InvalidInput("valid source_rev and tree_sha required for migration preview"))
  }
  let clean_tree = k15m_to_lower(k15m_trim(input.tree_sha))
  let clean_rev = k15m_to_lower(k15m_trim(input.source_rev))

  let goals = match
    parse_k15_goals_tsv(
      input.goals_tsv_path,
      input.goals_tsv_content,
      clean_rev,
    ) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  let workstreams = match
    parse_k15_workstreams_tsv(
      input.workstreams_tsv_path,
      input.workstreams_tsv_content,
      clean_rev,
    ) {
    Ok(w) => w
    Err(e) => return Err(e)
  }
  let rulings = match
    parse_k15_rulings_md(
      input.rulings_md_path,
      input.rulings_md_content,
      clean_rev,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let prov = match parse_k15_graph_provenance(input.provenance_json_content) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  // When running preview without an HMAC verification key, explicitly mark
  // `preview_only=true, signature_verified=false` (`Sol M8`); when a key is
  // provided, cryptographically verify the manifest signature!
  let has_ont_key = k15m_trim(ontology_hmac_key).length() > 0
  let ontology = match
    parse_and_validate_k15_ontology_yaml(
      input.ontology_yaml_content,
      input.ontology_manifest,
      hmac_signing_key=ontology_hmac_key,
      allow_unverified_preview=!has_ont_key,
    ) {
    Ok(o) => o
    Err(e) => return Err(e)
  }

  let conflicts : Array[K15MigrationConflict] = []
  if prov.tree_sha != clean_tree {
    conflicts.push({
      item_id: "PROVENANCE:" + prov.tree_sha,
      source_path: input.provenance_json_path,
      reason: "provenance_tree_sha_mismatch:" + prov.tree_sha,
      blocking: true,
    })
  }
  if k15m_to_lower(k15m_trim(input.ontology_manifest.tree_sha)) != clean_tree {
    conflicts.push({
      item_id: "ONTOLOGY:" + ontology.version,
      source_path: input.ontology_yaml_path,
      reason: "ontology_manifest_tree_sha_mismatch",
      blocking: true,
    })
  }

  // Build authoritative supersession map from explicit input + ruling lines
  let ruling_ids_present : Map[String, Bool] = Map([])
  let superseded_map : Map[String, String] = Map([])
  for r in rulings {
    ruling_ids_present.set(r.ruling_id, true)
    for target in r.supersedes_ids {
      superseded_map.set(target, r.ruling_id)
    }
  }
  for pair in input.superseded_rulings {
    let dead_id = pair.0
    let by_ruling = pair.1
    if !(ruling_ids_present.contains(by_ruling)) {
      conflicts.push({
        item_id: dead_id,
        source_path: input.rulings_md_path,
        reason: "missing_superseding_ruling:" + by_ruling,
        blocking: true,
      })
    } else if dead_id == by_ruling {
      conflicts.push({
        item_id: dead_id,
        source_path: input.rulings_md_path,
        reason: "self_supersession_cycle:" + dead_id,
        blocking: true,
      })
    } else {
      superseded_map.set(dead_id, by_ruling)
    }
  }

  // Canonical source bindings sorted in fixed deterministic order
  let source_bindings : Array[K15MigrationSourceBinding] = [
    {
      source_kind: "GOALS_TSV",
      source_path: input.goals_tsv_path,
      source_rev: clean_rev,
      content_sha256: sha256_hex(input.goals_tsv_content),
      record_count: goals.length(),
    },
    {
      source_kind: "ONTOLOGY_YAML",
      source_path: input.ontology_yaml_path,
      source_rev: clean_rev,
      content_sha256: ontology.source_sha256,
      record_count: ontology.classes.length() + ontology.relations.length(),
    },
    {
      source_kind: "PROVENANCE_JSON",
      source_path: input.provenance_json_path,
      source_rev: clean_rev,
      content_sha256: sha256_hex(input.provenance_json_content),
      record_count: 1,
    },
    {
      source_kind: "RULINGS_MD",
      source_path: input.rulings_md_path,
      source_rev: clean_rev,
      content_sha256: sha256_hex(input.rulings_md_content),
      record_count: rulings.length(),
    },
    {
      source_kind: "WORKSTREAMS_TSV",
      source_path: input.workstreams_tsv_path,
      source_rev: clean_rev,
      content_sha256: sha256_hex(input.workstreams_tsv_content),
      record_count: workstreams.length(),
    },
  ]

  // Emit deterministic staged events sorted by (kind, item_id)
  let raw_events : Array[K15StagedMigrationEvent] = []
  let goal_ids_present : Map[String, Bool] = Map([])
  let superseded_list : Array[String] = []

  // 1. Rulings
  let r_order : Array[Int] = []
  for idx = 0; idx < rulings.length(); idx = idx + 1 {
    r_order.push(idx)
  }
  r_order.sort_by(fn(a, b) {
    k15m_lex_compare(rulings[a].ruling_id, rulings[b].ruling_id)
  })
  for idx in r_order {
    let r = rulings[idx]
    let sup = superseded_map.get(r.ruling_id)
    let is_active = match sup {
      Some(_) => {
        superseded_list.push(r.ruling_id)
        false
      }
      None => true
    }
    let key = "RULING|" + r.ruling_id + "|" + clean_tree + "|" + r.row_sha256
    let eid = "mig-" + k15m_slice_chars(sha256_hex(key).to_array(), 0, 16)
    let r_short = k15m_slice_chars(r.row_sha256.to_array(), 0, 12)
    raw_events.push({
      event_id: eid,
      kind: "ruling",
      item_id: r.ruling_id,
      summary: "ruling:" + r.ruling_id + ":" + r_short,
      state: if is_active { "ACTIVE" } else { "SUPERSEDED" },
      source_path: r.source_path + ":" + r.line_number.to_string(),
      source_rev: clean_rev,
      source_sha256: r.row_sha256,
      payload_sha256: sha256_hex(r.ruling_id + "|" + r.rule_text + "|" + r.source_ref),
      superseded_by: sup,
      active: is_active,
    })
  }

  // 2. Goals
  let g_order : Array[Int] = []
  for idx = 0; idx < goals.length(); idx = idx + 1 {
    g_order.push(idx)
  }
  g_order.sort_by(fn(a, b) {
    k15m_lex_compare(goals[a].goal_id, goals[b].goal_id)
  })
  for idx in g_order {
    let g = goals[idx]
    goal_ids_present.set(g.goal_id, true)
    let sup = match superseded_map.get(g.goal_id) {
      Some(s) => Some(s)
      None => if g.retired { Some("retired-in-source") } else { None }
    }
    let is_active = match sup {
      Some(_) => {
        superseded_list.push(g.goal_id)
        false
      }
      None => true
    }
    let key = "GOAL|" + g.goal_id + "|" + clean_tree + "|" + g.row_sha256
    let eid = "mig-" + k15m_slice_chars(sha256_hex(key).to_array(), 0, 16)
    let g_short = k15m_slice_chars(g.row_sha256.to_array(), 0, 12)
    raw_events.push({
      event_id: eid,
      kind: "goal",
      item_id: g.goal_id,
      summary: "goal:" + g.goal_id + ":" + g_short,
      state: if is_active {
        if g.blocked_on.length() > 0 && g.blocked_on != "none" {
          "BLOCKED:" + g.blocked_on
        } else {
          "ACTIVE"
        }
      } else {
        "RETIRED"
      },
      source_path: g.source_path + ":" + g.line_number.to_string(),
      source_rev: clean_rev,
      source_sha256: g.row_sha256,
      payload_sha256: sha256_hex(
        g.goal_id + "|" + g.goal_text + "|" + g.value + "|" + g.target + "|" + g.next_step,
      ),
      superseded_by: sup,
      active: is_active,
    })
  }

  // 3. Workstreams (check dangling goal reference conflict!)
  let w_order : Array[Int] = []
  for idx = 0; idx < workstreams.length(); idx = idx + 1 {
    w_order.push(idx)
  }
  w_order.sort_by(fn(a, b) {
    k15m_lex_compare(workstreams[a].workstream_id, workstreams[b].workstream_id)
  })
  for idx in w_order {
    let w = workstreams[idx]
    if w.goal_id.length() > 0 && !(goal_ids_present.contains(w.goal_id)) {
      conflicts.push({
        item_id: w.workstream_id,
        source_path: w.source_path + ":" + w.line_number.to_string(),
        reason: "unknown_goal_ref:" + w.goal_id,
        blocking: true,
      })
    }
    let sup = superseded_map.get(w.workstream_id)
    let is_active = match sup {
      Some(_) => {
        superseded_list.push(w.workstream_id)
        false
      }
      None => true
    }
    let key = "WORKSTREAM|" + w.workstream_id + "|" + clean_tree + "|" + w.row_sha256
    let eid = "mig-" + k15m_slice_chars(sha256_hex(key).to_array(), 0, 16)
    raw_events.push({
      event_id: eid,
      kind: "workstream",
      item_id: w.workstream_id,
      summary: "workstream:" + w.owner + ":" + w.goal_id,
      state: if is_active { w.state } else { "SUPERSEDED" },
      source_path: w.source_path + ":" + w.line_number.to_string(),
      source_rev: clean_rev,
      source_sha256: w.row_sha256,
      payload_sha256: sha256_hex(
        w.workstream_id + "|" + w.owner + "|" + w.goal_id + "|" + w.per_tick_check + "|" + w.state,
      ),
      superseded_by: sup,
      active: is_active,
    })
  }

  // 4. Graph provenance & advisory ontology staged events
  let prov_eid = "mig-" +
    k15m_slice_chars(
      sha256_hex("GRAPH_PROVENANCE|" + prov.tree_sha + "|" + prov.provenance_sha256).to_array(),
      0,
      16,
    )
  raw_events.push({
    event_id: prov_eid,
    kind: "graph_provenance",
    item_id: "graph:" + prov.tree_sha,
    summary: "graph_provenance:" + prov.node_count.to_string() + "_nodes",
    state: "ADMITTED_TIER3",
    source_path: input.provenance_json_path,
    source_rev: clean_rev,
    source_sha256: sha256_hex(input.provenance_json_content),
    payload_sha256: prov.provenance_sha256,
    superseded_by: None,
    active: true,
  })
  let ont_eid = "mig-" +
    k15m_slice_chars(
      sha256_hex("ONTOLOGY|" + ontology.version + "|" + ontology.canonical_digest).to_array(),
      0,
      16,
    )
  raw_events.push({
    event_id: ont_eid,
    kind: "ontology",
    item_id: "ontology:" + ontology.ontology_id + "@" + ontology.version,
    summary: "ontology:" + ontology.ontology_id + "@" + ontology.version,
    state: "ADMITTED_TIER3",
    source_path: input.ontology_yaml_path,
    source_rev: clean_rev,
    source_sha256: ontology.source_sha256,
    payload_sha256: ontology.canonical_digest,
    superseded_by: None,
    active: true,
  })

  // Also include explicitly seeded superseded IDs (e.g. ceremony assertions) in superseded_ids list
  for pair in input.superseded_rulings {
    if ruling_ids_present.contains(pair.1) && pair.0 != pair.1 {
      superseded_list.push(pair.0)
    }
  }
  let clean_superseded = k15m_sort_unique(superseded_list)

  let mut blocking_count = 0
  let conflict_keys : Array[String] = []
  for cf in conflicts {
    if cf.blocking {
      blocking_count = blocking_count + 1
    }
    conflict_keys.push(cf.item_id + "|" + cf.reason)
  }
  conflict_keys.sort_by(k15m_lex_compare)

  let event_digest_lines : Array[String] = []
  for ev in raw_events {
    event_digest_lines.push(
      ev.event_id +
      "|" +
      ev.kind +
      "|" +
      ev.item_id +
      "|" +
      ev.state +
      "|" +
      ev.source_sha256 +
      "|" +
      ev.payload_sha256,
    )
  }
  let binding_lines : Array[String] = []
  for b in source_bindings {
    binding_lines.push(
      b.source_kind + "|" + b.source_path + "|" + b.content_sha256 + "|" + b.record_count.to_string(),
    )
  }
  let manifest_canonical = json_kv_obj([
    ("workspace_id", json_quote(workspace_id)),
    ("tree_sha", json_quote(clean_tree)),
    ("source_rev", json_quote(clean_rev)),
    ("preview_only", "true"),
    ("signature_verified", if ontology.signature_verified { "true" } else { "false" }),
    ("bindings", json_str_array(binding_lines)),
    ("events", json_str_array(event_digest_lines)),
    ("superseded", json_str_array(clean_superseded)),
    ("conflicts", json_str_array(conflict_keys)),
  ])

  Ok({
    workspace_id,
    tree_sha: clean_tree,
    source_rev: clean_rev,
    preview_only: true,
    signature_verified: ontology.signature_verified,
    source_bindings,
    staged_events: raw_events,
    conflicts,
    superseded_ids: clean_superseded,
    provenance: prov,
    ontology_version: ontology.version,
    ontology_digest: ontology.canonical_digest,
    blocking_conflict_count: blocking_count,
    manifest_digest: sha256_hex(manifest_canonical),
  })
}

///|
/// Converts active staged migration events from a preview manifest into durable
/// `K15HandoffItem` rows suitable for parity diffing (`SRC-069`/`SRC-070`).
pub fn migration_preview_to_handoff_items(
  preview : K15MigrationPreviewManifest,
) -> Array[K15HandoffItem] {
  let out : Array[K15HandoffItem] = []
  for ev in preview.staged_events {
    if ev.active &&
      (ev.kind == "goal" || ev.kind == "workstream" || ev.kind == "ruling") {
      out.push({
        item_id: ev.item_id,
        category: ev.kind,
        summary: ev.summary,
        state: ev.state,
        source_ref: ev.source_path,
        is_volatile_scratch: false,
      })
    }
  }
  out
}

///|
/// Compares legacy handoff items (e.g. `TOP-LEAD-HANDOFF.md`) against Dreamscape-generated
/// durable handoff items (`SRC-070`), cleanly distinguishing:
/// - `dropped`: active non-superseded legacy items missing from durable Dreamscape coverage,
/// - `stale_prose`: legacy items retired in `superseded_ids`,
/// - `mismatched`: items whose active status/category/summary diverges OR superseded items still active in Dreamscape,
/// - `volatile_scratch_rejected`: Dreamscape items backed only by volatile RAM scratch (NEVER satisfy parity!),
/// - `parity_ok`: `true` iff `dropped`, `mismatched`, and `volatile_scratch_rejected` are ALL empty!
pub fn diff_legacy_vs_dreamscape_handoff(
  legacy_items : Array[K15HandoffItem],
  dreamscape_items : Array[K15HandoffItem],
  superseded_ids : Array[String],
) -> K15HandoffParityDiff {
  let sup_set : Map[String, Bool] = Map([])
  for sid in superseded_ids {
    sup_set.set(k15m_trim(sid), true)
  }

  let durable_ds : Map[String, K15HandoffItem] = Map([])
  let volatile_rejected : Array[String] = []
  let mismatched : Array[String] = []
  for d in dreamscape_items {
    if d.is_volatile_scratch {
      volatile_rejected.push(d.item_id)
      continue
    }
    // Dreamscape MUST NOT emit a dead/superseded item as active!
    if sup_set.contains(d.item_id) {
      mismatched.push(d.item_id + ":superseded_active_in_dreamscape")
      continue
    }
    durable_ds.set(d.item_id, d)
  }

  let legacy_seen : Map[String, Bool] = Map([])
  let dropped : Array[String] = []
  let stale_prose : Array[String] = []
  let mut matched_count = 0

  for l in legacy_items {
    legacy_seen.set(l.item_id, true)
    if sup_set.contains(l.item_id) {
      stale_prose.push(l.item_id)
      continue
    }
    match durable_ds.get(l.item_id) {
      None => dropped.push(l.item_id)
      Some(d) =>
        if d.category != l.category || d.state != l.state {
          mismatched.push(
            l.item_id +
            ":state_mismatch(legacy=" +
            l.state +
            ",dreamscape=" +
            d.state +
            ")",
          )
        } else {
          matched_count = matched_count + 1
        }
    }
  }

  let extra : Array[String] = []
  for d in dreamscape_items {
    if !(d.is_volatile_scratch) &&
      !(sup_set.contains(d.item_id)) &&
      !(legacy_seen.contains(d.item_id)) {
      extra.push(d.item_id)
    }
  }

  let s_dropped = k15m_sort_unique(dropped)
  let s_stale = k15m_sort_unique(stale_prose)
  let s_mismatched = k15m_sort_unique(mismatched)
  let s_extra = k15m_sort_unique(extra)
  let s_volatile = k15m_sort_unique(volatile_rejected)
  let parity_ok = s_dropped.length() == 0 &&
    s_mismatched.length() == 0 &&
    s_volatile.length() == 0

  let diff_canonical = json_kv_obj([
    ("dropped", json_str_array(s_dropped)),
    ("stale_prose", json_str_array(s_stale)),
    ("mismatched", json_str_array(s_mismatched)),
    ("extra", json_str_array(s_extra)),
    ("volatile_rejected", json_str_array(s_volatile)),
    ("matched_count", matched_count.to_string()),
    ("parity_ok", if parity_ok { "true" } else { "false" }),
  ])
  {
    dropped: s_dropped,
    stale_prose: s_stale,
    mismatched: s_mismatched,
    extra_in_dreamscape: s_extra,
    volatile_scratch_rejected: s_volatile,
    matched_count,
    parity_ok,
    diff_digest: sha256_hex(diff_canonical),
  }
}

///|
/// Plans and gates K15 migration cutover activation (`SRC-070`):
/// Enforces owner approval + verified handoff parity + explicit restart/scratch survival
/// policy + zero unresolved blocking conflicts + no unacknowledged volatile RAM edits!
pub fn plan_k15_migration_activation(
  owner_approved : Bool,
  parity_ok : Bool,
  scratch_recovery_policy_explicit : Bool,
  unresolved_conflicts? : Int = 0,
  owner_approval_ref? : String = "",
  volatile_edits_pending? : Bool = false,
) -> K15CutoverActivationPlan {
  let blockers : Array[String] = []
  if !(owner_approved) {
    blockers.push("owner_approval_required")
  }
  if !(parity_ok) {
    blockers.push("handoff_parity_not_verified")
  }
  if !(scratch_recovery_policy_explicit) {
    blockers.push("scratch_recovery_policy_missing")
  }
  if unresolved_conflicts > 0 {
    blockers.push(
      "unresolved_migration_conflicts:" + unresolved_conflicts.to_string(),
    )
  }
  if volatile_edits_pending {
    blockers.push("unacknowledged_volatile_ram_edits")
  }
  let approved_for_cutover = blockers.length() == 0
  let cutover_steps : Array[String] = [
    "1. Verify durable SSD git commits, append-only ledger events, and verified checkpoints match pinned digests.",
    "2. Switch registered TMPDIR, rebuildable caches, and linked review worktrees to tmpfs scratch profile.",
    "3. Keep authoritative SQLite event store, K15 provenance/ontology records, and full ~80k-node graph backed on SSD.",
    "4. Re-run successor handoff reconstruction from Dreamscape durable state alone (legacy prose notes excluded).",
    "5. Fence legacy handoff writes and activate Dreamscape lead-token epoch transfer.",
  ]
  let survival : Array[String] = [
    "Durable SSD commits survive tmpfs/RAM loss.",
    "Append-only ledger events and verified checkpoints survive tmpfs/RAM loss.",
    "Unacknowledged edits residing only in RAM scratch are classified volatile.",
    "Scratch-only RAM state NEVER satisfies handoff parity.",
  ]
  let canonical = json_kv_obj([
    ("approved", if approved_for_cutover { "true" } else { "false" }),
    ("owner_approved", if owner_approved { "true" } else { "false" }),
    ("parity_ok", if parity_ok { "true" } else { "false" }),
    (
      "scratch_recovery_policy_explicit",
      if scratch_recovery_policy_explicit { "true" } else { "false" },
    ),
    ("unresolved_conflicts", unresolved_conflicts.to_string()),
    ("volatile_edits_pending", if volatile_edits_pending { "true" } else { "false" }),
    ("owner_approval_ref", json_quote(owner_approval_ref)),
    ("blockers", json_str_array(blockers)),
  ])
  {
    approved_for_cutover,
    owner_approved,
    parity_ok,
    scratch_recovery_policy_explicit,
    unresolved_conflicts,
    volatile_edits_pending,
    owner_approval_ref,
    blocking_reasons: blockers,
    cutover_steps,
    restart_survival_guarantees: survival,
    plan_digest: sha256_hex(canonical),
  }
}

///|
/// Verifies restart survival after simulated RAM/tmpfs loss (`SRC-070`):
/// Confirms durable SSD commits, events, and checkpoints remain intact while
/// identifying RAM-only items as volatile and verifying they cannot satisfy parity.
pub fn verify_k15_scratch_restart_survival(
  pre_restart_commit_digest : String,
  post_restart_commit_digest : String,
  pre_restart_events_digest : String,
  post_restart_events_digest : String,
  pre_restart_checkpoint_digest : String,
  post_restart_checkpoint_digest : String,
  post_restart_items : Array[K15HandoffItem],
) -> K15ScratchRestartSurvivalReport {
  let commits_ok = pre_restart_commit_digest.length() > 0 &&
    constant_time_eq_str(pre_restart_commit_digest, post_restart_commit_digest)
  let events_ok = pre_restart_events_digest.length() > 0 &&
    constant_time_eq_str(pre_restart_events_digest, post_restart_events_digest)
  let ckpt_ok = pre_restart_checkpoint_digest.length() > 0 &&
    constant_time_eq_str(
      pre_restart_checkpoint_digest,
      post_restart_checkpoint_digest,
    )
  let volatile_ids : Array[String] = []
  for it in post_restart_items {
    if it.is_volatile_scratch {
      volatile_ids.push(it.item_id)
    }
  }
  let sorted_vol = k15m_sort_unique(volatile_ids)
  let scratch_rejected = sorted_vol.length() > 0
  let recovery_ok = commits_ok && events_ok && ckpt_ok
  let canonical = json_kv_obj([
    ("commits_ok", if commits_ok { "true" } else { "false" }),
    ("events_ok", if events_ok { "true" } else { "false" }),
    ("ckpt_ok", if ckpt_ok { "true" } else { "false" }),
    ("volatile", json_str_array(sorted_vol)),
  ])
  {
    durable_commits_intact: commits_ok,
    durable_events_intact: events_ok,
    verified_checkpoints_intact: ckpt_ok,
    volatile_ram_items: sorted_vol,
    scratch_only_rejected_for_parity: scratch_rejected,
    recovery_ok,
    report_digest: sha256_hex(canonical),
  }
}
