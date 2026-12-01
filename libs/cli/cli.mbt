// MoonBit Agentic Platform — `agentic` CLI Core Library (Architecture Sec 17)
//
// Typed command parser, deterministic content-addressed handle/candidate ID derivation,
// canonical JSON response envelopes, and W3C traceparent span propagation.

///|
#derive(Eq, Debug)
pub(all) enum AgenticCommand {
  ContextBuild(task~ : String, revision~ : String, token_budget~ : Int)
  ContextExpand(pack_id~ : String, handles~ : Array[String])
  Find(name~ : String?, type_query~ : String?)
  Deps(def_id~ : String, depth~ : Int)
  Dependents(def_id~ : String, depth~ : Int)
  Impact(def_id~ : String, depth~ : Int)
  Evidence(subject~ : String)
  Propose(base~ : String, plan_path~ : String)
  Validate(candidate_id~ : String, timeout_s~ : Int)
  Status(handle~ : String)
  Commit(candidate_id~ : String)
  Revert(revision~ : String)
  Publish(revision~ : String?)
  Lock
  ExportOgs(out_path~ : String?)
  ExportScip(out_path~ : String?)
  DreamscapeSync(
    workspace~ : String,
    cell_id~ : String,
    wave~ : String,
    status~ : String,
    artifacts~ : Array[String],
    receipts~ : Array[String],
    timestamp_ms~ : Int64?,
    summary~ : String?,
    state_dir~ : String?,
    hydrate~ : Bool
  )
  Metrics
}

///|
#derive(Eq, Debug)
pub struct CliInvocation {
  repo : String
  traceparent : String?
  command : AgenticCommand
}

///|
#derive(Eq, Debug)
pub suberror CliParseError {
  EmptyArgs
  UnknownCommand(String)
  MissingOption(String)
  InvalidInt(String)
}

///|
fn sha256_utf8(input : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(input)))
}

