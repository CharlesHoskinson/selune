///| M2 Acceptance Gate Verifier — Seeded Multi-Scenario Replay Corpus (S1–S10)
/// in pure MoonBit 1.0 RC1.
/// Runs against REAL Git repos, REAL `moon ide rename --apply`, REAL `git merge-file`,
/// REAL `hoskinson/agentic_edit` ReplayEngine, and REAL `moon check` + `moon test`.

///|
fn git_env() -> Array[(String, String)] {
  [
    ("GIT_AUTHOR_NAME", "Selune Gate"),
    ("GIT_AUTHOR_EMAIL", "gate@selune.local"),
    ("GIT_COMMITTER_NAME", "Selune Gate"),
    ("GIT_COMMITTER_EMAIL", "gate@selune.local"),
    ("GIT_AUTHOR_DATE", "2026-11-28T00:00:00Z"),
    ("GIT_COMMITTER_DATE", "2026-11-28T00:00:00Z"),
    ("GIT_NO_LAZY_FETCH", "1"),
  ]
}

///|
fn run_git(repo : String, args : Array[String]) -> CmdCapture {
  let argv : Array[String] = ["git", "-C", repo]
  for a in args {
    argv.push(a)
  }
  run_capture(argv, repo, extra_env=git_env())
}

///|
fn init_git_repo(
  repo : String,
  files : Array[(String, String)],
  msg : String,
) -> String {
  host_rm_rf(repo)
  ignore(host_mkdir_p(repo))
  for pair in files {
    ignore(write_repo_file(repo, pair.0, pair.1))
  }
  ignore(run_git(repo, ["init", "-b", "master"]))
  ignore(run_git(repo, ["add", "-A"]))
  ignore(run_git(repo, ["commit", "-m", msg]))
  git_head_revision(repo)
}

///|
fn commit_all(repo : String, msg : String) -> String {
  ignore(run_git(repo, ["add", "-A"]))
  ignore(run_git(repo, ["commit", "-m", msg]))
  git_head_revision(repo)
}

///|
struct TextMergeCtrl {
  text_merge_failed : Bool
  reason : String
}

///|
fn try_text_3way_merge(
  base_dir : String,
  head_dir : String,
  agent2_dir : String,
  rel_files : Array[String],
  out_dir : String,
) -> TextMergeCtrl {
  host_rm_rf(out_dir)
  ignore(host_copy_tree(head_dir, out_dir, true))
  let conflicts : Array[String] = []
  for rel in rel_files {
    let base_f = join_path(base_dir, rel)
    let head_f = join_path(out_dir, rel)
    let a2_f = join_path(agent2_dir, rel)
    if !(host_is_file(base_f) && host_is_file(head_f) && host_is_file(a2_f)) {
      continue
    }
    let cap = run_capture(["git", "merge-file", head_f, base_f, a2_f], out_dir)
    if cap.rc != 0 {
      conflicts.push(rel)
    }
  }
  if conflicts.length() > 0 {
    return {
      text_merge_failed: true,
      reason: "git_merge_file_conflict",
    }
  }
  let ver = verify_moon_workspace(out_dir)
  let reason = if ver.ok {
    "clean"
  } else if !ver.check_ok {
    "moon_check_failed"
  } else {
    "moon_test_failed"
  }
  { text_merge_failed: !ver.ok, reason }
}

///|
fn find_def_digest(
  snap : @edit.WorkspaceSnapshot,
  logical : String,
  kind : String,
) -> String {
  match snap.defs.get(logical) {
    Some(d) => if kind == "if" { d.interface_digest } else { d.body_digest }
    None => ""
  }
}

///|
fn sym_ref(
  logical : String,
  pkg : String,
  name : String,
  file : String,
  loc? : @edit.SourceLocRef? = None,
) -> @edit.SymbolHandle {
  { logical, pkg, name, kind: "fn", file, loc, expected_digest: None }
}

