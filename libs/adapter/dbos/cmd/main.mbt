///| Native CLI binary for the in-tree DBOS `ReplayVerifier` adapter (`Q06-08`, `Q06-09`).
/// Subcommands:
///   dbos-replay verify --entry <entry.json> --receipt <receipt.json> \
///     --tree <oid> --toolchain <sha256> --row <row> [--subject <subject>] \
///     --method <method> --backend <backend> --cell <cell_id> \
///     (--command <arg>... | --cmd-json <json-array>) \
///     --result <verdict> --level <L0..L3> [--receipt-sha256 <sha256>] [--cwd <dir>]
///
/// Every expected identity is bound strictly from caller/plan CLI arguments
/// (never derived from the entry under test) and verified via live replay execution
/// through `@hp.real_process_service()`.

///|
fn parse_cmd_json(raw : String) -> Result[Array[String], String] {
  let parsed = @json.parse(raw) catch {
    err => return Err("invalid --cmd-json: " + err.to_string())
  }
  match parsed {
    Array(items) => {
      if items.length() == 0 {
        return Err("--cmd-json must be a non-empty JSON string array")
      }
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => return Err("--cmd-json elements must be strings")
        }
      }
      if out[0] == "" {
        return Err("--cmd-json[0] must be non-empty")
      }
      Ok(out)
    }
    _ => Err("--cmd-json must be a JSON array of strings")
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    println("Usage:")
    println(
      "  dbos-replay verify --entry <entry.json> --receipt <receipt.json> --tree <oid> --toolchain <sha256> --row <row> [--subject <subject>] --method <method> --backend <backend> --cell <cell_id> (--command <arg> ... | --cmd-json <json-array>) --result <verdict> --level <L0..L3> [--receipt-sha256 <sha256>] [--cwd <dir>]",
    )
    return
  }
  if args[1] != "verify" {
    println("error: unknown subcommand: " + args[1])
    @env.exit(2)
  }
  let mut entry_path = ""
  let mut receipt_path = ""
  let mut tree = ""
  let mut toolchain = ""
  let mut row = ""
  let mut subject = ""
  let mut method_name = ""
  let mut backend = ""
  let mut cell_id = ""
  let mut result_s = ""
  let mut level_s = ""
  let mut receipt_sha_arg = ""
  let mut cwd_arg : String? = None
  let command : Array[String] = []
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--entry" && i + 1 < args.length() {
      entry_path = args[i + 1]
      i = i + 2
    } else if a == "--receipt" && i + 1 < args.length() {
      receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree = args[i + 1]
      i = i + 2
    } else if a == "--toolchain" && i + 1 < args.length() {
      toolchain = args[i + 1]
      i = i + 2
    } else if a == "--row" && i + 1 < args.length() {
      row = args[i + 1]
      i = i + 2
    } else if a == "--subject" && i + 1 < args.length() {
      subject = args[i + 1]
      i = i + 2
    } else if a == "--method" && i + 1 < args.length() {
      method_name = args[i + 1]
      i = i + 2
    } else if a == "--backend" && i + 1 < args.length() {
      backend = args[i + 1]
      i = i + 2
    } else if a == "--cell" && i + 1 < args.length() {
      cell_id = args[i + 1]
      i = i + 2
    } else if a == "--command" && i + 1 < args.length() {
      command.push(args[i + 1])
      i = i + 2
    } else if a == "--cmd-json" && i + 1 < args.length() {
      match parse_cmd_json(args[i + 1]) {
        Ok(arr) =>
          for s in arr {
            command.push(s)
          }
        Err(msg) => {
          println("error: " + msg)
          @env.exit(2)
        }
      }
      i = i + 2
    } else if a == "--result" && i + 1 < args.length() {
      result_s = args[i + 1]
      i = i + 2
    } else if a == "--level" && i + 1 < args.length() {
      level_s = args[i + 1]
      i = i + 2
    } else if a == "--receipt-sha256" && i + 1 < args.length() {
      receipt_sha_arg = args[i + 1]
      i = i + 2
    } else if a == "--cwd" && i + 1 < args.length() {
      cwd_arg = Some(args[i + 1])
      i = i + 2
    } else {
      println("error: unknown argument: " + a)
      @env.exit(2)
    }
  }
  if entry_path == "" ||
    receipt_path == "" ||
    tree == "" ||
    toolchain == "" ||
    row == "" ||
    method_name == "" ||
    backend == "" ||
    cell_id == "" ||
    command.length() == 0 ||
    result_s == "" ||
    level_s == "" {
    println(
      "error: verify requires --entry, --receipt, --tree, --toolchain, --row, --method, --backend, --cell, --command/--cmd-json, --result, and --level",
    )
    @env.exit(2)
  }
  let expected_subject = if subject == "" { row } else { subject }
  let entry_json = @fs.read_file_to_string(entry_path) catch {
    err => {
      println("error: failed to read entry: " + @debug.to_string(err))
      @env.exit(1)
      ""
    }
  }
  let receipt_bytes = @fs.read_file_to_bytes(receipt_path) catch {
    err => {
      println("error: failed to read receipt: " + @debug.to_string(err))
      @env.exit(1)
      Bytes::make(0, b'\x00')
    }
  }
  // Independently compute expected receipt digest from caller-supplied --receipt
  // (never derived from the entry JSON under test).
  let parsed_rcpt = match @ev.parse_receipt_v2_bytes(receipt_bytes) {
    Ok(r) => r
    Err(e) => {
      println(
        "DBOS REPLAY failed: replay-receipt-divergence: --receipt failed ReceiptV2 decode: " +
        @debug.to_string(e),
      )
      @env.exit(1)
      abort("unreachable")
    }
  }
  let actual_rcpt_sha = parsed_rcpt.receipt_sha256()
  let raw_rcpt_sha = @ev.sha256_bytes_hex(receipt_bytes)
  let expected_receipt_sha = if receipt_sha_arg != "" {
    if receipt_sha_arg != actual_rcpt_sha && receipt_sha_arg != raw_rcpt_sha {
      println(
        "DBOS REPLAY failed: replay-receipt-divergence: expected=" +
        receipt_sha_arg +
        " actual=" +
        actual_rcpt_sha,
      )
      @env.exit(1)
    }
    receipt_sha_arg
  } else {
    actual_rcpt_sha
  }
  let entry = match @dbos.parse_dbos_entry_json(entry_json, Some(receipt_bytes)) {
    Ok(e) => e
    Err(msg) => {
      println("DBOS REPLAY failed: " + msg)
      @env.exit(1)
      abort("unreachable")
    }
  }
  let adapter = @dbos.DbosReplayAdapter::with_process_service(
    agenda_id="cli-agenda",
    process_service=@hp.real_process_service(),
    cwd=cwd_arg,
  )
  match adapter.record_entry(entry) {
    Ok(_) => ()
    Err(err) => {
      println("DBOS REPLAY failed: " + err.message())
      @env.exit(1)
    }
  }
  let expected_status = match @rt.EvidenceStatus::from_wire_string(result_s) {
    Some(s) => s
    None => {
      println("error: invalid --result: " + result_s)
      @env.exit(2)
      @rt.EvidenceStatus::Unknown
    }
  }
  // 1. Verify through `@rt.ReplayVerifier` with caller-supplied expected identities
  let claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: toolchain,
    subject: expected_subject,
    command,
    expected_result: expected_status,
    expected_level: level_s,
    evidence_receipt_sha256: expected_receipt_sha,
  }
  match @rt.verify_replay_via_interface(adapter, claim) {
    Ok(out) => println("DBOS REPLAY passed: " + @debug.to_string(out))
    Err(msg) => {
      println("DBOS REPLAY failed: " + msg)
      @env.exit(1)
    }
  }
  // 2. Cross-check through `@ev.ReplayVerifier` with caller-supplied expected identities
  let ev_v = match @ev.parse_evidence_verdict_v2(result_s) {
    Ok(v) => v
    Err(_) => {
      @env.exit(2)
      @ev.EvidenceStatus::Unknown
    }
  }
  let ev_l = match @ev.EvidenceLevel::parse(level_s) {
    Ok(l) => l
    Err(_) => {
      @env.exit(2)
      @ev.EvidenceLevel::L0
    }
  }
  let ev_req : @ev.ReplayRequest = {
    tree,
    toolchain_digest: toolchain,
    row,
    method_name,
    backend,
    evidence_receipt_sha256: expected_receipt_sha,
    expected_result: ev_v,
    expected_level: ev_l,
  }
  match @ev.ReplayVerifier::replay(adapter, ev_req) {
    Ok(_) => ()
    Err(e) => {
      println("DBOS REPLAY evidence trait failed: " + @debug.to_string(e))
      @env.exit(1)
    }
  }
  // 3. Cross-check through `@coord.ReplayVerifier` when positive verdict expected
  if ev_v.is_positive() {
    match @coord.ReplayVerifier::verify_replay(adapter, cell_id, tree, toolchain) {
      @coord.ReplayOutcome::Matched(_) => ()
      other => {
        println(
          "DBOS REPLAY coordinator trait failed: " + @debug.to_string(other),
        )
        @env.exit(1)
      }
    }
  }
}
