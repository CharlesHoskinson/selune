///|
/// Pure MoonBit repo-local SIM metric collectors replacing `selune_metrics.py`.

///|
let builtin_metric_names : Array[String] = [
  "moon_manifest_syntax_errors", "stale_metric_drift_count", "veil_mc_unbounded_oom",
  "wcag_contrast_failures",
]

///|
fn count_legacy_manifests_rec(dir : String) -> Int {
  let mut bad = 0
  for name in fs_list_dir_sorted(dir) {
    if name == "_build" || name == ".mooncakes" {
      continue
    }
    let child = @core.path_join(dir, name)
    if fs_is_dir(child) {
      bad = bad + count_legacy_manifests_rec(child)
    } else if name == "moon.mod.json" || name == "moon.pkg.json" {
      bad = bad + 1
    }
  }
  bad
}

///|
fn measure_moon_manifest_syntax_errors(repo_root : String) -> Int {
  let libs = @core.path_join(repo_root, "libs")
  if !fs_is_dir(libs) {
    return 0
  }
  count_legacy_manifests_rec(libs)
}

///|
fn measure_veil_mc_unbounded_oom(repo_root : String) -> Int {
  let qnt = @core.path_join(
    @core.path_join(repo_root, "spec"),
    "cell_lifecycle_test.qnt",
  )
  @core.check_veil_mc_text(fs_read_string_opt(qnt))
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
fn measure_stale_metric_drift_count(repo_root : String) -> Int {
  let facts = fs_read_string_opt(
    @core.path_join(@core.path_join(repo_root, "docs"), "TOOLCHAIN-FACTS.md"),
  )
  let lock = fs_read_string_opt(@core.path_join(repo_root, "toolchain.lock"))
  let arch = fs_read_string_opt(
    @core.path_join(
      @core.path_join(repo_root, "docs"),
      "ARCHITECTURE-INFRASTRUCTURE.md",
    ),
  )
  @core.check_stale_markers(facts, lock, arch)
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
fn collect_all_builtin_metrics(repo_root : String) -> Array[(String, Int)] {
  let out : Array[(String, Int)] = []
  for name in builtin_metric_names {
    match collect_builtin_metric(repo_root, name) {
      Some(v) => out.push((name, v))
      None => ()
    }
  }
  out
}