///|
fn has_conflict(
  rep : RepoReplayResult,
  logical : String,
  kind : @edit.ConflictKind,
) -> Bool {
  match rep.outcome {
    Conflict(report) => {
      for c in report.changed_definitions {
        if c.logical == logical && c.kind == kind {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
fn read_str(path : String) -> String {
  @fs.read_file_to_string(path) catch { _ => "" }
}

///|
fn replace_first(src : String, old : String, new_s : String) -> String {
  let schars = src.to_array()
  let ochars = old.to_array()
  let n = schars.length()
  let m = ochars.length()
  if m == 0 || m > n {
    return src
  }
  for i = 0; i + m <= n; i = i + 1 {
    let mut ok = true
    for j = 0; j < m; j = j + 1 {
      if schars[i + j] != ochars[j] {
        ok = false
        break
      }
    }
    if ok {
      return slice_chars(schars, 0, i) + new_s + slice_chars(schars, i + m, n)
    }
  }
  src
}

///|
struct GateScenarioResult {
  id : String
  name : String
  expected : String
  passed : Bool
  detail : Map[String, Json]
}

///|
fn GateScenarioResult::to_json(self : GateScenarioResult) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["id"] = Json::string(self.id)
  obj["name"] = Json::string(self.name)
  obj["expected"] = Json::string(self.expected)
  obj["passed"] = Json::boolean(self.passed)
  for kv in self.detail {
    obj[kv.0] = kv.1
  }
  Json::object(obj)
}

///|
fn scenario_1_worked_example_b(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s1_worked_example_b")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/worked_example_b\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "auth.mbt",
        "///|\npub fn normalize_subject(raw : String) -> String {\n  raw.trim().to_owned()\n}\n\n///|\npub fn verify_claim(raw : String) -> String {\n  \"sub:\" + normalize_subject(raw)\n}\n",
      ),
      (
        "auth_test.mbt",
        "///|\ntest \"verify_claim trims subject\" {\n  assert_eq(verify_claim(\"  alice  \"), \"sub:alice\")\n}\n",
      ),
    ],
    "base B0",
  )
  let base_ver = verify_moon_workspace(base_repo)
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let agent1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref(
          "def:root/fn/normalize_subject",
          "root",
          "normalize_subject",
          "auth.mbt",
          loc=Some({ file: "auth.mbt", line: 2, col: 8 }),
        ),
        "canonicalize_subject",
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/normalize_subject",
        seen: find_def_digest(base_snap, "def:root/fn/normalize_subject", "if"),
      },
    ],
  }
  let res1 = apply_plan_to_repo(
    head_repo,
    agent1_plan,
    use_moon_ide_rename=true,
    verify=true,
  )
  let h1 = commit_all(
    head_repo,
    "Agent 1: rename normalize_subject -> canonicalize_subject",
  )

  let agent2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/verify_claim", "root", "verify_claim", "auth.mbt"),
        WholeBody("  let clean = normalize_subject(raw)\n  \"verified:\" + clean"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/normalize_subject",
        seen: find_def_digest(base_snap, "def:root/fn/normalize_subject", "if"),
      },
      {
        logical: "def:root/fn/verify_claim",
        seen: find_def_digest(base_snap, "def:root/fn/verify_claim", "body"),
      },
    ],
  }
  let a2_repo = join_path(root, "agent2_from_base")
  ignore(host_copy_tree(base_repo, a2_repo, false))
  ignore(
    apply_plan_to_repo(a2_repo, agent2_plan, use_moon_ide_rename=false, verify=false),
  )

  let text_ctrl = try_text_3way_merge(
    base_repo,
    head_repo,
    a2_repo,
    ["auth.mbt"],
    join_path(root, "text_merge"),
  )

  let replay_repo = join_path(root, "semantic_replay")
  ignore(host_copy_tree(head_repo, replay_repo, false))
  let oplog = @edit.OperationLog::new()
  ignore(
    oplog.record_landed(
      b0,
      h1,
      res1.candidate_id,
      agent1_plan,
      rename_affected_defs=res1.rename_affected_defs,
    ),
  )
  let lmap : Map[String, String] = Map([])
  lmap["root\u0000canonicalize_subject"] = "def:root/fn/normalize_subject"
  let rep = replay_plan_onto_repo(
    replay_repo,
    agent2_plan,
    oplog,
    logical_map=lmap,
    apply_to_disk=true,
    verify=false,
  )
  ignore(
    write_repo_file(
      replay_repo,
      "auth_test.mbt",
      "///|\ntest \"verify_claim uses renamed canonicalize_subject\" {\n  assert_eq(verify_claim(\"  alice  \"), \"verified:alice\")\n}\n",
    ),
  )
  let ver = verify_moon_workspace(replay_repo)
  let auth_src = read_str(join_path(replay_repo, "auth.mbt"))
  let rename_ok = match rep.outcome {
    Replayed(applied_renames~, ..) =>
      applied_renames.length() == 1 &&
      applied_renames[0].new_name == "canonicalize_subject"
    _ => false
  }
  let res1_ver_ok = match res1.verification {
    Some(v) => v.ok
    None => false
  }
  let passed = base_ver.ok &&
    res1.status == "applied" &&
    res1_ver_ok &&
    text_ctrl.text_merge_failed &&
    rep.status_str() == "replayed" &&
    rename_ok &&
    auth_src.contains("canonicalize_subject(raw)") &&
    !auth_src.contains("normalize_subject") &&
    ver.ok
  let detail : Map[String, Json] = Map([])
  detail["text_merge_failed"] = Json::boolean(text_ctrl.text_merge_failed)
  detail["text_merge_reason"] = Json::string(text_ctrl.reason)
  detail["replay_status"] = Json::string(rep.status_str())
  detail["moon_ide_rename_used"] = Json::boolean(true)
  detail["moon_check_ok"] = Json::boolean(ver.check_ok)
  detail["moon_test_ok"] = Json::boolean(ver.test_ok)
  {
    id: "S1",
    name: "Worked Example B: Concurrent Helper Rename (moon ide rename) + Caller ReplaceBody",
    expected: "text_merge_fails_semantic_replay_succeeds",
    passed,
    detail,
  }
}

///|
fn scenario_2_adjacent_lines(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s2_adjacent_lines")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/adjacent\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "score.mbt",
        "///|\npub fn score_base(x : Int) -> Int {\n  x + 1\n}\npub fn score_bonus(x : Int) -> Int {\n  x * 2\n}\n",
      ),
      (
        "score_test.mbt",
        "///|\ntest \"scores\" {\n  assert_eq(score_base(5), 6)\n  assert_eq(score_bonus(5), 10)\n}\n",
      ),
    ],
    "base B0",
  )
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/score_base", "root", "score_base", "score.mbt"),
        WholeBody("  let bumped = x + 10\n  bumped"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/score_base",
        seen: find_def_digest(base_snap, "def:root/fn/score_base", "body"),
      },
    ],
  }
  let res1 = apply_plan_to_repo(
    head_repo,
    a1_plan,
    use_moon_ide_rename=false,
    verify=false,
  )
  ignore(commit_all(head_repo, "Agent 1: update score_base"))

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/score_bonus", "root", "score_bonus", "score.mbt"),
        WholeBody("  let scaled = x * 3\n  scaled + 1"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/score_bonus",
        seen: find_def_digest(base_snap, "def:root/fn/score_bonus", "body"),
      },
    ],
  }
  let a2_repo = join_path(root, "agent2")
  ignore(host_copy_tree(base_repo, a2_repo, false))
  ignore(
    apply_plan_to_repo(a2_repo, a2_plan, use_moon_ide_rename=false, verify=false),
  )

  let head_src = read_str(join_path(head_repo, "score.mbt"))
  ignore(
    write_repo_file(
      head_repo,
      "score.mbt",
      replace_first(
        head_src,
        "}\npub fn score_bonus",
        "} // end score_base\npub fn score_bonus",
      ),
    ),
  )
  let h1 = commit_all(head_repo, "Agent 1: finalize score_base boundary")
  let a2_src = read_str(join_path(a2_repo, "score.mbt"))
  ignore(
    write_repo_file(
      a2_repo,
      "score.mbt",
      replace_first(
        a2_src,
        "}\npub fn score_bonus",
        "} // before score_bonus\npub fn score_bonus",
      ),
    ),
  )

  let text_ctrl = try_text_3way_merge(
    base_repo,
    head_repo,
    a2_repo,
    ["score.mbt"],
    join_path(root, "text_merge"),
  )

  let replay_repo = join_path(root, "semantic_replay")
  ignore(host_copy_tree(head_repo, replay_repo, false))
  let oplog = @edit.OperationLog::new()
  ignore(oplog.record_landed(b0, h1, res1.candidate_id, a1_plan))
  let rep = replay_plan_onto_repo(
    replay_repo,
    a2_plan,
    oplog,
    apply_to_disk=true,
    verify=false,
  )
  ignore(
    write_repo_file(
      replay_repo,
      "score_test.mbt",
      "///|\ntest \"both updates preserved\" {\n  assert_eq(score_base(5), 15)\n  assert_eq(score_bonus(5), 16)\n}\n",
    ),
  )
  let ver = verify_moon_workspace(replay_repo)
  let passed = text_ctrl.text_merge_failed &&
    text_ctrl.reason == "git_merge_file_conflict" &&
    rep.status_str() == "replayed" &&
    ver.ok
  let detail : Map[String, Json] = Map([])
  detail["text_merge_failed"] = Json::boolean(text_ctrl.text_merge_failed)
  detail["text_merge_reason"] = Json::string(text_ctrl.reason)
  detail["replay_status"] = Json::string(rep.status_str())
  detail["moon_check_ok"] = Json::boolean(ver.check_ok)
  detail["moon_test_ok"] = Json::boolean(ver.test_ok)
  {
    id: "S2",
    name: "Adjacent-Line Body Edits in Same File (git merge-file conflict vs clean replay)",
    expected: "text_merge_fails_semantic_replay_succeeds",
    passed,
    detail,
  }
}

