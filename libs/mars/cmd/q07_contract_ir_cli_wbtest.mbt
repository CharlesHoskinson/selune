///|
/// T11 End-to-End Native CLI Test Suite (`Q07-01`..`Q07-09`).
/// Exercises `check-contract-ir` and `project-contract-goal` against real repo
/// files (`libs/crypto_jasmin/ffi_contracts.json`, `secp256k1_fp.jazz`,
/// `libs/formal_bridge/proofs/q07_kernel.mbt`, `libs/formal_bridge` & `libs/mars`
/// control-plane dirs) plus live git workspace enforcement and negative controls.

///|
test "T11 CLI (Q07-01 & Q07-03): check-contract-ir verifies real control-plane modules and release MoonBit+Jasmin adapters" {
  // Q07-01: Real pure MoonBit control-plane scan on libs/formal_bridge and libs/mars
  let (rc_cp, out_cp) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--check-control-plane", "--repo-root",
    "../..", "--module", "libs/formal_bridge", "--module", "libs/mars",
    "--format", "json",
  ])
  if rc_cp != 0 {
    fail("Q07-01 control-plane check failed: " + out_cp)
  }
  assert_true(out_cp.contains("\"ok\":true"))
  assert_true(out_cp.contains("\"verdict\":\"passed\""))
  assert_true(out_cp.contains("\"violations\":[]"))

  // Q07-03: Release adapters check with real libs/crypto_jasmin/ffi_contracts.json
  let (rc_rel, out_rel) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--check-release-adapters",
    "--ffi-contracts", "../crypto_jasmin/ffi_contracts.json", "--format", "json",
  ])
  if rc_rel != 0 {
    fail("Q07-03 release adapters check failed: " + out_rel)
  }
  assert_true(out_rel.contains("\"ok\":true"))
  assert_true(out_rel.contains("\"has_moonbit\":true"))
  assert_true(out_rel.contains("\"has_jasmin\":true"))

  // Negative controls: 40-zero / 64-zero placeholder --tree & contradictory --tree / --dirty-count rejected!
  let (rc_z40, out_z40) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--check-control-plane", "--repo-root",
    "../..", "--module", "libs/formal_bridge", "--tree",
    "0000000000000000000000000000000000000000", "--format", "json",
  ])
  assert_true(rc_z40 != 0)
  assert_true(out_z40.contains("invalid-tree-oid"))

  let (rc_z64, out_z64) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--check-control-plane", "--repo-root",
    "../..", "--module", "libs/formal_bridge", "--tree",
    "0000000000000000000000000000000000000000000000000000000000000000",
    "--format", "json",
  ])
  assert_true(rc_z64 != 0)
  assert_true(out_z64.contains("invalid-tree-oid"))

  let (rc_bogus_tree, out_bogus_tree) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--check-control-plane", "--repo-root",
    "../..", "--module", "libs/formal_bridge", "--tree",
    "1111111122222222333333334444444455555555", "--format", "json",
  ])
  assert_true(rc_bogus_tree != 0)
  assert_true(out_bogus_tree.contains("tree-oid-mismatch"))

  let (rc_bogus_dirty, out_bogus_dirty) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--check-control-plane", "--repo-root",
    "../..", "--module", "libs/formal_bridge", "--dirty-count", "99999",
    "--format", "json",
  ])
  assert_true(rc_bogus_dirty != 0)
  assert_true(out_bogus_dirty.contains("dirty-count-mismatch"))
}

///|
test "T11 CLI (Q07-02..Q07-07): check-contract-ir and project-contract-goal over real MoonBit and Jasmin repo sources" {
  let tmp = match host_mkdtemp("mars-t11-q07-src-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let goal_out = tmp + "/k1_fp_mul_easycrypt.goal.json"

  // Parse real Jasmin secp256k1_fp.jazz with real ffi_contracts.json
  let (rc_j, out_j) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source",
    "../crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz", "--language", "jasmin",
    "--ffi-contracts", "../crypto_jasmin/ffi_contracts.json", "--repo-root",
    "../..", "--format", "json",
  ])
  if rc_j != 0 {
    host_rm_rf(tmp)
    fail("Jasmin source check-contract-ir failed: " + out_j)
  }
  assert_true(out_j.contains("\"ok\":true"))
  assert_true(out_j.contains("\"symbol\":\"sfj_k1_fp_mul\""))
  assert_true(out_j.contains("\"foreign_contract_ref\":\"fc.sfj_k1_fp_mul\""))

  // Parse real MoonBit proved kernel libs/formal_bridge/proofs/kernel.mbt
  let (rc_m, out_m) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source",
    "../formal_bridge/proofs/kernel.mbt", "--language", "moonbit",
    "--repo-root", "../..", "--format", "json",
  ])
  if rc_m != 0 {
    host_rm_rf(tmp)
    fail("MoonBit source check-contract-ir failed: " + out_m)
  }
  assert_true(out_m.contains("\"ok\":true"))
  assert_true(out_m.contains("\"symbol\":\"core_run_backend_cap_rank\""))

  // Project real Jasmin export sfj_k1_fp_mul to EasyCrypt goal + write output
  let (rc_p, out_p) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--source",
    "../crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz", "--language", "jasmin",
    "--symbol", "sfj_k1_fp_mul", "--ffi-contracts",
    "../crypto_jasmin/ffi_contracts.json", "--repo-root", "../..", "--backend",
    "easycrypt", "--output", goal_out, "--format", "json",
  ])
  if rc_p != 0 {
    host_rm_rf(tmp)
    fail("project-contract-goal failed: " + out_p)
  }
  assert_true(out_p.contains("\"schema\":\"silverfire-prover-goal/1\""))
  assert_true(out_p.contains("\"backend\":\"easycrypt\""))
  assert_true(out_p.contains("\"translation_check\":{"))
  assert_true(out_p.contains("hoare [ M.sfj_k1_fp_mul"))

  // Negative control: WhyML backend rejected fail-closed
  let (rc_whyml, out_whyml) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--source",
    "../formal_bridge/proofs/kernel.mbt", "--language", "moonbit",
    "--repo-root", "../..", "--backend", "whyml", "--format", "json",
  ])
  assert_true(rc_whyml != 0)
  assert_true(out_whyml.contains("whyml-contract-row-forbidden"))

  host_rm_rf(tmp)
}

