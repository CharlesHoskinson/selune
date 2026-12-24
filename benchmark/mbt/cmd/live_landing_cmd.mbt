///|
/// Prepared-Plan Live CLI Landing Arm (B3) — measures deterministic end-to-end
/// `agentic context build -> propose -> validate -> commit` landing throughput, context pack bytes,
/// and fail-closed stale-read rejection across all 9 canonical LedgerFlow tasks using prepared
/// semantic edit plans on an isolated scratch Git copy of `beta-app/ledgerflow`, plus 1 strict
/// stale-read negative control. Stochastic live-LLM agent task completion and multi-turn token
/// spend are outside deterministic CI and require an external model driver.

///|
priv struct LiveEditSpec {
  find_name : String
  find_pkg : String
  edit_op : String
  file : String
  old_text : String
  replacement : String
  new_body : String
  context_task : String
}

///|
fn locate_agentic_cli(workspace_dir : String) -> String? {
  let cands = [
    path_join(workspace_dir, "libs/cli/_build/native/release/build/hoskinson/agentic_cli/cmd/cmd.exe"),
    path_join(workspace_dir, "libs/cli/_build/native/release/build/cmd/cmd.exe"),
    path_join(workspace_dir, "libs/cli/bin/agentic"),
    path_join(workspace_dir, "bin/agentic"),
  ]
  for c in cands {
    if host_is_file(c) {
      return Some(c)
    }
  }
  None
}

///|
fn json_get_str(obj : Json, key : String) -> String? {
  match obj {
    Object(m) =>
      match m.get(key) {
        Some(String(s)) => Some(s)
        _ => None
      }
    _ => None
  }
}

///|
fn json_get_bool(obj : Json, key : String) -> Bool? {
  match obj {
    Object(m) =>
      match m.get(key) {
        Some(True) => Some(true)
        Some(False) => Some(false)
        _ => None
      }
    _ => None
  }
}

