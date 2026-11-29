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
      assert_cond(rc == 0, "Worker \{i} exited \{rc}: \{err_txt}")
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
    let shard_hex = @facts.sha256_utf8_hex(raw_shard)
    let shard_digest = "sha256:" + shard_hex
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
    }
    _ => raise Fact("Expected summary object")
  }
  checks = checks + 1

  // 2. Index COLD commit v1 via private-index git read-tree/checkout-index
  let sum_v1 = index_workspace_cmd(repo, store_dir, commit=sha1)
  match sum_v1 {
    Object(m) => {
      assert_cond(json_get_str(m, "revision") == "rev:" + sha1, "Cold revision mismatch")
      assert_cond(m.get("packages_indexed") == Some(Json::number(2.0)), "Expected 2 packages for cold v1")
    }
    _ => raise Fact("Expected cold summary object")
  }
  // Verify working tree was NOT mutated by cold commit indexing!
  let live_mbti = host_read_file_string(repo + "/packages/auth/pkg.generated.mbti").unwrap_or("")
  assert_cond(live_mbti.contains("verify_v2"), "Cold commit indexing mutated live working tree!")
  checks = checks + 1

  // 3. Query commands: find, deps, dependents, impact, evidence
  let store = SqliteFactStore::open(store_dir)
  defer store.close()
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

    // Edit ONLY 'api': untouched 'clock' & 'auth' shards reused verbatim!
    let s_api_v2 = make_test_pkg_shard(test_rev2, "api", "d", extra_edge_to="ver:auth:run:bbbbbbbb")
    let (d_api_v2, w_api_v2) = store.write_shard(s_api_v2, now_unix_s=1010L)
    assert_cond(w_api_v2, "New api shard must write")
    let (d_clock_again, w_clock_again) = store.write_shard(s_clock, now_unix_s=1010L)
    assert_cond(d_clock_again == d_clock && !w_clock_again, "Untouched clock shard must be reused")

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
  println(
    "ALL FACT OBJECT STORE TESTS PASSED: core=\{core_checks}, multiprocess_and_crash=\{mp_checks}, schema_codecs_c08=\{codec_checks}, workspace_cold_and_queries=\{ws_checks}",
  )
}
