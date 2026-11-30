///|
/// Managed CLI Adapters, Capability Descriptors, Lifecycle Event Normalization,
/// and `herdr` Session Binding & Disconnect Reconciliation (`SRC-028`, `SRC-036`).

// ============================================================================
// Adapter Kinds & Capability Descriptors (`SRC-028`, `SRC-036`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum AdapterKind {
  ClaudeCode
  CodexCli
  AntigravityCli
  Herdr
}

///|
pub fn AdapterKind::label(self : AdapterKind) -> String {
  match self {
    ClaudeCode => "claude_code"
    CodexCli => "codex_cli"
    AntigravityCli => "antigravity_cli"
    Herdr => "herdr"
  }
}

///|
pub fn AdapterKind::from_str(raw : String) -> AdapterKind? {
  let norm = broker_ascii_lower(broker_trim_ws(raw))
  match norm {
    "claude" | "claude_code" | "claude-code" => Some(ClaudeCode)
    "codex" | "codex_cli" | "codex-cli" => Some(CodexCli)
    "agy" | "antigravity" | "antigravity_cli" | "antigravity-cli" =>
      Some(AntigravityCli)
    "herdr" => Some(Herdr)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AdapterCapabilities {
  adapter_kind : AdapterKind
  adapter_name : String
  governs_prompt_dispatch : Bool
  governs_tool_dispatch : Bool
  has_unmanaged_tool_surface : Bool
  observes_session_start : Bool
  has_pre_compact_boundary : Bool
  pre_compact_can_veto : Bool
  observes_post_compact : Bool
  observes_stop : Bool
  observes_session_close : Bool
  has_compensating_broker_boundary : Bool
  trusted_launch_identity : Bool
  supported_native_events : Array[String]
}

///|
/// Unknown client profile descriptor (`Sol High #1`):
/// Never defaults to Claude capabilities when reconnect profile is unspecified;
/// evaluates explicitly to `EnforcementMode::Advisory(["unknown_client_profile"])`.
pub fn unknown_client_profile_capabilities(
  adapter_kind? : AdapterKind = AdapterKind::Herdr,
) -> AdapterCapabilities {
  {
    adapter_kind,
    adapter_name: "unknown_client_profile",
    governs_prompt_dispatch: false,
    governs_tool_dispatch: false,
    has_unmanaged_tool_surface: true,
    observes_session_start: false,
    has_pre_compact_boundary: false,
    pre_compact_can_veto: false,
    observes_post_compact: false,
    observes_stop: false,
    observes_session_close: false,
    has_compensating_broker_boundary: false,
    trusted_launch_identity: false,
    supported_native_events: [],
  }
}

///|
/// Evaluates `EnforcementMode` from declared adapter capabilities (`SRC-028`, `SRC-036`).
/// Reports exact unavailable guarantees in `Advisory(missing)` when coverage is incomplete.
pub fn evaluate_enforcement_mode(caps : AdapterCapabilities) -> EnforcementMode {
  if caps.adapter_name == "unknown_client_profile" {
    return EnforcementMode::Advisory(["unknown_client_profile"])
  }
  let missing : Array[String] = []
  if !caps.trusted_launch_identity {
    missing.push("unauthenticated_launch_identity")
  }
  if !caps.governs_prompt_dispatch {
    missing.push("unmediated_prompt_dispatch")
  }
  if !caps.governs_tool_dispatch {
    missing.push("unmediated_tool_dispatch")
  }
  if caps.has_unmanaged_tool_surface && !caps.has_compensating_broker_boundary {
    missing.push("unmanaged_hosted_or_background_tools")
  }
  if !caps.observes_session_start {
    missing.push("missing_session_start_lifecycle")
  }
  if !caps.has_pre_compact_boundary && !caps.has_compensating_broker_boundary {
    missing.push("missing_pre_compact_boundary")
  }
  if missing.length() == 0 {
    EnforcementMode::Enforced
  } else {
    EnforcementMode::Advisory(missing)
  }
}

///|
/// Claude Code capability descriptor (`research-synthesis.md` Section 4):
/// `SessionStart`, `PreCompact` (can block/veto), `PostCompact`, `UserPromptSubmit` (can block),
/// `PreToolUse` (can deny), `Stop`.
pub fn claude_code_capabilities(
  trusted_launch? : Bool = true,
) -> AdapterCapabilities {
  {
    adapter_kind: AdapterKind::ClaudeCode,
    adapter_name: "Claude Code",
    governs_prompt_dispatch: true,
    governs_tool_dispatch: true,
    has_unmanaged_tool_surface: false,
    observes_session_start: true,
    has_pre_compact_boundary: true,
    pre_compact_can_veto: true,
    observes_post_compact: true,
    observes_stop: true,
    observes_session_close: true,
    has_compensating_broker_boundary: false,
    trusted_launch_identity: trusted_launch,
    supported_native_events: [
      "SessionStart", "PreCompact", "PostCompact", "UserPromptSubmit", "PreToolUse",
      "Stop", "SessionClose",
    ],
  }
}

///|
/// Codex CLI capability descriptor (`research-synthesis.md` Section 4):
/// `PreCompact`, `PostCompact`, `SessionStart`, `UserPromptSubmit`, local `PreToolUse`.
/// Hosted tools and later input to an existing process require a compensating broker boundary
/// (`broker_covers_hosted_tools=true`) for `Enforced` mode.
pub fn codex_cli_capabilities(
  broker_covers_hosted_tools? : Bool = false,
  trusted_launch? : Bool = true,
) -> AdapterCapabilities {
  {
    adapter_kind: AdapterKind::CodexCli,
    adapter_name: "Codex CLI",
    governs_prompt_dispatch: true,
    governs_tool_dispatch: true,
    has_unmanaged_tool_surface: true,
    observes_session_start: true,
    has_pre_compact_boundary: true,
    pre_compact_can_veto: true,
    observes_post_compact: true,
    observes_stop: true,
    observes_session_close: true,
    has_compensating_broker_boundary: broker_covers_hosted_tools,
    trusted_launch_identity: trusted_launch,
    supported_native_events: [
      "PreCompact", "PostCompact", "SessionStart", "UserPromptSubmit", "PreToolUse",
      "Stop", "SessionClose",
    ],
  }
}

///|
/// Antigravity CLI capability descriptor (`research-synthesis.md` Section 4):
/// `SessionStart`, `PreInvocation` (can terminate), `PreToolUse` (can deny).
/// Stock hooks lack a native pre-compaction boundary and accurately report `Advisory`
/// (`missing_pre_compact_boundary`) unless paired with a compensating managed broker boundary.
pub fn antigravity_cli_capabilities(
  with_compensating_broker_boundary? : Bool = false,
  trusted_launch? : Bool = true,
) -> AdapterCapabilities {
  {
    adapter_kind: AdapterKind::AntigravityCli,
    adapter_name: "Antigravity CLI",
    governs_prompt_dispatch: true,
    governs_tool_dispatch: true,
    has_unmanaged_tool_surface: false,
    observes_session_start: true,
    has_pre_compact_boundary: false,
    pre_compact_can_veto: false,
    observes_post_compact: false,
    observes_stop: true,
    observes_session_close: true,
    has_compensating_broker_boundary: with_compensating_broker_boundary,
    trusted_launch_identity: trusted_launch,
    supported_native_events: [
      "SessionStart", "PreInvocation", "PreToolUse", "Stop", "SessionClose",
    ],
  }
}

///|
/// Wraps a managed CLI adapter under `herdr` supervision (`SRC-028`, `SRC-036`).
/// `herdr` supplies supervised launch and continuity telemetry while the broker owns admission.
/// A disconnected `herdr` socket strips trusted launch continuity immediately.
pub fn herdr_supervised_capabilities(
  wrapped : AdapterCapabilities,
  socket_connected : Bool,
  compensating_broker_boundary? : Bool = false,
) -> AdapterCapabilities {
  {
    adapter_kind: wrapped.adapter_kind,
    adapter_name: wrapped.adapter_name + "+herdr",
    governs_prompt_dispatch: wrapped.governs_prompt_dispatch,
    governs_tool_dispatch: wrapped.governs_tool_dispatch,
    has_unmanaged_tool_surface: wrapped.has_unmanaged_tool_surface,
    observes_session_start: wrapped.observes_session_start,
    has_pre_compact_boundary: wrapped.has_pre_compact_boundary,
    pre_compact_can_veto: wrapped.pre_compact_can_veto,
    observes_post_compact: wrapped.observes_post_compact,
    observes_stop: wrapped.observes_stop,
    observes_session_close: wrapped.observes_session_close,
    has_compensating_broker_boundary: wrapped.has_compensating_broker_boundary ||
    compensating_broker_boundary,
    trusted_launch_identity: wrapped.trusted_launch_identity && socket_connected,
    supported_native_events: broker_clone_strings(
      wrapped.supported_native_events,
    ),
  }
}

// ============================================================================
// Normalized Lifecycle Events & Vendor Parsers (`SRC-028`–`SRC-030`, `SRC-036`, `SRC-037`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum NormalizedEventKind {
  SessionStart(SessionStartReason)
  PreCompact
  PostCompact
  UserPromptSubmit
  PreToolUse
  Stop
  SessionClose
  AdapterDisconnect
  AdapterRestore
}

///|
#derive(Eq, Debug)
pub(all) struct NormalizedLifecycleEvent {
  adapter_kind : AdapterKind
  native_event_name : String
  kind : NormalizedEventKind
  event_id : String
  event_seq : Int64
  launch_id : String
  session_id : String
  workspace_id : String
  cell_id : String
  cycle_id : String?
  tool_name : String?
  scope : String?
  detail : String
}

///|
fn broker_validate_event_envelope(
  event_id : String,
  launch_id : String,
  session_id : String,
  workspace_id : String,
  cell_id : String,
) -> Result[Unit, DreamscapeError] {
  if event_id.length() == 0 {
    return Err(DreamscapeError::InvalidInput("event_id must be non-empty"))
  }
  if launch_id.length() == 0 {
    return Err(DreamscapeError::InvalidInput("launch_id must be non-empty"))
  }
  if session_id.length() == 0 {
    return Err(DreamscapeError::InvalidInput("session_id must be non-empty"))
  }
  if workspace_id.length() == 0 {
    return Err(DreamscapeError::InvalidInput("workspace_id must be non-empty"))
  }
  if cell_id.length() == 0 {
    return Err(DreamscapeError::InvalidInput("cell_id must be non-empty"))
  }
  Ok(())
}

///|
fn broker_opt_nonempty(s : String) -> String? {
  let trimmed = broker_trim_ws(s)
  if trimmed.length() == 0 {
    None
  } else {
    Some(trimmed)
  }
}

///|
fn broker_parse_start_reason(
  raw_reason : String,
) -> Result[SessionStartReason, DreamscapeError] {
  match SessionStartReason::from_str(raw_reason) {
    Some(r) => Ok(r)
    None =>
      Err(
        DreamscapeError::InvalidInput(
          "unsupported SessionStart reason: '" + raw_reason + "'",
        ),
      )
  }
}

///|
/// Normalizes a Claude Code hook event (`SessionStart`, `PreCompact`, `PostCompact`,
/// `UserPromptSubmit`, `PreToolUse`, `Stop`, `SessionClose`/`SessionEnd`).
pub fn parse_claude_code_event(
  native_event_name : String,
  event_id : String,
  launch_id : String,
  session_id : String,
  workspace_id : String,
  cell_id : String,
  event_seq? : Int64 = 0L,
  start_reason? : String = "startup",
  cycle_id? : String = "",
  tool_name? : String = "",
  scope? : String = "",
  detail? : String = "",
) -> Result[NormalizedLifecycleEvent, DreamscapeError] {
  match
    broker_validate_event_envelope(
      event_id, launch_id, session_id, workspace_id, cell_id,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ev_name = broker_trim_ws(native_event_name)
  let kind : NormalizedEventKind = match ev_name {
    "SessionStart" =>
      match broker_parse_start_reason(start_reason) {
        Ok(r) => NormalizedEventKind::SessionStart(r)
        Err(e) => return Err(e)
      }
    "PreCompact" => NormalizedEventKind::PreCompact
    "PostCompact" => NormalizedEventKind::PostCompact
    "UserPromptSubmit" => NormalizedEventKind::UserPromptSubmit
    "PreToolUse" => NormalizedEventKind::PreToolUse
    "Stop" => NormalizedEventKind::Stop
    "SessionClose" | "SessionEnd" => NormalizedEventKind::SessionClose
    _ =>
      return Err(
        DreamscapeError::UnsupportedOperation(
          "unsupported Claude Code hook event: " + ev_name,
        ),
      )
  }
  Ok({
    adapter_kind: AdapterKind::ClaudeCode,
    native_event_name: ev_name,
    kind,
    event_id,
    event_seq,
    launch_id,
    session_id,
    workspace_id,
    cell_id,
    cycle_id: broker_opt_nonempty(cycle_id),
    tool_name: broker_opt_nonempty(tool_name),
    scope: broker_opt_nonempty(scope),
    detail,
  })
}

///|
/// Normalizes a Codex CLI hook event (`PreCompact`, `PostCompact`, `SessionStart`,
/// `UserPromptSubmit`, `PreToolUse`, `Stop`/`TurnComplete`, `SessionClose`/`SessionEnd`).
pub fn parse_codex_cli_event(
  native_event_name : String,
  event_id : String,
  launch_id : String,
  session_id : String,
  workspace_id : String,
  cell_id : String,
  event_seq? : Int64 = 0L,
  start_reason? : String = "startup",
  cycle_id? : String = "",
  tool_name? : String = "",
  scope? : String = "",
  detail? : String = "",
) -> Result[NormalizedLifecycleEvent, DreamscapeError] {
  match
    broker_validate_event_envelope(
      event_id, launch_id, session_id, workspace_id, cell_id,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ev_name = broker_trim_ws(native_event_name)
  let kind : NormalizedEventKind = match ev_name {
    "SessionStart" =>
      match broker_parse_start_reason(start_reason) {
        Ok(r) => NormalizedEventKind::SessionStart(r)
        Err(e) => return Err(e)
      }
    "PreCompact" => NormalizedEventKind::PreCompact
    "PostCompact" => NormalizedEventKind::PostCompact
    "UserPromptSubmit" => NormalizedEventKind::UserPromptSubmit
    "PreToolUse" => NormalizedEventKind::PreToolUse
    "Stop" | "TurnComplete" => NormalizedEventKind::Stop
    "SessionClose" | "SessionEnd" => NormalizedEventKind::SessionClose
    _ =>
      return Err(
        DreamscapeError::UnsupportedOperation(
          "unsupported Codex CLI hook event: " + ev_name,
        ),
      )
  }
  Ok({
    adapter_kind: AdapterKind::CodexCli,
    native_event_name: ev_name,
    kind,
    event_id,
    event_seq,
    launch_id,
    session_id,
    workspace_id,
    cell_id,
    cycle_id: broker_opt_nonempty(cycle_id),
    tool_name: broker_opt_nonempty(tool_name),
    scope: broker_opt_nonempty(scope),
    detail,
  })
}

///|
/// Normalizes an Antigravity CLI hook event (`SessionStart`, `PreInvocation`, `PreToolUse`,
/// `Stop`/`PostInvocation`, `SessionClose`, and `ManagedPreCompact` only from a managed broker boundary).
/// Rejects native `PreCompact` explicitly because stock Antigravity CLI lacks a native pre-compaction hook.
pub fn parse_antigravity_cli_event(
  native_event_name : String,
  event_id : String,
  launch_id : String,
  session_id : String,
  workspace_id : String,
  cell_id : String,
  event_seq? : Int64 = 0L,
  start_reason? : String = "startup",
  cycle_id? : String = "",
  tool_name? : String = "",
  scope? : String = "",
  detail? : String = "",
) -> Result[NormalizedLifecycleEvent, DreamscapeError] {
  match
    broker_validate_event_envelope(
      event_id, launch_id, session_id, workspace_id, cell_id,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ev_name = broker_trim_ws(native_event_name)
  let kind : NormalizedEventKind = match ev_name {
    "SessionStart" =>
      match broker_parse_start_reason(start_reason) {
        Ok(r) => NormalizedEventKind::SessionStart(r)
        Err(e) => return Err(e)
      }
    "PreInvocation" => NormalizedEventKind::UserPromptSubmit
    "PreToolUse" => NormalizedEventKind::PreToolUse
    "Stop" | "PostInvocation" => NormalizedEventKind::Stop
    "SessionClose" | "SessionEnd" => NormalizedEventKind::SessionClose
    "ManagedPreCompact" => NormalizedEventKind::PreCompact
    "PreCompact" =>
      return Err(
        DreamscapeError::UnsupportedOperation(
          "antigravity_cli lacks a native PreCompact hook; require ManagedPreCompact via compensating broker boundary or run in Advisory mode",
        ),
      )
    _ =>
      return Err(
        DreamscapeError::UnsupportedOperation(
          "unsupported Antigravity CLI hook event: " + ev_name,
        ),
      )
  }
  Ok({
    adapter_kind: AdapterKind::AntigravityCli,
    native_event_name: ev_name,
    kind,
    event_id,
    event_seq,
    launch_id,
    session_id,
    workspace_id,
    cell_id,
    cycle_id: broker_opt_nonempty(cycle_id),
    tool_name: broker_opt_nonempty(tool_name),
    scope: broker_opt_nonempty(scope),
    detail,
  })
}

///|
/// Normalizes a `herdr` socket/session lifecycle event (`session.started`, `session.restored`,
/// `session.disconnected`, `socket.closed`, `session.closed`, `pane.exited`).
pub fn parse_herdr_event(
  native_event_name : String,
  event_id : String,
  launch_id : String,
  session_id : String,
  workspace_id : String,
  cell_id : String,
  event_seq? : Int64 = 0L,
  start_reason? : String = "startup",
  detail? : String = "",
) -> Result[NormalizedLifecycleEvent, DreamscapeError] {
  match
    broker_validate_event_envelope(
      event_id, launch_id, session_id, workspace_id, cell_id,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ev_name = broker_trim_ws(native_event_name)
  let kind : NormalizedEventKind = match ev_name {
    "session.started" | "session.bound" =>
      match broker_parse_start_reason(start_reason) {
        Ok(r) => NormalizedEventKind::SessionStart(r)
        Err(e) => return Err(e)
      }
    "session.restored" | "socket.reconnected" =>
      NormalizedEventKind::AdapterRestore
    "session.disconnected" | "socket.closed" =>
      NormalizedEventKind::AdapterDisconnect
    "session.closed" | "pane.exited" => NormalizedEventKind::SessionClose
    _ =>
      return Err(
        DreamscapeError::UnsupportedOperation(
          "unsupported herdr lifecycle event: " + ev_name,
        ),
      )
  }
  Ok({
    adapter_kind: AdapterKind::Herdr,
    native_event_name: ev_name,
    kind,
    event_id,
    event_seq,
    launch_id,
    session_id,
    workspace_id,
    cell_id,
    cycle_id: None,
    tool_name: None,
    scope: None,
    detail,
  })
}

///|
/// Unified parser routing by `AdapterKind`.
pub fn parse_adapter_event(
  adapter : AdapterKind,
  native_event_name : String,
  event_id : String,
  launch_id : String,
  session_id : String,
  workspace_id : String,
  cell_id : String,
  event_seq? : Int64 = 0L,
  start_reason? : String = "startup",
  cycle_id? : String = "",
  tool_name? : String = "",
  scope? : String = "",
  detail? : String = "",
) -> Result[NormalizedLifecycleEvent, DreamscapeError] {
  match adapter {
    AdapterKind::ClaudeCode =>
      parse_claude_code_event(
        native_event_name,
        event_id,
        launch_id,
        session_id,
        workspace_id,
        cell_id,
        event_seq~,
        start_reason~,
        cycle_id~,
        tool_name~,
        scope~,
        detail~,
      )
    AdapterKind::CodexCli =>
      parse_codex_cli_event(
        native_event_name,
        event_id,
        launch_id,
        session_id,
        workspace_id,
        cell_id,
        event_seq~,
        start_reason~,
        cycle_id~,
        tool_name~,
        scope~,
        detail~,
      )
    AdapterKind::AntigravityCli =>
      parse_antigravity_cli_event(
        native_event_name,
        event_id,
        launch_id,
        session_id,
        workspace_id,
        cell_id,
        event_seq~,
        start_reason~,
        cycle_id~,
        tool_name~,
        scope~,
        detail~,
      )
    AdapterKind::Herdr =>
      parse_herdr_event(
        native_event_name,
        event_id,
        launch_id,
        session_id,
        workspace_id,
        cell_id,
        event_seq~,
        start_reason~,
        detail~,
      )
  }
}

///|
fn broker_parse_i64_decimal(raw : String) -> Result[Int64, DreamscapeError] {
  let s = broker_trim_ws(raw)
  if s.length() == 0 {
    return Err(DreamscapeError::InvalidInput("empty integer field"))
  }
  let chars = s.to_array()
  let mut idx = 0
  let mut neg = false
  if chars[0] == '-' {
    neg = true
    idx = 1
  }
  if idx >= chars.length() {
    return Err(DreamscapeError::InvalidInput("invalid integer: " + s))
  }
  let mut acc : Int64 = 0L
  for i = idx; i < chars.length(); i = i + 1 {
    let c = chars[i]
    if c < '0' || c > '9' {
      return Err(DreamscapeError::InvalidInput("invalid integer: " + s))
    }
    let digit = (c.to_int() - '0'.to_int()).to_int64()
    acc = acc * 10L + digit
  }
  Ok(if neg { -acc } else { acc })
}

///|
fn broker_parse_json_string_at(
  chars : Array[Char],
  start : Int,
) -> Result[(String, Int), DreamscapeError] {
  let n = chars.length()
  if start >= n || chars[start] != '"' {
    return Err(DreamscapeError::InvalidInput("expected JSON string opening quote"))
  }
  let sb = StringBuilder()
  let mut i = start + 1
  while i < n {
    let c = chars[i]
    if c == '"' {
      return Ok((sb.to_string(), i + 1))
    }
    if c == '\\' {
      i = i + 1
      if i >= n {
        return Err(DreamscapeError::InvalidInput("unterminated JSON escape"))
      }
      let esc = chars[i]
      match esc {
        '"' => sb.write_char('"')
        '\\' => sb.write_char('\\')
        '/' => sb.write_char('/')
        'n' => sb.write_char('\n')
        'r' => sb.write_char('\r')
        't' => sb.write_char('\t')
        _ =>
          return Err(
            DreamscapeError::InvalidInput("unsupported JSON string escape"),
          )
      }
    } else {
      sb.write_char(c)
    }
    i = i + 1
  }
  Err(DreamscapeError::InvalidInput("unterminated JSON string"))
}

///|
fn broker_skip_json_ws(chars : Array[Char], start : Int) -> Int {
  let mut i = start
  let n = chars.length()
  while i < n && broker_is_ascii_ws(chars[i]) {
    i = i + 1
  }
  i
}

///|
/// Parses a flat JSON object (`{"key":"val","seq":12}`) into a string field map.
fn broker_parse_flat_json_obj(
  raw : String,
) -> Result[Map[String, String], DreamscapeError] {
  let chars = raw.to_array()
  let n = chars.length()
  let mut i = broker_skip_json_ws(chars, 0)
  if i >= n || chars[i] != '{' {
    return Err(DreamscapeError::InvalidInput("expected JSON object '{'"))
  }
  i = broker_skip_json_ws(chars, i + 1)
  let out : Map[String, String] = Map([])
  if i < n && chars[i] == '}' {
    return Ok(out)
  }
  while i < n {
    let (key, next_i) = match broker_parse_json_string_at(chars, i) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    i = broker_skip_json_ws(chars, next_i)
    if i >= n || chars[i] != ':' {
      return Err(DreamscapeError::InvalidInput("expected ':' in JSON object"))
    }
    i = broker_skip_json_ws(chars, i + 1)
    if i >= n {
      return Err(DreamscapeError::InvalidInput("unexpected end of JSON value"))
    }
    let (val, after_val) = if chars[i] == '"' {
      match broker_parse_json_string_at(chars, i) {
        Ok(pair) => pair
        Err(e) => return Err(e)
      }
    } else {
      let sb = StringBuilder()
      let mut j = i
      while j < n &&
        chars[j] != ',' &&
        chars[j] != '}' &&
        !broker_is_ascii_ws(chars[j]) {
        sb.write_char(chars[j])
        j = j + 1
      }
      if j == i {
        return Err(DreamscapeError::InvalidInput("empty JSON scalar value"))
      }
      (sb.to_string(), j)
    }
    out.set(key, val)
    i = broker_skip_json_ws(chars, after_val)
    if i < n && chars[i] == ',' {
      i = broker_skip_json_ws(chars, i + 1)
    } else if i < n && chars[i] == '}' {
      return Ok(out)
    } else {
      return Err(
        DreamscapeError::InvalidInput("expected ',' or '}' in JSON object"),
      )
    }
  }
  Err(DreamscapeError::InvalidInput("unterminated JSON object"))
}

///|
fn broker_map_get_or(m : Map[String, String], key : String, dflt : String) -> String {
  match m.get(key) {
    Some(v) => v
    None => dflt
  }
}

///|
/// Parses a flat JSON hook payload from Claude Code, Codex CLI, Antigravity CLI, or `herdr`.
pub fn parse_adapter_event_json(
  adapter : AdapterKind,
  raw_json : String,
) -> Result[NormalizedLifecycleEvent, DreamscapeError] {
  let fields = match broker_parse_flat_json_obj(raw_json) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let event_name = match fields.get("event") {
    Some(v) => v
    None => broker_map_get_or(fields, "hook_event_name", "")
  }
  let event_id = broker_map_get_or(fields, "event_id", "")
  let launch_id = broker_map_get_or(fields, "launch_id", "")
  let session_id = broker_map_get_or(fields, "session_id", "")
  let workspace_id = broker_map_get_or(fields, "workspace_id", "")
  let cell_id = broker_map_get_or(fields, "cell_id", "")
  let start_reason = broker_map_get_or(
    fields,
    "reason",
    broker_map_get_or(fields, "source", "startup"),
  )
  let cycle_id = broker_map_get_or(fields, "cycle_id", "")
  let tool_name = broker_map_get_or(fields, "tool_name", "")
  let scope = broker_map_get_or(fields, "scope", "")
  let detail = broker_map_get_or(fields, "detail", "")
  let event_seq = match fields.get("event_seq") {
    Some(seq_s) =>
      match broker_parse_i64_decimal(seq_s) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    None => 0L
  }
  parse_adapter_event(
    adapter,
    event_name,
    event_id,
    launch_id,
    session_id,
    workspace_id,
    cell_id,
    event_seq~,
    start_reason~,
    cycle_id~,
    tool_name~,
    scope~,
    detail~,
  )
}

// ============================================================================
// `herdr` Session Binding & Disconnect Reconciliation (`SRC-028`, `SRC-036`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct HerdrSessionBinding {
  herdr_session_id : String
  pane_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  broker_session_id : String
  wrapped_adapter : AdapterKind
  socket_path : String
  connected : Bool
  last_observed_seq : Int64
  restore_count : Int
}

///|
#derive(Eq, Debug)
pub(all) enum HerdrReconciliationAction {
  NoDrift
  FenceDisconnected(String)
  FenceAndRequireRecallOnRestore(String)
  RejectLaunchIdentityMismatch(String)
}

///|
/// Creates a validated `herdr` supervised session binding (`SRC-028`, `SRC-036`).
pub fn bind_herdr_session(
  herdr_session_id : String,
  pane_id : String,
  launch_id : String,
  workspace_id : String,
  cell_id : String,
  broker_session_id : String,
  wrapped_adapter : AdapterKind,
  socket_path : String,
) -> Result[HerdrSessionBinding, DreamscapeError] {
  if herdr_session_id.length() == 0 ||
    pane_id.length() == 0 ||
    launch_id.length() == 0 ||
    workspace_id.length() == 0 ||
    cell_id.length() == 0 ||
    broker_session_id.length() == 0 ||
    socket_path.length() == 0 {
    return Err(
      DreamscapeError::InvalidInput(
        "all herdr session binding identifiers and socket_path must be non-empty",
      ),
    )
  }
  if broker_has_shell_metachar(socket_path) {
    return Err(
      DreamscapeError::InvalidInput(
        "herdr socket_path contains forbidden control or shell characters",
      ),
    )
  }
  Ok({
    herdr_session_id,
    pane_id,
    launch_id,
    workspace_id,
    cell_id,
    broker_session_id,
    wrapped_adapter,
    socket_path,
    connected: true,
    last_observed_seq: 0L,
    restore_count: 0,
  })
}

///|
/// Reconciles `herdr` event stream continuity (`SRC-036`):
/// Detects launch identity mismatch, socket disconnect, restore after disconnect,
/// and sequence-number gaps indicating lost lifecycle events.
pub fn reconcile_herdr_continuity(
  binding : HerdrSessionBinding,
  observed_launch_id : String,
  observed_seq : Int64,
  socket_connected : Bool,
) -> (HerdrSessionBinding, HerdrReconciliationAction) {
  if !constant_time_eq_str(binding.launch_id, observed_launch_id) {
    let updated : HerdrSessionBinding = {
      herdr_session_id: binding.herdr_session_id,
      pane_id: binding.pane_id,
      launch_id: binding.launch_id,
      workspace_id: binding.workspace_id,
      cell_id: binding.cell_id,
      broker_session_id: binding.broker_session_id,
      wrapped_adapter: binding.wrapped_adapter,
      socket_path: binding.socket_path,
      connected: false,
      last_observed_seq: binding.last_observed_seq,
      restore_count: binding.restore_count,
    }
    return (
      updated,
      HerdrReconciliationAction::RejectLaunchIdentityMismatch(
        "herdr observed launch_id mismatch; fencing session",
      ),
    )
  }
  if !socket_connected {
    let updated : HerdrSessionBinding = {
      herdr_session_id: binding.herdr_session_id,
      pane_id: binding.pane_id,
      launch_id: binding.launch_id,
      workspace_id: binding.workspace_id,
      cell_id: binding.cell_id,
      broker_session_id: binding.broker_session_id,
      wrapped_adapter: binding.wrapped_adapter,
      socket_path: binding.socket_path,
      connected: false,
      last_observed_seq: binding.last_observed_seq,
      restore_count: binding.restore_count,
    }
    return (
      updated,
      HerdrReconciliationAction::FenceDisconnected(
        "herdr event socket disconnected",
      ),
    )
  }
  let had_disconnect = !binding.connected
  let has_seq_gap = observed_seq > binding.last_observed_seq + 1L
  let next_seq = if observed_seq > binding.last_observed_seq {
    observed_seq
  } else {
    binding.last_observed_seq
  }
  if had_disconnect || has_seq_gap {
    let cause = if had_disconnect {
      "herdr stream restored after disconnect; recall required"
    } else {
      "herdr sequence gap detected (expected <= " +
      (binding.last_observed_seq + 1L).to_string() +
      ", observed " +
      observed_seq.to_string() +
      "); fencing and requiring recall"
    }
    let updated : HerdrSessionBinding = {
      herdr_session_id: binding.herdr_session_id,
      pane_id: binding.pane_id,
      launch_id: binding.launch_id,
      workspace_id: binding.workspace_id,
      cell_id: binding.cell_id,
      broker_session_id: binding.broker_session_id,
      wrapped_adapter: binding.wrapped_adapter,
      socket_path: binding.socket_path,
      connected: true,
      last_observed_seq: next_seq,
      restore_count: binding.restore_count + 1,
    }
    return (
      updated,
      HerdrReconciliationAction::FenceAndRequireRecallOnRestore(cause),
    )
  }
  let updated : HerdrSessionBinding = {
    herdr_session_id: binding.herdr_session_id,
    pane_id: binding.pane_id,
    launch_id: binding.launch_id,
    workspace_id: binding.workspace_id,
    cell_id: binding.cell_id,
    broker_session_id: binding.broker_session_id,
    wrapped_adapter: binding.wrapped_adapter,
    socket_path: binding.socket_path,
    connected: true,
    last_observed_seq: next_seq,
    restore_count: binding.restore_count,
  }
  (updated, HerdrReconciliationAction::NoDrift)
}

///|
/// Applies a `HerdrReconciliationAction` to the `LeaseBroker` so disconnects, restores,
/// sequence gaps, or launch identity mismatches always fence protected dispatch (`SRC-036`)
/// and records the resulting `LifecycleFenceTransition` on `broker` (`Sol High #1`).
pub fn apply_herdr_reconciliation(
  broker : LeaseBroker,
  binding : HerdrSessionBinding,
  event_id : String,
  action : HerdrReconciliationAction,
  wrapped_caps : AdapterCapabilities,
) -> Result[String, RecallDenial] {
  let before = broker.session_state(binding.broker_session_id)
  let record_herdr_transition = fn(kind_label : String, admitted : Bool) -> Unit {
    match (before, broker.session_state(binding.broker_session_id)) {
      (Some(b), Some(a)) =>
        broker.record_lifecycle_transition(
          adapter_build_fence_transition(
            b,
            a,
            event_id,
            kind_label,
            false,
            "",
            admitted,
          ),
        )
      _ => ()
    }
  }
  match action {
    HerdrReconciliationAction::NoDrift => Ok("continuity_ok")
    HerdrReconciliationAction::FenceDisconnected(msg) =>
      match
        broker.handle_adapter_disconnect(
          binding.broker_session_id,
          event_id,
          reason=msg,
        ) {
        Ok(_) => {
          record_herdr_transition("herdr_fence_disconnected", true)
          Ok("fenced_disconnected")
        }
        Err(d) => Err(d)
      }
    HerdrReconciliationAction::RejectLaunchIdentityMismatch(msg) =>
      match
        broker.handle_adapter_disconnect(
          binding.broker_session_id,
          event_id,
          reason=msg,
        ) {
        Ok(_) => {
          record_herdr_transition("herdr_launch_identity_mismatch", true)
          Ok("fenced_launch_mismatch")
        }
        Err(d) => Err(d)
      }
    HerdrReconciliationAction::FenceAndRequireRecallOnRestore(msg) => {
      // First ensure prior epoch/lease is fenced, then reconnect without granting freshness.
      match
        broker.handle_adapter_disconnect(
          binding.broker_session_id,
          event_id + ":fence",
          reason=msg,
        ) {
        Err(d) => return Err(d)
        Ok(_) => ()
      }
      let next_caps = herdr_supervised_capabilities(wrapped_caps, true)
      match
        broker.handle_adapter_reconnect(
          binding.broker_session_id,
          event_id + ":restore",
          next_caps,
        ) {
        Ok(_) => {
          record_herdr_transition("herdr_fence_restore", true)
          Ok("fenced_restored_recall_required")
        }
        Err(d) => Err(d)
      }
    }
  }
}

// ============================================================================
// Durable Checkpoint Receipts & Lifecycle Fence Transitions (`Sol High #1`)
// ============================================================================

///|
/// Verifiable durable write receipt proving an fsynced SSD checkpoint exists for a specific
/// `(workspace_id, session_id, compaction_epoch, authority_generation, checkpoint_digest)` (`Sol High #1`).
/// A bare caller-supplied boolean flag (including `fsynced: true` alone) can NEVER substitute
/// for on-disk regular-file existence and real SHA-256 verification.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DurableCheckpointReceipt {
  workspace_id : String
  session_id : String
  compaction_epoch : Int64
  authority_generation : Int64
  checkpoint_digest : String
  durable_path : String
  fsynced : Bool
}

///|
/// Serializable record of a broker lifecycle/fence state transition produced by adapter dispatch
/// (`Sol High #1`). Callers/CLI persist this transition so adapter fences, epoch advances,
/// revocations, disconnects, and verified checkpoint digests never diverge from persisted dispatch state.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct LifecycleFenceTransition {
  session_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  event_id : String
  event_kind : String
  prev_compaction_epoch : Int64
  next_compaction_epoch : Int64
  prev_generation_seq : Int64
  next_generation_seq : Int64
  authority_view_rev : Int64
  current_turns : Int64
  current_tokens : Int64
  lease_revoked : Bool
  session_fenced : Bool
  fence_reason_code : String
  session_closed : Bool
  session_disconnected : Bool
  enforced_mode : Bool
  checkpoint_acknowledged : Bool
  checkpoint_digest : String
  outcome_admitted : Bool
}

///|
fn adapter_is_valid_digest_token(digest : String) -> Bool {
  if digest.length() != 64 {
    return false
  }
  for c in digest.to_array() {
    let code = c.to_int()
    let is_digit = code >= 48 && code <= 57
    let is_lower_hex = code >= 97 && code <= 102
    if !is_digit && !is_lower_hex {
      return false
    }
  }
  true
}

///|
/// Verifies a `DurableCheckpointReceipt` against the exact session workspace, session ID,
/// target compaction epoch, current workspace authority generation, AND real on-disk
/// checkpoint file durability (`Sol H1`):
///
/// Never trusts caller-supplied `fsynced: true`: rejects `fsynced == false`, AND opens
/// `receipt.durable_path` directly with `O_NOFOLLOW`, verifies regular file on a persistent
/// (non-tmpfs/non-ramfs) filesystem via `fstat` + `fstatfs`, reads exact bytes, performs real
/// `fsync(fd)` on both the file descriptor and its parent directory inside the verifier itself,
/// computes SHA-256 over the read bytes, and requires constant-time equality with
/// `receipt.checkpoint_digest`.
pub fn verify_durable_checkpoint_receipt(
  receipt : DurableCheckpointReceipt,
  expected_workspace_id : String,
  expected_session_id : String,
  expected_compaction_epoch : Int64,
  expected_authority_generation : Int64,
) -> Result[String, String] {
  if !receipt.fsynced {
    return Err("checkpoint_receipt_not_fsynced")
  }
  if receipt.workspace_id.length() == 0 ||
    receipt.workspace_id != expected_workspace_id {
    return Err("checkpoint_receipt_workspace_mismatch")
  }
  if receipt.session_id.length() == 0 ||
    receipt.session_id != expected_session_id {
    return Err("checkpoint_receipt_session_mismatch")
  }
  if receipt.compaction_epoch != expected_compaction_epoch {
    return Err("checkpoint_receipt_epoch_mismatch")
  }
  if receipt.authority_generation < 0L ||
    receipt.authority_generation != expected_authority_generation {
    return Err("checkpoint_receipt_generation_mismatch")
  }
  if receipt.durable_path.length() == 0 {
    return Err("checkpoint_receipt_missing_path")
  }
  if !adapter_is_valid_digest_token(receipt.checkpoint_digest) {
    return Err("checkpoint_receipt_invalid_digest")
  }
  let file_bytes = match
    read_and_fsync_checkpoint(receipt.durable_path, max_bytes=16_777_216) {
    Ok(bs) => bs
    Err(err_code) => return Err(err_code)
  }
  let computed_sha256 = bytes_to_hex(sha256_bytes(file_bytes))
  if !constant_time_eq_str(computed_sha256, receipt.checkpoint_digest) {
    return Err("checkpoint_receipt_digest_mismatch")
  }
  Ok(computed_sha256)
}

///|
fn adapter_event_kind_label(kind : NormalizedEventKind) -> String {
  match kind {
    PreCompact => "pre_compact"
    PostCompact => "post_compact"
    SessionStart(r) => "session_start:" + r.label()
    Stop => "stop"
    SessionClose => "session_close"
    AdapterDisconnect => "adapter_disconnect"
    AdapterRestore => "adapter_restore"
    UserPromptSubmit => "user_prompt_submit"
    PreToolUse => "pre_tool_use"
  }
}

///|
fn adapter_fence_reason_code(st : SessionState) -> String {
  match st.lifecycle_state {
    SessionLifecycleState::Fenced(r) => r.code()
    SessionLifecycleState::Closed => "SESSION_CLOSED"
    SessionLifecycleState::AwaitingRecall => "NO_ACTIVE_LEASE"
    SessionLifecycleState::Fresh => ""
  }
}

///|
fn adapter_build_fence_transition(
  before : SessionState,
  after : SessionState,
  event_id : String,
  event_kind : String,
  checkpoint_acknowledged : Bool,
  checkpoint_digest : String,
  outcome_admitted : Bool,
) -> LifecycleFenceTransition {
  let session_fenced = match after.lifecycle_state {
    SessionLifecycleState::Fresh => false
    _ => true
  }
  let lease_revoked = (before.has_active_lease && !after.has_active_lease) ||
    (!after.has_active_lease && session_fenced)
  let enforced_mode = match after.enforcement_mode {
    EnforcementMode::Enforced => true
    EnforcementMode::Advisory(_) => false
  }
  {
    session_id: after.session_id,
    launch_id: after.launch_id,
    workspace_id: after.workspace_id,
    cell_id: after.cell_id,
    event_id,
    event_kind,
    prev_compaction_epoch: before.compaction_epoch,
    next_compaction_epoch: after.compaction_epoch,
    prev_generation_seq: before.generation_seq,
    next_generation_seq: after.generation_seq,
    authority_view_rev: after.authority_view_rev,
    current_turns: after.current_turns,
    current_tokens: after.current_tokens,
    lease_revoked,
    session_fenced,
    fence_reason_code: adapter_fence_reason_code(after),
    session_closed: after.closed,
    session_disconnected: after.disconnected,
    enforced_mode,
    checkpoint_acknowledged,
    checkpoint_digest,
    outcome_admitted,
  }
}

// ============================================================================
// Normalized Lifecycle Dispatcher into LeaseBroker
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum LifecycleDispatchResult {
  PreCompactHandled(PreCompactOutcome)
  PostCompactHandled(PostCompactOutcome)
  SessionStartHandled(SessionStartOutcome)
  StopHandled(StopOutcome)
  SessionCloseHandled(SessionCloseOutcome)
  DisconnectHandled(DisconnectOutcome)
  RestoreHandled(ReconnectOutcome)
  PromptGateAdmitted(FreshnessCheckOk)
  ToolGateAdmitted(DispatchAuthorization)
}

///|
/// Pairs a `LifecycleDispatchResult` with its explicit `LifecycleFenceTransition` (`Sol High #1`).
#derive(Eq, Debug)
pub(all) struct LifecycleDispatchTracked {
  result : LifecycleDispatchResult
  transition : LifecycleFenceTransition
}

///|
/// Routes a normalized adapter lifecycle or gate event into `LeaseBroker` and returns BOTH
/// the dispatch outcome and an explicit `LifecycleFenceTransition` (`Sol High #1`):
/// - Checkpoint events (`PreCompact`, `Stop`, `SessionClose`) NEVER accept a bare boolean flag:
///   they require a verified `DurableCheckpointReceipt` (either directly via `checkpoint_receipt`
///   or returned by `checkpoint_commit`), validated against workspace, session, target epoch,
///   current workspace authority generation, durable path, digest, and `fsynced == true`.
/// - Every event (including fenced gate denials) records a `LifecycleFenceTransition` onto
///   `broker.recorded_lifecycle_transitions()` and invokes optional `persist_transition`, failing
///   closed if persistence returns an error so adapter fences never diverge from persisted state.
/// - `AdapterRestore` NEVER defaults an unspecified `reconnect_caps` profile to Claude capabilities:
///   unspecified profiles downgrade explicitly to `EnforcementMode::Advisory(["unknown_client_profile"])`.
/// - `UserPromptSubmit` and `PreToolUse` route actively through `LeaseBroker::admit_user_prompt` and
///   `LeaseBroker::admit_protected_tool_dispatch` (failing closed with `Err((denial, Some(tr)))`).
pub fn apply_normalized_event_tracked(
  broker : LeaseBroker,
  ev : NormalizedLifecycleEvent,
  checkpoint_receipt? : DurableCheckpointReceipt? = None,
  checkpoint_commit? : (() -> Result[DurableCheckpointReceipt, DreamscapeError])? = None,
  persist_transition? : ((LifecycleFenceTransition) -> Result[Unit, DreamscapeError])? = None,
  observed_token_delta? : Int64? = None,
  reconnect_caps? : AdapterCapabilities? = None,
  lease? : FreshnessLease? = None,
  prompt_scope? : String? = None,
  tool_name? : String = "",
  dispatch_id? : String = "",
  op_digest? : String = "",
  current_boottime_ms? : Int64? = None,
  current_turns? : Int64? = None,
  current_tokens? : Int64? = None,
  current_authority_rev? : Int64? = None,
  expected_generation_seq? : Int64? = None,
) -> Result[LifecycleDispatchTracked, (RecallDenial, LifecycleFenceTransition?)] {
  let before = match broker.session_state(ev.session_id) {
    None =>
      return Err(
        (
          broker_make_denial(
            RecallReason::SessionNotRegistered,
            "session not registered for lifecycle event: " + ev.session_id,
            recovery_available=false,
          ),
          None,
        ),
      )
    Some(st) => {
      if ev.launch_id != st.launch_id ||
        ev.workspace_id != st.workspace_id ||
        ev.cell_id != st.cell_id {
        return Err(
          (
            broker_make_denial(
              RecallReason::LeaseFieldMismatch("event_launch_identity"),
              "normalized lifecycle event launch/workspace/cell identity does not match registered session",
            ),
            None,
          ),
        )
      }
      st
    }
  }
  // Gate and restore events MUST have an explicit persistence handler wired before
  // admitting or consuming dispatch IDs (`Sol H1`).
  match ev.kind {
    NormalizedEventKind::UserPromptSubmit
    | NormalizedEventKind::PreToolUse
    | NormalizedEventKind::AdapterRestore =>
      if persist_transition is None {
        return Err(
          (
            broker_make_denial(
              RecallReason::CheckpointIncomplete(
                "lifecycle_transition_persistence_unwired",
              ),
              "adapter lifecycle fence persistence handler is required on production dispatch paths",
            ),
            None,
          ),
        )
      }
    _ => ()
  }

  let cid = match ev.cycle_id {
    Some(c) => c
    None => ""
  }
  let expected_auth_rev = match broker.workspace_authority_rev(before.workspace_id) {
    Some(rev) => rev
    None => before.authority_view_rev
  }
  // Resolve and verify an explicit DurableCheckpointReceipt; never accept bare booleans.
  let resolve_checkpoint_receipt = fn(
    target_epoch : Int64,
  ) -> (Bool, String, String) {
    let raw_res : Result[DurableCheckpointReceipt, String] = match
      checkpoint_commit {
      Some(commit_fn) =>
        match commit_fn() {
          Ok(receipt) => Ok(receipt)
          Err(e) => Err(e.message())
        }
      None =>
        match checkpoint_receipt {
          Some(receipt) => Ok(receipt)
          None => Err("durable_checkpoint_receipt_missing")
        }
    }
    match raw_res {
      Err(err_msg) => (false, err_msg, "")
      Ok(receipt) =>
        match
          verify_durable_checkpoint_receipt(
            receipt,
            before.workspace_id,
            before.session_id,
            target_epoch,
            expected_auth_rev,
          ) {
          Ok(digest) => (true, "", digest)
          Err(err_msg) => (false, err_msg, "")
        }
    }
  }

  let mut verified_checkpoint_ack = false
  let mut verified_checkpoint_digest = ""
  let dispatch_res : Result[LifecycleDispatchResult, RecallDenial] = match
    ev.kind {
    NormalizedEventKind::PreCompact => {
      let (target_epoch, _sat) = @proofs.advance_compaction_epoch(
        before.compaction_epoch,
        broker.config.max_compaction_epoch,
      )
      let (commit_ok, commit_err, commit_digest) = resolve_checkpoint_receipt(
        target_epoch,
      )
      match
        broker.handle_pre_compact(
          ev.session_id,
          ev.event_id,
          commit_ok,
          cycle_id=cid,
          event_seq=ev.event_seq,
          checkpoint_error=commit_err,
        ) {
        Ok(o) => {
          verified_checkpoint_ack = o.checkpoint_acknowledged
          if o.checkpoint_acknowledged {
            verified_checkpoint_digest = commit_digest
          }
          Ok(LifecycleDispatchResult::PreCompactHandled(o))
        }
        Err(d) => Err(d)
      }
    }
    NormalizedEventKind::PostCompact =>
      match
        broker.handle_post_compact(
          ev.session_id,
          ev.event_id,
          cycle_id=cid,
          event_seq=ev.event_seq,
        ) {
        Ok(o) => Ok(LifecycleDispatchResult::PostCompactHandled(o))
        Err(d) => Err(d)
      }
    NormalizedEventKind::SessionStart(reason) =>
      match
        broker.handle_session_start(
          ev.session_id,
          ev.event_id,
          reason,
          cycle_id=cid,
          event_seq=ev.event_seq,
        ) {
        Ok(o) => Ok(LifecycleDispatchResult::SessionStartHandled(o))
        Err(d) => Err(d)
      }
    NormalizedEventKind::Stop => {
      let (commit_ok, commit_err, commit_digest) = resolve_checkpoint_receipt(
        before.compaction_epoch,
      )
      let delta = match observed_token_delta {
        Some(d) => d
        None => 0L
      }
      match
        broker.handle_stop(
          ev.session_id,
          ev.event_id,
          commit_ok,
          observed_token_delta=delta,
          checkpoint_error=commit_err,
        ) {
        Ok(o) => {
          verified_checkpoint_ack = !o.checkpoint_incomplete
          if !o.checkpoint_incomplete {
            verified_checkpoint_digest = commit_digest
          }
          Ok(LifecycleDispatchResult::StopHandled(o))
        }
        Err(d) => Err(d)
      }
    }
    NormalizedEventKind::SessionClose => {
      let (commit_ok, commit_err, commit_digest) = resolve_checkpoint_receipt(
        before.compaction_epoch,
      )
      match
        broker.handle_session_close(
          ev.session_id,
          ev.event_id,
          commit_ok,
          checkpoint_error=commit_err,
        ) {
        Ok(o) => {
          let ack = match o.final_record.checkpoint_status {
            CheckpointStatus::Committed(_) => true
            _ => false
          }
          verified_checkpoint_ack = ack
          if ack {
            verified_checkpoint_digest = commit_digest
          }
          Ok(LifecycleDispatchResult::SessionCloseHandled(o))
        }
        Err(d) => Err(d)
      }
    }
    NormalizedEventKind::AdapterDisconnect =>
      match
        broker.handle_adapter_disconnect(
          ev.session_id,
          ev.event_id,
          reason=ev.detail,
        ) {
        Ok(o) => Ok(LifecycleDispatchResult::DisconnectHandled(o))
        Err(d) => Err(d)
      }
    NormalizedEventKind::AdapterRestore => {
      let caps = match reconnect_caps {
        Some(c) => c
        None => unknown_client_profile_capabilities(adapter_kind=ev.adapter_kind)
      }
      match broker.handle_adapter_reconnect(ev.session_id, ev.event_id, caps) {
        Ok(o) => Ok(LifecycleDispatchResult::RestoreHandled(o))
        Err(d) => Err(d)
      }
    }
    NormalizedEventKind::UserPromptSubmit =>
      match
        broker.admit_user_prompt(
          ev.session_id,
          lease,
          prompt_scope,
          current_boottime_ms,
          observed_token_delta,
          current_authority_rev,
        ) {
        PromptAdmission::Admitted(ok) =>
          Ok(LifecycleDispatchResult::PromptGateAdmitted(ok))
        PromptAdmission::Denied(denial) => Err(denial)
      }
    NormalizedEventKind::PreToolUse => {
      let eff_dispatch_id = if dispatch_id.length() > 0 {
        dispatch_id
      } else {
        ev.event_id
      }
      let eff_tool_name = if tool_name.length() > 0 {
        tool_name
      } else {
        ev.detail
      }
      match
        broker.admit_protected_tool_dispatch(
          eff_dispatch_id,
          op_digest,
          ev.session_id,
          eff_tool_name,
          lease,
          current_boottime_ms,
          current_turns,
          current_tokens,
          prompt_scope,
          current_authority_rev,
          expected_generation_seq~,
        ) {
        ToolDispatchAdmission::Admitted(auth) =>
          Ok(LifecycleDispatchResult::ToolGateAdmitted(auth))
        ToolDispatchAdmission::Denied(denial) => Err(denial)
      }
    }
  }

  let after = match broker.session_state(ev.session_id) {
    Some(st) => st
    None => before
  }
  let outcome_admitted = dispatch_res is Ok(_)
  let transition = adapter_build_fence_transition(
    before,
    after,
    ev.event_id,
    adapter_event_kind_label(ev.kind),
    verified_checkpoint_ack,
    verified_checkpoint_digest,
    outcome_admitted,
  )
  broker.record_lifecycle_transition(transition)

  match persist_transition {
    Some(sink) =>
      match sink(transition) {
        Ok(_) => ()
        Err(e) =>
          match dispatch_res {
            Ok(_) =>
              return Err(
                (
                  broker_make_denial(
                    RecallReason::CheckpointIncomplete(
                      "lifecycle_transition_persist_failed:" + e.message(),
                    ),
                    "failed to persist lifecycle fence transition: " +
                    e.message(),
                  ),
                  Some(transition),
                ),
              )
            Err(denial) => return Err((denial, Some(transition)))
          }
      }
    None =>
      // Production event paths MUST wire explicit fence persistence; fail closed (`Sol H1`).
      match dispatch_res {
        Ok(_) =>
          return Err(
            (
              broker_make_denial(
                RecallReason::CheckpointIncomplete(
                  "lifecycle_transition_persistence_unwired",
                ),
                "adapter lifecycle fence persistence handler is required; refusing unpersisted transition",
              ),
              Some(transition),
            ),
          )
        Err(denial) => return Err((denial, Some(transition)))
      }
  }

  match dispatch_res {
    Ok(result) => Ok({ result, transition })
    Err(denial) => Err((denial, Some(transition)))
  }
}

///|
/// Routes a normalized adapter lifecycle or gate event into `LeaseBroker` (`Sol High #1`),
/// recording the explicit `LifecycleFenceTransition` onto `broker` and verifying any
/// `DurableCheckpointReceipt` (never accepting bare boolean flags).
pub fn apply_normalized_event(
  broker : LeaseBroker,
  ev : NormalizedLifecycleEvent,
  checkpoint_receipt? : DurableCheckpointReceipt? = None,
  checkpoint_commit? : (() -> Result[DurableCheckpointReceipt, DreamscapeError])? = None,
  persist_transition? : ((LifecycleFenceTransition) -> Result[Unit, DreamscapeError])? = None,
  observed_token_delta? : Int64? = None,
  reconnect_caps? : AdapterCapabilities? = None,
  lease? : FreshnessLease? = None,
  prompt_scope? : String? = None,
  tool_name? : String = "",
  dispatch_id? : String = "",
  op_digest? : String = "",
  current_boottime_ms? : Int64? = None,
  current_turns? : Int64? = None,
  current_tokens? : Int64? = None,
  current_authority_rev? : Int64? = None,
  expected_generation_seq? : Int64? = None,
) -> Result[LifecycleDispatchResult, RecallDenial] {
  match
    apply_normalized_event_tracked(
      broker,
      ev,
      checkpoint_receipt~,
      checkpoint_commit~,
      persist_transition~,
      observed_token_delta~,
      reconnect_caps~,
      lease~,
      prompt_scope~,
      tool_name~,
      dispatch_id~,
      op_digest~,
      current_boottime_ms~,
      current_turns~,
      current_tokens~,
      current_authority_rev~,
      expected_generation_seq~,
    ) {
    Ok(tracked) => Ok(tracked.result)
    Err((denial, _)) => Err(denial)
  }
}