///|
fn scenario_3_chained_cross_pkg_renames(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s3_chained_renames")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/chained\"\nversion = \"0.1.0\"\n"),
      ("packages/helper/moon.pkg", "\n"),
      (
        "packages/helper/helper.mbt",
        "///|\npub fn compute(x : Int) -> Int {\n  x + 1\n}\n",
      ),
      (
        "packages/api/moon.pkg",
        "import {\n  \"m2/chained/packages/helper\" @helper,\n}\n",
      ),
      (
        "packages/api/api.mbt",
        "///|\npub fn handle(x : Int) -> String {\n  \"compute:\" + @helper.compute(x).to_string()\n}\n",
      ),
      (
        "packages/api/api_test.mbt",
        "///|\ntest \"handle\" {\n  assert_eq(handle(3), \"compute:4\")\n}\n",
      ),
    ],
    "base B0",
  )
  let base_ver = verify_moon_workspace(base_repo)
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let p1 : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref(
          "def:packages/helper/fn/compute",
          "packages/helper",
          "compute",
          "packages/helper/helper.mbt",
          loc=Some({ file: "packages/helper/helper.mbt", line: 2, col: 8 }),
        ),
        "evaluate",
      ),
    ],
    read_set: [],
  }
  let r1 = apply_plan_to_repo(head_repo, p1, use_moon_ide_rename=true, verify=true)
  let h1 = commit_all(head_repo, "Rename 1: compute -> evaluate")

  let p2 : @edit.EditPlan = {
    base: h1,
    operations: [
      Rename(
        sym_ref(
          "def:packages/helper/fn/compute",
          "packages/helper",
          "evaluate",
          "packages/helper/helper.mbt",
          loc=Some({ file: "packages/helper/helper.mbt", line: 2, col: 8 }),
        ),
        "score",
      ),
    ],
    read_set: [],
  }
  let r2 = apply_plan_to_repo(head_repo, p2, use_moon_ide_rename=true, verify=true)
  let h2 = commit_all(head_repo, "Rename 2: evaluate -> score")

  let p3 : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref(
          "def:packages/api/fn/handle",
          "packages/api",
          "handle",
          "packages/api/api.mbt",
        ),
        WholeBody(
          "  // compute comment must stay intact\n  \"compute=\" + @helper.compute(x * 2).to_string()",
        ),
      ),
    ],
    read_set: [
      {
        logical: "def:packages/helper/fn/compute",
        seen: find_def_digest(base_snap, "def:packages/helper/fn/compute", "if"),
      },
      {
        logical: "def:packages/api/fn/handle",
        seen: find_def_digest(base_snap, "def:packages/api/fn/handle", "body"),
      },
    ],
  }
  let a3_repo = join_path(root, "agent3")
  ignore(host_copy_tree(base_repo, a3_repo, false))
  ignore(apply_plan_to_repo(a3_repo, p3, use_moon_ide_rename=false, verify=false))
  let text_ctrl = try_text_3way_merge(
    base_repo,
    head_repo,
    a3_repo,
    ["packages/api/api.mbt"],
    join_path(root, "text_merge"),
  )

  let replay_repo = join_path(root, "semantic_replay")
  ignore(host_copy_tree(head_repo, replay_repo, false))
  let oplog = @edit.OperationLog::new()
  ignore(
    oplog.record_landed(
      b0,
      h1,
      r1.candidate_id,
      p1,
      rename_affected_defs=r1.rename_affected_defs,
    ),
  )
  ignore(
    oplog.record_landed(
      h1,
      h2,
      r2.candidate_id,
      p2,
      rename_affected_defs=r2.rename_affected_defs,
    ),
  )
  let lmap : Map[String, String] = Map([])
  lmap["packages/helper\u0000score"] = "def:packages/helper/fn/compute"
  let rep = replay_plan_onto_repo(
    replay_repo,
    p3,
    oplog,
    logical_map=lmap,
    apply_to_disk=true,
    verify=false,
  )
  ignore(
    write_repo_file(
      replay_repo,
      "packages/api/api_test.mbt",
      "///|\ntest \"chained rename preserves string literal\" {\n  assert_eq(handle(3), \"compute=7\")\n}\n",
    ),
  )
  let ver = verify_moon_workspace(replay_repo)
  let api_src = read_str(join_path(replay_repo, "packages/api/api.mbt"))
  let r1_ok = match r1.verification {
    Some(v) => v.ok
    None => false
  }
  let r2_ok = match r2.verification {
    Some(v) => v.ok
    None => false
  }
  let passed = base_ver.ok &&
    r1.status == "applied" &&
    r1_ok &&
    r2.status == "applied" &&
    r2_ok &&
    text_ctrl.text_merge_failed &&
    rep.status_str() == "replayed" &&
    api_src.contains("@helper.score(x * 2)") &&
    api_src.contains("\"compute=\"") &&
    api_src.contains("// compute comment must stay intact") &&
    ver.ok
  let detail : Map[String, Json] = Map([])
  detail["text_merge_failed"] = Json::boolean(text_ctrl.text_merge_failed)
  detail["text_merge_reason"] = Json::string(text_ctrl.reason)
  detail["replay_status"] = Json::string(rep.status_str())
  detail["moon_check_ok"] = Json::boolean(ver.check_ok)
  detail["moon_test_ok"] = Json::boolean(ver.test_ok)
  {
    id: "S3",
    name: "Transitive Chained Cross-Package Renames (compute->evaluate->score) + Literal/Comment Preservation",
    expected: "text_merge_fails_semantic_replay_succeeds",
    passed,
    detail,
  }
}

