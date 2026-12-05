///|
/// Pure MoonBit repo-local SIM memory metric collectors (invoked via `llm-wiki/tools/wiki-tool sim collect`).
/// Supports live working-tree checks and `--since`/`--until` git window-scoped collection (S6),
/// real bounded Veil BFS verification (S7), full-repo MoonBit RC1 manifest DSL checks (S8),
/// dynamic `toolchain.lock` + live `libs/` count drift checks (S9), and strict `held_out_tests/` exclusion (S19).

///|
let builtin_metric_names : Array[String] = [
  "moon_manifest_syntax_errors", "stale_metric_drift_count", "veil_mc_unbounded_oom",
  "wcag_contrast_failures",
]

///|
struct CollectWindow {
  since : String?
  until : String?
  window_commits : Int
  target_rev : String?
  use_git_snapshot : Bool
  scope : String
  insufficient_coverage : Bool
  coverage_reason : String
}

///|
fn should_skip_scan_dir(name : String) -> Bool {
  name == "_build" ||
  name == ".mooncakes" ||
  name == ".git" ||
  name == "node_modules" ||
  name == "target" ||
  name == "vendor" ||
  name == "held_out_tests" ||
  name == ".agentic" ||
  name == ".venv" ||
  name == "dist"
}

///|
fn path_has_skipped_segment(rel_path : String) -> Bool {
  for seg in @core.split_by_code(rel_path, 47) {
    if should_skip_scan_dir(seg) {
      return true
    }
  }
  @core.references_held_out_tests(rel_path)
}

