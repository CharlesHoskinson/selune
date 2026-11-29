///|
/// Pure MoonBit path confinement, CLI option parsing, HTTP Origin/Host/Bearer security,
/// and per-principal RBAC wired directly to `hoskinson/agentic_mcp` (`libs/mcp/mcp.mbt`).

///|
struct RpcError {
  http_status : Int
  code : Int
  message : String
}

///|
struct AuthPrincipal {
  mcp : @mcp.McpPrincipal
  token_digest : FixedArray[Byte]?
  allow_tools : Array[String]?
  deny_tools : Array[String]
}

///|
struct ServerOpts {
  transport : String
  host : String
  port : Int
  repo : String
  allow_repos : Array[String]
  allow_origins : Array[String]
  auth_policy_raw : String?
  scratch_dir : String?
  require_origin : Bool
  max_body_bytes : Int
  exec_timeout_ms : Int64
  agentic_bin : String
  wiki_tool_bin : String
  instance_id : String
  auth_principals : Array[AuthPrincipal]
  default_principal : AuthPrincipal
  show_help : Bool
}

///|
struct AuthzOk {
  repo : String
  principal : AuthPrincipal
  role : @mcp.McpRole
  grant_root : String
}

///|
fn str_slice(s : String, start : Int, end : Int) -> String {
  let lo = if start < 0 { 0 } else if start > s.length() { s.length() } else { start }
  let hi = if end < lo { lo } else if end > s.length() { s.length() } else { end }
  let buf = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    buf.write_char(s[i].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn is_ascii_ws(c : Int) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
fn trim_ascii(s : String) -> String {
  let n = s.length()
  let mut a = 0
  while a < n && is_ascii_ws(s[a].to_int()) {
    a = a + 1
  }
  let mut b = n
  while b > a && is_ascii_ws(s[b - 1].to_int()) {
    b = b - 1
  }
  str_slice(s, a, b)
}

///|
fn to_lower_ascii(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c >= 65 && c <= 90 {
      buf.write_char((c + 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn split_char(s : String, sep : Int) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  for i = 0; i < s.length(); i = i + 1 {
    if s[i].to_int() == sep {
      out.push(str_slice(s, start, i))
      start = i + 1
    }
  }
  out.push(str_slice(s, start, s.length()))
  out
}

///|
fn str_index_of_char(s : String, ch : Int, from? : Int = 0) -> Int {
  for i = from; i < s.length(); i = i + 1 {
    if s[i].to_int() == ch {
      return i
    }
  }
  -1
}

///|
fn str_array_contains(arr : Array[String], needle : String) -> Bool {
  for x in arr {
    if x == needle {
      return true
    }
  }
  false
}

///|
fn parse_int_strict(raw : String) -> Int? {
  let s = trim_ascii(raw)
  if s.length() == 0 {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if s[0].to_int() == 45 {
    neg = true
    idx = 1
  } else if s[0].to_int() == 43 {
    idx = 1
  }
  if idx >= s.length() {
    return None
  }
  let mut acc : Int64 = 0L
  for i = idx; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10L + (c - 48).to_int64()
    if acc > 2147483648L {
      return None
    }
  }
  let v = if neg { -acc } else { acc }
  if v < -2147483648L || v > 2147483647L {
    None
  } else {
    Some(v.to_int())
  }
}

///|
fn parse_int64_strict(raw : String) -> Int64? {
  let s = trim_ascii(raw)
  if s.length() == 0 {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if s[0].to_int() == 45 {
    neg = true
    idx = 1
  } else if s[0].to_int() == 43 {
    idx = 1
  }
  if idx >= s.length() {
    return None
  }
  let mut acc : Int64 = 0L
  for i = idx; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10L + (c - 48).to_int64()
  }
  Some(if neg { -acc } else { acc })
}

///|
fn j_obj(entries : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([])
  for pair in entries {
    let (k, v) = pair
    m[k] = v
  }
  Json::object(m)
}

///|
fn j_arr(items : Array[Json]) -> Json {
  Json::array(items)
}

///|
fn j_str(s : String) -> Json {
  Json::string(s)
}

///|
fn j_int(n : Int) -> Json {
  Json::number(n.to_double())
}

///|
fn j_bool(b : Bool) -> Json {
  Json::boolean(b)
}

///|
fn j_null() -> Json {
  Json::null()
}

///|
fn j_get(v : Json, key : String) -> Json? {
  match v {
    Object(m) => m.get(key)
    _ => None
  }
}

///|
fn j_get_str(v : Json, key : String) -> String? {
  match j_get(v, key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn j_get_int(v : Json, key : String) -> Int? {
  match j_get(v, key) {
    Some(Number(d, ..)) => {
      if d != d || d < -2147483648.0 || d > 2147483647.0 {
        None
      } else {
        let i = d.to_int()
        if i.to_double() == d { Some(i) } else { None }
      }
    }
    _ => None
  }
}

///|
fn j_get_bool(v : Json, key : String) -> Bool? {
  match j_get(v, key) {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
fn j_get_arr(v : Json, key : String) -> Array[Json]? {
  match j_get(v, key) {
    Some(Array(a)) => Some(a)
    _ => None
  }
}

///|
fn path_normalize_abs(raw : String, base_cwd : String) -> String {
  let full = if raw.has_prefix("/") {
    raw
  } else if base_cwd.has_suffix("/") {
    base_cwd + raw
  } else {
    base_cwd + "/" + raw
  }
  let parts = split_char(full, 47)
  let stack : Array[String] = []
  for seg in parts {
    if seg.length() == 0 || seg == "." {
      continue
    }
    if seg == ".." {
      if stack.length() > 0 {
        let _ = stack.pop()
      }
    } else {
      stack.push(seg)
    }
  }
  if stack.length() == 0 {
    return "/"
  }
  let buf = StringBuilder()
  for seg in stack {
    buf.write_char('/')
    buf.write_string(seg)
  }
  buf.to_string()
}

///|
fn path_resolve(raw : String) -> String {
  path_normalize_abs(raw, srv_getcwd())
}

///|
fn path_join(a : String, b : String) -> String {
  if b.has_prefix("/") {
    path_normalize_abs(b, "/")
  } else if a.has_suffix("/") {
    path_normalize_abs(a + b, srv_getcwd())
  } else {
    path_normalize_abs(a + "/" + b, srv_getcwd())
  }
}

///|
fn path_dirname(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1].to_int() == 47 {
    end = end - 1
  }
  let mut last = -1
  for i = 0; i < end; i = i + 1 {
    if p[i].to_int() == 47 {
      last = i
    }
  }
  if last < 0 {
    "."
  } else if last == 0 {
    "/"
  } else {
    str_slice(p, 0, last)
  }
}

///|
fn path_basename(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1].to_int() == 47 {
    end = end - 1
  }
  let mut last = -1
  for i = 0; i < end; i = i + 1 {
    if p[i].to_int() == 47 {
      last = i
    }
  }
  if last < 0 {
    str_slice(p, 0, end)
  } else if last == 0 && end == 1 {
    "/"
  } else {
    str_slice(p, last + 1, end)
  }
}

///|
fn safe_realpath(p : String) -> String {
  let abs = path_resolve(p)
  match srv_realpath(abs) {
    Some(rp) => rp
    None => {
      let tail : Array[String] = []
      let mut cur = abs
      for _i = 0; _i < 128; _i = _i + 1 {
        let parent = path_dirname(cur)
        if parent == cur {
          break
        }
        if srv_path_exists(cur) {
          match srv_realpath(cur) {
            Some(base_real) => {
              let mut acc = base_real
              let mut j = tail.length() - 1
              while j >= 0 {
                acc = path_join(acc, tail[j])
                j = j - 1
              }
              return acc
            }
            None => ()
          }
        }
        tail.push(path_basename(cur))
        cur = parent
      }
      abs
    }
  }
}

///|
fn strip_trailing_slashes(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1].to_int() == 47 {
    end = end - 1
  }
  str_slice(p, 0, end)
}

///|
fn is_within_root(target_path : String, allowed_roots : Array[String]) -> (Bool, String) {
  let real_target = strip_trailing_slashes(safe_realpath(target_path))
  for root in allowed_roots {
    let real_root = strip_trailing_slashes(safe_realpath(root))
    if real_root == "/" {
      if real_target.has_prefix("/") {
        return (true, real_target)
      }
    } else if real_target == real_root || real_target.has_prefix(real_root + "/") {
      return (true, real_target)
    }
  }
  (false, real_target)
}

///|
fn authorize_path_arg(
  label : String,
  raw_val : String?,
  allowed_roots : Array[String],
) -> Result[String?, RpcError] {
  match raw_val {
    None => Ok(None)
    Some(v) =>
      if v.length() == 0 {
        Ok(None)
      } else {
        let (ok, resolved) = is_within_root(v, allowed_roots)
        if !ok {
          Err({
            http_status: 403,
            code: @mcp.MCP_ERR_HEADER_VALIDATION,
            message: "Unauthorized \{label} outside configured --allow-repo roots",
          })
        } else {
          Ok(Some(resolved))
        }
      }
  }
}

///|
fn resolve_confined_wiki_root(
  repo : String,
  opts : ServerOpts,
  raw_wiki_dir : String?,
) -> Result[String, RpcError] {
  let candidate = match raw_wiki_dir {
    Some(wd) =>
      if wd.has_prefix("/") { wd } else { path_join(repo, wd) }
    None => path_join(repo, "llm-wiki")
  }
  let resolved_allow = match authorize_path_arg("wiki_dir", Some(candidate), opts.allow_repos) {
    Ok(Some(r)) => r
    Ok(None) => return Err({ http_status: 403, code: @mcp.MCP_ERR_HEADER_VALIDATION, message: "Unauthorized wiki_dir" })
    Err(e) => return Err(e)
  }
  let (in_repo, resolved_repo) = is_within_root(resolved_allow, [repo])
  if !in_repo {
    return Err({
      http_status: 403,
      code: @mcp.MCP_ERR_HEADER_VALIDATION,
      message: "Unauthorized wiki_dir path traversal outside repository root",
    })
  }
  Ok(resolved_repo)
}

///|
fn is_platform_root_dir(dir : String) -> Bool {
  srv_path_exists(dir + "/libs/mcp/moon.mod") &&
  (srv_path_exists(dir + "/libs/cli/bin/agentic") || srv_path_exists(dir + "/llm-wiki/tools/wiki-tool"))
}

///|
fn walk_up_platform_root(start : String) -> String? {
  let mut cur = path_resolve(start)
  for _i = 0; _i < 16; _i = _i + 1 {
    if is_platform_root_dir(cur) {
      return Some(safe_realpath(cur))
    }
    let parent = path_dirname(cur)
    if parent == cur {
      return None
    }
    cur = parent
  }
  None
}

///|
fn locate_platform_root() -> String {
  let envs = @env.get_env_vars()
  match envs.get("SELUNE_PLATFORM_ROOT") {
    Some(r) =>
      if is_platform_root_dir(r) {
        return safe_realpath(r)
      }
    None => ()
  }
  match srv_self_exe() {
    Some(exe) =>
      match walk_up_platform_root(path_dirname(exe)) {
        Some(r) => return r
        None => ()
      }
    None => ()
  }
  let argv = @env.args()
  if argv.length() > 0 {
    match walk_up_platform_root(path_dirname(path_resolve(argv[0]))) {
      Some(r) => return r
      None => ()
    }
  }
  match walk_up_platform_root(srv_getcwd()) {
    Some(r) => r
    None => safe_realpath(srv_getcwd())
  }
}

///|
fn sha256_utf8_bytes(s : String) -> FixedArray[Byte] {
  @crypto.sha256(@utf8.encode(s))
}

///|
fn timing_safe_eq(a : FixedArray[Byte], b : FixedArray[Byte]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
fn normalize_role_or_err(raw : Json, context_label : String) -> Result[@mcp.McpRole, String] {
  match raw {
    String(s) =>
      match @mcp.parse_role(s) {
        Some(r) => Ok(r)
        None =>
          Err(
            "Invalid RBAC role '\{s}' in \{context_label} (expected 'read_only' or 'publisher')",
          )
      }
    _ =>
      Err(
        "Invalid RBAC role '\{raw.stringify()}' in \{context_label} (expected 'read_only' or 'publisher')",
      )
  }
}

///|
fn normalize_principal_spec(
  raw : Json,
  fallback_id : String,
  override_token? : String? = None,
) -> Result[AuthPrincipal, String] {
  let obj = match raw {
    Object(m) => m
    _ => return Err("Invalid principal definition for '\{fallback_id}' (expected object)")
  }
  let id = match obj.get("id") {
    Some(String(s)) => {
      let t = trim_ascii(s)
      if t.length() > 0 { t } else { fallback_id }
    }
    _ => fallback_id
  }
  let token = match override_token {
    Some(t) => t
    None =>
      match obj.get("token") {
        Some(String(s)) => s
        _ => ""
      }
  }
  if token.length() == 0 {
    return Err("Principal '\{id}' must define a non-empty string token")
  }
  let default_role = match obj.get("role") {
    None => @mcp.ReadOnly
    Some(r) =>
      match normalize_role_or_err(r, "principal '\{id}'") {
        Ok(role) => role
        Err(e) => return Err(e)
      }
  }
  let grants : Array[@mcp.McpRepoGrant] = []
  match obj.get("repos") {
    None => grants.push({ repo: "*", role: default_role })
    Some(String("*")) => grants.push({ repo: "*", role: default_role })
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(r) =>
            if r.length() == 0 {
              return Err("Principal '\{id}' repos array contains empty path")
            } else {
              let canon = if r == "*" { "*" } else { safe_realpath(r) }
              grants.push({ repo: canon, role: default_role })
            }
          _ => return Err("Principal '\{id}' repos array contains non-string path")
        }
      }
    Some(Object(rmap)) =>
      for pair in rmap {
        let (repo_key, repo_role_json) = pair
        if repo_key.length() == 0 {
          return Err("Principal '\{id}' contains empty repo grant key")
        }
        let canon = if repo_key == "*" { "*" } else { safe_realpath(repo_key) }
        match normalize_role_or_err(repo_role_json, "principal '\{id}' repo '\{repo_key}'") {
          Ok(role) => grants.push({ repo: canon, role })
          Err(e) => return Err(e)
        }
      }
    Some(_) =>
      return Err("Principal '\{id}' repos must be '*', string[], or { repo: role } map")
  }
  let allow_tools : Array[String]? = match obj.get("allow_tools") {
    Some(Array(arr)) => {
      let list : Array[String] = []
      for item in arr {
        match item {
          String(s) => list.push(s)
          other => list.push(other.stringify())
        }
      }
      Some(list)
    }
    _ => None
  }
  let deny_tools : Array[String] = []
  match obj.get("deny_tools") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) => deny_tools.push(s)
          other => deny_tools.push(other.stringify())
        }
      }
    _ => ()
  }
  Ok({
    mcp: { id, grants },
    token_digest: Some(sha256_utf8_bytes(token)),
    allow_tools,
    deny_tools,
  })
}

///|
fn load_auth_principals(
  auth_policy_raw : String?,
  auth_token : String?,
) -> Result[Array[AuthPrincipal], String] {
  let principals : Array[AuthPrincipal] = []
  match auth_policy_raw {
    Some(raw) => {
      let trimmed = trim_ascii(raw)
      if trimmed.length() > 0 {
        let json_text = if trimmed.has_prefix("{") || trimmed.has_prefix("[") {
          trimmed
        } else {
          let p = path_resolve(trimmed)
          @fs.read_file_to_string(p) catch {
            _ => return Err("Failed to load --auth-policy / MCP_AUTH_POLICY: unable to read '\{p}'")
          }
        }
        let parsed = @json.parse(json_text) catch {
          err => return Err("Failed to load --auth-policy / MCP_AUTH_POLICY: \{err}")
        }
        match parsed {
          Array(arr) =>
            for i = 0; i < arr.length(); i = i + 1 {
              match normalize_principal_spec(arr[i], "principal-\{i}") {
                Ok(p) => principals.push(p)
                Err(e) => return Err(e)
              }
            }
          Object(m) =>
            match m.get("principals") {
              Some(Array(arr)) =>
                for i = 0; i < arr.length(); i = i + 1 {
                  match normalize_principal_spec(arr[i], "principal-\{i}") {
                    Ok(p) => principals.push(p)
                    Err(e) => return Err(e)
                  }
                }
              _ => {
                let mut idx = 0
                for pair in m {
                  let (tok, spec) = pair
                  match spec {
                    Object(_) =>
                      match normalize_principal_spec(spec, "principal-\{idx}", override_token=Some(tok)) {
                        Ok(p) => principals.push(p)
                        Err(e) => return Err(e)
                      }
                    _ => return Err("Invalid token-map entry at index \{idx} in auth policy")
                  }
                  idx = idx + 1
                }
              }
            }
          _ =>
            return Err(
              "Invalid auth policy JSON root (expected { principals: [...] }, array, or token map)",
            )
        }
        if principals.length() == 0 {
          return Err("Auth policy defines zero principals")
        }
      }
    }
    None => ()
  }
  match auth_token {
    Some(tok) =>
      if tok.length() > 0 {
        principals.push({
          mcp: {
            id: "default-publisher",
            grants: [{ repo: "*", role: @mcp.Publisher }],
          },
          token_digest: Some(sha256_utf8_bytes(tok)),
          allow_tools: None,
          deny_tools: [],
        })
      }
    None => ()
  }
  Ok(principals)
}

///|
fn usage_text() -> String {
  "Usage:\n  selune mcp [options]\n  selune mcp test [--receipt <path>]\n\nStarts the pure-MoonBit native stateless MCP 2026-07-28 server (libs/mcp/cmd/server).\n\nServer Options:\n  --transport stdio|http        Transport mode (default: stdio)\n  --host <addr>                 HTTP bind host (default: 127.0.0.1; non-loopback requires auth)\n  --port <port>                 HTTP bind port (default: 8787; 0 for ephemeral)\n  --instance-id <id>            Stateless replica identifier\n  --repo <path>                 Default target repository\n  --allow-repo <path>           Allowlisted repository root (repeatable)\n  --allow-origin <origin>       Allowed HTTP Origin header (repeatable)\n  --allowed-origins <list>      Comma-separated allowed HTTP Origin headers\n  --require-origin              Reject HTTP requests that omit the Origin header (HTTP 403)\n  --auth-token <token>          Bearer token for HTTP auth (alias: --bearer-token; env: MCP_AUTH_TOKEN)\n  --bearer-token <token>        Alias for --auth-token\n  --auth-policy <path|json>     Per-principal RBAC policy file or inline JSON (env: MCP_AUTH_POLICY)\n  --principal-role <role>       Default role when unauthenticated: read_only|publisher (default: read_only; env: MCP_PRINCIPAL_ROLE)\n  --scratch-dir <path>          Writable scratch directory for inline EditPlan files (env: MCP_SCRATCH_DIR)\n  --max-body-bytes <n>          Maximum HTTP JSON-RPC request body size in bytes (env: MCP_MAX_BODY_BYTES)\n  --exec-timeout-ms <ms>        Child command execution timeout in milliseconds (env: MCP_EXEC_TIMEOUT_MS)\n  --agentic-bin <path>          Path to native `agentic` CLI binary (env: AGENTIC_BIN)\n  -h, --help                    Show this help text\n"
}

///|
fn parse_cli_opts(argv : Array[String], pid : Int) -> Result[ServerOpts, String] {
  let envs = @env.get_env_vars()
  let platform_root = locate_platform_root()
  let default_agentic = match envs.get("AGENTIC_BIN") {
    Some(v) => if v.length() > 0 { v } else { platform_root + "/libs/cli/bin/agentic" }
    None => platform_root + "/libs/cli/bin/agentic"
  }
  let wiki_tool_bin = platform_root + "/llm-wiki/tools/wiki-tool"

  let mut transport = "stdio"
  let mut host = "127.0.0.1"
  let mut port = 8787
  let mut repo = srv_getcwd()
  let allow_repos_raw : Array[String] = []
  let allow_origins : Array[String] = []
  let mut auth_token : String? = match envs.get("MCP_AUTH_TOKEN") {
    Some(v) => if v.length() > 0 { Some(v) } else { None }
    None => None
  }
  let mut auth_policy_raw : String? = match envs.get("MCP_AUTH_POLICY") {
    Some(v) => if v.length() > 0 { Some(v) } else { None }
    None => None
  }
  let default_role_str = @mcp.role_to_string(@mcp.default_stdio_role())
  let mut principal_role_raw = match envs.get("MCP_PRINCIPAL_ROLE") {
    Some(v) => if v.length() > 0 { v } else { default_role_str }
    None => default_role_str
  }
  let mut scratch_dir : String? = match envs.get("MCP_SCRATCH_DIR") {
    Some(v) => if v.length() > 0 { Some(path_resolve(v)) } else { None }
    None => None
  }
  let mut require_origin = match envs.get("MCP_REQUIRE_ORIGIN") {
    Some("1") | Some("true") => true
    _ => false
  }
  let mut max_body_bytes = match envs.get("MCP_MAX_BODY_BYTES") {
    Some(v) =>
      match parse_int_strict(v) {
        Some(n) => if n > 0 { n } else { 1048576 }
        None => 1048576
      }
    None => 1048576
  }
  let mut exec_timeout_ms : Int64 = match envs.get("MCP_EXEC_TIMEOUT_MS") {
    Some(v) =>
      match parse_int64_strict(v) {
        Some(n) => if n > 0L { n } else { 120000L }
        None => 120000L
      }
    None => 120000L
  }
  let mut agentic_bin = default_agentic
  let mut instance_id = match envs.get("MCP_INSTANCE_ID") {
    Some(v) => if v.length() > 0 { v } else { "mcp-\{pid}" }
    None => "mcp-\{pid}"
  }
  let mut show_help = false

  // Expand --flag=value into ["--flag", "value"]
  let flat : Array[String] = []
  for a in argv {
    if a.has_prefix("--") {
      let eq = str_index_of_char(a, 61)
      if eq > 2 {
        flat.push(str_slice(a, 0, eq))
        flat.push(str_slice(a, eq + 1, a.length()))
      } else {
        flat.push(a)
      }
    } else {
      flat.push(a)
    }
  }

  let mut i = 0
  while i < flat.length() {
    let a = flat[i]
    let has_next = i + 1 < flat.length()
    if a == "-h" || a == "--help" {
      show_help = true
      i = i + 1
    } else if a == "--transport" && has_next {
      transport = flat[i + 1]
      i = i + 2
    } else if a == "--host" && has_next {
      host = flat[i + 1]
      i = i + 2
    } else if a == "--port" && has_next {
      match parse_int_strict(flat[i + 1]) {
        Some(p) => port = p
        None => return Err("Invalid --port: \{flat[i + 1]}")
      }
      i = i + 2
    } else if a == "--repo" && has_next {
      repo = path_resolve(flat[i + 1])
      i = i + 2
    } else if a == "--allow-repo" && has_next {
      allow_repos_raw.push(path_resolve(flat[i + 1]))
      i = i + 2
    } else if a == "--allow-origin" && has_next {
      allow_origins.push(trim_ascii(flat[i + 1]))
      i = i + 2
    } else if a == "--allowed-origins" && has_next {
      for part in split_char(flat[i + 1], 44) {
        let t = trim_ascii(part)
        if t.length() > 0 {
          allow_origins.push(t)
        }
      }
      i = i + 2
    } else if a == "--require-origin" {
      require_origin = true
      i = i + 1
    } else if (a == "--auth-token" || a == "--bearer-token") && has_next {
      auth_token = Some(flat[i + 1])
      i = i + 2
    } else if a == "--auth-policy" && has_next {
      auth_policy_raw = Some(flat[i + 1])
      i = i + 2
    } else if a == "--principal-role" && has_next {
      principal_role_raw = flat[i + 1]
      i = i + 2
    } else if a == "--scratch-dir" && has_next {
      scratch_dir = Some(path_resolve(flat[i + 1]))
      i = i + 2
    } else if a == "--max-body-bytes" && has_next {
      match parse_int_strict(flat[i + 1]) {
        Some(n) => max_body_bytes = n
        None => return Err("Invalid --max-body-bytes: \{flat[i + 1]}")
      }
      i = i + 2
    } else if a == "--exec-timeout-ms" && has_next {
      match parse_int64_strict(flat[i + 1]) {
        Some(n) => exec_timeout_ms = n
        None => return Err("Invalid --exec-timeout-ms: \{flat[i + 1]}")
      }
      i = i + 2
    } else if a == "--agentic-bin" && has_next {
      agentic_bin = path_resolve(flat[i + 1])
      i = i + 2
    } else if a == "--instance-id" && has_next {
      instance_id = flat[i + 1]
      i = i + 2
    } else {
      i = i + 1
    }
  }

  if show_help {
    let dummy_principal : AuthPrincipal = {
      mcp: { id: "local-default", grants: [{ repo: "*", role: @mcp.default_stdio_role() }] },
      token_digest: None,
      allow_tools: None,
      deny_tools: [],
    }
    return Ok({
      transport,
      host,
      port,
      repo,
      allow_repos: [],
      allow_origins,
      auth_policy_raw,
      scratch_dir,
      require_origin,
      max_body_bytes,
      exec_timeout_ms,
      agentic_bin,
      wiki_tool_bin,
      instance_id,
      auth_principals: [],
      default_principal: dummy_principal,
      show_help: true,
    })
  }

  if allow_repos_raw.length() == 0 {
    allow_repos_raw.push(repo)
  }
  let allow_repos : Array[String] = []
  for r in allow_repos_raw {
    let real = safe_realpath(r)
    if !str_array_contains(allow_repos, real) {
      allow_repos.push(real)
    }
  }
  let principal_role = match @mcp.parse_role(principal_role_raw) {
    Some(r) => r
    None =>
      return Err(
        "Invalid RBAC role '\{principal_role_raw}' in --principal-role (expected 'read_only' or 'publisher')",
      )
  }
  let auth_principals = match load_auth_principals(auth_policy_raw, auth_token) {
    Ok(ps) => ps
    Err(e) => return Err(e)
  }
  let default_principal : AuthPrincipal = {
    mcp: { id: "local-default", grants: [{ repo: "*", role: principal_role }] },
    token_digest: None,
    allow_tools: None,
    deny_tools: [],
  }
  Ok({
    transport,
    host,
    port,
    repo,
    allow_repos,
    allow_origins,
    auth_policy_raw,
    scratch_dir,
    require_origin,
    max_body_bytes,
    exec_timeout_ms,
    agentic_bin,
    wiki_tool_bin,
    instance_id,
    auth_principals,
    default_principal,
    show_help: false,
  })
}

///|
fn is_loopback_host(h : String) -> Bool {
  let lo = to_lower_ascii(trim_ascii(h))
  lo == "127.0.0.1" || lo == "localhost" || lo == "::1" || lo == "[::1]"
}

///|
/// Parse an HTTP/HTTPS URL into `(scheme, hostname, canonical_origin)` without external deps.
fn parse_http_url_origin(raw : String) -> (String, String, String)? {
  let s = trim_ascii(raw)
  let scheme_sep = if s.length() >= 7 && to_lower_ascii(str_slice(s, 0, 7)) == "http://" {
    ("http", 7)
  } else if s.length() >= 8 && to_lower_ascii(str_slice(s, 0, 8)) == "https://" {
    ("https", 8)
  } else {
    return None
  }
  let (scheme, auth_start) = scheme_sep
  let mut auth_end = s.length()
  for i = auth_start; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 47 || c == 63 || c == 35 {
      auth_end = i
      break
    }
    if is_ascii_ws(c) || c == 92 {
      return None
    }
  }
  let authority = str_slice(s, auth_start, auth_end)
  if authority.length() == 0 {
    return None
  }
  // Reject userinfo in authority to prevent @-confusion attacks
  if str_index_of_char(authority, 64) >= 0 {
    return None
  }
  let mut hostname = ""
  let mut port_str = ""
  if authority.has_prefix("[") {
    let close = str_index_of_char(authority, 93)
    if close < 2 {
      return None
    }
    hostname = to_lower_ascii(str_slice(authority, 0, close + 1))
    if close + 1 < authority.length() {
      if authority[close + 1].to_int() != 58 {
        return None
      }
      port_str = str_slice(authority, close + 2, authority.length())
    }
  } else {
    let colon = str_index_of_char(authority, 58)
    if colon >= 0 {
      hostname = to_lower_ascii(str_slice(authority, 0, colon))
      port_str = str_slice(authority, colon + 1, authority.length())
    } else {
      hostname = to_lower_ascii(authority)
    }
  }
  if hostname.length() == 0 {
    return None
  }
  if port_str.length() > 0 {
    match parse_int_strict(port_str) {
      Some(p) =>
        if p < 0 || p > 65535 {
          return None
        }
      None => return None
    }
  }
  let is_default_port = (scheme == "http" && port_str == "80") ||
    (scheme == "https" && port_str == "443")
  let origin = if port_str.length() == 0 || is_default_port {
    "\{scheme}://\{hostname}"
  } else {
    "\{scheme}://\{hostname}:\{port_str}"
  }
  // Strip trailing slash from authority check done; return
  let _ = authority
  Some((scheme, hostname, origin))
}

