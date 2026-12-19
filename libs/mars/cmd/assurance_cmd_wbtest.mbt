///|
/// Whitebox tests for `C1` (per-mutant Quint exercise module detection, QNT tool-error
/// classification, clean-model survival failure, real violation kill), `B6.3` + `C4`
/// (`prove-receipt` solver metadata, `--why3-config`, byte-lexicographic `pr_sort_strings`),
/// and end-to-end `mars1 check --fresh` / `status --fresh --json` assurance enforcement.

///|
test "C1: per-mutant module detection, QNT tool-error, survived clean model, and real kill" {
  // (a1) Explicit `main MTM1` parsed before `expect` and before `file`
  let mtoks_after = [
    "MTM1", "file", "silverfire_multicore.qnt", "sha256",
    "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "main", "MTM1", "expect", "violates", "InvNoSlotLostOrDuplicated", ",", "invAll",
  ]
  match parse_mutant_decl(mtoks_after) {
    Ok((lbl, path, _, emain, invs)) => {
      assert_eq(lbl, "MTM1")
      assert_eq(path, "silverfire_multicore.qnt")
      assert_eq(emain, "MTM1")
      assert_eq(invs, ["InvNoSlotLostOrDuplicated", "invAll"])
    }
    Err(e) => fail("expected parse_mutant_decl to succeed, got: " + e)
  }
  let mtoks_before = [
    "MTM2", "main", "MTM2", "file", "silverfire_multicore.qnt", "sha256",
    "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "expect", "violates", "InvStaleEpochRejected",
  ]
  match parse_mutant_decl(mtoks_before) {
    Ok((_, _, _, emain, invs)) => {
      assert_eq(emain, "MTM2")
      assert_eq(invs, ["InvStaleEpochRejected"])
    }
    Err(e) => fail("expected leading main parse to succeed, got: " + e)
  }

  // (a2) Auto-detect `module <name> {` when `main` is omitted on mutant row
  let mutant_qnt =
    #|// Mutant M1 comment: module fake_comment_mod {
    #|module m1_omit_digest_binding {
    #|  import ecdsa_custody_core(MUT_OMIT_DIGEST_BINDING = true).* from "../ecdsa_custody_core"
    #|}
  assert_eq(
    detect_quint_module_name(mutant_qnt, "ecdsa_custody"),
    "m1_omit_digest_binding",
  )
  // Clean file declaring `ecdsa_custody` retains `ecdsa_custody`
  let clean_qnt = "module ecdsa_custody {\n  val invAll = true\n}\n"
  assert_eq(detect_quint_module_name(clean_qnt, "ecdsa_custody"), "ecdsa_custody")

  // (b) Quint parse/typecheck/module/argument error -> strictly `tool-error` (NEVER kill!)
  let qnt404_log = "error: [QNT404] Name 'inv_all' not found (given with --invariant)\nerror: Argument error\n"
  match classify_quint_output(1, qnt404_log, "inv_all", "") {
    Err(msg) => assert_true(msg.has_prefix("tool-error:"))
    Ok(o) => fail("QNT404 must be tool-error, not Ok(" + o + ")")
  }
  match evaluate_mutant_exercise_output(1, qnt404_log, ["inv_all"], false) {
    Err(msg) => assert_true(msg.has_prefix("tool-error:"))
    Ok(o) => fail("QNT404 must NEVER be counted as a kill, got Ok(" + o + ")")
  }
  let qnt405_log = "error: [QNT405] Main module ecdsa_custody not found\n"
  match evaluate_mutant_exercise_output(1, qnt405_log, ["invAll"], false) {
    Err(msg) => assert_true(msg.has_prefix("tool-error:"))
    Ok(o) => fail("QNT405 must be tool-error, got Ok(" + o + ")")
  }

  // (c) Clean model (`rc == 0` + `[ok] No violation found`) -> `survived` (fails exercise!)
  let clean_log = "[ok] No violation found (12ms at 1000 traces/second).\n"
  assert_eq(classify_quint_output(0, clean_log, "invAll", ""), Ok("holds"))
  match evaluate_mutant_exercise_output(0, clean_log, ["invAll"], false) {
    Err(msg) => assert_true(msg.has_prefix("survived:"))
    Ok(o) => fail("clean model must fail as survived, got Ok(" + o + ")")
  }

  // (d) Real violation (`rc == 1` + `[violation]` + declared invariants) -> `killed`!
  //     Superset of declared invariants passes under default "at least" semantics,
  //     and fails under `strict_exact = true`.
  let viol_log =
    #|[violation] Found an issue (122ms at 139 traces/second).
    #|  ❌ invMonotonicRetryIdx
    #|  ❌ invRecordBeforeRelease
    #|  ❌ invAll
    #|error: Invariant violated
  assert_eq(
    classify_quint_output(1, viol_log, "invMonotonicRetryIdx", ""),
    Ok("violated"),
  )
  assert_eq(
    classify_quint_output(1, viol_log, "invKeyBoundToSingleCurve", ""),
    Ok("holds"),
  )
  assert_eq(
    evaluate_mutant_exercise_output(1, viol_log, ["invMonotonicRetryIdx", "invAll"], false),
    Ok("killed"),
  )
  match evaluate_mutant_exercise_output(1, viol_log, ["invMonotonicRetryIdx", "invAll"], true) {
    Err(msg) => assert_true(msg.contains("mutant matrix mismatch"))
    Ok(o) => fail("strict_exact mode must reject extra violations, got Ok(" + o + ")")
  }
  // Missing a declared invariant fails as survived!
  match evaluate_mutant_exercise_output(1, viol_log, ["invKeyBoundToSingleCurve"], false) {
    Err(msg) => assert_true(msg.has_prefix("survived:"))
    Ok(o) => fail("missing declared invariant must fail as survived, got Ok(" + o + ")")
  }
}

///|
test "B6.3 + C4: canonical byte-lexicographic pr_sort_strings, why3.conf solver metadata, and JSON fields" {
  // 1. Canonical byte-lexicographic ordering matching `LC_ALL=C sort`
  //    (MoonBit's `<` shortlex would put `"b"` before `"aa"` and `ecdsa_kernels.mbt` before `crypto_kernels.mbt`!)
  assert_eq(pr_sort_strings(["b", "aa"]), ["aa", "b"])
  assert_eq(
    pr_sort_strings([
      "mont_fe9_kernels.mbt", "ecdsa_kernels.mbt", "crypto_kernels.mbt",
    ]),
    ["crypto_kernels.mbt", "ecdsa_kernels.mbt", "mont_fe9_kernels.mbt"],
  )

  // 2. `--why3-config` missing file fails closed with exit 2
  let (bad_rc, bad_out) = exec_prove_receipt([
    "mars1", "prove-receipt", "--package", ".", "--why3-config",
    "/mnt/ai-scratch/no-such-why3-config-assur07.conf",
  ])
  assert_eq(bad_rc, 2)
  assert_true(bad_out.contains("--why3-config"))

  // 3. `pr_extract_solver_from_why3_conf` resolves configured solver path & `pr_receipt_to_json`
  //    emits `solver_path`, `solver_sha256`, `leaf_goal_count`, `prelude`, and `candidate_digest_order`.
  let scratch = match host_mkdtemp("mars-assur07-why3-") {
    Some(d) => d
    None => fail("failed to allocate scratch dir")
  }
  let cfg_path = resolve_rel_path(scratch, "why3.conf")
  let z3_bin = host_which("z3")
  let sample_bin = if z3_bin != "" { z3_bin } else { "/bin/sh" }
  let cfg_txt =
    $|[partial_prover]
    $|name = "Z3"
    $|path = "\{sample_bin}"
    $|version = "5.3.3"
    $|
  ignore(write_text_checked(cfg_path, cfg_txt))
  let extracted = pr_extract_solver_from_why3_conf(cfg_path)
  assert_eq(extracted, host_realpath(sample_bin))
  let cfg_cmd_path = resolve_rel_path(scratch, "why3_cmd.conf")
  let cfg_cmd_txt =
    $|[prover]
    $|name = "Z3"
    $|command = "\{sample_bin} -smt2 %f"
    $|
  ignore(write_text_checked(cfg_cmd_path, cfg_cmd_txt))
  assert_eq(pr_extract_solver_from_why3_conf(cfg_cmd_path), host_realpath(sample_bin))
  host_rm_rf(scratch)

  let fake_sha = "4444444444444444444444444444444444444444444444444444444444444444"
  let sample_out : LiveProofReceiptOutput = {
    receipt: {
      package_name: "hoskinson/sample_proofs",
      package_config_digest: fake_sha,
      target: @receipts.Native,
      prelude: @receipts.MachineInt,
      prelude_digest: fake_sha,
      toolchain_version: "moonc v1.0.0-rc1",
      core_library_version: "1.0.0-rc1",
      why3_driver_version: "why3 1.7.2",
      solver_version: "z3 5.3.3",
      whyml_digest: fake_sha,
      candidate_digest: fake_sha,
      summary: { valid: 2, failed: 0 },
      dependencies: [],
      imported_contracts: [],
      goals: [
        {
          symbol: "k1",
          goal_id: "k1'vc",
          source_span: "k.mbt:1-5",
          contract_digest: fake_sha,
          verdict: @receipts.Proved,
          assumptions: [],
        },
        {
          symbol: "k2",
          goal_id: "k2'vc",
          source_span: "k.mbt:6-10",
          contract_digest: fake_sha,
          verdict: @receipts.Proved,
          assumptions: [],
        },
      ],
      parent_leaf_sets: [
        {
          parent_goal_id: "k1'vc",
          leaf_count: 1,
          leaf_ids: ["k1'vc"],
        },
        {
          parent_goal_id: "k2'vc",
          leaf_count: 1,
          leaf_ids: ["k2'vc"],
        },
      ],
    },
    prove_exit_code: 0,
    raw_log: "",
    solver_path: "/usr/local/bin/z3",
    solver_sha256: fake_sha,
    leaf_goal_count: 2,
    failure_task_pretty_by_goal: Map([]),
  }
  let jtxt = pr_receipt_to_json(sample_out)
  assert_true(jtxt.contains("\"solver_path\":\"/usr/local/bin/z3\""))
  assert_true(jtxt.contains("\"solver_sha256\":\"" + fake_sha + "\""))
  assert_true(jtxt.contains("\"leaf_goal_count\":2"))
  assert_true(jtxt.contains("\"prelude\":\"machine-int\""))
  assert_true(jtxt.contains("\"candidate_digest_order\":\"byte-lexicographic\""))
}