///|
fn prefix_hex(hex : String, n : Int) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < n && i < hex.length() {
    buf.write_char(hex[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
/// Idempotent candidate identifier derived from (base, canonical_plan_json).
pub fn derive_candidate_id(base : String, canonical_plan : String) -> String {
  let digest = sha256_utf8("cand|" + base + "|" + canonical_plan)
  "cand:sha256:" + prefix_hex(digest, 16)
}

///|
/// Idempotent validation polling handle derived from (candidate_id, closure_digest, toolchain_digest).
/// Works without sessions and matches the MCP 2026-07-28 tasks extension (Sec 17).
pub fn derive_validation_handle(
  candidate_id : String,
  closure_digest : String,
  toolchain_digest : String,
) -> String {
  let digest = sha256_utf8(
    "val|" + candidate_id + "|" + closure_digest + "|" + toolchain_digest,
  )
  "hnd:val:" + prefix_hex(digest, 16)
}

///|
/// Idempotent revert candidate identifier derived from reverted revision.
pub fn derive_revert_candidate_id(revision : String) -> String {
  let digest = sha256_utf8("revert|" + revision)
  "cand:revert:" + prefix_hex(digest, 16)
}

///|
/// Canonical command name for telemetry span naming and MCP header routing (`Mcp-Name`).
pub fn AgenticCommand::command_name(self : AgenticCommand) -> String {
  match self {
    ContextBuild(..) => "context.build"
    ContextExpand(..) => "context.expand"
    Find(..) => "find"
    Deps(..) => "deps"
    Dependents(..) => "dependents"
    Impact(..) => "impact"
    Evidence(..) => "evidence"
    Propose(..) => "propose"
    Validate(..) => "validate"
    Status(..) => "status"
    Commit(..) => "commit"
    Revert(..) => "revert"
    Publish(..) => "publish"
    Lock => "lock"
    ExportOgs(..) => "export-ogs"
    ExportScip(..) => "export-scip"
    DreamscapeSync(..) => "dreamscape.sync"
    Metrics => "metrics"
  }
}

///|
/// Canonical MCP tool name mapped 1:1 to every `agentic` CLI subcommand.
pub fn AgenticCommand::mcp_tool_name(self : AgenticCommand) -> String {
  match self {
    ContextBuild(..) => "agentic_context_build"
    ContextExpand(..) => "agentic_context_expand"
    Find(..) => "agentic_find"
    Deps(..) => "agentic_deps"
    Dependents(..) => "agentic_dependents"
    Impact(..) => "agentic_impact"
    Evidence(..) => "agentic_evidence"
    Propose(..) => "agentic_propose"
    Validate(..) => "agentic_validate"
    Status(..) => "agentic_status"
    Commit(..) => "agentic_commit"
    Revert(..) => "agentic_revert"
    Publish(..) => "agentic_publish"
    Lock => "agentic_lock"
    ExportOgs(..) => "agentic_export_ogs"
    ExportScip(..) => "agentic_export_scip"
    DreamscapeSync(..) => "agentic_dreamscape_sync"
    Metrics => "agentic_metrics"
  }
}

///|
fn parse_int_strict(s : String) -> Int raise CliParseError {
  if s.length() == 0 {
    raise InvalidInt(s)
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      raise InvalidInt(s)
    }
    acc = acc * 10 + (c - 48)
  }
  acc
}

///|
fn split_csv(s : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 44 {
      let item = buf.to_string()
      if item.length() > 0 {
        out.push(item)
      }
      buf.reset()
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  let last = buf.to_string()
  if last.length() > 0 {
    out.push(last)
  }
  out
}

///|
fn parse_int64_strict(s : String) -> Int64 raise CliParseError {
  if s.length() == 0 {
    raise InvalidInt(s)
  }
  let mut acc = 0L
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      raise InvalidInt(s)
    }
    acc = acc * 10L + (c - 48).to_int64()
  }
  acc
}

///|
fn split_flag_prefix(arg : String, flag : String) -> String? {
  let prefix = flag + "="
  if arg.has_prefix(prefix) {
    let buf = StringBuilder()
    for i = prefix.length(); i < arg.length(); i = i + 1 {
      buf.write_char(arg[i].to_int().unsafe_to_char())
    }
    Some(buf.to_string())
  } else {
    None
  }
}

///|
fn get_opt(args : Array[String], flag : String) -> String? {
  let mut i = 0
  while i < args.length() {
    match split_flag_prefix(args[i], flag) {
      Some(v) => return Some(v)
      None => ()
    }
    if args[i] == flag && i + 1 < args.length() {
      return Some(args[i + 1])
    }
    i = i + 1
  }
  None
}

///|
fn get_all_opts(args : Array[String], flag : String) -> Array[String] {
  let out : Array[String] = []
  let mut i = 0
  while i < args.length() {
    match split_flag_prefix(args[i], flag) {
      Some(v) => {
        out.push(v)
        i = i + 1
      }
      None =>
        if args[i] == flag && i + 1 < args.length() {
          out.push(args[i + 1])
          i = i + 2
        } else {
          i = i + 1
        }
    }
  }
  out
}

///|
fn has_flag(args : Array[String], flag : String) -> Bool {
  for a in args {
    if a == flag {
      return true
    }
  }
  false
}

///|
fn require_opt(args : Array[String], flag : String) -> String raise CliParseError {
  match get_opt(args, flag) {
    Some(v) => v
    None => raise MissingOption(flag)
  }
}

///|
/// Parse argv (excluding program name) into a typed `CliInvocation`.
pub fn parse_args(args : Array[String]) -> CliInvocation raise CliParseError {
  if args.length() == 0 {
    raise EmptyArgs
  }
  let repo = match get_opt(args, "--repo") {
    Some(r) => r
    None => "."
  }
  let traceparent = get_opt(args, "--traceparent")
  let mut cmd_idx = 0
  while cmd_idx < args.length() {
    let tok = args[cmd_idx]
    if tok == "--repo" ||
      tok == "--traceparent" ||
      tok == "--module" ||
      tok == "--state-dir" {
      cmd_idx = cmd_idx + 2
    } else if tok.has_prefix("--repo=") ||
      tok.has_prefix("--traceparent=") ||
      tok.has_prefix("--module=") ||
      tok.has_prefix("--state-dir=") {
      cmd_idx = cmd_idx + 1
    } else {
      break
    }
  }
  if cmd_idx >= args.length() {
    raise EmptyArgs
  }
  let cmd = args[cmd_idx]

  let parsed : AgenticCommand = if cmd == "context" {
    let mut sub_idx = cmd_idx + 1
    while sub_idx < args.length() {
      let tok = args[sub_idx]
      if tok == "--state-dir" {
        sub_idx = sub_idx + 2
      } else if tok.has_prefix("--state-dir=") {
        sub_idx = sub_idx + 1
      } else {
        break
      }
    }
    if sub_idx >= args.length() {
      raise UnknownCommand("context")
    }
    let sub = args[sub_idx]
    if sub == "build" {
      let task = require_opt(args, "--task")
      let revision = match get_opt(args, "--revision") {
        Some(r) => r
        None => "HEAD"
      }
      let token_budget = match get_opt(args, "--token-budget") {
        Some(v) => parse_int_strict(v)
        None =>
          match get_opt(args, "--budget") {
            Some(v) => parse_int_strict(v)
            None => 16000
          }
      }
      ContextBuild(task~, revision~, token_budget~)
    } else if sub == "expand" {
      let pack_id = require_opt(args, "--pack")
      let raw_handles = require_opt(args, "--handles")
      ContextExpand(pack_id~, handles=split_csv(raw_handles))
    } else {
      raise UnknownCommand("context " + sub)
    }
  } else if cmd == "find" {
    let name = get_opt(args, "--name")
    let type_query = get_opt(args, "--type")
    if name is None && type_query is None {
      raise MissingOption("--name | --type")
    }
    Find(name~, type_query~)
  } else if cmd == "deps" {
    let def_id = require_opt(args, "--def")
    let depth = match get_opt(args, "--depth") {
      Some(v) => parse_int_strict(v)
      None => 2
    }
    Deps(def_id~, depth~)
  } else if cmd == "dependents" {
    let def_id = require_opt(args, "--def")
    let depth = match get_opt(args, "--depth") {
      Some(v) => parse_int_strict(v)
      None => 2
    }
    Dependents(def_id~, depth~)
  } else if cmd == "impact" {
    let def_id = require_opt(args, "--def")
    let depth = match get_opt(args, "--depth") {
      Some(v) => parse_int_strict(v)
      None => 3
    }
    Impact(def_id~, depth~)
  } else if cmd == "evidence" {
    let subject = require_opt(args, "--subject")
    Evidence(subject~)
  } else if cmd == "propose" {
    let base = require_opt(args, "--base")
    let plan_path = require_opt(args, "--plan")
    Propose(base~, plan_path~)
  } else if cmd == "validate" {
    let candidate_id = require_opt(args, "--candidate")
    let timeout_s = match get_opt(args, "--timeout-s") {
      Some(v) => parse_int_strict(v)
      None => 120
    }
    Validate(candidate_id~, timeout_s~)
  } else if cmd == "status" {
    let handle = require_opt(args, "--handle")
    Status(handle~)
  } else if cmd == "commit" {
    let candidate_id = require_opt(args, "--candidate")
    Commit(candidate_id~)
  } else if cmd == "revert" {
    let revision = require_opt(args, "--revision")
    Revert(revision~)
  } else if cmd == "publish" {
    Publish(revision=get_opt(args, "--revision"))
  } else if cmd == "lock" {
    Lock
  } else if cmd == "export-ogs" {
    ExportOgs(out_path=get_opt(args, "--out"))
  } else if cmd == "export-scip" {
    ExportScip(out_path=get_opt(args, "--out"))
  } else if cmd == "dreamscape" || cmd == "dreamscape-sync" {
    if cmd == "dreamscape" {
      let mut sub_idx = cmd_idx + 1
      while sub_idx < args.length() {
        let tok = args[sub_idx]
        if tok == "--state-dir" {
          sub_idx = sub_idx + 2
        } else if tok.has_prefix("--state-dir=") {
          sub_idx = sub_idx + 1
        } else {
          break
        }
      }
      if sub_idx >= args.length() || args[sub_idx] != "sync" {
        let bad = if sub_idx < args.length() {
          "dreamscape " + args[sub_idx]
        } else {
          "dreamscape"
        }
        raise UnknownCommand(bad)
      }
    }
    let workspace = require_opt(args, "--workspace")
    let cell_id = match get_opt(args, "--cell-id") {
      Some(c) => c
      None => require_opt(args, "--cell")
    }
    let wave = match get_opt(args, "--wave") {
      Some(w) => w
      None => "default"
    }
    let status = match get_opt(args, "--status") {
      Some(s) => s
      None => "passed"
    }
    let artifacts = get_all_opts(args, "--artifact")
    let receipts = get_all_opts(args, "--receipt")
    let timestamp_ms = match get_opt(args, "--timestamp") {
      Some(v) => Some(parse_int64_strict(v))
      None => None
    }
    let summary = get_opt(args, "--summary")
    let state_dir = get_opt(args, "--state-dir")
    let hydrate = has_flag(args, "--hydrate")
    DreamscapeSync(
      workspace~,
      cell_id~,
      wave~,
      status~,
      artifacts~,
      receipts~,
      timestamp_ms~,
      summary~,
      state_dir~,
      hydrate~,
    )
  } else if cmd == "metrics" {
    Metrics
  } else {
    raise UnknownCommand(cmd)
  }

  { repo, traceparent, command: parsed }
}

///|
/// Resolve or derive a W3C TraceContext for this CLI invocation and create its child span.
pub fn CliInvocation::start_trace(
  self : CliInvocation,
  seed : String,
) -> (@tel.TraceContext, String?) {
  match self.traceparent {
    Some(hdr) =>
      match @tel.parse_traceparent(hdr) {
        Some(parent) => (parent.child(self.command.command_name() + ":" + seed), Some(parent.span_id))
        None => (@tel.root_context(self.command.command_name() + ":" + seed), None)
      }
    None => (@tel.root_context(self.command.command_name() + ":" + seed), None)
  }
}

///|
/// Deterministic JSON envelope wrapper carrying schema version, command name, traceparent, and payload.
pub fn wrap_json_envelope(
  command : String,
  ok : Bool,
  trace_ctx : @tel.TraceContext,
  payload_json : String,
) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":\"moonbit-agentic-cli/1\",\"command\":\"")
  buf.write_string(@tel.json_escape(command))
  buf.write_string("\",\"ok\":")
  buf.write_string(if ok { "true" } else { "false" })
  buf.write_string(",\"traceparent\":\"")
  buf.write_string(@tel.json_escape(trace_ctx.to_header()))
  buf.write_string("\",\"result\":")
  buf.write_string(payload_json)
  buf.write_string("}")
  buf.to_string()
}