///|
fn is_origin_allowed(origin_hdr : String, allow_origins : Array[String]) -> Bool {
  if origin_hdr.length() == 0 {
    return true
  }
  match parse_http_url_origin(origin_hdr) {
    None => false
    Some((_, hostname, canonical_origin)) =>
      if allow_origins.length() > 0 {
        for ao in allow_origins {
          match parse_http_url_origin(ao) {
            Some((_, _, ao_canon)) =>
              if ao_canon == canonical_origin {
                return true
              }
            None =>
              if trim_ascii(ao) == canonical_origin {
                return true
              }
          }
        }
        false
      } else {
        is_loopback_host(hostname)
      }
  }
}

///|
fn extract_host_hostname(host_hdr : String) -> String? {
  let trimmed = trim_ascii(host_hdr)
  if trimmed.length() == 0 {
    return None
  }
  match parse_http_url_origin("http://" + trimmed) {
    Some((_, hostname, _)) => Some(hostname)
    None => None
  }
}

///|
fn validate_http_origin(
  req_headers : Map[String, String],
  opts : ServerOpts,
) -> Result[Unit, String] {
  match req_headers.get("origin") {
    Some(raw_origin) => {
      let origin_hdr = trim_ascii(raw_origin)
      if origin_hdr.length() == 0 || !is_origin_allowed(origin_hdr, opts.allow_origins) {
        let shown = if origin_hdr.length() > 0 { origin_hdr } else { "(empty)" }
        return Err("Forbidden Origin: \{shown}")
      }
    }
    None => {
      if opts.require_origin {
        return Err("Forbidden: missing required Origin header (--require-origin)")
      }
      match req_headers.get("sec-fetch-site") {
        Some(raw_sfs) => {
          let sfs = to_lower_ascii(trim_ascii(raw_sfs))
          if sfs.length() > 0 && sfs != "same-origin" && sfs != "none" {
            return Err(
              "Forbidden cross-origin browser request missing Origin (Sec-Fetch-Site: \{sfs})",
            )
          }
        }
        None => ()
      }
      match req_headers.get("referer") {
        Some(raw_ref) => {
          let ref_hdr = trim_ascii(raw_ref)
          if ref_hdr.length() > 0 && !is_origin_allowed(ref_hdr, opts.allow_origins) {
            return Err("Forbidden Referer on request missing Origin: \{ref_hdr}")
          }
        }
        None => ()
      }
    }
  }
  if is_loopback_host(opts.host) && opts.allow_origins.length() == 0 {
    match req_headers.get("host") {
      Some(host_val) =>
        match extract_host_hostname(host_val) {
          Some(hn) =>
            if !is_loopback_host(hn) {
              return Err("Forbidden Host header on loopback listener: \{host_val}")
            }
          None => return Err("Forbidden Host header on loopback listener: \{host_val}")
        }
      None => ()
    }
  }
  Ok(())
}

