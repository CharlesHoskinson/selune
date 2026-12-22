///|
/// Pure MoonBit 1.0 RC1 Native `agentic` CLI Entrypoint (Architecture Sec 17).
/// Supports all 17 commands + multi-module monorepo discovery (`--module`)
/// + `--budget` alias + verified `CommitQueue` production commit path (`R17.3`).

///|
struct ParsedCli {
  cmd : String
  sub_cmd : String
  repo : String
  traceparent : String?
  module_filter : String?
  revision : String?
  task : String?
  target : String?
  max_depth : Int
  max_entities : Int
  token_budget : Int
  include_knowledge : Bool
  knowledge_dir : String?
  knowledge_stale : Bool
  pack : String?
  handles : Array[String]
  name : String?
  type_q : String?
  package_q : String?
  kind_q : String?
  def_id : String?
  depth : Int?
  subject : String?
  base : String?
  plan : String?
  sim_id : String?
  candidate : String?
  timeout_s : Int
  inject_timeout : Bool
  no_cache : Bool
  handle : String?
  evidence : Array[String]
  out_path : String?
  out_pb : String?
  strict_proof_gate : Bool
  index_path : String?
  symbol : String?
  file_path : String?
  line : Int?
  col : Int?
  query : String?
  node_id : String?
  stats : Bool
  adapter_manifest : String?
  cell_hub : String?
  reviewer_token : String?
  reviewer_keyring : String?
  run_mutation_gate : Bool
  max_mutants : Int
  reason : String?
  read_only : Bool
  workspace : String?
  cell_id : String?
  wave : String?
  sync_status : String?
  artifacts : Array[String]
  receipts : Array[String]
  timestamp_ms : Int64?
  summary : String?
  state_dir : String?
  hydrate : Bool
  mount : String?
  dreamscape_workspace : String?
  require_clean : Bool
  expected_stage : String?
  receipt_json : String?
  chain_json : String?
  stop_state_json : String?
  stop_state_file : String?
  stage2_link_receipt_file : String?
  stage2_link_receipt_json : String?
  stage2_nodes_file : String?
  stage2_nodes_json : String?
  stage2_target : String?
  stage2_level : String?
  stage2_toolchain : String?
  stage2_assumptions : String?
  stage2_method : String?
  stage2_backend : String?
  stage2_tool : String?
  trusted_issuers : Array[String]
  issuer_registry_file : String?
  expected_envelope : String?
  expected_chain_envelopes : Array[String]
  envelope_pins_arg : String?
  attachment_dirs : Array[String]
  attachment_files : Array[String]
  reads_dir : String?
}

