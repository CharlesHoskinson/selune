///|
/// Native CLI (`selune_formal`) for `hoskinson/formal_bridge`.
/// Commands:
///   selune_formal probe [--json] [--lean-bin PATH] [--cbmc-bin PATH] [--clang-bin PATH] [--z3-bin PATH] [--cvc5-bin PATH]
///   selune_formal dogfood [--manifest PATH] [--out PATH] [--repo-root DIR] [--work-dir DIR] [--lean-bin PATH] [--cbmc-bin PATH] [--clang-bin PATH] [--z3-bin PATH] [--cvc5-bin PATH]
///   selune_formal run-manifest --manifest PATH [--out PATH] [--repo-root DIR] [--work-dir DIR] [--lean-bin PATH] [--cbmc-bin PATH] [--clang-bin PATH] [--z3-bin PATH] [--cvc5-bin PATH]
///   selune_formal verify --manifest PATH [--replay] [--repo-root DIR] [--work-dir DIR] [--lean-bin PATH] [--cbmc-bin PATH] [--clang-bin PATH] [--z3-bin PATH] [--cvc5-bin PATH] <receipt.json>
///   selune_formal refresh-production-pins [--manifest PATH] [--repo-root DIR]
///   selune_formal quint-run --model PATH --main MOD --invariant INV [--invariant ...] [--witness WIT ...] [--mutant PATH ...] --seed N [--max-samples N] [--max-steps N] [--row ROW] [--tree SHA] [--quint-bin BIN] [--strict-mutants|--no-strict-mutants] [--dirty-count N] [--release-gate]
///   selune_formal prove-all --model PATH --main MOD --invariant INV [--invariant ...] [--witness WIT ...] [--mutant PATH ...] --seed N [--max-samples N] [--max-steps N] [--row ROW] [--tree SHA] [--quint-bin BIN] [--strict-mutants|--no-strict-mutants] [--dirty-count N] [--release-gate]

///|
fn print_usage() -> Unit {
  @fb.write_stderr_line("Usage:")
  @fb.write_stderr_line(
    "  selune_formal probe [--json] [--lean-bin BIN] [--cbmc-bin BIN] [--clang-bin BIN] [--z3-bin BIN] [--cvc5-bin BIN]",
  )
  @fb.write_stderr_line(
    "  selune_formal dogfood [--manifest PATH] [--out PATH] [--repo-root DIR] [--work-dir DIR] [--lean-bin BIN] [--cbmc-bin BIN] [--clang-bin BIN] [--z3-bin BIN] [--cvc5-bin BIN]",
  )
  @fb.write_stderr_line(
    "  selune_formal run-manifest --manifest PATH [--out PATH] [--repo-root DIR] [--work-dir DIR] [--lean-bin BIN] [--cbmc-bin BIN] [--clang-bin BIN] [--z3-bin BIN] [--cvc5-bin BIN]",
  )
  @fb.write_stderr_line(
    "  selune_formal verify --manifest PATH [--replay] [--repo-root DIR] [--work-dir DIR] [--lean-bin BIN] [--cbmc-bin BIN] [--clang-bin BIN] [--z3-bin BIN] [--cvc5-bin BIN] <receipt.json>",
  )
  @fb.write_stderr_line(
    "  selune_formal refresh-production-pins [--manifest PATH] [--repo-root DIR]",
  )
  @fb.write_stderr_line(
    "  selune_formal quint-run --model PATH --main MOD --invariant INV [--witness WIT] [--mutant PATH] --seed N [--max-samples N] [--max-steps N] [--row ROW] [--tree SHA] [--quint-bin BIN] [--strict-mutants|--no-strict-mutants] [--dirty-count N] [--release-gate]",
  )
  @fb.write_stderr_line(
    "  selune_formal prove-all --model PATH --main MOD --invariant INV [--witness WIT] [--mutant PATH] --seed N [--max-samples N] [--max-steps N] [--row ROW] [--tree SHA] [--quint-bin BIN] [--strict-mutants|--no-strict-mutants] [--dirty-count N] [--release-gate]",
  )
}

