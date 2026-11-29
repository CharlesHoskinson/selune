// MoonBit Agentic Platform — Thin Stateless MCP 2026-07-28 Core Library (Sec 17)
//
// Aligns with the official Model Context Protocol 2026-07-28 Stateless Specification:
// - Zero session state (`Mcp-Session-Id` retired; no mandatory initialize handshake)
// - Optional `server/discover` RPC
// - Required header-based routing (`MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name`, `traceparent`)
// - Exact July protocol error code `-32020` on HTTP header validation failure (SEP-2243)
// - Deterministic sorted `tools/list` with `ttlMs` and `cacheScope: "global"`
// - Poll-based `io.modelcontextprotocol/tasks` extension (`tasks/get`, `tasks/update`)

///|
pub const MCP_PROTOCOL_VERSION : String = "2026-07-28"

///|
pub const MCP_TASKS_EXTENSION : String = "io.modelcontextprotocol/tasks"

///|
pub const MCP_TOOLS_LIST_TTL_MS : Int = 300000

///|
pub const MCP_TOOLS_CACHE_SCOPE : String = "global"

///|
pub const MCP_ERR_HEADER_VALIDATION : Int = -32020

///|
pub const MCP_ERR_INVALID_PARAMS : Int = -32602

///|
#derive(Eq, Debug)
pub(all) enum McpRole {
  ReadOnly
  Publisher
}

///|
#derive(Eq, Debug)
pub(all) struct McpRepoGrant {
  repo : String
  role : McpRole
}

///|
#derive(Eq, Debug)
pub(all) struct McpPrincipal {
  id : String
  grants : Array[McpRepoGrant]
}

///|
#derive(Eq, Debug)
pub(all) enum McpArgType {
  ArgString
  ArgInt
  ArgBool
  ArgStringArray
  ArgObject
}

///|
#derive(Eq, Debug)
pub(all) enum McpArgValue {
  ValString(String)
  ValInt(Int)
  ValFloat(Double)
  ValBool(Bool)
  ValArray(Array[McpArgValue])
  ValObject
  ValNull
}

///|
#derive(Eq, Debug)
pub struct McpToolSpec {
  name : String
  cli_command : String
  description : String
  returns_poll_handle : Bool
  idempotent : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct McpHttpHeaders {
  protocol_version : String
  mcp_method : String
  mcp_name : String?
  traceparent : String?
}

///|
/// Deterministic, lexicographically sorted catalog of all 21 `agentic` MCP tools.
/// Deterministic order keeps upstream prompt caches warm across reconnects (SEP-2549).
pub fn tool_catalog() -> Array[McpToolSpec] {
  [
    {
      name: "agentic_commit",
      cli_command: "commit",
      description: "Commit a validated candidate with read-set check, semantic replay, and atomic tree CAS publication.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_context_build",
      cli_command: "context build",
      description: "Build a bounded Draft 2020-12 moonbit-context-pack/1 with unified redaction and total token budget.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_context_expand",
      cli_command: "context expand",
      description: "Expand selected pack-scoped handles with unified redaction within the total token budget.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_dependents",
      cli_command: "dependents",
      description: "Traverse incoming CALLS/DEPENDS_ON dependents of a LogicalDefId.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_deps",
      cli_command: "deps",
      description: "Traverse outgoing CALLS/DEPENDS_ON dependencies of a LogicalDefId.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_evidence",
      cli_command: "evidence",
      description: "Retrieve immutable moonbit-evidence/1 records for a candidate, closure, revision, or definition.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_export_ogs",
      cli_command: "export-ogs",
      description: "Export Open Graph Schema 1.1.0 document from the fact store.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_export_scip",
      cli_command: "export-scip",
      description: "Export SCIP code-intelligence index (JSON and optional protobuf).",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_find",
      cli_command: "find",
      description: "Find semantic definitions by name, type signature, package, or kind.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_impact",
      cli_command: "impact",
      description: "Compute transitive blast radius, affected packages, and affected non-held-out tests.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_lock",
      cli_command: "lock",
      description: "Verify pinned toolchain.lock and return canonical ToolchainDigest.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_metrics",
      cli_command: "metrics",
      description: "Return Sec 18 fleet economics metrics and OpenTelemetry trace statistics.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_propose",
      cli_command: "propose",
      description: "Apply a typed EditPlan in an isolated worktree and return an idempotent candidate ID.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_publish",
      cli_command: "publish",
      description: "Materialize exact revision tree, extract facts, persist Draft 2020-12 shards & manifest.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_revert",
      cli_command: "revert",
      description: "Materialize inverse revert tree candidate; records supersession only after landing.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_status",
      cli_command: "status",
      description: "Statelessly poll a validation handle for state, integrity gate, and immutable evidence.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_validate",
      cli_command: "validate",
      description: "Run hermetic bwrap sandboxed check/test + integrity gate and return a stateless polling handle.",
      returns_poll_handle: true,
      idempotent: true,
    },
    {
      name: "agentic_wiki_index",
      cli_command: "wiki index",
      description: "Read-only catalog of llm-wiki/wiki/index.md pages, section counts, and SIM summary via pure-MoonBit wiki-tool (fail-open, off commit path).",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_wiki_lint",
      cli_command: "wiki lint",
      description: "Read-only structural lint check of llm-wiki/ via pure-MoonBit wiki-tool lint --json inside the allowlisted repo root.",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_wiki_query",
      cli_command: "wiki query",
      description: "Deterministic token-bounded index-first search over llm-wiki/ and SIM.md via pure-MoonBit wiki-tool query --json with [[wikilink]] citations (fail-open).",
      returns_poll_handle: false,
      idempotent: true,
    },
    {
      name: "agentic_wiki_sim_show",
      cli_command: "wiki sim show",
      description: "Read-only full-record SIM memory reader via pure-MoonBit wiki-tool sim show --all --json (or by id; untruncated, fail-open, off commit path).",
      returns_poll_handle: false,
      idempotent: true,
    },
  ]
}

///|
pub fn find_tool(name : String) -> McpToolSpec? {
  let tools = tool_catalog()
  for i = 0; i < tools.length(); i = i + 1 {
    if tools[i].name == name {
      return Some(tools[i])
    }
  }
  None
}

///|
fn lex_lt(a : String, b : String) -> Bool {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < n; i = i + 1 {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return ca < cb
    }
  }
  a.length() < b.length()
}

