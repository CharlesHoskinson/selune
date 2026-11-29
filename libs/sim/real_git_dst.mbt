///|
/// Real Git + Real `moon` (`moon check` / `moon test`) sample-seed Deterministic
/// Simulation Testing harness (Gap G20).
///
/// Keeps the root `hoskinson/agentic_sim` package 100% target-portable by
/// taking `@rt.ProcessService` as an injected dependency (native callers pass
/// `@hp.real_process_service()`).
///
/// Each seed creates an isolated temporary Git repository and minimal MoonBit
/// module, generates seeded candidate commits (including clean parallel commits,
/// "Passes Alone, Fails Together" signature migrations, failing unit tests, and
/// overlapping read-sets), wires the REAL `@q.build_real_git_moon_services` into
/// `@q.CommitQueue`, drives a seeded adversarial schedule + bounded quiescence
/// liveness drain, verifies all 5 commit invariants after every step, verifies
/// real Git CAS stale-head refusal and zero leaked worktrees, and cleans up the
/// isolated temp directory unconditionally.

///|
#derive(Eq, Debug)
pub(all) struct RealGitDstScheduleResult {
  schedule_seed : UInt64
  steps : Int
  quiescence_steps : Int
  invariant_checks : Int
  commits_landed : Int
  replays : Int
  bisections : Int
  cancellations : Int
  stale_attacks_rejected : Int
  stale_cas_refused : Bool
  git_head_advanced : Bool
  worktrees_leaked : Int
  invariant_violations : Int
  liveness_violations : Int
  coverage : DstCoverageCounters
  error_detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct RealGitDstSummary {
  base_seed : UInt64
  schedules_run : Int
  total_steps : Int
  total_invariant_checks : Int
  total_commits_landed : Int
  total_replays : Int
  total_bisections : Int
  total_cancellations : Int
  total_stale_attacks_rejected : Int
  stale_cas_refusals_verified : Int
  git_heads_advanced : Int
  total_worktrees_leaked : Int
  invariant_violations : Int
  liveness_violations : Int
  first_error_seed : UInt64
  first_error_detail : String
  coverage : DstCoverageCounters
}

///|
priv enum RealSimOp {
  RealOpValidate(String)
  RealOpStaleAttack(String)
  RealOpEnqueue(String)
  RealOpEvalBatch(Int)
  RealOpPublish(Int)
  RealOpBisect(Int)
  RealOpReplay(String)
  RealOpCancel(String)
}

///|
fn real_bash(
  procs : @rt.ProcessService,
  script : String,
  pos_args? : Array[String] = [],
  cwd? : String? = None,
  timeout_ms? : Int64 = 60000L,
) -> Result[String, String] {
  let args : Array[String] = ["-euo", "pipefail", "-c", script, "--"]
  for a in pos_args {
    args.push(a)
  }
  match
    (procs.exec)({
      program: "/bin/bash",
      args,
      cwd,
      env: Map([]),
      timeout_ms,
    }) {
    Success(po) =>
      if po.exit_code == 0 {
        Ok(po.stdout.trim().to_owned())
      } else {
        Err(
          "bash exit \{po.exit_code}: \{po.stderr.trim().to_owned()} \{po.stdout.trim().to_owned()}",
        )
      }
    Failure(pe) => Err("bash failure: \{pe.message}")
    Interrupted(_) | InterruptedWithCleanup(_, _) => Err("bash interrupted")
    Defect(d) => Err("bash defect: \{d.message}")
    FailureWithCleanup(pe, _) => Err("bash cleanup failure: \{pe.message}")
  }
}

///|
fn cleanup_real_lab_dir(procs : @rt.ProcessService, lab_dir : String) -> Unit {
  if lab_dir.is_empty() || lab_dir == "/" {
    return
  }
  ignore(
    real_bash(
      procs,
      "LAB_DIR=\"$1\"; rm -rf \"${LAB_DIR:?}\"",
      pos_args=[lab_dir],
    ),
  )
}

///|
/// Detect a usable `moon` binary path and writable isolated scratch root for
/// real-Git DST runs (prefers `/mnt/ai-scratch/mbt-sim-real-dst` when writable).
pub fn detect_real_dst_env(procs : @rt.ProcessService) -> (String, String) {
  let moon_bin = match
    real_bash(procs, "command -v moon || echo \"$HOME/.moon/bin/moon\"") {
    Ok(p) if !p.is_empty() => p
    _ => "moon"
  }
  let work_dir = match
    real_bash(
      procs,
      "if [ -d /mnt/ai-scratch ] && [ -w /mnt/ai-scratch ]; then echo /mnt/ai-scratch/mbt-sim-real-dst; else echo \"${TMPDIR:-/tmp}/mbt-sim-real-dst\"; fi",
    ) {
    Ok(d) if !d.is_empty() => d
    _ => "/tmp/mbt-sim-real-dst"
  }
  (moon_bin, work_dir)
}

///|
fn count_leaked_cell_worktrees(wt_list_stdout : String) -> Int {
  let mut leaked = 0
  for line in wt_list_stdout.split("\n") {
    let s = line.to_owned()
    if s.contains("cell-") {
      leaked = leaked + 1
    }
  }
  leaked
}

///|
fn real_error_result(
  schedule_seed : UInt64,
  msg : String,
) -> RealGitDstScheduleResult {
  {
    schedule_seed,
    steps: 0,
    quiescence_steps: 0,
    invariant_checks: 0,
    commits_landed: 0,
    replays: 0,
    bisections: 0,
    cancellations: 0,
    stale_attacks_rejected: 0,
    stale_cas_refused: false,
    git_head_advanced: false,
    worktrees_leaked: 0,
    invariant_violations: 1,
    liveness_violations: 0,
    coverage: DstCoverageCounters::new(),
    error_detail: msg,
  }
}

///|
/// Execute one real-Git + real-`moon` DST schedule for `schedule_seed` inside
/// an isolated temp directory under `work_dir`, cleaning up unconditionally.
pub fn run_one_real_git_dst_schedule(
  schedule_seed : UInt64,
  procs : @rt.ProcessService,
  work_dir : String,
  moon_bin : String,
  toolchain_digest? : String = "tc:sha256:real-git-dst",
) -> RealGitDstScheduleResult {
  let lab_dir = "\{work_dir}/seed-\{schedule_seed}"
  let repo = "\{lab_dir}/repo"
  let wt_root = "\{lab_dir}/worktrees"

  // Create clean isolated temp lab
  match
    real_bash(
      procs,
      "LAB_DIR=\"$1\"; REPO_DIR=\"$2\"; WT_DIR=\"$3\"; rm -rf \"${LAB_DIR:?}\" && mkdir -p \"${REPO_DIR:?}\" \"${WT_DIR:?}\"",
      pos_args=[lab_dir, repo, wt_root],
    ) {
    Ok(_) => ()
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(schedule_seed, "setup lab failed: \{e}")
    }
  }