///|
fn extract_bearer_token(auth_header : String) -> String? {
  let trimmed = trim_ascii(auth_header)
  if trimmed.length() < 7 {
    return None
  }
  let pfx = to_lower_ascii(str_slice(trimmed, 0, 6))
  if pfx != "bearer" {
    return None
  }
  let c6 = trimmed[6].to_int()
  if c6 != 32 && c6 != 9 {
    return None
  }
  let mut idx = 7
  while idx < trimmed.length() && (trimmed[idx].to_int() == 32 || trimmed[idx].to_int() == 9) {
    idx = idx + 1
  }
  let tok = str_slice(trimmed, idx, trimmed.length())
  if tok.length() == 0 { None } else { Some(tok) }
}

///|
fn authenticate_bearer_header(
  auth_header : String?,
  opts : ServerOpts,
) -> AuthPrincipal? {
  if opts.auth_principals.length() == 0 {
    return Some(opts.default_principal)
  }
  let tok = match auth_header {
    Some(h) =>
      match extract_bearer_token(h) {
        Some(t) => t
        None => return None
      }
    None => return None
  }
  let provided_digest = sha256_utf8_bytes(tok)
  let mut matched : AuthPrincipal? = None
  for p in opts.auth_principals {
    match p.token_digest {
      Some(td) =>
        if timing_safe_eq(provided_digest, td) && matched is None {
          matched = Some(p)
        }
      None => ()
    }
  }
  matched
}

