///|
/// Native end-to-end integration tests for `wiki-tool` (`lint`, `--write-index`,
/// `query`, `status`, `log`, `sim lint`, `sim collect`, `sim new/attempt/deploy/observe/merge/audit`).

///|
fn write_ok(path : String, content : String) -> Unit {
  match fs_write_string(path, content) {
    Ok(_) => ()
    Err(msg) => abort("write_ok failed: " + msg)
  }
}

///|
test "native integration: full wiki lint, write-index, query, log, and failure detection" {
  let tmp = match host_mkdtemp("wiki-mbt-int-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  let repo = tmp
  let wiki = @core.path_join(repo, "llm-wiki")
  let wdir = @core.path_join(wiki, "wiki")

  // Create primary repo files referenced by sources
  write_ok(@core.path_join(repo, "SPEC.md"), "# Primary Spec\n")

  // Create SOURCES.tsv
  write_ok(
    @core.path_join(@core.path_join(wiki, "raw"), "SOURCES.tsv"),
    "path\ttype\tdate\tnote\nSPEC.md\tspec\t2026-11-28\tPrimary specification\n",
  )

  // Create wiki pages with mutual links so 0 orphans
  let long_pad = " This paragraph provides sufficient architectural content to satisfy the eighty character minimum page length rule cleanly."
  write_ok(
    @core.path_join(wdir, "overview.md"),
    "---\ntitle: Overview\ntype: overview\ntags: overview\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Overview\n\nSee [[AlphaEntity]], [[BetaConcept]], [[WorkstreamStatus]], and [[primary-spec]]." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "sources"), "primary-spec.md"),
    "---\ntitle: Primary Spec Summary\ntype: source\ntags: spec\nsources: SPEC.md\nlast_updated: 2026-11-28\ndate: 2026-11-28\nsource_file: SPEC.md\nsource_url: https://example.invalid/spec\n---\n\n# Primary Spec\n\nSummarizes SPEC for [[AlphaEntity]]." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "entities"), "AlphaEntity.md"),
    "---\ntitle: Alpha Entity\ntype: entity\ntags: alpha\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Alpha Entity\n\nCore entity linked to [[BetaConcept]]." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "concepts"), "BetaConcept.md"),
    "---\ntitle: Beta Concept\ntype: concept\ntags: beta\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Beta Concept\n\nCore concept linked to [[AlphaEntity]]." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "syntheses"), "WorkstreamStatus.md"),
    "---\ntitle: Workstream Status\ntype: synthesis\ntags: status\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Workstream Status\n\nAll gates clean for [[AlphaEntity]]." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(wdir, "log.md"),
    "# Rolling Log\n\n## [2026-11-28 10:00] ingest | Ingested primary spec\n- Added `primary-spec` and initial entities.\n",
  )
  write_ok(@core.path_join(wiki, "CLAUDE.md"), "# Schema\n\nClean repo rules.\n")

  // Run lint with --write-index -> generates index.md and passes with 0 failures & 0 orphans
  match compute_wiki_lint(wiki, true) {
    Err(msg) => {
      host_rm_rf(tmp)
      fail("unexpected lint error: " + msg)
    }
    Ok((rep, counts, log_n, tsv_n)) => {
      assert_eq(counts, (1, 1, 1, 1))
      assert_eq(log_n, 1)
      assert_eq(tsv_n, 1)
      assert_eq(rep.failing_categories(), [])
      assert_eq(rep.orphans, [])
    }
  }

  // Run query against generated index
  let q_entries = @core.parse_wiki_index_entries(
    match fs_read_string_opt(@core.path_join(wdir, "index.md")) {
      Some(s) => s
      None => ""
    },
  )
  let q_pages : Map[String, String] = Map([])
  q_pages["entities/AlphaEntity.md"] = match
    fs_read_string_opt(@core.path_join(wdir, "entities/AlphaEntity.md")) {
    Some(s) => s
    None => ""
  }
  let q_res = @core.run_wiki_query("Alpha", q_entries, q_pages, None, 5)
  assert_true(q_res.hits.length() >= 1)
  assert_eq(q_res.hits[0].rel_path, "entities/AlphaEntity.md")

  // Introduce a broken wikilink and an em dash -> lint must fail both categories
  write_ok(
    @core.path_join(@core.path_join(wdir, "concepts"), "BetaConcept.md"),
    "---\ntitle: Beta Concept\ntype: concept\ntags: beta\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Beta Concept\n\nBroken [[NonExistentPage]] and em \u{2014} dash." +
    long_pad +
    "\n",
  )
  match compute_wiki_lint(wiki, false) {
    Ok((rep2, _, _, _)) => {
      assert_true(rep2.broken_links.length() >= 1)
      assert_true(rep2.dashes.length() >= 1)
      assert_true(rep2.failing_categories().length() >= 2)
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail("lint failed unexpectedly: " + msg)
    }
  }
  host_rm_rf(tmp)
}