///|
test "T11 CLI (Q07-07, Q07-08, Q07-09): row validation, translation check, interface-digest caller binding across body-only edit, and negative controls" {
  let tmp = match host_mkdtemp("mars-t11-q07-row-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let (_, live_tree, _, _) = match mars_resolve_live_git_workspace("../..") {
    Ok(v) => v
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot resolve live git tree: " + e)
    }
  }
  let callee_v1 = @checker.q07_make_contract_row_ir(
    id="row.cli.callee",
    target="moonbit",
    module_path="libs/demo/callee.mbt",
    symbol="callee_add",
    stable_goal_alias="sf_goal_cli_callee",
    interface_digest=@checker.q07_compute_interface_digest_canonical(
      "moonbit",
      "libs/demo/callee.mbt",
      "callee_add",
      "pub fn callee_add(a : Int, b : Int) -> Int",
    ),
    source_digest=sha256_bytes_hex(@utf8.encode("body v1")),
    tree_oid=live_tree,
    scope="implementation",
    signature="pub fn callee_add(a : Int, b : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= 0", "b >= 0"],
    postconditions=["res == a + b"],
    effects=["pure"],
  )
  // Body-only edit changes source_digest while keeping interface_digest & contract_digest identical
  let callee_v2 = @checker.q07_make_contract_row_ir(
    id="row.cli.callee",
    target="moonbit",
    module_path="libs/demo/callee.mbt",
    symbol="callee_add",
    stable_goal_alias="sf_goal_cli_callee",
    interface_digest=callee_v1.interface_digest,
    source_digest=sha256_bytes_hex(@utf8.encode("body v2 refactored")),
    tree_oid=live_tree,
    scope="implementation",
    signature="pub fn callee_add(a : Int, b : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= 0", "b >= 0"],
    postconditions=["res == a + b"],
    effects=["pure"],
  )
  let caller = @checker.q07_make_contract_row_ir(
    id="row.cli.caller",
    target="moonbit",
    module_path="libs/demo/caller.mbt",
    symbol="caller_sum",
    stable_goal_alias="sf_goal_cli_caller",
    interface_digest=@checker.q07_compute_interface_digest_canonical(
      "moonbit",
      "libs/demo/caller.mbt",
      "caller_sum",
      "pub fn caller_sum(a : Int, b : Int) -> Int",
    ),
    source_digest=sha256_bytes_hex(@utf8.encode("caller body")),
    tree_oid=live_tree,
    scope="implementation",
    signature="pub fn caller_sum(a : Int, b : Int) -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=["a >= 0", "b >= 0"],
    postconditions=["res == a + b"],
    effects=["pure"],
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: @checker.Q07_CALLER_BINDING_KIND_INTERFACE_DIGEST,
        callee_interface_digest: callee_v1.interface_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )
  let caller_bad_body = @checker.q07_make_contract_row_ir(
    id=caller.id,
    target=caller.target,
    module_path=caller.module_path,
    symbol=caller.symbol,
    stable_goal_alias=caller.stable_goal_alias,
    interface_digest=caller.interface_digest,
    source_digest=caller.source_digest,
    tree_oid=caller.tree_oid,
    scope=caller.scope,
    signature=caller.signature,
    semantic_profile=caller.semantic_profile,
    preconditions=caller.preconditions,
    postconditions=caller.postconditions,
    effects=caller.effects,
    dependencies=[
      {
        callee_row_id: callee_v1.id,
        digest_kind: "BodyDigest",
        callee_interface_digest: callee_v1.source_digest,
        callee_contract_digest: callee_v1.contract_digest,
      },
    ],
    uses=[callee_v1.id],
  )

  let callee_v2_path = tmp + "/callee_v2.json"
  let caller_path = tmp + "/caller.json"
  let caller_bad_path = tmp + "/caller_bad_body.json"
  let whyml_path = tmp + "/bad.mlw"
  let goal_path = tmp + "/caller_lean4.goal.json"
  let tampered_goal_path = tmp + "/caller_tampered.goal.json"

  @fs.write_string_to_file(callee_v2_path, callee_v2.to_canonical_json()) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write callee_v2 failed")
    }
  }
  @fs.write_string_to_file(caller_path, caller.to_canonical_json()) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write caller failed")
    }
  }
  @fs.write_string_to_file(caller_bad_path, caller_bad_body.to_canonical_json()) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write caller_bad_body failed")
    }
  }
  @fs.write_string_to_file(
    whyml_path,
    "theory Bad\n  use int.Int\n  val f (x : int) : int ensures { result = x }\nend\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write whyml fixture failed")
    }
  }

  // Project synthetic non-repo caller to Lean 4 and verify structural translation + caller binding via explicit --offline-structural-only
  let (rc_proj, out_proj) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--row", caller_path, "--backend",
    "lean4", "--offline-structural-only", "--output", goal_path, "--format",
    "json",
  ])
  if rc_proj != 0 {
    host_rm_rf(tmp)
    fail("project-contract-goal --row failed: " + out_proj)
  }
  assert_true(out_proj.contains("\"release_eligible\":false"))
  let (rc_chk, out_chk) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", caller_path, "--callee",
    callee_v2_path, "--projected", goal_path, "--offline-structural-only",
    "--format", "json",
  ])
  if rc_chk != 0 {
    host_rm_rf(tmp)
    fail("check-contract-ir row+callee_v2+projected failed: " + out_chk)
  }
  assert_true(out_chk.contains("\"mode\":\"offline-structural-only\""))
  assert_true(out_chk.contains("\"release_eligible\":false"))
  assert_true(out_chk.contains("\"ok\":true"))
  assert_true(out_chk.contains("\"translation_checked\":true"))
  assert_true(out_chk.contains("\"binding_checked\":true"))
  assert_true(out_chk.contains("\"bound_count\":1"))

  // Negative control 1 (Q07-08): BodyDigest caller rejected
  let (rc_body, out_body) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", caller_bad_path, "--callee",
    callee_v2_path, "--offline-structural-only", "--format", "json",
  ])
  assert_true(rc_body != 0)
  assert_true(out_body.contains("body-digest-binding-forbidden"))

  // Negative control 2 (Q07-09): WhyML payload rejected
  let (rc_w, out_w) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", whyml_path,
    "--offline-structural-only", "--format", "json",
  ])
  assert_true(rc_w != 0)
  assert_true(out_w.contains("whyml-contract-row-forbidden"))

  // Negative control 3 (Q07-07): Tampered projected goal fails translation check
  let raw_goal = @fs.read_file_to_string(goal_path) catch {
    _ => {
      host_rm_rf(tmp)
      fail("read goal_path failed")
    }
  }
  let tampered_goal = raw_goal.replace(
    old="res == a + b",
    new="res == 0",
  )
  @fs.write_string_to_file(tampered_goal_path, tampered_goal) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write tampered_goal_path failed")
    }
  }
  let (rc_t, out_t) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", caller_path, "--projected",
    tampered_goal_path, "--offline-structural-only", "--format", "json",
  ])
  assert_true(rc_t != 0)
  assert_true(out_t.contains("\"verdict\":\"failed\""))

  host_rm_rf(tmp)
}