///|
test "B5 + C7 end-to-end CLI: mars1 check --fresh & status --fresh --json enforce lattice and pins" {
  let scratch = match host_mkdtemp("mars-assur07-e2e-") {
    Some(d) => d
    None => fail("failed to allocate scratch dir")
  }
  let src_path = resolve_rel_path(scratch, "kernel.mbt")
  let src_body =
    #|// CIP-49 comment only
    #|pub fn Fp::inv_ct(x : Int) -> Int { x }
    #|pub fn Fn::inv_ct(x : Int) -> Int { x }
    #|pub fn fe9_mul(a : Int, b : Int) -> Int { a * b }
  ignore(write_text_checked(src_path, src_body))
  let (_, src_sha) = hash_file_on_disk(src_path)

  let corpus_path = resolve_rel_path(scratch, "corpus.json")
  ignore(write_text_checked(corpus_path, "{\"vectors\":1}\n"))
  let (_, corpus_sha) = hash_file_on_disk(corpus_path)

  let rec_path = resolve_rel_path(scratch, "impl-receipt.json")
  let rec_body =
    $|{
    $|  "production_sources": { "kernel.mbt": "\{src_sha}" },
    $|  "positive_proofs": [
    $|    { "receipt": { "obligation_id": "SF-BV-FE9-LIMB29-BOUND", "status": "proved" } }
    $|  ],
    $|  "negative_controls": [
    $|    { "receipt": { "obligation_id": "SF-BV-NEG-FE9-LIMB31-OVERFLOW", "status": "refuted" } }
    $|  ]
    $|}
  ignore(write_text_checked(rec_path, rec_body))
  let (_, rec_sha) = hash_file_on_disk(rec_path)

  let mars_path = resolve_rel_path(scratch, "obligations.mars")
  let clean_mars =
    $|mars 1.0
    $|module Assur07E2E version 1.0.0
    $|requirement RReplay:
    $|  status open
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "kernel.mbt" sha256 "\{src_sha}" symbol "Fp::inv_ct"
    $|  x-evidence.lane "oracle-replay"
    $|  intent "replay passes"
    $|end
    $|requirement RBv:
    $|  status stubbed
    $|  scope implementation
    $|  priority MUST
    $|  code_pin "kernel.mbt" sha256 "\{src_sha}" symbol "fe9_mul"
    $|  x-evidence.lane "lean_bv_decide"
    $|  subject a : `BitVec 64`
    $|  WHERE ha : `a < (1#64 <<< 29)`
    $|  THE `fe9_mul` SHALL PROVE `(a * a) < (1#64 <<< 58)`
    $|  proof lean_bv_decide `SF-BV-FE9-LIMB29-BOUND` receipt "impl-receipt.json" sha256 "\{rec_sha}"
    $|  witness `SF-BV-FE9-LIMB29-BOUND`
    $|  drop ha `SF-BV-NEG-FE9-LIMB31-OVERFLOW`
    $|end
    $|evidence EvReplay:
    $|  kind conformance
    $|  label derived
    $|  trace "corpus.json"
    $|  x-input.sha256 "\{corpus_sha}"
    $|  file "impl-receipt.json" sha256 "\{rec_sha}"
    $|  backs RReplay
    $|end
  ignore(write_text_checked(mars_path, clean_mars))

  // 1. Clean ledger passes `mars1 check --fresh`
  let (ok_rc, ok_out) = exec_check(["mars1", "check", mars_path, "--fresh"])
  if ok_rc != 0 {
    host_rm_rf(scratch)
    fail("expected clean e2e ledger to pass, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }

  // 2. `mars1 status --fresh --json` enforces Q02 non-upgradable lattice (unclosed RReplay & RBv stay L0)
  let (_, st_out) = exec_status(["mars1", "status", mars_path, "--fresh", "--json"])
  if !st_out.contains("\"L0\":[\"RReplay\",\"RBv\"]") ||
    st_out.contains("\"L1\":[\"RReplay\"]") ||
    st_out.contains("\"L2\":[\"RBv\"]") {
    host_rm_rf(scratch)
    fail("expected Q02 L0 lattice tags for unclosed rows in status JSON, got: " + st_out)
  }

  // 3. Bogus drop `SF-BV-NO-SUCH-CONTROL` fails `mars1 check --fresh` with MARS-E064
  ignore(
    write_text_checked(
      mars_path,
      clean_mars.replace(
        old="SF-BV-NEG-FE9-LIMB31-OVERFLOW",
        new="SF-BV-NO-SUCH-CONTROL",
      ),
    ),
  )
  let (drop_rc, drop_out) = exec_check(["mars1", "check", mars_path, "--fresh"])
  if drop_rc == 0 || !drop_out.contains("MARS-E064") {
    host_rm_rf(scratch)
    fail("expected bogus drop ID to fail with MARS-E064, got rc=" + drop_rc.to_string() + " out=" + drop_out)
  }

  // 4. Hash-only re-pin after mutating `kernel.mbt` without regenerating receipt fails with MARS-E052
  ignore(write_text_checked(src_path, src_body + "\n// mutated\n"))
  let (_, new_src_sha) = hash_file_on_disk(src_path)
  ignore(
    write_text_checked(
      mars_path,
      clean_mars.replace_all(old=src_sha, new=new_src_sha),
    ),
  )
  let (repin_rc, repin_out) = exec_check(["mars1", "check", mars_path, "--fresh"])
  if repin_rc == 0 || !repin_out.contains("MARS-E052") {
    host_rm_rf(scratch)
    fail("expected hash-only re-pin to fail with MARS-E052, got rc=" + repin_rc.to_string() + " out=" + repin_out)
  }
  host_rm_rf(scratch)
}

///|
test "Q02-42 & Q02-43 CLI: emit-lattice-tables and check-lattice-drift pass on matching tables and fail on drift" {
  let scratch = match host_mkdtemp("mars-q02-drift-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let (s_rc, skill_md) = exec_mars_inproc([
    "mars1", "emit-lattice-tables", "--kind", "skill",
  ])
  let (c_rc, cag_md) = exec_mars_inproc([
    "mars1", "emit-lattice-tables", "--kind", "cag",
  ])
  let (j_rc, json_out) = exec_mars_inproc([
    "mars1", "emit-lattice-tables", "--kind", "json",
  ])
  if s_rc != 0 || c_rc != 0 || j_rc != 0 || !json_out.contains("silverfire-lattice-table/1") {
    host_rm_rf(scratch)
    fail("emit-lattice-tables failed")
  }
  let skill_path = resolve_rel_path(scratch, "skill.md")
  let cag_path = resolve_rel_path(scratch, "cag.md")
  ignore(write_text_checked(skill_path, skill_md))
  ignore(write_text_checked(cag_path, cag_md))
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "check-lattice-drift", "--skill", skill_path, "--cag", cag_path,
  ])
  if ok_rc != 0 || !ok_out.contains("ok:") {
    host_rm_rf(scratch)
    fail("expected check-lattice-drift to pass, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }
  // Mutate committed skill table -> MUST fail closed (exit 1)
  ignore(write_text_checked(skill_path, skill_md.replace(old="`L2`", new="`L3`")))
  let (bad_rc, bad_out) = exec_mars_inproc([
    "mars1", "check-lattice-drift", "--skill", skill_path, "--cag", cag_path,
  ])
  if bad_rc == 0 || !bad_out.contains("lattice drift detected") {
    host_rm_rf(scratch)
    fail("expected check-lattice-drift to fail on drift, got rc=" + bad_rc.to_string() + " out=" + bad_out)
  }
  host_rm_rf(scratch)
}

///|
test "W1-02 CLI (Q02-03/05/49/57/58): mars1 emit-graph and status enforce ordered 9-test closure" {
  let scratch = match host_mkdtemp("mars-w102-cli-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let uid_stale = "11111111-1111-4111-8111-111111111111"
  let uid_curr = "22222222-2222-4222-8222-222222222222"
  let stmt_stale_live = "The checker shall keep stale digests detected."
  let stmt_curr_live = "The checker shall classify bound unaudited rows as not-audited."
  let dig_stale_live = compute_drwatt_statement_digest(stmt_stale_live)
  let dig_stale_old = compute_drwatt_statement_digest("The checker shall use an older sentence.")
  let dig_curr_live = compute_drwatt_statement_digest(stmt_curr_live)
  let manifest =
    $|{
    $|  "version": 1,
    $|  "requirements": [
    $|    {
    $|      "id": "REQ-STALE",
    $|      "uid": "\{uid_stale}",
    $|      "statement": "\{stmt_stale_live}",
    $|      "statement_digest": "\{dig_stale_live}",
    $|      "specification": "spec.md#req-stale"
    $|    },
    $|    {
    $|      "id": "REQ-CURR",
    $|      "uid": "\{uid_curr}",
    $|      "statement": "\{stmt_curr_live}",
    $|      "statement_digest": "\{dig_curr_live}",
    $|      "specification": "spec.md#req-curr"
    $|    }
    $|  ]
    $|}
    $|
  let mars_src =
    $|mars 1.0
    $|module W102Cli version 1.0.0
    $|source drwatt "requirements.json"
    $|
    $|requirement R_OpenStale:
    $|  status open
    $|  intent "Unbound open row with stale source"
    $|  covers "\{uid_stale}" digest "\{dig_stale_old}"
    $|end
    $|
    $|requirement R_PartialStale:
    $|  status signature
    $|  subject n : `Nat`
    $|  THE `f` SHALL PROVE `f n < n + 1`
    $|  conclusion `f n < n + 1`
    $|  covers "\{uid_stale}" digest "\{dig_stale_old}"
    $|end
    $|
    $|requirement R_BoundStale:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `g` SHALL PROVE `g n < n`
    $|  proof lean `M.g`
    $|  witness `M.w_g`
    $|  drop p `M.d_g`
    $|  covers "\{uid_stale}" digest "\{dig_stale_old}"
    $|end
    $|
    $|requirement R_BoundCurrent:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `h` SHALL PROVE `h n < n`
    $|  proof lean `M.h`
    $|  witness `M.w_h`
    $|  drop p `M.d_h`
    $|  covers "\{uid_curr}" digest "\{dig_curr_live}"
    $|end
    $|
  let req_path = resolve_rel_path(scratch, "requirements.json")
  let mars_path = resolve_rel_path(scratch, "obligations.mars")
  ignore(write_text_checked(req_path, manifest))
  ignore(write_text_checked(mars_path, mars_src))

  let (_, graph_out) = exec_emit_graph(["mars1", "emit-graph", mars_path, "--fresh"])
  let schema_errs = @emit.validate_graph_schema(graph_out)
  let row_status : Map[String, String] = Map([])
  match (@json.parse(graph_out) catch { _ => Json::null() }) {
    Object(root) =>
      match root.get("rows") {
        Some(Array(rs)) =>
          for r in rs {
            match r {
              Object(rm) => row_status[json_str_field(rm, "id")] = json_str_field(rm, "status")
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  let (_, status_out) = exec_status(["mars1", "status", mars_path, "--fresh"])
  host_rm_rf(scratch)

  let errs : Array[String] = []
  if !schema_errs.is_empty() {
    errs.push("schema_errs=" + join_sep(schema_errs, "; "))
  }
  if row_status.get("R_OpenStale") != Some("open") {
    errs.push("R_OpenStale: got=" + row_status.get("R_OpenStale").unwrap_or("none") + " want=open")
  }
  if row_status.get("R_PartialStale") != Some("owed") {
    errs.push("R_PartialStale: got=" + row_status.get("R_PartialStale").unwrap_or("none") + " want=owed")
  }
  if row_status.get("R_BoundStale") != Some("stale-source") {
    errs.push("R_BoundStale: got=" + row_status.get("R_BoundStale").unwrap_or("none") + " want=stale-source")
  }
  if row_status.get("R_BoundCurrent") != Some("not-audited") {
    errs.push("R_BoundCurrent: got=" + row_status.get("R_BoundCurrent").unwrap_or("none") + " want=not-audited")
  }
  if !status_out.contains("R_OpenStale [requirement] priority=MUST scope=implementation status=open closure=open") ||
    !status_out.contains("R_PartialStale [requirement] priority=MUST scope=implementation status=signature closure=owed") ||
    !status_out.contains("R_BoundStale [requirement] priority=MUST scope=implementation status=stubbed closure=stale-source") ||
    !status_out.contains("R_BoundCurrent [requirement] priority=MUST scope=implementation status=stubbed closure=not-audited") {
    errs.push("status_out mismatch:\n" + status_out)
  }
  if !errs.is_empty() {
    fail("W1-02 CLI mismatches: " + join_sep(errs, " | "))
  }
}

///|
test "W1-03 CLI (Q02-11): real emit-consumer-receipt writer preserves verified backend receipt, persists USES ANY + external premise, and validates on disk" {
  let scratch = match host_mkdtemp("mars-w103-cli-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let rec_path = resolve_rel_path(scratch, "cons_receipt.json")
  let mars_path = resolve_rel_path(scratch, "obligations.mars")
  let alpha_rec_path = resolve_rel_path(scratch, "alpha_backend.json")
  let beta_rec_path = resolve_rel_path(scratch, "beta_backend.json")
  let cons_base_path = resolve_rel_path(scratch, "cons_backend.json")
  let tree_live = "tree-fu-real-01"
  let src_dig_live = "1111111111111111111111111111111111111111111111111111111111111111"

  let alpha_base_json = @checker.encode_q02_evidence_receipt_json({
    ..@checker.Q02EvidenceReceipt::default(
      @checker.Lean,
      @checker.Proved,
      tree_live,
      src_dig_live,
    ),
    consumer_row: "Alpha",
    declaration_name: "M.a",
    axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
  })
  let beta_base_json = @checker.encode_q02_evidence_receipt_json({
    ..@checker.Q02EvidenceReceipt::default(
      @checker.Lean,
      @checker.Proved,
      tree_live,
      src_dig_live,
    ),
    consumer_row: "Beta",
    declaration_name: "M.b",
    axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
  })
  // Deliberately use 2-axiom subset ["propext", "Quot.sound"] to PROVE the writer
  // preserves the real base receipt's axioms_audit instead of fabricating a 3-element list!
  let cons_base_json = @checker.encode_q02_evidence_receipt_json({
    ..@checker.Q02EvidenceReceipt::default(
      @checker.Lean,
      @checker.Proved,
      tree_live,
      src_dig_live,
    ),
    consumer_row: "Cons",
    declaration_name: "M.c",
    axioms_audit: Some(["propext", "Quot.sound"]),
  })
  ignore(write_text_checked(alpha_rec_path, alpha_base_json + "\n"))
  ignore(write_text_checked(beta_rec_path, beta_base_json + "\n"))
  ignore(write_text_checked(cons_base_path, cons_base_json + "\n"))
  let (_, sha_alpha) = hash_file_on_disk(alpha_rec_path)
  let (_, sha_beta) = hash_file_on_disk(beta_rec_path)
  let (_, sha_cons_base) = hash_file_on_disk(cons_base_path)

  let mars_pre_emit =
    $|mars 1.1
    $|module W103Cli version 1.0.0
    $|
    $|trust T_P1:
    $|  admits P1
    $|end
    $|
    $|statement P1:
    $|  status assumed
    $|  lean `True`
    $|end
    $|
    $|requirement Alpha:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  subject n : `Nat`
    $|  THE `a` SHALL PROVE `a n = n`
    $|  proof lean `M.a`
    $|  witness `M.w_a`
    $|  x-consumer.base-receipt "alpha_backend.json"
    $|  x-consumer.base-receipt-sha256 "\{sha_alpha}"
    $|end
    $|
    $|requirement Beta:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  subject n : `Nat`
    $|  THE `b` SHALL PROVE `b n = n`
    $|  proof lean `M.b`
    $|  witness `M.w_b`
    $|  x-consumer.base-receipt "beta_backend.json"
    $|  x-consumer.base-receipt-sha256 "\{sha_beta}"
    $|end
    $|
    $|requirement Cons:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  USES ANY Beta, Alpha
    $|  subject n : `Nat`
    $|  THE `c` SHALL PROVE `c n = n`
    $|  proof lean `M.c`
    $|  witness `M.w_c`
    $|  x-consumer.base-receipt "cons_backend.json"
    $|  x-consumer.base-receipt-sha256 "\{sha_cons_base}"
    $|end
    $|
  ignore(write_text_checked(mars_path, mars_pre_emit))

  // 1. Issue consumer receipt through REAL non-test CLI writer (`mars1 emit-consumer-receipt`)
  //    backed ONLY by real verified backend receipts pinned on disk (zero --audited synthesis)!
  let (emit_rc, emit_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons", "--output",
    rec_path, "--tree", tree_live, "--source-digest", src_dig_live, "--fresh",
  ])
  if emit_rc != 0 {
    host_rm_rf(scratch)
    fail("emit-consumer-receipt failed: rc=" + emit_rc.to_string() + " out=" + emit_out)
  }
  // Confirm the written file on disk decodes cleanly and preserves exact verdict/tree/source/axioms/declaration + Alpha + P1 + consumer_row=Cons
  let written_raw = @fs.read_file_to_string(rec_path) catch { _ => "" }
  match @checker.decode_q02_evidence_receipt_json(written_raw) {
    Ok(dec) => {
      if dec.consumer_row != "Cons" ||
        dec.backend != @checker.Lean ||
        dec.result_word != @checker.Proved ||
        dec.tree_sha != tree_live ||
        dec.source_digest != src_dig_live ||
        dec.declaration_name != "M.c" ||
        dec.axioms_audit != Some(["propext", "Quot.sound"]) ||
        dec.uses_any_bindings.length() != 1 ||
        dec.uses_any_bindings[0].selected_member != "Alpha" ||
        dec.uses_any_bindings[0].selected_premises != ["P1"] {
        host_rm_rf(scratch)
        fail("emitted consumer receipt payload unexpected: " + written_raw)
      }
    }
    Err(e) => {
      host_rm_rf(scratch)
      fail("emitted consumer receipt JSON failed decode: " + e)
    }
  }

  // 2. Pin the emitted receipt SHA-256 and validate THAT SAME written file through check_document!
  let (_, rec_sha) = hash_file_on_disk(rec_path)
  let mars_template = mars_pre_emit.replace(
    old="  x-consumer.base-receipt-sha256 \"" + sha_cons_base + "\"\nend",
    new="  x-consumer.base-receipt-sha256 \"" +
      sha_cons_base +
      "\"\n  x-consumer.receipt \"cons_receipt.json\"\n  x-consumer.receipt-sha256 \"__REC_SHA__\"\nend",
  )
  let mars_pinned = mars_template.replace_all(old="__REC_SHA__", new=rec_sha)
  ignore(write_text_checked(mars_path, mars_pinned))
  let doc = @syntax.parse_mars(mars_path, mars_pinned)
  let (base_ctx, _) = build_check_context_full(mars_path, doc, true, None)
  let res_ok = @checker.check_document(doc, {
    ..base_ctx,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })
  let mut cons_cl_ok = ""
  let mut cons_lvl_ok = ""
  let mut cons_prems : Array[String] = []
  for r in res_ok.rows {
    if r.id == "Cons" {
      cons_cl_ok = r.closure
      cons_lvl_ok = r.evidence_level
      if !r.selected_uses_any.is_empty() {
        cons_prems = r.selected_uses_any[0].selected_premises
      }
    }
  }
  if !res_ok.ok ||
    cons_cl_ok != "model-proved" ||
    cons_lvl_ok != "L3" ||
    cons_prems != ["P1"] {
    host_rm_rf(scratch)
    fail(
      "expected issued consumer receipt to credit Cons at L3 with P1, got ok=" +
      res_ok.ok.to_string() +
      " closure=" +
      cons_cl_ok +
      " level=" +
      cons_lvl_ok,
    )
  }

  // 3. Tamper emitted receipt on disk (Alpha -> Beta) -> MUST fail closed with MARS-E087!
  let rec_bad = written_raw.replace(
    old="\"selected_member\":\"Alpha\"",
    new="\"selected_member\":\"Beta\"",
  )
  ignore(write_text_checked(rec_path, rec_bad))
  let (_, bad_sha) = hash_file_on_disk(rec_path)
  let bad_mars = mars_template.replace_all(old="__REC_SHA__", new=bad_sha)
  ignore(write_text_checked(mars_path, bad_mars))
  let doc_bad = @syntax.parse_mars(mars_path, bad_mars)
  let (bad_ctx, _) = build_check_context_full(mars_path, doc_bad, true, None)
  let res_bad = @checker.check_document(doc_bad, {
    ..bad_ctx,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // 4. Tamper consumer_row on disk (Cons -> OtherRow) -> MUST fail closed with MARS-E087!
  let rec_wrong_row = written_raw.replace(
    old="\"consumer_row\":\"Cons\"",
    new="\"consumer_row\":\"OtherRow\"",
  )
  ignore(write_text_checked(rec_path, rec_wrong_row))
  let (_, wrong_row_sha) = hash_file_on_disk(rec_path)
  let wrong_row_mars = mars_template.replace_all(
    old="__REC_SHA__",
    new=wrong_row_sha,
  )
  ignore(write_text_checked(mars_path, wrong_row_mars))
  let doc_wr = @syntax.parse_mars(mars_path, wrong_row_mars)
  let (wr_ctx, _) = build_check_context_full(mars_path, doc_wr, true, None)
  let res_wr = @checker.check_document(doc_wr, {
    ..wr_ctx,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })
  host_rm_rf(scratch)

  let mut saw_e087_bad = false
  for d in res_bad.diagnostics {
    if d.code == "MARS-E087" {
      saw_e087_bad = true
    }
  }
  let mut cons_cl_bad = ""
  for r in res_bad.rows {
    if r.id == "Cons" {
      cons_cl_bad = r.closure
    }
  }
  if res_bad.ok || !saw_e087_bad || cons_cl_bad != "failed" {
    fail(
      "expected tampered emitted receipt to fail with MARS-E087, got ok=" +
      res_bad.ok.to_string() +
      " closure=" +
      cons_cl_bad,
    )
  }
  let mut saw_e087_wr = false
  for d in res_wr.diagnostics {
    if d.code == "MARS-E087" {
      saw_e087_wr = true
    }
  }
  let mut cons_cl_wr = ""
  for r in res_wr.rows {
    if r.id == "Cons" {
      cons_cl_wr = r.closure
    }
  }
  if res_wr.ok || !saw_e087_wr || cons_cl_wr != "failed" {
    fail(
      "expected wrong consumer_row receipt to fail with MARS-E087, got ok=" +
      res_wr.ok.to_string() +
      " closure=" +
      cons_cl_wr,
    )
  }
}

///|
test "W1-03 r3 (Q02-11): zero backing-file fallback (1 or 2 files) and strict rejection of malformed uses_any_bindings" {
  let scratch = match host_mkdtemp("mars-w103-r3-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let valid_bindings_json = @checker.encode_uses_any_bindings_json([
    {
      group_index: 0,
      group_members: ["Beta", "Alpha"],
      selected_member: "Alpha",
      selected_level: @checker.L3,
      selected_premises: ["P1"],
    },
  ])
  let base_rows_src =
    #|trust T_P1:
    #|  admits P1
    #|end
    #|
    #|statement P1:
    #|  status assumed
    #|  lean `True`
    #|end
    #|
    #|requirement Alpha:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `a` SHALL PROVE `a n = n`
    #|  proof lean `M.a`
    #|  witness `M.w_a`
    #|end
    #|
    #|requirement Beta:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `b` SHALL PROVE `b n = n`
    #|  proof lean `M.b`
    #|  witness `M.w_b`
    #|end
    #|

  let rec_omitted = "{\"obligation_id\":\"CONS-OWN\",\"consumer_row\":\"Cons\",\"status\":\"proved\"}\n"
  let rec_second = "{\"obligation_id\":\"OTHER-BACKING\",\"status\":\"proved\",\"uses_any_bindings\":" +
    valid_bindings_json +
    "}\n"
  let p_own = resolve_rel_path(scratch, "cons_own.json")
  let p_sec = resolve_rel_path(scratch, "second_backing.json")
  ignore(write_text_checked(p_own, rec_omitted))
  ignore(write_text_checked(p_sec, rec_second))
  let (_, sha_own) = hash_file_on_disk(p_own)
  let (_, sha_sec) = hash_file_on_disk(p_sec)

  // (b1) ZERO fallback even with a SINGLE backing evidence file carrying valid uses_any_bindings!
  let mars_single_backing =
    $|mars 1.1
    $|module W103SingleBacking version 1.0.0
    $|\{base_rows_src}
    $|requirement Cons:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  USES ANY Beta, Alpha
    $|  subject n : `Nat`
    $|  THE `c` SHALL PROVE `c n = n`
    $|  proof lean `M.c`
    $|  witness `M.w_c`
    $|end
    $|
    $|evidence EvSingleBacking:
    $|  kind conformance
    $|  label derived
    $|  file "second_backing.json" sha256 "\{sha_sec}"
    $|  backs Cons
    $|end
    $|
  let p_single = resolve_rel_path(scratch, "single_backing.mars")
  ignore(write_text_checked(p_single, mars_single_backing))
  let doc_sb = @syntax.parse_mars(p_single, mars_single_backing)
  let (ctx_sb, _) = build_check_context_full(p_single, doc_sb, true, None)
  let res_sb = @checker.check_document(doc_sb, {
    ..ctx_sb,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (b2) Consumer receipt (`x-consumer.receipt`) omits uses_any_bindings alongside a SECOND backing file carrying nonempty bindings!
  let mars_omit_plus_second =
    $|mars 1.1
    $|module W103OmitPlusSecond version 1.0.0
    $|\{base_rows_src}
    $|requirement Cons:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  USES ANY Beta, Alpha
    $|  subject n : `Nat`
    $|  THE `c` SHALL PROVE `c n = n`
    $|  proof lean `M.c`
    $|  witness `M.w_c`
    $|  x-consumer.receipt "cons_own.json"
    $|  x-consumer.receipt-sha256 "\{sha_own}"
    $|end
    $|
    $|evidence EvSecondBacking:
    $|  kind conformance
    $|  label derived
    $|  file "second_backing.json" sha256 "\{sha_sec}"
    $|  backs Cons
    $|end
    $|
  let p_omit2 = resolve_rel_path(scratch, "omit_plus_second.mars")
  ignore(write_text_checked(p_omit2, mars_omit_plus_second))
  let doc_o2 = @syntax.parse_mars(p_omit2, mars_omit_plus_second)
  let (ctx_o2, _) = build_check_context_full(p_omit2, doc_o2, true, None)
  let res_o2 = @checker.check_document(doc_o2, {
    ..ctx_o2,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (c1) Consumer receipt has valid entry PLUS malformed extra entry inside uses_any_bindings!
  let malformed_bindings_json = "[" +
    @checker.encode_uses_any_selection_json({
      group_index: 0,
      group_members: ["Beta", "Alpha"],
      selected_member: "Alpha",
      selected_level: @checker.L3,
      selected_premises: ["P1"],
    }).stringify() +
    ",{\"bad_extra\":123}]"
  let rec_malformed = "{\"obligation_id\":\"CONS-MAL\",\"consumer_row\":\"Cons\",\"status\":\"proved\",\"uses_any_bindings\":" +
    malformed_bindings_json +
    "}\n"
  let p_mal = resolve_rel_path(scratch, "cons_malformed.json")
  ignore(write_text_checked(p_mal, rec_malformed))
  let (_, sha_mal) = hash_file_on_disk(p_mal)
  let mars_mal =
    $|mars 1.1
    $|module W103Malformed version 1.0.0
    $|\{base_rows_src}
    $|requirement Cons:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  USES ANY Beta, Alpha
    $|  subject n : `Nat`
    $|  THE `c` SHALL PROVE `c n = n`
    $|  proof lean `M.c`
    $|  witness `M.w_c`
    $|  x-consumer.receipt "cons_malformed.json"
    $|  x-consumer.receipt-sha256 "\{sha_mal}"
    $|end
    $|
  let p_mal_mars = resolve_rel_path(scratch, "malformed.mars")
  ignore(write_text_checked(p_mal_mars, mars_mal))
  let doc_m = @syntax.parse_mars(p_mal_mars, mars_mal)
  let (ctx_m, _) = build_check_context_full(p_mal_mars, doc_m, true, None)
  let res_m = @checker.check_document(doc_m, {
    ..ctx_m,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (c2) Consumer receipt has non-array uses_any_bindings ("garbage") -> MUST fail closed!
  let rec_nonarr = "{\"obligation_id\":\"CONS-NONARR\",\"consumer_row\":\"Cons\",\"status\":\"proved\",\"uses_any_bindings\":\"garbage\"}\n"
  let p_na = resolve_rel_path(scratch, "cons_nonarr.json")
  ignore(write_text_checked(p_na, rec_nonarr))
  let (_, sha_na) = hash_file_on_disk(p_na)
  let mars_na = mars_mal
    .replace(old="cons_malformed.json", new="cons_nonarr.json")
    .replace(old=sha_mal, new=sha_na)
  let p_na_mars = resolve_rel_path(scratch, "nonarr.mars")
  ignore(write_text_checked(p_na_mars, mars_na))
  let doc_na = @syntax.parse_mars(p_na_mars, mars_na)
  let (ctx_na, _) = build_check_context_full(p_na_mars, doc_na, true, None)
  let res_na = @checker.check_document(doc_na, {
    ..ctx_na,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })
  host_rm_rf(scratch)

  for pair in [
    ("single-backing-no-fallback", res_sb),
    ("omitted-plus-second-backing", res_o2),
    ("malformed-extra-entry", res_m),
    ("non-array-uses-any-bindings", res_na),
  ] {
    let lbl = pair.0
    let rdoc = pair.1
    let mut saw_e087 = false
    for d in rdoc.diagnostics {
      if d.code == "MARS-E087" {
        saw_e087 = true
      }
    }
    let mut cl = ""
    let mut lvl = ""
    for r in rdoc.rows {
      if r.id == "Cons" {
        cl = r.closure
        lvl = r.evidence_level
      }
    }
    if rdoc.ok || !saw_e087 || cl != "failed" || lvl != "L0" {
      fail(
        "W1-03 r3 case '" +
        lbl +
        "' failed check: ok=" +
        rdoc.ok.to_string() +
        " saw_e087=" +
        saw_e087.to_string() +
        " closure=" +
        cl +
        " level=" +
        lvl,
      )
    }
  }
}

///|
test "W1-03 fu CLI (Q02-11): refuse unverified/unaudited/failed consumer emission and enforce consumer_row and receipt-sha256 pin" {
  let scratch = match host_mkdtemp("mars-w103-fu-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let mars_no_groups_path = resolve_rel_path(scratch, "no_groups.mars")
  let no_groups_out = resolve_rel_path(scratch, "no_groups_out.json")
  let mars_no_groups =
    #|mars 1.1
    #|module W103NoGroups version 1.0.0
    #|
    #|requirement PlainFormal:
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `p` SHALL PROVE `p n = n`
    #|  proof lean `M.p`
    #|  witness `M.w_p`
    #|end
    #|
  ignore(write_text_checked(mars_no_groups_path, mars_no_groups))

  // 1. Formal row with NO USES ANY groups and NO verified backend run -> MUST refuse!
  let (ng_rc, _ng_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_no_groups_path, "--row",
    "PlainFormal", "--output", no_groups_out,
  ])
  let ng_exists = @fs.is_file(no_groups_out) catch { _ => false }
  if ng_rc == 0 || ng_exists {
    host_rm_rf(scratch)
    fail(
      "formal row with no USES ANY groups and no backend run MUST NOT emit Proved receipt (rc=" +
      ng_rc.to_string() +
      " exists=" +
      ng_exists.to_string() +
      ")",
    )
  }

  // 2. Unaudited consumer row WITH valid USES ANY members -> MUST NOT emit Proved receipt!
  let mars_cons_path = resolve_rel_path(scratch, "cons_unverified.mars")
  let cons_out = resolve_rel_path(scratch, "cons_unverified_out.json")
  let base_src =
    #|mars 1.1
    #|module W103Fu version 1.0.0
    #|
    #|trust T_P1:
    #|  admits P1
    #|end
    #|
    #|statement P1:
    #|  status assumed
    #|  lean `True`
    #|end
    #|
    #|requirement Alpha:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `a` SHALL PROVE `a n = n`
    #|  proof lean `M.a`
    #|  witness `M.w_a`
    #|end
    #|
    #|requirement Beta:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `b` SHALL PROVE `b n = n`
    #|  proof lean `M.b`
    #|  witness `M.w_b`
    #|end
    #|
    #|requirement Cons:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  USES ANY Beta, Alpha
    #|  subject n : `Nat`
    #|  THE `c` SHALL PROVE `c n = n`
    #|  proof lean `M.c`
    #|  witness `M.w_c`
    #|end
    #|
  ignore(write_text_checked(mars_cons_path, base_src))
  let tree_fu = "tree-fu-neg"
  let src_fu = "2222222222222222222222222222222222222222222222222222222222222222"
  let p_dep_alpha = resolve_rel_path(scratch, "dep_alpha.json")
  let p_dep_beta = resolve_rel_path(scratch, "dep_beta.json")
  let dep_alpha_json = @checker.encode_q02_evidence_receipt_json({
    ..@checker.Q02EvidenceReceipt::default(
      @checker.Lean,
      @checker.Proved,
      tree_fu,
      src_fu,
    ),
    consumer_row: "Alpha",
    declaration_name: "M.a",
    axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
  })
  let dep_beta_json = @checker.encode_q02_evidence_receipt_json({
    ..@checker.Q02EvidenceReceipt::default(
      @checker.Lean,
      @checker.Proved,
      tree_fu,
      src_fu,
    ),
    consumer_row: "Beta",
    declaration_name: "M.b",
    axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
  })
  ignore(write_text_checked(p_dep_alpha, dep_alpha_json + "\n"))
  ignore(write_text_checked(p_dep_beta, dep_beta_json + "\n"))

  // 2a. Forbidden --audited synthesis attempt -> rejected!
  let (aud_rc, _aud_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_cons_path, "--row", "Cons",
    "--output", cons_out, "--audited", "Alpha,Beta,Cons",
  ])
  let aud_exists = @fs.is_file(cons_out) catch { _ => false }
  if aud_rc == 0 || aud_exists {
    host_rm_rf(scratch)
    fail("emit-consumer-receipt MUST reject --audited row-name synthesis")
  }

  // 2b. Unaudited consumer row (valid dep receipts, NO consumer base receipt) -> rejected!
  let (un_rc, _un_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_cons_path, "--row", "Cons",
    "--dep-receipt", "Alpha=" + p_dep_alpha,
    "--dep-receipt", "Beta=" + p_dep_beta,
    "--output", cons_out,
  ])
  let un_exists = @fs.is_file(cons_out) catch { _ => false }
  if un_rc == 0 || un_exists {
    host_rm_rf(scratch)
    fail(
      "unaudited consumer row without base receipt MUST NOT emit Proved receipt (rc=" +
      un_rc.to_string() +
      " exists=" +
      un_exists.to_string() +
      ")",
    )
  }

  // 2c. Consumer with Lean base receipt MISSING axioms_audit (unaudited!) -> rejected!
  let p_cons_unaud = resolve_rel_path(scratch, "cons_unaudited.json")
  ignore(
    write_text_checked(
      p_cons_unaud,
      @checker.encode_q02_evidence_receipt_json({
        ..@checker.Q02EvidenceReceipt::default(
          @checker.Lean,
          @checker.Proved,
          tree_fu,
          src_fu,
        ),
        consumer_row: "Cons",
        declaration_name: "M.c",
      }) +
      "\n",
    ),
  )
  let (ua_rc, _ua_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_cons_path, "--row", "Cons",
    "--base-receipt", p_cons_unaud,
    "--dep-receipt", "Alpha=" + p_dep_alpha,
    "--dep-receipt", "Beta=" + p_dep_beta,
    "--tree", tree_fu, "--source-digest", src_fu,
    "--output", cons_out,
  ])
  if ua_rc == 0 || (@fs.is_file(cons_out) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("consumer base receipt missing axioms_audit MUST NOT emit Proved receipt")
  }

  // 2d. Consumer whose backend FAILED or TIMED OUT -> MUST NOT emit Proved receipt!
  for pair in [
    ("failed", @checker.EvidenceVerdict::Failed),
    ("timeout", @checker.EvidenceVerdict::Timeout),
  ] {
    let p_bad = resolve_rel_path(scratch, "cons_" + pair.0 + ".json")
    ignore(
      write_text_checked(
        p_bad,
        @checker.encode_q02_evidence_receipt_json({
          ..@checker.Q02EvidenceReceipt::default(
            @checker.Lean,
            pair.1,
            tree_fu,
            src_fu,
          ),
          consumer_row: "Cons",
          declaration_name: "M.c",
          axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
        }) +
        "\n",
      ),
    )
    let (bad_rc, _bad_out) = exec_mars_inproc([
      "mars1", "emit-consumer-receipt", mars_cons_path, "--row", "Cons",
      "--base-receipt", p_bad,
      "--dep-receipt", "Alpha=" + p_dep_alpha,
      "--dep-receipt", "Beta=" + p_dep_beta,
      "--tree", tree_fu, "--source-digest", src_fu,
      "--output", cons_out,
    ])
    if bad_rc == 0 || (@fs.is_file(cons_out) catch { _ => false }) {
      host_rm_rf(scratch)
      fail(
        "consumer with non-passing backend verdict '" +
        pair.0 +
        "' MUST NOT emit Proved receipt",
      )
    }
  }

  // 2e-neg. Mismatched declaration (`M.c_verified` for `proof lean \`M.c\``) -> MUST reject with NO output file!
  let p_cons_wrong_decl = resolve_rel_path(scratch, "cons_wrong_decl_base.json")
  let p_cons_wrong_out = resolve_rel_path(scratch, "cons_wrong_decl_out.json")
  ignore(
    write_text_checked(
      p_cons_wrong_decl,
      @checker.encode_q02_evidence_receipt_json({
        ..@checker.Q02EvidenceReceipt::default(
          @checker.Lean,
          @checker.Proved,
          tree_fu,
          src_fu,
        ),
        consumer_row: "Cons",
        declaration_name: "M.c_verified",
        axioms_audit: Some(["propext"]),
      }) +
      "\n",
    ),
  )
  let (wd_rc, _wd_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_cons_path, "--row", "Cons",
    "--base-receipt", p_cons_wrong_decl,
    "--dep-receipt", "Alpha=" + p_dep_alpha,
    "--dep-receipt", "Beta=" + p_dep_beta,
    "--tree", tree_fu, "--source-digest", src_fu,
    "--output", p_cons_wrong_out,
  ])
  if wd_rc == 0 || (@fs.is_file(p_cons_wrong_out) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("mismatched declaration M.c_verified for M.c MUST be rejected with NO output file")
  }

  // 2e. Positive --base-receipt + --dep-receipt emission with matching row/declaration succeeds and preserves exact real fields!
  let p_cons_ok = resolve_rel_path(scratch, "cons_ok_base.json")
  ignore(
    write_text_checked(
      p_cons_ok,
      @checker.encode_q02_evidence_receipt_json({
        ..@checker.Q02EvidenceReceipt::default(
          @checker.Lean,
          @checker.Proved,
          tree_fu,
          src_fu,
        ),
        consumer_row: "Cons",
        declaration_name: "M.c",
        axioms_audit: Some(["propext"]),
      }) +
      "\n",
    ),
  )
  let p_cons_emitted = resolve_rel_path(scratch, "cons_ok_emitted.json")
  let (ok_emit_rc, ok_emit_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_cons_path, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--dep-receipt", "Alpha=" + p_dep_alpha,
    "--dep-receipt", "Beta=" + p_dep_beta,
    "--tree", tree_fu, "--source-digest", src_fu,
    "--output", p_cons_emitted,
  ])
  if ok_emit_rc != 0 {
    host_rm_rf(scratch)
    fail("valid --base-receipt/--dep-receipt emission failed: " + ok_emit_out)
  }
  let ok_raw = @fs.read_file_to_string(p_cons_emitted) catch { _ => "" }
  match @checker.decode_q02_evidence_receipt_json(ok_raw) {
    Ok(dec) =>
      if dec.consumer_row != "Cons" ||
        dec.result_word != @checker.Proved ||
        dec.tree_sha != tree_fu ||
        dec.source_digest != src_fu ||
        dec.declaration_name != "M.c" ||
        dec.axioms_audit != Some(["propext"]) ||
        dec.uses_any_bindings.length() != 1 ||
        dec.uses_any_bindings[0].selected_member != "Alpha" ||
        dec.uses_any_bindings[0].selected_premises != ["P1"] {
        host_rm_rf(scratch)
        fail("positive --base-receipt emission lost real receipt fields: " + ok_raw)
      }
    Err(e) => {
      host_rm_rf(scratch)
      fail("positive emitted receipt failed decode: " + e)
    }
  }

  // 3. Intake checks on check_document:
  // (a) Empty consumer_row ("") with valid uses_any_bindings -> MUST reject with MARS-E087 + failed/L0!
  let valid_rec_json = @checker.encode_q02_evidence_receipt_json({
    ..@checker.Q02EvidenceReceipt::default(
      @checker.Lean,
      @checker.Proved,
      "tree-fu-pin",
      "src-fu-pin",
    ),
    declaration_name: "M.c",
    axioms_audit: Some(["propext", "Quot.sound"]),
    consumer_row: "Cons",
    uses_any_bindings: [
      {
        group_index: 0,
        group_members: ["Beta", "Alpha"],
        selected_member: "Alpha",
        selected_level: @checker.L3,
        selected_premises: ["P1"],
      },
    ],
  })
  let empty_row_json = valid_rec_json.replace(
    old="\"consumer_row\":\"Cons\",",
    new="",
  )
  let p_empty_rec = resolve_rel_path(scratch, "empty_row.json")
  ignore(write_text_checked(p_empty_rec, empty_row_json + "\n"))
  let (_, sha_empty_rec) = hash_file_on_disk(p_empty_rec)
  let mars_empty_row =
    $|\{base_src}
  let mars_empty_pinned = mars_empty_row.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.receipt \"empty_row.json\"\n  x-consumer.receipt-sha256 \"" +
      sha_empty_rec +
      "\"\nend",
  )
  let p_mars_empty = resolve_rel_path(scratch, "empty_row.mars")
  ignore(write_text_checked(p_mars_empty, mars_empty_pinned))
  let doc_er = @syntax.parse_mars(p_mars_empty, mars_empty_pinned)
  let (ctx_er, _) = build_check_context_full(p_mars_empty, doc_er, true, None)
  let res_er = @checker.check_document(doc_er, {
    ..ctx_er,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (b) Pin test: modify x-consumer.receipt bytes on disk WITHOUT changing x-consumer.receipt-sha256 -> fail closed (MARS-E087, failed, L0)!
  let p_pin_rec = resolve_rel_path(scratch, "pinned_cons.json")
  ignore(write_text_checked(p_pin_rec, valid_rec_json + "\n"))
  let (_, sha_orig) = hash_file_on_disk(p_pin_rec)
  let mars_pinned = base_src.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.receipt \"pinned_cons.json\"\n  x-consumer.receipt-sha256 \"" +
      sha_orig +
      "\"\nend",
  )
  let p_mars_pin = resolve_rel_path(scratch, "pin_test.mars")
  ignore(write_text_checked(p_mars_pin, mars_pinned))
  // Mutate file bytes (trailing space + newline) WITHOUT updating x-consumer.receipt-sha256!
  ignore(write_text_checked(p_pin_rec, valid_rec_json + " \n"))
  let doc_pin = @syntax.parse_mars(p_mars_pin, mars_pinned)
  let (ctx_pin, _) = build_check_context_full(p_mars_pin, doc_pin, false, None)
  let res_pin = @checker.check_document(doc_pin, {
    ..ctx_pin,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (c) Missing x-consumer.receipt-sha256 when x-consumer.receipt is used -> fail closed (MARS-E087, failed, L0)!
  let mars_no_pin = base_src.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.receipt \"pinned_cons.json\"\nend",
  )
  let p_mars_nopin = resolve_rel_path(scratch, "no_pin.mars")
  ignore(write_text_checked(p_mars_nopin, mars_no_pin))
  let doc_np = @syntax.parse_mars(p_mars_nopin, mars_no_pin)
  let (ctx_np, _) = build_check_context_full(p_mars_nopin, doc_np, true, None)
  let res_np = @checker.check_document(doc_np, {
    ..ctx_np,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (d) Malformed x-consumer.receipt-sha256 -> fail closed (MARS-E087, failed, L0)!
  let mars_mal_pin = base_src.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.receipt \"pinned_cons.json\"\n  x-consumer.receipt-sha256 \"not-a-hex\"\nend",
  )
  let p_mars_malpin = resolve_rel_path(scratch, "mal_pin.mars")
  ignore(write_text_checked(p_mars_malpin, mars_mal_pin))
  let doc_mp = @syntax.parse_mars(p_mars_malpin, mars_mal_pin)
  let (ctx_mp, _) = build_check_context_full(p_mars_malpin, doc_mp, true, None)
  let res_mp = @checker.check_document(doc_mp, {
    ..ctx_mp,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (e) Pinned x-consumer.receipt carrying non-passing Q02 result_word ("failed") -> fail closed (MARS-E087, failed, L0)!
  let failed_rec_json = valid_rec_json.replace(
    old="\"result_word\":\"proved\"",
    new="\"result_word\":\"failed\"",
  )
  let p_failed_rec = resolve_rel_path(scratch, "failed_cons_intake.json")
  ignore(write_text_checked(p_failed_rec, failed_rec_json + "\n"))
  let (_, sha_failed_rec) = hash_file_on_disk(p_failed_rec)
  let mars_failed_intake = base_src.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.receipt \"failed_cons_intake.json\"\n  x-consumer.receipt-sha256 \"" +
      sha_failed_rec +
      "\"\nend",
  )
  let p_mars_fi = resolve_rel_path(scratch, "failed_intake.mars")
  ignore(write_text_checked(p_mars_fi, mars_failed_intake))
  let doc_fi = @syntax.parse_mars(p_mars_fi, mars_failed_intake)
  let (ctx_fi, _) = build_check_context_full(p_mars_fi, doc_fi, true, None)
  let res_fi = @checker.check_document(doc_fi, {
    ..ctx_fi,
    audited_rows: ["Alpha", "Beta", "Cons"],
  })

  // (f) Document with failing check (mismatched x-consumer.base-receipt-sha256) -> emit-consumer-receipt MUST refuse!
  let mars_bad_doc = base_src.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.base-receipt \"cons_ok_base.json\"\n  x-consumer.base-receipt-sha256 \"0000000000000000000000000000000000000000000000000000000000000000\"\nend",
  )
  let p_mars_baddoc = resolve_rel_path(scratch, "bad_doc.mars")
  let p_baddoc_out = resolve_rel_path(scratch, "bad_doc_out.json")
  ignore(write_text_checked(p_mars_baddoc, mars_bad_doc))
  let (bd_rc, _bd_out) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", p_mars_baddoc, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--dep-receipt", "Alpha=" + p_dep_alpha,
    "--dep-receipt", "Beta=" + p_dep_beta,
    "--output", p_baddoc_out,
  ])
  if bd_rc == 0 || (@fs.is_file(p_baddoc_out) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("emit-consumer-receipt MUST refuse when check_document fails (res.ok == false)")
  }
  host_rm_rf(scratch)

  for item in [
    ("empty-consumer-row", res_er, "failed"),
    ("modified-bytes-stale-pin", res_pin, "stale-source"),
    ("missing-receipt-sha256", res_np, "failed"),
    ("malformed-receipt-sha256", res_mp, "failed"),
    ("failed-q02-receipt-intake", res_fi, "failed"),
  ] {
    let lbl = item.0
    let rdoc = item.1
    let want_cl = item.2
    let mut saw_e087 = false
    for d in rdoc.diagnostics {
      if d.code == "MARS-E087" {
        saw_e087 = true
      }
    }
    let mut cl = ""
    let mut lvl = ""
    for r in rdoc.rows {
      if r.id == "Cons" {
        cl = r.closure
        lvl = r.evidence_level
      }
    }
    if rdoc.ok || !saw_e087 || cl != want_cl || lvl != "L0" {
      fail(
        "W1-03 fu intake case '" +
        lbl +
        "' failed check: ok=" +
        rdoc.ok.to_string() +
        " saw_e087=" +
        saw_e087.to_string() +
        " closure=" +
        cl +
        " want=" +
        want_cl +
        " level=" +
        lvl,
      )
    }
  }
}

///|
test "W1-03 fu2 CLI (Q02-11): reject mismatched declaration, empty consumer_row, reused unbound dep receipt, and stale tree/source with omitted flags" {
  let scratch = match host_mkdtemp("mars-w103-fu2-") {
    Some(d) => d
    None => fail("mkdtemp failed")
  }
  let mars_path = resolve_rel_path(scratch, "cons_fu2.mars")
  let mars_src =
    #|mars 1.1
    #|module W103Fu2Cli version 1.0.0
    #|
    #|trust T_P1:
    #|  admits P1
    #|end
    #|
    #|statement P1:
    #|  status assumed
    #|  lean `True`
    #|end
    #|
    #|requirement Alpha:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `a` SHALL PROVE `a n = n`
    #|  proof lean `M.a`
    #|  witness `M.w_a`
    #|end
    #|
    #|requirement Beta:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `b` SHALL PROVE `b n = n`
    #|  proof lean `M.b`
    #|  witness `M.w_b`
    #|end
    #|
    #|requirement Cons:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  USES ANY Beta, Alpha
    #|  subject n : `Nat`
    #|  THE `c` SHALL PROVE `c n = n`
    #|  proof lean `M.c`
    #|  witness `M.w_c`
    #|end
    #|
  ignore(write_text_checked(mars_path, mars_src))
  let (mars_hash_ok, mars_sha) = hash_file_on_disk(mars_path)
  if !mars_hash_ok || mars_sha == "" {
    host_rm_rf(scratch)
    fail("failed to hash cons_fu2.mars")
  }
  let tree_exp = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

  let mk_rec = fn(
    row : String,
    decl : String,
    tree_v : String,
    src_v : String,
  ) -> String {
    @checker.encode_q02_evidence_receipt_json({
      ..@checker.Q02EvidenceReceipt::default(
        @checker.Lean,
        @checker.Proved,
        tree_v,
        src_v,
      ),
      consumer_row: row,
      declaration_name: decl,
      axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
    }) +
    "\n"
  }

  let p_alpha_ok = resolve_rel_path(scratch, "alpha_ok.json")
  let p_beta_ok = resolve_rel_path(scratch, "beta_ok.json")
  let p_cons_ok = resolve_rel_path(scratch, "cons_ok.json")
  ignore(write_text_checked(p_alpha_ok, mk_rec("Alpha", "M.a", tree_exp, mars_sha)))
  ignore(write_text_checked(p_beta_ok, mk_rec("Beta", "M.b", tree_exp, mars_sha)))
  ignore(write_text_checked(p_cons_ok, mk_rec("Cons", "M.c", tree_exp, mars_sha)))

  // Case 1: Mismatched declaration (`M.c_verified` and `M.Cons` for `proof lean \`M.c\``) -> MUST fail with NO output file!
  for bad_decl in ["M.c_verified", "M.Cons", ""] {
    let p_bad_decl = resolve_rel_path(scratch, "cons_bad_decl.json")
    let p_out = resolve_rel_path(scratch, "out_bad_decl.json")
    ignore(write_text_checked(p_bad_decl, mk_rec("Cons", bad_decl, tree_exp, mars_sha)))
    let (rc, out) = exec_mars_inproc([
      "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons",
      "--base-receipt", p_bad_decl,
      "--dep-receipt", "Alpha=" + p_alpha_ok,
      "--dep-receipt", "Beta=" + p_beta_ok,
      "--tree", tree_exp, "--source-digest", mars_sha,
      "--output", p_out,
    ])
    let exists = @fs.is_file(p_out) catch { _ => false }
    if rc == 0 || exists {
      host_rm_rf(scratch)
      fail(
        "expected mismatched declaration '" +
        bad_decl +
        "' for M.c to be rejected with no output file (rc=" +
        rc.to_string() +
        " exists=" +
        exists.to_string() +
        " out=" +
        out +
        ")",
      )
    }
  }

  // Case 2: Empty consumer_row ("") on base receipt -> MUST fail with NO output file!
  let p_cons_empty_row = resolve_rel_path(scratch, "cons_empty_row.json")
  let p_out_empty = resolve_rel_path(scratch, "out_empty_row.json")
  ignore(write_text_checked(p_cons_empty_row, mk_rec("", "M.c", tree_exp, mars_sha)))
  let (rc_er, out_er) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons",
    "--base-receipt", p_cons_empty_row,
    "--dep-receipt", "Alpha=" + p_alpha_ok,
    "--dep-receipt", "Beta=" + p_beta_ok,
    "--tree", tree_exp, "--source-digest", mars_sha,
    "--output", p_out_empty,
  ])
  if rc_er == 0 || (@fs.is_file(p_out_empty) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected empty consumer_row on base receipt to fail with no output (out=" + out_er + ")")
  }

  // Case 3a: Reusing ONE unbound receipt (empty consumer_row) for Alpha and Beta -> MUST fail with NO output file!
  let p_unbound_dep = resolve_rel_path(scratch, "dep_unbound.json")
  let p_out_reuse1 = resolve_rel_path(scratch, "out_reuse_unbound.json")
  ignore(write_text_checked(p_unbound_dep, mk_rec("", "M.a", tree_exp, mars_sha)))
  let (rc_ru1, out_ru1) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--dep-receipt", "Alpha=" + p_unbound_dep,
    "--dep-receipt", "Beta=" + p_unbound_dep,
    "--tree", tree_exp, "--source-digest", mars_sha,
    "--output", p_out_reuse1,
  ])
  if rc_ru1 == 0 || (@fs.is_file(p_out_reuse1) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected reused unbound dep receipt for Alpha/Beta to fail with no output (out=" + out_ru1 + ")")
  }

  // Case 3b: Reusing Alpha's bound receipt for Beta -> MUST fail with NO output file!
  let p_out_reuse2 = resolve_rel_path(scratch, "out_reuse_alpha.json")
  let (rc_ru2, out_ru2) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--dep-receipt", "Alpha=" + p_alpha_ok,
    "--dep-receipt", "Beta=" + p_alpha_ok,
    "--tree", tree_exp, "--source-digest", mars_sha,
    "--output", p_out_reuse2,
  ])
  if rc_ru2 == 0 || (@fs.is_file(p_out_reuse2) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected Alpha's receipt reused on Beta to fail with no output (out=" + out_ru2 + ")")
  }

  // Case 4a: Outside a git repo with --tree omitted -> MUST fail closed (NEVER copy receipt.tree_sha)!
  let p_out_notree = resolve_rel_path(scratch, "out_notree.json")
  let (rc_nt, out_nt) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--dep-receipt", "Alpha=" + p_alpha_ok,
    "--dep-receipt", "Beta=" + p_beta_ok,
    "--output", p_out_notree,
  ])
  if rc_nt == 0 || (@fs.is_file(p_out_notree) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected omitted --tree outside git repo to fail closed (out=" + out_nt + ")")
  }

  // Case 4b: Inside a real git repo with BOTH --tree and --source-digest omitted:
  //   - bogus/stale tree_sha -> MUST fail with NO output file!
  //   - bogus/stale source_digest -> MUST fail with NO output file!
  //   - exact live git HEAD^{tree} + exact hash_file_on_disk(mars_path) -> SUCCEEDS!
  let git_dir = resolve_rel_path(scratch, "git_repo")
  ignore(host_mkdir_p(git_dir))
  let git_mars = resolve_rel_path(git_dir, "cons_git.mars")
  ignore(write_text_checked(git_mars, mars_src))
  let (gi_rc, _, _) = run_capture(["git", "-C", git_dir, "init", "-q"], git_dir, [])
  let (ga_rc, _, _) = run_capture(["git", "-C", git_dir, "add", "cons_git.mars"], git_dir, [])
  let (gc_rc, _, _) = run_capture(
    [
      "git", "-C", git_dir, "-c", "user.name=Charles Hoskinson", "-c",
      "user.email=charles.hoskinson@gmail.com", "-c", "commit.gpgsign=false",
      "commit", "-q", "-m", "init",
    ],
    git_dir,
    [],
  )
  let (gt_rc, gt_out, _) = run_capture(
    ["git", "-C", git_dir, "rev-parse", "--verify", "--quiet", "HEAD^{tree}"],
    git_dir,
    [],
  )
  let live_git_tree = trim_str(bytes_to_string_lossy(gt_out))
  if gi_rc != 0 || ga_rc != 0 || gc_rc != 0 || gt_rc != 0 || live_git_tree == "" {
    host_rm_rf(scratch)
    fail("failed to set up local git test repo for independent tree verification")
  }
  let (_, git_mars_sha) = hash_file_on_disk(git_mars)

  // Stale/bogus tree_sha with --tree and --source-digest omitted -> MUST fail!
  let p_stale_tree_a = resolve_rel_path(scratch, "st_tree_a.json")
  let p_stale_tree_c = resolve_rel_path(scratch, "st_tree_c.json")
  let p_out_st_tree = resolve_rel_path(scratch, "out_stale_tree.json")
  ignore(write_text_checked(p_stale_tree_a, mk_rec("Alpha", "M.a", "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef", git_mars_sha)))
  ignore(write_text_checked(p_stale_tree_c, mk_rec("Cons", "M.c", "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef", git_mars_sha)))
  let (rc_stt, out_stt) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", git_mars, "--row", "Cons",
    "--base-receipt", p_stale_tree_c,
    "--dep-receipt", "Alpha=" + p_stale_tree_a,
    "--output", p_out_st_tree,
  ])
  if rc_stt == 0 || (@fs.is_file(p_out_st_tree) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected bogus tree_sha with omitted --tree to fail closed against live git tree (out=" + out_stt + ")")
  }

  // Stale/bogus source_digest with --tree and --source-digest omitted -> MUST fail!
  let p_stale_src_a = resolve_rel_path(scratch, "st_src_a.json")
  let p_stale_src_c = resolve_rel_path(scratch, "st_src_c.json")
  let p_out_st_src = resolve_rel_path(scratch, "out_stale_src.json")
  ignore(write_text_checked(p_stale_src_a, mk_rec("Alpha", "M.a", live_git_tree, "9999999999999999999999999999999999999999999999999999999999999999")))
  ignore(write_text_checked(p_stale_src_c, mk_rec("Cons", "M.c", live_git_tree, "9999999999999999999999999999999999999999999999999999999999999999")))
  let (rc_sts, out_sts) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", git_mars, "--row", "Cons",
    "--base-receipt", p_stale_src_c,
    "--dep-receipt", "Alpha=" + p_stale_src_a,
    "--output", p_out_st_src,
  ])
  if rc_sts == 0 || (@fs.is_file(p_out_st_src) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected bogus source_digest with omitted --source-digest to fail closed against disk SHA-256 (out=" + out_sts + ")")
  }

  // Matching live git tree + live mars file SHA-256 with BOTH --tree and --source-digest omitted -> SUCCEEDS!
  let p_live_a = resolve_rel_path(scratch, "live_a.json")
  let p_live_b = resolve_rel_path(scratch, "live_b.json")
  let p_live_c = resolve_rel_path(scratch, "live_c.json")
  let p_out_live = resolve_rel_path(scratch, "out_live_ok.json")
  ignore(write_text_checked(p_live_a, mk_rec("Alpha", "M.a", live_git_tree, git_mars_sha)))
  ignore(write_text_checked(p_live_b, mk_rec("Beta", "M.b", live_git_tree, git_mars_sha)))
  ignore(write_text_checked(p_live_c, mk_rec("Cons", "M.c", live_git_tree, git_mars_sha)))
  let (rc_live, out_live) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", git_mars, "--row", "Cons",
    "--base-receipt", p_live_c,
    "--dep-receipt", "Alpha=" + p_live_a,
    "--dep-receipt", "Beta=" + p_live_b,
    "--output", p_out_live,
  ])
  if rc_live != 0 || !(@fs.is_file(p_out_live) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected live independent git tree + disk sha256 emission to succeed (rc=" + rc_live.to_string() + " out=" + out_live + ")")
  }
  let live_raw = @fs.read_file_to_string(p_out_live) catch { _ => "" }
  match @checker.decode_q02_evidence_receipt_json(live_raw) {
    Ok(dec) =>
      if dec.consumer_row != "Cons" ||
        dec.declaration_name != "M.c" ||
        dec.tree_sha != live_git_tree ||
        dec.source_digest != git_mars_sha ||
        dec.uses_any_bindings.length() != 1 ||
        dec.uses_any_bindings[0].selected_member != "Alpha" ||
        dec.uses_any_bindings[0].selected_premises != ["P1"] {
        host_rm_rf(scratch)
        fail("live independent emitted receipt mismatch: " + live_raw)
      }
    Err(e) => {
      host_rm_rf(scratch)
      fail("live emitted receipt decode failed: " + e)
    }
  }
  // Case 5: Single-row `evidence` block with empty consumer_row MUST NOT back Alpha (removed backed_cnt==1 fallback)!
  let p_ev_unbound = resolve_rel_path(scratch, "ev_unbound_alpha.json")
  ignore(write_text_checked(p_ev_unbound, mk_rec("", "M.a", tree_exp, mars_sha)))
  let (_, sha_ev_unb) = hash_file_on_disk(p_ev_unbound)
  let mars_ev_src = mars_src +
    "\nevidence EvAlphaUnbound:\n" +
    "  kind conformance\n" +
    "  label derived\n" +
    "  file \"ev_unbound_alpha.json\" sha256 \"" +
    sha_ev_unb +
    "\"\n" +
    "  backs Alpha\n" +
    "end\n"
  let p_mars_ev = resolve_rel_path(scratch, "cons_ev_unbound.mars")
  let p_out_ev = resolve_rel_path(scratch, "out_ev_unbound.json")
  ignore(write_text_checked(p_mars_ev, mars_ev_src))
  let (rc_ev, out_ev) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", p_mars_ev, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--tree", tree_exp, "--source-digest", mars_sha,
    "--output", p_out_ev,
  ])
  if rc_ev == 0 || (@fs.is_file(p_out_ev) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected single-row evidence block with empty consumer_row to be rejected (out=" + out_ev + ")")
  }

  // Case 6: Dependency declaration mismatch (Alpha receipt has consumer_row="Alpha" but declaration_name="M.a_wrong") -> MUST fail!
  let p_alpha_wrong_decl = resolve_rel_path(scratch, "alpha_wrong_decl.json")
  let p_out_dep_decl = resolve_rel_path(scratch, "out_dep_decl.json")
  ignore(write_text_checked(p_alpha_wrong_decl, mk_rec("Alpha", "M.a_wrong", tree_exp, mars_sha)))
  let (rc_dd, out_dd) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", mars_path, "--row", "Cons",
    "--base-receipt", p_cons_ok,
    "--dep-receipt", "Alpha=" + p_alpha_wrong_decl,
    "--dep-receipt", "Beta=" + p_beta_ok,
    "--tree", tree_exp, "--source-digest", mars_sha,
    "--output", p_out_dep_decl,
  ])
  if rc_dd == 0 || (@fs.is_file(p_out_dep_decl) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected dependency declaration mismatch to fail with no output (out=" + out_dd + ")")
  }

  // Case 7: DrWatt covered requirements resolve independent live statement digest (omitted --source-digest)!
  let dw_dir = resolve_rel_path(scratch, "drwatt_case")
  ignore(host_mkdir_p(dw_dir))
  let uid_a = "10000000-0000-4000-a000-000000000011"
  let uid_b = "10000000-0000-4000-a000-000000000012"
  let uid_c = "10000000-0000-4000-a000-000000000013"
  let stmt_a = "The prover shall verify property A."
  let stmt_b = "The prover shall verify property B."
  let stmt_c = "The consumer shall verify property C."
  let dig_a = compute_drwatt_statement_digest(stmt_a)
  let dig_b = compute_drwatt_statement_digest(stmt_b)
  let dig_c = compute_drwatt_statement_digest(stmt_c)
  let req_json = "{\"version\":1,\"requirements\":[" +
    "{\"id\":\"REQ-A\",\"uid\":\"" + uid_a + "\",\"statement\":\"" + stmt_a + "\",\"statement_digest\":\"" + dig_a + "\"}," +
    "{\"id\":\"REQ-B\",\"uid\":\"" + uid_b + "\",\"statement\":\"" + stmt_b + "\",\"statement_digest\":\"" + dig_b + "\"}," +
    "{\"id\":\"REQ-C\",\"uid\":\"" + uid_c + "\",\"statement\":\"" + stmt_c + "\",\"statement_digest\":\"" + dig_c + "\"}" +
    "]}\n"
  ignore(write_text_checked(resolve_rel_path(dw_dir, "requirements.json"), req_json))
  let dw_mars = resolve_rel_path(dw_dir, "dw_cons.mars")
  let dw_src =
    $|mars 1.1
    $|module W103Fu2DrWatt version 1.0.0
    $|source drwatt "requirements.json"
    $|
    $|trust T_P1:
    $|  admits P1
    $|end
    $|
    $|statement P1:
    $|  status assumed
    $|  lean `True`
    $|end
    $|
    $|requirement Alpha:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  subject n : `Nat`
    $|  THE `a` SHALL PROVE `a n = n`
    $|  proof lean `M.a`
    $|  witness `M.w_a`
    $|  covers "\{uid_a}" digest "\{dig_a}"
    $|end
    $|
    $|requirement Beta:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  subject n : `Nat`
    $|  THE `b` SHALL PROVE `b n = n`
    $|  proof lean `M.b`
    $|  witness `M.w_b`
    $|  covers "\{uid_b}" digest "\{dig_b}"
    $|end
    $|
    $|requirement Cons:
    $|  trust T_P1
    $|  GIVEN P1
    $|  status stubbed
    $|  scope model
    $|  USES ANY Beta, Alpha
    $|  subject n : `Nat`
    $|  THE `c` SHALL PROVE `c n = n`
    $|  proof lean `M.c`
    $|  witness `M.w_c`
    $|  covers "\{uid_c}" digest "\{dig_c}"
    $|end
    $|
  ignore(write_text_checked(dw_mars, dw_src))
  let p_dw_a_ok = resolve_rel_path(dw_dir, "dw_a_ok.json")
  let p_dw_b_ok = resolve_rel_path(dw_dir, "dw_b_ok.json")
  let p_dw_c_ok = resolve_rel_path(dw_dir, "dw_c_ok.json")
  let p_dw_c_stale = resolve_rel_path(dw_dir, "dw_c_stale.json")
  let p_dw_out_stale = resolve_rel_path(dw_dir, "dw_out_stale.json")
  let p_dw_out_conflict = resolve_rel_path(dw_dir, "dw_out_conflict.json")
  let p_dw_out_ok = resolve_rel_path(dw_dir, "dw_out_ok.json")
  ignore(write_text_checked(p_dw_a_ok, mk_rec("Alpha", "M.a", tree_exp, dig_a)))
  ignore(write_text_checked(p_dw_b_ok, mk_rec("Beta", "M.b", tree_exp, dig_b)))
  ignore(write_text_checked(p_dw_c_ok, mk_rec("Cons", "M.c", tree_exp, dig_c)))
  ignore(write_text_checked(p_dw_c_stale, mk_rec("Cons", "M.c", tree_exp, "sha256-ears-utf8-v1:0000000000000000000000000000000000000000000000000000000000000000")))

  // 7a. Stale receipt source_digest against live DrWatt digest with --source-digest omitted -> MUST fail!
  let (rc_dws, out_dws) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", dw_mars, "--row", "Cons",
    "--base-receipt", p_dw_c_stale,
    "--dep-receipt", "Alpha=" + p_dw_a_ok,
    "--dep-receipt", "Beta=" + p_dw_b_ok,
    "--tree", tree_exp,
    "--output", p_dw_out_stale,
  ])
  if rc_dws == 0 ||
    (@fs.is_file(p_dw_out_stale) catch { _ => false }) ||
    !out_dws.contains("not current for tree/source digest") {
    host_rm_rf(scratch)
    fail("expected stale receipt against live DrWatt digest to fail (out=" + out_dws + ")")
  }

  // 7b. Explicit --source-digest conflicting with live DrWatt digest -> MUST fail!
  let (rc_dwc, out_dwc) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", dw_mars, "--row", "Cons",
    "--base-receipt", p_dw_c_ok,
    "--dep-receipt", "Alpha=" + p_dw_a_ok,
    "--dep-receipt", "Beta=" + p_dw_b_ok,
    "--tree", tree_exp,
    "--source-digest", "sha256-ears-utf8-v1:ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    "--output", p_dw_out_conflict,
  ])
  if rc_dwc == 0 ||
    (@fs.is_file(p_dw_out_conflict) catch { _ => false }) ||
    !out_dwc.contains("disagrees with live covered source digest") {
    host_rm_rf(scratch)
    fail("expected conflicting --source-digest against live DrWatt digest to fail (out=" + out_dwc + ")")
  }

  // 7c. Matching live DrWatt digests for Alpha (dig_a), Beta (dig_b), and Cons (dig_c) with --source-digest omitted -> SUCCEEDS!
  let (rc_dwo, out_dwo) = exec_mars_inproc([
    "mars1", "emit-consumer-receipt", dw_mars, "--row", "Cons",
    "--base-receipt", p_dw_c_ok,
    "--dep-receipt", "Alpha=" + p_dw_a_ok,
    "--dep-receipt", "Beta=" + p_dw_b_ok,
    "--tree", tree_exp,
    "--output", p_dw_out_ok,
  ])
  if rc_dwo != 0 || !(@fs.is_file(p_dw_out_ok) catch { _ => false }) {
    host_rm_rf(scratch)
    fail("expected matching live DrWatt digest emission to succeed (rc=" + rc_dwo.to_string() + " out=" + out_dwo + ")")
  }

  // Case 8: `mars1 check --fresh` (even WITHOUT audited_rows) rejects a pinned x-consumer.receipt carrying mismatched declaration `M.c_verified`!
  let p_bad_pinned = resolve_rel_path(scratch, "cons_bad_decl_pinned.json")
  ignore(
    write_text_checked(
      p_bad_pinned,
      @checker.encode_q02_evidence_receipt_json({
        ..@checker.Q02EvidenceReceipt::default(
          @checker.Lean,
          @checker.Proved,
          tree_exp,
          mars_sha,
        ),
        consumer_row: "Cons",
        declaration_name: "M.c_verified",
        axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
        uses_any_bindings: [
          {
            group_index: 0,
            group_members: ["Beta", "Alpha"],
            selected_member: "Alpha",
            selected_level: @checker.L3,
            selected_premises: ["P1"],
          },
        ],
      }) +
      "\n",
    ),
  )
  let (_, sha_bad_pinned) = hash_file_on_disk(p_bad_pinned)
  let mars_bad_decl_check = mars_src.replace(
    old="  witness `M.w_c`\nend",
    new="  witness `M.w_c`\n  x-consumer.receipt \"cons_bad_decl_pinned.json\"\n  x-consumer.receipt-sha256 \"" +
      sha_bad_pinned +
      "\"\nend",
  )
  let p_mars_bad_decl = resolve_rel_path(scratch, "cons_bad_decl_check.mars")
  ignore(write_text_checked(p_mars_bad_decl, mars_bad_decl_check))
  let (chk_bad_rc, chk_bad_out) = exec_mars_inproc([
    "mars1", "check", p_mars_bad_decl, "--fresh",
  ])
  if chk_bad_rc == 0 || !chk_bad_out.contains("MARS-E087") {
    host_rm_rf(scratch)
    fail(
      "expected `mars1 check --fresh` to reject mismatched declaration M.c_verified with MARS-E087 (rc=" +
      chk_bad_rc.to_string() +
      " out=" +
      chk_bad_out +
      ")",
    )
  }
  host_rm_rf(scratch)
}

