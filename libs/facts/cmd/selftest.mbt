///|
/// Native end-to-end self-test suite covering ALL tests from `test_fact_store.py`
/// PLUS live workspace indexing (working tree + cold commit via private-index
/// `git read-tree`/`checkout-index`) and `find`/`deps`/`dependents`/`impact`/`evidence`.

///|
let test_rev1 : String = "rev:1111111111111111111111111111111111111111"

///|
let test_rev2 : String = "rev:2222222222222222222222222222222222222222"

///|
let test_tc1 : String = "tc:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
let test_hmac_key : String = "test-publish-pipeline-key-32bytes!"

///|
fn repeat_char(ch : String, count : Int) -> String {
  let sb = StringBuilder()
  for i = 0; i < count; i = i + 1 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn make_test_pkg_shard(
  revision : String,
  pkg : String,
  body_hex_char : String,
  extra_edge_to? : String,
) -> Json {
  let h64 = repeat_char(body_hex_char, 64)
  let h8 = repeat_char(body_hex_char, 8)
  let lid = "def:\{pkg}/fn/run"
  let vid = "ver:\{pkg}:run:\{h8}"
  let span1 : Map[String, Json] = Map([])
  span1.set("file_path", Json::string("packages/\{pkg}/lib.mbt"))
  span1.set("start_line", Json::number(1.0))
  span1.set("start_col", Json::number(0.0))
  span1.set("end_line", Json::number(1.0))
  span1.set("end_col", Json::number(3.0))

  let span2 : Map[String, Json] = Map([])
  span2.set("file_path", Json::string("packages/\{pkg}/lib.mbt"))
  span2.set("start_line", Json::number(1.0))
  span2.set("start_col", Json::number(0.0))
  span2.set("end_line", Json::number(5.0))
  span2.set("end_col", Json::number(1.0))

  let lprops : Map[String, Json] = Map([])
  lprops.set("logical_id", Json::string(lid))
  lprops.set("package", Json::string(pkg))
  lprops.set("kind", Json::string("fn"))
  lprops.set("name", Json::string("run"))
  lprops.set("visibility", Json::string("pub"))
  lprops.set("span", Json::object(span1))
  let lent : Map[String, Json] = Map([])
  lent.set("entity_id", Json::string(lid))
  lent.set("entity_type", Json::string("LogicalDefinition"))
  lent.set("revision", Json::string(revision))
  lent.set("provenance", Json::string("compiler_resolved"))
  lent.set("properties", Json::object(lprops))

  let vprops : Map[String, Json] = Map([])
  vprops.set("logical_id", Json::string(lid))
  vprops.set("interface_digest", Json::string("if:sha256:" + h64))
  vprops.set("body_digest", Json::string("body:sha256:" + h64))
  vprops.set("closure_digest", Json::string("cl:sha256:" + h64))
  vprops.set("package", Json::string(pkg))
  vprops.set("signature", Json::string("pub fn \{pkg}_run() -> Unit"))
  vprops.set("doc_comment", Json::string("Run handler for \{pkg}."))
  vprops.set("span", Json::object(span2))
  let vent : Map[String, Json] = Map([])
  vent.set("entity_id", Json::string(vid))
  vent.set("entity_type", Json::string("DefinitionVersion"))
  vent.set("revision", Json::string(revision))
  vent.set("provenance", Json::string("compiler_resolved"))
  vent.set("properties", Json::object(vprops))

  let e_ver : Map[String, Json] = Map([])
  e_ver.set("edge_id", Json::string("edge:\{pkg}:ver"))
  e_ver.set("rel_type", Json::string("VERSION_OF"))
  e_ver.set("revision", Json::string(revision))
  e_ver.set("from_revision", Json::string(revision))
  e_ver.set("from_id", Json::string(vid))
  e_ver.set("to_revision", Json::string(revision))
  e_ver.set("to_id", Json::string(lid))
  e_ver.set("provenance", Json::string("compiler_resolved"))

  let edges : Array[Json] = [Json::object(e_ver)]
  match extra_edge_to {
    Some(target) => {
      let cprops : Map[String, Json] = Map([])
      cprops.set("call_site_file", Json::string("packages/\{pkg}/lib.mbt"))
      cprops.set("call_site_line", Json::number(3.0))
      cprops.set("call_site_col", Json::number(4.0))
      let ec : Map[String, Json] = Map([])
      ec.set("edge_id", Json::string("edge:\{pkg}:calls:compiler"))
      ec.set("rel_type", Json::string("CALLS"))
      ec.set("revision", Json::string(revision))
      ec.set("from_revision", Json::string(revision))
      ec.set("from_id", Json::string(vid))
      ec.set("to_revision", Json::string(revision))
      ec.set("to_id", Json::string(target))
      ec.set("provenance", Json::string("compiler_resolved"))
      ec.set("properties", Json::object(cprops))
      edges.push(Json::object(ec))

      let pm : Map[String, Json] = Map([])
      pm.set("model_id", Json::string("graphify-v1"))
      pm.set("prompt_version", Json::string("p1"))
      let el : Map[String, Json] = Map([])
      el.set("edge_id", Json::string("edge:\{pkg}:calls:llm"))
      el.set("rel_type", Json::string("CALLS"))
      el.set("revision", Json::string(revision))
      el.set("from_revision", Json::string(revision))
      el.set("from_id", Json::string(vid))
      el.set("to_revision", Json::string(revision))
      el.set("to_id", Json::string(target))
      el.set("provenance", Json::string("llm_inferred"))
      el.set("provenance_meta", Json::object(pm))
      edges.push(Json::object(el))
    }
    None => ()
  }

  let sk : Map[String, Json] = Map([])
  sk.set("package_source_digest", Json::string("sha256:" + h64))
  sk.set("dependency_interface_digests", Json::object(Map([])))
  sk.set("toolchain_digest", Json::string(test_tc1))
  sk.set("schema_version", Json::string(@facts.fact_schema_v1))

  let sh : Map[String, Json] = Map([])
  sh.set("schema", Json::string(@facts.fact_schema_v1))
  sh.set("revision", Json::string(revision))
  sh.set("toolchain_digest", Json::string(test_tc1))
  sh.set("package", Json::string(pkg))
  sh.set("shard_key", Json::object(sk))
  sh.set("entities", Json::array([Json::object(lent), Json::object(vent)]))
  sh.set("edges", Json::array(edges))
  @facts.canonicalize_shard_json(Json::object(sh))
}

///|
fn assert_cond(cond : Bool, msg : String) -> Unit raise StoreError {
  if !cond {
    raise Fact("ASSERTION FAILED: " + msg)
  }
}

///|
fn count_suffix_files(dir : String, suffix : String) -> Int {
  let mut cnt = 0
  for name in host_list_dir(dir) {
    if name.has_suffix(suffix) {
      cnt = cnt + 1
    }
  }
  cnt
}

///|
fn find_tmp_files_recursive(dir : String) -> Array[String] {
  let found : Array[String] = []
  for name in host_list_dir(dir) {
    let full = dir + "/" + name
    if name.has_suffix(".tmp") {
      found.push(full)
    } else if host_is_dir(full) {
      for sub in find_tmp_files_recursive(full) {
        found.push(sub)
      }
    }
  }
  found
}

///|
/// Subprocess entrypoint for 8-process concurrent writer stress test (P1-04 / C11).
fn run_mp_worker(store_dir : String, rounds : Int) -> Unit raise StoreError {
  let s_clock = make_test_pkg_shard(test_rev1, "clock", "a")
  let s_auth = make_test_pkg_shard(test_rev1, "auth", "b", extra_edge_to="ver:clock:run:aaaaaaaa")
  let s_api = make_test_pkg_shard(test_rev1, "api", "c", extra_edge_to="ver:auth:run:bbbbbbbb")

  let mut last_line = ""
  for r = 0; r < rounds; r = r + 1 {
    let store = SqliteFactStore::open(store_dir)
    defer store.close()
    let ts = 3000L + r.to_int64()
    let (d_clock, _) = store.write_shard(s_clock, now_unix_s=ts)
    let (d_auth, _) = store.write_shard(s_auth, now_unix_s=ts)
    let (d_api, _) = store.write_shard(s_api, now_unix_s=ts)
    let man = store.publish_manifest(
      test_rev1,
      test_tc1,
      [("clock", d_clock), ("auth", d_auth), ("api", d_api)],
      hmac_key=test_hmac_key,
      key_id="concurrent-pub",
      now_unix_s=ts,
    )
    let man_dig = match man {
      Object(m) => json_get_str(m, "manifest_digest")
      _ => ""
    }
    last_line = "\{d_clock}|\{d_auth}|\{d_api}|\{man_dig}"
  }
  println(last_line)
}

///|
fn test_multiprocess_and_crash_recovery() -> Int raise StoreError {
  let mut checks = 0
  let self_exe = host_get_self_exe()
  assert_cond(self_exe.length() > 0, "Could not resolve /proc/self/exe")

  // 1. 8-process concurrent writer stress test across 5 rounds
  {
    let td1 = match host_mkdtemp("mbt-facts-mp-") {
      Some(d) => d
      None => raise IoError("mkdtemp failed")
    }
    defer host_rm_rf(td1)
    let store_dir = td1 + "/objstore"
    let num_workers = 8
    let pids : Array[Int] = []
    let out_files : Array[String] = []
    let err_files : Array[String] = []
    for i = 0; i < num_workers; i = i + 1 {
      let of = td1 + "/w\{i}.out"
      let ef = td1 + "/w\{i}.err"
      out_files.push(of)
      err_files.push(ef)
      let pid = host_proc_spawn(
        [self_exe, "--internal-mp-worker", store_dir, "5"],
        "",
        [],
        of,
        ef,
      )
      assert_cond(pid > 0, "Failed to spawn worker \{i}")
      pids.push(pid)
    }

    let mut expected_sig = ""
    for i = 0; i < num_workers; i = i + 1 {
      let rc = host_proc_wait(pids[i])
      let err_txt = host_read_file_string(err_files[i]).unwrap_or("")
      let out_txt = host_read_file_string(out_files[i]).unwrap_or("")
      assert_cond(rc == 0, "Worker \{i} exited \{rc}: err=\{err_txt} out=\{out_txt}")
      let line = trim_ws(host_read_file_string(out_files[i]).unwrap_or(""))
      assert_cond(line.length() > 0, "Worker \{i} produced empty output")
      if i == 0 {
        expected_sig = line
      } else {
        assert_cond(line == expected_sig, "Divergent digests under concurrency: \{line} vs \{expected_sig}")
      }
    }

    let leftover_tmps = find_tmp_files_recursive(store_dir)
    assert_cond(leftover_tmps.length() == 0, "Leftover .tmp files found after concurrency test")
    assert_cond(count_suffix_files(store_dir + "/shards", ".json") == 3, "Expected 3 shard files")
    assert_cond(count_suffix_files(store_dir + "/manifests", ".json") == 1, "Expected 1 manifest file")

    let store = SqliteFactStore::open(store_dir)
    defer store.close()
    let man_opt = store.lookup_manifest(test_rev1, test_tc1, hmac_key=test_hmac_key)
    assert_cond(man_opt is Some(_), "lookup_manifest failed after concurrency test")
    let parts : Array[String] = []
    for seg in expected_sig.split("|") {
      parts.push(seg.to_owned())
    }
    for k = 0; k < 3; k = k + 1 {
      let _ = store.read_shard(parts[k])
    }
    let snap = store.export_revision_snapshot(test_rev1)
    match snap {
      Object(sm) => {
        let ec = match sm.get("entities") { Some(Array(a)) => a.length(); _ => -1 }
        let dc = match sm.get("edges") { Some(Array(a)) => a.length(); _ => -1 }
        assert_cond(ec == 6, "Expected 6 entities, got \{ec}")
        assert_cond(dc == 7, "Expected 7 edges, got \{dc}")
      }
      _ => raise Fact("Expected snapshot object")
    }
    checks = checks + 1
  }

  // 2. Crash-between-file-and-DB recovery test
  {
    let td2 = match host_mkdtemp("mbt-facts-crash-") {
      Some(d) => d
      None => raise IoError("mkdtemp failed")
    }
    defer host_rm_rf(td2)
    let store_dir = td2 + "/objstore"
    let store = SqliteFactStore::open(store_dir)
    defer store.close()
    let s_clock = make_test_pkg_shard(test_rev1, "clock", "a")
    let raw_shard = @facts.canonical_json_string(s_clock)
    let shard_digest = @facts.compute_shard_json_digest(s_clock)
    let shard_hex = shard_digest[7:].to_owned()
    // Simulate crash AFTER atomic blob install but BEFORE SQLite insert
    ignore(atomic_write_blob(store_dir + "/shards/" + shard_hex + ".json", raw_shard))

    let st_before = store.prepare_checked("SELECT shard_digest FROM shards WHERE shard_digest = ?")
    ignore(sql_bind_text(st_before, 1, shard_digest))
    let rc_before = sql_step(st_before)
    sql_finalize(st_before)
    assert_cond(rc_before != 100, "Shard row should not exist before recovery")

    let (rec_dig, wrote_new) = store.write_shard(s_clock, now_unix_s=4000L)
    assert_cond(rec_dig == shard_digest && wrote_new, "Crash recovery should heal shard DB row")
    let (again_dig, wrote_again) = store.write_shard(s_clock, now_unix_s=4001L)
    assert_cond(again_dig == shard_digest && !wrote_again, "Second write should be no-op")

    // Simulate crash AFTER manifest blob install but BEFORE SQLite manifest commit
    let pre_man = @facts.build_graph_manifest_json(
      test_rev1,
      test_tc1,
      [("clock", shard_digest)],
      hmac_key=test_hmac_key,
      key_id="crash-k",
    ) catch { err => raise Fact("\{err}") }
    let pre_dig = match pre_man { Object(m) => json_get_str(m, "manifest_digest"); _ => "" }
    let man_hex = pre_dig[11:].to_owned()
    ignore(
      atomic_write_blob(
        store_dir + "/manifests/" + man_hex + ".json",
        @facts.canonical_json_string(pre_man),
      ),
    )
    assert_cond(
      store.lookup_manifest(test_rev1, test_tc1, hmac_key=test_hmac_key) is None,
      "Manifest should not be indexed before recovery",
    )

    let healed = store.publish_manifest(
      test_rev1,
      test_tc1,
      [("clock", shard_digest)],
      hmac_key=test_hmac_key,
      key_id="crash-k",
    )
    let healed_dig = match healed { Object(m) => json_get_str(m, "manifest_digest"); _ => "" }
    assert_cond(healed_dig == pre_dig, "Healed manifest digest mismatch")
    assert_cond(
      store.lookup_manifest(test_rev1, test_tc1, hmac_key=test_hmac_key) is Some(_),
      "Healed manifest lookup failed",
    )
    let defs = store.find_definitions(test_rev1, package_filter="clock")
    assert_cond(defs.length() == 2, "Expected 2 definitions after manifest recovery")
    checks = checks + 1
  }
  checks
}

///|
fn test_c08_codecs() -> Int raise StoreError {
  let mut checks = 0
  let shard = make_test_pkg_shard(test_rev1, "auth", "a")
  assert_cond(@facts.validate_fact_shard_json(shard).length() == 0, "Valid shard failed")
  checks = checks + 1

  // C08: stray 'body' in DefinitionVersion.properties rejected
  let bad_dv = @json.parse(
    @facts.canonical_json_string(shard).replace(
      old="\"signature\":\"pub fn auth_run() -> Unit\"",
      new="\"body\":\"pub fn run() {}\",\"signature\":\"pub fn auth_run() -> Unit\"",
    ),
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_fact_shard_json(bad_dv).length() > 0, "Stray body must fail")
  checks = checks + 1

  // C08: ad-hoc ProofObligation fields ('file','line','body') rejected
  let bad_ob = @json.parse(
    "{\"schema\":\"moonbit-source-facts/1\",\"revision\":\"\{test_rev1}\",\"toolchain_digest\":\"\{test_tc1}\",\"package\":\"auth\",\"entities\":[{\"entity_id\":\"ob:auth:test:0\",\"entity_type\":\"ProofObligation\",\"revision\":\"\{test_rev1}\",\"provenance\":\"parser_extracted\",\"properties\":{\"package\":\"auth\",\"name\":\"t\",\"kind\":\"test\",\"file\":\"a.mbt\",\"line\":1,\"body\":\"...\"}}],\"edges\":[]}",
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_fact_shard_json(bad_ob).length() > 0, "Ad-hoc ProofObligation must fail")
  checks = checks + 1

  // Valid manifest
  let sd = @facts.compute_shard_json_digest(shard)
  let man = @facts.build_graph_manifest_json(
    test_rev1,
    test_tc1,
    [("auth", sd)],
    hmac_key=test_hmac_key,
    key_id="k1",
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_graph_manifest_json(man).length() == 0, "Valid manifest failed")
  checks = checks + 1

  // Valid evidence + C08 bad method / file-path definitions rejected
  let lims : Map[String, Json] = Map([])
  lims.set("timeout_s", Json::number(120.0))
  lims.set("memory_mb", Json::number(4096.0))
  let ev = @facts.build_evidence_record_json(
    "cand:0001",
    "cl:sha256:" + repeat_char("d", 64),
    ["def:packages/auth/fn/verify"],
    "tests:auth",
    "spec:sha256:" + repeat_char("e", 64),
    "moon-test",
    test_tc1,
    lims,
    ["pinned_toolchain"],
    "passed",
    "sha256:" + repeat_char("3", 64),
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_evidence_json(ev).length() == 0, "Valid evidence failed")
  checks = checks + 1

  let bad_ev = @json.parse(
    @facts.canonical_json_string(ev)
    .replace(old="\"method\":\"moon-test\"", new="\"method\":\"policy_integrity_gate\"")
    .replace(old="\"def:packages/auth/fn/verify\"", new="\"packages/auth/auth.mbt\""),
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_evidence_json(bad_ev).length() > 0, "Bad evidence must fail")
  checks = checks + 1

  // Valid context pack + C08 bad task shape / extra field rejected
  let task_j = @json.parse("{\"kind\":\"signature-change\",\"target\":\"def:packages/auth/fn/verify\"}") catch { err => raise Fact("\{err}") }
  let auth_j = @json.parse("{\"definition\":\"def:packages/auth/fn/verify\",\"signature\":\"pub fn verify()\",\"provenance\":\"compiler_resolved\"}") catch { err => raise Fact("\{err}") }
  let know_j = @json.parse("{\"source_hash\":\"doc:sha256:\{repeat_char("2", 64)}\",\"provenance\":\"llm_inferred\",\"untrusted\":true,\"content\":\"Design note\"}") catch { err => raise Fact("\{err}") }
  let exp_j = @json.parse("{\"handle\":\"exp:body:verify\",\"kind\":\"body\",\"target\":\"def:packages/auth/fn/verify\"}") catch { err => raise Fact("\{err}") }
  let lim_j = @json.parse("{\"max_depth\":3,\"max_entities\":80,\"token_budget\":16000}") catch { err => raise Fact("\{err}") }
  let pack = @facts.build_context_pack_json(
    test_rev1,
    test_tc1,
    task_j,
    [Json::string("toolchain facts")],
    [auth_j],
    [],
    [],
    [],
    [],
    [know_j],
    [],
    [],
    [],
    [exp_j],
    lim_j,
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_context_pack_json(pack).length() == 0, "Valid context pack failed")
  checks = checks + 1

  let bad_pack = @json.parse(
    @facts.canonical_json_string(pack).replace(
      old="\"task\":{\"kind\":\"signature-change\",\"target\":\"def:packages/auth/fn/verify\"}",
      new="\"knowledge_status\":\"ok\",\"task\":{\"description\":\"bad\",\"targets\":[]}",
    ),
  ) catch { err => raise Fact("\{err}") }
  assert_cond(@facts.validate_context_pack_json(bad_pack).length() > 0, "Bad context pack must fail")
  checks = checks + 1
  checks
}

///|
fn test_workspace_and_cold_commit_indexing() -> Int raise StoreError {
  let mut checks = 0
  let td = match host_mkdtemp("mbt-facts-ws-") {
    Some(d) => d
    None => raise IoError("mkdtemp failed")
  }
  defer host_rm_rf(td)
  let repo = td + "/repo"
  let store_dir = td + "/store"
  assert_cond(host_mkdir_p(repo + "/packages/clock"), "mkdir clock")
  assert_cond(host_mkdir_p(repo + "/packages/auth"), "mkdir auth")
  ignore(atomic_write_blob(repo + "/moon.mod", "name = \"demo/ledger\"\nversion = \"0.1.0\"\n"))
  ignore(atomic_write_blob(repo + "/packages/clock/moon.pkg", ""))
  ignore(atomic_write_blob(repo + "/packages/clock/pkg.generated.mbti", "pub fn now_ms() -> Int64\n"))
  ignore(atomic_write_blob(repo + "/packages/clock/clock.mbt", "pub fn now_ms() -> Int64 {\n  100L\n}\n"))
  ignore(atomic_write_blob(repo + "/packages/auth/moon.pkg", "import {\n  \"demo/ledger/packages/clock\",\n}\n"))
  ignore(atomic_write_blob(repo + "/packages/auth/pkg.generated.mbti", "pub fn verify_v1() -> Bool\n"))
  ignore(atomic_write_blob(repo + "/packages/auth/auth.mbt", "pub fn verify_v1() -> Bool {\n  @clock.now_ms() > 0L\n}\n"))

  let git_env = [
    ("GIT_AUTHOR_NAME", "Test"),
    ("GIT_AUTHOR_EMAIL", "test@example.com"),
    ("GIT_COMMITTER_NAME", "Test"),
    ("GIT_COMMITTER_EMAIL", "test@example.com"),
  ]
  let (rc1, _, e1) = run_git_capture(["-C", repo, "init", "-b", "master"], "", git_env)
  assert_cond(rc1 == 0, "git init failed: \{e1}")
  let (rc2, _, e2) = run_git_capture(["-C", repo, "add", "-A"], "", git_env)
  assert_cond(rc2 == 0, "git add failed: \{e2}")
  let (rc3, _, e3) = run_git_capture(["-C", repo, "commit", "-m", "v1"], "", git_env)
  assert_cond(rc3 == 0, "git commit v1 failed: \{e3}")
  let (rc4, sha1, _) = run_git_capture(["-C", repo, "rev-parse", "HEAD"], "", [])
  assert_cond(rc4 == 0 && sha1.length() >= 7, "rev-parse sha1 failed")

  // Commit v2 with renamed symbol so v1 is a cold commit
  ignore(atomic_write_blob(repo + "/packages/auth/pkg.generated.mbti", "pub fn verify_v2() -> Bool\n"))
  ignore(atomic_write_blob(repo + "/packages/auth/auth.mbt", "pub fn verify_v2() -> Bool {\n  @clock.now_ms() > 1L\n}\n"))
  let (rc5, _, _) = run_git_capture(["-C", repo, "add", "-A"], "", git_env)
  assert_cond(rc5 == 0, "git add v2 failed")
  let (rc6, _, _) = run_git_capture(["-C", repo, "commit", "-m", "v2"], "", git_env)
  assert_cond(rc6 == 0, "git commit v2 failed")
  let (rc7, sha2, _) = run_git_capture(["-C", repo, "rev-parse", "HEAD"], "", [])
  assert_cond(rc7 == 0 && sha2 != sha1, "rev-parse sha2 failed")

  // 1. Index live working tree (v2)
  let sum_v2 = index_workspace_cmd(repo, store_dir)
  match sum_v2 {
    Object(m) => {
      assert_cond(json_get_str(m, "revision") == "rev:" + sha2, "Live revision mismatch")
      assert_cond(m.get("packages_indexed") == Some(Json::number(2.0)), "Expected 2 packages")
      assert_cond(m.get("shards_written") == Some(Json::number(2.0)), "Expected 2 new shards for initial v2 index")
    }
    _ => raise Fact("Expected summary object")
  }
  checks = checks + 1

  // 2. Index COLD commit v1 via private-index git read-tree/checkout-index
  // Two-commit structural sharing: packages/clock is unchanged between v1 and v2,
  // so ONLY packages/auth writes a new shard (shards_written == 1, total shards == 3)!
  let sum_v1 = index_workspace_cmd(repo, store_dir, commit=sha1)
  match sum_v1 {
    Object(m) => {
      assert_cond(json_get_str(m, "revision") == "rev:" + sha1, "Cold revision mismatch")
      assert_cond(m.get("packages_indexed") == Some(Json::number(2.0)), "Expected 2 packages for cold v1")
      assert_cond(m.get("shards_written") == Some(Json::number(1.0)), "Expected structural sharing: only 1 new shard for changed auth package")
    }
    _ => raise Fact("Expected cold summary object")
  }
  assert_cond(
    count_suffix_files(store_dir + "/shards", ".json") == 3,
    "Expected 3 total shard files across 2 commits (shared clock + v1 auth + v2 auth)",
  )
  // Verify working tree was NOT mutated by cold commit indexing!
  let live_mbti = host_read_file_string(repo + "/packages/auth/pkg.generated.mbti").unwrap_or("")
  assert_cond(live_mbti.contains("verify_v2"), "Cold commit indexing mutated live working tree!")
  checks = checks + 1

  // 3. Query commands: find, deps, dependents, impact, evidence, and shared manifest shards
  let store = SqliteFactStore::open(store_dir)
  defer store.close()
  let man_v1 = store.lookup_manifest("rev:" + sha1, default_toolchain_digest).unwrap()
  let man_v2 = store.lookup_manifest("rev:" + sha2, default_toolchain_digest).unwrap()
  let (v1_clock_sd, v1_auth_sd) = match man_v1 {
    Object(m) =>
      match m.get("shards") {
        Some(Object(sm)) => (json_get_str(sm, "packages/clock"), json_get_str(sm, "packages/auth"))
        _ => ("", "")
      }
    _ => ("", "")
  }
  let (v2_clock_sd, v2_auth_sd) = match man_v2 {
    Object(m) =>
      match m.get("shards") {
        Some(Object(sm)) => (json_get_str(sm, "packages/clock"), json_get_str(sm, "packages/auth"))
        _ => ("", "")
      }
    _ => ("", "")
  }
  assert_cond(v1_clock_sd.length() > 0 && v1_clock_sd == v2_clock_sd, "Unchanged packages/clock must share identical shard digest across commits")
  assert_cond(v1_auth_sd.length() > 0 && v2_auth_sd.length() > 0 && v1_auth_sd != v2_auth_sd, "Changed packages/auth must produce distinct shard digests")
  let v1_defs = store.find_definitions("rev:" + sha1, name="verify_v1")
  assert_cond(v1_defs.length() == 2, "Expected LogicalDefinition+DefinitionVersion for verify_v1 in cold rev1")
  let v2_defs = store.find_definitions("rev:" + sha2, name="verify_v2")
  assert_cond(v2_defs.length() == 2, "Expected verify_v2 in live rev2")

  let clock_defs = store.find_definitions("rev:" + sha2, name="now_ms", package_filter="packages/clock")
  let mut clock_ver_id = ""
  for d in clock_defs {
    match d {
      Object(dm) =>
        if json_get_str(dm, "entity_type") == "DefinitionVersion" {
          clock_ver_id = json_get_str(dm, "entity_id")
        }
      _ => ()
    }
  }
  assert_cond(clock_ver_id.length() > 0, "Could not find clock DefinitionVersion")
  let dependents = store.traverse_edges("rev:" + sha2, clock_ver_id, "in", rel_types=["CALLS"])
  assert_cond(dependents.length() == 1, "Expected 1 CALLS dependent on clock.now_ms")
  let impact = store.compute_impact("rev:" + sha2, clock_ver_id)
  match impact {
    Object(im) =>
      match im.get("impacted_count") {
        Some(Number(n, ..)) => assert_cond(n >= 1.0, "Expected >=1 impacted entity")
        _ => raise Fact("Missing impacted_count")
      }
    _ => raise Fact("Expected impact object")
  }

  // Record & query evidence
  let lims : Map[String, Json] = Map([])
  lims.set("timeout_s", Json::number(60.0))
  let ev = @facts.build_evidence_record_json(
    "cand:ws-1",
    "cl:sha256:" + repeat_char("d", 64),
    ["def:packages/auth/fn/verify_v2"],
    "tests:auth",
    "spec:sha256:" + repeat_char("e", 64),
    "moon-test",
    default_toolchain_digest,
    lims,
    ["pinned_toolchain"],
    "passed",
    "sha256:" + repeat_char("3", 64),
  ) catch { err => raise Fact("\{err}") }
  let ev_id = store.record_evidence(ev)
  assert_cond(@facts.is_evidence_id(ev_id), "Invalid recorded evidence_id")
  let found_ev = store.query_evidence(candidate="cand:ws-1")
  assert_cond(found_ev.length() == 1, "Expected 1 queried evidence record")
  checks = checks + 1
  checks
}

///|
/// MB2-1 regression test: cross-package CALLS edges must attribute `from_id`
/// to the enclosing definition (`beta`), never defaulting to `pkg_defvers[0]` (`alpha`),
/// must prefer the innermost matching span if nested, and only fall back to
/// `pkg_defvers[0]` when no definition span encloses the call site.
fn test_mb2_1_caller_attribution() -> Int raise StoreError {
  let mut checks = 0
  let td = match host_mkdtemp("mbt-facts-mb2-1-") {
    Some(d) => d
    None => raise IoError("mkdtemp failed")
  }
  defer host_rm_rf(td)
  let repo = td + "/repo"
  let store_dir = td + "/store"
  assert_cond(host_mkdir_p(repo + "/packages/clock"), "mkdir clock")
  assert_cond(host_mkdir_p(repo + "/packages/svc"), "mkdir svc")
  ignore(
    atomic_write_blob(
      repo + "/moon.mod",
      "name = \"demo/attr\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(atomic_write_blob(repo + "/packages/clock/moon.pkg", ""))
  ignore(
    atomic_write_blob(
      repo + "/packages/clock/pkg.generated.mbti",
      "pub fn now_ms() -> Int64\n",
    ),
  )
  ignore(
    atomic_write_blob(
      repo + "/packages/clock/clock.mbt",
      "pub fn now_ms() -> Int64 {\n  100L\n}\n",
    ),
  )
  ignore(
    atomic_write_blob(
      repo + "/packages/svc/moon.pkg",
      "import {\n  \"demo/attr/packages/clock\",\n}\n",
    ),
  )
  ignore(
    atomic_write_blob(
      repo + "/packages/svc/pkg.generated.mbti",
      "pub fn alpha() -> Int\npub fn beta() -> Int64\n",
    ),
  )
  ignore(
    atomic_write_blob(
      repo + "/packages/svc/svc.mbt",
      "pub fn alpha() -> Int {\n  42\n}\n\npub fn beta() -> Int64 {\n  @clock.now_ms()\n}\n",
    ),
  )

  let _ = index_workspace_cmd(repo, store_dir)
  let rev = "rev:0000000000000000000000000000000000000000"
  let store = SqliteFactStore::open(store_dir)
  defer store.close()

  let mut alpha_ver_id = ""
  for d in store.find_definitions(rev, name="alpha", package_filter="packages/svc") {
    match d {
      Object(dm) =>
        if json_get_str(dm, "entity_type") == "DefinitionVersion" {
          alpha_ver_id = json_get_str(dm, "entity_id")
        }
      _ => ()
    }
  }
  let mut beta_ver_id = ""
  for d in store.find_definitions(rev, name="beta", package_filter="packages/svc") {
    match d {
      Object(dm) =>
        if json_get_str(dm, "entity_type") == "DefinitionVersion" {
          beta_ver_id = json_get_str(dm, "entity_id")
        }
      _ => ()
    }
  }
  let mut clock_ver_id = ""
  for d in store.find_definitions(rev, name="now_ms", package_filter="packages/clock") {
    match d {
      Object(dm) =>
        if json_get_str(dm, "entity_type") == "DefinitionVersion" {
          clock_ver_id = json_get_str(dm, "entity_id")
        }
      _ => ()
    }
  }
  assert_cond(
    alpha_ver_id.length() > 0 &&
      beta_ver_id.length() > 0 &&
      clock_ver_id.length() > 0 &&
      alpha_ver_id != beta_ver_id,
    "MB2-1: expected distinct DefinitionVersions for alpha, beta, and clock.now_ms",
  )

  let in_calls = store.traverse_edges(
    rev,
    clock_ver_id,
    "in",
    rel_types=["CALLS"],
  )
  assert_cond(
    in_calls.length() == 1,
    "MB2-1: expected exactly 1 CALLS edge into clock.now_ms, got \{in_calls.length()}",
  )
  let from_id = match in_calls[0] {
    Object(em) => json_get_str(em, "from_id")
    _ => ""
  }
  assert_cond(
    from_id == beta_ver_id,
    "MB2-1: expected CALLS edge from_id=\{beta_ver_id} (beta), got \{from_id}",
  )
  assert_cond(
    from_id != alpha_ver_id,
    "MB2-1: CALLS edge from_id must NOT be misattributed to alpha (\{alpha_ver_id})",
  )
  let alpha_out = store.traverse_edges(
    rev,
    alpha_ver_id,
    "out",
    rel_types=["CALLS"],
  )
  assert_cond(
    alpha_out.length() == 0,
    "MB2-1: alpha makes no calls and must have 0 outgoing CALLS edges",
  )
  let beta_out = store.traverse_edges(
    rev,
    beta_ver_id,
    "out",
    rel_types=["CALLS"],
  )
  assert_cond(
    beta_out.length() == 1,
    "MB2-1: beta must have exactly 1 outgoing CALLS edge",
  )
  checks = checks + 1

  // Direct unit checks on resolve_enclosing_defver: nested span preference + fallback-only
  let nested_spans : Array[DefSpanEntry] = [
    {
      ver_id: "ver:pkg:unlocated",
      file_path: "packages/svc/svc.mbt",
      start_line: 0,
      end_line: 0,
      found_in_source: false,
    },
    {
      ver_id: "ver:pkg:outer",
      file_path: "packages/svc/svc.mbt",
      start_line: 10,
      end_line: 40,
      found_in_source: true,
    },
    {
      ver_id: "ver:pkg:inner",
      file_path: "packages/svc/svc.mbt",
      start_line: 20,
      end_line: 25,
      found_in_source: true,
    },
  ]
  assert_cond(
    resolve_enclosing_defver(
      nested_spans,
      "ver:pkg:fallback",
      "packages/svc/svc.mbt",
      22,
    ) ==
      "ver:pkg:inner",
    "MB2-1: nested call must prefer innermost enclosing definition span",
  )
  assert_cond(
    resolve_enclosing_defver(
      nested_spans,
      "ver:pkg:fallback",
      "packages/svc/svc.mbt",
      15,
    ) ==
      "ver:pkg:outer",
    "MB2-1: outer-only call must resolve to outer enclosing definition span",
  )
  assert_cond(
    resolve_enclosing_defver(
      nested_spans,
      "ver:pkg:fallback",
      "packages/svc/svc.mbt",
      0,
    ) ==
      "ver:pkg:fallback",
    "MB2-1: unlocated fallback span must not claim line 0; unmatched call falls back to pkg_defvers[0]",
  )
  assert_cond(
    resolve_enclosing_defver(
      nested_spans,
      "ver:pkg:fallback",
      "packages/svc/other.mbt",
      22,
    ) ==
      "ver:pkg:fallback",
    "MB2-1: call in different file with no matching span falls back to pkg_defvers[0]",
  )
  checks = checks + 1
  checks
}

///|
fn run_all_self_tests() -> Unit raise StoreError {
  let mut core_checks = 0
  {
    let td = match host_mkdtemp("mbt-facts-test-") {
      Some(d) => d
      None => raise IoError("mkdtemp failed")
    }
    defer host_rm_rf(td)
    let store_dir = td + "/objstore"
    let store = SqliteFactStore::open(store_dir)
    defer store.close()
    // 1. Structural sharing across 3 packages
    let s_clock = make_test_pkg_shard(test_rev1, "clock", "a")
    let s_auth = make_test_pkg_shard(test_rev1, "auth", "b", extra_edge_to="ver:clock:run:aaaaaaaa")
    let s_api = make_test_pkg_shard(test_rev1, "api", "c", extra_edge_to="ver:auth:run:bbbbbbbb")

    let (d_clock, w_clock) = store.write_shard(s_clock, now_unix_s=1000L)
    let (d_auth, w_auth) = store.write_shard(s_auth, now_unix_s=1000L)
    let (d_api, w_api) = store.write_shard(s_api, now_unix_s=1000L)
    assert_cond(w_clock && w_auth && w_api, "Initial 3 shard writes must return wrote_new=true")

    let man1 = store.publish_manifest(
      test_rev1,
      test_tc1,
      [("clock", d_clock), ("auth", d_auth), ("api", d_api)],
      hmac_key=test_hmac_key,
      key_id="ci-pub-1",
      now_unix_s=1000L,
    )
    let man1_dig = match man1 { Object(m) => json_get_str(m, "manifest_digest"); _ => "" }
    assert_cond(host_is_file(store_dir + "/index.sqlite"), "index.sqlite missing")
    assert_cond(count_suffix_files(store_dir + "/shards", ".json") == 3, "Expected 3 shards")
    assert_cond(count_suffix_files(store_dir + "/manifests", ".json") == 1, "Expected 1 manifest")
    core_checks = core_checks + 1

    let looked = store.lookup_manifest(test_rev1, test_tc1, hmac_key=test_hmac_key)
    match looked {
      Some(Object(lm)) => assert_cond(json_get_str(lm, "manifest_digest") == man1_dig, "lookup digest mismatch")
      _ => raise Fact("lookup_manifest returned None")
    }

    // Edit ONLY 'api': freshly built rev2 'clock' shard shares exact digest with rev1 (zero new writes)!
    let s_api_v2 = make_test_pkg_shard(test_rev2, "api", "d", extra_edge_to="ver:auth:run:bbbbbbbb")
    let (d_api_v2, w_api_v2) = store.write_shard(s_api_v2, now_unix_s=1010L)
    assert_cond(w_api_v2, "New api shard must write")
    let s_clock_rev2 = make_test_pkg_shard(test_rev2, "clock", "a")
    let (d_clock_again, w_clock_again) = store.write_shard(s_clock_rev2, now_unix_s=1010L)
    assert_cond(d_clock_again == d_clock && !w_clock_again, "Untouched rev2 clock shard must share rev1 shard digest without new writes")

    // Distinct provenance assertions on the SAME (revision, entity_id) must BOTH be stored in SQLite (Gap 78)
    let st_dual = store.prepare_checked(
      "INSERT OR IGNORE INTO entities(revision, entity_id, entity_type, package, provenance, properties_json) VALUES (?, 'def:clock/fn/run', 'LogicalDefinition', 'clock', 'parser_extracted', '{}')",
    )
    ignore(sql_bind_text(st_dual, 1, test_rev1))
    store.step_done(st_dual)
    let st_cnt = store.prepare_checked(
      "SELECT COUNT(*) FROM entities WHERE revision = ? AND entity_id = 'def:clock/fn/run'",
    )
    ignore(sql_bind_text(st_cnt, 1, test_rev1))
    let rc_cnt = sql_step(st_cnt)
    let dual_cnt = if rc_cnt == 100 { sql_col_int64(st_cnt, 0) } else { 0L }
    sql_finalize(st_cnt)
    assert_cond(dual_cnt == 2L, "Expected 2 distinct provenance rows for (rev1, def:clock/fn/run), got \{dual_cnt}")

    let man2 = store.publish_manifest(
      test_rev2,
      test_tc1,
      [("clock", d_clock), ("auth", d_auth), ("api", d_api_v2)],
      parent_revision=test_rev1,
      hmac_key=test_hmac_key,
      key_id="ci-pub-1",
      now_unix_s=1010L,
    )
    let man2_dig = match man2 { Object(m) => json_get_str(m, "manifest_digest"); _ => "" }
    assert_cond(count_suffix_files(store_dir + "/shards", ".json") == 4, "Expected 4 shards after 1-pkg edit")
    assert_cond(count_suffix_files(store_dir + "/manifests", ".json") == 2, "Expected 2 manifests")
    core_checks = core_checks + 1

    // 2. Non-merged provenance preserved in queries
    let edges = store.traverse_edges(test_rev1, "ver:auth:run:bbbbbbbb", "out", rel_types=["CALLS"])
    let provs : Array[String] = []
    for e in edges {
      match e { Object(em) => provs.push(json_get_str(em, "provenance")); _ => () }
    }
    provs.sort_by(@facts.lex_compare)
    assert_cond(
      provs.length() == 2 && provs[0] == "compiler_resolved" && provs[1] == "llm_inferred",
      "Expected distinct provenances compiler_resolved + llm_inferred",
    )
    let comp_only = store.traverse_edges(
      test_rev1,
      "ver:auth:run:bbbbbbbb",
      "out",
      rel_types=["CALLS"],
      provenance_filter=["compiler_resolved"],
    )
    assert_cond(comp_only.length() == 1, "Expected 1 compiler_resolved edge")
    core_checks = core_checks + 1

    // 3. Candidate Overlays + Clean Expiry & GC
    let cand_shard = make_test_pkg_shard(test_rev2, "auth", "e", extra_edge_to="ver:clock:run:aaaaaaaa")
    let ov = store.create_candidate_overlay(
      "cand:abandoned-42",
      man2_dig,
      [("auth", cand_shard)],
      ttl_s=60L,
      now_unix_s=2000L,
    )
    let ov_auth_dig = match ov {
      Object(om) =>
        match om.get("shards") {
          Some(Object(sm)) => json_get_str(sm, "auth")
          _ => ""
        }
      _ => ""
    }
    assert_cond(ov_auth_dig != d_auth && ov_auth_dig.length() > 0, "Overlay auth shard must differ from base")
    assert_cond(count_suffix_files(store_dir + "/shards", ".json") == 5, "Expected 5 shards with active overlay")

    let eff = store.resolve_candidate_overlay("cand:abandoned-42", now_unix_s=2030L)
    assert_cond(eff.get("auth") == Some(ov_auth_dig), "Active overlay resolution mismatch")
    assert_cond(eff.get("clock") == Some(d_clock), "Overlay should inherit base clock shard")

    let mut exp_failed = false
    try {
      let _ = store.resolve_candidate_overlay("cand:abandoned-42", now_unix_s=2100L)
    } catch {
      _ => exp_failed = true
    }
    assert_cond(exp_failed, "Expired overlay should fail resolution")

    let (exp_cnt, gc_cnt) = store.expire_and_gc_overlays(now_unix_s=2100L)
    assert_cond(exp_cnt == 1 && gc_cnt == 1, "Expected 1 expired overlay and 1 GC shard")
    assert_cond(count_suffix_files(store_dir + "/shards", ".json") == 4, "Expected 4 shards after GC")
    assert_cond(!host_is_dir(store_dir + "/overlays/cand_abandoned-42"), "Overlay dir should be removed")
    core_checks = core_checks + 1

    // 4. Strict Ingestion Rejections (7 checks)
    let bad_xrev = @json.parse(
      @facts.canonical_json_string(s_auth).replace(
        old="\"to_revision\":\"\{test_rev1}\"",
        new="\"to_revision\":\"\{test_rev2}\"",
      ),
    ) catch { err => raise Fact("\{err}") }
    let mut rej = false
    try { let _ = store.write_shard(bad_xrev) } catch { _ => rej = true }
    assert_cond(rej, "Cross-revision edge should fail")
    core_checks = core_checks + 1

    let bad_proves = @json.parse(
      @facts.canonical_json_string(s_auth).replace(old="\"rel_type\":\"CALLS\"", new="\"rel_type\":\"proves\""),
    ) catch { err => raise Fact("\{err}") }
    rej = false
    try { let _ = store.write_shard(bad_proves) } catch { _ => rej = true }
    assert_cond(rej, "Unqualified proves edge should fail")
    core_checks = core_checks + 1

    let bad_merged = @json.parse(
      @facts.canonical_json_string(s_auth).replace(
        old="\"provenance\":\"llm_inferred\"",
        new="\"provenance\":\"compiler_resolved+llm_inferred\"",
      ),
    ) catch { err => raise Fact("\{err}") }
    rej = false
    try { let _ = store.write_shard(bad_merged) } catch { _ => rej = true }
    assert_cond(rej, "Merged provenance should fail")
    core_checks = core_checks + 1

    let bad_conf = @json.parse(
      @facts.canonical_json_string(s_auth).replace(
        old="\"edge_id\":\"edge:auth:ver\"",
        new="\"confidence\":0.99,\"edge_id\":\"edge:auth:ver\"",
      ),
    ) catch { err => raise Fact("\{err}") }
    rej = false
    try { let _ = store.write_shard(bad_conf) } catch { _ => rej = true }
    assert_cond(rej, "Confidence score should fail")
    core_checks = core_checks + 1

    let tampered = @json.parse(
      @facts.canonical_json_string(man1).replace(
        old=d_clock,
        new="sha256:" + repeat_char("0", 64),
      ),
    ) catch { err => raise Fact("\{err}") }
    rej = false
    try {
      let _ = @facts.verify_manifest_json_integrity(tampered, secret_key=test_hmac_key)
    } catch {
      _ => rej = true
    }
    assert_cond(rej, "Tampered manifest digest should fail")
    core_checks = core_checks + 1

    rej = false
    try {
      let _ = @facts.verify_manifest_json_integrity(man1, secret_key="wrong-key")
    } catch {
      _ => rej = true
    }
    assert_cond(rej, "Wrong HMAC key should fail")
    core_checks = core_checks + 1

    let bad_v2 = @json.parse(
      @facts.canonical_json_string(s_clock).replace(
        old="\"schema\":\"moonbit-source-facts/1\"",
        new="\"schema\":\"moonbit-source-facts/2\"",
      ),
    ) catch { err => raise Fact("\{err}") }
    rej = false
    try { let _ = store.write_shard(bad_v2) } catch { _ => rej = true }
    assert_cond(rej, "Forward-incompatible v2 shard should fail")
    core_checks = core_checks + 1
  }

  let mp_checks = test_multiprocess_and_crash_recovery()
  let codec_checks = test_c08_codecs()
  let ws_checks = test_workspace_and_cold_commit_indexing()
  let mb2_1_checks = test_mb2_1_caller_attribution()
  let ga_checks = test_sqlite_graph_adapter()
  let d1_d5_checks = test_storage_prereqs_d1_d5()
  println(
    "ALL FACT OBJECT STORE TESTS PASSED: core=\{core_checks}, multiprocess_and_crash=\{mp_checks}, schema_codecs_c08=\{codec_checks}, workspace_cold_and_queries=\{ws_checks}, mb2_1_caller_attribution=\{mb2_1_checks}, sqlite_graph_adapter=\{ga_checks}, storage_prereqs_d1_d5=\{d1_d5_checks}",
  )
}

///|
fn test_sqlite_graph_adapter() -> Int raise StoreError {
  let tmp = match host_mkdtemp("mbt-facts-ga-") {
    Some(p) => p
    None => raise IoError("Failed to create temp dir for graph adapter self-test")
  }
  defer host_rm_rf(tmp)
  let store_dir = tmp + "/store"
  let store = SqliteFactStore::open(store_dir)
  defer store.close()
  let mut checks = 0

  // 1. Valid OGS 1.1.0 ontology storage
  let valid_ogs =
    "{\"schema\":\"https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json\",\"version\":\"1.1.0\",\"id\":\"moonbit-agentic-ogs\",\"nodes\":{\"def\":{\"label\":\"DefinitionVersion\"},\"doc\":{\"label\":\"Document\"}},\"relationships\":{\"calls\":{\"type\":\"CALLS\",\"from\":{\"node\":\"def\"},\"to\":{\"node\":\"def\"}},\"describes\":{\"type\":\"DESCRIBES\",\"from\":{\"node\":\"doc\"},\"to\":{\"node\":\"def\"}}}}"
  let ogs_dig = store_ogs_ontology(
    store.db,
    "moonbit-agentic-ogs",
    "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json",
    "1.1.0",
    valid_ogs,
    "",
  )
  assert_cond(ogs_dig.has_prefix("sha256:") && ogs_dig.length() == 71, "OGS digest format mismatch")
  checks = checks + 1

  // 2. Reject OGS ontology containing unqualified PROVES relationship
  let bad_ogs =
    "{\"schema\":\"https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json\",\"version\":\"1.1.0\",\"id\":\"bad-ogs\",\"nodes\":{\"a\":{}},\"relationships\":{\"r\":{\"type\":\"PROVES\",\"from\":{\"node\":\"a\"},\"to\":{\"node\":\"a\"}}}}"
  let mut rej = false
  try {
    let _ = store_ogs_ontology(
      store.db,
      "bad-ogs",
      "https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json",
      "1.1.0",
      bad_ogs,
      "",
    )
  } catch {
    _ => rej = true
  }
  assert_cond(rej, "store_ogs_ontology must reject unqualified PROVES relationship")
  checks = checks + 1

  // 3. Upsert nodes & cyclic graph edges with distinct non-merged provenances, plus reject PROVES
  let rev = test_rev1
  upsert_ogs_node(store.db, rev, "def:auth/fn/login", "DefinitionVersion", "compiler_resolved", "{\"pkg\":\"auth\"}")
  upsert_ogs_node(store.db, rev, "def:auth/fn/verify", "DefinitionVersion", "compiler_resolved", "{\"pkg\":\"auth\"}")
  upsert_ogs_node(store.db, rev, "def:clock/fn/now", "DefinitionVersion", "compiler_resolved", "{\"pkg\":\"clock\"}")
  upsert_ogs_node(store.db, rev, "doc:arch#auth", "Document", "parser_extracted", "{\"path\":\"docs/arch.md\"}")

  upsert_ogs_edge(store.db, rev, "def:auth/fn/login", "CALLS", "def:auth/fn/verify", "compiler_resolved", "{}")
  upsert_ogs_edge(store.db, rev, "def:auth/fn/login", "CALLS", "def:auth/fn/verify", "llm_inferred", "{\"note\":\"hypothesized\"}")
  upsert_ogs_edge(store.db, rev, "def:auth/fn/verify", "CALLS", "def:clock/fn/now", "compiler_resolved", "{}")
  // Cycle edge back to login to prove CTE cycle prevention terminates cleanly!
  upsert_ogs_edge(store.db, rev, "def:clock/fn/now", "DEPENDS_ON", "def:auth/fn/login", "compiler_resolved", "{}")
  upsert_ogs_edge(store.db, rev, "doc:arch#auth", "DESCRIBES", "def:auth/fn/login", "parser_extracted", "{}")

  rej = false
  try {
    upsert_ogs_edge(store.db, rev, "def:auth/fn/login", "PROVES", "def:auth/fn/verify", "formal_evidence", "{}")
  } catch {
    _ => rej = true
  }
  assert_cond(rej, "upsert_ogs_edge must reject PROVES edge")
  // Also prove SQLite CHECK constraint itself rejects raw SQL PROVES insert
  let raw_rc = sql_exec(
    store.db,
    "INSERT INTO ogs_graph_edges(revision, from_id, rel_type, to_id, provenance, props_json) VALUES ('" +
    rev +
    "', 'def:auth/fn/login', 'proves', 'def:auth/fn/verify', 'formal_evidence', '{}');",
  )
  assert_cond(raw_rc != 0, "SQLite CHECK constraint must reject raw lowercase proves insert")
  checks = checks + 1

  // 4. WITH RECURSIVE graph traversal with cycle prevention & non-merged provenance
  let all_hits = graph_traverse_cte(store.db, rev, "def:auth/fn/login", 5, None)
  let mut saw_verify_comp = false
  let mut saw_verify_llm = false
  let mut saw_now_hop2 = false
  for h in all_hits {
    if h.entity_id == "def:auth/fn/verify" && h.hop == 1 && h.provenance == "compiler_resolved" {
      saw_verify_comp = true
    }
    if h.entity_id == "def:auth/fn/verify" && h.hop == 1 && h.provenance == "llm_inferred" {
      saw_verify_llm = true
    }
    if h.entity_id == "def:clock/fn/now" && h.hop == 2 {
      saw_now_hop2 = true
    }
    assert_cond(h.entity_id != "def:auth/fn/login", "Cycle prevention must prevent revisiting start node")
  }
  assert_cond(saw_verify_comp && saw_verify_llm && saw_now_hop2, "CTE traversal must preserve distinct provenance & reach hop 2")
  let calls_only = graph_traverse_cte(store.db, rev, "def:auth/fn/login", 5, Some("CALLS"))
  for h in calls_only {
    assert_cond(h.via_rel == "CALLS", "rel_filter='CALLS' must filter edge types")
  }
  checks = checks + 1

  // 5. Cypher-subset pattern matching via indexed SQLite joins
  let pat_calls = graph_match_pattern(
    store.db,
    rev,
    Some("DefinitionVersion"),
    Some("CALLS"),
    Some("DefinitionVersion"),
  )
  assert_cond(pat_calls.length() == 3, "Expected 3 CALLS pattern matches (including separate provenance row)")
  let pat_desc = graph_match_pattern(store.db, rev, Some("Document"), Some("DESCRIBES"), Some("DefinitionVersion"))
  assert_cond(pat_desc.length() == 1 && pat_desc[0].src_id == "doc:arch#auth", "Expected 1 Document-DESCRIBES-DefinitionVersion match")
  checks = checks + 1

  // 6. project_ogs_graph from fact-store entities/edges table
  let s_clock = make_test_pkg_shard(rev, "clock", "a")
  let s_auth = make_test_pkg_shard(rev, "auth", "b", extra_edge_to="ver:clock:run:aaaaaaaa")
  let (d_clock, _) = store.write_shard(s_clock)
  let (d_auth, _) = store.write_shard(s_auth)
  let _ = store.publish_manifest(rev, test_tc1, [("clock", d_clock), ("auth", d_auth)])
  let (proj_n, proj_e) = project_ogs_graph(store.db, rev)
  assert_cond(proj_n >= 4 && proj_e >= 2, "project_ogs_graph must project entities and edges from fact store")
  checks = checks + 1

  // 7. Knowledge graph snapshot storage, WITH RECURSIVE query, DESCRIBES separation, and PROVES rejection
  let kg_nodes : Array[KgNodeInput] = [
    { node_id: "doc:arch", kind: "Document", title: "Architecture Spec", provenance: "doc_extracted", body_json: "{\"path\":\"docs/arch.md\"}" },
    { node_id: "concept:auth_flow", kind: "Concept", title: "Auth Token Flow", provenance: "parser_extracted", body_json: "{\"section\":\"Auth\"}" },
    { node_id: "concept:clock_skew", kind: "Concept", title: "Clock Skew Policy", provenance: "llm_inferred", body_json: "{\"note\":\"related\"}" },
  ]
  let kg_edges : Array[KgEdgeInput] = [
    { src_id: "doc:arch", rel: "CONTAINS_CONCEPT", dst_id: "concept:auth_flow", provenance: "doc_extracted", props_json: "{}" },
    { src_id: "concept:auth_flow", rel: "DESCRIBES", dst_id: "def:auth/fn/login", provenance: "parser_extracted", props_json: "{\"mention\":\"login\"}" },
    { src_id: "concept:auth_flow", rel: "RELATES_TO", dst_id: "concept:clock_skew", provenance: "llm_inferred", props_json: "{}" },
  ]
  let (kn_n, kn_e) = store_knowledge_graph(
    store.db,
    "kg-snap-1",
    rev,
    "man:sha256:" + repeat_char("a", 64),
    "",
    kg_nodes,
    kg_edges,
  )
  assert_cond(kn_n == 3 && kn_e == 3, "Expected 3 knowledge nodes and 3 knowledge edges stored")

  let kg_res = query_knowledge_graph(store.db, "kg-snap-1", "def:auth/fn/login", 2)
  assert_cond(kg_res.describes_links.length() == 1, "Expected 1 DESCRIBES link for def:auth/fn/login")
  assert_cond(kg_res.describes_links[0].provenance == "parser_extracted", "DESCRIBES provenance must stay parser_extracted")
  assert_cond(kg_res.nodes.length() == 3, "2-hop KG query should reach auth_flow, doc:arch, and clock_skew")
  for e in kg_res.describes_links {
    assert_cond(e.provenance != "compiler_resolved", "Knowledge graph DESCRIBES must stay strictly separate from compiler_resolved")
  }
  checks = checks + 1

  // Reject PROVES edge in knowledge graph
  rej = false
  try {
    let _ = store_knowledge_graph(
      store.db,
      "kg-snap-bad",
      rev,
      "man:sha256:" + repeat_char("a", 64),
      "",
      kg_nodes,
      [{ src_id: "concept:auth_flow", rel: "PROVES", dst_id: "def:auth/fn/login", provenance: "llm_inferred", props_json: "{}" }],
    )
  } catch {
    _ => rej = true
  }
  assert_cond(rej, "store_knowledge_graph must reject PROVES edge")
  checks = checks + 1

  // 8. Verify CLI subcommands end-to-end
  let ogs_file = tmp + "/ogs.json"
  assert_cond(host_atomic_write_string(ogs_file, valid_ogs), "Write ogs.json failed")
  assert_cond(
    run_cli(["facts-cli", "graph-ingest-ogs", "--store", store_dir, "--ogs", ogs_file, "--revision", rev]) == 0,
    "CLI graph-ingest-ogs failed",
  )
  assert_cond(
    run_cli(["facts-cli", "graph-traverse", "--store", store_dir, "--revision", rev, "--start-id", "ver:auth:run:bbbbbbbb", "--max-hops", "3"]) == 0,
    "CLI graph-traverse failed",
  )
  assert_cond(
    run_cli(["facts-cli", "graph-match", "--store", store_dir, "--revision", rev, "--rel", "CALLS"]) == 0,
    "CLI graph-match failed",
  )
  let kg_file = tmp + "/kg.json"
  let kg_json =
    "{\"snapshot_id\":\"kg-cli-1\",\"revision\":\"" +
    rev +
    "\",\"manifest_digest\":\"man:sha256:" +
    repeat_char("b", 64) +
    "\",\"nodes\":[{\"node_id\":\"concept:c1\",\"kind\":\"Concept\",\"title\":\"C1\",\"provenance\":\"parser_extracted\",\"body_json\":\"{}\"}],\"edges\":[{\"src_id\":\"concept:c1\",\"rel\":\"DESCRIBES\",\"dst_id\":\"def:auth/fn/login\",\"provenance\":\"parser_extracted\",\"props_json\":\"{}\"}]}"
  assert_cond(host_atomic_write_string(kg_file, kg_json), "Write kg.json failed")
  assert_cond(
    run_cli(["facts-cli", "graph-kg-store", "--store", store_dir, "--input", kg_file]) == 0,
    "CLI graph-kg-store failed",
  )
  assert_cond(
    run_cli(["facts-cli", "graph-kg-query", "--store", store_dir, "--snapshot-id", "kg-cli-1", "--target", "def:auth/fn/login", "--max-hops", "2"]) == 0,
    "CLI graph-kg-query failed",
  )
  checks = checks + 1

  checks
}

///|
/// End-to-end verification of SQLite storage prerequisites D1-D5:
///   D1: Append-only `op_log` + UPDATE/DELETE trigger aborts
///   D2: `logical_id_counters`, `logical_id_entries`, `logical_id_renames`
///   D3: `candidate_overlays` plan/ops/read_set/candidate_json/cancel + `evidence_cache`
///   D4: `evidence_records` HMAC columns + append-only `evidence_events`
///   D5: Auto-materialized OGS 1.1.0 projection during `publish_manifest` + legacy DB migration
fn test_storage_prereqs_d1_d5() -> Int raise StoreError {
  let tmp = match host_mkdtemp("mbt-facts-d1d5-") {
    Some(p) => p
    None => raise IoError("Failed to create temp dir for D1-D5 self-test")
  }
  defer host_rm_rf(tmp)
  let store_dir = tmp + "/store"
  let store = SqliteFactStore::open(store_dir)
  defer store.close()
  let mut checks = 0

  // D1: Append-only op_log
  let seq1 = store.append_op_log(
    test_rev1,
    "Rename",
    "{\"old_name\":\"verify\",\"new_name\":\"verify_token\"}",
    candidate_id="cand:d1-1",
    op_index=0,
    created_at_unix_s=5000L,
  )
  let seq2 = store.append_op_log(
    test_rev2,
    "ReplaceBody",
    "{\"target\":\"def:auth/fn/verify_token#1\"}",
    op_index=1,
    created_at_unix_s=5010L,
  )
  assert_cond(seq1 == 1L && seq2 == 2L, "Expected op_log seq 1 then 2, got \{seq1}, \{seq2}")
  let all_ops = store.list_op_log()
  assert_cond(
    all_ops.length() == 2 &&
      all_ops[0].seq == 1L &&
      all_ops[0].commit_rev == test_rev1 &&
      all_ops[0].candidate_id == Some("cand:d1-1") &&
      all_ops[0].op_index == 0 &&
      all_ops[0].op_kind == "Rename" &&
      all_ops[0].op_json == "{\"old_name\":\"verify\",\"new_name\":\"verify_token\"}" &&
      all_ops[0].created_at_unix_s == 5000L &&
      all_ops[1].seq == 2L &&
      all_ops[1].candidate_id is None &&
      all_ops[1].op_index == 1 &&
      all_ops[1].op_kind == "ReplaceBody",
    "op_log list round-trip mismatch",
  )
  let rev1_ops = store.list_op_log(commit_rev=test_rev1)
  assert_cond(rev1_ops.length() == 1 && rev1_ops[0].seq == 1L, "op_log commit_rev filter mismatch")
  let after1_ops = store.list_op_log(since_seq=1L)
  assert_cond(after1_ops.length() == 1 && after1_ops[0].seq == 2L, "op_log since_seq filter mismatch")
  let rev2_after1 = store.list_op_log(commit_rev=test_rev2, since_seq=1L)
  assert_cond(rev2_after1.length() == 1 && rev2_after1[0].seq == 2L, "op_log rev+since filter mismatch")

  let rc_op_upd = sql_exec(store.db, "UPDATE op_log SET op_kind = 'Tampered' WHERE seq = 1;")
  let msg_op_upd = sql_errmsg(store.db)
  assert_cond(
    rc_op_upd != 0 && msg_op_upd.contains("op_log is append-only: UPDATE forbidden"),
    "op_log UPDATE must abort via trigger, got rc=\{rc_op_upd} msg=\{msg_op_upd}",
  )
  let rc_op_del = sql_exec(store.db, "DELETE FROM op_log WHERE seq = 1;")
  let msg_op_del = sql_errmsg(store.db)
  assert_cond(
    rc_op_del != 0 && msg_op_del.contains("op_log is append-only: DELETE forbidden"),
    "op_log DELETE must abort via trigger, got rc=\{rc_op_del} msg=\{msg_op_del}",
  )
  checks = checks + 1

  // D2: Logical ID registry counters, entries, and landed rename map
  assert_cond(store.get_logical_id_counter("global") == 1L, "Default logical_id counter must be 1")
  let a1 = store.allocate_logical_id_seq("global")
  let a2 = store.allocate_logical_id_seq("global")
  assert_cond(a1 == 1L && a2 == 2L && store.get_logical_id_counter("global") == 3L, "allocate_logical_id_seq mismatch")
  store.set_logical_id_counter("global", 17L)
  let a17 = store.allocate_logical_id_seq("global")
  assert_cond(a17 == 17L && store.get_logical_id_counter("global") == 18L, "set_logical_id_counter mismatch")
  let rc_bad_seq = sql_exec(
    store.db,
    "INSERT INTO logical_id_counters(scope_key, next_seq) VALUES ('invalid', 0);",
  )
  assert_cond(rc_bad_seq != 0, "logical_id_counters CHECK (next_seq >= 1) must reject 0")

  let bd = "body:sha256:" + repeat_char("1", 64)
  let ifd = "if:sha256:" + repeat_char("2", 64)
  let lid1 = "def:packages/auth/fn/normalize_subject#17"
  store.upsert_logical_id_entry({
    logical_id: lid1,
    pkg: "packages/auth",
    kind: "fn",
    current_name: "normalize_subject",
    symbol_key: "fn:normalize_subject",
    body_digest: Some(bd),
    interface_digest: Some(ifd),
    updated_rev: Some(test_rev1),
  })
  match store.get_logical_id_entry(lid1) {
    Some(e) =>
      assert_cond(
        e.pkg == "packages/auth" &&
          e.kind == "fn" &&
          e.current_name == "normalize_subject" &&
          e.symbol_key == "fn:normalize_subject" &&
          e.body_digest == Some(bd) &&
          e.interface_digest == Some(ifd) &&
          e.updated_rev == Some(test_rev1),
        "get_logical_id_entry field mismatch",
      )
    None => raise Fact("Expected logical_id_entry to exist")
  }
  match store.find_logical_id_by_symbol("packages/auth", "fn:normalize_subject") {
    Some(e) => assert_cond(e.logical_id == lid1, "find_logical_id_by_symbol mismatch")
    None => raise Fact("Expected find_logical_id_by_symbol hit")
  }
  assert_cond(
    store.list_logical_id_entries(pkg="packages/auth").length() == 1 &&
      store.list_logical_id_entries().length() == 1,
    "list_logical_id_entries mismatch",
  )

  store.record_logical_id_rename({
    commit_rev: test_rev2,
    op_index: 0,
    logical_id: lid1,
    pkg: "packages/auth",
    old_name: "normalize_subject",
    new_name: "canonicalize_subject",
    created_at_unix_s: 5020L,
  })
  // Idempotent duplicate insert on (commit_rev, op_index)
  store.record_logical_id_rename({
    commit_rev: test_rev2,
    op_index: 0,
    logical_id: lid1,
    pkg: "packages/auth",
    old_name: "normalize_subject",
    new_name: "canonicalize_subject",
    created_at_unix_s: 5020L,
  })
  let ren_all = store.list_logical_id_renames()
  let ren_by_lid = store.list_logical_id_renames(logical_id=lid1)
  let ren_by_rev = store.list_logical_id_renames(commit_rev=test_rev2)
  let ren_both = store.list_logical_id_renames(logical_id=lid1, commit_rev=test_rev2)
  assert_cond(
    ren_all.length() == 1 &&
      ren_by_lid.length() == 1 &&
      ren_by_rev.length() == 1 &&
      ren_both.length() == 1 &&
      ren_all[0].commit_rev == test_rev2 &&
      ren_all[0].op_index == 0 &&
      ren_all[0].logical_id == lid1 &&
      ren_all[0].pkg == "packages/auth" &&
      ren_all[0].old_name == "normalize_subject" &&
      ren_all[0].new_name == "canonicalize_subject" &&
      ren_all[0].created_at_unix_s == 5020L,
    "logical_id_renames round-trip mismatch",
  )
  checks = checks + 1

  // D5 (fresh publish): publish_manifest MUST auto-materialize OGS 1.1.0 projection
  // WITHOUT calling graph-ingest-ogs or project_ogs_graph!
  let s_clock = make_test_pkg_shard(test_rev1, "clock", "a")
  let s_auth = make_test_pkg_shard(
    test_rev1,
    "auth",
    "b",
    extra_edge_to="ver:clock:run:aaaaaaaa",
  )
  let (d_clock, _) = store.write_shard(s_clock, now_unix_s=6000L)
  let (d_auth, _) = store.write_shard(s_auth, now_unix_s=6000L)
  let man1 = store.publish_manifest(
    test_rev1,
    test_tc1,
    [("clock", d_clock), ("auth", d_auth)],
    now_unix_s=6000L,
  )
  let man1_dig = match man1 {
    Object(m) => json_get_str(m, "manifest_digest")
    _ => ""
  }

  let st_on = store.prepare_checked(
    "SELECT COUNT(*) FROM ogs_graph_nodes WHERE revision = ?",
  )
  ignore(sql_bind_text(st_on, 1, test_rev1))
  let ogs_node_cnt = if sql_step(st_on) == 100 { sql_col_int64(st_on, 0) } else { 0L }
  sql_finalize(st_on)

  let st_oe = store.prepare_checked(
    "SELECT COUNT(*) FROM ogs_graph_edges WHERE revision = ?",
  )
  ignore(sql_bind_text(st_oe, 1, test_rev1))
  let ogs_edge_cnt = if sql_step(st_oe) == 100 { sql_col_int64(st_oe, 0) } else { 0L }
  sql_finalize(st_oe)
  assert_cond(
    ogs_node_cnt >= 4L && ogs_edge_cnt >= 4L,
    "D5: publish_manifest must auto-materialize ogs_graph_nodes/edges without graph-ingest-ogs, got nodes=\{ogs_node_cnt}, edges=\{ogs_edge_cnt}",
  )

  let cte_hits = graph_traverse_cte(
    store.db,
    test_rev1,
    "ver:auth:run:bbbbbbbb",
    3,
    Some("CALLS"),
  )
  let mut saw_comp = false
  let mut saw_llm = false
  for h in cte_hits {
    if h.entity_id == "ver:clock:run:aaaaaaaa" && h.hop == 1 && h.provenance == "compiler_resolved" {
      saw_comp = true
    }
    if h.entity_id == "ver:clock:run:aaaaaaaa" && h.hop == 1 && h.provenance == "llm_inferred" {
      saw_llm = true
    }
  }
  assert_cond(
    saw_comp && saw_llm,
    "D5: graph_traverse_cte right after publish_manifest must return both provenance rows",
  )

  let pat_hits = graph_match_pattern(
    store.db,
    test_rev1,
    Some("DefinitionVersion"),
    Some("CALLS"),
    Some("DefinitionVersion"),
  )
  assert_cond(
    pat_hits.length() == 2 &&
      pat_hits[0].src_id == "ver:auth:run:bbbbbbbb" &&
      pat_hits[0].dst_id == "ver:clock:run:aaaaaaaa",
    "D5: graph_match_pattern right after publish_manifest must return 2 CALLS matches, got \{pat_hits.length()}",
  )
  checks = checks + 1

  // D3: candidate_overlays plan/ops/read_set/candidate_json + cancel_candidate + evidence_cache
  let cand_shard = make_test_pkg_shard(
    test_rev1,
    "auth",
    "e",
    extra_edge_to="ver:clock:run:aaaaaaaa",
  )
  let plan_s = "{\"schema\":\"edit-plan/1\",\"summary\":\"rename helper\"}"
  let ops_s = "[{\"op\":\"Rename\",\"old\":\"foo\",\"new\":\"bar\"}]"
  let read_set_s = "[{\"logical_id\":\"def:auth/fn/run\",\"interface_digest\":\"if:sha256:bbbb\"}]"
  let cand_json_s = "{\"candidate_id\":\"cand:d3-ov-1\",\"status\":\"proposed\"}"
  let _ = store.create_candidate_overlay(
    "cand:d3-ov-1",
    man1_dig,
    [("auth", cand_shard)],
    ttl_s=600L,
    now_unix_s=6100L,
    plan_json=plan_s,
    ops_json=ops_s,
    read_set_json=read_set_s,
    candidate_json=cand_json_s,
  )
  match store.get_candidate_overlay("cand:d3-ov-1") {
    Some(rec) =>
      assert_cond(
        rec.candidate_id == "cand:d3-ov-1" &&
          rec.base_revision == test_rev1 &&
          rec.toolchain_digest == test_tc1 &&
          rec.created_at_unix_s == 6100L &&
          rec.expires_at_unix_s == 6700L &&
          rec.status == "active" &&
          rec.base_manifest_digest == Some(man1_dig) &&
          rec.plan_json == Some(plan_s) &&
          rec.ops_json == Some(ops_s) &&
          rec.read_set_json == Some(read_set_s) &&
          rec.candidate_json == Some(cand_json_s) &&
          rec.cancelled_at_unix_s is None &&
          rec.cancel_reason is None,
        "D3: candidate_overlays plan/read_set round-trip mismatch",
      )
    None => raise Fact("Expected cand:d3-ov-1 in candidate_overlays")
  }
  assert_cond(
    store.cancel_candidate("cand:d3-ov-1", reason="mcp_tasks_cancel", now_unix_s=6150L),
    "cancel_candidate must return true for active overlay",
  )
  match store.get_candidate_overlay("cand:d3-ov-1") {
    Some(rec) =>
      assert_cond(
        rec.status == "cancelled" &&
          rec.cancelled_at_unix_s == Some(6150L) &&
          rec.cancel_reason == Some("mcp_tasks_cancel") &&
          rec.plan_json == Some(plan_s) &&
          rec.read_set_json == Some(read_set_s),
        "D3: cancelled candidate state mismatch",
      )
    None => raise Fact("Expected cancelled cand:d3-ov-1 row")
  }
  let mut cancelled_resolve_failed = false
  try {
    let _ = store.resolve_candidate_overlay("cand:d3-ov-1", now_unix_s=6160L)
  } catch {
    _ => cancelled_resolve_failed = true
  }
  assert_cond(cancelled_resolve_failed, "Cancelled candidate overlay must fail resolve_candidate_overlay")

  // Pre-manifest CLI candidate (base_manifest_digest = NULL) + committed cancel refusal
  store.upsert_candidate_record(
    "cand:d3-cli-only",
    test_rev1,
    test_tc1,
    status="active",
    ttl_s=600L,
    now_unix_s=6200L,
    plan_json=plan_s,
    ops_json=ops_s,
    read_set_json=read_set_s,
    candidate_json="{\"candidate_id\":\"cand:d3-cli-only\"}",
  )
  match store.get_candidate_overlay("cand:d3-cli-only") {
    Some(rec) =>
      assert_cond(
        rec.base_manifest_digest is None &&
          rec.status == "active" &&
          rec.plan_json == Some(plan_s) &&
          rec.read_set_json == Some(read_set_s),
        "D3: pre-manifest candidate round-trip mismatch",
      )
    None => raise Fact("Expected cand:d3-cli-only row")
  }
  assert_cond(
    store.cancel_candidate("cand:d3-cli-only", reason="superseded", now_unix_s=6210L),
    "cancel_candidate must cancel pre-manifest CLI candidate",
  )
  assert_cond(
    !store.cancel_candidate("cand:does-not-exist", now_unix_s=6210L),
    "cancel_candidate must return false for missing candidate",
  )

  store.upsert_candidate_record(
    "cand:d3-committed",
    test_rev1,
    test_tc1,
    base_manifest_digest=man1_dig,
    status="committed",
    ttl_s=600L,
    now_unix_s=6220L,
  )
  let mut committed_cancel_rej = false
  try {
    let _ = store.cancel_candidate("cand:d3-committed", reason="too_late", now_unix_s=6230L)
  } catch {
    _ => committed_cancel_rej = true
  }
  assert_cond(committed_cancel_rej, "cancel_candidate must refuse already-committed candidate")

  // D3: evidence_cache round-trip + upsert update
  let ck = "sha256:" + repeat_char("9", 64)
  let cl = "cl:sha256:" + repeat_char("d", 64)
  store.put_evidence_cache(
    ck,
    "passed",
    "{\"tests\":12,\"cached\":true}",
    closure_digest=cl,
    updated_at_unix_s=6300L,
  )
  match store.get_evidence_cache(ck) {
    Some(ce) =>
      assert_cond(
        ce.cache_key == ck &&
          ce.closure_digest == Some(cl) &&
          ce.verdict == "passed" &&
          ce.payload_json == "{\"tests\":12,\"cached\":true}" &&
          ce.updated_at_unix_s == 6300L,
        "D3: evidence_cache round-trip mismatch",
      )
    None => raise Fact("Expected evidence_cache entry")
  }
  checks = checks + 1

  // D4: evidence_records HMAC columns + append-only evidence_events
  let lims : Map[String, Json] = Map([])
  lims.set("timeout_s", Json::number(60.0))
  lims.set("memory_mb", Json::number(1024.0))
  let ev1 = @facts.build_evidence_record_json(
    "cand:d3-ov-1",
    cl,
    ["def:auth/fn/run"],
    "tests:auth",
    "spec:sha256:" + repeat_char("e", 64),
    "moon-test",
    test_tc1,
    lims,
    ["pinned_toolchain"],
    "passed",
    "sha256:" + repeat_char("3", 64),
  ) catch { err => raise Fact("\{err}") }
  let hmac_hex1 = repeat_char("7", 64)
  let ev1_id = store.record_evidence(
    ev1,
    hmac_key_id="evidence-hmac-v1",
    hmac_sha256_hex=hmac_hex1,
  )
  match store.get_evidence_hmac(ev1_id) {
    Some((kid, hex)) =>
      assert_cond(
        kid == Some("evidence-hmac-v1") && hex == Some(hmac_hex1),
        "D4: evidence_records HMAC fields did not persist",
      )
    None => raise Fact("Expected HMAC tuple for ev1")
  }
  // Prove existing evidence_records immutability triggers STILL abort
  let rc_ev_upd = sql_exec(
    store.db,
    "UPDATE evidence_records SET result = 'proved' WHERE evidence_id = '" + ev1_id + "';",
  )
  assert_cond(rc_ev_upd != 0, "D4: evidence_records status upgrade trigger must still abort")
  let rc_ev_del = sql_exec(
    store.db,
    "DELETE FROM evidence_records WHERE evidence_id = '" + ev1_id + "';",
  )
  assert_cond(rc_ev_del != 0, "D4: evidence_records delete trigger must still abort")

  // Also test attestation-derived HMAC extraction
  let ev2_base = @facts.build_evidence_record_json(
    "cand:d3-ov-1",
    cl,
    ["def:auth/fn/run"],
    "prove:auth",
    "spec:sha256:" + repeat_char("e", 64),
    "moon-prove",
    test_tc1,
    lims,
    ["pinned_toolchain"],
    "proved",
    "sha256:" + repeat_char("4", 64),
  ) catch { err => raise Fact("\{err}") }
  let ev2 = match ev2_base {
    Object(em) => {
      let copy : Map[String, Json] = Map([])
      for k, v in em {
        copy.set(k, v)
      }
      let att : Map[String, Json] = Map([])
      att.set("predicate_type", Json::string("https://slsa.dev/provenance/v1"))
      att.set("builder_id", Json::string("https://moonbit.agentic/bwrap-sandbox/v1"))
      att.set("digest", Json::string("sha256:" + repeat_char("5", 64)))
      att.set("key_id", Json::string("att-key-v1"))
      att.set("signature_hex", Json::string(repeat_char("8", 64)))
      copy.set("attestation", Json::object(att))
      Json::object(copy)
    }
    _ => ev2_base
  }
  let ev2_id = store.record_evidence(ev2)
  match store.get_evidence_hmac(ev2_id) {
    Some((kid, hex)) =>
      assert_cond(
        kid == Some("att-key-v1") && hex == Some(repeat_char("8", 64)),
        "D4: evidence_records attestation HMAC extraction mismatch",
      )
    None => raise Fact("Expected HMAC tuple for ev2")
  }

  let eev1 = store.append_evidence_event(
    "landed",
    "{\"evidence_ids\":[\"" + ev1_id + "\"]}",
    candidate_id="cand:d3-ov-1",
    revision=test_rev1,
    evidence_id=ev1_id,
    created_at_unix_s=6400L,
  )
  let eev2 = store.append_evidence_event(
    "superseded",
    "{\"superseded_by\":\"" + test_rev2 + "\"}",
    candidate_id="cand:d3-ov-1",
    revision=test_rev2,
    evidence_id=ev1_id,
    created_at_unix_s=6410L,
  )
  assert_cond(eev1 == 1L && eev2 == 2L, "Expected evidence_events ids 1, 2")
  let ev_events_all = store.list_evidence_events()
  let ev_events_landed = store.list_evidence_events(
    candidate_id="cand:d3-ov-1",
    revision=test_rev1,
    evidence_id=ev1_id,
    event_kind="landed",
  )
  assert_cond(
    ev_events_all.length() == 2 &&
      ev_events_landed.length() == 1 &&
      ev_events_landed[0].event_id == 1L &&
      ev_events_landed[0].candidate_id == Some("cand:d3-ov-1") &&
      ev_events_landed[0].revision == Some(test_rev1) &&
      ev_events_landed[0].evidence_id == Some(ev1_id) &&
      ev_events_landed[0].event_kind == "landed" &&
      ev_events_landed[0].payload_json == "{\"evidence_ids\":[\"" + ev1_id + "\"]}" &&
      ev_events_landed[0].created_at_unix_s == 6400L,
    "D4: evidence_events list/filter mismatch",
  )
  let rc_eev_upd = sql_exec(
    store.db,
    "UPDATE evidence_events SET event_kind = 'tampered' WHERE event_id = 1;",
  )
  let msg_eev_upd = sql_errmsg(store.db)
  assert_cond(
    rc_eev_upd != 0 && msg_eev_upd.contains("evidence_events is append-only: UPDATE forbidden"),
    "D4: evidence_events UPDATE must abort via trigger, got rc=\{rc_eev_upd} msg=\{msg_eev_upd}",
  )
  let rc_eev_del = sql_exec(
    store.db,
    "DELETE FROM evidence_events WHERE event_id = 1;",
  )
  let msg_eev_del = sql_errmsg(store.db)
  assert_cond(
    rc_eev_del != 0 && msg_eev_del.contains("evidence_events is append-only: DELETE forbidden"),
    "D4: evidence_events DELETE must abort via trigger, got rc=\{rc_eev_del} msg=\{msg_eev_del}",
  )
  checks = checks + 1

  // D5: Legacy pre-D1-D5 SQLite DB in-place migration via SqliteFactStore::open
  {
    let leg_dir = tmp + "/legacy_store"
    assert_cond(
      host_mkdir_p(leg_dir + "/shards") &&
        host_mkdir_p(leg_dir + "/manifests") &&
        host_mkdir_p(leg_dir + "/overlays"),
      "Failed to create legacy_store dirs",
    )
    let leg_db = sql_open(leg_dir + "/index.sqlite")
    assert_cond(leg_db >= 0, "Failed to open legacy index.sqlite")
    let legacy_ddl =
      "PRAGMA foreign_keys = ON;\n" +
      "CREATE TABLE schema_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);\n" +
      "INSERT INTO schema_meta(key, value) VALUES ('ddl_version', '1'), ('graph_adapter_schema', 'selune-sqlite-graph-adapter/1');\n" +
      "CREATE TABLE shards (shard_digest TEXT PRIMARY KEY CHECK (shard_digest GLOB 'sha256:*' AND length(shard_digest) = 71), package TEXT NOT NULL, revision TEXT NOT NULL, toolchain_digest TEXT NOT NULL, fact_schema TEXT NOT NULL, shard_key_digest TEXT NOT NULL, blob_path TEXT NOT NULL, byte_size INTEGER NOT NULL, entity_count INTEGER NOT NULL, edge_count INTEGER NOT NULL, created_at_unix_s INTEGER NOT NULL);\n" +
      "CREATE TABLE manifests (manifest_digest TEXT PRIMARY KEY CHECK (manifest_digest GLOB 'man:sha256:*' AND length(manifest_digest) = 75), revision TEXT NOT NULL, toolchain_digest TEXT NOT NULL, fact_schema TEXT NOT NULL, knowledge_layer_digest TEXT, parent_revision TEXT, signature_alg TEXT, signature_key_id TEXT, signature_hex TEXT, blob_path TEXT NOT NULL, created_at_unix_s INTEGER NOT NULL, UNIQUE (revision, toolchain_digest));\n" +
      "CREATE TABLE candidate_overlays (candidate_id TEXT PRIMARY KEY CHECK (candidate_id GLOB 'cand:*'), base_manifest_digest TEXT NOT NULL REFERENCES manifests(manifest_digest) ON DELETE RESTRICT, base_revision TEXT NOT NULL CHECK (base_revision GLOB 'rev:*'), toolchain_digest TEXT NOT NULL CHECK (toolchain_digest GLOB 'tc:sha256:*' AND length(toolchain_digest) = 74), status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'committed', 'abandoned', 'expired')), created_at_unix_s INTEGER NOT NULL CHECK (created_at_unix_s >= 0), expires_at_unix_s INTEGER NOT NULL CHECK (expires_at_unix_s >= created_at_unix_s));\n" +
      "CREATE TABLE candidate_overlay_shards (candidate_id TEXT NOT NULL REFERENCES candidate_overlays(candidate_id) ON DELETE CASCADE, package TEXT NOT NULL, shard_digest TEXT NOT NULL REFERENCES shards(shard_digest) ON DELETE RESTRICT, PRIMARY KEY (candidate_id, package));\n" +
      "CREATE TABLE evidence_records (evidence_id TEXT PRIMARY KEY CHECK (evidence_id GLOB 'ev:sha256:*' AND length(evidence_id) = 74), candidate_id TEXT NOT NULL, closure_digest TEXT NOT NULL, obligation TEXT NOT NULL, specification_digest TEXT NOT NULL, method TEXT NOT NULL, toolchain_digest TEXT NOT NULL, result TEXT NOT NULL, receipt_digest TEXT NOT NULL, cache_key TEXT, cacheable INTEGER NOT NULL DEFAULT 1, superseded INTEGER NOT NULL DEFAULT 0, superseded_by TEXT, record_json TEXT NOT NULL);\n" +
      "INSERT INTO shards VALUES ('sha256:" + repeat_char("a", 64) + "', 'clock', '" + test_rev1 + "', '" + test_tc1 + "', 'moonbit-source-facts/1', 'sha256:" + repeat_char("b", 64) + "', 'shards/a.json', 10, 1, 0, 1000);\n" +
      "INSERT INTO manifests VALUES ('man:sha256:" + repeat_char("c", 64) + "', '" + test_rev1 + "', '" + test_tc1 + "', 'moonbit-source-facts/1', NULL, NULL, NULL, NULL, NULL, 'manifests/c.json', 1000);\n" +
      "INSERT INTO candidate_overlays VALUES ('cand:legacy-1', 'man:sha256:" + repeat_char("c", 64) + "', '" + test_rev1 + "', '" + test_tc1 + "', 'active', 1000, 2000);\n" +
      "INSERT INTO candidate_overlay_shards VALUES ('cand:legacy-1', 'clock', 'sha256:" + repeat_char("a", 64) + "');\n"
    let rc_leg = sql_exec(leg_db, legacy_ddl)
    let leg_err = sql_errmsg(leg_db)
    ignore(sql_close(leg_db))
    assert_cond(rc_leg == 0, "Failed to seed legacy DB: \{leg_err}")

    // Re-open with SqliteFactStore::open -> must cleanly migrate in place!
    let upgraded = SqliteFactStore::open(leg_dir)
    defer upgraded.close()

    let st_fk = upgraded.prepare_checked("PRAGMA foreign_key_check;")
    let fk_has_row = sql_step(st_fk) == 100
    sql_finalize(st_fk)
    assert_cond(!fk_has_row, "Legacy DB migration must leave zero foreign_key_check violations")

    match upgraded.get_candidate_overlay("cand:legacy-1") {
      Some(rec) =>
        assert_cond(
          rec.status == "active" &&
            rec.base_manifest_digest == Some("man:sha256:" + repeat_char("c", 64)),
          "Legacy candidate row must survive migration intact",
        )
      None => raise Fact("Legacy candidate row lost during migration")
    }
    assert_cond(
      upgraded.cancel_candidate("cand:legacy-1", reason="post_upgrade_cancel", now_unix_s=1500L),
      "Migrated DB must support status='cancelled' on existing candidate_overlays",
    )
    let ev_cols = upgraded.table_columns("evidence_records")
    assert_cond(
      str_in_list("hmac_key_id", ev_cols) && str_in_list("hmac_sha256_hex", ev_cols),
      "Migrated DB must add hmac_key_id and hmac_sha256_hex to evidence_records",
    )
    let seq_up = upgraded.append_op_log(test_rev1, "Rename", "{}", created_at_unix_s=1501L)
    assert_cond(seq_up == 1L, "Migrated DB must create op_log table")
    let eev_up = upgraded.append_evidence_event("landed", "{}", created_at_unix_s=1502L)
    assert_cond(eev_up == 1L, "Migrated DB must create evidence_events table")
    checks = checks + 1
  }

  // Audit P2 #2: Pre-upgrade shard stored under legacy full-JSON SHA-256 digest MUST still pass read_shard & publish_manifest!
  {
    let compat_dir = tmp + "/legacy-shard-compat"
    let cstore = SqliteFactStore::open(compat_dir)
    defer cstore.close()

    let pre_shard = make_test_pkg_shard(test_rev1, "clock", "a")
    let canon = @facts.canonicalize_shard_json(pre_shard)
    let raw = @facts.canonical_json_string(canon)
    let legacy_dig = @facts.compute_legacy_shard_json_digest(canon)
    let new_dig = @facts.compute_shard_json_digest(canon)
    assert_cond(legacy_dig != new_dig, "Pre-upgrade legacy digest should differ from revision-neutral digest")
    let legacy_hex = legacy_dig[7:].to_owned()
    let legacy_blob = compat_dir + "/shards/" + legacy_hex + ".json"
    ignore(atomic_write_blob(legacy_blob, raw, skip_if_exists=false))
    let rc_ins = sql_exec(
      cstore.db,
      "INSERT INTO shards(shard_digest, package, revision, toolchain_digest, fact_schema, shard_key_digest, blob_path, byte_size, entity_count, edge_count, created_at_unix_s) VALUES ('" +
      legacy_dig +
      "', 'clock', '" +
      test_rev1 +
      "', '" +
      test_tc1 +
      "', 'moonbit-source-facts/1', '" +
      legacy_dig +
      "', 'shards/" +
      legacy_hex +
      ".json', " +
      raw.length().to_string() +
      ", 2, 1, 1600);",
    )
    assert_cond(rc_ins == 0, "Failed to insert pre-upgrade shard row")

    let loaded_legacy = cstore.read_shard(legacy_dig)
    assert_cond(
      @facts.canonical_json_string(@facts.canonicalize_shard_json(loaded_legacy)) == raw,
      "read_shard must accept valid pre-upgrade full-JSON SHA-256 shard",
    )
    let man_legacy = cstore.publish_manifest(
      test_rev1,
      test_tc1,
      [("clock", legacy_dig)],
      now_unix_s=1601L,
    )
    assert_cond(
      @facts.validate_graph_manifest_json(man_legacy).length() == 0,
      "publish_manifest referencing pre-upgrade shard must succeed",
    )
    // Tampering a legacy shard blob MUST still fail integrity check!
    let bad_hex = repeat_char("9", 64)
    let bad_dig = "sha256:" + bad_hex
    ignore(atomic_write_blob(compat_dir + "/shards/" + bad_hex + ".json", raw, skip_if_exists=false))
    let mut bad_rejected = false
    try {
      ignore(cstore.read_shard(bad_dig))
    } catch {
      Fact(msg) if msg.contains("Corrupt shard blob") => bad_rejected = true
      _ => ()
    }
    assert_cond(bad_rejected, "Tampered shard matching neither new nor legacy digest must still be rejected")
    checks = checks + 1
  }

  checks
}
