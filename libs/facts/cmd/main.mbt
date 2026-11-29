///|
/// Pure MoonBit 1.0 RC1 Native CLI for `hoskinson/agentic_facts`.
/// Replaces `fact_store.py`, `index_workspace.py`, `schema_codecs.py`, and `test_fact_store.py`.

///|
fn print_usage() -> Unit {
  println("Usage: facts-cli <command> [options]")
  println("Commands:")
  println("  init --store <dir> [--ddl <sql>]")
  println("  write-shard --store <dir> <shard.json>")
  println("  publish --store <dir> --revision <rev> --toolchain <tc> [--shard pkg=sha256:...] [--hmac-key <k>] [--key-id <id>] [--parent-revision <rev>]")
  println("  index-workspace --repo <dir> --store <dir> [--commit <git-ref>] [--toolchain <tc>] [--hmac-key <k>]")
  println("  find --store <dir> --revision <rev> [--name <q>] [--package <p>] [--kind <k>]")
  println("  deps --store <dir> --revision <rev> --def-id <id> [--direction out|in] [--depth N] [--provenance <p>]")
  println("  dependents --store <dir> --revision <rev> --def-id <id> [--depth N] [--provenance <p>]")
  println("  impact --store <dir> --revision <rev> --def-id <id> [--depth N]")
  println("  evidence --store <dir> [--record <evidence.json>] [--candidate <id>] [--closure <cl>] [--obligation <ob>]")
  println("  gc-overlays --store <dir> [--now <unix_s>]")
  println("  export-snapshot --store <dir> --revision <rev> [--output <path>]")
  println("  validate-json <json_file> [--schema <schema_id>]")
  println("  self-test")
}

///|
fn parse_int64_opt(s : String) -> Int64? {
  if s.length() == 0 {
    return None
  }
  let chars = s.to_array()
  let mut neg = false
  let mut idx = 0
  if chars[0] == '-' {
    neg = true
    idx = 1
  }
  if idx >= chars.length() {
    return None
  }
  let mut acc = 0L
  while idx < chars.length() {
    let c = chars[idx]
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
    idx = idx + 1
  }
  Some(if neg { -acc } else { acc })
}

///|
fn parse_int_or(s : String, fallback : Int) -> Int {
  match parse_int64_opt(s) {
    Some(v) => v.to_int()
    None => fallback
  }
}

///|
fn parse_cli_args(args : Array[String]) -> (String, Map[String, String], Array[String], Array[String]) {
  // Returns (subcmd, last_flag_val, repeated_shards, positionals)
  let flags : Map[String, String] = Map([])
  let shards : Array[String] = []
  let positionals : Array[String] = []
  let mut subcmd = ""
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--shard" && i + 1 < args.length() {
      shards.push(args[i + 1])
      i = i + 2
    } else if a == "--require-jsonschema" || a == "--help" || a == "-h" {
      flags.set(a, "true")
      i = i + 1
    } else if a == "--internal-mp-worker" {
      subcmd = a
      i = i + 1
    } else if a.has_prefix("--") && i + 1 < args.length() {
      flags.set(a, args[i + 1])
      i = i + 2
    } else if subcmd.length() == 0 {
      subcmd = a
      i = i + 1
    } else {
      positionals.push(a)
      i = i + 1
    }
  }
  (subcmd, flags, shards, positionals)
}