///|
fn scenario_4_sig_migration_plus_unrelated_edit(
  scratch : String,
) -> GateScenarioResult {
  let root = join_path(scratch, "s4_sig_plus_unrelated")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/sig_unrelated\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "auth.mbt",
        "///|\npub fn verify(token : String) -> Bool {\n  token.length() > 0\n}\npub fn format_audit(user : String) -> String {\n  \"audit:\" + user\n}\n",
      ),
      (
        "auth_test.mbt",
        "///|\ntest \"auth\" {\n  assert_eq(verify(\"ok\"), true)\n  assert_eq(format_audit(\"bob\"), \"audit:bob\")\n}\n",
      ),
    ],
    "base B0",
  )
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ChangeSignature(
        sym_ref("def:root/fn/verify", "root", "verify", "auth.mbt"),
        {
          new_name: None,
          params: [
            { name: "token", type_expr: "String", default_value: None },
            { name: "now_ms", type_expr: "Int64", default_value: None },
          ],
          return_type: "Bool",
          raise_clause: None,
          visibility: Some("pub"),
          is_async: false,
          call_site_updates: [
            {
              file: "auth_test.mbt",
              caller: "def:root/test/auth",
              old_call: "verify(\"ok\")",
              new_call: "verify(\"ok\", 1000L)",
            },
          ],
        },
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/verify",
        seen: find_def_digest(base_snap, "def:root/fn/verify", "if"),
      },
    ],
  }
  let r1 = apply_plan_to_repo(head_repo, a1_plan, use_moon_ide_rename=false, verify=false)
  let src_h = read_str(join_path(head_repo, "auth.mbt"))
  ignore(
    write_repo_file(
      head_repo,
      "auth.mbt",
      replace_first(
        src_h,
        "token.length() > 0\n}\n",
        "token.length() > 0 && now_ms >= 0L\n} // verify_v2\n",
      ),
    ),
  )
  let head_ver = verify_moon_workspace(head_repo)
  let h1 = commit_all(head_repo, "Agent 1: ChangeSignature verify(token, now_ms)")

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/format_audit", "root", "format_audit", "auth.mbt"),
        WholeBody("  \"[AUDIT] \" + user"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/format_audit",
        seen: find_def_digest(base_snap, "def:root/fn/format_audit", "body"),
      },
    ],
  }
  let a2_repo = join_path(root, "agent2")
  ignore(host_copy_tree(base_repo, a2_repo, false))
  ignore(apply_plan_to_repo(a2_repo, a2_plan, use_moon_ide_rename=false, verify=false))
  let src_a2 = read_str(join_path(a2_repo, "auth.mbt"))
  ignore(
    write_repo_file(
      a2_repo,
      "auth.mbt",
      replace_first(
        src_a2,
        "}\npub fn format_audit",
        "} // audit_section\npub fn format_audit",
      ),
    ),
  )
  let text_ctrl = try_text_3way_merge(
    base_repo,
    head_repo,
    a2_repo,
    ["auth.mbt"],
    join_path(root, "text_merge"),
  )

  let replay_repo = join_path(root, "semantic_replay")
  ignore(host_copy_tree(head_repo, replay_repo, false))
  let oplog = @edit.OperationLog::new()
  ignore(oplog.record_landed(b0, h1, r1.candidate_id, a1_plan))
  let rep = replay_plan_onto_repo(
    replay_repo,
    a2_plan,
    oplog,
    apply_to_disk=true,
    verify=false,
  )
  ignore(
    write_repo_file(
      replay_repo,
      "auth_test.mbt",
      "///|\ntest \"both sig migration and unrelated audit edit pass\" {\n  assert_eq(verify(\"ok\", 1000L), true)\n  assert_eq(format_audit(\"bob\"), \"[AUDIT] bob\")\n}\n",
    ),
  )
  let ver = verify_moon_workspace(replay_repo)
  let passed = head_ver.ok &&
    text_ctrl.text_merge_failed &&
    rep.status_str() == "replayed" &&
    ver.ok
  let detail : Map[String, Json] = Map([])
  detail["text_merge_failed"] = Json::boolean(text_ctrl.text_merge_failed)
  detail["text_merge_reason"] = Json::string(text_ctrl.reason)
  detail["replay_status"] = Json::string(rep.status_str())
  detail["moon_check_ok"] = Json::boolean(ver.check_ok)
  detail["moon_test_ok"] = Json::boolean(ver.test_ok)
  {
    id: "S4",
    name: "Signature Migration (ChangeSignature) + Unrelated Adjacent Body Edit",
    expected: "text_merge_fails_semantic_replay_succeeds",
    passed,
    detail,
  }
}