///|
fn is_accept_header_compatible(accept_hdr : String?) -> Bool {
  match accept_hdr {
    None => true
    Some(raw) => {
      let s = trim_ascii(raw)
      if s.length() == 0 {
        true
      } else {
        let lo = to_lower_ascii(s)
        lo.contains("application/json") || lo.contains("*/*")
      }
    }
  }
}

///|
fn authorize_principal_operation(
  principal : AuthPrincipal?,
  opts : ServerOpts,
  raw_repo : String?,
  mcp_method : String,
  tool_name : String?,
  args : Json,
) -> Result[AuthzOk, RpcError] {
  let effective = match principal {
    Some(p) => p
    None => opts.default_principal
  }
  let target_repo = match raw_repo {
    Some(r) => if r.length() > 0 { r } else { opts.repo }
    None => opts.repo
  }
  let resolved_repo = match authorize_path_arg("repo", Some(target_repo), opts.allow_repos) {
    Ok(Some(r)) => r
    Ok(None) =>
      return Err({
        http_status: 403,
        code: @mcp.MCP_ERR_HEADER_VALIDATION,
        message: "Unauthorized repo outside configured --allow-repo roots",
      })
    Err(e) => return Err(e)
  }
  let op_name = match tool_name {
    Some(t) => t
    None => mcp_method
  }
  if str_array_contains(effective.deny_tools, op_name) {
    return Err({
      http_status: 403,
      code: @mcp.MCP_ERR_HEADER_VALIDATION,
      message: "Forbidden: operation '\{op_name}' is explicitly denied for principal '\{effective.mcp.id}'",
    })
  }
  match effective.allow_tools {
    Some(allowed) =>
      if !str_array_contains(allowed, op_name) {
        return Err({
          http_status: 403,
          code: @mcp.MCP_ERR_HEADER_VALIDATION,
          message: "Forbidden: operation '\{op_name}' is not in allow_tools for principal '\{effective.mcp.id}'",
        })
      }
    None => ()
  }
  let writes_output_file = match (j_get(args, "out"), j_get(args, "out_pb")) {
    (Some(Null), Some(Null)) | (None, None) | (Some(Null), None) | (None, Some(Null)) => false
    _ => true
  }
  // Delegate canonical RBAC decision directly to `hoskinson/agentic_mcp` (`libs/mcp/mcp.mbt`)
  let grant = match @mcp.resolve_repo_grant(effective.mcp, resolved_repo) {
    Some(g) => g
    None =>
      return Err({
        http_status: 403,
        code: @mcp.MCP_ERR_HEADER_VALIDATION,
        message: "Forbidden: principal '\{effective.mcp.id}' is not authorized for repository",
      })
  }
  match @mcp.authorize_principal(
    effective.mcp,
    resolved_repo,
    mcp_method,
    tool_name,
    writes_output_file,
  ) {
    Ok(granted_role) =>
      Ok({
        repo: resolved_repo,
        principal: effective,
        role: granted_role,
        grant_root: grant.repo,
      })
    Err(_) => {
      let role_str = @mcp.role_to_string(grant.role)
      Err({
        http_status: 403,
        code: @mcp.MCP_ERR_HEADER_VALIDATION,
        message: "Forbidden: principal '\{effective.mcp.id}' with role '\{role_str}' cannot execute mutating operation '\{op_name}'",
      })
    }
  }
}

///|
struct TempScratch {
  dir : String
  file : String
}

///|
fn allocate_writable_temp_file(
  opts : ServerOpts,
  repo : String,
  prefix : String,
) -> Result[TempScratch, String] {
  let candidates : Array[String] = []
  match opts.scratch_dir {
    Some(sd) => candidates.push(sd)
    None => ()
  }
  candidates.push(path_join(repo, ".agentic/tmp"))
  match @env.get_env_vars().get("TMPDIR") {
    Some(td) => if td.length() > 0 { candidates.push(td) }
    None => ()
  }
  candidates.push("/tmp")

  for base in candidates {
    if srv_mkdir_p(base, mode=0o700) && srv_is_writable_dir(base) {
      let tmpl = path_join(base, "\{prefix}-XXXXXX")
      match srv_mkdtemp(tmpl) {
        Some(priv_dir) => {
          let file = path_join(priv_dir, "plan-\{srv_random_hex(16)}.json")
          return Ok({ dir: priv_dir, file })
        }
        None => ()
      }
    }
  }
  Err("No writable scratch directory available for inline proposal")
}
