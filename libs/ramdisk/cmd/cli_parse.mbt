///|
/// Dreamscape CLI Parser, Command AST, Exit Codes & Structured Error Formatters.
/// Pure MoonBit (zero external dependencies beyond `@ramdisk` and `@proofs`).

///|
const DEFAULT_MOUNT_PATH : String = "/mnt/ai-scratch"

///|
const DEFAULT_MOUNT_SIZE_GIB : Int64 = 16L

///|
const DEFAULT_CHECKPOINT_KEEP : Int = 8

///|
const DEFAULT_BENCH_CHUNKS : Int = 10000

///|
const DEFAULT_BENCH_QUERIES : Int = 200

///|
const DEFAULT_KG_HOPS : Int = 2

///|
const DEFAULT_KG_LIMIT : Int = 32

///|
const DEFAULT_KG_DEADLINE_MS : Int = 250

///|
const MAX_KG_DEADLINE_MS : Int = 5000

///|
const EXIT_OK : Int = 0

///|
#derive(Eq, Debug)
enum ContextFenceEvent {
  PreCompact
  PostCompact
  Disconnect
  Close
}

///|
fn ContextFenceEvent::label(self : ContextFenceEvent) -> String {
  match self {
    PreCompact => "pre_compact"
    PostCompact => "post_compact"
    Disconnect => "disconnect"
    Close => "close"
  }
}

///|
fn parse_context_fence_event(
  raw : String,
) -> Result[ContextFenceEvent, @ramdisk.DreamscapeError] {
  match raw {
    "pre_compact" => Ok(PreCompact)
    "post_compact" => Ok(PostCompact)
    "disconnect" => Ok(Disconnect)
    "close" => Ok(Close)
    _ =>
      Err(
        InvalidInput(
          "invalid --event '" +
          raw +
          "': expected one of pre_compact, post_compact, disconnect, close",
        ),
      )
  }
}

///|
#derive(Eq, Debug)
enum KgQueryKind {
  Neighborhood
  Path
  Class
  Entities
}

///|
fn KgQueryKind::label(self : KgQueryKind) -> String {
  match self {
    Neighborhood => "neighborhood"
    Path => "path"
    Class => "class"
    Entities => "entities"
  }
}

///|
fn parse_kg_query_kind(raw : String) -> Result[KgQueryKind, @ramdisk.DreamscapeError] {
  match raw {
    "neighborhood" => Ok(Neighborhood)
    "path" => Ok(Path)
    "class" => Ok(Class)
    "entities" => Ok(Entities)
    _ =>
      Err(
        InvalidInput(
          "invalid --kind '" +
          raw +
          "': expected one of neighborhood, path, class, entities",
        ),
      )
  }
}

///|
#derive(Eq, Debug)
enum WorktreeCmd {
  Add(
    repo~ : String,
    branch~ : String,
    name~ : String,
    mount~ : String,
    base_ref~ : String,
    workspace~ : String,
    json~ : Bool
  )
  Commit(
    worktree~ : String,
    message~ : String,
    push~ : Bool,
    workspace~ : String,
    lease~ : String,
    observed_tokens~ : Int64?,
    json~ : Bool
  )
  Remove(
    worktree~ : String,
    force~ : Bool,
    delete_branch~ : Bool,
    json~ : Bool
  )
  Prune(repo~ : String, mount~ : String, dry_run~ : Bool, json~ : Bool)
  List(repo~ : String, mount~ : String, json~ : Bool)
}

///|
#derive(Eq, Debug)
enum CliCommand {
  Status(json~ : Bool, mount~ : String)
  Setup(
    size_gib~ : Int64,
    mount~ : String,
    dry_run~ : Bool,
    register_mount~ : Bool,
    owner_ack~ : String,
    json~ : Bool
  )
  Resize(size_gib~ : Int64, mount~ : String, json~ : Bool)
  Stage(origin~ : String, dest~ : String, json~ : Bool)
  Diff(workspace~ : String, json~ : Bool)
  Flush(
    workspace~ : String,
    delete_manifest~ : String,
    owner_ack~ : String,
    lease~ : String,
    observed_tokens~ : Int64?,
    json~ : Bool
  )
  Worktree(WorktreeCmd)
  Checkpoint(workspace~ : String, keep~ : Int, json~ : Bool)
  Purge(
    caches~ : Bool,
    confirm~ : Bool,
    owner_ack~ : String,
    lease~ : String,
    observed_tokens~ : Int64?,
    mount~ : String,
    json~ : Bool
  )
  Teardown(mount~ : String, accept_loss~ : Bool, json~ : Bool)
  RenderUnits(out_dir~ : String, mount~ : String, size_gib~ : Int64, json~ : Bool)
  Link(target~ : String, unlink~ : Bool, mount~ : String, json~ : Bool)
  ContextPin(
    workspace~ : String,
    record_id~ : String,
    title~ : String,
    body~ : String,
    owner_ack~ : String,
    json~ : Bool
  )
  ContextHydrate(workspace~ : String, mount~ : String, json~ : Bool)
  ContextRecall(
    workspace~ : String,
    budget~ : Int,
    query~ : String,
    issue_lease~ : Bool,
    session_id~ : String,
    client_profile~ : String,
    json~ : Bool
  )
  ContextFence(
    workspace~ : String,
    session_id~ : String,
    event~ : ContextFenceEvent,
    checkpoint_path~ : String,
    checkpoint_digest~ : String,
    json~ : Bool
  )
  ContextHandoff(workspace~ : String, input~ : String, cursor~ : Int64, budget~ : Int)
  KgSettled(workspace~ : String, tree~ : String, head~ : String)
  K15Migrate(workspace~ : String, input~ : String)
  KgIngest(
    workspace~ : String,
    input~ : String,
    hydrate~ : Bool,
    mount~ : String,
    allow_empty_reset~ : Bool,
    owner_ack~ : String,
    json~ : Bool
  )
  KgQuery(
    workspace~ : String,
    kind~ : KgQueryKind,
    node~ : String,
    dst~ : String,
    class_name~ : String,
    relation~ : String,
    hops~ : Int,
    limit~ : Int,
    deadline_ms~ : Int,
    json~ : Bool
  )
  KgSyncCell(
    workspace~ : String,
    cell_id~ : String,
    wave~ : String,
    status~ : String,
    artifacts~ : Array[String],
    receipts~ : Array[String],
    timestamp_ms~ : Int64?,
    summary~ : String,
    hydrate~ : Bool,
    mount~ : String,
    state_dir~ : String,
    json~ : Bool
  )
  Bench(chunks~ : Int, queries~ : Int, mount~ : String, json~ : Bool)
  CaInit(
    state_dir~ : String,
    instance_id~ : String,
    vault_locked~ : Bool,
    owner_principal~ : String,
    vault_cmd~ : String,
    json~ : Bool
  )
  CaStatus(state_dir~ : String, json~ : Bool)
  TenantBootstrap(
    state_dir~ : String,
    tenant~ : String,
    workspace~ : String,
    mount~ : String,
    ssd_only~ : Bool,
    vault_cmd~ : String,
    json~ : Bool
  )
  Enroll(
    state_dir~ : String,
    tenant~ : String,
    workspace~ : String,
    session~ : String,
    role~ : String,
    vault_cmd~ : String,
    json~ : Bool
  )
  SeatIssueBatch(
    state_dir~ : String,
    tenant~ : String,
    workspace~ : String,
    seats~ : Int,
    vault_cmd~ : String,
    json~ : Bool
  )
  Renew(
    state_dir~ : String,
    tenant~ : String,
    workspace~ : String,
    session~ : String,
    vault_cmd~ : String,
    json~ : Bool
  )
  Transfer(
    state_dir~ : String,
    tenant~ : String,
    workspace~ : String,
    from_session~ : String,
    to_session~ : String,
    vault_cmd~ : String,
    json~ : Bool
  )
  MigrateCutover(
    state_dir~ : String,
    owner_principal~ : String,
    instance_id~ : String,
    workspaces~ : Array[String],
    json~ : Bool
  )
  DaemonServe(
    socket~ : String,
    state_dir~ : String,
    max_requests~ : Int,
    accept_timeout_ms~ : Int,
    io_timeout_ms~ : Int,
    json~ : Bool
  )
  Help(topic~ : String)
}

///|
#derive(Eq, Debug)
struct CliOutput {
  exit_code : Int
  stdout : String
  stderr : String
}