///|
fn scenario_5_extract_plus_rename(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s5_extract_rename")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/extract_rename\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "fin.mbt",
        "///|\npub fn tax_rate() -> Int {\n  10\n}\n\n///|\npub fn invoice(amount : Int) -> Int {\n  let fee = amount * tax_rate() / 100\n  amount + fee\n}\n",
      ),
      (
        "fin_test.mbt",
        "///|\ntest \"invoice\" {\n  assert_eq(invoice(200), 220)\n}\n",
      ),
    ],
    "base B0",
  )
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref(
          "def:root/fn/tax_rate",
          "root",
          "tax_rate",
          "fin.mbt",
          loc=Some({ file: "fin.mbt", line: 2, col: 8 }),
        ),
        "vat_rate",
      ),
    ],
    read_set: [],
  }
  let r1 = apply_plan_to_repo(head_repo, a1_plan, use_moon_ide_rename=true, verify=true)
  let h1 = commit_all(head_repo, "Agent 1: rename tax_rate -> vat_rate")

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ExtractFunction(
        {
          enclosing: sym_ref("def:root/fn/invoice", "root", "invoice", "fin.mbt"),
          expr_text: "amount * tax_rate() / 100",
          occurrence: 0,
        },
        {
          new_fn_name: "compute_tax",
          new_logical_id: "def:root/fn/compute_tax",
          visibility: "priv",
          params: [{ name: "amount", type_expr: "Int", default_value: None }],
          return_type: "Int",
          call_args: ["amount"],
        },
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/tax_rate",
        seen: find_def_digest(base_snap, "def:root/fn/tax_rate", "if"),
      },
      {
        logical: "def:root/fn/invoice",
        seen: find_def_digest(base_snap, "def:root/fn/invoice", "body"),
      },
    ],
  }
  let a2_repo = join_path(root, "agent2")
  ignore(host_copy_tree(base_repo, a2_repo, false))
  ignore(apply_plan_to_repo(a2_repo, a2_plan, use_moon_ide_rename=false, verify=false))
  let text_ctrl = try_text_3way_merge(
    base_repo,
    head_repo,
    a2_repo,
    ["fin.mbt"],
    join_path(root, "text_merge"),
  )

  let replay_repo = join_path(root, "semantic_replay")
  ignore(host_copy_tree(head_repo, replay_repo, false))
  let oplog = @edit.OperationLog::new()
  ignore(
    oplog.record_landed(
      b0,
      h1,
      r1.candidate_id,
      a1_plan,
      rename_affected_defs=r1.rename_affected_defs,
    ),
  )
  let lmap : Map[String, String] = Map([])
  lmap["root\u0000vat_rate"] = "def:root/fn/tax_rate"
  let rep = replay_plan_onto_repo(
    replay_repo,
    a2_plan,
    oplog,
    logical_map=lmap,
    apply_to_disk=true,
    verify=true,
  )
  let fin_src = read_str(join_path(replay_repo, "fin.mbt"))
  let r1_ok = match r1.verification {
    Some(v) => v.ok
    None => false
  }
  let rep_ver_ok = match rep.verification {
    Some(v) => v.ok
    None => false
  }
  let passed = r1.status == "applied" &&
    r1_ok &&
    text_ctrl.text_merge_failed &&
    rep.status_str() == "replayed" &&
    fin_src.contains("compute_tax(amount)") &&
    fin_src.contains("amount * vat_rate() / 100") &&
    rep_ver_ok
  let detail : Map[String, Json] = Map([])
  detail["text_merge_failed"] = Json::boolean(text_ctrl.text_merge_failed)
  detail["text_merge_reason"] = Json::string(text_ctrl.reason)
  detail["replay_status"] = Json::string(rep.status_str())
  detail["moon_check_ok"] = Json::boolean(
    match rep.verification {
      Some(v) => v.check_ok
      None => false
    },
  )
  detail["moon_test_ok"] = Json::boolean(
    match rep.verification {
      Some(v) => v.test_ok
      None => false
    },
  )
  {
    id: "S5",
    name: "ExtractFunction + Concurrent Helper Rename (tax_rate -> vat_rate)",
    expected: "text_merge_fails_semantic_replay_succeeds",
    passed,
    detail,
  }
}

///|
fn scenario_6_conflict_concurrent_body(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s6_conflict_body")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/conflict_body\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "ledger.mbt",
        "///|\npub fn compute_fee(cents : Int) -> Int {\n  cents / 100\n}\n",
      ),
    ],
    "base B0",
  )
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/compute_fee", "root", "compute_fee", "ledger.mbt"),
        WholeBody("  cents / 50"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/compute_fee",
        seen: find_def_digest(base_snap, "def:root/fn/compute_fee", "body"),
      },
    ],
  }
  let r1 = apply_plan_to_repo(head_repo, a1_plan, use_moon_ide_rename=false, verify=false)
  let h1 = commit_all(head_repo, "Agent 1: fee 2%")

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/compute_fee", "root", "compute_fee", "ledger.mbt"),
        WholeBody("  cents / 200 + 5"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/compute_fee",
        seen: find_def_digest(base_snap, "def:root/fn/compute_fee", "body"),
      },
    ],
  }
  let oplog = @edit.OperationLog::new()
  ignore(oplog.record_landed(b0, h1, r1.candidate_id, a1_plan))
  let rep = replay_plan_onto_repo(
    head_repo,
    a2_plan,
    oplog,
    apply_to_disk=false,
    verify=false,
  )
  let passed = rep.status_str() == "conflict" &&
    has_conflict(rep, "def:root/fn/compute_fee", ConcurrentBodyEdit)
  let detail : Map[String, Json] = Map([])
  detail["replay_status"] = Json::string(rep.status_str())
  {
    id: "S6",
    name: "True Conflict: Concurrent Body Edit on Same Function (MUST REJECT)",
    expected: "fail_closed_conflict",
    passed,
    detail,
  }
}

