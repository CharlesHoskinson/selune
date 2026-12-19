///| Native CLI binary for the in-tree DBOS `ReplayVerifier` adapter (`Q06-08`, `Q06-09`).
/// Subcommands:
///   dbos-replay verify --entry <entry.json> [--receipt <receipt.json>] --tree <oid> --toolchain <sha256> --result <verdict> --level <L0..L3>

///|
fn main {
  let args = @env.args()
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    println("Usage:")
    println(
      "  dbos-replay verify --entry <entry.json> [--receipt <receipt.json>] --tree <oid> --toolchain <sha256> --result <verdict> --level <L0..L3>",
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
  let mut result_s = ""
  let mut level_s = ""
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
    } else if a == "--result" && i + 1 < args.length() {
      result_s = args[i + 1]
      i = i + 2
    } else if a == "--level" && i + 1 < args.length() {
      level_s = args[i + 1]
      i = i + 2
    } else {
      println("error: unknown argument: " + a)
      @env.exit(2)
    }
  }
  if entry_path == "" || tree == "" || toolchain == "" || result_s == "" || level_s == "" {
    println("error: verify requires --entry, --tree, --toolchain, --result, and --level")
    @env.exit(2)
  }
  let entry_json = @fs.read_file_to_string(entry_path) catch {
    err => {
      println("error: failed to read entry: " + @debug.to_string(err))
      @env.exit(1)
      ""
    }
  }
  let receipt_bytes : Bytes? = if receipt_path != "" {
    let b = @fs.read_file_to_bytes(receipt_path) catch {
      err => {
        println("error: failed to read receipt: " + @debug.to_string(err))
        @env.exit(1)
        Bytes::make(0, b'\x00')
      }
    }
    Some(b)
  } else {
    None
  }
  let entry = match @dbos.parse_dbos_entry_json(entry_json, receipt_bytes) {
    Ok(e) => e
    Err(msg) => {
      println("DBOS REPLAY failed: " + msg)
      @env.exit(1)
      abort("unreachable")
    }
  }
  let adapter = @dbos.DbosReplayAdapter::new(agenda_id="cli-agenda")
  match adapter.record_entry(entry) {
    Ok(_) => ()
    Err(msg) => {
      println("DBOS REPLAY failed: " + msg)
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
  let claim : @rt.ReplayClaim = {
    tree_oid: tree,
    toolchain_digest: toolchain,
    subject: entry.row,
    command: ["dbos-replay"],
    expected_result: expected_status,
    expected_level: level_s,
    evidence_receipt_sha256: entry.evidence_receipt_sha256,
  }
  match @rt.verify_replay_via_interface(adapter, claim) {
    Ok(out) => {
      println("DBOS REPLAY passed: " + @debug.to_string(out))
    }
    Err(msg) => {
      println("DBOS REPLAY failed: " + msg)
      @env.exit(1)
    }
  }
  // Also cross-check through `@ev.ReplayVerifier` trait directly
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
    row: entry.row,
    method_name: entry.method_name,
    backend: entry.backend,
    evidence_receipt_sha256: entry.evidence_receipt_sha256,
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
}