///|
/// Resolve a `--since`/`--until` collection window against git history using canonical UTC
/// instants and a conservative whole-second coverage contract:
/// - Both endpoints are parsed into full-precision UTC instants so equivalent timestamps with
///   numeric timezone offsets (`±HH:MM`) select the exact same window.
/// - Because git commit timestamps have whole-second resolution, a fractional `--since`
///   rounds UP to `ceil(start)` so commits strictly before `start` are never included, while
///   `--until` floors to `floor(end)` so commits after `end` are never included.
/// - If endpoints are malformed, inverted (`end < start`), or collapse to `ceil(start) > floor(end)`
///   (sub-second window unresolvable by git's 1s clock), returns `insufficient_coverage = true`.
fn resolve_collect_window(
  repo_root : String,
  since : String?,
  until : String?,
) -> CollectWindow {
  let has_since = match since {
    Some(s) => @core.trim(s).length() > 0
    None => false
  }
  let has_until = match until {
    Some(u) => @core.trim(u).length() > 0
    None => false
  }
  let git_root_opt = git_toplevel_opt(repo_root)
  if !has_since && !has_until {
    let head_rev = match git_root_opt {
      Some(groot) => {
        let (rc, out, _) = run_git(groot, ["rev-parse", "--short", "HEAD"])
        if rc == 0 && @core.trim(out).length() > 0 {
          Some(@core.trim(out))
        } else {
          None
        }
      }
      None => None
    }
    return {
      since: None,
      until: None,
      window_commits: 0,
      target_rev: head_rev,
      use_git_snapshot: false,
      scope: "working_tree",
      insufficient_coverage: false,
      coverage_reason: "",
    }
  }
  let since_inst : @core.SimInstant? = match since {
    Some(s) =>
      if @core.trim(s).length() > 0 {
        match @core.parse_iso_instant(s) {
          Some(inst) => Some(inst)
          None =>
            return {
              since,
              until,
              window_commits: 0,
              target_rev: None,
              use_git_snapshot: false,
              scope: "insufficient_coverage",
              insufficient_coverage: true,
              coverage_reason: "invalid --since timestamp '" +
              @core.trim(s) +
              "'",
            }
        }
      } else {
        None
      }
    None => None
  }
  let until_inst : @core.SimInstant? = match until {
    Some(u) =>
      if @core.trim(u).length() > 0 {
        match @core.parse_iso_instant(u) {
          Some(inst) => Some(inst)
          None =>
            return {
              since,
              until,
              window_commits: 0,
              target_rev: None,
              use_git_snapshot: false,
              scope: "insufficient_coverage",
              insufficient_coverage: true,
              coverage_reason: "invalid --until timestamp '" +
              @core.trim(u) +
              "'",
            }
        }
      } else {
        None
      }
    None => None
  }
  let since_canon = since_inst.map(fn(i) { i.format_utc_canonical() })
  let until_canon = until_inst.map(fn(i) { i.format_utc_canonical() })
  match (since_inst, until_inst) {
    (Some(si), Some(ui)) =>
      if @core.compare_iso_instants(ui, si) < 0 {
        return {
          since: since_canon,
          until: until_canon,
          window_commits: 0,
          target_rev: None,
          use_git_snapshot: false,
          scope: "insufficient_coverage",
          insufficient_coverage: true,
          coverage_reason: "window end '" +
          ui.format_utc_canonical() +
          "' precedes start '" +
          si.format_utc_canonical() +
          "'",
        }
      }
    _ => ()
  }
  let git_since_sec_opt : Int64? = match since_inst {
    Some(si) =>
      match si.ceil_epoch_sec() {
        Some(sec) => Some(sec)
        None =>
          return {
            since: since_canon,
            until: until_canon,
            window_commits: 0,
            target_rev: None,
            use_git_snapshot: false,
            scope: "insufficient_coverage",
            insufficient_coverage: true,
            coverage_reason: "window start '" +
            si.format_utc_canonical() +
            "' exceeds supported UTC range",
          }
      }
    None => None
  }
  let git_until_sec_opt : Int64? = until_inst.map(fn(ui) { ui.epoch_sec })
  match (git_since_sec_opt, git_until_sec_opt) {
    (Some(s_sec), Some(u_sec)) =>
      if s_sec > u_sec {
        return {
          since: since_canon,
          until: until_canon,
          window_commits: 0,
          target_rev: None,
          use_git_snapshot: false,
          scope: "insufficient_coverage",
          insufficient_coverage: true,
          coverage_reason: "collector whole-second git clock cannot cover sub-second window " +
          since_canon.unwrap_or("") +
          ".." +
          until_canon.unwrap_or(""),
        }
      }
    _ => ()
  }
  let git_root = match git_root_opt {
    Some(r) => r
    None =>
      return {
        since: since_canon,
        until: until_canon,
        window_commits: 0,
        target_rev: None,
        use_git_snapshot: false,
        scope: "working_tree_no_git",
        insufficient_coverage: false,
        coverage_reason: "",
      }
  }
  let log_args : Array[String] = ["log", "--format=%H"]
  match git_since_sec_opt {
    Some(s_sec) => log_args.push("--since=" + @core.format_epoch_sec_utc(s_sec))
    None => ()
  }
  match git_until_sec_opt {
    Some(u_sec) => log_args.push("--until=" + @core.format_epoch_sec_utc(u_sec))
    None => ()
  }
  let (lrc, lout, _) = run_git(git_root, log_args)
  let commits : Array[String] = []
  if lrc == 0 {
    for ln in @core.split_lines(lout) {
      let t = @core.trim(ln)
      if t.length() > 0 {
        commits.push(t)
      }
    }
  }
  let window_commits = commits.length()
  let mut snap_rev : String? = if commits.length() > 0 {
    Some(commits[0])
  } else {
    None
  }
  match git_until_sec_opt {
    Some(u_sec) =>
      if snap_rev is None {
        let (rrc, rout, _) = run_git(git_root, [
          "rev-list",
          "-1",
          "--before=" + @core.format_epoch_sec_utc(u_sec),
          "HEAD",
        ])
        if rrc == 0 && @core.trim(rout).length() > 0 {
          snap_rev = Some(@core.trim(rout))
        }
      }
    None => ()
  }
  let (hrc, head_full_out, _) = run_git(git_root, ["rev-parse", "HEAD"])
  let head_full = if hrc == 0 { @core.trim(head_full_out) } else { "" }
  let (htrc, head_ct_out, _) = run_git(git_root, [
    "show",
    "-s",
    "--format=%ct",
    "HEAD",
  ])
  let head_epoch_opt : Int64? = if htrc == 0 {
    @core.parse_int64_opt(@core.trim(head_ct_out))
  } else {
    None
  }
  // If `snap_rev` differs from HEAD, or if `until` explicitly specifies an earlier commit,
  // inspect the git snapshot at `snap_rev`. Otherwise measure the live working tree.
  let use_snap = match snap_rev {
    Some(rev) =>
      if head_full.length() > 0 && rev != head_full {
        true
      } else {
        match (git_until_sec_opt, head_epoch_opt) {
          (Some(ue), Some(hct)) => ue < hct - 3600L
          _ => false
        }
      }
    None => false
  }
  let display_rev = match snap_rev {
    Some(r) => Some(if r.length() > 12 { @core.slice(r, 0, 12) } else { r })
    None =>
      if head_full.length() > 0 {
        Some(if head_full.length() > 12 { @core.slice(head_full, 0, 12) } else { head_full })
      } else {
        None
      }
  }
  let scope = if use_snap {
    "window_git_snapshot"
  } else {
    "window_working_tree"
  }
  {
    since: since_canon,
    until: until_canon,
    window_commits,
    target_rev: if use_snap { snap_rev } else { display_rev },
    use_git_snapshot: use_snap,
    scope,
    insufficient_coverage: false,
    coverage_reason: "",
  }
}