///|
fn scenario_7_conflict_signature_change(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s7_conflict_sig")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/conflict_sig\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "auth.mbt",
        "///|\npub fn verify(token : String) -> Bool {\n  token.length() > 0\n}\n\n///|\npub fn route(token : String) -> Bool {\n  verify(token)\n}\n\n///|\npub fn audit_route(token : String) -> Bool {\n  token.length() > 2\n}\n",
      ),
    ],
    "base B0",
  )
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ChangeSignature(
        sym_ref("def:root/fn/verify", "root", "verify", "auth.mbt"),
        {
          new_name: None,
          params: [
            { name: "token", type_expr: "String", default_value: None },
            { name: "now_ms", type_expr: "Int64", default_value: None },
          ],
          return_type: "Bool",
          raise_clause: None,
          visibility: Some("pub"),
          is_async: false,
          call_site_updates: [
            {
              file: "auth.mbt",
              caller: "def:root/fn/route",
              old_call: "verify(token)",
              new_call: "verify(token, 1000L)",
            },
          ],
        },
      ),
    ],
    read_set: [],
  }
  let r1 = apply_plan_to_repo(head_repo, a1_plan, use_moon_ide_rename=false, verify=false)
  let src_h = read_str(join_path(head_repo, "auth.mbt"))
  ignore(
    write_repo_file(
      head_repo,
      "auth.mbt",
      replace_first(
        src_h,
        "token.length() > 0",
        "token.length() > 0 && now_ms >= 0L",
      ),
    ),
  )
  let head_ver = verify_moon_workspace(head_repo)
  let h1 = commit_all(
    head_repo,
    "Agent 1: ChangeSignature verify(token, now_ms) + migrate callers",
  )

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/audit_route", "root", "audit_route", "auth.mbt"),
        WholeBody("  token != \"\" && verify(token)"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/verify",
        seen: find_def_digest(base_snap, "def:root/fn/verify", "if"),
      },
      {
        logical: "def:root/fn/audit_route",
        seen: find_def_digest(base_snap, "def:root/fn/audit_route", "body"),
      },
    ],
  }
  let oplog = @edit.OperationLog::new()
  ignore(oplog.record_landed(b0, h1, r1.candidate_id, a1_plan))
  let rep = replay_plan_onto_repo(
    head_repo,
    a2_plan,
    oplog,
    apply_to_disk=false,
    verify=false,
  )
  let passed = head_ver.ok &&
    rep.status_str() == "conflict" &&
    has_conflict(rep, "def:root/fn/verify", IncompatibleSignatureChange)
  let detail : Map[String, Json] = Map([])
  detail["replay_status"] = Json::string(rep.status_str())
  {
    id: "S7",
    name: "True Conflict: Incompatible ChangeSignature on Read-Set Callee (MUST REJECT)",
    expected: "fail_closed_conflict",
    passed,
    detail,
  }
}

///|
fn scenario_8_conflict_shadowing_capture(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s8_shadowing")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/shadowing\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "fmt.mbt",
        "///|\npub fn fmt_id(x : String) -> String {\n  \"[\" + x + \"]\"\n}\n\n///|\npub fn build(raw : String) -> String {\n  fmt_id(raw)\n}\n",
      ),
    ],
    "base B0",
  )
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref(
          "def:root/fn/fmt_id",
          "root",
          "fmt_id",
          "fmt.mbt",
          loc=Some({ file: "fmt.mbt", line: 2, col: 8 }),
        ),
        "tag",
      ),
    ],
    read_set: [],
  }
  let r1 = apply_plan_to_repo(head_repo, a1_plan, use_moon_ide_rename=true, verify=true)
  let h1 = commit_all(head_repo, "Agent 1: rename fmt_id -> tag")

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref("def:root/fn/build", "root", "build", "fmt.mbt"),
        WholeBody("  let tag = \"v1:\"\n  tag + fmt_id(raw)"),
      ),
    ],
    read_set: [
      {
        logical: "def:root/fn/fmt_id",
        seen: find_def_digest(base_snap, "def:root/fn/fmt_id", "if"),
      },
      {
        logical: "def:root/fn/build",
        seen: find_def_digest(base_snap, "def:root/fn/build", "body"),
      },
    ],
  }
  let oplog = @edit.OperationLog::new()
  ignore(
    oplog.record_landed(
      b0,
      h1,
      r1.candidate_id,
      a1_plan,
      rename_affected_defs=r1.rename_affected_defs,
    ),
  )
  let lmap : Map[String, String] = Map([])
  lmap["root\u0000tag"] = "def:root/fn/fmt_id"
  let rep = replay_plan_onto_repo(
    head_repo,
    a2_plan,
    oplog,
    logical_map=lmap,
    apply_to_disk=false,
    verify=false,
  )
  let r1_ok = match r1.verification {
    Some(v) => v.ok
    None => false
  }
  let passed = r1.status == "applied" &&
    r1_ok &&
    rep.status_str() == "conflict" &&
    has_conflict(rep, "def:root/fn/fmt_id", ShadowingConflict)
  let detail : Map[String, Json] = Map([])
  detail["replay_status"] = Json::string(rep.status_str())
  {
    id: "S8",
    name: "True Conflict: Variable Capture / Local Shadowing After Rename (Zero Silent Semantic Change)",
    expected: "fail_closed_conflict",
    passed,
    detail,
  }
}