///|
fn cli_ok(stdout : String) -> CliOutput {
  { exit_code: EXIT_OK, stdout, stderr: "" }
}

///|
/// Maps every `DreamscapeError` variant to the Dreamscape CLI exit-code contract:
/// - `0`: ok
/// - `2`: usage / input error
/// - `3`: owner-action-required / authorization denied
/// - `4`: admission / capacity / pinned-budget denied
/// - `5`: lease / freshness denied
/// - `1`: generic storage, conflict, validation, host, or unsupported error
fn error_exit_code(err : @ramdisk.DreamscapeError) -> Int {
  err.cli_exit_code()
}

///|
fn format_error_json(err : @ramdisk.DreamscapeError) -> String {
  err.cli_diagnostic_json()
}

///|
fn format_error_text(err : @ramdisk.DreamscapeError) -> String {
  "error[" + err.code() + "]: " + err.message()
}

///|
fn cli_err(err : @ramdisk.DreamscapeError, json : Bool) -> CliOutput {
  let body = if json { format_error_json(err) } else { format_error_text(err) }
  { exit_code: error_exit_code(err), stdout: "", stderr: body }
}

///|
fn argv_has_json(args : Array[String]) -> Bool {
  for arg in args {
    if arg == "--json" {
      return true
    }
  }
  false
}

///|
fn split_flag_eq(arg : String) -> (String, String?) {
  let chars = arg.to_array()
  if chars.length() < 3 || chars[0] != '-' || chars[1] != '-' {
    return (arg, None)
  }
  for i = 2; i < chars.length(); i = i + 1 {
    if chars[i] == '=' {
      let key = StringBuilder()
      for j = 0; j < i; j = j + 1 {
        key.write_char(chars[j])
      }
      let val = StringBuilder()
      for j = i + 1; j < chars.length(); j = j + 1 {
        val.write_char(chars[j])
      }
      return (key.to_string(), Some(val.to_string()))
    }
  }
  (arg, None)
}

///|
fn next_flag_value(
  args : Array[String],
  idx : Int,
  inline_val : String?,
  flag : String,
) -> Result[(String, Int), @ramdisk.DreamscapeError] {
  match inline_val {
    Some(v) => Ok((v, idx + 1))
    None =>
      if idx + 1 >= args.length() {
        Err(InvalidInput("missing value for flag " + flag))
      } else {
        Ok((args[idx + 1], idx + 2))
      }
  }
}

///|
fn reject_unexpected_inline(
  inline_val : String?,
  flag : String,
) -> Result[Unit, @ramdisk.DreamscapeError] {
  match inline_val {
    Some(_) => Err(InvalidInput("flag " + flag + " does not accept a value"))
    None => Ok(())
  }
}

///|
fn parse_positive_int64(
  raw : String,
  flag : String,
) -> Result[Int64, @ramdisk.DreamscapeError] {
  let chars = raw.to_array()
  if chars.length() == 0 {
    return Err(InvalidInput("empty integer value for " + flag))
  }
  let mut acc = 0L
  let max_div10 = 922337203685477580L
  for c in chars {
    let code = c.to_int()
    if code < 48 || code > 57 {
      return Err(
        InvalidInput("expected positive integer for " + flag + ", got '" + raw + "'"),
      )
    }
    let digit = (code - 48).to_int64()
    if acc > max_div10 || (acc == max_div10 && digit > 7L) {
      return Err(InvalidInput("integer overflow for " + flag + ": '" + raw + "'"))
    }
    acc = acc * 10L + digit
  }
  if acc <= 0L {
    return Err(InvalidInput(flag + " must be greater than zero"))
  }
  Ok(acc)
}

///|
fn parse_non_negative_int64(
  raw : String,
  flag : String,
) -> Result[Int64, @ramdisk.DreamscapeError] {
  let chars = raw.to_array()
  if chars.length() == 0 {
    return Err(InvalidInput("empty integer value for " + flag))
  }
  let mut acc = 0L
  let max_div10 = 922337203685477580L
  for c in chars {
    let code = c.to_int()
    if code < 48 || code > 57 {
      return Err(
        InvalidInput(
          "expected non-negative integer for " + flag + ", got '" + raw + "'",
        ),
      )
    }
    let digit = (code - 48).to_int64()
    if acc > max_div10 || (acc == max_div10 && digit > 7L) {
      return Err(InvalidInput("integer overflow for " + flag + ": '" + raw + "'"))
    }
    acc = acc * 10L + digit
  }
  Ok(acc)
}

///|
fn parse_positive_int(
  raw : String,
  flag : String,
) -> Result[Int, @ramdisk.DreamscapeError] {
  match parse_positive_int64(raw, flag) {
    Err(e) => Err(e)
    Ok(v) =>
      if v > 2147483647L {
        Err(InvalidInput("32-bit integer overflow for " + flag + ": '" + raw + "'"))
      } else {
        Ok(v.to_int())
      }
  }
}

///|
fn validate_cli_path(
  path : String,
  flag : String,
  require_abs? : Bool = false,
) -> Result[String, @ramdisk.DreamscapeError] {
  if path.length() == 0 {
    return Err(InvalidInput(flag + " must not be empty"))
  }
  let chars = path.to_array()
  if require_abs && chars[0] != '/' {
    return Err(InvalidInput(flag + " must be an absolute path: '" + path + "'"))
  }
  for c in chars {
    if c == '\u0000' {
      return Err(InvalidInput(flag + " must not contain NUL bytes"))
    }
  }
  for part in path.split("/") {
    let seg = part.to_owned()
    if seg == ".." {
      return Err(
        InvalidInput(flag + " must not contain '..' traversal segments: '" + path + "'"),
      )
    }
  }
  Ok(path)
}

///|
fn is_safe_id_char(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122) ||
  c == '_' ||
  c == '-' ||
  c == '.' ||
  c == ':'
}

///|
fn validate_workspace_id(ws : String) -> Result[String, @ramdisk.DreamscapeError] {
  if ws.length() == 0 {
    return Err(InvalidInput("--workspace must not be empty"))
  }
  if ws.length() > 128 {
    return Err(InvalidInput("--workspace exceeds 128 characters"))
  }
  if ws == "." || ws == ".." {
    return Err(InvalidInput("--workspace must not be '.' or '..'"))
  }
  let chars = ws.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if !is_safe_id_char(c) {
      return Err(InvalidInput("invalid character in --workspace: '" + ws + "'"))
    }
    if i + 1 < chars.length() && c == '.' && chars[i + 1] == '.' {
      return Err(InvalidInput("--workspace must not contain '..': '" + ws + "'"))
    }
  }
  if @ramdisk.tier_has_framing_break_chars(ws) {
    return Err(
      InvalidInput(
        "identifier contains forbidden framing or control sequence: '" + ws + "'",
      ),
    )
  }
  Ok(ws)
}

///|
fn validate_token_str(
  val : String,
  flag : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  if val.length() == 0 {
    return Err(InvalidInput(flag + " must not be empty"))
  }
  for c in val.to_array() {
    if c == '\u0000' || c == '\n' || c == '\r' {
      return Err(InvalidInput(flag + " contains invalid control characters"))
    }
  }
  Ok(val)
}

///|
fn validate_git_ref_arg(
  val : String,
  flag : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  match validate_token_str(val, flag) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if str_starts_with(val, "-") {
    return Err(
      InvalidInput(flag + " must not start with '-' (option injection rejected)"),
    )
  }
  for c in val.to_array() {
    if c == ' ' || c == '\t' {
      return Err(InvalidInput(flag + " must not contain whitespace"))
    }
  }
  Ok(val)
}