///|
test "native integration: SIM lifecycle, SHA-256 evidence check, merge, and metric collectors" {
  let tmp = match host_mkdtemp("sim-mbt-int-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  let repo = tmp
  let wiki = @core.path_join(repo, "llm-wiki")

  // Fixture repo files for all 4 collectors
  write_ok(@core.path_join(repo, "libs/pkg1/moon.mod"), "name = \"a/b\"\n")
  write_ok(@core.path_join(repo, "libs/pkg1/_build/moon.mod.json"), "{}\n")
  write_ok(@core.path_join(repo, "libs/pkg2/moon.pkg.json"), "{}\n")
  write_ok(
    @core.path_join(repo, "spec/cell_lifecycle_test.qnt"),
    "val mcStateBound = true\n",
  )
  write_ok(
    @core.path_join(repo, "docs/brand/tokens.json"),
    "{\"sys\":{\"color\":{\"dark\":{\"surface\":\"#070B16\",\"onSurface\":\"#F0F5FC\"}}}}",
  )
  write_ok(@core.path_join(repo, "docs/TOOLCHAIN-FACTS.md"), "Quint 0.35.0\n")
  write_ok(@core.path_join(repo, "toolchain.lock"), "quint = \"0.35.0\"\n")
  write_ok(
    @core.path_join(repo, "docs/ARCHITECTURE-INFRASTRUCTURE.md"),
    "Selune architecture\n",
  )

  // Verify live collectors
  assert_eq(measure_moon_manifest_syntax_errors(repo), 1) // pkg2 only, _build ignored!
  assert_eq(measure_veil_mc_unbounded_oom(repo), 0)
  assert_eq(measure_wcag_contrast_failures(repo), 0)
  assert_eq(measure_stale_metric_drift_count(repo), 0)

  // Now create SIM registry (null with reason so no external exec needed in temp test) + entries
  write_ok(
    @core.path_join(@core.path_join(wiki, "sim"), "metrics.json"),
    "{\"moon_manifest_syntax_errors\":{\"collector\":null,\"reason\":\"synthetic test\",\"unit\":\"count\",\"description\":\"test\"}}\n",
  )
  assert_eq(
    run_sim_new(
      wiki,
      "manifest-drift",
      "Legacy JSON manifest added under libs",
      Some("Initial note"),
      Some("2026-11-28"),
    ),
    0,
  )
  // Duplicate root cause must be refused (exit 3)
  assert_eq(
    run_sim_new(
      wiki,
      "manifest-drift-dup",
      "legacy json manifest added under libs.",
      None,
      Some("2026-11-28"),
    ),
    3,
  )
  // Record proposed attempt then deploy with real path evidence (SHA-256 computed in MoonBit)
  assert_eq(
    run_sim_attempt(
      wiki,
      "manifest-drift",
      "Remove legacy json manifest",
      "Keep RC1 DSL clean",
      ["moon_manifest_syntax_errors == 0"],
      "2026-11-28,r1,core,neon",
      true,
      Some("core-lane"),
      Some("2026-12-01T00:00"),
      None,
      Some("24h"),
      [],
      false,
      Some("2026-11-28T10:00"),
    ),
    0,
  )
  assert_eq(
    run_sim_deploy(
      wiki,
      "manifest-drift",
      1,
      "toolchain.lock",
      Some("24h"),
      [],
      Some("2026-11-28T11:00"),
    ),
    0,
  )
  assert_eq(
    run_sim_observe(
      wiki,
      "manifest-drift",
      1,
      "Verified clean",
      ["0"],
      "toolchain.lock",
      None,
      Some("2026-11-28T12:00"),
      false,
    ),
    0,
  )
  assert_eq(run_sim_audit(wiki, "r2", Some("2026-11-28T13:00")), 0)
  assert_eq(run_sim_index(wiki), 0)

  // SIM lint should now pass with 0 failures!
  let sim_rep = compute_sim_lint(wiki, 7, Some("2026-11-28T14:00"))
  assert_eq(sim_rep.failures, [])

  // Modify evidence file -> SHA-256 mismatch produces a warning
  write_ok(@core.path_join(repo, "toolchain.lock"), "quint = \"0.35.1\"\n")
  let sim_rep2 = compute_sim_lint(wiki, 7, Some("2026-11-28T14:00"))
  let mut saw_sha_warn = false
  for w in sim_rep2.warnings {
    if w.contains("sha256 differs") {
      saw_sha_warn = true
    }
  }
  assert_true(saw_sha_warn)

  // Merge second entry into first and verify alias resolution
  assert_eq(
    run_sim_new(
      wiki,
      "other-issue",
      "Another distinct cause",
      None,
      Some("2026-11-28"),
    ),
    0,
  )
  assert_eq(run_sim_merge(wiki, "other-issue", "manifest-drift"), 0)
  match load_sim_entry_by_id(wiki, "other-issue") {
    Ok(e) => assert_eq(e.id(), "manifest-drift")
    Err(msg) => {
      host_rm_rf(tmp)
      fail("expected alias lookup to succeed: " + msg)
    }
  }

  host_rm_rf(tmp)
}