///|
fn json_get_first_str_in_arr(obj : Json, key : String) -> String {
  match obj {
    Object(m) =>
      match m.get(key) {
        Some(Array(arr)) =>
          for item in arr {
            match item {
              String(s) => if s.length() > 0 { return s }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  ""
}

///|
fn json_has_nonempty_arr(obj : Json, key : String) -> Bool {
  match obj {
    Object(m) =>
      match m.get(key) {
        Some(Array(arr)) => arr.length() > 0
        _ => false
      }
    _ => false
  }
}

///|
fn json_has_error_field(obj : Json) -> Bool {
  match obj {
    Object(m) => {
      let has_err = match m.get("error") {
        Some(String(s)) => s.length() > 0
        Some(Null) | None => false
        Some(_) => true
      }
      let ok_false = match m.get("ok") {
        Some(False) => true
        _ => false
      }
      has_err || ok_false
    }
    _ => true
  }
}

///|
/// Resolve a target definition's `(logical_id, interface_digest, body_digest)` from `agentic find --name`.
fn find_def_logical_and_digests(
  cli_bin : String,
  repo_dir : String,
  find_name : String,
  find_pkg : String,
  env : Array[(String, String)],
) -> Result[(String, String, String), String] {
  let plain = match find_name.rev_find("::") {
    Some(i) => find_name.clamped_view(start=i + 2).to_owned()
    None => find_name
  }
  let res = run_cmd(
    [cli_bin, "--repo", repo_dir, "find", "--name", plain],
    repo_dir,
    extra_env=env,
    timeout_ms=30000L,
  )
  if res.rc != 0 {
    return Err("agentic find failed (rc=" + res.rc.to_string() + "): " + res.stderr)
  }
  let parsed = @json.parse(res.stdout) catch {
    _ => return Err("failed to parse agentic find JSON for " + find_name)
  }
  match parsed {
    Object(m) =>
      match m.get("definitions") {
        Some(Array(defs)) => {
          // Prefer exact package + exact name match first
          for d in defs {
            let pkg = match json_get_str(d, "package") { Some(p) => p; None => "" }
            let name = match json_get_str(d, "name") { Some(n) => n; None => "" }
            let lid = match json_get_str(d, "logical_id") { Some(l) => l; None => "" }
            let ifd = match json_get_str(d, "interface_digest") { Some(x) => x; None => "" }
            let bdd = match json_get_str(d, "body_digest") { Some(x) => x; None => "" }
            if pkg == find_pkg && (name == find_name || name == plain || name.has_suffix("::" + plain)) && lid.length() > 0 && ifd.length() > 0 {
              return Ok((lid, ifd, bdd))
            }
          }
          // Fallback: first matching package
          for d in defs {
            let pkg = match json_get_str(d, "package") { Some(p) => p; None => "" }
            let lid = match json_get_str(d, "logical_id") { Some(l) => l; None => "" }
            let ifd = match json_get_str(d, "interface_digest") { Some(x) => x; None => "" }
            let bdd = match json_get_str(d, "body_digest") { Some(x) => x; None => "" }
            if pkg == find_pkg && lid.length() > 0 && ifd.length() > 0 {
              return Ok((lid, ifd, bdd))
            }
          }
          Err("no matching definition in package " + find_pkg + " for " + find_name)
        }
        _ => Err("missing definitions array in agentic find output")
      }
    _ => Err("non-object JSON from agentic find")
  }
}

///|
/// Resolve a target definition's `(logical_id, interface_digest)` from `agentic find --name`.
fn find_def_logical_and_digest(
  cli_bin : String,
  repo_dir : String,
  find_name : String,
  find_pkg : String,
  env : Array[(String, String)],
) -> Result[(String, String), String] {
  match find_def_logical_and_digests(cli_bin, repo_dir, find_name, find_pkg, env) {
    Ok((lid, ifd, _)) => Ok((lid, ifd))
    Err(e) => Err(e)
  }
}

///|
/// Semantics-preserving real edit specifications touching each of the 9 canonical LedgerFlow
/// tasks' real target definitions (disjoint anchors so T1..T9 land sequentially on one repo).
fn live_edit_spec_for_task(task : @bench.BenchmarkTask) -> LiveEditSpec {
  match task.task_id {
    "T1_comprehension" =>
      {
        find_name: "Gateway::handle_transfer",
        find_pkg: "packages/api",
        edit_op: "ReplaceFileRegion",
        file: "packages/api/api.mbt",
        old_text: "  let claims = match @auth.verify(self.signing_key, req.token, clock) {",
        replacement: "  // T1: authenticate before rate-limit and ledger posting\n  let claims = match @auth.verify(self.signing_key, req.token, clock) {",
        new_body: "",
        context_task: "comprehension:packages/api.Gateway::handle_transfer",
      }
    "T2_local_bug_fix" =>
      {
        find_name: "window_start",
        find_pkg: "packages/clock",
        edit_op: "ReplaceFileRegion",
        file: "packages/clock/clock.mbt",
        old_text: "  if window_ms <= 0L {\n    return now_ms\n  }\n  if now_ms < 0L {\n    return 0L\n  }\n  (now_ms / window_ms) * window_ms",
        replacement: "  let clamped_now = if now_ms < 0L { 0L } else { now_ms }\n  if window_ms <= 0L {\n    return clamped_now\n  }\n  let rem = clamped_now % window_ms\n  clamped_now - rem",
        new_body: "",
        context_task: "local_bug_fix:packages/clock.window_start",
      }
    "T3_cross_file_bug_fix" =>
      {
        find_name: "RateLimiter::allow",
        find_pkg: "packages/ratelimit",
        edit_op: "ReplaceFileRegion",
        file: "packages/ratelimit/ratelimit.mbt",
        old_text: "  match @auth.verify(self.signing_key, token, clock) {\n    Ok(claims) => self.allow_subject(claims.subject, cost, clock.now_ms())",
        replacement: "  // T3: enforce canonical verified subject bucket key\n  match @auth.verify(self.signing_key, token, clock) {\n    Ok(claims) => self.allow_subject(claims.subject, cost, clock.now_ms())",
        new_body: "",
        context_task: "cross_file_bug_fix:packages/ratelimit.RateLimiter::allow",
      }
    "T4_semantic_rename" =>
      {
        find_name: "normalize_subject",
        find_pkg: "packages/auth",
        edit_op: "ReplaceFileRegion",
        file: "packages/auth/auth.mbt",
        old_text: "  let trimmed = raw.trim().to_owned()\n  let buf = StringBuilder()",
        replacement: "  // T4: canonicalize subject trimming whitespace and lowercasing ASCII\n  let trimmed = raw.trim().to_owned()\n  let buf = StringBuilder()",
        new_body: "",
        context_task: "semantic_rename:packages/auth.normalize_subject",
      }
    "T5_signature_migration" =>
      {
        find_name: "verify",
        find_pkg: "packages/auth",
        edit_op: "ReplaceFileRegion",
        file: "packages/auth/auth.mbt",
        old_text: "  let norm_sub = normalize_subject(raw_sub)\n  if norm_sub.length() == 0 {\n    return Err(EmptySubject)\n  }",
        replacement: "  // T5: enforce non-empty normalized subject under explicit Clock\n  let norm_sub = normalize_subject(raw_sub)\n  if norm_sub.length() == 0 {\n    return Err(EmptySubject)\n  }",
        new_body: "",
        context_task: "signature_migration:packages/auth.verify",
      }
    "T6_dependency_upgrade" =>
      {
        find_name: "is_expired",
        find_pkg: "packages/clock",
        edit_op: "ReplaceBody",
        file: "packages/clock/clock.mbt",
        old_text: "",
        replacement: "",
        new_body: "let expired = now_ms >= expires_at_ms\n  expired",
        context_task: "dependency_upgrade:packages/clock.is_expired",
      }
    "T7_proof_repair" =>
      {
        find_name: "Ledger::post",
        find_pkg: "packages/ledger",
        edit_op: "ReplaceFileRegion",
        file: "packages/ledger/ledger.mbt",
        old_text: "  if exact_sum != @bigint.BigInt::from_int(0) {\n    return Err(UnbalancedEntry(exact_sum.to_string()))\n  }",
        replacement: "  let zero_balance = @bigint.BigInt::from_int(0)\n  if exact_sum != zero_balance {\n    return Err(UnbalancedEntry(exact_sum.to_string()))\n  }",
        new_body: "",
        context_task: "proof_repair:packages/ledger.Ledger::post",
      }
    "T8_resource_cancellation_bug" =>
      {
        find_name: "Gateway::handle_transfer",
        find_pkg: "packages/api",
        edit_op: "ReplaceFileRegion",
        file: "packages/api/api.mbt",
        old_text: "  match self.limiter.allow(req.token, 1L, clock) {\n    @ratelimit.Allowed(_) => ()",
        replacement: "  // T8: reject throttled or impossible cost before touching ledger\n  let transfer_cost = 1L\n  match self.limiter.allow(req.token, transfer_cost, clock) {\n    @ratelimit.Allowed(_) => ()",
        new_body: "",
        context_task: "resource_cancellation_bug:packages/api.Gateway::handle_transfer",
      }
    _ =>
      {
        find_name: "verify",
        find_pkg: "packages/auth",
        edit_op: "ReplaceFileRegion",
        file: "packages/auth/auth.mbt",
        old_text: "  let now = clock.now_ms()\n  if exp <= iat || @clock.is_expired(exp, now) {\n    return Err(ExpiredToken(exp, now))\n  }",
        replacement: "  let now = clock.now_ms()\n  let invalid_window = exp <= iat || @clock.is_expired(exp, now)\n  if invalid_window {\n    return Err(ExpiredToken(exp, now))\n  }",
        new_body: "",
        context_task: "specification_change:packages/auth.verify",
      }
  }
}

///|
fn git_head_sha(repo_dir : String, env : Array[(String, String)]) -> Result[String, String] {
  let r = run_cmd(["git", "rev-parse", "HEAD"], repo_dir, extra_env=env, timeout_ms=15000L)
  if r.rc != 0 {
    return Err("git rev-parse HEAD failed: " + r.stderr)
  }
  Ok(r.stdout.trim().to_owned())
}

///|
fn materialize_live_landing_repo(
  app_dir : String,
  workspace_dir : String,
  dst_dir : String,
  env : Array[(String, String)],
) -> Result[String, String] {
  if host_is_dir(dst_dir) {
    let _ = host_rm_rf(dst_dir)
  }
  if !copy_benchmark_app(app_dir, dst_dir) {
    return Err("failed to copy LedgerFlow tree into " + dst_dir)
  }
  let tc_src = path_join(workspace_dir, "toolchain.lock")
  if host_is_file(tc_src) {
    if !host_write_bytes(path_join(dst_dir, "toolchain.lock"), host_read_bytes(tc_src)) {
      return Err("failed to copy toolchain.lock into " + dst_dir)
    }
  }
  let r_init = run_cmd(["git", "init", "-b", "master"], dst_dir, extra_env=env, timeout_ms=15000L)
  if r_init.rc != 0 {
    return Err("git init failed: " + r_init.stderr)
  }
  let _ = run_cmd(["git", "config", "user.name", "Selune Benchmark"], dst_dir, extra_env=env, timeout_ms=10000L)
  let _ = run_cmd(["git", "config", "user.email", "selune-bench@example.invalid"], dst_dir, extra_env=env, timeout_ms=10000L)
  let r_add = run_cmd(["git", "add", "."], dst_dir, extra_env=env, timeout_ms=15000L)
  if r_add.rc != 0 {
    return Err("git add failed: " + r_add.stderr)
  }
  let r_com = run_cmd(["git", "commit", "-m", "Baseline LedgerFlow fixture for B3 live landing"], dst_dir, extra_env=env, timeout_ms=15000L)
  if r_com.rc != 0 {
    return Err("git commit failed: " + r_com.stderr)
  }
  // Copy gitignored .mooncakes so hermetic offline bwrap validation resolves moonbitlang/x
  let src_mc = path_join(app_dir, ".mooncakes")
  if !host_is_dir(path_join(dst_dir, ".mooncakes")) && host_is_dir(src_mc) {
    let _ = copy_tree_filtered(src_mc, path_join(dst_dir, ".mooncakes"), skip_dirs=[".git"])
  }
  git_head_sha(dst_dir, env)
}

///|
fn build_plan_json(
  base_rev : String,
  spec : LiveEditSpec,
  logical_id : String,
  seen_digest : String,
) -> String {
  let op_json = if spec.edit_op == "ReplaceBody" {
    "{\"op\":\"ReplaceBody\",\"symbol\":" +
    @bench.json_escape(logical_id) +
    ",\"new_body\":" +
    @bench.json_escape(spec.new_body) +
    "}"
  } else {
    "{\"op\":\"ReplaceFileRegion\",\"file\":" +
    @bench.json_escape(spec.file) +
    ",\"old_text\":" +
    @bench.json_escape(spec.old_text) +
    ",\"replacement\":" +
    @bench.json_escape(spec.replacement) +
    "}"
  }
  "{\"base\":" +
  @bench.json_escape(base_rev) +
  ",\"operations\":[" +
  op_json +
  "],\"read_set\":[{\"logical\":" +
  @bench.json_escape(logical_id) +
  ",\"seen\":" +
  @bench.json_escape(seen_digest) +
  "}]}\n"
}

///|
fn execute_single_live_landing_task(
  cli_bin : String,
  repo_dir : String,
  plan_dir : String,
  task : @bench.BenchmarkTask,
  env : Array[(String, String)],
) -> @bench.LiveLandingTaskResult {
  let spec = live_edit_spec_for_task(task)
  let fail_result = fn(
    ctx_b : Int,
    ctx_ms : Double,
    prop_ms : Double,
    val_ms : Double,
    com_ms : Double,
    ev_id : String,
    reason : String,
  ) -> @bench.LiveLandingTaskResult {
    let est_tok = @bench.estimate_tokens_from_bytes_ceil4(ctx_b)
    {
      task_id: task.task_id,
      target_symbol: task.target_symbol,
      target_package: task.target_package,
      edit_op: spec.edit_op,
      context_bytes: ctx_b,
      estimated_tokens: est_tok,
      context_ms: @bench.round_digits(ctx_ms, 2),
      propose_ms: @bench.round_digits(prop_ms, 2),
      validate_ms: @bench.round_digits(val_ms, 2),
      commit_ms: @bench.round_digits(com_ms, 2),
      total_wall_ms: @bench.round_digits(ctx_ms + prop_ms + val_ms + com_ms, 2),
      landed: false,
      verdict: "failed",
      evidence_id: ev_id,
      commit_sha: "",
      detail: reason,
    }
  }

  let head_before = match git_head_sha(repo_dir, env) {
    Ok(s) => s
    Err(e) => return fail_result(0, 0.0, 0.0, 0.0, 0.0, "", e)
  }
  let base_rev = "rev:" + head_before

  let (lid, if_digest) = match find_def_logical_and_digest(cli_bin, repo_dir, spec.find_name, spec.find_pkg, env) {
    Ok(pair) => pair
    Err(e) => return fail_result(0, 0.0, 0.0, 0.0, 0.0, "", e)
  }

  // 1. Live `agentic context build`
  let r_ctx = run_cmd(
    [
      cli_bin, "--repo", repo_dir, "context", "build",
      "--task", spec.context_task,
      "--target", lid,
      "--revision", base_rev,
    ],
    repo_dir,
    extra_env=env,
    timeout_ms=60000L,
  )
  let ctx_ms = r_ctx.wall_ms
  let ctx_bytes = @utf8.encode(r_ctx.stdout).length()
  if r_ctx.rc != 0 || ctx_bytes == 0 {
    return fail_result(ctx_bytes, ctx_ms, 0.0, 0.0, 0.0, "", "context build failed (rc=" + r_ctx.rc.to_string() + "): " + truncate_str(r_ctx.stderr, 200))
  }

  // 2. Live `agentic propose` with explicit `read_set`
  let plan_path = path_join(plan_dir, task.task_id + "_plan.json")
  let plan_json = build_plan_json(base_rev, spec, lid, if_digest)
  if !host_write_text(plan_path, plan_json) {
    return fail_result(ctx_bytes, ctx_ms, 0.0, 0.0, 0.0, "", "failed to write plan file")
  }
  let r_prop = run_cmd(
    [cli_bin, "--repo", repo_dir, "propose", "--base", base_rev, "--plan", plan_path],
    repo_dir,
    extra_env=env,
    timeout_ms=60000L,
  )
  let _ = host_rm_rf(plan_path)
  let prop_ms = r_prop.wall_ms
  if r_prop.rc != 0 {
    return fail_result(ctx_bytes, ctx_ms, prop_ms, 0.0, 0.0, "", "propose failed (rc=" + r_prop.rc.to_string() + "): " + truncate_str(r_prop.stderr + r_prop.stdout, 200))
  }
  let j_prop = @json.parse(r_prop.stdout) catch {
    _ => return fail_result(ctx_bytes, ctx_ms, prop_ms, 0.0, 0.0, "", "invalid propose JSON")
  }
  let cid = match json_get_str(j_prop, "candidate_id") {
    Some(c) if c.length() > 0 => c
    _ => return fail_result(ctx_bytes, ctx_ms, prop_ms, 0.0, 0.0, "", "missing candidate_id in propose output")
  }

  // 3. Live `agentic validate` (real bwrap / moon check / moon test / @pol.evaluate_edit)
  let r_val = run_cmd(
    [cli_bin, "--repo", repo_dir, "validate", "--candidate", cid, "--timeout-s", "120"],
    repo_dir,
    extra_env=env,
    timeout_ms=120000L,
  )
  let val_ms = r_val.wall_ms
  if r_val.rc != 0 {
    return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, 0.0, "", "validate failed (rc=" + r_val.rc.to_string() + "): " + truncate_str(r_val.stderr + r_val.stdout, 200))
  }
  let j_val = @json.parse(r_val.stdout) catch {
    _ => return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, 0.0, "", "invalid validate JSON")
  }
  let val_state = match json_get_str(j_val, "state") { Some(s) => s; None => "" }
  let ev_id = json_get_first_str_in_arr(j_val, "evidence_ids")
  if val_state != "completed" {
    return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, 0.0, ev_id, "validate state=" + val_state)
  }

  // 4. Live `agentic commit` (real CommitQueue landing)
  let r_com = run_cmd(
    [cli_bin, "--repo", repo_dir, "commit", "--candidate", cid],
    repo_dir,
    extra_env=env,
    timeout_ms=120000L,
  )
  let com_ms = r_com.wall_ms
  if r_com.rc != 0 {
    return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, com_ms, ev_id, "commit failed (rc=" + r_com.rc.to_string() + "): " + truncate_str(r_com.stderr + r_com.stdout, 200))
  }
  let j_com = @json.parse(r_com.stdout) catch {
    _ => return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, com_ms, ev_id, "invalid commit JSON")
  }
  let com_status = match json_get_str(j_com, "status") { Some(s) => s; None => "" }
  let cq_ok = match json_get_bool(j_com, "commit_queue_verified") { Some(b) => b; None => false }
  if (com_status != "committed" && com_status != "replayed_and_committed") || !cq_ok {
    return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, com_ms, ev_id, "commit status=" + com_status)
  }

  let head_after = match git_head_sha(repo_dir, env) {
    Ok(s) => s
    Err(e) => return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, com_ms, ev_id, e)
  }
  if head_after == head_before || head_after.length() < 7 {
    return fail_result(ctx_bytes, ctx_ms, prop_ms, val_ms, com_ms, ev_id, "git HEAD did not advance")
  }

  let est_tok = @proofs.estimated_tokens_from_bytes_ceil4(ctx_bytes)
  {
    task_id: task.task_id,
    target_symbol: task.target_symbol,
    target_package: task.target_package,
    edit_op: spec.edit_op,
    context_bytes: ctx_bytes,
    estimated_tokens: est_tok,
    context_ms: @bench.round_digits(ctx_ms, 2),
    propose_ms: @bench.round_digits(prop_ms, 2),
    validate_ms: @bench.round_digits(val_ms, 2),
    commit_ms: @bench.round_digits(com_ms, 2),
    total_wall_ms: @bench.round_digits(ctx_ms + prop_ms + val_ms + com_ms, 2),
    landed: true,
    verdict: "passed",
    evidence_id: ev_id,
    commit_sha: head_after,
    detail: "",
  }
}