///|
fn str_has_substr(haystack : String, needle : String) -> Bool {
  let hc = haystack.to_array()
  let nc = needle.to_array()
  if nc.length() == 0 {
    return true
  }
  if nc.length() > hc.length() {
    return false
  }
  for i = 0; i <= hc.length() - nc.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < nc.length(); j = j + 1 {
      if hc[i + j] != nc[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn validate_pin_title(
  val : String,
  flag : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  match validate_token_str(val, flag) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if @ramdisk.tier_has_framing_break_chars(val) {
    return Err(
      InvalidInput(
        flag + " must not contain control characters or reserved framing delimiters",
      ),
    )
  }
  Ok(val)
}

///|
fn validate_pin_body(
  val : String,
  flag : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  if val.length() == 0 {
    return Err(InvalidInput(flag + " must not be empty"))
  }
  let sanitized_ws = StringBuilder()
  for c in val.to_array() {
    let code = c.to_int()
    if c == '\u0000' ||
      (code < 0x20 && c != '\n' && c != '\r' && c != '\t') ||
      code == 0x7F {
      return Err(InvalidInput(flag + " must not contain control or NUL characters"))
    }
    if c == '\n' || c == '\r' || c == '\t' {
      sanitized_ws.write_char(' ')
    } else {
      sanitized_ws.write_char(c)
    }
  }
  if @ramdisk.tier_has_framing_break_chars(sanitized_ws.to_string()) {
    return Err(
      InvalidInput(flag + " must not contain reserved framing delimiters or SELUNE markers"),
    )
  }
  Ok(val)
}

///|
fn validate_client_profile_arg(
  val : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  match val {
    "cli-managed"
    | "claude"
    | "codex"
    | "codex-enforced"
    | "antigravity"
    | "antigravity-enforced"
    | "unknown" => Ok(val)
    _ =>
      Err(
        InvalidInput(
          "invalid --client-profile '" +
          val +
          "': expected one of cli-managed, claude, codex, codex-enforced, antigravity, antigravity-enforced, unknown",
        ),
      )
  }
}

///|
fn parse_status_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut json = false
  let mut mount = DEFAULT_MOUNT_PATH
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--help" | "-h" => return Ok(Help(topic="status"))
      _ => return Err(InvalidInput("unknown option for status: " + args[i]))
    }
  }
  Ok(Status(json~, mount~))
}

///|
fn parse_setup_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut size_gib = DEFAULT_MOUNT_SIZE_GIB
  let mut mount = DEFAULT_MOUNT_PATH
  let mut dry_run = false
  let mut register_mount = false
  let mut owner_ack = ""
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--size-gib" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_positive_int64(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                size_gib = n
                i = next_i
              }
            }
        }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--dry-run" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        dry_run = true
        i = i + 1
      }
      "--register-mount" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        register_mount = true
        i = i + 1
      }
      "--owner-ack" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(tok) => {
                owner_ack = tok
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="setup"))
      _ => return Err(InvalidInput("unknown option for setup: " + args[i]))
    }
  }
  Ok(Setup(size_gib~, mount~, dry_run~, register_mount~, owner_ack~, json~))
}

///|
fn parse_resize_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut size_gib : Int64? = None
  let mut mount = DEFAULT_MOUNT_PATH
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--size-gib" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_positive_int64(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                size_gib = Some(n)
                i = next_i
              }
            }
        }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="resize"))
      _ => return Err(InvalidInput("unknown option for resize: " + args[i]))
    }
  }
  match size_gib {
    None => Err(InvalidInput("resize requires --size-gib N"))
    Some(n) => Ok(Resize(size_gib=n, mount~, json~))
  }
}

///|
fn parse_stage_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut origin = ""
  let mut dest = ""
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--origin" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag) {
              Err(e) => return Err(e)
              Ok(p) => {
                origin = p
                i = next_i
              }
            }
        }
      "--dest" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag) {
              Err(e) => return Err(e)
              Ok(p) => {
                dest = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="stage"))
      _ => return Err(InvalidInput("unknown option for stage: " + args[i]))
    }
  }
  if origin.length() == 0 {
    return Err(InvalidInput("stage requires --origin DIR"))
  }
  if dest.length() == 0 {
    return Err(InvalidInput("stage requires --dest DIR"))
  }
  Ok(Stage(origin~, dest~, json~))
}

///|
fn parse_diff_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut workspace = ""
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(ws) => {
                workspace = ws
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="diff"))
      _ => return Err(InvalidInput("unknown option for diff: " + args[i]))
    }
  }
  if workspace.length() == 0 {
    return Err(InvalidInput("diff requires --workspace ID"))
  }
  Ok(Diff(workspace~, json~))
}

///|
fn parse_flush_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut workspace = ""
  let mut delete_manifest = ""
  let mut owner_ack = ""
  let mut lease = ""
  let mut observed_tokens : Int64? = None
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(ws) => {
                workspace = ws
                i = next_i
              }
            }
        }
      "--delete-manifest" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(dig) => {
                delete_manifest = dig
                i = next_i
              }
            }
        }
      "--owner-ack" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(tok) => {
                owner_ack = tok
                i = next_i
              }
            }
        }
      "--lease" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(l) => {
                lease = l
                i = next_i
              }
            }
        }
      "--observed-tokens" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_non_negative_int64(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                observed_tokens = Some(n)
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="flush"))
      _ => return Err(InvalidInput("unknown option for flush: " + args[i]))
    }
  }
  if workspace.length() == 0 {
    return Err(InvalidInput("flush requires --workspace ID"))
  }
  Ok(
    Flush(
      workspace~,
      delete_manifest~,
      owner_ack~,
      lease~,
      observed_tokens~,
      json~,
    ),
  )
}

///|
fn parse_worktree_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(
      InvalidInput("worktree requires an action: add, commit, remove, prune, or list"),
    )
  }
  let action = args[start]
  match action {
    "--help" | "-h" | "help" => Ok(Help(topic="worktree"))
    "add" => {
      let mut repo = ""
      let mut branch = ""
      let mut name = ""
      let mut mount = DEFAULT_MOUNT_PATH
      let mut base_ref = ""
      let mut workspace = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--repo" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    repo = p
                    i = next_i
                  }
                }
            }
          "--branch" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_git_ref_arg(v, flag) {
                  Err(e) => return Err(e)
                  Ok(b) => {
                    branch = b
                    i = next_i
                  }
                }
            }
          "--name" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    name = n
                    i = next_i
                  }
                }
            }
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--mount" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    mount = p
                    i = next_i
                  }
                }
            }
          "--base" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_git_ref_arg(v, flag) {
                  Err(e) => return Err(e)
                  Ok(r) => {
                    base_ref = r
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="worktree"))
          _ => return Err(InvalidInput("unknown option for worktree add: " + args[i]))
        }
      }
      if repo.length() == 0 {
        return Err(InvalidInput("worktree add requires --repo DIR"))
      }
      if branch.length() == 0 {
        return Err(InvalidInput("worktree add requires --branch NAME"))
      }
      Ok(Worktree(Add(repo~, branch~, name~, mount~, base_ref~, workspace~, json~)))
    }
    "commit" => {
      let mut worktree = ""
      let mut message = ""
      let mut push = false
      let mut workspace = ""
      let mut lease = ""
      let mut observed_tokens : Int64? = None
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--worktree" | "--path" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    worktree = p
                    i = next_i
                  }
                }
            }
          "--message" | "-m" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(m) => {
                    message = m
                    i = next_i
                  }
                }
            }
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--lease" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(l) => {
                    lease = l
                    i = next_i
                  }
                }
            }
          "--observed-tokens" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_non_negative_int64(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    observed_tokens = Some(n)
                    i = next_i
                  }
                }
            }
          "--push" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            push = true
            i = i + 1
          }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="worktree"))
          _ =>
            return Err(InvalidInput("unknown option for worktree commit: " + args[i]))
        }
      }
      if worktree.length() == 0 {
        return Err(InvalidInput("worktree commit requires --worktree PATH"))
      }
      if message.length() == 0 {
        return Err(InvalidInput("worktree commit requires --message MSG"))
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("worktree commit requires --workspace ID"))
      }
      Ok(
        Worktree(
          Commit(
            worktree~,
            message~,
            push~,
            workspace~,
            lease~,
            observed_tokens~,
            json~,
          ),
        ),
      )
    }
    "remove" => {
      let mut worktree = ""
      let mut force = false
      let mut delete_branch = false
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--worktree" | "--path" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    worktree = p
                    i = next_i
                  }
                }
            }
          "--force" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            force = true
            i = i + 1
          }
          "--delete-branch" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            delete_branch = true
            i = i + 1
          }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="worktree"))
          _ =>
            return Err(InvalidInput("unknown option for worktree remove: " + args[i]))
        }
      }
      if worktree.length() == 0 {
        return Err(InvalidInput("worktree remove requires --worktree PATH"))
      }
      Ok(Worktree(Remove(worktree~, force~, delete_branch~, json~)))
    }
    "prune" => {
      let mut repo = ""
      let mut mount = DEFAULT_MOUNT_PATH
      let mut dry_run = false
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--repo" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    repo = p
                    i = next_i
                  }
                }
            }
          "--mount" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    mount = p
                    i = next_i
                  }
                }
            }
          "--dry-run" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            dry_run = true
            i = i + 1
          }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="worktree"))
          _ => return Err(InvalidInput("unknown option for worktree prune: " + args[i]))
        }
      }
      Ok(Worktree(Prune(repo~, mount~, dry_run~, json~)))
    }
    "list" => {
      let mut repo = ""
      let mut mount = DEFAULT_MOUNT_PATH
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--repo" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    repo = p
                    i = next_i
                  }
                }
            }
          "--mount" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    mount = p
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="worktree"))
          _ => return Err(InvalidInput("unknown option for worktree list: " + args[i]))
        }
      }
      Ok(Worktree(List(repo~, mount~, json~)))
    }
    _ =>
      Err(
        InvalidInput(
          "unknown worktree action '" +
          action +
          "': expected add, commit, remove, prune, or list",
        ),
      )
  }
}