///|
fn git_show_file_opt(
  repo_root : String,
  rev : String,
  rel_path : String,
) -> String? {
  let (rc, out, _) = run_git(repo_root, ["show", rev + ":" + rel_path])
  if rc == 0 {
    Some(out)
  } else {
    None
  }
}

///|
/// Scan the entire repository (skipping `_build`, `.mooncakes`, `.git`, `node_modules`,
/// `vendor`, `held_out_tests`, etc.) for legacy `moon.mod.json` / `moon.pkg.json` manifests
/// and legacy/invalid syntax in `moon.mod` / `moon.pkg` (including inline `deps = [...]`).
fn count_manifest_errors_rec(dir : String) -> Int {
  let mut bad = 0
  for name in fs_list_dir_sorted(dir) {
    if should_skip_scan_dir(name) {
      continue
    }
    let child = @core.path_join(dir, name)
    if fs_is_dir(child) {
      bad = bad + count_manifest_errors_rec(child)
    } else if name == "moon.mod.json" || name == "moon.pkg.json" {
      bad = bad + 1
    } else if name == "moon.mod" || name == "moon.pkg" {
      match fs_read_string_opt(child) {
        Some(txt) => bad = bad + @core.check_moon_manifest_dsl(name, txt)
        None => bad = bad + 1
      }
    }
  }
  bad
}

///|
fn measure_moon_manifest_syntax_errors_at_rev(
  repo_root : String,
  rev : String,
) -> Int {
  let (rc, out, _) = run_git(repo_root, ["ls-tree", "-r", "--name-only", rev])
  if rc != 0 {
    return count_manifest_errors_rec(repo_root)
  }
  let mut bad = 0
  for raw_p in @core.split_lines(out) {
    let rel = @core.trim(raw_p)
    if rel.length() == 0 || path_has_skipped_segment(rel) {
      continue
    }
    let base = @core.path_basename(rel)
    if base == "moon.mod.json" || base == "moon.pkg.json" {
      bad = bad + 1
    } else if base == "moon.mod" || base == "moon.pkg" {
      match git_show_file_opt(repo_root, rev, rel) {
        Some(txt) => bad = bad + @core.check_moon_manifest_dsl(base, txt)
        None => bad = bad + 1
      }
    }
  }
  bad
}

///|
fn measure_moon_manifest_syntax_errors(repo_root : String) -> Int {
  if !fs_is_dir(repo_root) {
    return 0
  }
  count_manifest_errors_rec(repo_root)
}

///|
fn find_quint_bin() -> String {
  let from_path = host_which("quint")
  if from_path.length() > 0 {
    return from_path
  }
  let mise_shim = expand_home("~/.local/share/mise/shims/quint")
  if host_is_executable(mise_shim) {
    return mise_shim
  }
  let local_bin = expand_home("~/.local/bin/quint")
  if host_is_executable(local_bin) {
    return local_bin
  }
  ""
}