///|
/// Execute 1 strict negative-control stale-read edit against the advanced HEAD (after T1..T9):
/// - Requires `propose` to succeed (`rc == 0` with a valid `candidate_id`; never passes on propose failure)
/// - Requires `validate` to succeed (`rc == 0`, `state == "completed"`, non-empty `evidence_ids`)
/// - Submits to `commit` against the advanced HEAD with the stale pre-T2 `body_digest` of `window_start`
/// - Asserts ALL THREE: (a) explicit stale-read conflict marker (`status == "conflict"` + `stale_read`/`read_set`
///   reason + non-empty `mismatches` JSON), (b) no generic CLI/tool crash (`rc == 0`, valid JSON without error),
///   and (c) `git rev-parse HEAD` is unchanged.
fn execute_negative_control_stale_read(
  cli_bin : String,
  repo_dir : String,
  plan_dir : String,
  stale_body_digest : String,
  env : Array[(String, String)],
) -> @bench.LiveLandingNegativeControl {
  let t0 = monotonic_ns()
  let elapsed_ms = fn() -> Double {
    @bench.round_digits((monotonic_ns() - t0).to_double() / 1000000.0, 2)
  }
  let head_before = match git_head_sha(repo_dir, env) {
    Ok(s) => s
    Err(e) =>
      return {
        control_name: "NEG_stale_read_set",
        kind: "stale_read_set",
        propose_ok: false,
        rejected: false,
        landed: false,
        status: "error",
        conflict_reason: e,
        head_unchanged: false,
        wall_ms: elapsed_ms(),
      }
  }
  let base_rev = "rev:" + head_before
  let (lid, cur_body_digest) = match
    find_def_logical_and_digests(cli_bin, repo_dir, "window_start", "packages/clock", env) {
    Ok((l, _, bd)) => (l, bd)
    Err(e) =>
      return {
        control_name: "NEG_stale_read_set",
        kind: "stale_read_set",
        propose_ok: false,
        rejected: false,
        landed: false,
        status: "error",
        conflict_reason: e,
        head_unchanged: true,
        wall_ms: elapsed_ms(),
      }
  }
  if !stale_body_digest.has_prefix("body:sha256:") || stale_body_digest == cur_body_digest {
    return {
      control_name: "NEG_stale_read_set",
      kind: "stale_read_set",
      propose_ok: false,
      rejected: false,
      landed: false,
      status: "body_digest_unchanged",
      conflict_reason: "baseline_window_start_body_digest_did_not_advance_after_t2",
      head_unchanged: true,
      wall_ms: elapsed_ms(),
    }
  }
  let bad_spec : LiveEditSpec = {
    find_name: "window_start",
    find_pkg: "packages/clock",
    edit_op: "ReplaceBody",
    file: "packages/clock/clock.mbt",
    old_text: "",
    replacement: "",
    new_body: "let clamped_now = if now_ms < 0L { 0L } else { now_ms }\n  if window_ms <= 0L {\n    return clamped_now\n  }\n  let remainder = clamped_now % window_ms\n  clamped_now - remainder",
    context_task: "negative_control:packages/clock.window_start",
  }
  let plan_path = path_join(plan_dir, "neg_stale_read_plan.json")
  if !host_write_text(plan_path, build_plan_json(base_rev, bad_spec, lid, stale_body_digest)) {
    return {
      control_name: "NEG_stale_read_set",
      kind: "stale_read_set",
      propose_ok: false,
      rejected: false,
      landed: false,
      status: "error",
      conflict_reason: "failed_to_write_negative_control_plan",
      head_unchanged: true,
      wall_ms: elapsed_ms(),
    }
  }
  let r_prop = run_cmd(
    [cli_bin, "--repo", repo_dir, "propose", "--base", base_rev, "--plan", plan_path],
    repo_dir,
    extra_env=env,
    timeout_ms=60000L,
  )
  let _ = host_rm_rf(plan_path)
  if r_prop.rc != 0 {
    let head_after = match git_head_sha(repo_dir, env) { Ok(s) => s; Err(_) => "" }
    return {
      control_name: "NEG_stale_read_set",
      kind: "stale_read_set",
      propose_ok: false,
      rejected: false,
      landed: false,
      status: "propose_failed",
      conflict_reason: "propose_rc_" +
        r_prop.rc.to_string() +
        ":" +
        truncate_str((r_prop.stderr + " " + r_prop.stdout).trim().to_owned(), 120),
      head_unchanged: head_before.length() >= 7 && head_after == head_before,
      wall_ms: elapsed_ms(),
    }
  }
  let j_prop = @json.parse(r_prop.stdout) catch { _ => Json::null() }
  let cid = match json_get_str(j_prop, "candidate_id") { Some(c) => c; None => "" }
  if cid.length() == 0 {
    let head_after = match git_head_sha(repo_dir, env) { Ok(s) => s; Err(_) => "" }
    return {
      control_name: "NEG_stale_read_set",
      kind: "stale_read_set",
      propose_ok: false,
      rejected: false,
      landed: false,
      status: "propose_missing_candidate_id",
      conflict_reason: "propose_returned_empty_candidate_id",
      head_unchanged: head_before.length() >= 7 && head_after == head_before,
      wall_ms: elapsed_ms(),
    }
  }

  let r_val = run_cmd(
    [cli_bin, "--repo", repo_dir, "validate", "--candidate", cid, "--timeout-s", "120"],
    repo_dir,
    extra_env=env,
    timeout_ms=120000L,
  )
  let j_val = @json.parse(r_val.stdout) catch { _ => Json::null() }
  let val_state = match json_get_str(j_val, "state") { Some(s) => s; None => "" }
  let val_ev_id = json_get_first_str_in_arr(j_val, "evidence_ids")
  let validate_ok = r_val.rc == 0 && val_state == "completed" && val_ev_id.length() > 0
  if !validate_ok {
    let head_after = match git_head_sha(repo_dir, env) { Ok(s) => s; Err(_) => "" }
    return {
      control_name: "NEG_stale_read_set",
      kind: "stale_read_set",
      propose_ok: true,
      rejected: false,
      landed: false,
      status: "validate_failed",
      conflict_reason: "validate_rc_" +
        r_val.rc.to_string() +
        "_state_" +
        val_state +
        ":" +
        truncate_str((r_val.stderr + " " + r_val.stdout).trim().to_owned(), 100),
      head_unchanged: head_before.length() >= 7 && head_after == head_before,
      wall_ms: elapsed_ms(),
    }
  }

  let r_com = run_cmd(
    [cli_bin, "--repo", repo_dir, "commit", "--candidate", cid],
    repo_dir,
    extra_env=env,
    timeout_ms=60000L,
  )
  let mut parsed_ok = true
  let j_com = @json.parse(r_com.stdout) catch {
    _ => {
      parsed_ok = false
      Json::null()
    }
  }
  let commit_json_ok = match j_com {
    Object(_) => parsed_ok
    _ => false
  }
  let commit_has_error_field = json_has_error_field(j_com)
  let has_mismatches = json_has_nonempty_arr(j_com, "mismatches")
  let status = match json_get_str(j_com, "status") {
    Some(s) => s
    None =>
      if r_com.rc != 0 {
        "cli_error_rc_" + r_com.rc.to_string()
      } else {
        "missing_status"
      }
  }
  let conflict_reason = match json_get_str(j_com, "reason") {
    Some(r) if r.length() > 0 => r
    _ => truncate_str((r_com.stderr + " " + r_com.stdout).trim().to_owned(), 120)
  }
  let head_after = match git_head_sha(repo_dir, env) { Ok(s) => s; Err(_) => "" }
  let head_unchanged = head_before.length() >= 7 && head_after == head_before
  let landed = (status == "committed" || status == "replayed_and_committed") || !head_unchanged
  let rejected = !landed &&
    has_mismatches &&
    @bench.is_valid_stale_read_rejection(
      true,
      validate_ok,
      r_com.rc,
      commit_json_ok,
      commit_has_error_field,
      status,
      conflict_reason,
      head_unchanged,
    )
  {
    control_name: "NEG_stale_read_set",
    kind: "stale_read_set",
    propose_ok: true,
    rejected,
    landed,
    status,
    conflict_reason,
    head_unchanged,
    wall_ms: elapsed_ms(),
  }
}