///|
/// Verify deterministic lexicographical order of `tools/list` (SEP-2549 cache stability).
pub fn is_catalog_sorted() -> Bool {
  let tools = tool_catalog()
  for i = 1; i < tools.length(); i = i + 1 {
    if !lex_lt(tools[i - 1].name, tools[i].name) {
      return false
    }
  }
  true
}

///|
/// Return true when `ver` is an accepted MCP protocol version for stateless HTTP or discovery.
pub fn is_supported_protocol_version(ver : String) -> Bool {
  ver == MCP_PROTOCOL_VERSION ||
  ver == "2025-11-25" ||
  ver == "2025-06-18" ||
  ver == "2025-03-26"
}

///|
/// Strictly validate required MCP 2026-07-28 HTTP routing & version headers (SEP-2243).
pub fn validate_http_headers(
  headers : McpHttpHeaders,
  body_method : String,
  body_tool_name : String?,
) -> Result[Unit, String] {
  if headers.protocol_version.length() == 0 {
    return Err("missing_protocol_version_header")
  }
  if !is_supported_protocol_version(headers.protocol_version) {
    return Err("unsupported_protocol_version:" + headers.protocol_version)
  }
  if headers.mcp_method.length() == 0 {
    return Err("missing_mcp_method_header")
  }
  if headers.mcp_method != body_method {
    return Err("mcp_method_header_mismatch")
  }
  if body_method == "tools/call" {
    match headers.mcp_name {
      None => return Err("missing_mcp_name_header")
      Some(hn) =>
        if hn.length() == 0 {
          return Err("missing_mcp_name_header")
        } else {
          match body_tool_name {
            Some(bn) =>
              if bn.length() > 0 && hn != bn {
                return Err("mcp_name_header_mismatch")
              }
            None => ()
          }
        }
    }
  }
  Ok(())
}

///|
/// Build the `server/discover` JSON response payload per MCP 2026-07-28.
pub fn server_discover_json() -> String {
  "{\"protocolVersion\":\"\{MCP_PROTOCOL_VERSION}\",\"stateless\":true,\"serverInfo\":{\"name\":\"moonbit-agentic-platform\",\"version\":\"1.0.0\"},\"capabilities\":{\"tools\":{\"listChanged\":false,\"cache\":{\"ttlMs\":\{MCP_TOOLS_LIST_TTL_MS},\"cacheScope\":\"\{MCP_TOOLS_CACHE_SCOPE}\"}}},\"extensions\":{\"\{MCP_TASKS_EXTENSION}\":{\"supported\":true,\"methods\":[\"tasks/get\",\"tasks/update\"]}}}"
}

///|
/// Build a deterministic W3C trace context for an incoming MCP request.
pub fn trace_for_mcp_request(
  mcp_method : String,
  tool_name : String?,
  incoming_traceparent : String?,
  req_id : String,
) -> (@tel.TraceContext, String?) {
  let seed = match tool_name {
    Some(t) => mcp_method + ":" + t + ":" + req_id
    None => mcp_method + ":" + req_id
  }
  match incoming_traceparent {
    Some(hdr) =>
      match @tel.parse_traceparent(hdr) {
        Some(parent) => (parent.child(seed), Some(parent.span_id))
        None => (@tel.root_context(seed), None)
      }
    None => (@tel.root_context(seed), None)
  }
}

///|
/// Derive a stateless MCP task handle matching `agentic_cli` validation handles.
pub fn derive_mcp_task_handle(
  candidate_id : String,
  closure_digest : String,
  toolchain_digest : String,
) -> String {
  @cli.derive_validation_handle(candidate_id, closure_digest, toolchain_digest)
}

///|
/// Gap L7: Default unconfigured local/stdio principal role is least-privilege `ReadOnly`.
pub fn default_stdio_role() -> McpRole {
  ReadOnly
}

