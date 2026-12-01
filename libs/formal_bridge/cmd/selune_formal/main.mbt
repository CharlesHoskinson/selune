///|
/// Native CLI (`selune_formal`) for `hoskinson/formal_bridge`.
/// Commands:
///   selune_formal probe [--json]
///   selune_formal dogfood [--out PATH] [--repo-root DIR]
///   selune_formal verify [--manifest PATH] [--replay] [--repo-root DIR] <receipt.json>
///   selune_formal refresh-production-pins [--manifest PATH] [--repo-root DIR]

///|
fn print_usage() -> Unit {
  @fb.write_stderr_line("Usage:")
  @fb.write_stderr_line("  selune_formal probe [--json]")
  @fb.write_stderr_line("  selune_formal dogfood [--out PATH] [--repo-root DIR]")
  @fb.write_stderr_line("  selune_formal verify --manifest PATH [--replay] [--repo-root DIR] <receipt.json>")
  @fb.write_stderr_line("  selune_formal refresh-production-pins [--manifest PATH] [--repo-root DIR]")
}

///|
fn cmd_probe(args : Array[String]) -> Int {
  let mut as_json = false
  for i = 2; i < args.length(); i = i + 1 {
    if args[i] == "--json" {
      as_json = true
    } else {
      @fb.write_stderr_line("unknown option for probe: \{args[i]}")
      return 2
    }
  }
  let paths = @fb.ToolPaths::default()
  let probes = @fb.probe_all_host_tools(paths)
  let ts = @fb.current_utc_timestamp_iso8601()
  if as_json {
    println(@fb.tool_probes_to_json(probes, ts))
  } else {
    println("selune_formal host tool probe (\{ts})")
    for p in probes {
      let state = if p.available { "AVAILABLE  " } else { "UNAVAILABLE" }
      let ver = if p.version.length() > 0 { p.version } else { "-" }
      println("  \{p.tool} [\{p.backend.canonical_name()}] \{state} (\{p.binary}) :: \{ver}")
    }
  }
  0
}

///|
fn default_manifest_full_path(repo_root : String) -> String {
  if repo_root == "." || repo_root.length() == 0 {
    @fb.DEFAULT_RELEASE_MANIFEST_PATH
  } else {
    "\{repo_root}/\{@fb.DEFAULT_RELEASE_MANIFEST_PATH}"
  }
}

///|
fn cmd_dogfood(args : Array[String]) -> Int {
  let mut out_path = ""
  let mut repo_root = ""
  let mut i = 2
  while i < args.length() {
    if args[i] == "--out" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing PATH after --out")
        return 2
      }
      out_path = args[i + 1]
      i = i + 2
    } else if args[i] == "--repo-root" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing DIR after --repo-root")
        return 2
      }
      repo_root = args[i + 1]
      i = i + 2
    } else {
      @fb.write_stderr_line("unknown option for dogfood: \{args[i]}")
      return 2
    }
  }
  let resolved_root = if repo_root.length() > 0 {
    repo_root
  } else {
    match @fb.detect_repo_root(out_path) {
      Ok(r) => r
      Err(e) => {
        @fb.write_stderr_line("FAIL: \{e}")
        return 1
      }
    }
  }
  let paths : @fb.ToolPaths = {
    ..@fb.ToolPaths::default(),
    work_dir: @fb.ToolPaths::default().work_dir + "-dogfood",
  }
  let bundle = @fb.run_silverfire_dogfood_bundle(paths, resolved_root)
  let json = bundle.to_canonical_json()
  let def_manifest = default_manifest_full_path(resolved_root)
  let verify_res = if @fb.file_exists_host(def_manifest) {
    match @fb.load_release_manifest_from_disk(def_manifest) {
      Ok(manifest) =>
        @fb.verify_receipt_bundle_on_disk_with_manifest(json, manifest, resolved_root)
      Err(e) => Err(e)
    }
  } else {
    @fb.verify_receipt_bundle_on_disk(json, resolved_root)
  }
  if out_path.length() > 0 {
    match @fb.write_text_file_host(out_path, json) {
      Ok(_) => ()
      Err(e) => {
        @fb.write_stderr_line("failed to write receipt to \{out_path}: \{e}")
        return 1
      }
    }
  } else {
    println(json)
  }
  match verify_res {
    Ok(summary) => {
      if out_path.length() > 0 {
        let digest = @fb.sha256_utf8_hex(json)
        println(
          "OK wrote \{out_path} sha256=\{digest} positive=\{summary.positive_proved}/\{summary.positive_total} (lean_L3=\{summary.lean_l3_proved}, llvm_ct_L2=\{summary.llvm_ct_l2_proved}) negative_refuted=\{summary.negative_refuted}/\{summary.negative_total} external_unavailable=\{summary.external_unavailable}/\{summary.external_total} disk_hashes_verified=\{summary.disk_hashes_verified} manifest_verified=\{summary.manifest_obligations_verified} production_sources_verified=\{summary.production_sources_verified}",
        )
      }
      0
    }
    Err(e) => {
      @fb.write_stderr_line("FAIL dogfood verification rejected: \{e}")
      1
    }
  }
}

