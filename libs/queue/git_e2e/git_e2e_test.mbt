///|
/// Real Git worktree + Real `moon check` / `moon test` End-to-End Integration Tests!
/// Exercises the REAL `CommitQueue` engine against a real temporary local Git repository
/// and real MoonBit 1.0 RC1 project in a portable writable scratch directory
/// (`TMPDIR` -> `/mnt/ai-scratch` when writable -> `/tmp` fallback).

///|
fn sh_ok(
  procs : @rt.ProcessService,
  cmd : String,
  cwd? : String? = None,
) -> String {
  match
    (procs.exec)({
      program: "/bin/bash",
      args: ["-euo", "pipefail", "-c", cmd],
      cwd,
      env: Map([]),
      timeout_ms: 30000L,
    }) {
    Success(po) =>
      if po.exit_code == 0 {
        po.stdout.trim().to_owned()
      } else {
        abort("cmd failed (exit \{po.exit_code}): \{cmd}\nstdout=\{po.stdout}\nstderr=\{po.stderr}")
      }
    Failure(pe) => abort("cmd error: \{pe.message}")
    _ => abort("cmd interrupted/defect")
  }
}

///|
fn mk_portable_e2e_lab(procs : @rt.ProcessService, label : String) -> String {
  sh_ok(
    procs,
    "if [ -n \"${TMPDIR:-}\" ] && [ -d \"${TMPDIR}\" ] && [ -w \"${TMPDIR}\" ]; then base=\"${TMPDIR%/}/selune-runtime-queue\"; elif [ -d /mnt/ai-scratch ] && [ -w /mnt/ai-scratch ]; then base='/mnt/ai-scratch/mbt-work/runtime-queue'; else base='/tmp/selune-runtime-queue'; fi; mkdir -p \"$base\" && mktemp -d \"$base/\{label}-XXXXXX\"",
  )
}

///|
fn rm_portable_e2e_lab(procs : @rt.ProcessService, lab : String) -> Unit {
  ignore(sh_ok(procs, "LAB=\"\{lab}\"; rm -rf \"${LAB:?}\""))
}