///|
/// Parse an RBAC role string (`read_only` or `publisher`).
pub fn parse_role(raw : String) -> McpRole? {
  match raw {
    "read_only" => Some(ReadOnly)
    "publisher" => Some(Publisher)
    _ => None
  }
}

///|
/// Render an RBAC role as its canonical wire string.
pub fn role_to_string(role : McpRole) -> String {
  match role {
    ReadOnly => "read_only"
    Publisher => "publisher"
  }
}

///|
/// Return the minimum role required to execute a tool (fail-closed: unknown/mutating -> Publisher).
pub fn required_role_for_tool(
  tool_name : String,
  writes_output_file : Bool,
) -> McpRole {
  match tool_name {
    "agentic_context_build"
    | "agentic_context_expand"
    | "agentic_dependents"
    | "agentic_deps"
    | "agentic_evidence"
    | "agentic_find"
    | "agentic_impact"
    | "agentic_lock"
    | "agentic_metrics"
    | "agentic_status"
    | "agentic_wiki_index"
    | "agentic_wiki_lint"
    | "agentic_wiki_query"
    | "agentic_wiki_sim_show" => ReadOnly
    "agentic_export_ogs" | "agentic_export_scip" =>
      if writes_output_file {
        Publisher
      } else {
        ReadOnly
      }
    _ => Publisher
  }
}

///|
/// Return the minimum role required for an MCP JSON-RPC method (fail-closed -> Publisher).
pub fn required_role_for_method(
  mcp_method : String,
  tool_name : String?,
  writes_output_file : Bool,
) -> McpRole {
  match mcp_method {
    "server/discover" | "initialize" | "ping" | "tools/list" | "tasks/get" =>
      ReadOnly
    "tasks/update" => Publisher
    "tools/call" =>
      match tool_name {
        Some(t) => required_role_for_tool(t, writes_output_file)
        None => Publisher
      }
    _ => Publisher
  }
}

///|
fn strip_trailing_slash(p : String) -> String {
  if p.length() > 1 && p.has_suffix("/") {
    p.clamped_view(start=0, end=p.length() - 1).to_owned()
  } else {
    p
  }
}

///|
fn path_within_grant(target : String, grant_root : String) -> Bool {
  let t = strip_trailing_slash(target)
  let g = strip_trailing_slash(grant_root)
  if g == "/" {
    t.has_prefix("/")
  } else {
    t == g || t.has_prefix(g + "/")
  }
}

///|
/// Resolve a principal's most specific repository grant for `repo` (longest matching prefix wins over "*").
pub fn resolve_repo_grant(
  principal : McpPrincipal,
  repo : String,
) -> McpRepoGrant? {
  let mut best_len = -1
  let mut best_grant : McpRepoGrant? = None
  let mut wildcard : McpRepoGrant? = None
  for i = 0; i < principal.grants.length(); i = i + 1 {
    let g = principal.grants[i]
    if g.repo == "*" {
      wildcard = Some(g)
    } else if path_within_grant(repo, g.repo) {
      let gl = strip_trailing_slash(g.repo).length()
      if gl > best_len {
        best_len = gl
        best_grant = Some(g)
      }
    }
  }
  match best_grant {
    Some(g) => Some(g)
    None => wildcard
  }
}

///|
/// Resolve a principal's most specific role grant for `repo` (exact/prefix wins over "*").
pub fn role_for_repo(principal : McpPrincipal, repo : String) -> McpRole? {
  match resolve_repo_grant(principal, repo) {
    Some(g) => Some(g.role)
    None => None
  }
}

///|
/// Authorize a principal for `(repo, mcp_method, tool_name)` per P0-13 per-principal RBAC.
pub fn authorize_principal(
  principal : McpPrincipal,
  repo : String,
  mcp_method : String,
  tool_name : String?,
  writes_output_file : Bool,
) -> Result[McpRole, String] {
  match role_for_repo(principal, repo) {
    None => Err("repo_not_granted:" + principal.id + ":" + repo)
    Some(granted) => {
      let req = required_role_for_method(
        mcp_method,
        tool_name,
        writes_output_file,
      )
      match (req, granted) {
        (Publisher, ReadOnly) =>
          Err("operation_forbidden:" + principal.id + ":read_only")
        _ => Ok(granted)
      }
    }
  }
}

///|
/// Strictly validate a JSON argument value against its expected schema type (P1-09).
pub fn validate_arg_value(
  field : String,
  val : McpArgValue,
  expected : McpArgType,
) -> Result[Unit, String] {
  match (expected, val) {
    (ArgString, ValString(_)) => Ok(())
    (ArgInt, ValInt(_)) => Ok(())
    (ArgBool, ValBool(_)) => Ok(())
    (ArgObject, ValObject) => Ok(())
    (ArgStringArray, ValArray(items)) => {
      for i = 0; i < items.length(); i = i + 1 {
        match items[i] {
          ValString(_) => ()
          _ => return Err("invalid_array_item_type:" + field)
        }
      }
      Ok(())
    }
    _ => Err("invalid_argument_type:" + field)
  }
}