  // Initialize baseline Git repo + real MoonBit module
  let init_script =
    #|git init -q -b master
    #|git config user.name 'Selune DST'
    #|git config user.email 'selune-dst@example.invalid'
    #|cat <<'EOF' > moon.mod
    #|name = "hoskinson/real_dst_sample"
    #|version = "0.1.0"
    #|EOF
    #|cat <<'EOF' > moon.pkg
    #|// real dst sample pkg
    #|EOF
    #|cat <<'EOF' > auth.mbt
    #|///|
    #|pub fn verify(token : String) -> Bool {
    #|  token.length() > 0
    #|}
    #|EOF
    #|cat <<'EOF' > api.mbt
    #|///|
    #|pub fn handle(token : String) -> Bool {
    #|  verify(token)
    #|}
    #|
    #|///|
    #|test "handle ok" {
    #|  assert_true(handle("abc"))
    #|}
    #|EOF
    #|cat <<'EOF' > math.mbt
    #|///|
    #|pub fn add_base(x : Int) -> Int {
    #|  x + 1
    #|}
    #|
    #|///|
    #|test "math ok" {
    #|  assert_true(add_base(1) > 1)
    #|}
    #|EOF
    #|git add -A && git commit -q -m "baseline"
    #|git rev-parse refs/heads/master
  let base_sha = match real_bash(procs, init_script, cwd=Some(repo)) {
    Ok(sha) => sha
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(schedule_seed, "init git repo failed: \{e}")
    }
  }

  let rng = SimRng::new(schedule_seed)
  let stats = SimFaultStats::new()

  // Candidate 1: clean feature commit calling 1-arg `verify(token)` (always passes alone!)
  let cand1_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > feat_1.mbt
    #|///|
    #|pub fn handle_extra(token : String) -> Bool {
    #|  verify(token)
    #|}
    #|
    #|///|
    #|test "feat1 ok" {
    #|  assert_true(handle_extra("tok"))
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-1: add handle_extra caller"
    #|git rev-parse HEAD
  let cand1_sha = match real_bash(procs, cand1_script, cwd=Some(repo)) {
    Ok(sha) => sha
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(schedule_seed, "cand-1 commit failed: \{e}")
    }
  }

  // Candidate 2: seeded scenario (0 = PAFT 2-arg verify migration, 1 = clean parallel, 2 = broken test)
  let mode2 = rng.next_int(3)
  let cand2_paft_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > auth.mbt
    #|///|
    #|pub fn verify(token : String, clock_ms : Int64) -> Bool {
    #|  token.length() > 0 && clock_ms >= 0L
    #|}
    #|EOF
    #|cat <<'EOF' > api.mbt
    #|///|
    #|pub fn handle(token : String) -> Bool {
    #|  verify(token, 100L)
    #|}
    #|
    #|///|
    #|test "handle ok" {
    #|  assert_true(handle("abc"))
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-2: migrate verify to 2 args (PAFT)"
    #|git rev-parse HEAD
  let cand2_clean_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > feat_2.mbt
    #|///|
    #|pub fn add_two(x : Int) -> Int {
    #|  add_base(x) + 1
    #|}
    #|
    #|///|
    #|test "feat2 ok" {
    #|  assert_true(add_two(1) > 1)
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-2: add add_two"
    #|git rev-parse HEAD
  let cand2_bad_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > feat_2_bad.mbt
    #|///|
    #|test "feat2 intentional fail" {
    #|  assert_true(false)
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-2: broken test candidate"
    #|git rev-parse HEAD
  let cand2_script = if mode2 == 0 {
    cand2_paft_script
  } else if mode2 == 1 {
    cand2_clean_script
  } else {
    cand2_bad_script
  }
  let cand2_sha = match real_bash(procs, cand2_script, cwd=Some(repo)) {
    Ok(sha) => sha
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(schedule_seed, "cand-2 commit failed: \{e}")
    }
  }

  // Candidate 3: seeded scenario (0 = clean independent feat_3, 1 = math.mbt evolution)
  let mode3 = rng.next_int(2)
  let cand3_clean_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > feat_3.mbt
    #|///|
    #|pub fn double_base(x : Int) -> Int {
    #|  add_base(x) * 2
    #|}
    #|
    #|///|
    #|test "feat3 ok" {
    #|  assert_true(double_base(1) > 1)
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-3: add double_base"
    #|git rev-parse HEAD
  let cand3_math_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > math.mbt
    #|///|
    #|pub fn add_base(x : Int) -> Int {
    #|  x + 2
    #|}
    #|
    #|///|
    #|test "math ok" {
    #|  assert_true(add_base(1) > 1)
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-3: update add_base"
    #|git rev-parse HEAD
  let cand3_script = if mode3 == 0 {
    cand3_clean_script
  } else {
    cand3_math_script
  }
  let cand3_sha = match real_bash(procs, cand3_script, cwd=Some(repo)) {
    Ok(sha) => sha
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(schedule_seed, "cand-3 commit failed: \{e}")
    }
  }

  // Return primary worktree cleanly to master
  match real_bash(procs, "git checkout -q master", cwd=Some(repo)) {
    Ok(_) => ()
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(schedule_seed, "checkout master failed: \{e}")
    }
  }

  let cand_commits : Map[String, String] = Map([])
  cand_commits["cand-1"] = cand1_sha
  cand_commits["cand-2"] = cand2_sha
  cand_commits["cand-3"] = cand3_sha

  let init_digests : Map[String, String] = Map([])
  init_digests["def:auth/fn/verify"] = "if:sha256:verify-1arg"
  init_digests["def:api/fn/handle"] = "if:sha256:handle-v1"
  init_digests["def:math/fn/add_base"] = "if:sha256:add_base-v1"

  let cfg = @q.GitMoonConfig::new(
    repo,
    wt_root,
    toolchain_digest,
    branch="master",
    moon_bin=moon_bin,
    command_timeout_ms=60000L,
  )
  let clock = @rt.ClockService::fake(1000L)
  let trace = @rt.TraceService::in_memory()
  let svcs = match
    @q.build_real_git_moon_services(
      cfg, procs, clock, trace, init_digests, cand_commits,
    ) {
    Ok(s) => s
    Err(e) => {
      cleanup_real_lab_dir(procs, lab_dir)
      return real_error_result(
        schedule_seed,
        "build_real_git_moon_services failed: \{e}",
      )
    }
  }
  let queue = @q.CommitQueue::new(@q.QueueConfig::default(toolchain_digest), svcs)

  // Propose all 3 candidates from the real baseline commit
  let w1 : Map[String, String] = Map([])
  w1["def:api/fn/handle_extra"] = "if:sha256:handle_extra-v1"
  ignore(
    queue.propose({
      id: "cand-1",
      quint_id: None,
      base_rev: "rev:\{base_sha}",
      base_seq: 0,
      read_set: [
        {
          logical_id: "def:auth/fn/verify",
          seen_digest: "if:sha256:verify-1arg",
          seen_version: 0,
        },
      ],
      write_defs: ["def:api/fn/handle_extra"],
      write_def_ids: [],
      write_digests: w1,
      touched_seams: ["api"],
      needs_leases: [],
      obligations: [
        {
          id: "ob:moon-test-1",
          kind: UnitTest,
          subject_candidate: "cand-1",
          closure_digest: "cl:sha256:real-cand-1",
          target_pkg: "root",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:real-cand-1",
    }),
  )

  let w2 : Map[String, String] = Map([])
  let c2_read_def = if mode2 == 0 {
    "def:auth/fn/verify"
  } else {
    "def:math/fn/add_base"
  }
  let c2_read_dig = if mode2 == 0 {
    "if:sha256:verify-1arg"
  } else {
    "if:sha256:add_base-v1"
  }
  let c2_write_def = if mode2 == 0 {
    w2["def:auth/fn/verify"] = "if:sha256:verify-2arg"
    "def:auth/fn/verify"
  } else if mode2 == 1 {
    w2["def:math/fn/add_two"] = "if:sha256:add_two-v1"
    "def:math/fn/add_two"
  } else {
    w2["def:math/fn/broken"] = "if:sha256:broken-v1"
    "def:math/fn/broken"
  }
  ignore(
    queue.propose({
      id: "cand-2",
      quint_id: None,
      base_rev: "rev:\{base_sha}",
      base_seq: 0,
      read_set: [
        { logical_id: c2_read_def, seen_digest: c2_read_dig, seen_version: 0 },
      ],
      write_defs: [c2_write_def],
      write_def_ids: [],
      write_digests: w2,
      touched_seams: ["auth", "math"],
      needs_leases: [],
      obligations: [
        {
          id: "ob:moon-test-2",
          kind: UnitTest,
          subject_candidate: "cand-2",
          closure_digest: "cl:sha256:real-cand-2",
          target_pkg: "root",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:real-cand-2",
    }),
  )

  let w3 : Map[String, String] = Map([])
  let c3_read_def = if mode3 == 0 {
    "def:api/fn/handle"
  } else {
    "def:math/fn/add_base"
  }
  let c3_read_dig = if mode3 == 0 {
    "if:sha256:handle-v1"
  } else {
    "if:sha256:add_base-v1"
  }
  let c3_write_def = if mode3 == 0 {
    w3["def:math/fn/double_base"] = "if:sha256:double_base-v1"
    "def:math/fn/double_base"
  } else {
    w3["def:math/fn/add_base"] = "if:sha256:add_base-v2"
    "def:math/fn/add_base"
  }
  ignore(
    queue.propose({
      id: "cand-3",
      quint_id: None,
      base_rev: "rev:\{base_sha}",
      base_seq: 0,
      read_set: [
        { logical_id: c3_read_def, seen_digest: c3_read_dig, seen_version: 0 },
      ],
      write_defs: [c3_write_def],
      write_def_ids: [],
      write_digests: w3,
      touched_seams: ["math"],
      needs_leases: [],
      obligations: [
        {
          id: "ob:moon-test-3",
          kind: UnitTest,
          subject_candidate: "cand-3",
          closure_digest: "cl:sha256:real-cand-3",
          target_pkg: "root",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:real-cand-3",
    }),
  )

  let cand_keys : Array[String] = ["cand-1", "cand-2", "cand-3"]
  let cov = DstCoverageCounters::new()
  let prev_statuses : Map[String, @q.CandStatus] = Map([])
  let ever_enqueued : Map[String, Bool] = Map([])
  let last_qlen : Ref[Int] = { val: 0 }
  observe_queue_coverage(
    queue,
    cand_keys,
    prev_statuses,
    ever_enqueued,
    last_qlen,
    cov,
  )

  // Always test one forged stale-evidence attack directly on cand-3 (or cand-1 via temporary forged verdict)
  // Note: validate_candidate with invalid external_verdicts transitions the candidate to Failed,
  // so target cand-3 on 50% of seeds, or check verify_evidence_binding via a separate candidate!
  // Better: propose an explicit adversarial decoy candidate `cand-forged` so cand-1..3 stay active!
  let w_forged : Map[String, String] = Map([])
  ignore(
    queue.propose({
      id: "cand-forged",
      quint_id: None,
      base_rev: "rev:\{base_sha}",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: w_forged,
      touched_seams: [],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:real-forged",
    }),
  )

  let sched : SimScheduler[RealSimOp] = SimScheduler::new()
  sched.enqueue(RealOpStaleAttack("cand-forged"))
  sched.enqueue(RealOpValidate("cand-1"))
  sched.enqueue(RealOpValidate("cand-2"))
  sched.enqueue(RealOpValidate("cand-3"))
  sched.enqueue(RealOpEnqueue("cand-1"))
  sched.enqueue(RealOpEnqueue("cand-2"))
  sched.enqueue(RealOpEnqueue("cand-3"))
  if rng.chance_bps(3500) {
    sched.enqueue(RealOpCancel("cand-3"))
  }
  sched.enqueue(RealOpEvalBatch(2))
  sched.enqueue(RealOpEvalBatch(1))
  sched.enqueue(RealOpBisect(2))
  sched.enqueue(RealOpPublish(2))
  sched.enqueue(RealOpPublish(1))
  sched.enqueue(RealOpReplay("cand-2"))
  sched.enqueue(RealOpReplay("cand-3"))

  let mut steps = 0
  let mut quiescence_steps = 0
  let mut inv_checks = 0
  let mut stale_rejected = 0
  let mut violations = 0
  let mut liveness_violations = 0
  let mut err_detail = ""

  while !sched.is_empty() {
    let op = match sched.next_event(rng, 2500, stats) {
      Some(o) => o
      None => break
    }
    steps = steps + 1
    match op {
      RealOpValidate(cid) => ignore(queue.validate_candidate(cid))
      RealOpStaleAttack(cid) => {
        let forged : @rt.EvidenceVerdict = {
          evidence_id: "ev:real-forged:\{cid}",
          subject_candidate: cid,
          closure_digest: "cl:sha256:WRONG_REAL_CLOSURE",
          obligation_id: "ob:forged",
          status: Passed,
          verification_method: "moon-test",
          toolchain_digest,
          receipt_digest: "rcpt:forged",
          duration_ms: 1L,
          superseded: false,
        }
        match queue.validate_candidate(cid, external_verdicts=[forged]) {
          Err(_) => stale_rejected = stale_rejected + 1
          Ok(_) => {
            violations = violations + 1
            if err_detail.is_empty() {
              err_detail = "real-git DST accepted forged stale evidence for \{cid}"
            }
          }
        }
      }
      RealOpEnqueue(cid) => ignore(queue.enqueue_candidate(cid))
      RealOpEvalBatch(k) =>
        if k >= 1 && k <= queue.queue.length() {
          ignore(queue.eval_spec_batch(k))
        }
      RealOpPublish(k) =>
        if k >= 1 && k <= queue.queue.length() {
          ignore(queue.publish_batch(k))
        }
      RealOpBisect(k) =>
        if k >= 1 && k <= queue.queue.length() {
          ignore(queue.bisect_batch(k))
        }
      RealOpReplay(cid) => ignore(queue.replay_candidate(cid))
      RealOpCancel(cid) =>
        ignore(queue.cancel_candidate(cid, UserRequested("real-dst-cancel")))
    }

    observe_queue_coverage(
      queue,
      cand_keys,
      prev_statuses,
      ever_enqueued,
      last_qlen,
      cov,
    )
    inv_checks = inv_checks + 1
    let invs = queue.check_invariants()
    if !invs.is_empty() {
      violations = violations + invs.length()
      if err_detail.is_empty() {
        err_detail = @debug.to_string(invs[0])
      }
      break
    }
  }

  // Bounded quiescence drain on real Git + real `moon`
  let max_quiescence = 32
  if violations == 0 {
    while quiescence_steps < max_quiescence &&
      has_active_candidates(queue, cand_keys) {
      quiescence_steps = quiescence_steps + 1
      steps = steps + 1
      let mut progressed = false

      if !queue.queue.is_empty() {
        let qlen = queue.queue.length()
        let mut best_pass = 0
        for k in 1..<=qlen {
          if queue.spec_results.get(k) == Some(SpecPass) {
            best_pass = k
          }
        }
        if best_pass > 0 {
          match queue.publish_batch(best_pass) {
            Ok(_) => progressed = true
            Err(_) => {
              queue.spec_results[best_pass] = SpecFail
              ignore(queue.bisect_batch(best_pass))
              progressed = true
            }
          }
        } else {
          let mut fail_k = 0
          for k in 1..<=qlen {
            if queue.spec_results.get(k) == Some(SpecFail) {
              fail_k = k
              break
            }
          }
          if fail_k > 0 {
            ignore(queue.bisect_batch(fail_k))
            progressed = true
          } else {
            let target_k = if queue.spec_results.get(qlen) == Some(SpecPending) {
              qlen
            } else {
              1
            }
            ignore(queue.eval_spec_batch(target_k))
            progressed = true
          }
        }
      }

      if !progressed {
        for key in cand_keys {
          match queue.candidates.get(key) {
            Some(c) if c.status == Validated => {
              if !queue.read_set_matches_head(c) {
                ignore(queue.replay_candidate(key))
              } else {
                ignore(queue.enqueue_candidate(key))
              }
              progressed = true
              break
            }
            _ => ()
          }
        }
      }

      if !progressed {
        for key in cand_keys {
          match queue.candidates.get(key) {
            Some(c) if c.status == Proposed => {
              if !queue.read_set_matches_head(c) {
                ignore(queue.replay_candidate(key))
              } else {
                ignore(queue.validate_candidate(key))
              }
              progressed = true
              break
            }
            _ => ()
          }
        }
      }

      observe_queue_coverage(
        queue,
        cand_keys,
        prev_statuses,
        ever_enqueued,
        last_qlen,
        cov,
      )
      inv_checks = inv_checks + 1
      let invs = queue.check_invariants()
      if !invs.is_empty() {
        violations = violations + invs.length()
        if err_detail.is_empty() {
          err_detail = @debug.to_string(invs[0])
        }
        break
      }
      if !progressed {
        break
      }
    }

    if violations == 0 {
      for key in cand_keys {
        match queue.candidates.get(key) {
          Some(c) =>
            if !is_terminal_cand_status(c.status) {
              liveness_violations = liveness_violations + 1
              if err_detail.is_empty() {
                err_detail = "real-git liveness violation: \{key} stuck in \{@debug.to_string(c.status)}"
              }
            }
          None => ()
        }
      }
    }
  }

  // Verify real Git ref state, stale CAS refusal, and zero leaked worktrees
  let final_head_sha = match @q.git_head_sha(procs, cfg) {
    Ok(s) => s
    Err(e) => {
      violations = violations + 1
      if err_detail.is_empty() {
        err_detail = "git_head_sha failed: \{e}"
      }
      base_sha
    }
  }
  let git_head_advanced = final_head_sha != base_sha
  if "rev:\{final_head_sha}" != queue.head_rev_id {
    violations = violations + 1
    if err_detail.is_empty() {
      err_detail = "real Git ref rev:\{final_head_sha} diverged from queue.head_rev_id \{queue.head_rev_id}"
    }
  }

  // Verify stale CAS publish against old base_sha is refused by Git itself once head advanced
  let stale_cas_refused = if git_head_advanced {
    match @q.git_cas_publish_ref(procs, cfg, base_sha, cand1_sha) {
      Err(_) => true
      Ok(_) => {
        violations = violations + 1
        if err_detail.is_empty() {
          err_detail = "stale Git CAS publish against base_sha succeeded unexpectedly!"
        }
        false
      }
    }
  } else {
    false
  }

  let worktrees_leaked = match
    real_bash(procs, "git worktree list", cwd=Some(repo)) {
    Ok(wt_out) => count_leaked_cell_worktrees(wt_out)
    Err(_) => 0
  }
  if worktrees_leaked > 0 {
    violations = violations + 1
    if err_detail.is_empty() {
      err_detail = "leaked \{worktrees_leaked} Git cell worktrees!"
    }
  }

  // Always clean up the isolated temp lab directory!
  cleanup_real_lab_dir(procs, lab_dir)

  let m = queue.metrics
  cov.bisections = m.bisections.to_int64()
  cov.replays = m.replays.to_int64()
  cov.replay_conflicts = m.replay_conflicts.to_int64()
  cov.cancels = m.cancellations.to_int64()
  cov.reverts = m.reverts_landed.to_int64()

  {
    schedule_seed,
    steps,
    quiescence_steps,
    invariant_checks: inv_checks,
    commits_landed: m.commits,
    replays: m.replays,
    bisections: m.bisections,
    cancellations: m.cancellations,
    stale_attacks_rejected: stale_rejected,
    stale_cas_refused,
    git_head_advanced,
    worktrees_leaked,
    invariant_violations: violations,
    liveness_violations,
    coverage: cov,
    error_detail: err_detail,
  }
}

///|
/// Execute a sample-seed DST campaign (`num_schedules` seeds) against REAL
/// Git repositories, worktrees, `git merge-tree`, CAS `git update-ref`,
/// `moon test`, and `moon check` via `hoskinson/agentic_queue`.
pub fn run_real_git_dst_campaign(
  base_seed : UInt64,
  num_schedules : Int,
  procs : @rt.ProcessService,
  work_dir : String,
  moon_bin : String,
  toolchain_digest? : String = "tc:sha256:real-git-dst",
) -> RealGitDstSummary {
  let run_dir = "\{work_dir}/run-\{base_seed}"
  let mut total_steps = 0
  let mut total_invariant_checks = 0
  let mut total_commits_landed = 0
  let mut total_replays = 0
  let mut total_bisections = 0
  let mut total_cancellations = 0
  let mut total_stale_attacks_rejected = 0
  let mut stale_cas_refusals_verified = 0
  let mut git_heads_advanced = 0
  let mut total_worktrees_leaked = 0
  let mut invariant_violations = 0
  let mut liveness_violations = 0
  let mut has_err = false
  let mut first_error_seed = 0UL
  let mut first_error_detail = ""
  let cov = DstCoverageCounters::new()

  for i in 0..<num_schedules {
    let sched_seed = dst_schedule_seed_at(base_seed, i)
    let r = run_one_real_git_dst_schedule(
      sched_seed,
      procs,
      run_dir,
      moon_bin,
      toolchain_digest~,
    )
    total_steps = total_steps + r.steps
    total_invariant_checks = total_invariant_checks + r.invariant_checks
    total_commits_landed = total_commits_landed + r.commits_landed
    total_replays = total_replays + r.replays
    total_bisections = total_bisections + r.bisections
    total_cancellations = total_cancellations + r.cancellations
    total_stale_attacks_rejected = total_stale_attacks_rejected +
      r.stale_attacks_rejected
    if r.stale_cas_refused {
      stale_cas_refusals_verified = stale_cas_refusals_verified + 1
    }
    if r.git_head_advanced {
      git_heads_advanced = git_heads_advanced + 1
    }
    total_worktrees_leaked = total_worktrees_leaked + r.worktrees_leaked
    invariant_violations = invariant_violations + r.invariant_violations
    liveness_violations = liveness_violations + r.liveness_violations
    cov.add_from(r.coverage)
    if (r.invariant_violations > 0 || r.liveness_violations > 0) && !has_err {
      has_err = true
      first_error_seed = sched_seed
      first_error_detail = r.error_detail
    }
  }

  // Clean up per-run wrapper directory
  cleanup_real_lab_dir(procs, run_dir)

  {
    base_seed,
    schedules_run: num_schedules,
    total_steps,
    total_invariant_checks,
    total_commits_landed,
    total_replays,
    total_bisections,
    total_cancellations,
    total_stale_attacks_rejected,
    stale_cas_refusals_verified,
    git_heads_advanced,
    total_worktrees_leaked,
    invariant_violations,
    liveness_violations,
    first_error_seed,
    first_error_detail,
    coverage: cov,
  }
}

///|
pub fn real_git_dst_summary_to_json(s : RealGitDstSummary) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["base_seed"] = Json::string(s.base_seed.to_string())
  obj["schedules_run"] = Json::number(s.schedules_run.to_double())
  obj["total_steps"] = Json::number(s.total_steps.to_double())
  obj["total_invariant_checks"] = Json::number(
    s.total_invariant_checks.to_double(),
  )
  obj["total_commits_landed"] = Json::number(s.total_commits_landed.to_double())
  obj["total_replays"] = Json::number(s.total_replays.to_double())
  obj["total_bisections"] = Json::number(s.total_bisections.to_double())
  obj["total_cancellations"] = Json::number(s.total_cancellations.to_double())
  obj["total_stale_attacks_rejected"] = Json::number(
    s.total_stale_attacks_rejected.to_double(),
  )
  obj["stale_cas_refusals_verified"] = Json::number(
    s.stale_cas_refusals_verified.to_double(),
  )
  obj["git_heads_advanced"] = Json::number(s.git_heads_advanced.to_double())
  obj["total_worktrees_leaked"] = Json::number(
    s.total_worktrees_leaked.to_double(),
  )
  obj["invariant_violations"] = Json::number(s.invariant_violations.to_double())
  obj["liveness_violations"] = Json::number(s.liveness_violations.to_double())
  obj["first_error_seed"] = Json::string(s.first_error_seed.to_string())
  obj["first_error_detail"] = Json::string(s.first_error_detail)
  obj["coverage"] = dst_coverage_to_json(s.coverage)
  Json::object(obj)
}