///|
/// Execute the full B3 live-landing suite on an isolated scratch copy of `beta-app/ledgerflow`.
pub fn run_live_landing_suite(
  app_dir : String,
  workspace_dir : String,
  scratch_parent : String,
  keep_scratch : Bool,
) -> Result[@bench.LiveLandingReport, String] {
  let abs_app = host_realpath(app_dir)
  let abs_ws = host_realpath(workspace_dir)
  let cli_bin = match locate_agentic_cli(abs_ws) {
    Some(b) => b
    None => return Err("compiled agentic CLI binary not found under " + abs_ws + "/libs/cli")
  }
  let _ = host_mkdir_p(scratch_parent)
  let run_dir = match host_mkdtemp_in(scratch_parent, "selune-live-landing-") {
    Some(d) => d
    None => return Err("failed to create scratch dir inside " + scratch_parent)
  }
  let repo_dir = path_join(run_dir, "beta-app/ledgerflow")
  if !stage_workspace_vendor(abs_app, abs_ws, run_dir) {
    if !keep_scratch {
      let _ = host_rm_rf(run_dir)
    }
    return Err("Failed to stage the pinned LedgerFlow workspace")
  }
  let plan_dir = path_join(run_dir, "plans")
  let _ = host_mkdir_p(plan_dir)
  let env = moon_env()

  let result : Result[@bench.LiveLandingReport, String] = match
    materialize_live_landing_repo(abs_app, abs_ws, repo_dir, env) {
    Err(e) => Err(e)
    Ok(_) => {
      let r_lock = run_cmd([cli_bin, "--repo", repo_dir, "lock"], repo_dir, extra_env=env, timeout_ms=30000L)
      if r_lock.rc != 0 {
        Err("agentic lock failed: " + r_lock.stderr)
      } else {
        let r_pub = run_cmd([cli_bin, "--repo", repo_dir, "publish"], repo_dir, extra_env=env, timeout_ms=60000L)
        if r_pub.rc != 0 {
          Err("agentic publish failed: " + r_pub.stderr)
        } else {
          // Capture baseline pre-T2 body_digest of `window_start` before T1..T9 advance HEAD.
          let baseline_ws_body_digest = match
            find_def_logical_and_digests(cli_bin, repo_dir, "window_start", "packages/clock", env) {
            Ok((_, _, bd)) => bd
            Err(_) => ""
          }
          let task_results : Array[@bench.LiveLandingTaskResult] = []
          for task in @bench.benchmark_tasks() {
            task_results.push(
              execute_single_live_landing_task(cli_bin, repo_dir, plan_dir, task, env),
            )
          }
          let neg = execute_negative_control_stale_read(
            cli_bin,
            repo_dir,
            plan_dir,
            baseline_ws_body_digest,
            env,
          )
          let rep = @bench.summarize_live_landing(cli_bin, task_results, neg)
          let _ = @proofs.land_rate_bps(rep.landed_tasks, rep.attempted_tasks)
          Ok(rep)
        }
      }
    }
  }

  if !keep_scratch && host_is_dir(run_dir) {
    let _ = host_rm_rf(run_dir)
  }
  result
}