///|
fn parse_checkpoint_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut workspace = ""
  let mut keep = DEFAULT_CHECKPOINT_KEEP
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(ws) => {
                workspace = ws
                i = next_i
              }
            }
        }
      "--keep" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_positive_int(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                keep = n
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="checkpoint"))
      _ => return Err(InvalidInput("unknown option for checkpoint: " + args[i]))
    }
  }
  Ok(Checkpoint(workspace~, keep~, json~))
}

///|
fn parse_purge_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut caches = false
  let mut confirm = false
  let mut owner_ack = ""
  let mut lease = ""
  let mut observed_tokens : Int64? = None
  let mut mount = DEFAULT_MOUNT_PATH
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--caches" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        caches = true
        i = i + 1
      }
      "--confirm" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        confirm = true
        i = i + 1
      }
      "--owner-ack" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(tok) => {
                owner_ack = tok
                i = next_i
              }
            }
        }
      "--lease" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(l) => {
                lease = l
                i = next_i
              }
            }
        }
      "--observed-tokens" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_non_negative_int64(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                observed_tokens = Some(n)
                i = next_i
              }
            }
        }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="purge"))
      _ => return Err(InvalidInput("unknown option for purge: " + args[i]))
    }
  }
  if !caches {
    return Err(InvalidInput("purge requires explicit scope flag --caches"))
  }
  Ok(
    Purge(
      caches~,
      confirm~,
      owner_ack~,
      lease~,
      observed_tokens~,
      mount~,
      json~,
    ),
  )
}

///|
fn parse_teardown_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut mount = DEFAULT_MOUNT_PATH
  let mut accept_loss = false
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--accept-loss" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        accept_loss = true
        i = i + 1
      }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="teardown"))
      _ => return Err(InvalidInput("unknown option for teardown: " + args[i]))
    }
  }
  Ok(Teardown(mount~, accept_loss~, json~))
}

///|
fn parse_render_units_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut out_dir = ""
  let mut mount = DEFAULT_MOUNT_PATH
  let mut size_gib = DEFAULT_MOUNT_SIZE_GIB
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--out" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag) {
              Err(e) => return Err(e)
              Ok(p) => {
                out_dir = p
                i = next_i
              }
            }
        }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--size-gib" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_positive_int64(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                size_gib = n
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="render-units"))
      _ => return Err(InvalidInput("unknown option for render-units: " + args[i]))
    }
  }
  if out_dir.length() == 0 {
    return Err(InvalidInput("render-units requires --out DIR"))
  }
  Ok(RenderUnits(out_dir~, mount~, size_gib~, json~))
}

///|
fn parse_link_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut target = ""
  let mut unlink = false
  let mut mount = DEFAULT_MOUNT_PATH
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--target" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag) {
              Err(e) => return Err(e)
              Ok(p) => {
                target = p
                i = next_i
              }
            }
        }
      "--unlink" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        unlink = true
        i = i + 1
      }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="link"))
      _ => return Err(InvalidInput("unknown option for link: " + args[i]))
    }
  }
  if target.length() == 0 {
    return Err(InvalidInput("link requires --target DIR"))
  }
  Ok(Link(target~, unlink~, mount~, json~))
}

///|
fn is_k15_command(args : Array[String]) -> Bool {
  if args.length() < 2 {
    return false
  }
  (args[0] == "context" && args[1] == "handoff") ||
  (args[0] == "kg" && args[1] == "settled") ||
  (args[0] == "k15" && args[1] == "migrate")
}

///|
fn parse_k15_args(args : Array[String]) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let action = args[1]
  let options : Map[String, String] = Map([])
  let mut i = 2
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    if flag == "--json" {
      match reject_unexpected_inline(inline_val, flag) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      i = i + 1
      continue
    }
    if flag == "--help" || flag == "-h" {
      return Ok(Help(topic=args[0]))
    }
    if !str_starts_with(flag, "--") {
      return Err(InvalidInput("expected a named K15 option"))
    }
    let name = flag[2:].to_owned()
    let allowed = match action {
      "handoff" => ["workspace", "input", "ruling-cursor", "page-budget"]
      "settled" => ["workspace", "tree-sha", "event-head"]
      _ => ["workspace", "input"]
    }
    // Check forbidden field names without emitting user-supplied names or values.
    if @ramdisk.check_no_secrets(name, "") is Err(_) {
      return Err(AuthorizationDenied("secret-bearing K15 option rejected"))
    }
    if !allowed.contains(name) || options.contains(name) {
      return Err(InvalidInput("unsupported or duplicate K15 option"))
    }
    let (value, next) = match next_flag_value(args, i, inline_val, flag) {
      Ok(value) => value
      Err(e) => return Err(e)
    }
    match @ramdisk.check_no_secrets(name, value) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    options[name] = value
    i = next
  }
  let workspace = match validate_workspace_id(options.get_or_default("workspace", "")) {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  if action == "settled" {
    let tree = options.get_or_default("tree-sha", "")
    let head = options.get_or_default("event-head", "")
    if tree.length() != 40 || head.length() == 0 {
      return Err(InvalidInput("kg settled requires full --tree-sha and --event-head"))
    }
    return Ok(KgSettled(workspace~, tree~, head~))
  }
  let input = options.get_or_default("input", "")
  if action == "migrate" {
    if input.length() == 0 {
      return Err(InvalidInput("k15 migrate requires --input FILE"))
    }
    return Ok(K15Migrate(workspace~, input~))
  }
  let raw_cursor = options.get_or_default("ruling-cursor", "0")
  let cursor = if raw_cursor == "0" { 0L } else {
    match parse_positive_int64(raw_cursor, "--ruling-cursor") {
      Ok(value) => value
      Err(e) => return Err(e)
    }
  }
  let budget = match parse_positive_int(options.get_or_default("page-budget", "8192"), "--page-budget") {
    Ok(value) => value
    Err(e) => return Err(e)
  }
  if budget > @ramdisk.DEFAULT_PACKET_TOKEN_LIMIT {
    return Err(CapacityExceeded("handoff page budget exceeds the packet cap"))
  }
  Ok(ContextHandoff(workspace~, input~, cursor~, budget~))
}