///|
test "W3-07 CLI: qualified MoonBit Foo::a/Foo::b, @dep populated, and spoofed Jasmin sfj_k1_fp_mul() rejected against real ffi_contracts.json" {
  let tmp = match host_mkdtemp("mars-w307-cli-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let p_qual = tmp + "/qual.mbt"
  let p_dep = tmp + "/caller.mbt"
  let p_spoof = tmp + "/spoof.jazz"
  let dig_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let dig_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  @fs.write_string_to_file(
    p_qual,
    "/// @ensures res >= 0\npub fn Foo::a(x : Int) -> Int { x }\n\n/// @ensures res >= 1\npub fn Foo::b(x : Int) -> Int { x + 1 }\n",
  ) catch {
    _ => fail("write qual failed")
  }
  @fs.write_string_to_file(
    p_dep,
    "/// @ensures res == 0\n/// @dep callee|" +
    dig_a +
    "|" +
    dig_b +
    "\npub fn caller() -> Int { 0 }\n",
  ) catch {
    _ => fail("write dep failed")
  }
  @fs.write_string_to_file(p_spoof, "export fn sfj_k1_fp_mul() { }\n") catch {
    _ => fail("write spoof failed")
  }
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"
  assert_eq(host_run_cmd(["git", "init", "-q"], tmp, [], git_out, git_err), 0)
  ignore(host_run_cmd(["git", "config", "user.name", "Test"], tmp, [], git_out, git_err))
  ignore(host_run_cmd(["git", "config", "user.email", "test@example.com"], tmp, [], git_out, git_err))
  ignore(host_run_cmd(["git", "add", "qual.mbt", "caller.mbt", "spoof.jazz"], tmp, [], git_out, git_err))
  assert_eq(host_run_cmd(["git", "commit", "-q", "-m", "fixtures"], tmp, [], git_out, git_err), 0)

  // Example 1: Foo::a and Foo::b emit distinct qualified identities & goal aliases
  let (rc_q, out_q) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", p_qual, "--language", "moonbit",
    "--repo-root", tmp, "--format", "json",
  ])
  if rc_q != 0 {
    host_rm_rf(tmp)
    fail("Foo::a/Foo::b CLI failed: " + out_q)
  }
  assert_true(out_q.contains("\"id\":\"row.moonbit.Foo::a\""))
  assert_true(out_q.contains("\"stable_goal_alias\":\"sf.goal.moonbit.Foo::a\""))
  assert_true(out_q.contains("\"id\":\"row.moonbit.Foo::b\""))
  assert_true(out_q.contains("\"stable_goal_alias\":\"sf.goal.moonbit.Foo::b\""))

  // Example 2: @dep populates dependencies[]
  let (rc_d, out_d) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", p_dep, "--language", "moonbit",
    "--repo-root", tmp, "--format", "json",
  ])
  if rc_d != 0 {
    host_rm_rf(tmp)
    fail("@dep CLI failed: " + out_d)
  }
  assert_true(out_d.contains("\"callee_row_id\":\"callee\""))
  assert_true(out_d.contains(dig_a))
  assert_true(out_d.contains(dig_b))

  // Example 3: export fn sfj_k1_fp_mul() { } rejected against real ffi_contracts.json
  let (rc_s, out_s) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", p_spoof, "--language", "jasmin",
    "--ffi-contracts", "../crypto_jasmin/ffi_contracts.json", "--repo-root",
    tmp, "--format", "json",
  ])
  assert_eq(rc_s, 1)
  assert_true(out_s.contains("\"verdict\":\"failed\""))
  assert_true(out_s.contains("jasmin-source-path-mismatch"))

  host_rm_rf(tmp)
}

