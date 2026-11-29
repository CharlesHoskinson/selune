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
  // S19: held_out_tests/ MUST be skipped by manifest collector
  write_ok(@core.path_join(repo, "games/demo/held_out_tests/moon.mod.json"), "{}\n")
  // S8: inline legacy deps = [...] outside libs/ MUST be detected
  write_ok(@core.path_join(repo, "games/demo/moon.mod"), "name = \"g/d\"\ndeps = [\"a/b\"]\n")
  // Trivial stub MUST fail live Veil collector (negative control)
  write_ok(
    @core.path_join(repo, "spec/cell_lifecycle_test.qnt"),
    "val mcStateBound = true\n",
  )
  assert_eq(measure_veil_mc_unbounded_oom(repo), 1)

  // Real bounded Quint module + 0-sorry Lean proof passes live quint typecheck & bounded Veil verify
  write_ok(
    @core.path_join(repo, "spec/cell_lifecycle_test.qnt"),
    "module cell_lifecycle_mc {\n  val CELLS = Set(1, 2)\n  var staleCasRefusals: int\n  var cells: int -> { version: int }\n  action init = all {\n    staleCasRefusals' = 0,\n    cells' = CELLS.mapBy(_ => { version: 0 }),\n  }\n  action step = all {\n    staleCasRefusals' = staleCasRefusals,\n    cells' = cells,\n  }\n  val mcStateBound: bool =\n    staleCasRefusals <= 1 and CELLS.forall(c => cells.get(c).version <= 6)\n  val invAllSafety: bool = mcStateBound\n}\n",
  )
  write_ok(
    @core.path_join(repo, "spec/cell_lifecycle_proofs.lean"),
    "/-! Zero `sorry` in parametric proof -/\nquint_module \"cell_lifecycle.qnt\"\ntheorem ok : True := trivial\n",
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
  // Observation log citing metric name for S10
  write_ok(
    @core.path_join(wiki, "sim/observations/2026-11-28-collect.log"),
    "=== collect 2026-11-28T12:00 ===\nmoon_manifest_syntax_errors=0\n",
  )

  // Verify live collectors
  assert_eq(measure_moon_manifest_syntax_errors(repo), 2) // pkg2 JSON + games/demo inline deps; _build & held_out_tests ignored!
  assert_eq(measure_veil_mc_unbounded_oom(repo), 0)
  // Adding `sorry` to the Lean proof MUST flip veil_mc_unbounded_oom to 1
  write_ok(
    @core.path_join(repo, "spec/cell_lifecycle_proofs.lean"),
    "quint_module \"cell_lifecycle.qnt\"\ntheorem bad : True := by sorry\n",
  )
  assert_eq(measure_veil_mc_unbounded_oom(repo), 1)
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
      now_override=Some("2026-11-28T10:00"),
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
      now_override=Some("2026-11-28T11:00"),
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
      "llm-wiki/sim/observations/2026-11-28-collect.log",
      None,
      Some("2026-11-28T12:00"),
      false,
      allow_uncommitted=true,
      now_override=Some("2026-11-28T12:00"),
    ),
    0,
  )
  assert_eq(run_sim_audit(wiki, "r2", Some("2026-11-28T13:00")), 0)
  assert_eq(run_sim_index(wiki), 0)

  // SIM lint should now pass with 0 failures!
  let sim_rep = compute_sim_lint(wiki, 7, Some("2026-11-28T14:00"))
  assert_eq(sim_rep.failures, [])

  // S11: Modify mutable evidence file -> SHA-256 mismatch is now a HARD lint FAILURE!
  write_ok(@core.path_join(repo, "toolchain.lock"), "quint = \"0.35.1\"\n")
  let sim_rep2 = compute_sim_lint(wiki, 7, Some("2026-11-28T14:00"))
  let mut saw_sha_fail = false
  for f in sim_rep2.failures {
    if f.contains("sha256 differs") {
      saw_sha_fail = true
    }
  }
  assert_true(saw_sha_fail)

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
///|
test "native integration: sim recheck enforces 24h observation window end-to-end" {
  let tmp = match host_mkdtemp("sim-mbt-win-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  let repo = tmp
  let wiki = @core.path_join(repo, "llm-wiki")

  // Clean repo (0 legacy JSON manifests) + stub executable collector pointing to wiki-tool
  write_ok(@core.path_join(repo, "libs/pkg1/moon.mod"), "name = \"a/b\"\n")
  write_ok(@core.path_join(repo, "toolchain.lock"), "quint = \"0.35.0\"\n")
  write_ok(
    @core.path_join(@core.path_join(wiki, "sim"), "metrics.json"),
    "{\"moon_manifest_syntax_errors\":{\"collector\":[\"/bin/true\",\"--wiki-tool-test\"],\"unit\":\"count\",\"description\":\"test\"}}\n",
  )
  // Actually point collector argv[0] at a wiki-tool path that exists and is executable
  let fake_tool = @core.path_join(wiki, "tools/wiki-tool")
  write_ok(fake_tool, "#!/bin/sh\nexit 0\n")
  ignore(run_capture(["chmod", "+x", fake_tool], repo))
  write_ok(
    @core.path_join(@core.path_join(wiki, "sim"), "metrics.json"),
    "{\"moon_manifest_syntax_errors\":{\"collector\":[\"llm-wiki/tools/wiki-tool\",\"sim\",\"collect\",\"--metric\",\"moon_manifest_syntax_errors\"],\"unit\":\"count\",\"description\":\"test\"}}\n",
  )

  assert_eq(
    run_sim_new(
      wiki,
      "window-test",
      "Windowed recheck enforcement test",
      None,
      Some("2026-11-28"),
    ),
    0,
  )
  write_ok(
    @core.path_join(wiki, "sim/observations/2026-11-28-collect.log"),
    "=== collect 2026-11-28T16:05 ===\nmoon_manifest_syntax_errors=0\n",
  )
  assert_eq(
    run_sim_attempt(
      wiki,
      "window-test",
      "Remove legacy json manifest",
      "Enforce RC1 manifest",
      ["moon_manifest_syntax_errors == 0"],
      "2026-11-28,r1,core,neon",
      false,
      None,
      None,
      Some("toolchain.lock"),
      Some("24h"),
      [],
      false,
      Some("2026-11-28T15:50"),
      now_override=Some("2026-11-28T15:50"),
    ),
    0,
  )
  assert_eq(
    run_sim_observe(
      wiki,
      "window-test",
      1,
      "Initial clean check",
      ["0"],
      "llm-wiki/sim/observations/2026-11-28-collect.log",
      None,
      Some("2026-11-28T16:05"),
      false,
      allow_uncommitted=true,
      now_override=Some("2026-11-28T16:05"),
    ),
    0,
  )

  // S4: Future --at timestamp MUST fail recheck!
  assert_eq(
    run_sim_recheck(
      wiki,
      "window-test",
      Some(1),
      Some("2026-11-29T17:00"),
      true,
      now_override=Some("2026-11-28T23:00"),
    ),
    2,
  )
  // S4: Past --at timestamp WITHOUT --backfilled MUST fail recheck!
  assert_eq(
    run_sim_recheck(
      wiki,
      "window-test",
      Some(1),
      Some("2026-11-28T17:15"),
      true,
      now_override=Some("2026-11-28T23:00"),
    ),
    2,
  )

  // 1. Recheck 70 minutes later (at current clock 17:15) -> streak stays 1, status stays open (NOT fixed!)
  assert_eq(
    run_sim_recheck(
      wiki,
      "window-test",
      Some(1),
      Some("2026-11-28T17:15"),
      false,
      now_override=Some("2026-11-28T17:15"),
    ),
    0,
  )
  match load_sim_entry_by_id(wiki, "window-test") {
    Ok(e1) => {
      assert_eq(e1.attempts[0].streak(), 1)
      assert_eq(e1.status(), "open")
      assert_true(e1.is_monitoring())
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  // 2. observe-due 7 hours later (<24h) -> must NOT promote to fixed
  assert_eq(run_sim_observe_due(wiki, Some("2026-11-28T23:05"), false), 0)
  match load_sim_entry_by_id(wiki, "window-test") {
    Ok(e2) => {
      assert_eq(e2.attempts[0].streak(), 1)
      assert_eq(e2.status(), "open")
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  // 3. Recheck 24 hours 1 minute after initial observation -> streak == 2, status == fixed!
  assert_eq(
    run_sim_recheck(
      wiki,
      "window-test",
      Some(1),
      Some("2026-11-29T16:06"),
      false,
      now_override=Some("2026-11-29T16:06"),
    ),
    0,
  )
  match load_sim_entry_by_id(wiki, "window-test") {
    Ok(e3) => {
      assert_eq(e3.attempts[0].streak(), 2)
      assert_eq(e3.status(), "fixed")
      assert_false(e3.is_monitoring())
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  // 4. Introduce a legacy moon.mod.json and recheck -> streak resets to 0, status == regressed!
  write_ok(@core.path_join(repo, "libs/pkg2/moon.mod.json"), "{}\n")
  assert_eq(
    run_sim_recheck(
      wiki,
      "window-test",
      Some(1),
      Some("2026-11-30T16:10"),
      false,
      now_override=Some("2026-11-30T16:10"),
    ),
    0,
  )
  match load_sim_entry_by_id(wiki, "window-test") {
    Ok(e4) => {
      assert_eq(e4.attempts[0].streak(), 0)
      assert_eq(e4.status(), "regressed")
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  host_rm_rf(tmp)
}
///|
test "native integration: orphan failure, SOURCES.tsv sha256 drift, superseded claims, index coverage gate, and git append-only log" {
  let tmp = match host_mkdtemp("wiki-mbt-hardened-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  let repo = tmp
  let wiki = @core.path_join(repo, "llm-wiki")
  let wdir = @core.path_join(wiki, "wiki")
  let spec_path = @core.path_join(repo, "SPEC.md")
  write_ok(spec_path, "# Primary Spec v1\n")
  let spec_sha = match sha256_file_hex(spec_path) {
    Some(h) => h
    None => {
      host_rm_rf(tmp)
      fail("sha256_file_hex failed")
    }
  }
  write_ok(
    @core.path_join(@core.path_join(wiki, "raw"), "SOURCES.tsv"),
    "path\ttype\tdate\tnote\tsha256\nSPEC.md\tspec\t2026-11-28\tPinned primary spec\t" +
    spec_sha +
    "\n",
  )
  let long_pad = " This paragraph provides sufficient architectural content to satisfy the eighty character minimum page length rule cleanly."
  write_ok(
    @core.path_join(wdir, "overview.md"),
    "---\ntitle: Overview\ntype: overview\ntags: overview\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Overview\n\nLinks [[primary-spec]] and [[ActiveEntity]]." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "sources"), "primary-spec.md"),
    "---\ntitle: Primary Spec\ntype: source\ntags: spec\nsources: SPEC.md\nlast_updated: 2026-11-28\ndate: 2026-11-28\nsource_file: SPEC.md\nsource_url: local\n---\n\n# Primary Spec\n\nSummarizes SPEC for [[ActiveEntity]].\n\n## Contradictions\n\n- None." +
    long_pad +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "entities"), "ActiveEntity.md"),
    "---\ntitle: Active Entity\ntype: entity\ntags: active\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Active Entity\n\nReferences [[primary-spec]]." +
    long_pad +
    "\n",
  )
  let log_path = @core.path_join(wdir, "log.md")
  write_ok(
    log_path,
    "# Rolling Log\n\n## [2026-11-28 10:00] ingest | Seed\n- Added `primary-spec`.\n",
  )
  write_ok(@core.path_join(wiki, "CLAUDE.md"), "# Schema\n\nClean schema.\n")

  // Initialize git repo and commit baseline so append-only log check is active
  ignore(run_capture(["git", "init"], repo))
  ignore(run_capture(["git", "config", "user.name", "Test"], repo))
  ignore(run_capture(["git", "config", "user.email", "test@local.invalid"], repo))
  ignore(run_capture(["git", "add", "."], repo))
  ignore(run_capture(["git", "commit", "-m", "seed"], repo))

  // 1. Clean pinned state passes with 0 failures, 0 orphans, 0 stale_sources
  match compute_wiki_lint(wiki, true) {
    Ok((rep, _, _, _)) => {
      assert_eq(rep.failing_categories(), [])
      assert_eq(rep.orphans, [])
      assert_eq(rep.stale_sources, [])
      assert_eq(rep.superseded_claims, [])
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail("unexpected baseline lint err: " + msg)
    }
  }

  // 2. Add an unlinked orphan page -> lint MUST FAIL with orphans
  write_ok(
    @core.path_join(@core.path_join(wdir, "concepts"), "LonelyConcept.md"),
    "---\ntitle: Lonely Concept\ntype: concept\ntags: lonely\nsources: SPEC.md\nlast_updated: 2026-11-28\n---\n\n# Lonely\n\nPoints to [[ActiveEntity]] but has no inbound links." +
    long_pad +
    "\n",
  )
  match compute_wiki_lint(wiki, true) {
    Ok((rep_orph, _, _, _)) => {
      assert_eq(rep_orph.orphans, ["concepts/LonelyConcept.md"])
      assert_true(rep_orph.failing_categories().contains("orphans"))
      assert_true(rep_orph.failure_count() >= 1)
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  // 3. Mutate SPEC.md -> pinned sha256 drift detected in stale_sources naming stale summaries
  write_ok(spec_path, "# Primary Spec v2 mutated\n")
  match compute_wiki_lint(wiki, false) {
    Ok((rep_drift, _, _, _)) => {
      assert_eq(rep_drift.stale_sources.length(), 1)
      assert_true(rep_drift.stale_sources[0].contains("SPEC.md"))
      assert_true(rep_drift.stale_sources[0].contains("sources/primary-spec.md"))
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  // 4. Duplicate link in index.md -> caught by @proofs.index_coverage_ok gate
  let idx_p = @core.path_join(wdir, "index.md")
  let idx_orig = match fs_read_string_opt(idx_p) {
    Some(s) => s
    None => ""
  }
  write_ok(idx_p, idx_orig + "- [Dup](entities/ActiveEntity.md): duplicate\n")
  match compute_wiki_lint(wiki, false) {
    Ok((rep_idx, _, _, _)) => {
      assert_true(rep_idx.not_in_index.length() >= 1)
      assert_true(rep_idx.failing_categories().contains("not_in_index"))
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  // 5. Bump SOURCES.tsv date ahead of page last_updated + open contradiction + rewritten log prefix -> all detected
  write_ok(
    @core.path_join(@core.path_join(wiki, "raw"), "SOURCES.tsv"),
    "path\ttype\tdate\tnote\tsha256\nSPEC.md\tspec\t2026-12-05\tNewer source\t" +
    spec_sha +
    "\n",
  )
  write_ok(
    @core.path_join(@core.path_join(wdir, "sources"), "primary-spec.md"),
    "---\ntitle: Primary Spec\ntype: source\ntags: spec\nsources: SPEC.md\nlast_updated: 2026-11-28\ndate: 2026-11-28\nsource_file: SPEC.md\nsource_url: local\n---\n\n# Primary Spec\n\nSummarizes SPEC for [[ActiveEntity]].\n\n## Contradictions\n\n- [OPEN] v2 spec overrides v1." +
    long_pad +
    "\n",
  )
  write_ok(
    log_path,
    "# Rolling Log\n\n## [2026-11-28 10:00] ingest | Rewritten history\n- Rewrote `primary-spec`.\n",
  )
  match compute_wiki_lint(wiki, true) {
    Ok((rep_sup, _, _, _)) => {
      assert_true(rep_sup.superseded_claims.length() >= 2)
      assert_true(rep_sup.failing_categories().contains("superseded_claims"))
      assert_true(rep_sup.log_format.length() >= 1)
      assert_true(rep_sup.log_format[0].contains("append-only violation"))
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }

  host_rm_rf(tmp)
}

///|
test "native integration: SIM audit hardening S1-S6, S10-S12, S14-S19" {
  let tmp = match host_mkdtemp("sim-mbt-s1-s19-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  let repo = tmp
  let wiki = @core.path_join(repo, "llm-wiki")
  let sim = @core.path_join(wiki, "sim")

  write_ok(@core.path_join(repo, "libs/pkg1/moon.mod"), "name = \"a/b\"\n")
  write_ok(@core.path_join(repo, "libs/pkg1/moon.mod.json"), "{}\n")
  write_ok(@core.path_join(repo, "toolchain.lock"), "quint = \"0.35.0\"\n")
  write_ok(@core.path_join(repo, "docs/guide.md"), "Uses Quint 0.35.0.\n")
  write_ok(
    @core.path_join(sim, "metrics.json"),
    "{\"moon_manifest_syntax_errors\":{\"collector\":[\"llm-wiki/tools/wiki-tool\",\"sim\",\"collect\",\"--metric\",\"moon_manifest_syntax_errors\"],\"unit\":\"count\",\"description\":\"full-repo scan\"}}\n",
  )
  let fake_tool = @core.path_join(wiki, "tools/wiki-tool")
  write_ok(fake_tool, "#!/bin/sh\nexit 0\n")
  ignore(run_capture(["chmod", "+x", fake_tool], repo))
  write_ok(@core.path_join(sim, "AUDITS.tsv"), "audit\tclosed_at\nr1\t2026-11-28T16:05\n")
  write_ok(
    @core.path_join(sim, "observations/2026-11-28-collect.log"),
    "=== collect 2026-11-28T15:30 ===\nmoon_manifest_syntax_errors=0\n",
  )

  // Commit #1 (at 10:00) has legacy moon.mod.json -> count == 1
  ignore(run_capture(["git", "init"], repo))
  ignore(run_capture(["git", "config", "user.name", "Test"], repo))
  ignore(run_capture(["git", "config", "user.email", "test@local.invalid"], repo))
  ignore(run_capture(["git", "add", "."], repo))
  ignore(
    run_capture(
      [
        "env", "GIT_AUTHOR_DATE=2026-11-28T10:00:00+00:00",
        "GIT_COMMITTER_DATE=2026-11-28T10:00:00+00:00", "git", "commit", "-m",
        "commit1-legacy-json",
      ],
      repo,
    ),
  )

  // Commit #2 (at 14:00) removes legacy moon.mod.json -> count == 0
  fs_remove_file_opt(@core.path_join(repo, "libs/pkg1/moon.mod.json"))
  ignore(run_capture(["git", "add", "-A"], repo))
  ignore(
    run_capture(
      [
        "env", "GIT_AUTHOR_DATE=2026-11-28T14:00:00+00:00",
        "GIT_COMMITTER_DATE=2026-11-28T14:00:00+00:00", "git", "commit", "-m",
        "commit2-clean",
      ],
      repo,
    ),
  )

  // S6: Window-scoped collection queries historical git snapshot for [09:00, 11:00] -> 1, vs [13:00, 15:00] -> 0!
  let w_old = resolve_collect_window(
    repo,
    Some("2026-11-28T09:00:00Z"),
    Some("2026-11-28T11:00:00Z"),
  )
  assert_eq(w_old.window_commits, 1)
  assert_true(w_old.use_git_snapshot)
  assert_eq(
    collect_builtin_metric_windowed(repo, "moon_manifest_syntax_errors", w_old),
    Some(1),
  )
  let w_new = resolve_collect_window(
    repo,
    Some("2026-11-28T13:00:00Z"),
    Some("2026-11-28T15:00:00Z"),
  )
  assert_eq(w_new.window_commits, 1)
  assert_eq(
    collect_builtin_metric_windowed(repo, "moon_manifest_syntax_errors", w_new),
    Some(0),
  )

  // S11: commit:<sha>:<path> deploy evidence + S5 prediction commit check + S19 context/carried_from
  assert_eq(
    run_sim_new(
      wiki,
      "hardened-entry",
      "Hardened SIM verification test",
      Some("Tests S1-S19 rules"),
      Some("2026-11-28"),
      context_opt=Some("domain=selune"),
      carried_from_opt=Some("session-0"),
    ),
    0,
  )
  assert_eq(
    run_sim_attempt(
      wiki,
      "hardened-entry",
      "Clean up manifest",
      "Enforce RC1",
      ["moon_manifest_syntax_errors == 0"],
      "2026-11-28,r1,core,neon",
      false,
      None,
      None,
      Some("commit:HEAD:docs/guide.md"),
      Some("24h"),
      [],
      false,
      Some("2026-11-28T15:00"),
      now_override=Some("2026-11-28T15:00"),
    ),
    0,
  )
  // S5: Observing BEFORE committing prediction MUST fail (exit 3) without --allow-uncommitted / --backfilled!
  assert_eq(
    run_sim_observe(
      wiki,
      "hardened-entry",
      1,
      "Too early uncommitted",
      ["0"],
      "llm-wiki/sim/observations/2026-11-28-collect.log",
      None,
      Some("2026-11-28T15:30"),
      false,
      now_override=Some("2026-11-28T15:30"),
    ),
    3,
  )
  // Commit prediction -> observe now succeeds!
  ignore(run_capture(["git", "add", "."], repo))
  ignore(
    run_capture(
      [
        "env", "GIT_AUTHOR_DATE=2026-11-28T15:05:00+00:00",
        "GIT_COMMITTER_DATE=2026-11-28T15:05:00+00:00", "git", "commit", "-m",
        "commit-prediction",
      ],
      repo,
    ),
  )
  assert_eq(
    run_sim_observe(
      wiki,
      "hardened-entry",
      1,
      "Verified after prediction commit",
      ["0"],
      "llm-wiki/sim/observations/2026-11-28-collect.log",
      None,
      Some("2026-11-28T15:30"),
      false,
      now_override=Some("2026-11-28T15:30"),
    ),
    0,
  )
  // S11: Even after mutating working tree docs/guide.md, commit:<sha>:<path> evidence STILL passes!
  write_ok(@core.path_join(repo, "docs/guide.md"), "Updated prose.\n")
  // S14: Add backfilled missed baseline attempt A0 via --backfilled --attempt-num 0
  assert_eq(
    run_sim_attempt(
      wiki,
      "hardened-entry",
      "Initial incomplete attempt",
      "Baseline before full scan",
      ["moon_manifest_syntax_errors == 0"],
      "2026-11-28,r1,core,neon",
      false,
      None,
      None,
      Some("commit:HEAD:docs/guide.md"),
      Some("24h"),
      [],
      true,
      Some("2026-11-28T14:30"),
      attempt_num_opt=Some(0),
      now_override=Some("2026-11-28T15:40"),
    ),
    0,
  )
  assert_eq(
    run_sim_observe(
      wiki,
      "hardened-entry",
      0,
      "Initial attempt missed legacy manifest",
      ["1"],
      "llm-wiki/sim/observations/2026-11-28-collect.log",
      None,
      Some("2026-11-28T14:45"),
      false,
      backfilled=true,
      now_override=Some("2026-11-28T15:40"),
    ),
    0,
  )
  assert_eq(run_sim_index(wiki), 0)
  // Commit observed state so S2 append-only git check locks observed: lines
  ignore(run_capture(["git", "add", "."], repo))
  ignore(
    run_capture(
      [
        "env", "GIT_AUTHOR_DATE=2026-11-28T15:45:00+00:00",
        "GIT_COMMITTER_DATE=2026-11-28T15:45:00+00:00", "git", "commit", "-m",
        "commit-observed",
      ],
      repo,
    ),
  )
  let rep_ok = compute_sim_lint(wiki, 7, Some("2026-11-28T16:00"))
  assert_eq(rep_ok.failures, [])
  assert_true(rep_ok.backfilled_observations >= 1)

  // S18: Checking lint > 2 full windows later (2026-11-30T16:00 > 15:30 + 48h) MUST FAIL as overdue!
  let rep_overdue = compute_sim_lint(wiki, 7, Some("2026-11-30T16:00"))
  let mut saw_overdue = false
  for f in rep_overdue.failures {
    if f.contains("overdue recheck") {
      saw_overdue = true
    }
  }
  assert_true(saw_overdue)

  // S2: Mutate committed observed: line in place -> MUST FAIL append-only history check!
  let entry_p = @core.path_join(sim, "hardened-entry.md")
  let orig_txt = match fs_read_string_opt(entry_p) {
    Some(s) => s
    None => ""
  }
  write_ok(
    entry_p,
    @core.replace_all(orig_txt, "Verified after prediction commit", "Rewritten in place"),
  )
  let rep_mut = compute_sim_lint(wiki, 7, Some("2026-11-28T16:00"))
  let mut saw_append_fail = false
  for f in rep_mut.failures {
    if f.contains("append-only history violation") {
      saw_append_fail = true
    }
  }
  assert_true(saw_append_fail)
  // Restore clean committed text
  write_ok(entry_p, orig_txt)

  // S1 + S3 + S10 + S5 + S12 + S19 negative controls in a separate entry
  let bad_p = @core.path_join(sim, "bad-controls.md")
  write_ok(
    bad_p,
    "---\nid: bad-controls\nroot_cause: Negative control checks\nopened: 2026-11-28\naliases: \n---\n# bad-controls\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T16:20 | deployed_at=2026-11-28T16:20\n- edit: Edit referencing held_out_tests/x.mbt\n- why: Reason\n- predict: moon_manifest_syntax_errors == 0\n- observed: 2026-11-28T16:10 | met | moon_manifest_syntax_errors=0 | Obs before recorded | src docs/guide.md\n- recheck: 2026-11-28T17:00 | met | moon_manifest_syntax_errors=0 | window 2026-11-28T16:10..2026-11-28T17:00 | streak=2 | src does/not/exist.py\n- window: 24h\n- evidence: commit:HEAD:docs/guide.md\n",
  )
  let rep_bad = compute_sim_lint(wiki, 7, Some("2026-11-28T18:00"))
  let mut saw_s1 = false
  let mut saw_s3 = false
  let mut saw_s5 = false
  let mut saw_s10 = false
  let mut saw_s12 = false
  let mut saw_s19 = false
  for f in rep_bad.failures {
    if f.contains("exceeds computed windowed streak") {
      saw_s1 = true
    }
    if f.contains("non-existent src path") {
      saw_s3 = true
    }
    if f.contains("precedes attempt recorded timestamp") {
      saw_s5 = true
    }
    if f.contains("does not mention predicted metric") {
      saw_s10 = true
    }
    if f.contains("after its own audit 'r1' closed") {
      saw_s12 = true
    }
    if f.contains("held_out_tests/") {
      saw_s19 = true
    }
  }
  assert_true(saw_s1)
  assert_true(saw_s3)
  assert_true(saw_s5)
  assert_true(saw_s10)
  assert_true(saw_s12)
  assert_true(saw_s19)
  fs_remove_file_opt(bad_p)

  // S15 + S16 + S17: Named target-list predictions, full untruncated show --all --json & prompt-pack
  assert_eq(
    run_sim_new(
      wiki,
      "target-list-demo",
      "Named target evaluation demo",
      None,
      Some("2026-11-28"),
    ),
    0,
  )
  assert_eq(
    run_sim_attempt(
      wiki,
      "target-list-demo",
      "Fix two of three targets",
      "Per-target tracking",
      ["targets: [t-alpha, t-beta, t-gamma]"],
      "2026-11-28,r1,core,neon",
      false,
      None,
      None,
      Some("commit:HEAD:docs/guide.md"),
      Some("24h"),
      [],
      false,
      Some("2026-11-28T15:00"),
      now_override=Some("2026-11-28T15:00"),
    ),
    0,
  )
  assert_eq(
    run_sim_observe(
      wiki,
      "target-list-demo",
      1,
      "Two fixed, one missed",
      [],
      "llm-wiki/sim/observations/2026-11-28-collect.log",
      None,
      Some("2026-11-28T15:20"),
      false,
      allow_uncommitted=true,
      fixed_targets=["t-alpha", "t-beta"],
      missed_targets=["t-gamma"],
      now_override=Some("2026-11-28T15:20"),
    ),
    0,
  )
  match load_sim_entry_by_id(wiki, "target-list-demo") {
    Ok(te) => {
      assert_eq(te.attempts[0].fixed_targets(), ["t-alpha", "t-beta"])
      assert_eq(te.attempts[0].missed_targets(), ["t-gamma"])
      assert_eq(te.attempts[0].get("pass_rate"), "2/3")
      assert_eq(te.attempts[0].final_verdict(), "missed")
    }
    Err(msg) => {
      host_rm_rf(tmp)
      fail(msg)
    }
  }
  assert_eq(run_sim_index(wiki), 0)
  assert_eq(run_sim_show(wiki, None, true, true), 0)
  assert_eq(run_sim_prompt_pack(wiki, true), 0)
  let rep_final = compute_sim_lint(wiki, 7, Some("2026-11-28T16:00"))
  assert_eq(rep_final.failures, [])

  host_rm_rf(tmp)
}