///|
fn parse_context_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(
      InvalidInput(
        "context requires a subcommand: pin, hydrate, recall, fence, or handoff",
      ),
    )
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="context"))
    "pin" => {
      let mut workspace = ""
      let mut record_id = ""
      let mut title = ""
      let mut body = ""
      let mut owner_ack = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(AuthorizationDenied("secret-bearing context pin option rejected"))
        }
        match flag {
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--record-id" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(rid) => {
                    record_id = rid
                    i = next_i
                  }
                }
            }
          "--title" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) => {
                match @ramdisk.check_no_secrets("title", v) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
                match validate_pin_title(v, flag) {
                  Err(e) => return Err(e)
                  Ok(t) => {
                    title = t
                    i = next_i
                  }
                }
              }
            }
          "--body" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) => {
                match @ramdisk.check_no_secrets("body", v) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
                match validate_pin_body(v, flag) {
                  Err(e) => return Err(e)
                  Ok(b) => {
                    body = b
                    i = next_i
                  }
                }
              }
            }
          "--owner-ack" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(tok) => {
                    owner_ack = tok
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="context"))
          _ => return Err(InvalidInput("unknown option for context pin"))
        }
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("context pin requires --workspace ID"))
      }
      if record_id.length() == 0 {
        return Err(InvalidInput("context pin requires --record-id RID"))
      }
      if title.length() == 0 {
        return Err(InvalidInput("context pin requires --title TEXT"))
      }
      if body.length() == 0 {
        return Err(InvalidInput("context pin requires --body TEXT"))
      }
      Ok(ContextPin(workspace~, record_id~, title~, body~, owner_ack~, json~))
    }
    "hydrate" => {
      let mut workspace = ""
      let mut mount = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing context hydrate option rejected"),
          )
        }
        match flag {
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--mount" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    mount = p
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="context"))
          _ => return Err(InvalidInput("unknown option for context hydrate"))
        }
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("context hydrate requires --workspace ID"))
      }
      Ok(ContextHydrate(workspace~, mount~, json~))
    }
    "recall" => {
      let mut workspace = ""
      let mut budget = @ramdisk.DEFAULT_PACKET_TOKEN_LIMIT
      let mut query = ""
      let mut issue_lease = false
      let mut session_id = ""
      let mut client_profile = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(AuthorizationDenied("secret-bearing recall option rejected"))
        }
        match flag {
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--budget" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    budget = n
                    i = next_i
                  }
                }
            }
          "--query" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) => {
                match @ramdisk.check_no_secrets("query", v) {
                  Ok(_) => ()
                  Err(e) => return Err(e)
                }
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(q) => {
                    query = q
                    i = next_i
                  }
                }
              }
            }
          "--issue-lease" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            issue_lease = true
            i = i + 1
          }
          "--session" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(sid) => {
                    session_id = sid
                    i = next_i
                  }
                }
            }
          "--client-profile" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_client_profile_arg(v) {
                  Err(e) => return Err(e)
                  Ok(prof) => {
                    client_profile = prof
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="context"))
          _ =>
            return Err(InvalidInput("unknown option for context recall"))
        }
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("context recall requires --workspace ID"))
      }
      if issue_lease && session_id.length() == 0 {
        return Err(InvalidInput("context recall --issue-lease requires --session SID"))
      }
      if !issue_lease && session_id.length() > 0 {
        return Err(InvalidInput("context recall --session requires --issue-lease"))
      }
      if !issue_lease && client_profile.length() > 0 {
        return Err(
          InvalidInput("context recall --client-profile requires --issue-lease"),
        )
      }
      Ok(
        ContextRecall(
          workspace~,
          budget~,
          query~,
          issue_lease~,
          session_id~,
          client_profile~,
          json~,
        ),
      )
    }
    "fence" => {
      let mut workspace = ""
      let mut session_id = ""
      let mut event : ContextFenceEvent? = None
      let mut checkpoint_path = ""
      let mut checkpoint_digest = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing context fence option rejected"),
          )
        }
        match flag {
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--session" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(sid) => {
                    session_id = sid
                    i = next_i
                  }
                }
            }
          "--event" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_context_fence_event(v) {
                  Err(e) => return Err(e)
                  Ok(ev) => {
                    event = Some(ev)
                    i = next_i
                  }
                }
            }
          "--checkpoint-path" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=false) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    checkpoint_path = p
                    i = next_i
                  }
                }
            }
          "--checkpoint-digest" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(d) => {
                    checkpoint_digest = d
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="context"))
          _ => return Err(InvalidInput("unknown option for context fence"))
        }
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("context fence requires --workspace ID"))
      }
      if session_id.length() == 0 {
        return Err(InvalidInput("context fence requires --session SID"))
      }
      if (checkpoint_path.length() > 0 && checkpoint_digest.length() == 0) ||
        (checkpoint_path.length() == 0 && checkpoint_digest.length() > 0) {
        return Err(
          InvalidInput(
            "context fence requires both --checkpoint-path FILE and --checkpoint-digest SHA together",
          ),
        )
      }
      match event {
        None =>
          Err(
            InvalidInput(
              "context fence requires --event {pre_compact,post_compact,disconnect,close}",
            ),
          )
        Some(ev) =>
          Ok(
            ContextFence(
              workspace~,
              session_id~,
              event=ev,
              checkpoint_path~,
              checkpoint_digest~,
              json~,
            ),
          )
      }
    }
    other =>
      Err(
        InvalidInput(
          "unknown context subcommand '" +
          other +
          "': expected pin, hydrate, recall, fence, or handoff",
        ),
      )
  }
}

///|
fn parse_kg_sync_cell_status(
  raw : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  match raw {
    "passed" | "completed" | "failed" | "blocked" | "running" | "skipped" =>
      Ok(raw)
    _ =>
      Err(
        InvalidInput(
          "invalid --status '" +
          raw +
          "': expected one of passed, completed, failed, blocked, running, skipped",
        ),
      )
  }
}

///|
fn parse_kg_sync_cell_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut workspace = ""
  let mut cell_id = ""
  let mut wave = "default"
  let mut status = "passed"
  let artifacts : Array[String] = []
  let receipts : Array[String] = []
  let mut timestamp_ms : Int64? = None
  let mut summary = ""
  let mut hydrate = false
  let mut mount = ""
  let mut state_dir = default_state_dir
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    if str_starts_with(flag, "--") &&
      @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
      return Err(
        AuthorizationDenied("secret-bearing sync option rejected"),
      )
    }
    match flag {
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(ws) => {
                workspace = ws
                i = next_i
              }
            }
        }
      "--cell-id" | "--cell" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(cid) => {
                cell_id = cid
                i = next_i
              }
            }
        }
      "--wave" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(w) => {
                wave = w
                i = next_i
              }
            }
        }
      "--status" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_kg_sync_cell_status(v) {
              Err(e) => return Err(e)
              Ok(s) => {
                status = s
                i = next_i
              }
            }
        }
      "--artifact" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=false) {
              Err(e) => return Err(e)
              Ok(p) => {
                match @ramdisk.check_no_secrets("artifact", p) {
                  Err(e) => return Err(e)
                  Ok(_) => ()
                }
                artifacts.push(p)
                i = next_i
              }
            }
        }
      "--receipt" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(r) => {
                match @ramdisk.check_no_secrets("receipt", r) {
                  Err(e) => return Err(e)
                  Ok(_) => ()
                }
                receipts.push(r)
                i = next_i
              }
            }
        }
      "--timestamp" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_non_negative_int64(v, flag) {
              Err(e) => return Err(e)
              Ok(ts) => {
                timestamp_ms = Some(ts)
                i = next_i
              }
            }
        }
      "--summary" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_token_str(v, flag) {
              Err(e) => return Err(e)
              Ok(s) => {
                match @ramdisk.check_no_secrets("summary", s) {
                  Err(e) => return Err(e)
                  Ok(_) => ()
                }
                summary = s
                i = next_i
              }
            }
        }
      "--hydrate" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        hydrate = true
        i = i + 1
      }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--state-dir" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                state_dir = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="sync"))
      _ => return Err(InvalidInput("unknown option for sync: " + args[i]))
    }
  }
  if workspace.length() == 0 {
    return Err(InvalidInput("sync requires --workspace ID"))
  }
  if cell_id.length() == 0 {
    return Err(InvalidInput("sync requires --cell-id ID"))
  }
  Ok(
    KgSyncCell(
      workspace~,
      cell_id~,
      wave~,
      status~,
      artifacts~,
      receipts~,
      timestamp_ms~,
      summary~,
      hydrate~,
      mount~,
      state_dir~,
      json~,
    ),
  )
}