///|
test "W3-08 CLI: check-contract-ir --row enforces live git HEAD^{tree}, rejects relabeled body digest, and rejects comment-weakened goal" {
  let tmp = match host_mkdtemp("mars-w308-cli-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let p_repo = tmp + "/repo"
  assert_true(host_mkdir_p(p_repo))
  let p_src = p_repo + "/sample.mbt"
  let p_row = tmp + "/row.json"
  let p_bad_tree_row = tmp + "/bad_tree_row.json"
  let p_goal = tmp + "/goal.json"
  let p_weak_goal = tmp + "/weak_goal.json"
  @fs.write_string_to_file(
    p_src,
    "/// @requires x >= 0\n/// @ensures res == x + 1\npub fn bump(x : Int) -> Int { x + 1 }\n",
  ) catch {
    _ => fail("write sample.mbt failed")
  }
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"
  assert_eq(host_run_cmd(["git", "init", "-q"], p_repo, [], git_out, git_err), 0)
  ignore(host_run_cmd(["git", "config", "user.name", "Test"], p_repo, [], git_out, git_err))
  ignore(host_run_cmd(["git", "config", "user.email", "test@example.com"], p_repo, [], git_out, git_err))
  ignore(host_run_cmd(["git", "add", "sample.mbt"], p_repo, [], git_out, git_err))
  assert_eq(host_run_cmd(["git", "commit", "-q", "-m", "track sample"], p_repo, [], git_out, git_err), 0)

  // Emit live-tree row from real tracked source
  let (rc_emit, out_emit) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", p_src, "--language", "moonbit",
    "--repo-root", p_repo, "--emit-out", p_row, "--format", "json",
  ])
  if rc_emit != 0 {
    host_rm_rf(tmp)
    fail("emit row failed: " + out_emit)
  }

  // Live-tree row validates cleanly against --repo-root p_repo and --source p_src
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_row, "--source", p_src,
    "--repo-root", p_repo, "--format", "json",
  ])
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("honest live-tree row failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"ok\":true"))

  // Astra W3-08 repro: replace ONLY tree_oid with 40*'b' -> MUST fail with tree-oid-mismatch
  let raw_row = @fs.read_file_to_string(p_row) catch {
    _ => fail("read row failed")
  }
  let parsed_row = @checker.q07_parse_contract_row_ir_json(raw_row).unwrap()
  let bad_tree = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let bad_tree_json = raw_row.replace(old=parsed_row.tree_oid, new=bad_tree)
  @fs.write_string_to_file(p_bad_tree_row, bad_tree_json) catch {
    _ => fail("write bad_tree_row failed")
  }
  let (rc_bt, out_bt) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_bad_tree_row, "--repo-root",
    p_repo, "--format", "json",
  ])
  assert_eq(rc_bt, 1)
  assert_true(out_bt.contains("\"verdict\":\"failed\""))
  assert_true(out_bt.contains("tree-oid-mismatch"))

  // Project live goal and tamper to weakened goal keeping strings only in comments with refreshed check digests
  let (rc_pg, out_pg) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--row", p_row, "--source", p_src,
    "--backend", "lean4", "--repo-root", p_repo, "--output", p_goal,
    "--format", "json",
  ])
  if rc_pg != 0 {
    host_rm_rf(tmp)
    fail("project-contract-goal failed: " + out_pg)
  }
  let orig_goal = @checker.q07_parse_projected_prover_goal_json(
    @fs.read_file_to_string(p_goal) catch { _ => "" },
  ).unwrap()
  let weak_syn = "-- " +
    parsed_row.stable_goal_alias +
    " x >= 0 res == x + 1\ntheorem " +
    parsed_row.stable_goal_alias +
    " : True := trivial"
  let orig_chk = orig_goal.translation_check.unwrap()
  let weak_chk_draft : @checker.Q07DefinitionTranslationCheck = {
    ..orig_chk,
    projected_goal_digest: @ev.sha256_utf8_hex(weak_syn),
    check_digest: "",
  }
  let weak_chk : @checker.Q07DefinitionTranslationCheck = {
    ..weak_chk_draft,
    check_digest: @checker.q07_compute_translation_check_digest(weak_chk_draft),
  }
  let weak_goal : @checker.Q07ProjectedProverGoal = {
    ..orig_goal,
    native_goal_syntax: weak_syn,
    translation_check: Some(weak_chk),
  }
  @fs.write_string_to_file(p_weak_goal, weak_goal.to_canonical_json()) catch {
    _ => fail("write weak_goal failed")
  }
  let (rc_wg, out_wg) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_row, "--projected", p_weak_goal,
    "--repo-root", p_repo, "--format", "json",
  ])
  assert_eq(rc_wg, 1)
  assert_true(out_wg.contains("\"verdict\":\"failed\""))

  host_rm_rf(tmp)
}