///|
/// Execute an external verification command inside a memory-capped `systemd-run --user --scope`
/// and optional `timeout <sec>` when available, falling back to direct execution only if no
/// user systemd bus exists.
fn run_capture_capped(
  argv : Array[String],
  cwd : String,
  timeout_sec? : Int = 90,
  mem_max? : String = "6G",
) -> (Int, String, String) {
  let timeout_bin = host_which("timeout")
  let inner : Array[String] = if timeout_sec > 0 && timeout_bin.length() > 0 {
    let arr : Array[String] = [timeout_bin, timeout_sec.to_string()]
    for a in argv {
      arr.push(a)
    }
    arr
  } else {
    argv
  }
  let srun = host_which("systemd-run")
  let has_runtime_dir = match @env.get_env_var("XDG_RUNTIME_DIR") {
    Some(d) => d.length() > 0
    None => false
  }
  if srun.length() > 0 && has_runtime_dir {
    let capped : Array[String] = [
      srun,
      "--user",
      "--scope",
      "-p",
      "MemoryMax=" + mem_max,
      "-p",
      "MemorySwapMax=1G",
      "--",
    ]
    for a in inner {
      capped.push(a)
    }
    let (rc, out, err) = run_capture(capped, cwd)
    if rc != 0 &&
      (
        @core.index_of(err, "Failed to connect to bus", 0) >= 0 ||
        @core.index_of(err, "Failed to allocate", 0) >= 0
      ) {
      return run_capture(inner, cwd)
    }
    return (rc, out, err)
  }
  run_capture(inner, cwd)
}

///|
/// Live verification collector for `veil_mc_unbounded_oom` (S7):
/// 1. Verifies `spec/cell_lifecycle_test.qnt` defines a finite `mcStateBound` operator
///    inside `module cell_lifecycle_mc` bounding both `staleCasRefusals` and `.version`.
/// 2. Verifies `spec/cell_lifecycle_proofs.lean` binds `cell_lifecycle.qnt` with 0 `sorry`/`admit`.
/// 3. Executes real `quint typecheck spec/cell_lifecycle_test.qnt` (memory-capped).
/// 4. Executes real bounded Veil BFS (`quint verify spec/cell_lifecycle_test.qnt --backend veil
///    --main cell_lifecycle_mc --state-constraints mcStateBound --invariants invAllSafety`)
///    under `systemd-run` 6G memory cap and 90s timeout.
/// Reports OOM, timeout, invariant violation, or any non-zero exit as `1`, and clean pass as `0`.
fn measure_veil_mc_unbounded_oom(repo_root : String) -> Int {
  let spec_dir = @core.path_join(repo_root, "spec")
  let qnt_path = @core.path_join(spec_dir, "cell_lifecycle_test.qnt")
  let lean_path = @core.path_join(spec_dir, "cell_lifecycle_proofs.lean")
  if @core.check_veil_mc_text(fs_read_string_opt(qnt_path)) != 0 {
    return 1
  }
  if @core.check_lean_proof_no_sorry(fs_read_string_opt(lean_path)) != 0 {
    return 1
  }
  let quint = find_quint_bin()
  if quint.length() == 0 {
    return 1
  }
  let (tc_rc, _, _) = run_capture_capped(
    [quint, "typecheck", "spec/cell_lifecycle_test.qnt"],
    repo_root,
    timeout_sec=30,
    mem_max="4G",
  )
  if tc_rc != 0 {
    return 1
  }
  let (veil_rc, veil_out, veil_err) = run_capture_capped(
    [
      quint, "verify", "spec/cell_lifecycle_test.qnt", "--backend", "veil",
      "--main", "cell_lifecycle_mc", "--state-constraints", "mcStateBound",
      "--invariants", "invAllSafety",
    ],
    repo_root,
    timeout_sec=90,
    mem_max="6G",
  )
  if veil_rc != 0 {
    return 1
  }
  let combined = veil_out + "\n" + veil_err
  if @core.index_of(combined, "[ok]", 0) < 0 &&
    @core.index_of(combined, "No violation found", 0) < 0 {
    return 1
  }
  0
}