///|
fn parse_kg_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(
      InvalidInput("kg requires a subcommand: query, ingest, sync-cell, or settled"),
    )
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="kg"))
    "sync-cell" => parse_kg_sync_cell_args(args, start + 1, default_state_dir~)
    "ingest" => {
      let mut workspace = ""
      let mut input = ""
      let mut hydrate = false
      let mut mount = ""
      let mut allow_empty_reset = false
      let mut owner_ack = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing kg ingest option rejected"),
          )
        }
        match flag {
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--input" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=false) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    input = p
                    i = next_i
                  }
                }
            }
          "--hydrate" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            hydrate = true
            i = i + 1
          }
          "--mount" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    mount = p
                    i = next_i
                  }
                }
            }
          "--allow-empty-reset" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            allow_empty_reset = true
            i = i + 1
          }
          "--owner-ack" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(tok) => {
                    owner_ack = tok
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="kg"))
          _ => return Err(InvalidInput("unknown option for kg ingest: " + args[i]))
        }
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("kg ingest requires --workspace ID"))
      }
      if input.length() == 0 {
        return Err(InvalidInput("kg ingest requires --input FILE"))
      }
      Ok(
        KgIngest(
          workspace~,
          input~,
          hydrate~,
          mount~,
          allow_empty_reset~,
          owner_ack~,
          json~,
        ),
      )
    }
    "query" => {
      let mut workspace = ""
      let mut kind : KgQueryKind? = None
      let mut node = ""
      let mut dst = ""
      let mut class_name = ""
      let mut relation = ""
      let mut hops = DEFAULT_KG_HOPS
      let mut limit = DEFAULT_KG_LIMIT
      let mut deadline_ms = DEFAULT_KG_DEADLINE_MS
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(ws) => {
                    workspace = ws
                    i = next_i
                  }
                }
            }
          "--kind" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_kg_query_kind(v) {
                  Err(e) => return Err(e)
                  Ok(k) => {
                    kind = Some(k)
                    i = next_i
                  }
                }
            }
          "--node" | "--src" | "--from" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(t) => {
                    node = t
                    i = next_i
                  }
                }
            }
          "--dst" | "--target" | "--to" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(t) => {
                    dst = t
                    i = next_i
                  }
                }
            }
          "--class" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(c) => {
                    class_name = c
                    i = next_i
                  }
                }
            }
          "--relation" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_token_str(v, flag) {
                  Err(e) => return Err(e)
                  Ok(r) => {
                    relation = r
                    i = next_i
                  }
                }
            }
          "--hops" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    if n.to_int64() > @ramdisk.DEFAULT_HOT_GRAPH_MAX_HOPS {
                      return Err(
                        InvalidInput(
                          "--hops exceeds hot graph cap (\{@ramdisk.DEFAULT_HOT_GRAPH_MAX_HOPS})",
                        ),
                      )
                    }
                    hops = n
                    i = next_i
                  }
                }
            }
          "--limit" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    if n > @ramdisk.DEFAULT_HOT_GRAPH_MAX_RESULTS {
                      return Err(
                        InvalidInput(
                          "--limit exceeds hot graph max results (\{@ramdisk.DEFAULT_HOT_GRAPH_MAX_RESULTS})",
                        ),
                      )
                    }
                    limit = n
                    i = next_i
                  }
                }
            }
          "--deadline-ms" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    if n > MAX_KG_DEADLINE_MS {
                      return Err(
                        InvalidInput(
                          "--deadline-ms exceeds maximum (\{MAX_KG_DEADLINE_MS} ms)",
                        ),
                      )
                    }
                    deadline_ms = n
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="kg"))
          _ => return Err(InvalidInput("unknown option for kg query: " + args[i]))
        }
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("kg query requires --workspace ID"))
      }
      match kind {
        None =>
          Err(
            InvalidInput(
              "kg query requires --kind {neighborhood,path,class,entities}",
            ),
          )
        Some(k) => {
          if k == Path && node.length() > 0 && dst.length() == 0 {
            return Err(InvalidInput("kg query --kind path requires --dst TARGET when --src is set"))
          }
          Ok(
            KgQuery(
              workspace~,
              kind=k,
              node~,
              dst~,
              class_name~,
              relation~,
              hops~,
              limit~,
              deadline_ms~,
              json~,
            ),
          )
        }
      }
    }
    other =>
      Err(
        InvalidInput(
          "unknown kg subcommand '" +
          other +
          "': expected query, ingest, sync-cell, or settled",
        ),
      )
  }
}

///|
fn parse_bench_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut chunks = DEFAULT_BENCH_CHUNKS
  let mut queries = DEFAULT_BENCH_QUERIES
  let mut mount = DEFAULT_MOUNT_PATH
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    match flag {
      "--chunks" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_positive_int(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                chunks = n
                i = next_i
              }
            }
        }
      "--queries" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match parse_positive_int(v, flag) {
              Err(e) => return Err(e)
              Ok(n) => {
                queries = n
                i = next_i
              }
            }
        }
      "--mount" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                mount = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="bench"))
      _ => return Err(InvalidInput("unknown option for bench: " + args[i]))
    }
  }
  Ok(Bench(chunks~, queries~, mount~, json~))
}

///|
fn parse_help_args(
  args : Array[String],
  start : Int,
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Ok(Help(topic=""))
  }
  if args.length() > start + 1 {
    return Err(InvalidInput("help accepts at most one topic argument"))
  }
  Ok(Help(topic=args[start]))
}

///|
fn validate_v030_id(
  raw : String,
  flag : String,
) -> Result[String, @ramdisk.DreamscapeError] {
  if raw.length() == 0 {
    return Err(InvalidInput(flag + " must not be empty"))
  }
  if raw.length() > 128 {
    return Err(InvalidInput(flag + " exceeds 128 characters"))
  }
  if raw == "." || raw == ".." {
    return Err(InvalidInput(flag + " must not be '.' or '..'"))
  }
  for c in raw.to_array() {
    if !is_safe_id_char(c) {
      return Err(InvalidInput("invalid character in " + flag + ": '" + raw + "'"))
    }
  }
  if @ramdisk.tier_has_framing_break_chars(raw) {
    return Err(InvalidInput(flag + " contains forbidden framing characters"))
  }
  Ok(raw)
}

///|
fn parse_ca_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(InvalidInput("ca requires a subcommand: init or status"))
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="ca"))
    "init" => {
      let mut state_dir = default_state_dir
      let mut instance_id = ""
      let mut vault_locked = false
      let mut owner_principal = ""
      let mut vault_cmd = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(AuthorizationDenied("secret-bearing ca init option rejected"))
        }
        match flag {
          "--state-dir" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    state_dir = p
                    i = next_i
                  }
                }
            }
          "--instance-id" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) => {
                if !@pki.is_exact_lower_hex(v, 32) {
                  return Err(
                    InvalidInput(
                      "--instance-id must be 32 lowercase hex characters",
                    ),
                  )
                }
                instance_id = v
                i = next_i
              }
            }
          "--owner-principal" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_v030_id(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    owner_principal = p
                    i = next_i
                  }
                }
            }
          "--vault-cmd" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    vault_cmd = p
                    i = next_i
                  }
                }
            }
          "--vault-locked" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            vault_locked = true
            i = i + 1
          }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="ca"))
          _ => return Err(InvalidInput("unknown option for ca init: " + args[i]))
        }
      }
      if state_dir.length() == 0 {
        return Err(InvalidInput("ca init requires --state-dir DIR"))
      }
      Ok(
        CaInit(
          state_dir~,
          instance_id~,
          vault_locked~,
          owner_principal~,
          vault_cmd~,
          json~,
        ),
      )
    }
    "status" => {
      let mut state_dir = default_state_dir
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        match flag {
          "--state-dir" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    state_dir = p
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="ca"))
          _ =>
            return Err(InvalidInput("unknown option for ca status: " + args[i]))
        }
      }
      if state_dir.length() == 0 {
        return Err(InvalidInput("ca status requires --state-dir DIR"))
      }
      Ok(CaStatus(state_dir~, json~))
    }
    sub => Err(InvalidInput("unknown ca subcommand '" + sub + "'; expected init or status"))
  }
}

///|
fn parse_tenant_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(InvalidInput("tenant requires a subcommand: bootstrap"))
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="tenant"))
    "bootstrap" => {
      let mut state_dir = default_state_dir
      let mut tenant = ""
      let mut workspace = ""
      let mut mount = ""
      let mut ssd_only = false
      let mut vault_cmd = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing tenant bootstrap option rejected"),
          )
        }
        match flag {
          "--state-dir" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    state_dir = p
                    i = next_i
                  }
                }
            }
          "--tenant" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_v030_id(v, flag) {
                  Err(e) => return Err(e)
                  Ok(t) => {
                    tenant = t
                    i = next_i
                  }
                }
            }
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(w) => {
                    workspace = w
                    i = next_i
                  }
                }
            }
          "--mount" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    mount = p
                    i = next_i
                  }
                }
            }
          "--vault-cmd" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    vault_cmd = p
                    i = next_i
                  }
                }
            }
          "--ssd-only" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            ssd_only = true
            i = i + 1
          }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="tenant"))
          _ =>
            return Err(
              InvalidInput("unknown option for tenant bootstrap: " + args[i]),
            )
        }
      }
      if state_dir.length() == 0 {
        return Err(InvalidInput("tenant bootstrap requires --state-dir DIR"))
      }
      if tenant.length() == 0 {
        return Err(InvalidInput("tenant bootstrap requires --tenant T"))
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("tenant bootstrap requires --workspace W"))
      }
      Ok(
        TenantBootstrap(
          state_dir~,
          tenant~,
          workspace~,
          mount~,
          ssd_only~,
          vault_cmd~,
          json~,
        ),
      )
    }
    sub => Err(InvalidInput("unknown tenant subcommand '" + sub + "'; expected bootstrap"))
  }
}