///|
test "W3-07 r3 CLI: check-contract-ir rejects conflicting @foreign-contract annotation on manifest-bound Jasmin export" {
  let tmp = match host_mkdtemp("mars-w307-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let repo_dir = tmp + "/repo"
  let jazz_dir = repo_dir + "/libs/crypto_jasmin/jazz/x86_64"
  assert_true(host_mkdir_p(jazz_dir))
  let jazz_path = jazz_dir + "/secp256k1_fp.jazz"
  let ffi_path = "../crypto_jasmin/ffi_contracts.json"
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"
  let bad_jazz =
    #|// @foreign-contract fc.UNRELATED
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }
  @fs.write_string_to_file(jazz_path, bad_jazz) catch {
    _ => fail("write bad_jazz")
  }
  assert_eq(host_run_cmd(["git", "init", "-q"], repo_dir, [], git_out, git_err), 0)
  ignore(host_run_cmd(["git", "config", "user.name", "Test"], repo_dir, [], git_out, git_err))
  ignore(host_run_cmd(["git", "config", "user.email", "test@example.com"], repo_dir, [], git_out, git_err))
  ignore(host_run_cmd(["git", "add", "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz"], repo_dir, [], git_out, git_err))
  assert_eq(host_run_cmd(["git", "commit", "-q", "-m", "bad jazz"], repo_dir, [], git_out, git_err), 0)
  let (rc_bad, out_bad) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", jazz_path, "--language", "jasmin",
    "--ffi-contracts", ffi_path, "--repo-root", repo_dir, "--format", "json",
  ])
  assert_eq(rc_bad, 1)
  assert_true(
    out_bad.contains(
      "Q07[manifest-annotation-conflict]: @foreign-contract 'fc.UNRELATED' conflicts with manifest 'fc.sfj_k1_fp_mul'",
    ),
  )

  let ok_jazz =
    #|// @foreign-contract fc.sfj_k1_fp_mul
    #|export fn sfj_k1_fp_mul(reg u64 rp, reg u64 ap, reg u64 bp) { }
  @fs.write_string_to_file(jazz_path, ok_jazz) catch {
    _ => fail("write ok_jazz")
  }
  ignore(host_run_cmd(["git", "add", "libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz"], repo_dir, [], git_out, git_err))
  assert_eq(host_run_cmd(["git", "commit", "-q", "-m", "ok jazz"], repo_dir, [], git_out, git_err), 0)
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", jazz_path, "--language", "jasmin",
    "--ffi-contracts", ffi_path, "--repo-root", repo_dir, "--format", "json",
  ])
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("W3-07 r3 CLI matching @foreign-contract failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"foreign_contract_ref\":\"fc.sfj_k1_fp_mul\""))
  host_rm_rf(tmp)
}