///|
fn run_cli(args : Array[String]) -> Int {
  if !host_is_native() {
    println("ERROR: facts-cli requires the native target")
    return 1
  }
  let (cmd, flags, shard_args, pos) = parse_cli_args(args)
  if cmd.length() == 0 || flags.contains("--help") || flags.contains("-h") {
    print_usage()
    return if cmd.length() == 0 { 1 } else { 0 }
  }
  let ddl_override = flags.get("--ddl")

  try {
    match cmd {
      "--internal-mp-worker" => {
        if pos.length() < 2 {
          raise Fact("Usage: --internal-mp-worker <store> <rounds>")
        }
        run_mp_worker(pos[0], parse_int_or(pos[1], 5))
        0
      }
      "self-test" => {
        run_all_self_tests()
        0
      }
      "validate-json" => {
        if pos.length() < 1 {
          raise Fact("validate-json requires <json_file>")
        }
        let fp = pos[0]
        let raw = match host_read_file_string(fp) {
          Some(s) => s
          None => raise IoError("Cannot read file: \{fp}")
        }
        let doc = @json.parse(raw) catch { err => raise Fact("Invalid JSON: \{err}") }
        let schema_id = @facts.validate_v1_json(doc, expected_schema?=flags.get("--schema")) catch {
          err => raise Fact("\{err}")
        }
        let out : Map[String, Json] = Map([])
        out.set("status", Json::string("valid"))
        out.set("schema", Json::string(schema_id))
        out.set("file", Json::string(fp))
        println(@facts.canonical_json_string(Json::object(out)))
        0
      }
      "index-workspace" => {
        let repo = match flags.get("--repo") {
          Some(r) => r
          None => raise Fact("index-workspace requires --repo <dir>")
        }
        let store_dir = match flags.get("--store") {
          Some(s) => s
          None => raise Fact("index-workspace requires --store <dir>")
        }
        let tc = flags.get("--toolchain").unwrap_or(default_toolchain_digest)
        let summary = index_workspace_cmd(
          repo,
          store_dir,
          toolchain_digest=tc,
          commit?=flags.get("--commit"),
          hmac_key?=flags.get("--hmac-key"),
          ddl_override?,
        )
        println(@facts.canonical_json_string(summary))
        0
      }
      _ => {
        let store_dir = match flags.get("--store") {
          Some(s) => s
          None => raise Fact("--store <dir> is required for '\{cmd}'")
        }
        let store = SqliteFactStore::open(store_dir, ddl_override?)
        defer store.close()
        match cmd {
            "init" => {
              let out : Map[String, Json] = Map([])
              out.set("status", Json::string("ok"))
              out.set("store", Json::string(store_dir))
              println(@facts.canonical_json_string(Json::object(out)))
            }
            "write-shard" => {
              if pos.length() < 1 {
                raise Fact("write-shard requires <shard_file>")
              }
              let raw = match host_read_file_string(pos[0]) {
                Some(s) => s
                None => raise IoError("Cannot read shard file: \{pos[0]}")
              }
              let doc = @json.parse(raw) catch { err => raise Fact("Invalid JSON: \{err}") }
              let (dig, wrote) = store.write_shard(doc)
              let out : Map[String, Json] = Map([])
              out.set("shard_digest", Json::string(dig))
              out.set("wrote_new", Json::boolean(wrote))
              println(@facts.canonical_json_string(Json::object(out)))
            }
            "publish" => {
              let rev = match flags.get("--revision") {
                Some(r) => r
                None => raise Fact("publish requires --revision")
              }
              let tc = match flags.get("--toolchain") {
                Some(t) => t
                None => raise Fact("publish requires --toolchain")
              }
              let pairs : Array[(String, String)] = []
              for item in shard_args {
                match item.find("=") {
                  Some(eq_i) =>
                    pairs.push((item[:eq_i].to_owned(), item[eq_i + 1:].to_owned()))
                  None => raise Fact("Invalid --shard '\{item}', expected pkg=sha256:...")
                }
              }
              let man = store.publish_manifest(
                rev,
                tc,
                pairs,
                parent_revision?=flags.get("--parent-revision"),
                hmac_key?=flags.get("--hmac-key"),
                key_id=flags.get("--key-id").unwrap_or("publish-pipeline-v1"),
              )
              println(@facts.canonical_json_string(man))
            }
            "find" => {
              let rev = match flags.get("--revision") {
                Some(r) => r
                None => raise Fact("find requires --revision")
              }
              let res = store.find_definitions(
                rev,
                name?=flags.get("--name"),
                package_filter?=flags.get("--package"),
                kind?=flags.get("--kind"),
              )
              println(@facts.canonical_json_string(Json::array(res)))
            }
            "deps" | "dependents" => {
              let rev = match flags.get("--revision") {
                Some(r) => r
                None => raise Fact("\{cmd} requires --revision")
              }
              let def_id = match flags.get("--def-id") {
                Some(d) => d
                None => raise Fact("\{cmd} requires --def-id")
              }
              let dir = if cmd == "dependents" {
                "in"
              } else {
                flags.get("--direction").unwrap_or("out")
              }
              let depth = parse_int_or(flags.get("--depth").unwrap_or("3"), 3)
              let prov_filter : Array[String]? = match flags.get("--provenance") {
                Some(p) => Some([p])
                None => None
              }
              let res = store.traverse_edges(
                rev,
                def_id,
                dir,
                max_depth=depth,
                provenance_filter?=prov_filter,
              )
              println(@facts.canonical_json_string(Json::array(res)))
            }
            "impact" => {
              let rev = match flags.get("--revision") {
                Some(r) => r
                None => raise Fact("impact requires --revision")
              }
              let def_id = match flags.get("--def-id") {
                Some(d) => d
                None => raise Fact("impact requires --def-id")
              }
              let depth = parse_int_or(flags.get("--depth").unwrap_or("4"), 4)
              let res = store.compute_impact(rev, def_id, max_depth=depth)
              println(@facts.canonical_json_string(res))
            }
            "evidence" =>
              match flags.get("--record") {
                Some(ev_path) => {
                  let raw = match host_read_file_string(ev_path) {
                    Some(s) => s
                    None => raise IoError("Cannot read evidence file: \{ev_path}")
                  }
                  let doc = @json.parse(raw) catch { err => raise Fact("Invalid JSON: \{err}") }
                  let eid = store.record_evidence(doc)
                  let out : Map[String, Json] = Map([])
                  out.set("evidence_id", Json::string(eid))
                  out.set("status", Json::string("recorded"))
                  println(@facts.canonical_json_string(Json::object(out)))
                }
                None => {
                  let rows = store.query_evidence(
                    candidate?=flags.get("--candidate"),
                    closure_digest?=flags.get("--closure"),
                    obligation?=flags.get("--obligation"),
                  )
                  println(@facts.canonical_json_string(Json::array(rows)))
                }
              }
            "gc-overlays" => {
              let now_opt = match flags.get("--now") {
                Some(s) => parse_int64_opt(s)
                None => None
              }
              let (exp_cnt, gc_cnt) = store.expire_and_gc_overlays(now_unix_s?=now_opt)
              let out : Map[String, Json] = Map([])
              out.set("expired_overlays", Json::number(exp_cnt.to_double()))
              out.set("gc_shards", Json::number(gc_cnt.to_double()))
              println(@facts.canonical_json_string(Json::object(out)))
            }
            "export-snapshot" => {
              let rev = match flags.get("--revision") {
                Some(r) => r
                None => raise Fact("export-snapshot requires --revision")
              }
              let snap = store.export_revision_snapshot(rev)
              let text = @facts.canonical_json_string(snap) + "\n"
              match flags.get("--output") {
                Some(out_path) => {
                  if !host_atomic_write_string(out_path, text) {
                    raise IoError("Failed writing snapshot to \{out_path}")
                  }
                  println("Wrote snapshot to \{out_path}")
                }
                None => println(text)
              }
            }
            _ => raise Fact("Unknown command: '\{cmd}'")
        }
        0
      }
    }
  } catch {
    err => {
      println("ERROR: \{err}")
      1
    }
  }
}

///|
fn main {
  let code = run_cli(@env.args())
  if code != 0 {
    host_exit(code)
  }
}