///|
fn parse_enroll_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut state_dir = default_state_dir
  let mut tenant = ""
  let mut workspace = ""
  let mut session = ""
  let mut role = "reader"
  let mut vault_cmd = ""
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    if str_starts_with(flag, "--") &&
      @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
      return Err(AuthorizationDenied("secret-bearing enroll option rejected"))
    }
    match flag {
      "--state-dir" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                state_dir = p
                i = next_i
              }
            }
        }
      "--tenant" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(t) => {
                tenant = t
                i = next_i
              }
            }
        }
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(w) => {
                workspace = w
                i = next_i
              }
            }
        }
      "--session" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(s) => {
                session = s
                i = next_i
              }
            }
        }
      "--role" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) => {
            if v != "reader" && v != "writer" {
              return Err(
                InvalidInput(
                  "--role must be 'reader' or 'writer', got '" + v + "'",
                ),
              )
            }
            role = v
            i = next_i
          }
        }
      "--vault-cmd" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                vault_cmd = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="enroll"))
      _ => return Err(InvalidInput("unknown option for enroll: " + args[i]))
    }
  }
  if state_dir.length() == 0 {
    return Err(InvalidInput("enroll requires --state-dir DIR"))
  }
  if tenant.length() == 0 {
    return Err(InvalidInput("enroll requires --tenant T"))
  }
  if workspace.length() == 0 {
    return Err(InvalidInput("enroll requires --workspace W"))
  }
  if session.length() == 0 {
    return Err(InvalidInput("enroll requires --session S"))
  }
  Ok(Enroll(state_dir~, tenant~, workspace~, session~, role~, vault_cmd~, json~))
}

///|
fn parse_seat_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(InvalidInput("seat requires a subcommand: issue-batch"))
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="seat"))
    "issue-batch" => {
      let mut state_dir = default_state_dir
      let mut tenant = ""
      let mut workspace = ""
      let mut seats = 6
      let mut vault_cmd = ""
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing seat issue-batch option rejected"),
          )
        }
        match flag {
          "--state-dir" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    state_dir = p
                    i = next_i
                  }
                }
            }
          "--tenant" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_v030_id(v, flag) {
                  Err(e) => return Err(e)
                  Ok(t) => {
                    tenant = t
                    i = next_i
                  }
                }
            }
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(w) => {
                    workspace = w
                    i = next_i
                  }
                }
            }
          "--seats" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    seats = n
                    i = next_i
                  }
                }
            }
          "--vault-cmd" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    vault_cmd = p
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="seat"))
          _ =>
            return Err(
              InvalidInput("unknown option for seat issue-batch: " + args[i]),
            )
        }
      }
      if state_dir.length() == 0 {
        return Err(InvalidInput("seat issue-batch requires --state-dir DIR"))
      }
      if tenant.length() == 0 {
        return Err(InvalidInput("seat issue-batch requires --tenant T"))
      }
      if workspace.length() == 0 {
        return Err(InvalidInput("seat issue-batch requires --workspace W"))
      }
      Ok(SeatIssueBatch(state_dir~, tenant~, workspace~, seats~, vault_cmd~, json~))
    }
    sub =>
      Err(InvalidInput("unknown seat subcommand '" + sub + "'; expected issue-batch"))
  }
}

///|
fn parse_renew_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut state_dir = default_state_dir
  let mut tenant = ""
  let mut workspace = ""
  let mut session = ""
  let mut vault_cmd = ""
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    if str_starts_with(flag, "--") &&
      @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
      return Err(AuthorizationDenied("secret-bearing renew option rejected"))
    }
    match flag {
      "--state-dir" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                state_dir = p
                i = next_i
              }
            }
        }
      "--tenant" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(t) => {
                tenant = t
                i = next_i
              }
            }
        }
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(w) => {
                workspace = w
                i = next_i
              }
            }
        }
      "--session" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(s) => {
                session = s
                i = next_i
              }
            }
        }
      "--vault-cmd" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                vault_cmd = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="renew"))
      _ => return Err(InvalidInput("unknown option for renew: " + args[i]))
    }
  }
  if state_dir.length() == 0 {
    return Err(InvalidInput("renew requires --state-dir DIR"))
  }
  if tenant.length() == 0 {
    return Err(InvalidInput("renew requires --tenant T"))
  }
  if workspace.length() == 0 {
    return Err(InvalidInput("renew requires --workspace W"))
  }
  if session.length() == 0 {
    return Err(InvalidInput("renew requires --session S"))
  }
  Ok(Renew(state_dir~, tenant~, workspace~, session~, vault_cmd~, json~))
}

///|
fn parse_transfer_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  let mut state_dir = default_state_dir
  let mut tenant = ""
  let mut workspace = ""
  let mut from_session = ""
  let mut to_session = ""
  let mut vault_cmd = ""
  let mut json = false
  let mut i = start
  while i < args.length() {
    let (flag, inline_val) = split_flag_eq(args[i])
    if str_starts_with(flag, "--") &&
      @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
      return Err(AuthorizationDenied("secret-bearing transfer option rejected"))
    }
    match flag {
      "--state-dir" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                state_dir = p
                i = next_i
              }
            }
        }
      "--tenant" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(t) => {
                tenant = t
                i = next_i
              }
            }
        }
      "--workspace" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_workspace_id(v) {
              Err(e) => return Err(e)
              Ok(w) => {
                workspace = w
                i = next_i
              }
            }
        }
      "--from" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(s) => {
                from_session = s
                i = next_i
              }
            }
        }
      "--to" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_v030_id(v, flag) {
              Err(e) => return Err(e)
              Ok(s) => {
                to_session = s
                i = next_i
              }
            }
        }
      "--vault-cmd" =>
        match next_flag_value(args, i, inline_val, flag) {
          Err(e) => return Err(e)
          Ok((v, next_i)) =>
            match validate_cli_path(v, flag, require_abs=true) {
              Err(e) => return Err(e)
              Ok(p) => {
                vault_cmd = p
                i = next_i
              }
            }
        }
      "--json" => {
        match reject_unexpected_inline(inline_val, flag) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        json = true
        i = i + 1
      }
      "--help" | "-h" => return Ok(Help(topic="transfer"))
      _ => return Err(InvalidInput("unknown option for transfer: " + args[i]))
    }
  }
  if state_dir.length() == 0 {
    return Err(InvalidInput("transfer requires --state-dir DIR"))
  }
  if tenant.length() == 0 {
    return Err(InvalidInput("transfer requires --tenant T"))
  }
  if workspace.length() == 0 {
    return Err(InvalidInput("transfer requires --workspace W"))
  }
  if from_session.length() == 0 {
    return Err(InvalidInput("transfer requires --from S1"))
  }
  if to_session.length() == 0 {
    return Err(InvalidInput("transfer requires --to S2"))
  }
  Ok(
    Transfer(
      state_dir~,
      tenant~,
      workspace~,
      from_session~,
      to_session~,
      vault_cmd~,
      json~,
    ),
  )
}

///|
fn parse_migrate_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(InvalidInput("migrate requires a subcommand: cutover"))
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="migrate"))
    "cutover" => {
      let mut state_dir = default_state_dir
      let mut owner_principal = ""
      let mut instance_id = ""
      let workspaces : Array[String] = []
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing migrate cutover option rejected"),
          )
        }
        match flag {
          "--state-dir" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    state_dir = p
                    i = next_i
                  }
                }
            }
          "--owner-principal" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_v030_id(v, flag) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    owner_principal = p
                    i = next_i
                  }
                }
            }
          "--instance-id" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) => {
                if !@pki.is_exact_lower_hex(v, 32) {
                  return Err(
                    InvalidInput(
                      "--instance-id must be 32 lowercase hex characters",
                    ),
                  )
                }
                instance_id = v
                i = next_i
              }
            }
          "--workspace" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_workspace_id(v) {
                  Err(e) => return Err(e)
                  Ok(w) => {
                    workspaces.push(w)
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="migrate"))
          _ =>
            return Err(
              InvalidInput("unknown option for migrate cutover: " + args[i]),
            )
        }
      }
      if state_dir.length() == 0 {
        return Err(InvalidInput("migrate cutover requires --state-dir DIR"))
      }
      Ok(
        MigrateCutover(
          state_dir~,
          owner_principal~,
          instance_id~,
          workspaces~,
          json~,
        ),
      )
    }
    sub =>
      Err(InvalidInput("unknown migrate subcommand '" + sub + "'; expected cutover"))
  }
}

