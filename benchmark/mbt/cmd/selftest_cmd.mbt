///|
/// Live `self-test` subcommand executing the pure-MoonBit benchmark & verification self-test suite.

///|
fn st_obs(
  arm : String,
  task_id : String,
  repeat_idx : Int,
  payload_bytes : Int,
  shared_prefix_bytes? : Int = 0,
  retrieval_wall_ms? : Double = 20.0,
  retrieval_cpu_ms? : Double = 10.0,
  precision? : Double = 0.95,
  recall? : Double = 0.95,
  missed_dependencies? : Int = 0,
) -> @bench.TaskObservation {
  {
    arm,
    task_id,
    task_kind: "signature_migration",
    repeat_idx,
    repo_digest: "sha256:selftest",
    retrieval_payload_bytes: payload_bytes,
    retrieval_shared_prefix_bytes: shared_prefix_bytes,
    retrieval_wall_ms,
    retrieval_cpu_ms,
    storage_bytes: 4096,
    retrieval_precision: precision,
    retrieval_recall: recall,
    missed_dependencies,
    retrieved_items_count: 6,
    retrieval_estimated_tokens: @bench.estimate_tokens_from_bytes(payload_bytes),
    shared_prefix_estimated_tokens: @bench.estimate_tokens_from_bytes(shared_prefix_bytes),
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
    "proof_kernels_ci_trials_tokens_land_rate",
    @proofs.verify_ci_ordering_from_samples(100, -5, 42) &&
    @proofs.bootstrap_quantile_indices_ordered(2000) &&
    @proofs.canonical_trial_count() == 225 &&
    @proofs.canonical_per_arm_count() == 45 &&
    @proofs.estimated_tokens_from_bytes_ceil4(48522) == 12131 &&
    @proofs.land_rate_bps(9, 9) == 10000 &&
    @proofs.paired_stratum_valid(45, 45) &&
    !@proofs.paired_stratum_valid(45, 44),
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
    [st_obs("D", "T1", 1, 3700), st_obs("D", "T2", 1, 3700)],
    [st_obs("C", "T1", 1, 7400)],
  ) catch {
    @bench.MismatchedPairedKeys(_) => {
      mismatch_caught = true
      []
    }
    _ => []
  }
  let mut dup_caught = false
  let _ = @bench.index_pairs_strict(
    [st_obs("D", "T1", 1, 3700), st_obs("D", "T1", 1, 4440)],
    [st_obs("C", "T1", 1, 7400)],
  ) catch {
    @bench.DuplicateObservationKey(_) => {
      dup_caught = true
      []
    }
    _ => []
  }
  check("strict_pair_validation_rejects_mismatch_and_dup", mismatch_caught && dup_caught)

  // 4. Measured retrieval contrast (bytes, wall ms, precision, recall, missed deps)
  let obs_a : Array[@bench.TaskObservation] = []
  let obs_d : Array[@bench.TaskObservation] = []
  for i = 0; i < 9; i = i + 1 {
    obs_a.push(st_obs("A", "T" + i.to_string(), 1, 37000, retrieval_wall_ms=34.0, precision=0.22, recall=0.79, missed_dependencies=2))
    obs_d.push(st_obs("D", "T" + i.to_string(), 1, 50000, shared_prefix_bytes=12000, retrieval_wall_ms=1.2, precision=0.21, recall=0.88, missed_dependencies=1))
  }
  let contrast_ok = try {
    let c = @bench.compare_measured_retrieval("D_vs_A", "D", "A", obs_d, obs_a, n_boot=500, seed=42)
    c.provenance == "MEASURED_LIVE" &&
    c.delta_wall_ms < 0.0 &&
    c.delta_recall > 0.0 &&
    c.delta_missed_deps < 0.0
  } catch {
    _ => false
  }
  check("measured_retrieval_contrast_ci", contrast_ok)

  // 5. Real synthetic non-LedgerFlow SQLite closure test (P1-16 query-derived SQL, zero fixture hardcoding)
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

  // 6. Live Arm C SQLite Graph Adapter WITH RECURSIVE CTE + PROVES rejection test on synthetic DB
  let mut synth_ga_ok = false
  match host_mkdtemp_in(tmp_parent, "bench-selftest-ga-") {
    Some(td) => {
      let ga_p = path_join(td, "graph_adapter.sqlite")
      match SqlDb::open(ga_p) {
        Some(db) => {
          let setup =
            "PRAGMA foreign_keys = ON;" +
            "CREATE TABLE ogs_ontology_meta (ontology_id TEXT PRIMARY KEY, schema_uri TEXT NOT NULL, version TEXT NOT NULL, ogs_json TEXT NOT NULL, ogs_digest TEXT NOT NULL, updated_at_unix_s INTEGER NOT NULL);" +
            "CREATE TABLE ogs_graph_nodes (revision TEXT NOT NULL, entity_id TEXT NOT NULL, label TEXT NOT NULL, provenance TEXT NOT NULL, props_json TEXT NOT NULL, PRIMARY KEY (revision, entity_id, label));" +
            "CREATE TABLE ogs_graph_edges (revision TEXT NOT NULL, from_id TEXT NOT NULL, rel_type TEXT NOT NULL CHECK (rel_type != 'PROVES' AND rel_type != 'proves'), to_id TEXT NOT NULL, provenance TEXT NOT NULL, props_json TEXT NOT NULL, PRIMARY KEY (revision, from_id, rel_type, to_id, provenance));" +
            "CREATE TABLE knowledge_graph_snapshots (snapshot_id TEXT PRIMARY KEY, revision TEXT NOT NULL, manifest_digest TEXT NOT NULL, knowledge_digest TEXT NOT NULL, created_at_unix_s INTEGER NOT NULL);" +
            "CREATE TABLE knowledge_graph_nodes (snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE, node_id TEXT NOT NULL, kind TEXT NOT NULL, title TEXT NOT NULL, provenance TEXT NOT NULL, body_json TEXT NOT NULL, PRIMARY KEY (snapshot_id, node_id));" +
            "CREATE TABLE knowledge_graph_edges (snapshot_id TEXT NOT NULL REFERENCES knowledge_graph_snapshots(snapshot_id) ON DELETE CASCADE, src_id TEXT NOT NULL, rel TEXT NOT NULL CHECK (rel != 'PROVES' AND rel != 'proves'), dst_id TEXT NOT NULL, provenance TEXT NOT NULL, props_json TEXT NOT NULL, PRIMARY KEY (snapshot_id, src_id, rel, dst_id, provenance));" +
            "INSERT INTO ogs_graph_nodes VALUES ('rev:synth','packages/billing/charge.mbt::charge','DefinitionVersion','compiler_resolved','{\"pkg\":\"packages/billing\",\"symbol\":\"charge\",\"kind\":\"fn\",\"signature\":\"fn charge\",\"snippet\":\"fn charge\"}');" +
            "INSERT INTO ogs_graph_nodes VALUES ('rev:synth','packages/currency/money.mbt::Money','DefinitionVersion','compiler_resolved','{\"pkg\":\"packages/currency\",\"symbol\":\"Money\",\"kind\":\"struct\",\"signature\":\"struct Money\",\"snippet\":\"struct Money\"}');" +
            "INSERT INTO ogs_graph_edges VALUES ('rev:synth','packages/billing/charge.mbt::charge','CALLS','packages/currency/money.mbt::Money','compiler_resolved','{}');" +
            "INSERT INTO ogs_graph_edges VALUES ('rev:synth','packages/currency/money.mbt::Money','DEPENDS_ON','packages/billing/charge.mbt::charge','parser_extracted','{}');" +
            "INSERT INTO knowledge_graph_snapshots VALUES ('latest','rev:synth','man:sha256:aaa','sha256:bbb',0);" +
            "INSERT INTO knowledge_graph_nodes VALUES ('latest','doc:docs/billing.md','Document','docs/billing.md','doc_extracted','{\"doc_path\":\"docs/billing.md\"}');" +
            "INSERT INTO knowledge_graph_edges VALUES ('latest','doc:docs/billing.md','DESCRIBES','packages/billing/charge.mbt::charge','parser_extracted','{}');"
          let _ = db.exec(setup)
          let proves_blocked = !db.exec("INSERT INTO ogs_graph_edges VALUES ('rev:synth','packages/billing/charge.mbt::charge','PROVES','packages/currency/money.mbt::Money','formal_evidence','{}');")
          db.close()
          let q : @bench.TaskQuery = {
            task_id: "SYNTH_GA",
            kind: "bug_fix",
            title: "Check charge and Money via SQLite Graph Adapter",
            target_symbol: "charge",
            target_package: "packages/billing",
            rg_query_terms: ["charge"],
          }
          let (ns, es, docs, wms, cms) = query_sqlite_graph_adapter_cte(q, ga_p, "rev:synth", include_kg_docs=true)
          let (ns_code, _, docs_code, _, _) = query_sqlite_graph_adapter_cte(q, ga_p, "rev:synth", include_kg_docs=false)
          synth_ga_ok = proves_blocked &&
            ns.length() == 2 &&
            es.length() == 2 &&
            docs.length() == 1 &&
            docs[0].0 == "docs/billing.md" &&
            ns_code.length() == 2 &&
            docs_code.length() == 0 &&
            wms >= 0.0 && cms >= 0.0
        }
        None => ()
      }
      let _ = host_rm_rf(td)
    }
    None => ()
  }
  check("sqlite_graph_adapter_cte_and_proves_guard_on_synthetic_db", synth_ga_ok)

  // 7. Corpus completeness (5 x 9 x 5 = 225) & pure provenance registry (zero Neo4j / Arm F / Arm G / modeled cost)
  let mp = @bench.metric_provenance_map()
  check(
    "corpus_225_and_pure_measured_provenance",
    @bench.benchmark_tasks().length() == 9 &&
    @bench.all_arms() == ["A", "B", "C", "D", "E"] &&
    @bench.live_measured_arms() == ["A", "B", "C", "D", "E"] &&
    mp.get("sqlite_graph_adapter_cte_query") == Some("MEASURED_LIVE") &&
    mp.get("retrieval_payload_bytes") == Some("MEASURED_LIVE") &&
    mp.get("retrieval_estimated_tokens") == Some("ESTIMATED_FROM_BYTES") &&
    mp.get("live_landing_land_rate") == Some("MEASURED_LIVE") &&
    mp.get("external_neo4j_bolt_query") == None &&
    mp.get("modeled_cost_per_accepted_cents") == None,
  )

  // 8. OGS 1.1.0 validator positive + negative (for E2E export verification)
  let ogs_ok = @bench.validate_ogs_1_1_0_text(
    "{\"schema\":\"https://neo4j.com/docs/ontology-graph-spec/1.1.0/schema.json\",\"version\":\"1.0.0\",\"id\":\"ok\",\"nodes\":{\"a\":{}},\"relationships\":{\"r\":{\"type\":\"CALLS\",\"from\":{\"node\":\"a\"},\"to\":{\"node\":\"a\"}}}}",
  ).length() == 0 &&
  @bench.validate_ogs_1_1_0_text("{\"ogs_version\":\"1.1.0\",\"nodes\":[]}").length() >= 3
  check("ogs_1_1_0_validator_positive_and_negative", ogs_ok)

  // 9. Strict B3 stale-read negative control validation & honest scope disclosure
  let neg_guard_ok = @bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      false,
      "conflict",
      "stale_read_set_at_base",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      false,
      true,
      0,
      true,
      false,
      "conflict",
      "stale_read_set_at_base",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      1,
      true,
      false,
      "conflict",
      "stale_read_set_at_base",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      true,
      "conflict",
      "stale_read_set_at_base",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      false,
      "rejected",
      "missing_validation_evidence",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      false,
      "conflict",
      "stale_read_set_at_base",
      false,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      false,
      "conflict",
      "unexpected_read_set_mismatch",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      false,
      " CONFLICT ",
      "stale_read_set_at_base",
      true,
    ) &&
    !@bench.is_valid_stale_read_rejection(
      true,
      true,
      0,
      true,
      false,
      "conflict",
      "STALE_READ_SET_AT_BASE",
      true,
    ) &&
    @bench.live_landing_scope_to_json().contains("Prepared-Plan Live CLI Landing Arm (B3)") &&
    @bench.live_landing_scope_to_json().contains("external model driver")
  check("b3_strict_stale_read_rejection_and_scope_disclosure", neg_guard_ok)

  println("self-test summary: passed=" + passed.to_string() + ", failed=" + failed.to_string())
  if failed == 0 { 0 } else { 1 }
}
