///|
/// Live `self-test` subcommand executing the full Sec 20 benchmark & E2E verification test suite
/// natively (replaces `benchmark/test_benchmark.py` with zero Python!).

///|
fn st_obs(
  arm : String,
  task_id : String,
  seed : Int,
  uncached_tokens : Int,
  cached_tokens? : Int = 0,
  retrieval_wall_ms? : Double = 20.0,
  validation_wall_ms? : Double = 30.0,
  retrieval_cpu_ms? : Double = 10.0,
  accepted? : Bool = true,
  hidden_passed? : Bool = true,
  review_min? : Double = 0.2,
  recall? : Double = 0.95,
) -> @bench.TaskObservation {
  let total_est = uncached_tokens + cached_tokens
  let prefix_bytes = @bench.round_to_int(cached_tokens.to_double() * @bench.bytes_per_token_heuristic)
  let total_bytes = @bench.round_to_int(total_est.to_double() * @bench.bytes_per_token_heuristic)
  {
    arm,
    workload: "warm_repeated",
    task_id,
    task_kind: "signature_migration",
    seed,
    repo_digest: "sha256:selftest",
    retrieval_payload_bytes: total_bytes,
    retrieval_shared_prefix_bytes: prefix_bytes,
    retrieval_wall_ms,
    retrieval_cpu_ms,
    index_amortized_ms: 5.0,
    storage_bytes: 4096,
    retrieval_precision: 0.95,
    retrieval_recall: recall,
    missed_dependencies: 0,
    retrieved_items_count: 6,
    retrieval_estimated_tokens: total_est,
    shared_prefix_estimated_tokens: cached_tokens,
    modeled_assumed_uncached_input_tokens: uncached_tokens,
    modeled_assumed_cached_prefix_tokens: cached_tokens,
    output_and_retry_tokens: 500,
    pack_gen_tokens: 0,
    validation_wall_ms,
    validation_cpu_ms: 15.0,
    human_review_minutes: review_min,
    retries: if accepted { 0 } else { 1 },
    accepted,
    hidden_tests_passed: hidden_passed,
    regressions: 0,
    cache_hits: 3,
    cache_lookups: 4,
    replayed_cleanly: true,
    raw_merge_conflict: false,
  }
}