///|
/// Parse common tool/work-dir override flags at `args[idx]`, returning `(consumed, updated_paths)`
/// or `Err(msg)` if a flag is missing its value. Returns `Ok((0, paths))` if `args[idx]` is not a tool flag.
fn try_parse_tool_flag(
  args : Array[String],
  idx : Int,
  paths : @fb.ToolPaths,
) -> Result[(Int, @fb.ToolPaths), String] {
  let flag = args[idx]
  if flag == "--work-dir" {
    if idx + 1 >= args.length() {
      return Err("missing DIR after --work-dir")
    }
    Ok((2, { ..paths, work_dir: args[idx + 1] }))
  } else if flag == "--lean-bin" {
    if idx + 1 >= args.length() {
      return Err("missing PATH after --lean-bin")
    }
    Ok((2, { ..paths, lean_bin: args[idx + 1] }))
  } else if flag == "--cbmc-bin" {
    if idx + 1 >= args.length() {
      return Err("missing PATH after --cbmc-bin")
    }
    Ok((2, { ..paths, cbmc_bin: args[idx + 1] }))
  } else if flag == "--clang-bin" {
    if idx + 1 >= args.length() {
      return Err("missing PATH after --clang-bin")
    }
    Ok((2, { ..paths, clang_bin: args[idx + 1] }))
  } else if flag == "--z3-bin" {
    if idx + 1 >= args.length() {
      return Err("missing PATH after --z3-bin")
    }
    Ok((2, { ..paths, z3_bin: args[idx + 1] }))
  } else if flag == "--cvc5-bin" {
    if idx + 1 >= args.length() {
      return Err("missing PATH after --cvc5-bin")
    }
    Ok((2, { ..paths, cvc5_bin: args[idx + 1] }))
  } else {
    Ok((0, paths))
  }
}

///|
fn cmd_probe(args : Array[String]) -> Int {
  let mut as_json = false
  let mut paths = @fb.default_tool_paths_host()
  let mut i = 2
  while i < args.length() {
    if args[i] == "--json" {
      as_json = true
      i = i + 1
    } else {
      match try_parse_tool_flag(args, i, paths) {
        Err(msg) => {
          @fb.write_stderr_line(msg)
          return 2
        }
        Ok((consumed, next_paths)) =>
          if consumed > 0 {
            paths = next_paths
            i = i + consumed
          } else {
            @fb.write_stderr_line("unknown option for probe: \{args[i]}")
            return 2
          }
      }
    }
  }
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
fn cmd_run_manifest(args : Array[String], require_manifest : Bool) -> Int {
  let mut manifest_path = ""
  let mut out_path = ""
  let mut repo_root = ""
  let mut paths = @fb.default_tool_paths_host()
  let mut work_dir_explicit = false
  let mut i = 2
  while i < args.length() {
    if args[i] == "--manifest" {
      if i + 1 >= args.length() {
        @fb.write_stderr_line("missing PATH after --manifest")
        return 2
      }
      manifest_path = args[i + 1]
      i = i + 2
    } else if args[i] == "--out" {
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
      if args[i] == "--work-dir" {
        work_dir_explicit = true
      }
      match try_parse_tool_flag(args, i, paths) {
        Err(msg) => {
          @fb.write_stderr_line(msg)
          return 2
        }
        Ok((consumed, next_paths)) =>
          if consumed > 0 {
            paths = next_paths
            i = i + consumed
          } else {
            @fb.write_stderr_line("unknown option for \{args[1]}: \{args[i]}")
            return 2
          }
      }
    }
  }
  if require_manifest && manifest_path.length() == 0 {
    @fb.write_stderr_line("run-manifest requires --manifest <path>")
    return 2
  }
  let resolved_root = if repo_root.length() > 0 {
    repo_root
  } else {
    let hint = if manifest_path.length() > 0 { manifest_path } else { out_path }
    match @fb.detect_repo_root(hint) {
      Ok(r) => r
      Err(e) => {
        @fb.write_stderr_line("FAIL: \{e}")
        return 1
      }
    }
  }
  let eff_paths : @fb.ToolPaths = if work_dir_explicit {
    paths
  } else {
    { ..paths, work_dir: @fb.default_work_dir("selune-formal-work") }
  }
  let (json, verify_res) = if manifest_path.length() > 0 {
    let manifest = match @fb.load_release_manifest_from_disk(manifest_path) {
      Ok(m) => m
      Err(e) => {
        @fb.write_stderr_line("FAIL loading manifest \{manifest_path}: \{e}")
        return 1
      }
    }
    let manifest_disk_sha = match @fb.sha256_file_host(manifest_path) {
      Ok(h) => h
      Err(e) => {
        @fb.write_stderr_line("FAIL hashing manifest \{manifest_path}: \{e}")
        return 1
      }
    }
    let bundle = match @fb.run_manifest_bundle(
      manifest,
      manifest_disk_sha,
      eff_paths,
      resolved_root,
    ) {
      Ok(b) => b
      Err(e) => {
        @fb.write_stderr_line("FAIL running manifest \{manifest_path}: \{e}")
        return 1
      }
    }
    let j = bundle.to_canonical_json()
    let vr = match @fb.verify_receipt_manifest_sha256(j, manifest_disk_sha) {
      Ok(_) => @fb.verify_receipt_bundle_on_disk_with_manifest(j, manifest, resolved_root)
      Err(e) => Err(e)
    }
    (j, vr)
  } else {
    let bundle = @fb.run_silverfire_dogfood_bundle(eff_paths, resolved_root)
    let j = bundle.to_canonical_json()
    let def_manifest = default_manifest_full_path(resolved_root)
    let vr = if @fb.file_exists_host(def_manifest) {
      match @fb.load_release_manifest_from_disk(def_manifest) {
        Ok(manifest) =>
          @fb.verify_receipt_bundle_on_disk_with_manifest(j, manifest, resolved_root)
        Err(e) => Err(e)
      }
    } else {
      @fb.verify_receipt_bundle_on_disk(j, resolved_root)
    }
    (j, vr)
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
          "OK wrote \{out_path} sha256=\{digest} all_gates_passed=\{summary.all_gates_passed} positive=\{summary.positive_proved}/\{summary.positive_total} (lean_L3=\{summary.lean_l3_proved}, llvm_ct_L2=\{summary.llvm_ct_l2_proved}) negative_refuted=\{summary.negative_refuted}/\{summary.negative_total} external_unavailable=\{summary.external_unavailable}/\{summary.external_total} disk_hashes_verified=\{summary.disk_hashes_verified} manifest_verified=\{summary.manifest_obligations_verified} production_sources_verified=\{summary.production_sources_verified}",
        )
      }
      0
    }
    Err(e) => {
      @fb.write_stderr_line("FAIL verification rejected: \{e}")
      1
    }
  }
}