///|
test "W1-03 fu3 CLI (Q02-11): rm_resolve_git_tree_oid handles nested relative directories without doubling cwd" {
  // From libs/mars cwd, "src/checker" and "src/checker/proofs" are nested relative paths
  // whose doubled form ("src/checker/src/checker") does NOT exist.
  let root_tree = match rm_resolve_git_tree_oid(".") {
    Ok(t) => t
    Err(e) => fail("rm_resolve_git_tree_oid(\".\") failed: " + e)
  }
  let nested_1 = match rm_resolve_git_tree_oid("src/checker") {
    Ok(t) => t
    Err(e) => fail("rm_resolve_git_tree_oid(\"src/checker\") failed: " + e)
  }
  let nested_2 = match rm_resolve_git_tree_oid("src/checker/proofs") {
    Ok(t) => t
    Err(e) =>
      fail("rm_resolve_git_tree_oid(\"src/checker/proofs\") failed: " + e)
  }
  if nested_1 != root_tree || nested_2 != root_tree {
    fail(
      "nested relative git tree mismatch: root=" +
      root_tree +
      " nested_1=" +
      nested_1 +
      " nested_2=" +
      nested_2,
    )
  }
  // A non-existent nested relative path MUST still fail closed.
  match rm_resolve_git_tree_oid("src/nonexistent_nested_dir_w103_fu3") {
    Ok(t) =>
      fail(
        "expected non-existent nested relative directory to fail closed, got " +
        t,
      )
    Err(_) => ()
  }
}