///|
fn parse_cli_argv(raw_args : Array[String]) -> Result[ParsedCli, String] {
  let mut cmd = ""
  let mut sub_cmd = ""
  let mut repo = "."
  let mut traceparent : String? = None
  let mut module_filter : String? = None
  let mut revision : String? = None
  let mut task : String? = None
  let mut target : String? = None
  let mut max_depth = 3
  let mut max_entities = 80
  let mut token_budget = 16000
  let mut include_knowledge = false
  let mut knowledge_dir : String? = None
  let mut knowledge_stale = false
  let mut pack : String? = None
  let handles : Array[String] = []
  let mut name : String? = None
  let mut type_q : String? = None
  let mut package_q : String? = None
  let mut kind_q : String? = None
  let mut def_id : String? = None
  let mut depth : Int? = None
  let mut subject : String? = None
  let mut base : String? = None
  let mut plan : String? = None
  let mut sim_id : String? = None
  let mut candidate : String? = None
  let mut timeout_s = 120
  let mut inject_timeout = false
  let mut no_cache = false
  let mut handle : String? = None
  let evidence : Array[String] = []
  let mut out_path : String? = None
  let mut out_pb : String? = None
  let mut strict_proof_gate = false
  let mut index_path : String? = None
  let mut symbol : String? = None
  let mut file_path : String? = None
  let mut line : Int? = None
  let mut col : Int? = None
  let mut query : String? = None
  let mut node_id : String? = None
  let mut stats = false
  let mut adapter_manifest : String? = None
  let mut cell_hub : String? = None
  let mut reviewer_token : String? = None
  let mut reviewer_keyring : String? = None
  let mut run_mutation_gate = false
  let mut max_mutants = 4
  let mut reason : String? = None
  let mut read_only = false
  let mut workspace : String? = None
  let mut cell_id : String? = None
  let mut wave : String? = None
  let mut sync_status : String? = None
  let artifacts : Array[String] = []
  let receipts : Array[String] = []
  let mut timestamp_ms : Int64? = None
  let mut summary : String? = None
  let mut state_dir : String? = None
  let mut hydrate = false
  let mut mount : String? = None
  let mut dreamscape_workspace : String? = None
  let mut require_clean = false
  let mut expected_stage : String? = None
  let mut receipt_json : String? = None
  let mut chain_json : String? = None
  let mut stop_state_json : String? = None
  let mut stop_state_file : String? = None
  let mut stage2_link_receipt_file : String? = None
  let mut stage2_link_receipt_json : String? = None
  let mut stage2_nodes_file : String? = None
  let mut stage2_nodes_json : String? = None
  let mut stage2_target : String? = None
  let mut stage2_level : String? = None
  let mut stage2_toolchain : String? = None
  let mut stage2_assumptions : String? = None
  let mut stage2_method : String? = None
  let mut stage2_backend : String? = None
  let mut stage2_tool : String? = None
  let trusted_issuers : Array[String] = []
  let mut issuer_registry_file : String? = None
  let mut expected_envelope : String? = None
  let expected_chain_envelopes : Array[String] = []
  let mut envelope_pins_arg : String? = None
  let attachment_dirs : Array[String] = []
  let attachment_files : Array[String] = []
  let mut reads_dir : String? = None

  let n = raw_args.length()
  let mut i = 0
  while i < n {
    let a = raw_args[i]
    if a == "--help" || a == "-h" {
      return Err(
        "usage: agentic [--repo PATH] [--module REL] [--state-dir DIR] [--traceparent HDR] <lock|publish|find|watch|watch-check|watch-dismiss|watch-off|deps|dependents|impact|evidence|context build|context expand|propose|validate|status|commit|revert|dreamscape sync|export-ogs|export-scip|scip-query|ogs-check|cypher-query|metrics> [options]",
      )
    } else if (a == "--repo" || a == "--repo-root") && i + 1 < n {
      repo = raw_args[i + 1]
      i = i + 2
    } else if a == "--traceparent" && i + 1 < n {
      traceparent = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--module" && i + 1 < n {
      module_filter = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--revision" && i + 1 < n {
      revision = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--task" && i + 1 < n {
      task = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--target" && i + 1 < n {
      target = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--max-depth" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => max_depth = v
        None => return Err("invalid --max-depth: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--max-entities" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => max_entities = v
        None => return Err("invalid --max-entities: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if (a == "--token-budget" || a == "--budget") && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => token_budget = v
        None => return Err("invalid \{a}: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--include-knowledge" {
      include_knowledge = true
      i = i + 1
    } else if a == "--knowledge-dir" && i + 1 < n {
      knowledge_dir = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--knowledge-stale" {
      knowledge_stale = true
      i = i + 1
    } else if a == "--pack" && i + 1 < n {
      pack = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--handles" {
      i = i + 1
      while i < n && !raw_args[i].has_prefix("--") {
        handles.push(raw_args[i])
        i = i + 1
      }
    } else if a == "--name" && i + 1 < n {
      name = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--type" && i + 1 < n {
      type_q = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--package" && i + 1 < n {
      package_q = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--kind" && i + 1 < n {
      kind_q = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--def" && i + 1 < n {
      def_id = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--depth" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => depth = Some(v)
        None => return Err("invalid --depth: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--subject" && i + 1 < n {
      subject = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--base" && i + 1 < n {
      base = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--plan" && i + 1 < n {
      plan = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--sim-id" && i + 1 < n {
      sim_id = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--candidate" && i + 1 < n {
      candidate = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--timeout-s" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => timeout_s = v
        None => return Err("invalid --timeout-s: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--inject-timeout" {
      inject_timeout = true
      i = i + 1
    } else if a == "--no-cache" {
      no_cache = true
      i = i + 1
    } else if a == "--handle" && i + 1 < n {
      handle = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--evidence" {
      i = i + 1
      while i < n && !raw_args[i].has_prefix("--") {
        evidence.push(raw_args[i])
        i = i + 1
      }
    } else if a == "--out" && i + 1 < n {
      out_path = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--out-pb" && i + 1 < n {
      out_pb = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--strict-proof-gate" {
      strict_proof_gate = true
      i = i + 1
    } else if a == "--index" && i + 1 < n {
      index_path = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--symbol" && i + 1 < n {
      symbol = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--file" && i + 1 < n {
      file_path = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--line" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => line = Some(v)
        None => return Err("invalid --line: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--col" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => col = Some(v)
        None => return Err("invalid --col: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--query" && i + 1 < n {
      query = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--node" && i + 1 < n {
      node_id = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stats" {
      stats = true
      i = i + 1
    } else if a == "--adapter" && i + 1 < n {
      adapter_manifest = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--cell-hub" && i + 1 < n {
      cell_hub = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--reviewer-token" && i + 1 < n {
      reviewer_token = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--reviewer-keyring" && i + 1 < n {
      reviewer_keyring = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--run-mutation-gate" {
      run_mutation_gate = true
      i = i + 1
    } else if a == "--max-mutants" && i + 1 < n {
      match parse_int_opt(raw_args[i + 1]) {
        Some(v) => max_mutants = v
        None => return Err("invalid --max-mutants: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--reason" && i + 1 < n {
      reason = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--read-only" {
      read_only = true
      i = i + 1
    } else if a == "--workspace" && i + 1 < n {
      workspace = Some(raw_args[i + 1])
      i = i + 2
    } else if (a == "--cell-id" || a == "--cell") && i + 1 < n {
      cell_id = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--wave" && i + 1 < n {
      wave = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--status" && i + 1 < n {
      sync_status = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--artifact" && i + 1 < n {
      artifacts.push(raw_args[i + 1])
      i = i + 2
    } else if a == "--receipt" && i + 1 < n {
      receipts.push(raw_args[i + 1])
      i = i + 2
    } else if a == "--timestamp" && i + 1 < n {
      match parse_int64_opt(raw_args[i + 1]) {
        Some(v) => timestamp_ms = Some(v)
        None => return Err("invalid --timestamp: \{raw_args[i + 1]}")
      }
      i = i + 2
    } else if a == "--summary" && i + 1 < n {
      summary = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--state-dir" && i + 1 < n {
      state_dir = Some(raw_args[i + 1])
      i = i + 2
    } else if a.has_prefix("--state-dir=") {
      state_dir = Some(substr(a, 12, a.length()))
      i = i + 1
    } else if a == "--hydrate" {
      hydrate = true
      i = i + 1
    } else if a == "--mount" && i + 1 < n {
      mount = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--dreamscape-workspace" && i + 1 < n {
      dreamscape_workspace = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--require-clean" {
      require_clean = true
      i = i + 1
    } else if a == "--expected-stage" && i + 1 < n {
      expected_stage = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--receipt-json" && i + 1 < n {
      receipt_json = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--chain-json" && i + 1 < n {
      chain_json = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stop-state-json" && i + 1 < n {
      stop_state_json = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stop-state-file" && i + 1 < n {
      stop_state_file = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-link-receipt-file" && i + 1 < n {
      stage2_link_receipt_file = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-link-receipt-json" && i + 1 < n {
      stage2_link_receipt_json = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-nodes-file" && i + 1 < n {
      stage2_nodes_file = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-nodes-json" && i + 1 < n {
      stage2_nodes_json = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-target" && i + 1 < n {
      stage2_target = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-level" && i + 1 < n {
      stage2_level = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-toolchain" && i + 1 < n {
      stage2_toolchain = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-assumptions" && i + 1 < n {
      stage2_assumptions = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-method" && i + 1 < n {
      stage2_method = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-backend" && i + 1 < n {
      stage2_backend = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--stage2-tool" && i + 1 < n {
      stage2_tool = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--trusted-issuer" && i + 1 < n {
      trusted_issuers.push(raw_args[i + 1])
      i = i + 2
    } else if a == "--issuer-registry" && i + 1 < n {
      issuer_registry_file = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--expected-envelope" && i + 1 < n {
      expected_envelope = Some(raw_args[i + 1])
      i = i + 2
    } else if a == "--expected-chain-envelope" && i + 1 < n {
      expected_chain_envelopes.push(raw_args[i + 1])
      i = i + 2
    } else if (a == "--expected-chain-envelopes" || a == "--envelope-pins") &&
      i + 1 < n {
      envelope_pins_arg = Some(raw_args[i + 1])
      i = i + 2
    } else if (a == "--attachments-dir" || a == "--artifact-store") &&
      i + 1 < n {
      attachment_dirs.push(raw_args[i + 1])
      i = i + 2
    } else if a == "--attachment" && i + 1 < n {
      attachment_files.push(raw_args[i + 1])
      i = i + 2
    } else if a == "--reads-dir" && i + 1 < n {
      reads_dir = Some(raw_args[i + 1])
      i = i + 2
    } else if !a.has_prefix("-") {
      if cmd.is_empty() {
        cmd = a
      } else if (cmd == "context" || cmd == "dreamscape") && sub_cmd.is_empty() {
        sub_cmd = a
      } else {
        return Err("unexpected positional argument: \{a}")
      }
      i = i + 1
    } else {
      return Err("unknown or incomplete option: \{a}")
    }
  }
  if cmd.is_empty() {
    return Err("missing subcommand")
  }
  if cmd == "context" && sub_cmd.is_empty() {
    return Err("context requires subcommand: build or expand")
  }
  if cmd == "dreamscape" && sub_cmd.is_empty() {
    return Err("dreamscape requires subcommand: sync")
  }
  Ok({
    cmd,
    sub_cmd,
    repo,
    traceparent,
    module_filter,
    revision,
    task,
    target,
    max_depth,
    max_entities,
    token_budget,
    include_knowledge,
    knowledge_dir,
    knowledge_stale,
    pack,
    handles,
    name,
    type_q,
    package_q,
    kind_q,
    def_id,
    depth,
    subject,
    base,
    plan,
    sim_id,
    candidate,
    timeout_s,
    inject_timeout,
    no_cache,
    handle,
    evidence,
    out_path,
    out_pb,
    strict_proof_gate,
    index_path,
    symbol,
    file_path,
    line,
    col,
    query,
    node_id,
    stats,
    adapter_manifest,
    cell_hub,
    reviewer_token,
    reviewer_keyring,
    run_mutation_gate,
    max_mutants,
    reason,
    read_only,
    workspace,
    cell_id,
    wave,
    sync_status,
    artifacts,
    receipts,
    timestamp_ms,
    summary,
    state_dir,
    hydrate,
    mount,
    dreamscape_workspace,
    require_clean,
    expected_stage,
    receipt_json,
    chain_json,
    stop_state_json,
    stop_state_file,
    stage2_link_receipt_file,
    stage2_link_receipt_json,
    stage2_nodes_file,
    stage2_nodes_json,
    stage2_target,
    stage2_level,
    stage2_toolchain,
    stage2_assumptions,
    stage2_method,
    stage2_backend,
    stage2_tool,
    trusted_issuers,
    issuer_registry_file,
    expected_envelope,
    expected_chain_envelopes,
    envelope_pins_arg,
    attachment_dirs,
    attachment_files,
    reads_dir,
  })
}

///|
pub fn dispatch_cli(raw_args : Array[String]) -> (Int, String) {
  for a in raw_args {
    if a == "--help" || a == "-h" {
      return (
        0,
        "usage: agentic [--repo PATH] [--module REL] [--state-dir DIR] [--traceparent HDR] <lock|publish|find|watch|watch-check|watch-dismiss|watch-off|deps|dependents|impact|evidence|context build|context expand|propose|validate|cancel|status|commit|revert|dreamscape sync|export-ogs|export-scip|scip-query|ogs-check|cypher-query|metrics|self-test> [options]\n",
      )
    }
  }
  if raw_args.length() == 1 && raw_args[0] == "help" {
    return (
      0,
      "usage: agentic [--repo PATH] [--module REL] [--state-dir DIR] [--traceparent HDR] <lock|publish|find|watch|watch-check|watch-dismiss|watch-off|deps|dependents|impact|evidence|context build|context expand|propose|validate|cancel|status|commit|revert|dreamscape sync|export-ogs|export-scip|scip-query|ogs-check|cypher-query|metrics|self-test> [options]\n",
    )
  }
  let parsed = match parse_cli_argv(raw_args) {
    Ok(p) => p
    Err(e) => {
      let (ctx, _) = start_trace_ctx("parse", None)
      let err_json = jobj([
        ("ok", jbool(false)),
        ("command", jstr("parse")),
        ("error", jstr(e)),
        ("traceparent", jstr(ctx.to_header())),
      ])
      return (1, pretty_json(err_json))
    }
  }
  let repo = realpath_or(parsed.repo)
  let cmd_label = if parsed.cmd == "context" || parsed.cmd == "dreamscape" {
    "\{parsed.cmd}.\{parsed.sub_cmd}"
  } else if parsed.cmd == "dreamscape-sync" {
    "dreamscape.sync"
  } else {
    parsed.cmd
  }
  let (trace_ctx, parent_span_id) = start_trace_ctx(cmd_label, parsed.traceparent)
  let t0 = now_ms()

  // P1 #4: ONLY run landing journal recovery on mutating subcommands, NEVER on read-only queries or with --read-only!
  if !parsed.read_only &&
    (parsed.cmd == "propose" ||
      parsed.cmd == "validate" ||
      parsed.cmd == "commit" ||
      parsed.cmd == "cancel" ||
      parsed.cmd == "publish" ||
      parsed.cmd == "revert" ||
      parsed.cmd == "lock") {
    recover_pending_landings(repo)
  }

  let watching = ["watch", "watch-check", "watch-dismiss", "watch-off"].contains(parsed.cmd)
  let agent = get_env_opt("SELUNE_WATCH_AGENT").unwrap_or("")
  let advisory = if !parsed.read_only && parsed.cmd == "validate" && !agent.is_empty() {
    match watch_command(repo, agent, "watch-check") {
      Ok(info) => jget_arr(info, "warnings")
      Err(e) => [jobj([("unavailable", jstr(e))])]
    }
  } else { [] }
  let res : Result[Json, String] = if watching && !parsed.read_only {
    watch_command(repo, parsed.name.unwrap_or(agent), parsed.cmd,
      caller=parsed.def_id.unwrap_or(""), explicit=parsed.symbol.unwrap_or(""), revision=parsed.revision)
  } else if parsed.read_only &&
    (parsed.cmd == "propose" ||
      parsed.cmd == "validate" ||
      parsed.cmd == "commit" ||
      parsed.cmd == "cancel" ||
      parsed.cmd == "publish" ||
      parsed.cmd == "revert" ||
      parsed.cmd == "dreamscape" ||
      parsed.cmd == "dreamscape-sync") {
    Err("read_only_mode_mutation_forbidden")
  } else if parsed.cmd == "lock" {
    get_toolchain_info(repo)
  } else if parsed.cmd == "publish" {
    ensure_published(
      repo,
      revision=parsed.revision,
      knowledge_dir=parsed.knowledge_dir,
      knowledge_stale=parsed.knowledge_stale,
      module_filter=parsed.module_filter,
    )
  } else if parsed.cmd == "find" {
    cmd_find_mode(
      repo,
      parsed.revision,
      parsed.name,
      parsed.type_q,
      parsed.package_q,
      parsed.kind_q,
      module_filter=parsed.module_filter,
      read_only=parsed.read_only,
    )
  } else if parsed.cmd == "deps" ||
    parsed.cmd == "dependents" ||
    parsed.cmd == "impact" {
    match parsed.def_id {
      Some(did) => {
        let dflt = if parsed.cmd == "impact" { 3 } else { 2 }
        cmd_graph_query_mode(
          repo,
          parsed.revision,
          did,
          parsed.depth.unwrap_or(dflt),
          parsed.cmd,
          module_filter=parsed.module_filter,
          read_only=parsed.read_only,
        )
      }
      None => Err("missing required option --def")
    }
  } else if parsed.cmd == "evidence" {
    match parsed.subject {
      Some(subj) => Ok(cmd_evidence_mode(repo, subj, parsed.read_only))
      None => Err("missing required option --subject")
    }
  } else if parsed.cmd == "context" {
    if parsed.sub_cmd == "build" {
      match parsed.task {
        Some(t) =>
          cmd_context_build_mode(
            repo,
            t,
            parsed.revision,
            parsed.target,
            parsed.max_depth,
            parsed.max_entities,
            parsed.token_budget,
            parsed.include_knowledge,
            parsed.knowledge_dir,
            parsed.knowledge_stale,
            module_filter=parsed.module_filter,
            read_only=parsed.read_only,
          )
        None => Err("missing required option --task")
      }
    } else if parsed.sub_cmd == "expand" {
      match parsed.pack {
        Some(pk) =>
          if parsed.handles.is_empty() {
            Err("missing required option --handles")
          } else {
            cmd_context_expand_mode(
              repo,
              pk,
              parsed.handles,
              read_only=parsed.read_only,
            )
          }
        None => Err("missing required option --pack")
      }
    } else {
      Err("unknown context subcommand: \{parsed.sub_cmd}")
    }
  } else if parsed.cmd == "propose" {
    match parsed.plan {
      Some(pp) =>
        cmd_propose(
          repo,
          parsed.base,
          pp,
          sim_id=parsed.sim_id,
          cell_hub=parsed.cell_hub,
        )
      None => Err("missing required option --plan")
    }
  } else if parsed.cmd == "validate" {
    match parsed.adapter_manifest {
      Some(mp) =>
        cmd_validate_adapter(repo, mp, parsed.candidate, parsed.timeout_s)
      None =>
        match parsed.candidate {
          Some(cid) =>
            cmd_validate(
              repo,
              cid,
              parsed.timeout_s,
              parsed.inject_timeout,
              parsed.no_cache,
              reviewer_token_raw=parsed.reviewer_token,
              reviewer_keyring=parsed.reviewer_keyring,
              run_mutation_gate=parsed.run_mutation_gate,
              max_mutants=parsed.max_mutants,
            )
          None => Err("missing required option --candidate (or --adapter)")
        }
    }
  } else if parsed.cmd == "cancel" {
    cmd_cancel(repo, parsed.candidate, parsed.handle, parsed.reason)
  } else if parsed.cmd == "status" {
    match parsed.handle {
      Some(h) => cmd_status_mode(repo, h, parsed.read_only)
      None => Err("missing required option --handle")
    }
  } else if parsed.cmd == "commit" {
    match parsed.candidate {
      Some(cid) =>
        match
          cmd_commit(
            repo,
            cid,
            parsed.evidence,
            strict_proof_gate=parsed.strict_proof_gate,
            cell_hub=parsed.cell_hub,
          ) {
          Ok(commit_json) =>
            Ok(
              maybe_sync_dreamscape_after_commit(
                cid,
                commit_json,
                parsed.dreamscape_workspace,
                parsed.wave,
                parsed.state_dir,
                parsed.hydrate,
                parsed.mount,
              ),
            )
          Err(e) => Err(e)
        }
      None => Err("missing required option --candidate")
    }
  } else if parsed.cmd == "dreamscape" || parsed.cmd == "dreamscape-sync" {
    if parsed.cmd == "dreamscape" && parsed.sub_cmd != "sync" {
      Err("unknown dreamscape subcommand: \{parsed.sub_cmd}")
    } else {
      match (parsed.workspace, parsed.cell_id) {
        (Some(ws), Some(cid)) =>
          cmd_dreamscape_sync(
            ws,
            cid,
            wave=parsed.wave.unwrap_or("default"),
            status=parsed.sync_status.unwrap_or("passed"),
            artifacts=parsed.artifacts,
            receipts=parsed.receipts,
            timestamp_ms=parsed.timestamp_ms,
            summary=parsed.summary,
            state_dir=parsed.state_dir,
            hydrate=parsed.hydrate,
            mount=parsed.mount,
          )
        (None, _) => Err("missing required option --workspace")
        (_, None) => Err("missing required option --cell-id")
      }
    }
  } else if parsed.cmd == "revert" {
    match parsed.revision {
      Some(rv) => cmd_revert(repo, rv)
      None => Err("missing required option --revision")
    }
  } else if parsed.cmd == "export-ogs" {
    cmd_export_ogs_mode(
      repo,
      parsed.revision,
      parsed.out_path,
      module_filter=parsed.module_filter,
      read_only=parsed.read_only,
    )
  } else if parsed.cmd == "export-scip" {
    cmd_export_scip_mode(
      repo,
      parsed.revision,
      parsed.out_path,
      parsed.out_pb,
      module_filter=parsed.module_filter,
      read_only=parsed.read_only,
    )
  } else if parsed.cmd == "scip-query" {
    match parsed.index_path {
      Some(ip) =>
        cmd_scip_query(
          ip,
          parsed.symbol,
          parsed.file_path,
          parsed.line,
          parsed.col,
          parsed.query,
        )
      None => Err("missing required option --index")
    }
  } else if parsed.cmd == "ogs-check" {
    match parsed.file_path {
      Some(fp) => cmd_ogs_check(fp)
      None => Err("missing required option --file")
    }
  } else if parsed.cmd == "cypher-query" {
    match parsed.file_path {
      Some(fp) => cmd_cypher_query(fp, parsed.node_id, parsed.stats)
      None => Err("missing required option --file")
    }
  } else if parsed.cmd == "spec-gate" {
    cmd_cli_spec_gate(repo)
  } else if parsed.cmd == "pipeline-check" {
    cmd_cli_pipeline_check(
      repo,
      parsed.target,
      parsed.file_path,
      parsed.strict_proof_gate || parsed.require_clean,
      receipt_json_opt=parsed.receipt_json,
      chain_files=parsed.receipts,
      chain_json_opt=parsed.chain_json,
      expected_stage_opt=parsed.expected_stage,
      stop_state_json_opt=parsed.stop_state_json,
      stop_state_file_opt=parsed.stop_state_file,
      stage2_link_receipt_file_opt=parsed.stage2_link_receipt_file,
      stage2_link_receipt_json_opt=parsed.stage2_link_receipt_json,
      stage2_nodes_file_opt=parsed.stage2_nodes_file,
      stage2_nodes_json_opt=parsed.stage2_nodes_json,
      stage2_target_opt=parsed.stage2_target,
      stage2_level_opt=parsed.stage2_level,
      stage2_toolchain_opt=parsed.stage2_toolchain,
      stage2_assumptions_opt=parsed.stage2_assumptions,
      stage2_method_opt=parsed.stage2_method,
      stage2_backend_opt=parsed.stage2_backend,
      stage2_tool_opt=parsed.stage2_tool,
      trusted_issuers=parsed.trusted_issuers,
      issuer_registry_file_opt=parsed.issuer_registry_file,
      expected_envelope_opt=parsed.expected_envelope,
      expected_chain_envelopes=parsed.expected_chain_envelopes,
      envelope_pins_arg_opt=parsed.envelope_pins_arg,
      attachment_dirs=parsed.attachment_dirs,
      attachment_files=parsed.attachment_files,
      reads_dir_opt=parsed.reads_dir,
    )
  } else if parsed.cmd == "pipeline-run" {
    cmd_cli_pipeline_run(
      repo,
      parsed.target,
      parsed.strict_proof_gate || parsed.require_clean,
    )
  } else if parsed.cmd == "manual-verify" {
    match (parsed.file_path, parsed.revision) {
      (Some(fp), Some(tree)) =>
        cmd_cli_manual_verify(repo, fp, tree, parsed.receipts)
      _ => Err("manual-verify requires --file MANUAL.md and --revision TREE")
    }
  } else if parsed.cmd == "metrics" {
    Ok(compute_fleet_metrics_mode(repo, parsed.read_only))
  } else if parsed.cmd == "self-test" {
    let exe_path = {
      let argv0 = @env.args()
      if argv0.is_empty() { "agentic" } else { realpath_or(argv0[0]) }
    }
    run_self_test(exe_path)
  } else {
    Err("Unknown command: \{parsed.cmd}")
  }

  let attrs : Map[String, String] = Map([
    ("repo", repo),
    ("command", cmd_label),
  ])
  match res {
    Ok(result_json) => {
      if !parsed.read_only {
        emit_span(repo, trace_ctx, parent_span_id, cmd_label, t0, now_ms(), true, attrs)
      }
      let is_schema_pure = cmd_label == "publish" ||
        cmd_label == "context.build" ||
        cmd_label == "context.expand" ||
        (cmd_label == "export-ogs" && parsed.out_path is None)
      let final_json = if !is_schema_pure {
        match result_json {
          Object(m) => {
            if m.get("traceparent") is None || !advisory.is_empty() {
              let out_m : Map[String, Json] = Map([])
              m.each((k, v) => out_m[k] = v)
              out_m["traceparent"] = jstr(trace_ctx.to_header())
              if !advisory.is_empty() { out_m["dependency_warnings"] = jarr(advisory) }
              Json::object(out_m)
            } else {
              result_json
            }
          }
          _ => result_json
        }
      } else {
        result_json
      }
      (0, pretty_json(final_json))
    }
    Err(err_msg) => {
      if !parsed.read_only {
        emit_span(
          repo,
          trace_ctx,
          parent_span_id,
          cmd_label,
          t0,
          now_ms(),
          false,
          attrs,
          error_message=Some(err_msg),
        )
      }
      let err_json = jobj([
        ("ok", jbool(false)),
        ("command", jstr(cmd_label)),
        ("error", jstr(err_msg)),
        ("traceparent", jstr(trace_ctx.to_header())),
      ])
      if err_json is Object(m) && !advisory.is_empty() {
        m["dependency_warnings"] = jarr(advisory)
      }
      (1, pretty_json(err_json))
    }
  }
}

///|
fn main {
  let full_argv = @env.args()
  let raw_args : Array[String] = []
  for i = 1; i < full_argv.length(); i = i + 1 {
    raw_args.push(full_argv[i])
  }
  let (code, output) = dispatch_cli(raw_args)
  cleanup_workspace_cmd_built_bins()
  write_stdout(output)
  if code != 0 {
    sys_exit(code)
  }
}