///|
fn cmd_dogfood(args : Array[String]) -> Int {
  cmd_run_manifest(args, false)
}

///|
fn cmd_verify(args : Array[String]) -> Int {
  let mut path = ""
  let mut manifest_path = ""
  let mut repo_root = ""
  let mut do_replay = false
  let mut paths = @fb.default_tool_paths_host()
  let mut work_dir_explicit = false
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
    } else {
      if args[i] == "--work-dir" {
        work_dir_explicit = true
      }
      match try_parse_tool_flag(args, i, paths) {
        Err(msg) => {
          @fb.write_stderr_line(msg)
          return 2
        }
        Ok((consumed, next_paths)) =>
          if consumed > 0 {
            paths = next_paths
            i = i + consumed
          } else if path.length() == 0 && !args[i].has_prefix("-") {
            path = args[i]
            i = i + 1
          } else {
            @fb.write_stderr_line("unexpected argument for verify: \{args[i]}")
            return 2
          }
      }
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
  let manifest_disk_sha = match @fb.sha256_file_host(manifest_path) {
    Ok(h) => h
    Err(e) => {
      @fb.write_stderr_line("REJECTED \{path}: failed to hash manifest \{manifest_path}: \{e}")
      return 1
    }
  }
  match @fb.verify_receipt_manifest_sha256(content, manifest_disk_sha) {
    Ok(_) => ()
    Err(e) => {
      @fb.write_stderr_line("REJECTED \{path}: \{e}")
      return 1
    }
  }
  let verify_res = if do_replay {
    let replay_paths : @fb.ToolPaths = if work_dir_explicit {
      paths
    } else {
      { ..paths, work_dir: @fb.default_work_dir("selune-formal-work") }
    }
    @fb.verify_and_replay_bundle(content, manifest, resolved_root, replay_paths)
  } else {
    @fb.verify_receipt_bundle_on_disk_with_manifest(content, manifest, resolved_root)
  }

  match verify_res {
    Ok(summary) => {
      let digest = @fb.sha256_utf8_hex(content)
      println(
        "VERIFIED \{path} sha256=\{digest} all_gates_passed=\{summary.all_gates_passed} positive=\{summary.positive_proved}/\{summary.positive_total} (lean_L3=\{summary.lean_l3_proved}, llvm_ct_L2=\{summary.llvm_ct_l2_proved}) negative_refuted=\{summary.negative_refuted}/\{summary.negative_total} external_unavailable=\{summary.external_unavailable}/\{summary.external_total} disk_hashes_verified=\{summary.disk_hashes_verified} manifest_verified=\{summary.manifest_obligations_verified} production_sources_verified=\{summary.production_sources_verified} replayed=\{summary.replayed_obligations}",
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
fn parse_nonneg_int_cli(s : String) -> Result[Int, String] {
  if s.length() == 0 {
    return Err("expected non-negative integer, got empty string")
  }
  let mut acc = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return Err("invalid non-negative integer: " + s)
    }
    acc = acc * 10 + (ch.to_int() - 48)
  }
  Ok(acc)
}

fn strip_flag_prefix(arg : String, prefix : String) -> String? {
  if !arg.has_prefix(prefix) {
    return None
  }
  let sb = StringBuilder(capacity=arg.length() - prefix.length())
  for i = prefix.length(); i < arg.length(); i = i + 1 {
    sb.write_char(Int::unsafe_to_char(arg.code_unit_at(i).to_int()))
  }
  Some(sb.to_string())
}

///|
fn parse_dirty_paths_arg(val : String) -> Array[String] {
  let trimmed = val.trim().to_owned()
  if trimmed.length() == 0 || trimmed == "0" || trimmed == "none" {
    return []
  }
  let out : Array[String] = []
  let sb = StringBuilder()
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == 0x2C {
      let item = sb.to_string().trim().to_owned()
      sb.reset()
      if item.length() > 0 {
        out.push(item)
      }
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  let last = sb.to_string().trim().to_owned()
  if last.length() > 0 {
    out.push(last)
  }
  out
}

///|
/// Unified live production entry point for `selune_formal quint-run` and
/// `selune_formal prove-all` (`W2-03` / `W2-17` / `Q04-04` / `Q04-09`).
/// Requires an explicit deterministic `--seed`, resolves live git `HEAD^{tree}`
/// and `git status --porcelain` (rejecting placeholder or contradictory flags),
/// constructs `QuintBackendPlugin::new`, registers it in `BackendRegistry`,
/// and executes `run_prove_all` + gate evaluation.
fn cmd_prove_all_or_quint(args : Array[String], require_release_default : Bool) -> Int {
  let mut model_path = ""
  let mut repo_hint = ""
  let mut main_module = ""
  let invariants : Array[String] = []
  let witnesses : Array[String] = []
  let mutants : Array[String] = []
  let mut seed_opt : Int? = None
  let mut max_samples = @fb.DEFAULT_QUINT_MAX_SAMPLES
  let mut max_steps = @fb.DEFAULT_QUINT_MAX_STEPS
  let mut strict_mutants = true
  let mut quint_bin = "quint"
  let mut tool_id = "quint-unified"
  let mut row = "Q04-09"
  let mut tree_override : String? = None
  let mut dirty_count_override : Int? = None
  let mut dirty_paths_override : Array[String]? = None
  let mut is_release_gate = require_release_default
  let mut timeout_s = 120
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--model" && i + 1 < args.length() {
      model_path = args[i + 1]
      i = i + 2
    } else if a == "--repo" && i + 1 < args.length() {
      repo_hint = args[i + 1]
      i = i + 2
    } else if a == "--main" && i + 1 < args.length() {
      main_module = args[i + 1]
      i = i + 2
    } else if a == "--invariant" && i + 1 < args.length() {
      invariants.push(args[i + 1])
      i = i + 2
    } else if a == "--witness" && i + 1 < args.length() {
      witnesses.push(args[i + 1])
      i = i + 2
    } else if a == "--mutant" && i + 1 < args.length() {
      mutants.push(args[i + 1])
      i = i + 2
    } else if a == "--seed" && i + 1 < args.length() {
      match parse_nonneg_int_cli(args[i + 1]) {
        Ok(v) => seed_opt = Some(v)
        Err(e) => {
          @fb.write_stderr_line("FAIL: --seed " + e)
          return 2
        }
      }
      i = i + 2
    } else if a == "--max-samples" && i + 1 < args.length() {
      match parse_nonneg_int_cli(args[i + 1]) {
        Ok(v) => max_samples = v
        Err(e) => {
          @fb.write_stderr_line("FAIL: --max-samples " + e)
          return 2
        }
      }
      i = i + 2
    } else if a == "--max-steps" && i + 1 < args.length() {
      match parse_nonneg_int_cli(args[i + 1]) {
        Ok(v) => max_steps = v
        Err(e) => {
          @fb.write_stderr_line("FAIL: --max-steps " + e)
          return 2
        }
      }
      i = i + 2
    } else if a == "--timeout" && i + 1 < args.length() {
      match parse_nonneg_int_cli(args[i + 1]) {
        Ok(v) => timeout_s = v
        Err(e) => {
          @fb.write_stderr_line("FAIL: --timeout " + e)
          return 2
        }
      }
      i = i + 2
    } else if a == "--strict-mutants" {
      strict_mutants = true
      i = i + 1
    } else if a == "--no-strict-mutants" {
      strict_mutants = false
      i = i + 1
    } else if a == "--quint-bin" && i + 1 < args.length() {
      quint_bin = args[i + 1]
      i = i + 2
    } else if a == "--tool-id" && i + 1 < args.length() {
      tool_id = args[i + 1]
      i = i + 2
    } else if a == "--row" && i + 1 < args.length() {
      row = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = Some(args[i + 1])
      i = i + 2
    } else if strip_flag_prefix(a, "--tree=") is Some(v) {
      tree_override = Some(v)
      i = i + 1
    } else if (a == "--dirty-count" || a == "--dirty") && i + 1 < args.length() {
      match parse_nonneg_int_cli(args[i + 1]) {
        Ok(v) => dirty_count_override = Some(v)
        Err(e) => {
          @fb.write_stderr_line("FAIL: " + a + " " + e)
          return 2
        }
      }
      i = i + 2
    } else if strip_flag_prefix(a, "--dirty-count=") is Some(v) {
      match parse_nonneg_int_cli(v) {
        Ok(n) => dirty_count_override = Some(n)
        Err(e) => {
          @fb.write_stderr_line("FAIL: --dirty-count " + e)
          return 2
        }
      }
      i = i + 1
    } else if strip_flag_prefix(a, "--dirty=") is Some(v) {
      match parse_nonneg_int_cli(v) {
        Ok(n) => dirty_count_override = Some(n)
        Err(e) => {
          @fb.write_stderr_line("FAIL: --dirty " + e)
          return 2
        }
      }
      i = i + 1
    } else if a == "--dirty-path" && i + 1 < args.length() {
      let arr = match dirty_paths_override {
        Some(xs) => xs
        None => []
      }
      arr.push(args[i + 1])
      dirty_paths_override = Some(arr)
      i = i + 2
    } else if a == "--dirty-paths" && i + 1 < args.length() {
      let arr = match dirty_paths_override {
        Some(xs) => xs
        None => []
      }
      for p in parse_dirty_paths_arg(args[i + 1]) {
        arr.push(p)
      }
      dirty_paths_override = Some(arr)
      i = i + 2
    } else if strip_flag_prefix(a, "--dirty-paths=") is Some(v) {
      let arr = match dirty_paths_override {
        Some(xs) => xs
        None => []
      }
      for p in parse_dirty_paths_arg(v) {
        arr.push(p)
      }
      dirty_paths_override = Some(arr)
      i = i + 1
    } else if a == "--release-gate" {
      is_release_gate = true
      i = i + 1
    } else if a == "--stage-gate" {
      is_release_gate = false
      i = i + 1
    } else {
      @fb.write_stderr_line("unknown option: \{a}")
      return 2
    }
  }
  let seed = match seed_opt {
    Some(s) => s
    None => {
      @fb.write_stderr_line(
        "FAIL: explicit deterministic --seed <N> is required for unified Quint execution (W2-03)",
      )
      return 2
    }
  }
  match tree_override {
    Some(t) =>
      if !@fb.is_valid_git_tree_sha(t) {
        @fb.write_stderr_line(
          "FAIL: invalid or all-zero placeholder --tree OID: " + t + " (W2-17)",
        )
        return 2
      }
    None => ()
  }
  let cfg = @fb.QuintPluginConfig::new(
    model_path~,
    main_module~,
    invariants~,
    reachability_witnesses=witnesses,
    mutant_paths=mutants,
    seed~,
    max_samples~,
    max_steps~,
    strict_mutants~,
    quint_bin~,
    mode=@fb.QuintUnifiedAll,
  )
  match cfg.validate() {
    Ok(_) => ()
    Err(e) => {
      @fb.write_stderr_line("FAIL quint config: \{e.to_string()}")
      return 2
    }
  }
  // W2-17: Independently resolve canonical git root of --model, EVERY --mutant,
  // and optional --repo (rejecting cross-repo / outside-git inputs fail-closed)
  // BEFORE resolving live HEAD^{tree}, git status --porcelain, and issuing receipts!
  let live_git = match
    @fb.resolve_and_validate_prove_all_git_workspace_host(
      model_path,
      mutants,
      repo_hint~,
    ) {
    Ok(st) => st
    Err(e) => {
      @fb.write_stderr_line("FAIL live git resolution (W2-17): " + e)
      return 2
    }
  }
  let resolved_git = match
    @fb.reconcile_live_git_overrides(
      live_git,
      tree_override~,
      dirty_count_override~,
      dirty_paths_override~,
    ) {
    Ok(st) => st
    Err(e) => {
      @fb.write_stderr_line("FAIL override contradiction (W2-17): " + e.to_string())
      return 2
    }
  }
  let tree = resolved_git.tree_oid
  let dirty_count = resolved_git.dirty_count
  let dirty_paths = resolved_git.dirty_paths
  let plugin = @fb.QuintBackendPlugin::new(
    tool_id~,
    config=cfg,
    declared_max=@fb.LatticeLevel::TierL1,
    executor=@fb.execute_quint_plugin_live,
  )
  let registry = @fb.BackendRegistry::new()
  match registry.register(plugin) {
    Ok(_) => ()
    Err(e) => {
      @fb.write_stderr_line("FAIL plugin registration: \{e.to_string()}")
      return 1
    }
  }
  let reads : Array[@fb.BackendReadEntry] = []
  match @fb.sha256_file_host(model_path) {
    Ok(h) => reads.push({ path: model_path, sha256: h })
    Err(_) => ()
  }
  for mp in mutants {
    match @fb.sha256_file_host(mp) {
      Ok(h) => reads.push({ path: mp, sha256: h })
      Err(_) => ()
    }
  }
  let checker_digest = @fb.sha256_utf8_hex(
    "selune_formal:quint_plugin:" + cfg.config_sha256(),
  )
  let toolchain_digest = @fb.sha256_utf8_hex("quint:" + quint_bin)
  let plan : @fb.ProveAllPlan = {
    tree,
    dirty_count,
    dirty_paths,
    toolchain_digest,
    items: [
      {
        row,
        backend_tool_id: tool_id,
        method_name: "quint-unified-all",
        mode: @fb.BackendMode::ModeSimulation,
        target_path: model_path,
        checker_digest,
        limits: { timeout_s, memory_mb: None, cpu_cores: None },
        reads,
      },
    ],
  }
  let report = match @fb.run_prove_all(registry, plan) {
    Ok(r) => r
    Err(e) => {
      @fb.write_stderr_line("FAIL prove-all: \{e.to_string()}")
      return 1
    }
  }
  let required = [(row, tool_id)]
  let gate = if is_release_gate {
    @fb.evaluate_release_gate(report, required, registry)
  } else {
    @fb.evaluate_stage_gate(report, required, registry)
  }
  println(report.to_canonical_json())
  if gate.gate_passes {
    0
  } else {
    for r in gate.reasons {
      @fb.write_stderr_line("GATE REJECT: \{r}")
    }
    1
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
  } else if sub == "run-manifest" {
    cmd_run_manifest(args, true)
  } else if sub == "verify" {
    cmd_verify(args)
  } else if sub == "refresh-production-pins" || sub == "--refresh-production-pins" {
    cmd_refresh_production_pins(args)
  } else if sub == "quint-run" {
    cmd_prove_all_or_quint(args, false)
  } else if sub == "prove-all" {
    cmd_prove_all_or_quint(args, true)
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