///|
fn measure_veil_mc_unbounded_oom_at_rev(
  repo_root : String,
  rev : String,
) -> Int {
  let qnt_opt = git_show_file_opt(repo_root, rev, "spec/cell_lifecycle_test.qnt")
  let lean_opt = git_show_file_opt(
    repo_root, rev, "spec/cell_lifecycle_proofs.lean",
  )
  if @core.check_veil_mc_text(qnt_opt) != 0 {
    return 1
  }
  if @core.check_lean_proof_no_sorry(lean_opt) != 0 {
    return 1
  }
  // Extract spec files from `rev` into a temporary directory and run bounded Veil there
  let cell_opt = git_show_file_opt(repo_root, rev, "spec/cell_lifecycle.qnt")
  match (host_mkdtemp("wiki-veil-snap-"), qnt_opt, lean_opt) {
    (Some(tmp), Some(qnt), Some(lean)) => {
      let sp = @core.path_join(tmp, "spec")
      ignore(fs_write_string(@core.path_join(sp, "cell_lifecycle_test.qnt"), qnt))
      ignore(fs_write_string(@core.path_join(sp, "cell_lifecycle_proofs.lean"), lean))
      match cell_opt {
        Some(c) => ignore(fs_write_string(@core.path_join(sp, "cell_lifecycle.qnt"), c))
        None => ()
      }
      let res = measure_veil_mc_unbounded_oom(tmp)
      host_rm_rf(tmp)
      res
    }
    _ => 1
  }
}

///|
fn measure_wcag_contrast_failures(repo_root : String) -> Int {
  let tokens_path = @core.path_join(
    @core.path_join(@core.path_join(repo_root, "docs"), "brand"),
    "tokens.json",
  )
  match fs_read_string_opt(tokens_path) {
    Some(text) => @core.wcag_contrast_failures_from_json(text)
    None => 1
  }
}

///|
fn measure_wcag_contrast_failures_at_rev(
  repo_root : String,
  rev : String,
) -> Int {
  match git_show_file_opt(repo_root, rev, "docs/brand/tokens.json") {
    Some(text) => @core.wcag_contrast_failures_from_json(text)
    None => 1
  }
}

///|
fn count_live_libs_modules(repo_root : String) -> Int {
  let libs_dir = @core.path_join(repo_root, "libs")
  if !fs_is_dir(libs_dir) {
    return 0
  }
  let mut count = 0
  for name in fs_list_dir_sorted(libs_dir) {
    if should_skip_scan_dir(name) {
      continue
    }
    let sub = @core.path_join(libs_dir, name)
    if fs_is_dir(sub) && fs_is_file(@core.path_join(sub, "moon.mod")) {
      count = count + 1
    }
  }
  count
}

///|
fn is_historical_or_excluded_drift_doc(rel_path : String) -> Bool {
  rel_path == "docs/README-GAPS.md" ||
  rel_path == "docs/README-GAPS-PROGRESS.md" ||
  rel_path == "docs/SELUNE-IMPROVEMENTS-LOG.md" ||
  rel_path == "llm-wiki/wiki/log.md" ||
  rel_path == "llm-wiki/wiki/sources/toolchain-lock.md" ||
  rel_path.has_prefix("llm-wiki/sim/") ||
  @core.references_held_out_tests(rel_path)
}

///|
/// Collect canonical live documentation files to scan for metric/version drift (S9):
/// `README.md` (read-only), `docs/*.md`, `site/*.html`, and key `llm-wiki/` synthesis pages,
/// excluding historical audit/gap logs and `held_out_tests/`.
fn collect_drift_doc_paths(repo_root : String) -> Array[String] {
  let out : Array[String] = []
  if fs_is_file(@core.path_join(repo_root, "README.md")) {
    out.push("README.md")
  }
  let docs_dir = @core.path_join(repo_root, "docs")
  for name in fs_list_dir_sorted(docs_dir) {
    if name.has_suffix(".md") {
      let rel = "docs/" + name
      if !is_historical_or_excluded_drift_doc(rel) {
        out.push(rel)
      }
    }
  }
  let site_dir = @core.path_join(repo_root, "site")
  for name in fs_list_dir_sorted(site_dir) {
    if name.has_suffix(".html") {
      let rel = "site/" + name
      if !is_historical_or_excluded_drift_doc(rel) {
        out.push(rel)
      }
    }
  }
  for rel in [
    "llm-wiki/CLAUDE.md",
    "llm-wiki/wiki/overview.md",
    "llm-wiki/wiki/syntheses/WorkstreamStatus.md",
  ] {
    if fs_is_file(@core.path_join(repo_root, rel)) {
      out.push(rel)
    }
  }
  out
}