///|
pub fn run_self_test_cli() -> Int {
  let mut passed = 0
  let mut failed = 0
  fn check(name : String, cond : Bool) -> Unit {
    if cond {
      passed = passed + 1
      println("  [PASS] " + name)
    } else {
      failed = failed + 1
      println("  [FAIL] " + name)
    }
  }

  println("Running Selune Pure-MoonBit Benchmark self-test suite...")

  // 1. Formal proof kernels
  check(
    "proof_kernels_ci_trials_cost",
    @proofs.verify_ci_ordering_from_samples(100, -5, 42) &&
    @proofs.bootstrap_quantile_indices_ordered(2000) &&
    @proofs.canonical_trial_count() == 810 &&
    @proofs.canonical_per_arm_count() == 135 &&
    @proofs.attempt_cost_micro_cents(1000, 500, 200, 50, 300, 3, 1, 15, 1, 150) == 51550 &&
    @proofs.cost_per_accepted_bound(51550, 5) == 10310 &&
    @proofs.paired_stratum_valid(135, 135) &&
    !@proofs.paired_stratum_valid(135, 134),
  )

  // 2. Bootstrap determinism & stable_seed
  let ci1 = @bench.bootstrap_mean_ci([10.0, 12.0, 11.5, 13.0, 9.5, 10.8, 12.2], n_boot=1000, seed=12345)
  let ci2 = @bench.bootstrap_mean_ci([10.0, 12.0, 11.5, 13.0, 9.5, 10.8, 12.2], n_boot=1000, seed=12345)
  let ci_bounds_ok = match (ci1.ci_low, ci1.median, ci1.mean, ci1.ci_high) {
    (Some(lo), Some(med), Some(m), Some(hi)) => lo <= med && med <= hi && lo < m && m < hi
    _ => false
  }
  let ci_ok = ci1 == ci2 &&
    @bench.stable_seed(["k", "1", "arm_a"]) == @bench.stable_seed(["k", "1", "arm_a"]) &&
    @bench.stable_seed(["k", "1", "arm_a"]) != @bench.stable_seed(["k", "1", "arm_b"]) &&
    ci_bounds_ok
  check("bootstrap_determinism_and_ci_ordering", ci_ok)

  // 3. Strict pair validation (rejects missing and duplicate keys)
  let mut mismatch_caught = false
  let _ = @bench.index_pairs_strict(
    [st_obs("D", "T1", 1, 1000), st_obs("D", "T2", 1, 1000)],
    [st_obs("C", "T1", 1, 2000)],
  ) catch {
    @bench.MismatchedPairedKeys(_) => {
      mismatch_caught = true
      []
    }
    _ => []
  }
  let mut dup_caught = false
  let _ = @bench.index_pairs_strict(
    [st_obs("D", "T1", 1, 1000), st_obs("D", "T1", 1, 1200)],
    [st_obs("C", "T1", 1, 2000)],
  ) catch {
    @bench.DuplicateObservationKey(_) => {
      dup_caught = true
      []
    }
    _ => []
  }
  check("strict_pair_validation_rejects_mismatch_and_dup", mismatch_caught && dup_caught)

  // 4. Infinite-resample honesty (never masks 0-accepted with fake finite constant)
  let undef_wo : Array[@bench.TaskObservation] = []
  let undef_w : Array[@bench.TaskObservation] = []
  for i = 0; i < 4; i = i + 1 {
    undef_wo.push(st_obs("C", "T" + i.to_string(), 1, 5000, accepted=true, hidden_passed=true))
    undef_w.push(st_obs("X", "T" + i.to_string(), 1, 3000, accepted=i == 0, hidden_passed=i == 0))
  }
  let undef_ok = try {
    let dec = @bench.evaluate_sec20_decision_rule("fragile", "X", "C", undef_w, undef_wo, n_boot=500, seed=99)
    dec.decision == "INCONCLUSIVE_UNDEFINED" &&
    dec.ci_low_cents == None &&
    dec.ci_high_cents == None &&
    dec.undefined_resamples > 0
  } catch {
    _ => false
  }
  check("undefined_infinite_resamples_honest", undef_ok)

  // 5. Sec 20 decision rules (KEEP, DROP crossing zero, DROP more expensive, DROP acceptance regression)
  let keep_wo : Array[@bench.TaskObservation] = []
  let keep_w : Array[@bench.TaskObservation] = []
  for i = 0; i < 15; i = i + 1 {
    keep_wo.push(st_obs("C", "T" + i.to_string(), 1, 20000, review_min=1.0))
    keep_w.push(st_obs("D", "T" + i.to_string(), 1, 3000, cached_tokens=4000, review_min=0.4))
  }
  let keep_ok = try {
    let dec = @bench.evaluate_sec20_decision_rule("context_packs", "D", "C", keep_w, keep_wo, n_boot=1000, seed=42)
    dec.decision == "KEEP_IN_SENSITIVITY_MODEL" && dec.provenance == "SENSITIVITY_MODEL"
  } catch {
    _ => false
  }
  let reg_wo : Array[@bench.TaskObservation] = []
  let reg_w : Array[@bench.TaskObservation] = []
  for i = 0; i < 12; i = i + 1 {
    reg_wo.push(st_obs("C", "T" + i.to_string(), 1, 8000, accepted=true))
    reg_w.push(st_obs("X", "T" + i.to_string(), 1, 1000, accepted=i < 11, hidden_passed=i < 11))
  }
  let drop_ok = try {
    let dec = @bench.evaluate_sec20_decision_rule("risky", "X", "C", reg_w, reg_wo, n_boot=1000, seed=42)
    dec.decision == "DROP_IN_SENSITIVITY_MODEL"
  } catch {
    _ => false
  }
  check("sec20_decision_rule_keep_and_drop", keep_ok && drop_ok)

  // 6. Wall-only compute billing (zero CPU double counting) & zero accepted -> None
  let b1 = st_obs("C", "T1", 1, 1000, retrieval_wall_ms=100.0, validation_wall_ms=0.0, retrieval_cpu_ms=50.0)
  let b2 = st_obs("C", "T1", 1, 1000, retrieval_wall_ms=100.0, validation_wall_ms=0.0, retrieval_cpu_ms=5000.0)
  let zero_acc = @bench.cost_per_accepted_task([st_obs("A", "T1", 1, 5000, accepted=false, hidden_passed=false)])
  check(
    "wall_only_billing_and_zero_accepted_none",
    @bench.round_digits(b1.modeled_attempt_cost_cents(), 9) == @bench.round_digits(b2.modeled_attempt_cost_cents(), 9) &&
    zero_acc == None,
  )

  // 7. Real synthetic non-LedgerFlow SQLite closure test (P1-16 query-derived SQL, zero fixture hardcoding!)
  let tmp_parent = match host_getenv("TMPDIR") {
    Some(t) => if t.length() > 0 { t } else { "/tmp" }
    None => "/tmp"
  }
  let mut synth_sql_ok = false
  match host_mkdtemp_in(tmp_parent, "bench-selftest-sql-") {
    Some(td) => {
      let db_p = path_join(td, "facts.sqlite")
      match SqlDb::open(db_p) {
        Some(db) => {
          let setup =
            "CREATE TABLE definitions (logical_id TEXT PRIMARY KEY, pkg TEXT, file TEXT, symbol TEXT, kind TEXT, signature TEXT, interface_digest TEXT, body_digest TEXT, provenance TEXT, snippet TEXT, start_line INT, end_line INT);" +
            "CREATE TABLE edges (src TEXT, rel TEXT, dst TEXT, provenance TEXT);" +
            "INSERT INTO definitions VALUES ('packages/billing/moon.pkg::imports','packages/billing','packages/billing/moon.pkg','imports','pkg','imp','i','b','build_metadata','imp',1,1);" +
            "INSERT INTO definitions VALUES ('packages/currency/moon.pkg::imports','packages/currency','packages/currency/moon.pkg','imports','pkg','imp','i','b','build_metadata','imp',1,1);" +
            "INSERT INTO definitions VALUES ('packages/currency/money.mbt::Money','packages/currency','packages/currency/money.mbt','Money','fn','struct Money','i','b','compiler_resolved','struct Money',1,2);" +
            "INSERT INTO definitions VALUES ('packages/billing/charge.mbt::charge','packages/billing','packages/billing/charge.mbt','charge','fn','fn charge','i','b','compiler_resolved','fn charge',1,2);" +
            "INSERT INTO definitions VALUES ('packages/reports/moon.pkg::imports','packages/reports','packages/reports/moon.pkg','imports','pkg','imp','i','b','build_metadata','imp',1,1);" +
            "INSERT INTO edges VALUES ('packages/billing/moon.pkg::imports','DEPENDS_ON','packages/currency/moon.pkg::imports','build_metadata');" +
            "INSERT INTO edges VALUES ('packages/reports/moon.pkg::imports','DEPENDS_ON','packages/currency/moon.pkg::imports','build_metadata');" +
            "INSERT INTO edges VALUES ('packages/billing/charge.mbt::charge','DEPENDS_ON','packages/currency/money.mbt::Money','parser_extracted');"
          let _ = db.exec(setup)
          db.close()
          let q : @bench.TaskQuery = {
            task_id: "SYNTH_DEP",
            kind: "dependency_upgrade",
            title: "Upgrade currency dependency",
            target_symbol: "packages/billing",
            target_package: "packages/billing",
            rg_query_terms: ["packages/currency", "moon.pkg", "Money"],
          }
          let (rows, wms, cms) = query_sqlite_closure(q, db_p)
          let ids : Array[String] = []
          for r in rows { ids.push(r.0) }
          synth_sql_ok = ids.contains("packages/billing/moon.pkg::imports") &&
            ids.contains("packages/currency/moon.pkg::imports") &&
            ids.contains("packages/reports/moon.pkg::imports") &&
            ids.contains("packages/currency/money.mbt::Money") &&
            ids.contains("packages/billing/charge.mbt::charge") &&
            wms >= 0.0 && cms >= 0.0
        }
        None => ()
      }
      let _ = host_rm_rf(td)
    }
    None => ()
  }
  check("query_derived_sqlite_closure_on_synthetic_db", synth_sql_ok)

  // 8. Neo4j offline honesty (NOT_CONFIGURED when empty, UNREACHABLE on dead localhost port)
  let (ok_empty, st_empty, _, _) = probe_neo4j_live(uri_override=Some(""))
  let (ok_dead, st_dead, _, _) = probe_neo4j_live(uri_override=Some("http://127.0.0.1:1"))
  check(
    "neo4j_offline_honesty_never_fabricates",
    !ok_empty && st_empty == "NOT_CONFIGURED" && !ok_dead && st_dead == "UNREACHABLE",
  )

  // 9. Corpus completeness (6 x 9 x 3 x 5 = 810) & four-way provenance registry
  let mp = @bench.metric_provenance_map()
  check(
    "corpus_810_and_four_way_provenance",
    @bench.benchmark_tasks().length() == 9 &&
    @bench.all_arms().length() == 7 &&
    @bench.live_measured_arms().length() == 6 &&
    !@bench.live_measured_arms().contains("F") &&
    @bench.workloads().length() == 3 &&
    @bench.ablations().length() == 6 &&
    mp.get("neo4j_live_query") == Some("NOT_MEASURED_OFFLINE") &&
    mp.get("retrieval_payload_bytes") == Some("MEASURED_LIVE") &&
    mp.get("retrieval_estimated_tokens") == Some("ESTIMATED_FROM_BYTES") &&
    mp.get("modeled_cost_per_accepted_cents") == Some("SENSITIVITY_MODEL"),
  )

  // 10. OGS 1.1.0 validator positive + negative
  let ogs_ok = @bench.validate_ogs_1_1_0_text(
    "{\"schema\":\"https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json\",\"version\":\"1.0.0\",\"id\":\"ok\",\"nodes\":{\"a\":{}},\"relationships\":{\"r\":{\"type\":\"CALLS\",\"from\":{\"node\":\"a\"},\"to\":{\"node\":\"a\"}}}}",
  ).length() == 0 &&
  @bench.validate_ogs_1_1_0_text("{\"ogs_version\":\"1.1.0\",\"nodes\":[]}").length() >= 3
  check("ogs_1_1_0_validator_positive_and_negative", ogs_ok)

  println("self-test summary: passed=" + passed.to_string() + ", failed=" + failed.to_string())
  if failed == 0 { 0 } else { 1 }
}