///|
fn parse_daemon_args(
  args : Array[String],
  start : Int,
  default_state_dir? : String = "",
) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if start >= args.length() {
    return Err(InvalidInput("daemon requires a subcommand: serve"))
  }
  match args[start] {
    "--help" | "-h" | "help" => Ok(Help(topic="daemon"))
    "serve" => {
      let mut socket = ""
      let mut state_dir = default_state_dir
      let mut max_requests = -1
      let mut accept_timeout_ms = 5000
      let mut io_timeout_ms = 5000
      let mut json = false
      let mut i = start + 1
      while i < args.length() {
        let (flag, inline_val) = split_flag_eq(args[i])
        if str_starts_with(flag, "--") &&
          @ramdisk.check_no_secrets(flag[2:].to_owned(), "") is Err(_) {
          return Err(
            AuthorizationDenied("secret-bearing daemon serve option rejected"),
          )
        }
        match flag {
          "--socket" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    socket = p
                    i = next_i
                  }
                }
            }
          "--state-dir" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match validate_cli_path(v, flag, require_abs=true) {
                  Err(e) => return Err(e)
                  Ok(p) => {
                    state_dir = p
                    i = next_i
                  }
                }
            }
          "--max-requests" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_non_negative_int64(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    if n > 2147483647L {
                      return Err(InvalidInput("--max-requests overflow"))
                    }
                    max_requests = n.to_int()
                    i = next_i
                  }
                }
            }
          "--accept-timeout-ms" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    accept_timeout_ms = n
                    i = next_i
                  }
                }
            }
          "--io-timeout-ms" =>
            match next_flag_value(args, i, inline_val, flag) {
              Err(e) => return Err(e)
              Ok((v, next_i)) =>
                match parse_positive_int(v, flag) {
                  Err(e) => return Err(e)
                  Ok(n) => {
                    io_timeout_ms = n
                    i = next_i
                  }
                }
            }
          "--json" => {
            match reject_unexpected_inline(inline_val, flag) {
              Err(e) => return Err(e)
              Ok(_) => ()
            }
            json = true
            i = i + 1
          }
          "--help" | "-h" => return Ok(Help(topic="daemon"))
          _ =>
            return Err(
              InvalidInput("unknown option for daemon serve: " + args[i]),
            )
        }
      }
      if socket.length() == 0 {
        return Err(InvalidInput("daemon serve requires --socket PATH"))
      }
      if state_dir.length() == 0 {
        return Err(InvalidInput("daemon serve requires --state-dir DIR"))
      }
      Ok(
        DaemonServe(
          socket~,
          state_dir~,
          max_requests~,
          accept_timeout_ms~,
          io_timeout_ms~,
          json~,
        ),
      )
    }
    sub =>
      Err(InvalidInput("unknown daemon subcommand '" + sub + "'; expected serve"))
  }
}

///|
fn is_value_taking_non_state_dir_flag(flag : String) -> Bool {
  match flag {
    "--title"
    | "--body"
    | "--message"
    | "-m"
    | "--query"
    | "--summary"
    | "--owner-ack"
    | "--lease"
    | "--input"
    | "--origin"
    | "--dest"
    | "--repo"
    | "--worktree"
    | "--path"
    | "--out"
    | "--target"
    | "--mount"
    | "--socket"
    | "--vault-cmd"
    | "--checkpoint-path"
    | "--checkpoint-digest"
    | "--artifact"
    | "--receipt"
    | "--record-id"
    | "--session"
    | "--client-profile"
    | "--workspace"
    | "--tenant"
    | "--cell-id"
    | "--cell"
    | "--wave"
    | "--status"
    | "--timestamp"
    | "--instance-id"
    | "--owner-principal"
    | "--from"
    | "--to"
    | "--role"
    | "--delete-manifest"
    | "--branch"
    | "--name"
    | "--base"
    | "--node"
    | "--src"
    | "--dst"
    | "--class"
    | "--relation"
    | "--kind"
    | "--event"
    | "--tree-sha"
    | "--event-head" => true
    _ => false
  }
}

///|
/// Hoists global `--state-dir DIR` and `--state-dir=DIR` from any position
/// (before subcommands, between nested subcommand tokens, or after subcommand
/// arguments). Validates absolute path hygiene and rejects conflicting duplicates.
fn extract_global_state_dir(
  args : Array[String],
) -> Result[(String?, Array[String]), @ramdisk.DreamscapeError] {
  let cleaned : Array[String] = []
  let mut state_dir : String? = None
  let mut i = 0
  let mut after_double_dash = false
  while i < args.length() {
    let tok = args[i]
    if after_double_dash {
      cleaned.push(tok)
      i = i + 1
      continue
    }
    if tok == "--" {
      after_double_dash = true
      cleaned.push(tok)
      i = i + 1
      continue
    }
    let (flag, inline_val) = split_flag_eq(tok)
    if flag == "--state-dir" {
      let (v, next_i) = match next_flag_value(args, i, inline_val, flag) {
        Err(e) => return Err(e)
        Ok(pair) => pair
      }
      let p = match validate_cli_path(v, flag, require_abs=true) {
        Err(e) => return Err(e)
        Ok(valid) => valid
      }
      match state_dir {
        Some(existing) if existing != p =>
          return Err(
            InvalidInput(
              "conflicting duplicate --state-dir flags: '" +
              existing +
              "' vs '" +
              p +
              "'",
            ),
          )
        _ => state_dir = Some(p)
      }
      i = next_i
    } else {
      cleaned.push(tok)
      if inline_val is None &&
        is_value_taking_non_state_dir_flag(flag) &&
        i + 1 < args.length() {
        cleaned.push(args[i + 1])
        i = i + 2
      } else {
        i = i + 1
      }
    }
  }
  Ok((state_dir, cleaned))
}

///|
/// Parses Dreamscape CLI arguments (excluding `argv[0]`).
fn parse_cli_args(args : Array[String]) -> Result[CliCommand, @ramdisk.DreamscapeError] {
  if args.length() == 0 {
    return Ok(Help(topic=""))
  }
  let (hoisted_state_dir, cleaned) = match extract_global_state_dir(args) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  let default_state_dir = hoisted_state_dir.unwrap_or("")
  if cleaned.length() == 0 {
    return Ok(Help(topic=""))
  }
  if is_k15_command(cleaned) {
    return parse_k15_args(cleaned)
  }
  match cleaned[0] {
    "k15" if cleaned.length() == 1 || cleaned[1] == "--help" => Ok(Help(topic="k15"))
    "status" => parse_status_args(cleaned, 1)
    "setup" => parse_setup_args(cleaned, 1)
    "resize" => parse_resize_args(cleaned, 1)
    "stage" => parse_stage_args(cleaned, 1)
    "diff" => parse_diff_args(cleaned, 1)
    "flush" => parse_flush_args(cleaned, 1)
    "worktree" => parse_worktree_args(cleaned, 1)
    "checkpoint" => parse_checkpoint_args(cleaned, 1)
    "purge" => parse_purge_args(cleaned, 1)
    "teardown" => parse_teardown_args(cleaned, 1)
    "render-units" => parse_render_units_args(cleaned, 1)
    "link" => parse_link_args(cleaned, 1)
    "context" => parse_context_args(cleaned, 1)
    "kg" => parse_kg_args(cleaned, 1, default_state_dir~)
    "sync" => parse_kg_sync_cell_args(cleaned, 1, default_state_dir~)
    "bench" => parse_bench_args(cleaned, 1)
    "ca" => parse_ca_args(cleaned, 1, default_state_dir~)
    "tenant" => parse_tenant_args(cleaned, 1, default_state_dir~)
    "enroll" => parse_enroll_args(cleaned, 1, default_state_dir~)
    "seat" => parse_seat_args(cleaned, 1, default_state_dir~)
    "renew" => parse_renew_args(cleaned, 1, default_state_dir~)
    "transfer" => parse_transfer_args(cleaned, 1, default_state_dir~)
    "migrate" => parse_migrate_args(cleaned, 1, default_state_dir~)
    "daemon" => parse_daemon_args(cleaned, 1, default_state_dir~)
    "help" | "--help" | "-h" => parse_help_args(cleaned, 1)
    cmd =>
      Err(
        InvalidInput(
          "unknown command '" + cmd + "'. Run 'dreamscape help' for usage.",
        ),
      )
  }
}