///|
fn measure_stale_metric_drift_count(repo_root : String) -> Int {
  let lock_text = match
    fs_read_string_opt(@core.path_join(repo_root, "toolchain.lock")) {
    Some(t) => t
    None => ""
  }
  let pins = @core.parse_toolchain_lock_pins(lock_text)
  let live_libs = count_live_libs_modules(repo_root)
  let mut drift = 0
  for rel in collect_drift_doc_paths(repo_root) {
    match fs_read_string_opt(@core.path_join(repo_root, rel)) {
      Some(txt) => {
        let hits = @core.check_doc_metric_drift(rel, txt, pins, live_libs)
        drift = drift + hits.length()
      }
      None => ()
    }
  }
  drift
}

///|
fn measure_stale_metric_drift_count_at_rev(
  repo_root : String,
  rev : String,
) -> Int {
  let lock_text = match git_show_file_opt(repo_root, rev, "toolchain.lock") {
    Some(t) => t
    None => ""
  }
  let pins = @core.parse_toolchain_lock_pins(lock_text)
  let (rc, out, _) = run_git(repo_root, ["ls-tree", "-r", "--name-only", rev])
  if rc != 0 {
    return measure_stale_metric_drift_count(repo_root)
  }
  let mut live_libs = 0
  let doc_paths : Array[String] = []
  for raw_p in @core.split_lines(out) {
    let rel = @core.trim(raw_p)
    if rel.length() == 0 || path_has_skipped_segment(rel) {
      continue
    }
    if rel.has_prefix("libs/") && rel.has_suffix("/moon.mod") {
      let parts = @core.split_by_code(rel, 47)
      if parts.length() == 3 {
        live_libs = live_libs + 1
      }
    }
    if !is_historical_or_excluded_drift_doc(rel) &&
      (
        rel == "README.md" ||
        (rel.has_prefix("docs/") &&
          rel.has_suffix(".md") &&
          @core.split_by_code(rel, 47).length() == 2) ||
        (rel.has_prefix("site/") &&
          rel.has_suffix(".html") &&
          @core.split_by_code(rel, 47).length() == 2) ||
        rel == "llm-wiki/CLAUDE.md" ||
        rel == "llm-wiki/wiki/overview.md" ||
        rel == "llm-wiki/wiki/syntheses/WorkstreamStatus.md"
      ) {
      doc_paths.push(rel)
    }
  }
  let mut drift = 0
  for rel in doc_paths {
    match git_show_file_opt(repo_root, rev, rel) {
      Some(txt) => {
        let hits = @core.check_doc_metric_drift(rel, txt, pins, live_libs)
        drift = drift + hits.length()
      }
      None => ()
    }
  }
  drift
}

///|
fn collect_builtin_metric_windowed(
  repo_root : String,
  name : String,
  win : CollectWindow,
) -> Int? {
  if win.use_git_snapshot {
    match win.target_rev {
      Some(rev) =>
        match name {
          "moon_manifest_syntax_errors" =>
            Some(measure_moon_manifest_syntax_errors_at_rev(repo_root, rev))
          "veil_mc_unbounded_oom" =>
            Some(measure_veil_mc_unbounded_oom_at_rev(repo_root, rev))
          "wcag_contrast_failures" =>
            Some(measure_wcag_contrast_failures_at_rev(repo_root, rev))
          "stale_metric_drift_count" =>
            Some(measure_stale_metric_drift_count_at_rev(repo_root, rev))
          _ => None
        }
      None => collect_builtin_metric(repo_root, name)
    }
  } else {
    collect_builtin_metric(repo_root, name)
  }
}

///|
fn collect_builtin_metric(repo_root : String, name : String) -> Int? {
  match name {
    "moon_manifest_syntax_errors" =>
      Some(measure_moon_manifest_syntax_errors(repo_root))
    "veil_mc_unbounded_oom" => Some(measure_veil_mc_unbounded_oom(repo_root))
    "wcag_contrast_failures" => Some(measure_wcag_contrast_failures(repo_root))
    "stale_metric_drift_count" =>
      Some(measure_stale_metric_drift_count(repo_root))
    _ => None
  }
}

///|
fn collect_all_builtin_metrics_windowed(
  repo_root : String,
  win : CollectWindow,
) -> Array[(String, Int)] {
  let out : Array[(String, Int)] = []
  for name in builtin_metric_names {
    match collect_builtin_metric_windowed(repo_root, name, win) {
      Some(v) => out.push((name, v))
      None => ()
    }
  }
  out
}