///|
test "W3-08 r3 CLI: default live repo resolution and live declaration binding without --repo-root, plus explicit --offline-structural-only separation" {
  let tmp = match host_mkdtemp("mars-w308-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let p_rows_arr = tmp + "/real_rows.json"
  let p_row = tmp + "/real_row.json"
  let p_bad_tree = tmp + "/bad_tree_row.json"
  let p_missing_sym = tmp + "/missing_sym_row.json"
  let p_empty_src = tmp + "/empty.mbt"
  let (rc_emit, out_emit) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source",
    "../formal_bridge/proofs/kernel.mbt", "--language", "moonbit",
    "--repo-root", "../..", "--emit-out", p_rows_arr, "--format", "json",
  ])
  if rc_emit != 0 {
    host_rm_rf(tmp)
    fail("emit real row failed: " + out_emit)
  }
  let raw_arr = @fs.read_file_to_string(p_rows_arr) catch { _ => fail("read arr") }
  let first_row_json = match @json.parse(raw_arr) {
    Array(xs) => xs[0].stringify()
    other => other.stringify()
  }
  @fs.write_string_to_file(p_row, first_row_json) catch { _ => fail("write row") }
  let parsed = @checker.q07_parse_contract_row_ir_json(first_row_json).unwrap()
  let bad_json = first_row_json.replace(
    old=parsed.tree_oid,
    new="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
  )
  @fs.write_string_to_file(p_bad_tree, bad_json) catch { _ => fail("write bad") }

  // Missing-symbol row in repo (valid live tree_oid, nonexistent symbol/file)
  let missing_row = @checker.q07_make_contract_row_ir(
    id="row.moonbit.ghost_fn",
    target="moonbit",
    module_path="libs/formal_bridge/proofs/does_not_exist_ghost.mbt",
    symbol="ghost_fn",
    stable_goal_alias="sf.goal.moonbit.ghost_fn",
    interface_digest=@checker.q07_compute_interface_digest_canonical(
      "moonbit",
      "libs/formal_bridge/proofs/does_not_exist_ghost.mbt",
      "ghost_fn",
      "pub fn ghost_fn() -> Int",
    ),
    source_digest=sha256_bytes_hex(@utf8.encode("pub fn ghost_fn() -> Int { 0 }")),
    tree_oid=parsed.tree_oid,
    scope="implementation",
    signature="pub fn ghost_fn() -> Int",
    semantic_profile="moonbit-1.0-rc2",
    preconditions=[],
    postconditions=["res == 0"],
    effects=["pure"],
  )
  @fs.write_string_to_file(p_missing_sym, missing_row.to_canonical_json()) catch {
    _ => fail("write missing_sym")
  }
  @fs.write_string_to_file(p_empty_src, "") catch { _ => fail("write empty") }

  // 1. check-contract-ir --row <40-b tree> WITHOUT --repo-root -> FAILS (rc=1, tree-oid-mismatch)!
  let (rc_1, out_1) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_bad_tree, "--format", "json",
  ])
  assert_eq(rc_1, 1)
  assert_true(out_1.contains("tree-oid-mismatch"))
  assert_true(out_1.contains("\"release_eligible\":false"))

  // 2. check-contract-ir --row <missing_symbol_in_repo> WITHOUT --repo-root -> FAILS (rc=1, missing-live-declaration)!
  let (rc_2, out_2) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_missing_sym, "--format", "json",
  ])
  assert_eq(rc_2, 1)
  assert_true(out_2.contains("Q07[missing-live-declaration]"))

  // 3. check-contract-ir --row <real_repo_row_from_kernel.mbt> WITHOUT --repo-root -> PASSES (rc=0, ok=true, release_eligible=true)!
  let (rc_3, out_3) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_row, "--format", "json",
  ])
  if rc_3 != 0 {
    host_rm_rf(tmp)
    fail("W3-08 default live check of real repo row failed: " + out_3)
  }
  assert_true(out_3.contains("\"ok\":true"))
  assert_true(out_3.contains("\"release_eligible\":true"))

  // 4. check-contract-ir --row <40-b tree> --offline-structural-only -> emits mode=offline-structural-only & release_eligible=false!
  let (rc_4, out_4) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_bad_tree,
    "--offline-structural-only", "--format", "json",
  ])
  if rc_4 != 0 {
    host_rm_rf(tmp)
    fail("W3-08 offline-structural-only failed: " + out_4)
  }
  assert_true(out_4.contains("\"mode\":\"offline-structural-only\""))
  assert_true(out_4.contains("\"release_eligible\":false"))

  // 5. Outside empty --source file MUST fail with Q07[source-outside-repo] (never skip live declaration check)!
  let (rc_5, out_5) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--row", p_row, "--source", p_empty_src,
    "--format", "json",
  ])
  assert_eq(rc_5, 1)
  assert_true(out_5.contains("Q07[source-outside-repo]"))

  // 6. project-contract-goal --row <40-b tree> WITHOUT --repo-root -> FAILS (rc=1, tree-oid-mismatch)!
  let (rc_6, out_6) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--row", p_bad_tree, "--backend", "lean4",
    "--format", "json",
  ])
  assert_eq(rc_6, 1)
  assert_true(out_6.contains("tree-oid-mismatch"))

  // 7. project-contract-goal --row <real_repo_row_from_kernel.mbt> WITHOUT --repo-root -> PASSES (rc=0)!
  let (rc_7, out_7) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--row", p_row, "--backend", "lean4",
    "--format", "json",
  ])
  if rc_7 != 0 {
    host_rm_rf(tmp)
    fail("W3-08 default live project-contract-goal failed: " + out_7)
  }
  assert_true(out_7.contains("\"schema\":\"silverfire-prover-goal/1\""))
  host_rm_rf(tmp)
}