///|
fn cmd_verify(args : Array[String]) -> Int {
  let mut path = ""
  let mut manifest_path = ""
  let mut repo_root = ""
  let mut do_replay = false
  let mut i = 2
  while i < args.length() {
    if args[i] == "--manifest" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing PATH after --manifest")
        return 2
      }
      manifest_path = args[i + 1]
      i = i + 2
    } else if args[i] == "--repo-root" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing DIR after --repo-root")
        return 2
      }
      repo_root = args[i + 1]
      i = i + 2
    } else if args[i] == "--replay" {
      do_replay = true
      i = i + 1
    } else if path.length() == 0 {
      path = args[i]
      i = i + 1
    } else {
      @fb.write_stderr_line("unexpected argument for verify: \{args[i]}")
      return 2
    }
  }
  if path.length() == 0 {
    @fb.write_stderr_line("verify requires <receipt.json>")
    return 2
  }
  if manifest_path.length() == 0 {
    @fb.write_stderr_line(
      "REJECTED: --manifest <path> is mandatory; receipt-only verification is forbidden",
    )
    return 1
  }
  let resolved_root = if repo_root.length() > 0 {
    repo_root
  } else {
    match @fb.detect_repo_root(path) {
      Ok(r) => r
      Err(e) => {
        @fb.write_stderr_line("REJECTED: \{e}")
        return 1
      }
    }
  }
  let content = match @fb.read_text_file_host(path) {
    Ok(s) => s
    Err(e) => {
      @fb.write_stderr_line("REJECTED: failed to read \{path}: \{e}")
      return 1
    }
  }
  let manifest = match @fb.load_release_manifest_from_disk(manifest_path) {
    Ok(m) => m
    Err(e) => {
      @fb.write_stderr_line("REJECTED \{path}: \{e}")
      return 1
    }
  }
  let verify_res = if do_replay {
    let replay_paths : @fb.ToolPaths = {
      ..@fb.ToolPaths::default(),
      work_dir: @fb.ToolPaths::default().work_dir + "-replay",
    }
    @fb.verify_and_replay_bundle(content, manifest, resolved_root, replay_paths)
  } else {
    @fb.verify_receipt_bundle_on_disk_with_manifest(content, manifest, resolved_root)
  }

  match verify_res {
    Ok(summary) => {
      let digest = @fb.sha256_utf8_hex(content)
      println(
        "VERIFIED \{path} sha256=\{digest} positive=\{summary.positive_proved}/\{summary.positive_total} (lean_L3=\{summary.lean_l3_proved}, llvm_ct_L2=\{summary.llvm_ct_l2_proved}) negative_refuted=\{summary.negative_refuted}/\{summary.negative_total} external_unavailable=\{summary.external_unavailable}/\{summary.external_total} disk_hashes_verified=\{summary.disk_hashes_verified} manifest_verified=\{summary.manifest_obligations_verified} production_sources_verified=\{summary.production_sources_verified} replayed=\{summary.replayed_obligations}",
      )
      0
    }
    Err(e) => {
      @fb.write_stderr_line("REJECTED \{path}: \{e}")
      1
    }
  }
}

///|
fn cmd_refresh_production_pins(args : Array[String]) -> Int {
  let mut manifest_path = ""
  let mut repo_root = ""
  let mut i = 2
  while i < args.length() {
    if args[i] == "--manifest" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing PATH after --manifest")
        return 2
      }
      manifest_path = args[i + 1]
      i = i + 2
    } else if args[i] == "--repo-root" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing DIR after --repo-root")
        return 2
      }
      repo_root = args[i + 1]
      i = i + 2
    } else {
      @fb.write_stderr_line("unknown option for refresh-production-pins: \{args[i]}")
      return 2
    }
  }
  let resolved_root = if repo_root.length() > 0 {
    repo_root
  } else {
    match @fb.detect_repo_root(manifest_path) {
      Ok(r) => r
      Err(e) => {
        @fb.write_stderr_line("FAIL: \{e}")
        return 1
      }
    }
  }
  let target_manifest = if manifest_path.length() > 0 {
    manifest_path
  } else {
    default_manifest_full_path(resolved_root)
  }
  match @fb.refresh_manifest_production_pins_on_disk(target_manifest, resolved_root) {
    Ok(updated) => {
      println("REFRESHED \{target_manifest} production_sources=\{updated.length()}")
      for ps in updated {
        println("  \{ps.source_id} \{ps.target_path} sha256=\{ps.expected_sha256}")
      }
      0
    }
    Err(e) => {
      @fb.write_stderr_line("FAIL refresh-production-pins: \{e}")
      1
    }
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @fb.exit_process(2)
    return
  }
  let sub = args[1]
  let rc = if sub == "probe" {
    cmd_probe(args)
  } else if sub == "dogfood" {
    cmd_dogfood(args)
  } else if sub == "verify" {
    cmd_verify(args)
  } else if sub == "refresh-production-pins" || sub == "--refresh-production-pins" {
    cmd_refresh_production_pins(args)
  } else if sub == "--help" || sub == "-h" || sub == "help" {
    print_usage()
    0
  } else {
    @fb.write_stderr_line("unknown command: \{sub}")
    print_usage()
    2
  }
  if rc != 0 {
    @fb.exit_process(rc)
  }
}