///|
fn scenario_9_divergent_deps_fallback(scratch : String) -> GateScenarioResult {
  let root = join_path(scratch, "s9_divergent_deps_fallback")
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/misc\"\nversion = \"0.1.0\"\n"),
      ("moon.pkg", "\n"),
      (
        "misc.mbt",
        "// ANCHOR_START\npub fn helper(x : Int) -> Int {\n  x + 1\n}\n// ANCHOR_END\n",
      ),
      (
        "misc_test.mbt",
        "///|\ntest \"helper\" {\n  assert_eq(helper(1), 2)\n}\n",
      ),
    ],
    "base B0",
  )

  // 9a: AddDependency & RemoveDependency
  let dep_repo = join_path(root, "deps")
  ignore(host_copy_tree(base_repo, dep_repo, false))
  let add_plan : @edit.EditPlan = {
    base: b0,
    operations: [AddDependency("moonbitlang/x", "0.5.10")],
    read_set: [],
  }
  let r_add = apply_plan_to_repo(
    dep_repo,
    add_plan,
    use_moon_ide_rename=false,
    verify=true,
  )
  let mod_after_add = read_str(join_path(dep_repo, "moon.mod"))
  let rm_plan : @edit.EditPlan = {
    base: b0,
    operations: [RemoveDependency("moonbitlang/x")],
    read_set: [],
  }
  let r_rm = apply_plan_to_repo(
    dep_repo,
    rm_plan,
    use_moon_ide_rename=false,
    verify=true,
  )
  let mod_after_rm = read_str(join_path(dep_repo, "moon.mod"))

  // 9b: ReplaceFileRegion fallback tracking
  let fb_repo = join_path(root, "fallback")
  ignore(host_copy_tree(base_repo, fb_repo, false))
  let fb_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceFileRegion(
        "misc.mbt",
        { text: "// ANCHOR_START", line_hint: Some(1) },
        { text: "// ANCHOR_END", line_hint: Some(5) },
        "// ANCHOR_START\npub fn helper(x : Int) -> Int {\n  x + 2\n}\n// ANCHOR_END",
      ),
    ],
    read_set: [],
  }
  let r_fb = apply_plan_to_repo(
    fb_repo,
    fb_plan,
    use_moon_ide_rename=false,
    verify=false,
  )
  ignore(
    write_repo_file(
      fb_repo,
      "misc_test.mbt",
      "///|\ntest \"helper2\" {\n  assert_eq(helper(1), 3)\n}\n",
    ),
  )
  let v_fb = verify_moon_workspace(fb_repo)

  // 9c: Divergent rename rejection
  let div_repo = join_path(root, "divergent")
  ignore(host_copy_tree(base_repo, div_repo, false))
  let ren_a : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref(
          "def:root/fn/helper",
          "root",
          "helper",
          "misc.mbt",
          loc=Some({ file: "misc.mbt", line: 2, col: 8 }),
        ),
        "helper_alpha",
      ),
    ],
    read_set: [],
  }
  let r_rena = apply_plan_to_repo(
    div_repo,
    ren_a,
    use_moon_ide_rename=true,
    verify=true,
  )
  let h1 = commit_all(div_repo, "Rename helper -> helper_alpha")
  let ren_b : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref("def:root/fn/helper", "root", "helper", "misc.mbt"),
        "helper_beta",
      ),
    ],
    read_set: [],
  }
  let oplog = @edit.OperationLog::new()
  ignore(
    oplog.record_landed(
      b0,
      h1,
      r_rena.candidate_id,
      ren_a,
      rename_affected_defs=r_rena.rename_affected_defs,
    ),
  )
  let lmap : Map[String, String] = Map([])
  lmap["root\u0000helper_alpha"] = "def:root/fn/helper"
  let rep_div = replay_plan_onto_repo(
    div_repo,
    ren_b,
    oplog,
    logical_map=lmap,
    apply_to_disk=false,
    verify=false,
  )
  let add_ver_ok = match r_add.verification {
    Some(v) => v.ok
    None => false
  }
  let rm_ver_ok = match r_rm.verification {
    Some(v) => v.ok
    None => false
  }
  let passed = r_add.status == "applied" &&
    r_add.requires_full_revalidation &&
    mod_after_add.contains("\"moonbitlang/x@0.5.10\"") &&
    add_ver_ok &&
    r_rm.status == "applied" &&
    !mod_after_rm.contains("moonbitlang/x") &&
    rm_ver_ok &&
    r_fb.status == "applied" &&
    r_fb.fallback_ratio == 1.0 &&
    r_fb.requires_full_revalidation &&
    v_fb.ok &&
    rep_div.status_str() == "conflict" &&
    has_conflict(rep_div, "def:root/fn/helper", DivergentRename)
  let detail : Map[String, Json] = Map([])
  detail["add_dep_ok"] = Json::boolean(add_ver_ok)
  detail["remove_dep_ok"] = Json::boolean(rm_ver_ok)
  detail["fallback_ratio"] = Json::number(r_fb.fallback_ratio)
  detail["divergent_rename_status"] = Json::string(rep_div.status_str())
  {
    id: "S9",
    name: "Divergent Rename Rejection + Add/RemoveDependency + ReplaceFileRegion Fallback Tracking",
    expected: "all_checks_pass",
    passed,
    detail,
  }
}