///|
test "W3-08 fu CLI: reject outside/fd/symlink/untracked --source in live check-contract-ir and project-contract-goal, accept tracked in-repo source with --require-clean, and keep offline mode release_eligible=false" {
  let tmp = match host_mkdtemp("mars-w308-fu-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"

  // Create a clean temporary git repo containing tracked libs/formal_bridge/proofs/kernel.mbt
  let clean_repo = tmp + "/clean_repo"
  assert_true(host_mkdir_p(clean_repo + "/libs/formal_bridge/proofs"))
  let real_kernel = @fs.read_file_to_string("../formal_bridge/proofs/kernel.mbt") catch {
    _ => fail("read real kernel.mbt")
  }
  let tracked_kernel = clean_repo + "/libs/formal_bridge/proofs/kernel.mbt"
  @fs.write_string_to_file(tracked_kernel, real_kernel) catch {
    _ => fail("write tracked kernel.mbt")
  }
  assert_eq(host_run_cmd(["git", "init", "-q"], clean_repo, [], git_out, git_err), 0)
  ignore(host_run_cmd(["git", "config", "user.name", "Test"], clean_repo, [], git_out, git_err))
  ignore(host_run_cmd(["git", "config", "user.email", "test@example.com"], clean_repo, [], git_out, git_err))
  ignore(host_run_cmd(["git", "add", "libs/formal_bridge/proofs/kernel.mbt"], clean_repo, [], git_out, git_err))
  assert_eq(host_run_cmd(["git", "commit", "-q", "-m", "track kernel"], clean_repo, [], git_out, git_err), 0)

  let (_, clean_tree, clean_dirty) = match
    q07_cli_resolve_and_verify_git(clean_repo, "", None, true) {
    Ok(v) => v
    Err(e) => fail("clean_repo git resolve failed: " + e)
  }
  assert_eq(clean_dirty, 0)

  // Outside source file in /tmp (NOT inside clean_repo)
  let outside_src = tmp + "/outside.mbt"
  let outside_body =
    #|/// @requires x >= 0
    #|/// @ensures res == x + 1
    #|pub fn outside_forged(x : Int) -> Int { x + 1 }
    #|
  @fs.write_string_to_file(outside_src, outside_body) catch {
    _ => fail("write outside.mbt")
  }
  // Build a structurally valid row matching outside_src and clean_repo's live HEAD^{tree}
  let reg = @checker.q07_default_release_language_adapter_registry().unwrap()
  let outside_rows = reg.parse_contract_rows(
    "moonbit", outside_src, outside_body, clean_tree,
  ).unwrap()
  let p_outside_row = tmp + "/outside_row.json"
  @fs.write_string_to_file(p_outside_row, outside_rows[0].to_canonical_json()) catch {
    _ => fail("write outside_row")
  }
  // Also build a row generated for an anonymous /proc/self/fd/5 source path
  let fd_rows = reg.parse_contract_rows(
    "moonbit", "/proc/self/fd/5", outside_body, clean_tree,
  ).unwrap()
  let p_fd_row = tmp + "/fd_row.json"
  @fs.write_string_to_file(p_fd_row, fd_rows[0].to_canonical_json()) catch {
    _ => fail("write fd_row")
  }

  // 1. Astra exact bypass: check-contract-ir --source <outside> --row <outside_row> --require-clean -> MUST FAIL (Q07[source-outside-repo])!
  let (rc_out_row, out_out_row) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", outside_src, "--row",
    p_outside_row, "--repo-root", clean_repo, "--require-clean", "--format",
    "json",
  ])
  assert_eq(rc_out_row, 1)
  assert_true(out_out_row.contains("Q07[source-outside-repo]"))
  assert_true(out_out_row.contains("\"release_eligible\":false"))

  // 2. Astra exact bypass: /proc/self/fd/5 and /proc/self/fd/0 --source with --row and --require-clean -> MUST FAIL (Q07[source-outside-repo])!
  let (rc_fd_row, out_fd_row) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", "/proc/self/fd/5", "--row",
    p_fd_row, "--repo-root", clean_repo, "--require-clean", "--format", "json",
  ])
  assert_eq(rc_fd_row, 1)
  assert_true(out_fd_row.contains("Q07[source-outside-repo]"))

  let (rc_fd0_row, out_fd0_row) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", "/proc/self/fd/0", "--row",
    p_fd_row, "--repo-root", clean_repo, "--require-clean", "--format", "json",
  ])
  assert_eq(rc_fd0_row, 1)
  assert_true(out_fd0_row.contains("Q07[source-outside-repo]"))

  // 3. Mode 3 emit on outside source without --offline-structural-only -> MUST FAIL (Q07[source-outside-repo])!
  let (rc_emit_out, out_emit_out) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", outside_src, "--language",
    "moonbit", "--repo-root", clean_repo, "--require-clean", "--format", "json",
  ])
  assert_eq(rc_emit_out, 1)
  assert_true(out_emit_out.contains("Q07[source-outside-repo]"))

  // 4. project-contract-goal on outside source (--row + --source AND --source only) -> MUST FAIL (Q07[source-outside-repo])!
  let (rc_proj_row, out_proj_row) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--source", outside_src, "--row",
    p_outside_row, "--backend", "lean4", "--repo-root", clean_repo,
    "--require-clean", "--format", "json",
  ])
  assert_eq(rc_proj_row, 1)
  assert_true(out_proj_row.contains("Q07[source-outside-repo]"))

  let (rc_proj_src, out_proj_src) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--source", outside_src, "--language",
    "moonbit", "--backend", "lean4", "--repo-root", clean_repo,
    "--require-clean", "--format", "json",
  ])
  assert_eq(rc_proj_src, 1)
  assert_true(out_proj_src.contains("Q07[source-outside-repo]"))

  // 5. Escaping symlink inside repo pointing to /tmp/outside.mbt -> MUST FAIL (Q07[source-outside-repo])!
  let escape_link = clean_repo + "/escape_link.mbt"
  assert_eq(
    host_run_cmd(["ln", "-s", outside_src, escape_link], clean_repo, [], git_out, git_err),
    0,
  )
  let (rc_sym, out_sym) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", escape_link, "--language",
    "moonbit", "--repo-root", clean_repo, "--format", "json",
  ])
  assert_eq(rc_sym, 1)
  assert_true(out_sym.contains("Q07[source-outside-repo]"))
  assert_eq(host_run_cmd(["rm", "-f", escape_link], clean_repo, [], git_out, git_err), 0)

  // 6. Untracked file inside repo -> MUST FAIL (Q07[source-untracked-in-tree])!
  let untracked_src = clean_repo + "/untracked_local.mbt"
  @fs.write_string_to_file(untracked_src, outside_body) catch {
    _ => fail("write untracked_local.mbt")
  }
  let untrk_rows = reg.parse_contract_rows(
    "moonbit", "untracked_local.mbt", outside_body, clean_tree,
  ).unwrap()
  let p_untrk_row = tmp + "/untrk_row.json"
  @fs.write_string_to_file(p_untrk_row, untrk_rows[0].to_canonical_json()) catch {
    _ => fail("write untrk_row")
  }
  let (rc_untrk_emit, out_untrk_emit) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", untracked_src, "--language",
    "moonbit", "--repo-root", clean_repo, "--format", "json",
  ])
  assert_eq(rc_untrk_emit, 1)
  assert_true(out_untrk_emit.contains("Q07[source-untracked-in-tree]"))

  let (rc_untrk_row, out_untrk_row) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", untracked_src, "--row",
    p_untrk_row, "--repo-root", clean_repo, "--format", "json",
  ])
  assert_eq(rc_untrk_row, 1)
  assert_true(out_untrk_row.contains("Q07[source-untracked-in-tree]"))
  assert_eq(host_run_cmd(["rm", "-f", untracked_src], clean_repo, [], git_out, git_err), 0)

  // 7. Offline mode on outside source -> emits mode=offline-structural-only, release_eligible=false!
  let (rc_off, out_off) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", outside_src, "--language",
    "moonbit", "--offline-structural-only", "--repo-root", clean_repo,
    "--format", "json",
  ])
  if rc_off != 0 {
    host_rm_rf(tmp)
    fail("W3-08 offline --source failed: " + out_off)
  }
  assert_true(out_off.contains("\"mode\":\"offline-structural-only\""))
  assert_true(out_off.contains("\"release_eligible\":false"))

  // 8. Genuine tracked libs/formal_bridge/proofs/kernel.mbt with --source + --row + --require-clean -> PASSES (release_eligible=true)!
  let p_kernel_rows = tmp + "/kernel_rows.json"
  let p_kernel_row = tmp + "/kernel_row.json"
  let (rc_k_emit, out_k_emit) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", tracked_kernel, "--language",
    "moonbit", "--repo-root", clean_repo, "--require-clean", "--emit-out",
    p_kernel_rows, "--format", "json",
  ])
  if rc_k_emit != 0 {
    host_rm_rf(tmp)
    fail("W3-08 tracked kernel emit failed: " + out_k_emit)
  }
  assert_true(out_k_emit.contains("\"release_eligible\":true"))
  let raw_k_arr = @fs.read_file_to_string(p_kernel_rows) catch {
    _ => fail("read kernel_rows")
  }
  let first_k_row = match @json.parse(raw_k_arr) {
    Array(xs) => xs[0].stringify()
    other => other.stringify()
  }
  @fs.write_string_to_file(p_kernel_row, first_k_row) catch {
    _ => fail("write kernel_row")
  }
  let (rc_k_ok, out_k_ok) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", tracked_kernel, "--row",
    p_kernel_row, "--repo-root", clean_repo, "--require-clean", "--format",
    "json",
  ])
  if rc_k_ok != 0 {
    host_rm_rf(tmp)
    fail("W3-08 tracked kernel live verify failed: " + out_k_ok)
  }
  assert_true(out_k_ok.contains("\"ok\":true"))
  assert_true(out_k_ok.contains("\"release_eligible\":true"))

  // Also verify project-contract-goal on tracked kernel.mbt with --source + --row + --require-clean -> PASSES!
  let (rc_kp_ok, out_kp_ok) = exec_mars_inproc([
    "mars1", "project-contract-goal", "--source", tracked_kernel, "--row",
    p_kernel_row, "--backend", "lean4", "--repo-root", clean_repo,
    "--require-clean", "--format", "json",
  ])
  if rc_kp_ok != 0 {
    host_rm_rf(tmp)
    fail("W3-08 tracked kernel project-contract-goal failed: " + out_kp_ok)
  }
  assert_true(out_kp_ok.contains("\"schema\":\"silverfire-prover-goal/1\""))

  // 9. Uncommitted working-tree edit to tracked kernel.mbt CANNOT forge a live declaration under HEAD^{tree}!
  let modified_kernel = real_kernel +
    "\n/// @ensures res == 42\npub fn uncommitted_forged() -> Int { 42 }\n"
  @fs.write_string_to_file(tracked_kernel, modified_kernel) catch {
    _ => fail("write modified kernel")
  }
  let mod_rows = reg.parse_contract_rows(
    "moonbit", "libs/formal_bridge/proofs/kernel.mbt", modified_kernel,
    clean_tree,
  ).unwrap()
  let mut forged_uncomm_json = ""
  for mr in mod_rows {
    if mr.symbol == "uncommitted_forged" {
      forged_uncomm_json = mr.to_canonical_json()
      break
    }
  }
  assert_true(forged_uncomm_json != "")
  let p_uncomm_row = tmp + "/uncomm_row.json"
  @fs.write_string_to_file(p_uncomm_row, forged_uncomm_json) catch {
    _ => fail("write uncomm_row")
  }
  let (rc_uncomm, out_uncomm) = exec_mars_inproc([
    "mars1", "check-contract-ir", "--source", tracked_kernel, "--row",
    p_uncomm_row, "--repo-root", clean_repo, "--format", "json",
  ])
  assert_eq(rc_uncomm, 1)
  assert_true(out_uncomm.contains("Q07[missing-live-declaration]"))
  host_rm_rf(tmp)
}