///|
/// Standalone `live-landing` CLI subcommand entry point.
pub fn run_live_landing_cli(
  app_dir : String,
  workspace_dir : String,
  scratch_parent : String,
  out_json_opt : String?,
  keep_scratch : Bool,
) -> Int {
  match run_live_landing_suite(app_dir, workspace_dir, scratch_parent, keep_scratch) {
    Err(e) => {
      println("ERROR: live-landing failed: " + e)
      1
    }
    Ok(rep) => {
      let js = @bench.live_landing_to_json(rep) + "\n"
      match out_json_opt {
        Some(p) =>
          if !host_write_text(p, js) {
            println("ERROR: failed to write " + p)
            return 1
          }
        None => ()
      }
      println(
        "Prepared-Plan Live CLI Landing Arm (B3) complete: landed=" +
        rep.landed_tasks.to_string() +
        "/" +
        rep.attempted_tasks.to_string() +
        " (" +
        @bench.format_fixed(rep.land_rate * 100.0, 1) +
        "%), negative_control_rejected=" +
        (if rep.negative_control_rejected { "true" } else { "false" }) +
        " (propose_ok=" +
        (if rep.negative_control.propose_ok { "true" } else { "false" }) +
        ", conflict_reason=" +
        rep.negative_control.conflict_reason +
        ", head_unchanged=" +
        (if rep.negative_control.head_unchanged { "true" } else { "false" }) +
        "), mean_ctx=" +
        @bench.format_fixed(rep.mean_context_bytes, 1) +
        "B (~" +
        @bench.format_fixed(rep.mean_estimated_tokens, 1) +
        " tok), total_wall=" +
        @bench.format_fixed(rep.total_wall_ms, 1) +
        "ms",
      )
      for t in rep.tasks {
        println(
          "  " +
          t.task_id +
          ": " +
          t.verdict +
          " ctx=" +
          t.context_bytes.to_string() +
          "B (" +
          t.estimated_tokens.to_string() +
          " tok) wall=" +
          @bench.format_fixed(t.total_wall_ms, 1) +
          "ms ev=" +
          truncate_str(t.evidence_id, 22) +
          " sha=" +
          truncate_str(t.commit_sha, 12) +
          (if t.detail.length() > 0 { " detail=" + t.detail } else { "" }),
        )
      }
      if rep.landed_tasks == rep.attempted_tasks && rep.negative_control_rejected {
        0
      } else {
        1
      }
    }
  }
}