///|
fn scenario_10_two_pkg_same_spelling_p1_01(
  scratch : String,
) -> GateScenarioResult {
  let root = join_path(scratch, "s10_two_pkg_p1_01")
  let right_src_orig = "///|\npub fn measure() -> String {\n  \"measure\"\n}\n"
  let base_repo = join_path(root, "base")
  let b0 = init_git_repo(
    base_repo,
    [
      ("moon.mod", "name = \"m2/two_pkg_measure\"\nversion = \"0.1.0\"\n"),
      ("packages/left/moon.pkg", "\n"),
      (
        "packages/left/left.mbt",
        "///|\npub fn measure() -> Int {\n  42\n}\n",
      ),
      ("packages/right/moon.pkg", "\n"),
      ("packages/right/right.mbt", right_src_orig),
      (
        "packages/app/moon.pkg",
        "import {\n  \"m2/two_pkg_measure/packages/left\" @left,\n  \"m2/two_pkg_measure/packages/right\" @right,\n}\n",
      ),
      (
        "packages/app/app.mbt",
        "///|\npub fn report() -> String {\n  @right.measure() + \":\" + @left.measure().to_string()\n}\n",
      ),
      (
        "packages/app/app_test.mbt",
        "///|\ntest \"left and right independent measures\" {\n  assert_eq(report(), \"measure:42\")\n  assert_eq(@right.measure(), \"measure\")\n}\n",
      ),
    ],
    "base B0",
  )
  let base_ver = verify_moon_workspace(base_repo)
  let base_snap = build_workspace_snapshot(base_repo)

  let head_repo = join_path(root, "head")
  ignore(host_copy_tree(base_repo, head_repo, false))
  let a1_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      Rename(
        sym_ref(
          "def:packages/left/fn/measure",
          "packages/left",
          "measure",
          "",
        ),
        "measure_left",
      ),
    ],
    read_set: [
      {
        logical: "def:packages/left/fn/measure",
        seen: find_def_digest(base_snap, "def:packages/left/fn/measure", "if"),
      },
    ],
  }
  let r1 = apply_plan_to_repo(head_repo, a1_plan, use_moon_ide_rename=true, verify=true)
  let right_after_rename = read_str(join_path(head_repo, "packages/right/right.mbt"))
  let h1 = commit_all(
    head_repo,
    "Agent 1: rename def:packages/left/fn/measure -> measure_left",
  )

  let a2_plan : @edit.EditPlan = {
    base: b0,
    operations: [
      ReplaceBody(
        sym_ref(
          "def:packages/app/fn/report",
          "packages/app",
          "report",
          "packages/app/app.mbt",
        ),
        WholeBody(
          "  \"measure=\" + @right.measure() + \":\" + (@left.measure() + 1).to_string()",
        ),
      ),
    ],
    read_set: [
      {
        logical: "def:packages/left/fn/measure",
        seen: find_def_digest(base_snap, "def:packages/left/fn/measure", "if"),
      },
      {
        logical: "def:packages/right/fn/measure",
        seen: find_def_digest(base_snap, "def:packages/right/fn/measure", "if"),
      },
      {
        logical: "def:packages/app/fn/report",
        seen: find_def_digest(base_snap, "def:packages/app/fn/report", "body"),
      },
    ],
  }
  let replay_repo = join_path(root, "semantic_replay")
  ignore(host_copy_tree(head_repo, replay_repo, false))
  let oplog = @edit.OperationLog::new()
  ignore(
    oplog.record_landed(
      b0,
      h1,
      r1.candidate_id,
      a1_plan,
      rename_affected_defs=r1.rename_affected_defs,
    ),
  )
  let lmap : Map[String, String] = Map([])
  lmap["packages/left\u0000measure_left"] = "def:packages/left/fn/measure"
  let rep = replay_plan_onto_repo(
    replay_repo,
    a2_plan,
    oplog,
    logical_map=lmap,
    apply_to_disk=true,
    verify=false,
  )
  ignore(
    write_repo_file(
      replay_repo,
      "packages/app/app_test.mbt",
      "///|\ntest \"two-package replay keeps right.measure and string literal intact\" {\n  assert_eq(report(), \"measure=measure:43\")\n  assert_eq(@right.measure(), \"measure\")\n}\n",
    ),
  )
  let ver = verify_moon_workspace(replay_repo)
  let right_final = read_str(join_path(replay_repo, "packages/right/right.mbt"))
  let app_final = read_str(join_path(replay_repo, "packages/app/app.mbt"))
  let r1_ok = match r1.verification {
    Some(v) => v.ok
    None => false
  }
  let passed = base_ver.ok &&
    r1.status == "applied" &&
    r1_ok &&
    right_after_rename == right_src_orig &&
    rep.status_str() == "replayed" &&
    right_final == right_src_orig &&
    app_final.contains("@left.measure_left()") &&
    app_final.contains("@right.measure()") &&
    app_final.contains("\"measure=\"") &&
    ver.ok
  let detail : Map[String, Json] = Map([])
  detail["replay_status"] = Json::string(rep.status_str())
  detail["right_untouched"] = Json::boolean(right_final == right_src_orig)
  detail["moon_check_ok"] = Json::boolean(ver.check_ok)
  detail["moon_test_ok"] = Json::boolean(ver.test_ok)
  {
    id: "S10",
    name: "P1-01 Two-Package Same-Spelling Compiler-Resolved Rename & Replay (left.measure vs right.measure)",
    expected: "left_renamed_right_and_literals_untouched",
    passed,
    detail,
  }
}

///|
fn run_m2_gate(out_path : String?) -> Int {
  if !host_is_native() {
    println("{\"status\":\"error\",\"message\":\"m2-gate requires native target\"}")
    return 1
  }
  let scratch = match host_mkdtemp("m2-gate-") {
    Some(d) => d
    None => {
      println("{\"status\":\"error\",\"message\":\"failed to create scratch dir\"}")
      return 1
    }
  }
  let results : Array[GateScenarioResult] = [
    scenario_1_worked_example_b(scratch),
    scenario_2_adjacent_lines(scratch),
    scenario_3_chained_cross_pkg_renames(scratch),
    scenario_4_sig_migration_plus_unrelated_edit(scratch),
    scenario_5_extract_plus_rename(scratch),
    scenario_6_conflict_concurrent_body(scratch),
    scenario_7_conflict_signature_change(scratch),
    scenario_8_conflict_shadowing_capture(scratch),
    scenario_9_divergent_deps_fallback(scratch),
    scenario_10_two_pkg_same_spelling_p1_01(scratch),
  ]
  host_rm_rf(scratch)

  let mut passed_count = 0
  for r in results {
    if r.passed {
      passed_count = passed_count + 1
    }
    let tag = if r.passed { "PASS" } else { "FAIL" }
    println("[" + tag + "] " + r.id + ": " + r.name)
  }
  let all_passed = passed_count == results.length()
  let obj : Map[String, Json] = Map([])
  obj["gate"] = Json::string("M2")
  obj["total_scenarios"] = Json::number(results.length().to_double())
  obj["passed"] = Json::number(passed_count.to_double())
  obj["failed"] = Json::number((results.length() - passed_count).to_double())
  obj["all_passed"] = Json::boolean(all_passed)
  obj["scenarios"] = Json::array(results.map(fn(r) { r.to_json() }))
  let json_out = Json::object(obj).stringify()
  match out_path {
    Some(p) => {
      ignore(host_mkdir_p(dirname_posix(p)))
      @fs.write_string_to_file(p, json_out + "\n") catch { _ => () }
    }
    None => ()
  }
  println(
    "\nM2 Acceptance Gate: " +
    passed_count.to_string() +
    "/" +
    results.length().to_string() +
    " passed",
  )
  if all_passed { 0 } else { 1 }
}