///|
test "real Git worktrees + real moon check/test + Passes Alone Fails Together bisection + CAS refusal" {
  let procs = @hp.real_process_service()
  let lab = mk_portable_e2e_lab(procs, "git_e2e_lab")
  defer rm_portable_e2e_lab(procs, lab)
  let repo = "\{lab}/repo"
  let wt_root = "\{lab}/worktrees"
  let moon_bin = sh_ok(procs, "command -v moon || echo \"$HOME/.moon/bin/moon\"")

  // Set up clean temp MoonBit repo with baseline commit (NO AI attribution)
  ignore(
    sh_ok(
      procs,
      "mkdir -p \"\{repo}\" \"\{wt_root}\"",
    ),
  )
  ignore(
    sh_ok(
      procs,
      "git init -b master && git config user.name 'Selune Test' && git config user.email 'selune-test@example.invalid'",
      cwd=Some(repo),
    ),
  )
  let init_script =
    #|cat <<'EOF' > moon.mod
    #|name = "hoskinson/e2e_sample"
    #|version = "0.1.0"
    #|EOF
    #|cat <<'EOF' > moon.pkg
    #|// sample pkg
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
    #|git add -A && git commit -m "baseline"
  ignore(sh_ok(procs, init_script, cwd=Some(repo)))

  let base_sha = sh_ok(procs, "git rev-parse refs/heads/master", cwd=Some(repo))

  // Candidate A (changes api.mbt: adds a NEW caller `handle2` calling 1-arg `verify(token)`!)
  // Passes alone on baseline!
  let cand_a_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' > caller_extra.mbt
    #|///|
    #|pub fn handle2(token : String) -> Bool {
    #|  verify(token)
    #|}
    #|
    #|///|
    #|test "handle2 ok" {
    #|  assert_true(handle2("xyz"))
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-A: add caller handle2"
    #|git rev-parse HEAD
  let cand_a_sha = sh_ok(procs, cand_a_script, cwd=Some(repo))

  // Candidate B (migrates auth.mbt `verify(token)` -> `verify(token, clock_ms)` and updates api.mbt!)
  // Passes alone on baseline, but FAILS TOGETHER with Candidate A because A's `caller_extra.mbt` still calls 1-arg `verify(token)`!
  let cand_b_script =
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
    #|git add -A && git commit -q -m "cand-B: migrate verify to 2 args"
    #|git rev-parse HEAD
  let cand_b_sha = sh_ok(procs, cand_b_script, cwd=Some(repo))

  // Return main working tree to master
  ignore(sh_ok(procs, "git checkout -q master", cwd=Some(repo)))

  let cand_commits : Map[String, String] = Map([])
  cand_commits["cand-A"] = cand_a_sha
  cand_commits["cand-B"] = cand_b_sha

  let init_digests : Map[String, String] = Map([])
  init_digests["def:auth/fn/verify"] = "if:sha256:verify-1arg"
  init_digests["def:api/fn/handle"] = "if:sha256:handle-v1"

  let tc = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"
  let cfg = @q.GitMoonConfig::new(
    repo,
    wt_root,
    tc,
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
    Err(e) => abort("build_real_git_moon_services failed: \{e}")
  }

  let q = @q.CommitQueue::new(@q.QueueConfig::default(tc), svcs)

  // Propose Candidate A and Candidate B from the SAME base commit!
  let w_a : Map[String, String] = Map([])
  w_a["def:api/fn/handle2"] = "if:sha256:handle2-v1"
  assert_true(
    q.propose({
      id: "cand-A",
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
      write_defs: ["def:api/fn/handle2"],
      write_def_ids: [],
      write_digests: w_a,
      touched_seams: ["api"],
      needs_leases: [],
      obligations: [
        {
          id: "ob:moon-test-A",
          kind: UnitTest,
          subject_candidate: "cand-A",
          closure_digest: "cl:sha256:cand-A",
          target_pkg: "root",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:cand-A",
    })
    is Ok(_),
  )

  let w_b : Map[String, String] = Map([])
  w_b["def:auth/fn/verify"] = "if:sha256:verify-2arg"
  assert_true(
    q.propose({
      id: "cand-B",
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
      write_defs: ["def:auth/fn/verify"],
      write_def_ids: [],
      write_digests: w_b,
      touched_seams: ["auth", "api"],
      needs_leases: [],
      obligations: [
        {
          id: "ob:moon-test-B",
          kind: UnitTest,
          subject_candidate: "cand-B",
          closure_digest: "cl:sha256:cand-B",
          target_pkg: "root",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:cand-B",
    })
    is Ok(_),
  )

  // Both pass REAL `moon test` in isolation in their own detached locked Git worktrees!
  assert_true(q.validate_candidate("cand-A") is Ok(_))
  assert_true(q.validate_candidate("cand-B") is Ok(_))
  assert_true(q.enqueue_candidate("cand-A") is Ok(_))
  assert_true(q.enqueue_candidate("cand-B") is Ok(_))

  // Speculative batch [A] PASSES real whole-program `moon check`,
  // while speculative batch [A, B] FAILS real whole-program `moon check` ("Passes Alone, Fails Together"!)
  assert_eq(q.eval_spec_batch(1), Ok(SpecPass))
  assert_eq(q.eval_spec_batch(2), Ok(SpecFail))

  // Bisect [A, B] -> ejects B to Proposed, preserves A's SpecPass -> lands A atomically to Git `refs/heads/master`!
  match q.bisect_batch(2) {
    Ok(ejected) => assert_eq(ejected, ["cand-B"])
    Err(_) => fail("expected bisect_batch(2) to eject cand-B")
  }
  match q.publish_batch(1) {
    Ok(recs) => assert_eq(recs.length(), 1)
    Err(e) => fail("expected publish_batch(1) to land cand-A: \{@debug.to_string(e)}")
  }

  // Verify Git `refs/heads/master` actually moved atomically to the new landed commit containing `caller_extra.mbt`!
  let new_head = sh_ok(procs, "git rev-parse refs/heads/master", cwd=Some(repo))
  assert_true(new_head != base_sha)
  let files = sh_ok(procs, "git ls-tree --name-only refs/heads/master", cwd=Some(repo))
  assert_true(files.contains("caller_extra.mbt"))

  // Verify stale CAS publish against old `base_sha` is REFUSED by Git itself!
  assert_true(@q.git_cas_publish_ref(procs, cfg, base_sha, cand_b_sha) is Err(_))

  // Verify all 5 invariants hold and ZERO leaked worktrees remain!
  assert_eq(q.check_invariants(), [])
  let wt_list = sh_ok(procs, "git worktree list", cwd=Some(repo))
  assert_false(wt_list.contains("cell-"))
}

///|
test "P0-10 & P1-08 regression: unmapped batch members fail closed, validated tree bound at CAS, and real moon prove executes live" {
  let procs = @hp.real_process_service()
  let lab = mk_portable_e2e_lab(procs, "git_e2e_iter2_lab")
  defer rm_portable_e2e_lab(procs, lab)
  let repo = "\{lab}/repo"
  let wt_root = "\{lab}/worktrees"
  let moon_bin = sh_ok(procs, "command -v moon || echo \"$HOME/.moon/bin/moon\"")

  ignore(sh_ok(procs, "mkdir -p \"\{repo}\" \"\{wt_root}\""))
  ignore(
    sh_ok(
      procs,
      "git init -b master && git config user.name 'Selune Test' && git config user.email 'selune-test@example.invalid'",
      cwd=Some(repo),
    ),
  )
  let init_script =
    #|cat <<'EOF' > moon.mod
    #|name = "hoskinson/e2e_prove_sample"
    #|version = "0.1.0"
    #|EOF
    #|mkdir -p proved empty_proved
    #|cat <<'EOF' > proved/moon.pkg
    #|proof_enabled = true
    #|EOF
    #|cat <<'EOF' > proved/lib.mbt
    #|///|
    #|pub fn inc_pos(x : Int) -> Int where {
    #|  proof_require: x >= 0 && x < 1000,
    #|  proof_ensure: res => res == x + 1 && res > x,
    #|} {
    #|  x + 1
    #|}
    #|EOF
    #|cat <<'EOF' > empty_proved/moon.pkg
    #|proof_enabled = true
    #|EOF
    #|cat <<'EOF' > empty_proved/lib.mbt
    #|///|
    #|pub fn noop(x : Int) -> Int {
    #|  x
    #|}
    #|EOF
    #|git add -A && git commit -q -m "baseline"
  ignore(sh_ok(procs, init_script, cwd=Some(repo)))
  let base_sha = sh_ok(procs, "git rev-parse refs/heads/master", cwd=Some(repo))

  // Candidate A: clean valid edit
  let cand_a_script =
    #|git checkout -q --detach master
    #|cat <<'EOF' >> proved/lib.mbt
    #|
    #|///|
    #|pub fn add_two(x : Int) -> Int where {
    #|  proof_require: x >= 0 && x < 1000,
    #|  proof_ensure: res => res == x + 2,
    #|} {
    #|  x + 2
    #|}
    #|
    #|///|
    #|pub fn plain_helper(x : Int) -> Int {
    #|  x
    #|}
    #|EOF
    #|git add -A && git commit -q -m "cand-A"
    #|git rev-parse HEAD
  let cand_a_sha = sh_ok(procs, cand_a_script, cwd=Some(repo))
  ignore(sh_ok(procs, "git checkout -q master", cwd=Some(repo)))

  let cand_commits : Map[String, String] = Map([])
  cand_commits["cand-A"] = cand_a_sha
  // Deliberately omit "cand-unmapped"!

  let tc = "tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41"
  let cfg = @q.GitMoonConfig::new(
    repo,
    wt_root,
    tc,
    branch="master",
    moon_bin=moon_bin,
    command_timeout_ms=60000L,
  )
  let clock = @rt.ClockService::fake(2000L)
  let trace = @rt.TraceService::in_memory()
  let svcs = match
    @q.build_real_git_moon_services(
      cfg, procs, clock, trace, Map([]), cand_commits,
    ) {
    Ok(s) => s
    Err(e) => abort("build_real_git_moon_services failed: \{e}")
  }

  // 1. P0-10: create_worktree rejects unmapped candidate (never silently falls back to base!)
  assert_true((svcs.store.create_worktree)("cand-unmapped", "rev:\{base_sha}") is Err(_))

  // 2. P0-10: mixed batch [cand-A, cand-unmapped] fails closed in BOTH check_whole_program & publish_atomic!
  let batch_wt = match (svcs.store.create_worktree)("batch-mixed", "rev:\{base_sha}") {
    Ok(w) => w
    Err(e) => abort("batch worktree failed: \{e.message}")
  }
  let mixed_ck = (svcs.compiler.check_whole_program)(
    batch_wt,
    ["cand-A", "cand-unmapped"],
    "cl:batch:mixed",
  )
  assert_eq(mixed_ck.status, Failed)
  assert_true(
    (svcs.store.publish_atomic)(
      "rev:\{base_sha}",
      "rev:1",
      ["cand-A", "cand-unmapped"],
      Map([]),
    )
    is Err(_),
  )
  // Unvalidated single batch publish also fails closed!
  assert_true(
    (svcs.store.publish_atomic)("rev:\{base_sha}", "rev:1", ["cand-A"], Map([]))
    is Err(_),
  )
  // HEAD untouched!
  assert_eq(
    sh_ok(procs, "git rev-parse refs/heads/master", cwd=Some(repo)),
    base_sha,
  )

  // 3. P0-10: mutate candidate commit SHA AFTER validation -> publish_atomic MUST reject!
  let ok_ck = (svcs.compiler.check_whole_program)(batch_wt, ["cand-A"], "cl:batch:A")
  assert_eq(ok_ck.status, Passed)
  assert_true(ok_ck.receipt_digest.has_prefix("rcpt:tree:"))
  cand_commits["cand-A"] = base_sha // tamper mapping post-validation!
  assert_true(
    (svcs.store.publish_atomic)("rev:\{base_sha}", "rev:1", ["cand-A"], Map([]))
    is Err(_),
  )
  // Restore exact validated mapping -> CAS publish succeeds cleanly!
  cand_commits["cand-A"] = cand_a_sha
  assert_true(
    (svcs.store.publish_atomic)("rev:\{base_sha}", "rev:1", ["cand-A"], Map([]))
    is Ok(_),
  )
  ignore((svcs.store.remove_worktree)(batch_wt))

  // 4. P1-08 (C15 + Round-2 named-identity binding): real `moon prove` executes live!
  //    - Exact proved function names (`ob:inc_pos`, `proved::add_two`) -> Proved!
  //    - Mismatched obligation name (`ob:nonexistent_theorem`) in the SAME 2-goal package -> Unknown (REJECTED)!
  //    - Unproved plain function (`ob:plain_helper`) in the SAME 2-goal package -> Unknown (REJECTED)!
  //    - Package `empty_proved` with 0 goals -> Unknown (NEVER Proved on exit 0 alone!)
  let cand_wt = match (svcs.store.create_worktree)("cand-A", "rev:\{base_sha}") {
    Ok(w) => w
    Err(e) => abort("cand worktree failed: \{e.message}")
  }
  let real_proof_1 = (svcs.proofs.run_proof)(cand_wt, {
    id: "ob:inc_pos",
    kind: ProofContract,
    subject_candidate: "cand-A",
    closure_digest: "cl:sha256:cand-A",
    target_pkg: "proved",
  })
  assert_eq(real_proof_1.status, Proved)
  assert_true(real_proof_1.receipt_digest.contains("hoskinson/e2e_prove_sample/proved::inc_pos'vc"))
  assert_true(real_proof_1.receipt_digest.contains("goals=2"))

  let real_proof_2 = (svcs.proofs.run_proof)(cand_wt, {
    id: "proved::add_two",
    kind: ProofContract,
    subject_candidate: "cand-A",
    closure_digest: "cl:sha256:cand-A",
    target_pkg: "proved",
  })
  assert_eq(real_proof_2.status, Proved)
  assert_true(real_proof_2.receipt_digest.contains("hoskinson/e2e_prove_sample/proved::add_two'vc"))

  // Mismatched obligation name MUST be rejected even though `proved` exits 0 with 2 proved goals!
  let mismatched_proof = (svcs.proofs.run_proof)(cand_wt, {
    id: "ob:nonexistent_theorem",
    kind: ProofContract,
    subject_candidate: "cand-A",
    closure_digest: "cl:sha256:cand-A",
    target_pkg: "proved",
  })
  assert_eq(mismatched_proof.status, Unknown)
  assert_true(mismatched_proof.receipt_digest.contains("goal-not-found:nonexistent_theorem"))

  // Plain function without a proof contract MUST also be rejected even though `proved` proves 2 other goals!
  let unproved_fn = (svcs.proofs.run_proof)(cand_wt, {
    id: "ob:plain_helper",
    kind: ProofContract,
    subject_candidate: "cand-A",
    closure_digest: "cl:sha256:cand-A",
    target_pkg: "proved",
  })
  assert_eq(unproved_fn.status, Unknown)

  let empty_proof = (svcs.proofs.run_proof)(cand_wt, {
    id: "ob:noop",
    kind: ProofContract,
    subject_candidate: "cand-A",
    closure_digest: "cl:sha256:cand-A",
    target_pkg: "empty_proved",
  })
  assert_eq(empty_proof.status, Unknown)
  ignore((svcs.store.remove_worktree)(cand_wt))
}
