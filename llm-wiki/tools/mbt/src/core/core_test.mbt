///|
/// Comprehensive multi-target unit tests for pure MoonBit wiki & SIM core logic.
/// Runs cleanly on `native`, `wasm`, and `js`.

///|
test "frontmatter parsing and required key checks" {
  let md = "---\ntitle: \"Selune Platform\"\ntype: entity\ntags: moonbit, selune\nsources: CONTRACTS.md\nlast_updated: 2026-11-28\n---\n\n# Selune\n\nBody text here.\n"
  let (fm_opt, body) = @core.parse_front_matter(md)
  match fm_opt {
    Some(fm) => {
      assert_eq(fm.get("title"), Some("Selune Platform"))
      assert_eq(fm.get("type"), Some("entity"))
      assert_eq(fm.get("last_updated"), Some("2026-11-28"))
    }
    None => fail("expected frontmatter")
  }
  assert_true(body.contains("# Selune"))
  assert_eq(@core.missing_front_matter_keys(fm_opt, false), [])
  assert_eq(
    @core.missing_front_matter_keys(fm_opt, true),
    ["date", "source_file", "source_url"],
  )
  let (none_fm, _) = @core.parse_front_matter("# No frontmatter\nHello\n")
  assert_true(none_fm is None)
  assert_eq(@core.missing_front_matter_keys(none_fm, false).length(), 5)
}

///|
test "wikilink and mdlink extraction" {
  let text = "See [[SelunePlatform]], [[MarsObligationCompiler|MARS]], [[ThreeLevelAssurance#Level2]], [doc](entities/SelunePlatform.md#top), and [ext](https://example.com/a.md)."
  assert_eq(
    @core.extract_wikilinks(text),
    ["SelunePlatform", "MarsObligationCompiler", "ThreeLevelAssurance"],
  )
  assert_eq(
    @core.extract_mdlinks(text),
    ["entities/SelunePlatform.md", "https://example.com/a.md"],
  )
}

///|
test "summary extraction strips markdown and caps length" {
  let body = "# Heading\n\n| col |\n| --- |\n\n1. skipped item\n\n- **Selune** links to [[WorktreeCells|cells]] for isolated execution. Second sentence ignored.\n"
  assert_eq(
    @core.extract_summary(body),
    "Selune links to WorktreeCells for isolated execution.",
  )
  let long_body = "Alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau."
  let sum = @core.extract_summary(long_body)
  assert_true(sum.length() <= 180)
  assert_true(sum.has_suffix("..."))
}

///|
test "prose hygiene detects dashes, spaced hyphens, emails, and respects code fences" {
  let prose = "Clean line with `foo - bar` inline code.\n| --- | --- |\nBad em \u{2014} dash.\nBad en \u{2013} dash.\nBad spaced - hyphen.\nBad double -- hyphen.\n```\nInside code \u{2014} dash ignored.\nsecret@example.org\n```\n"
  let hits = @core.check_prose_hits(prose, "wiki/test.md")
  let mut dashes = 0
  let mut emails = 0
  for h in hits {
    if h.0 == "dashes" {
      dashes = dashes + 1
    } else if h.0 == "email" {
      emails = emails + 1
    }
  }
  assert_eq(dashes, 4)
  assert_eq(emails, 1)
}

///|
test "stale path detection flags home paths and windows mounts but allows tilde" {
  let sample = "Good: ~/projects/selune\nBad1: /home/alice/repo/a.md\nBad2: /mnt/c/Users/test\n"
  let hits = @core.check_stale_paths(sample, "wiki/test.md")
  assert_eq(hits.length(), 2)
  assert_true(hits[0].contains(":2:"))
  assert_true(hits[1].contains(":3:"))
  assert_false(@core.has_stale_path_in_line("ok ~/home/foo/", true))
  assert_true(@core.has_stale_path_in_line("bad /home/alice/foo/", true))
}

///|
test "rolling log validator enforces format, ops, bullets, and chronology" {
  let good = "# Log\n\n## [2026-11-28 11:30] build | First step\n- Bullet one\n- Bullet two\n\n## [2026-11-28 12:00] audit | Second step\n- Checked everything\n"
  let (probs, count, newest) = @core.check_log(good)
  assert_eq(probs, [])
  assert_eq(count, 2)
  assert_eq(newest, "2026-11-28 12:00")

  let bad = "## [2026-11-28 12:00] bogusop | Bad op\n- One\nNot a bullet\n\n## [2026-11-28 11:00] build | Backwards time\n- One\n- Two\n- Three\n- Four\n- Five\n"
  let (bprobs, _, _) = @core.check_log(bad)
  assert_true(bprobs.length() >= 4)
}

///|
test "SOURCES.tsv parser checks header and column counts" {
  let tsv = "path\ttype\tdate\tnote\nCONTRACTS.md\tspec\t2026-11-28\tFrozen wire contracts\nbad_row_only_two\tcols\n"
  let (rows, errs, total) = @core.parse_sources_tsv(tsv)
  assert_eq(total, 2)
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].path, "CONTRACTS.md")
  assert_eq(errs.length(), 1)
}

///|
test "wiki index parsing, TF-IDF query ranking, and log tail" {
  let idx = "# Wiki Index\n\n## Entities (2)\n\n- [MARS Obligation Compiler](entities/MarsObligationCompiler.md): Deterministic obligation compiler for Lean and Quint.\n- [Worktree Cells](entities/WorktreeCells.md): Isolated worktree cells.\n"
  let entries = @core.parse_wiki_index_entries(idx)
  assert_eq(entries.length(), 2)
  assert_eq(entries[0].section, "entities")

  let pages : Map[String, String] = Map([])
  pages["entities/MarsObligationCompiler.md"] = "MARS compiles obligations into [[ThreeLevelAssurance]] and [[SelunePlatform]].\n"
  pages["entities/WorktreeCells.md"] = "Cells isolate edits.\n"
  let sim_md = "| [veil-mc](sim/veil-mc.md) | fixed | 1 | 0 | A1 | MARS Veil bound |\n"

  let res = @core.run_wiki_query("MARS", entries, pages, Some(sim_md), 8)
  assert_eq(res.status, "ok")
  assert_eq(res.provenance, "llm_wiki_compiled")
  assert_eq(res.commit_path_affected, false)
  assert_eq(res.source_wins, true)
  assert_eq(res.hits.length(), 1)
  assert_eq(res.hits[0].rel_path, "entities/MarsObligationCompiler.md")
  assert_eq(
    res.hits[0].wikilinks,
    ["ThreeLevelAssurance", "SelunePlatform"],
  )
  assert_eq(res.sim_matches.length(), 1)

  let log = "# Log\n\n## [2026-11-28 10:00] build | One\n- a\n\n## [2026-11-28 11:00] build | Two\n- b\n\n## [2026-11-28 12:00] build | Three\n- c\n"
  let tail = @core.extract_log_tail_blocks(log, 2)
  assert_eq(tail.length(), 2)
  assert_true(tail[0].contains("Two"))
  assert_true(tail[1].contains("Three"))
}

///|
test "datetime parsing, civil calendar leap years, and window parsing" {
  let leap = match @core.parse_iso_dt("2024-02-28T12:00") {
    Some(dt) => dt
    None => fail("expected valid leap date")
  }
  assert_eq(leap.add_minutes(2880L).format(), "2024-03-01T12:00")

  let nonleap = match @core.parse_iso_dt("2026-02-28T12:00") {
    Some(dt) => dt
    None => fail("expected valid non-leap date")
  }
  assert_eq(nonleap.add_minutes(1440L).format(), "2026-03-01T12:00")
  assert_eq(nonleap.add_minutes(4320L).diff_days(nonleap), 3)

  assert_eq(@core.parse_window_minutes("30m"), Ok(30L))
  assert_eq(@core.parse_window_minutes("6h"), Ok(360L))
  assert_eq(@core.parse_window_minutes("1.5h"), Ok(90L))
  assert_eq(@core.parse_window_minutes("2d"), Ok(2880L))
  assert_true(@core.parse_window_minutes("5w") is Err(_))
  assert_true(@core.parse_window_minutes("0h") is Err(_))

  assert_eq(@core.parse_window_seconds("24h"), Ok(86400L))
  assert_eq(@core.parse_window_seconds("30m"), Ok(1800L))
  assert_eq(@core.parse_window_seconds("2d"), Ok(172800L))
  assert_true(@core.parse_window_seconds("0m") is Err(_))

  match
    (
      @core.parse_iso_epoch_sec("2026-11-28T16:05"),
      @core.parse_iso_epoch_sec("2026-11-28T17:15"),
    ) {
    (Some(t1), Some(t2)) => assert_eq(t2 - t1, 4200L)
    _ => fail("expected valid epoch seconds")
  }
  match
    (
      @core.parse_iso_epoch_sec("2026-11-28T16:05:00Z"),
      @core.parse_iso_epoch_sec("2026-11-29T16:06:00Z"),
    ) {
    (Some(t1), Some(t2)) => assert_eq(t2 - t1, 86460L)
    _ => fail("expected valid ISO Z epoch seconds")
  }
  assert_eq(
    @core.parse_iso_epoch_sec("2026-11-28T09:05:00-07:00"),
    @core.parse_iso_epoch_sec("2026-11-28T16:05:00Z"),
  )
}

///|
test "SIM prediction parsing, judging, entry parsing, status transitions, and SIM.md rendering" {
  assert_eq(
    @core.judge_predictions(["moon_manifest_syntax_errors == 0"], ["0"]),
    Ok(("met", ["moon_manifest_syntax_errors=0"])),
  )
  assert_eq(
    @core.judge_predictions(["a <= 2", "b > 5.5"], ["a=2", "b=4.0"]),
    Ok(("missed", ["a=2", "b=4.0"])),
  )
  assert_eq(
    @core.judge_predictions(["a == 0"], ["a=nodata"]),
    Ok(("unknown", ["a=nodata"])),
  )

  let raw_entry = "---\nid: sample-issue\nroot_cause: Sample root cause\nopened: 2026-11-28\naliases: old-issue\n---\n# sample-issue\n\nSome context note.\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T10:00 | deployed_at=2026-11-28T10:00\n- edit: Fixed parser\n- why: Stops crash\n- predict: errs == 0\n- observed: 2026-11-28T12:00 | met | errs=0 | Verified | src report.md\n- recheck: 2026-11-29T12:01 | met | errs=0 | window 2026-11-28T12:00..2026-11-29T12:01 | streak=2 | src llm-wiki/tools/wiki-tool\n- window: 24h\n- evidence: path:README.md@abc\n"
  let entry = @core.parse_sim_entry("sample-issue.md", "sample-issue", raw_entry)
  assert_eq(entry.id(), "sample-issue")
  assert_eq(entry.aliases(), ["old-issue"])
  assert_eq(entry.attempts[0].streak(), 2)
  assert_eq(entry.status(), "fixed")
  assert_eq(entry.render(), raw_entry)

  let reg_entry = @core.parse_sim_entry(
    "reg-issue.md",
    "reg-issue",
    @core.replace_all(
      raw_entry,
      "recheck: 2026-11-29T12:01 | met | errs=0 | window 2026-11-28T12:00..2026-11-29T12:01 | streak=2",
      "recheck: 2026-11-29T12:01 | missed | errs=1 | window 2026-11-28T12:00..2026-11-29T12:01 | streak=0",
    ),
  )
  assert_eq(reg_entry.attempts[0].streak(), 0)
  assert_eq(reg_entry.status(), "regressed")

  let rendered_sim = @core.render_sim_index([entry, reg_entry])
  assert_true(
    rendered_sim.contains(
      "Generated by pure-MoonBit wiki-tool (./bin/selune wiki sim index).",
    ),
  )
  assert_false(rendered_sim.contains("sim.py"))
  assert_true(rendered_sim.contains("Entries 2: open 0, regressed 1, fixed 1."))
}

///|
test "SIM windowed streak enforcement rejects same-window rechecks and enforces full 24h windows" {
  // Case 1: Two met observations 70 minutes apart under window: 24h (even if stored streak=2)
  // MUST yield streak == 1 and status != fixed.
  let same_win_md = "---\nid: same-win\nroot_cause: Same window test\nopened: 2026-11-28\naliases: \n---\n# same-win\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T15:50 | deployed_at=2026-11-28T15:50\n- edit: Added bound\n- why: Prevent OOM\n- predict: errs == 0\n- observed: 2026-11-28T16:05 | met | errs=0 | Initial check | src audit/round1/SUMMARY.md\n- recheck: 2026-11-28T17:15 | met | errs=0 | window 2026-11-28T16:05..2026-11-28T17:15 | streak=2 | src llm-wiki/tools/wiki-tool\n- window: 24h\n- evidence: path:README.md@abc\n"
  let e_same = @core.parse_sim_entry("same-win.md", "same-win", same_win_md)
  assert_eq(e_same.attempts[0].streak(), 1)
  assert_true(e_same.status() != "fixed")
  assert_eq(e_same.status(), "open")
  assert_true(e_same.is_monitoring())
  let ev_same = e_same.attempts[0].evaluate_windows()
  assert_eq(ev_same.same_window_rechecks, 1)
  assert_eq(ev_same.next_eligible_at, "2026-11-29T16:05")
  let row_same = @core.sim_summary_row(e_same)
  assert_true(row_same.contains("met x1"))
  assert_true(row_same.contains("monitoring"))
  assert_true(row_same.contains("2026-11-29T16:05"))

  // Case 2: Two met observations 24 hours 1 minute apart under window: 24h
  // MUST yield streak == 2 and status == fixed (works with ISO-8601 Z timestamps too).
  let full_win_md = "---\nid: full-win\nroot_cause: Full window test\nopened: 2026-11-28\naliases: \n---\n# full-win\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T15:50 | deployed_at=2026-11-28T15:50\n- edit: Added bound\n- why: Prevent OOM\n- predict: errs == 0\n- observed: 2026-11-28T16:05:00Z | met | errs=0 | Initial check | src audit/round1/SUMMARY.md\n- recheck: 2026-11-29T16:06:00Z | met | errs=0 | window 2026-11-28T16:05..2026-11-29T16:06 | streak=2 | src llm-wiki/tools/wiki-tool\n- window: 24h\n- evidence: path:README.md@abc\n"
  let e_full = @core.parse_sim_entry("full-win.md", "full-win", full_win_md)
  assert_eq(e_full.attempts[0].streak(), 2)
  assert_eq(e_full.status(), "fixed")
  assert_false(e_full.is_monitoring())

  // Case 3: An early same-window recheck at +70m does NOT push back the +24h baseline;
  // a later genuine recheck at +24h 1m from the initial observation advances streak to 2.
  let multi_win_md = "---\nid: multi-win\nroot_cause: Multi recheck test\nopened: 2026-11-28\naliases: \n---\n# multi-win\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T15:50 | deployed_at=2026-11-28T15:50\n- edit: Added bound\n- why: Prevent OOM\n- predict: errs == 0\n- observed: 2026-11-28T16:05 | met | errs=0 | Initial check | src audit/round1/SUMMARY.md\n- recheck: 2026-11-28T17:15 | met | errs=0 | window 2026-11-28T16:05..2026-11-28T17:15 | streak=1 | src llm-wiki/tools/wiki-tool\n- recheck: 2026-11-29T16:06 | met | errs=0 | window 2026-11-28T16:05..2026-11-29T16:06 | streak=2 | src llm-wiki/tools/wiki-tool\n- window: 24h\n- evidence: path:README.md@abc\n"
  let e_multi = @core.parse_sim_entry("multi-win.md", "multi-win", multi_win_md)
  assert_eq(e_multi.attempts[0].streak(), 2)
  assert_eq(e_multi.status(), "fixed")

  // Case 4: A failed observation resets streak == 0 and marks status regressed.
  let fail_md = "---\nid: fail-reset\nroot_cause: Fail reset test\nopened: 2026-11-28\naliases: \n---\n# fail-reset\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T15:50 | deployed_at=2026-11-28T15:50\n- edit: Added bound\n- why: Prevent OOM\n- predict: errs == 0\n- observed: 2026-11-28T16:05 | met | errs=0 | Initial check | src audit/round1/SUMMARY.md\n- recheck: 2026-11-29T16:06 | met | errs=0 | window 2026-11-28T16:05..2026-11-29T16:06 | streak=2 | src llm-wiki/tools/wiki-tool\n- recheck: 2026-11-30T16:10 | missed | errs=1 | window 2026-11-29T16:06..2026-11-30T16:10 | streak=0 | src llm-wiki/tools/wiki-tool\n- window: 24h\n- evidence: path:README.md@abc\n"
  let e_fail = @core.parse_sim_entry("fail-reset.md", "fail-reset", fail_md)
  assert_eq(e_fail.attempts[0].streak(), 0)
  assert_eq(e_fail.status(), "regressed")
}

///|
test "WCAG 2.1 contrast calculation, DTCG alias resolution, Veil and stale markers" {
  match @core.contrast_ratio("#000000", "#FFFFFF") {
    Some(r) => assert_true(r > 20.99 && r < 21.01)
    None => fail("expected valid ratio")
  }
  let pass_json = "{\"ref\":{\"palette\":{\"bg\":{\"$value\":\"#070B16\"},\"fg\":{\"$value\":\"#F0F5FC\"}}},\"sys\":{\"color\":{\"midnight\":{\"surface\":{\"$value\":\"{ref.palette.bg}\"},\"onSurface\":{\"$value\":\"{ref.palette.fg}\"}}}}}"
  assert_eq(@core.wcag_contrast_failures_from_json(pass_json), 0)

  let fail_json = "{\"sys\":{\"color\":{\"dark\":{\"surface\":\"#555555\",\"onSurface\":\"#777777\"}}}}"
  assert_eq(@core.wcag_contrast_failures_from_json(fail_json), 1)

  // Trivial stub or comment-only mcStateBound MUST fail check_veil_mc_text
  assert_eq(@core.check_veil_mc_text(Some("val mcStateBound = true")), 1)
  assert_eq(
    @core.check_veil_mc_text(
      Some(
        "// module cell_lifecycle_mc { val mcStateBound: bool = staleCasRefusals <= 1 and c.version <= 6 }",
      ),
    ),
    1,
  )
  assert_eq(
    @core.check_veil_mc_text(
      Some(
        "module cell_lifecycle_mc {\n  val mcStateBound: bool =\n    staleCasRefusals <= 1 and CELLS.forall(c => cells.get(c).version <= 6)\n}\n",
      ),
    ),
    0,
  )
  assert_eq(@core.check_veil_mc_text(Some("val other = true")), 1)
  assert_eq(@core.check_veil_mc_text(None), 1)

  // Lean proof check ignores sorry in comments and rejects sorry/admit in code
  let good_lean = "/-! Zero `sorry` in this proof -/\nquint_module \"cell_lifecycle.qnt\"\ntheorem ok : True := trivial\n"
  let bad_lean = "quint_module \"cell_lifecycle.qnt\"\ntheorem bad : True := by sorry\n"
  assert_eq(@core.check_lean_proof_no_sorry(Some(good_lean)), 0)
  assert_eq(@core.check_lean_proof_no_sorry(Some(bad_lean)), 1)
  assert_eq(@core.check_lean_proof_no_sorry(None), 1)
  assert_eq(
    @core.check_stale_markers(
      Some("Quint 0.35.0"),
      Some("quint = \"0.35.0\""),
      Some("Selune"),
    ),
    0,
  )
  assert_eq(
    @core.check_stale_markers(
      Some("Quint 0.34.0"),
      Some("quint = \"0.34.0\""),
      Some("MoonBit Agentic Platform (formerly ...)"),
    ),
    3,
  )
}

///|
test "lex_compare uses true lexicographical order rather than shortlex" {
  let items = [
    "wcag-contrast-drift", "stale-metric-drift", "veil-mc-state-explosion",
    "moon-mod-manifest-syntax",
  ]
  @core.sort_strings_lex(items)
  assert_eq(
    items,
    [
      "moon-mod-manifest-syntax", "stale-metric-drift",
      "veil-mc-state-explosion", "wcag-contrast-drift",
    ],
  )
}

///|
test "orphans fail lint, stale_sources warn only, and frontmatter missing count gates checks" {
  let rep = @core.WikiLintReport::new()
  rep.orphans.push("entities/Lonely.md")
  assert_eq(rep.failing_categories(), ["orphans"])
  assert_eq(rep.failure_count(), 1)
  let txt = rep.format_text(1, 1, 0, 0, 1, 1)
  assert_true(txt.contains("## orphans (1) FAIL"))
  assert_true(txt.contains("RESULT: FAIL orphans"))

  let rep_warn = @core.WikiLintReport::new()
  rep_warn.stale_sources.push("CONTRACTS.md: pinned sha256:aaa drifted")
  assert_eq(rep_warn.failing_categories(), [])
  assert_eq(rep_warn.failure_count(), 0)
  let wtxt = rep_warn.format_text(1, 0, 0, 0, 1, 1)
  assert_true(wtxt.contains("## stale_sources (1) warn"))
  assert_true(wtxt.contains("RESULT: PASS"))

  let (mc, mkeys) = @core.check_front_matter_missing(None, true)
  assert_eq(mc, 8)
  assert_eq(mkeys.length(), 8)
}

///|
test "SOURCES.tsv 5-column sha256 parsing, strict append-only log, and claim-date/contradiction checks" {
  let valid_hex = "534bbefbc3044b379efda8129839019055ad7784a6f1f420a1c544bed283e44f"
  let tsv5 = "path\ttype\tdate\tnote\tsha256\nCONTRACTS.md\tspec\t2026-11-28\tPinned\t" +
    valid_hex +
    "\nBAD.md\tspec\t2026-11-28\tBad digest\tnot-a-sha\n"
  let (rows, errs, total) = @core.parse_sources_tsv(tsv5)
  assert_eq(total, 2)
  assert_eq(rows.length(), 1)
  assert_eq(rows[0].sha256, valid_hex)
  assert_eq(errs.length(), 1)

  // Strict monotonic log rejects out-of-order note entries too
  let back_note = "## [2026-11-28 12:00] build | One\n- ok\n\n## [2026-11-28 11:00] note | Backwards note\n- nope\n"
  let (lprobs, _, _) = @core.check_log(back_note)
  assert_eq(lprobs.length(), 1)

  // Append-only prefix check
  let base_log = "# Log\n\n## [2026-11-28 10:00] build | One\n- a\n"
  assert_eq(
    @core.check_log_append_only(
      base_log,
      base_log + "\n## [2026-11-28 11:00] build | Two\n- b\n",
    ),
    None,
  )
  assert_true(
    @core.check_log_append_only(
      base_log,
      "# Log\n\n## [2026-11-28 10:00] build | Edited\n- a\n",
    ) is Some(_),
  )

  // Claim-date & open contradiction checks
  let sdates : Map[String, String] = Map([("CONTRACTS.md", "2026-12-01")])
  let stale = @core.check_page_source_dates(
    "entities/Demo.md",
    "2026-11-28",
    "CONTRACTS.md",
    sdates,
  )
  assert_eq(stale.length(), 1)
  let open_c = @core.check_open_contradictions(
    "## Summary\n\nOk.\n\n## Contradictions\n\n- [OPEN] Claims conflict with newer spec\n",
    "sources/demo.md",
  )
  assert_eq(open_c.length(), 1)
}

///|
test "SIM append-only history check detects in-place mutation and allows appends (S2)" {
  let head_md = "---\nid: demo\nroot_cause: Demo\nopened: 2026-11-28\naliases: \n---\n# demo\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T15:00 | deployed_at=2026-11-28T15:00\n- edit: Fix\n- why: Reason\n- predict: m == 0\n- observed: 2026-11-28T16:05 | met | m=0 | Initial | src audit/round1/SUMMARY.md\n- recheck: 2026-11-28T17:15 | met | m=0 | window 2026-11-28T16:05..2026-11-28T17:15 | streak=2 | src llm-wiki/tools/sim_collectors/selune_metrics.py\n- window: 24h\n- evidence: path:README.md@abc\n"
  let appended_md = head_md +
    "- correction: 2026-11-28T17:15 | corrected streak to 1\n- recheck: 2026-11-28T23:30 | met | m=0 | window 2026-11-28T16:05..2026-11-28T23:30 | streak=1 | src llm-wiki/sim/observations/2026-11-28-collect.log\n"
  assert_eq(@core.check_sim_history_append_only(head_md, appended_md, "sim/demo.md"), [])

  let mutated_md = @core.replace_all(head_md, "streak=2", "streak=1")
  let errs = @core.check_sim_history_append_only(head_md, mutated_md, "sim/demo.md")
  assert_eq(errs.length(), 1)
  assert_true(errs[0].contains("append-only history violation"))
}

///|
test "SIM target-list predictions, MoonBit manifest DSL checker, dynamic drift pins, and held_out guard (S8, S9, S15, S19)" {
  // S15: Target lists with per-target fixed/missed/passed/total
  assert_eq(
    @core.parse_prediction_any("targets: [auth-rename, cache-key, ogs-schema]"),
    Ok(@core.Targets(["auth-rename", "cache-key", "ogs-schema"])),
  )
  match
    @core.judge_target_predictions(
      ["auth-rename", "cache-key", "ogs-schema"],
      ["fixed=auth-rename,cache-key", "missed=ogs-schema"],
    ) {
    Ok((verdict, out, _shown)) => {
      assert_eq(verdict, "missed")
      assert_eq(out.fixed, ["auth-rename", "cache-key"])
      assert_eq(out.missed, ["ogs-schema"])
      assert_eq(out.passed, 2)
      assert_eq(out.total, 3)
    }
    Err(msg) => fail("unexpected target judge err: " + msg)
  }
  assert_eq(
    @core.judge_predictions(
      ["targets: [t1, t2]"],
      ["t1=pass", "t2=fixed"],
    ),
    Ok(("met", ["passed/total=2/2", "fixed=[t1,t2]", "missed=[]"])),
  )

  // S8: MoonBit RC1 manifest DSL validation
  assert_eq(
    @core.check_moon_manifest_dsl(
      "moon.mod",
      "name = \"hoskinson/demo\"\nversion = \"0.1.0\"\nimport {\n  \"moonbitlang/x@0.5.9\",\n}\n",
    ),
    0,
  )
  assert_eq(@core.check_moon_manifest_dsl("moon.mod.json", "{}"), 1)
  assert_eq(
    @core.check_moon_manifest_dsl(
      "moon.mod",
      "name = \"hoskinson/bad\"\ndeps = [\"a/b\"]\n",
    ),
    1,
  )
  assert_eq(@core.check_moon_manifest_dsl("moon.pkg", "{ \"import\": [] }"), 1)
  assert_eq(
    @core.check_moon_manifest_dsl("moon.pkg", "import {\n  \"a/b\",\n}\n"),
    0,
  )

  // S9: Dynamic toolchain.lock pin parser and doc metric drift checker
  let lock = "[verification]\nlean = \"4.35.0\"\nsolvers = [\"z3 5.3.3\", \"cvc5 1.4.2\"]\n[platform]\nquint = \"0.35.0\"\n"
  let pins = @core.parse_toolchain_lock_pins(lock)
  assert_eq(pins.quint, "0.35.0")
  assert_eq(pins.lean, "4.35.0")
  assert_eq(pins.z3, "5.3.3")
  assert_eq(pins.cvc5, "1.4.2")
  assert_eq(
    @core.check_doc_metric_drift(
      "docs/clean.md",
      "Uses Quint 0.35.0, Lean 4.35.0, Z3 5.3.3, cvc5 1.4.2, and all 22 libs/* modules.\n",
      pins,
      22,
    ),
    [],
  )
  let drift_hits = @core.check_doc_metric_drift(
    "docs/stale.md",
    "Uses Quint 0.34.0 and all 20 libraries with llm-wiki/tools/{lint,sim}.py.\n",
    pins,
    22,
  )
  assert_eq(drift_hits.length(), 3)

  // S19: held_out_tests reference guard + context/carried_from frontmatter round-trip
  assert_true(@core.references_held_out_tests("beta-app/ledgerflow/held_out_tests/a.mbt"))
  assert_false(@core.references_held_out_tests("libs/cli/cmd/facts.mbt"))
  let ctx_md = "---\nid: ctx-demo\nroot_cause: Context test\nopened: 2026-11-28\naliases: \ncontext: rev=975e0a4 model=gemini-4-neon-xhigh\ncarried_from: round1-session\n---\n# ctx-demo\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T10:00 | deployed_at=2026-11-28T10:00 | written_at=2026-11-28T10:00 | commit=975e0a4 | context=rev=975e0a4 | carried_from=session-0\n- edit: Fix\n- why: Reason\n- predict: errs == 0\n- observed: (pending)\n- window: 24h\n- evidence: path:README.md@abc\n"
  let parsed_ctx = @core.parse_sim_entry("ctx-demo.md", "ctx-demo", ctx_md)
  assert_eq(parsed_ctx.render(), ctx_md)
}

///|
test "a full day across representable timestamps" {
  let sample =
    #|---
    #|id: window-boundary
    #|root_cause: Probe full-day rule
    #|opened: 2026-11-28
    #|aliases:
    #|---
    #|# window-boundary
    #|## A1 | date=2026-11-28 | audit=r1 | lane=core | model=example | state=deployed | recorded=2026-11-28T15:50 | deployed_at=2026-11-28T15:50
    #|- edit: Change an experiment
    #|- why: Check the timing boundary
    #|- predict: errs == 0
    #|- window: 24h
    #|- evidence: path:README.md@abc
  let read = fn(first : String, second : String) {
    let data = sample + "\n" +
      "- observed: " + first + " | met | errs=0 | Initial observation | src README.md\n" +
      "- recheck: " + second + " | met | errs=0 | window " + first + ".." +
      second + " | streak=2 | src README.md\n"
    let entry = @core.parse_sim_entry("window-boundary.md", "window-boundary", data)
    let attempt = entry.attempts[0]
    let streaks = attempt.recheck_expected_streaks(fn(_) { true })
    (entry.status(), streaks[0].1, attempt.evaluate_windows().next_eligible_at)
  }
  assert_eq(read("2026-11-28T16:05:00Z", "2026-11-29T16:04:59Z"), ("open", 1, "2026-11-29T16:05"))
  assert_eq(read("2026-11-28T16:05:00Z", "2026-11-29T17:05:00+01:00"), ("fixed", 2, "2026-11-30T16:05"))
  assert_eq(read("2026-11-28T16:05:00.900Z", "2026-11-29T16:05:00.100Z"), ("open", 1, "2026-11-29T16:06"))
  assert_eq(read("2026-11-28T16:05:00.9Z", "2026-11-29T17:05:00.9000+01:00"), ("fixed", 2, "2026-11-30T16:06"))

  // Finding 7-1 (shortlex regression): unequal stripped fraction lengths MUST use decimal lex order!
  // .900Z ("9") vs next-day .120Z ("12"): true elapsed is 86399.22s -> MUST borrow 1s & NOT close early!
  assert_eq(
    @core.elapsed_iso_seconds("2026-11-29T16:05:00.120Z", "2026-11-28T16:05:00.900Z"),
    Some(86399L),
  )
  assert_eq(read("2026-11-28T16:05:00.900Z", "2026-11-29T16:05:00.120Z"), ("open", 1, "2026-11-29T16:06"))
  // .05Z ("05") vs .1Z ("1") and reverse order
  assert_eq(
    @core.elapsed_iso_seconds("2026-11-29T16:05:00.1Z", "2026-11-28T16:05:00.05Z"),
    Some(86400L),
  )
  assert_eq(read("2026-11-28T16:05:00.05Z", "2026-11-29T16:05:00.1Z"), ("fixed", 2, "2026-11-30T16:06"))
  assert_eq(
    @core.elapsed_iso_seconds("2026-11-29T16:05:00.05Z", "2026-11-28T16:05:00.1Z"),
    Some(86399L),
  )
  assert_eq(read("2026-11-28T16:05:00.1Z", "2026-11-29T16:05:00.05Z"), ("open", 1, "2026-11-29T16:06"))
  // .1Z ("1") vs .12Z ("12") and reverse
  assert_eq(
    @core.elapsed_iso_seconds("2026-11-29T16:05:00.12Z", "2026-11-28T16:05:00.1Z"),
    Some(86400L),
  )
  assert_eq(
    @core.elapsed_iso_seconds("2026-11-29T16:05:00.1Z", "2026-11-28T16:05:00.12Z"),
    Some(86399L),
  )
}

///|
test "PR #7 hardening: fractional observation sort, strict 2-digit fields, offsets, >9 digits, epoch, leap seconds, and checked windows" {
  // 7-1: SimAttempt::observations() sorts sub-second timestamps in decimal lex order, NOT shortlex
  let sort_md =
    #|---
    #|id: sort-frac
    #|root_cause: Fractional sort order check
    #|opened: 2026-11-28
    #|aliases:
    #|---
    #|# sort-frac
    #|## A1 | date=2026-11-28 | audit=r1 | lane=core | model=example | state=deployed | recorded=2026-11-28T16:00:00Z | deployed_at=2026-11-28T16:00:00Z
    #|- edit: Test
    #|- why: Check sort
    #|- predict: errs == 0
    #|- observed: 2026-11-28T16:05:00.900Z | met | errs=0 | fourth | src README.md
    #|- recheck: 2026-11-28T16:05:00.120Z | met | errs=0 | third | streak=1 | src README.md
    #|- recheck: 2026-11-28T16:05:00.050Z | met | errs=0 | first | streak=1 | src README.md
    #|- recheck: 2026-11-28T16:05:00.100Z | met | errs=0 | second | streak=1 | src README.md
    #|- window: 24h
    #|- evidence: path:README.md@abc
  let se = @core.parse_sim_entry("sort-frac.md", "sort-frac", sort_md)
  let obs_sorted = se.attempts[0].observations()
  assert_eq(obs_sorted.length(), 4)
  assert_eq(obs_sorted[0].at, "2026-11-28T16:05:00.050Z")
  assert_eq(obs_sorted[1].at, "2026-11-28T16:05:00.100Z")
  assert_eq(obs_sorted[2].at, "2026-11-28T16:05:00.120Z")
  assert_eq(obs_sorted[3].at, "2026-11-28T16:05:00.900Z")

  // 7.1 / 7-2 / 7-3: parse_iso_dt converts offsets to UTC (never strips offset blindly),
  // and norm_iso_instant canonicalizes space-separated + offset + trailing zeros to UTC
  assert_eq(
    @core.parse_iso_dt("2026-11-28T09:05:00-07:00").map(fn(d) { d.format() }),
    Some("2026-11-28T16:05"),
  )
  match @core.norm_iso_instant("2026-11-28 09:05:00.9000-07:00") {
    Ok((canon, _)) => assert_eq(canon, "2026-11-28T16:05:00.9Z")
    Err(msg) => fail("unexpected norm error: " + msg)
  }
  match @core.norm_iso_instant("2026-11-29 16:05:00") {
    Ok((canon, _)) => assert_eq(canon, "2026-11-29T16:05:00Z")
    Err(msg) => fail("unexpected norm error: " + msg)
  }

  // >9 fractional digits precision preserved without integer overflow
  assert_eq(
    @core.elapsed_iso_seconds(
      "2026-11-29T16:05:00.123456789012344Z",
      "2026-11-28T16:05:00.123456789012345Z",
    ),
    Some(86399L),
  )
  assert_eq(
    @core.elapsed_iso_seconds(
      "2026-11-29T16:05:00.123456789012345000Z",
      "2026-11-28T16:05:00.123456789012345Z",
    ),
    Some(86400L),
  )

  // Dates around Unix epoch & Gregorian century leap-year rules
  assert_eq(
    @core.elapsed_iso_seconds("1970-01-01T23:59:59.120Z", "1969-12-31T23:59:59.900Z"),
    Some(86399L),
  )
  assert_eq(
    @core.elapsed_iso_seconds("1970-01-01T23:59:59.100Z", "1969-12-31T23:59:59.100Z"),
    Some(86400L),
  )
  assert_eq(@core.parse_iso_instant("1900-02-29T00:00:00Z"), None)
  assert_true(@core.parse_iso_instant("2000-02-29T00:00:00Z") is Some(_))
  assert_eq(@core.parse_iso_instant("2100-02-29T00:00:00Z"), None)

  // Negative offsets across day boundary + compact ±HHMM form
  assert_eq(
    @core.parse_iso_instant("2026-11-28T22:30:00-0500"),
    @core.parse_iso_instant("2026-11-29T03:30:00Z"),
  )

  // Empty fraction, leap-second, signed/whitespace 2-digit fields, and year-bound rejections (7.3)
  assert_eq(@core.parse_iso_instant("2026-11-28T16:05:00.Z"), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T16:05:00."), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T23:59:60Z"), None)
  assert_eq(@core.parse_iso_instant("2026-12-31T23:59:60.500Z"), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T+1:05:00Z"), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T 1:05:00Z"), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T16:+5:00Z"), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T16:05:+1Z"), None)
  assert_eq(@core.parse_iso_instant("2026-11-28T16:05:00++1:00"), None)
  assert_eq(@core.parse_iso_instant("0000-01-01T00:00:00Z"), None)
  assert_eq(@core.parse_iso_instant("9999-12-31T23:30:00-02:00"), None)
  assert_eq(@core.parse_iso_instant("0001-01-01T00:30:00+02:00"), None)

  // Exact integer window parsing & checked bounds (7.3)
  assert_eq(@core.parse_window_seconds("1.5h"), Ok(5400L))
  assert_eq(@core.parse_window_seconds("0.25m"), Ok(15L))
  assert_eq(@core.parse_window_seconds("0.016666666666666667m"), Ok(1L))
  assert_true(@core.parse_window_seconds("999999999d") is Err(_))
  assert_eq(@core.checked_add_epoch_seconds(@core.sim_max_epoch_sec, 1L), None)
  assert_eq(@core.checked_add_epoch_seconds(@core.sim_min_epoch_sec, -1L), None)
}

///|
test "Issue #4 (4.3): duplicate observed: bypass rejected and strict history prefix enforced" {
  let base_pending =
    #|---
    #|id: prefix-demo
    #|root_cause: Prefix history test
    #|opened: 2026-11-28
    #|aliases:
    #|---
    #|# prefix-demo
    #|## A1 | date=2026-11-28 | audit=r1 | lane=core | model=example | state=deployed | recorded=2026-11-28T15:00:00Z | deployed_at=2026-11-28T15:00:00Z
    #|- edit: Fix
    #|- why: Reason
    #|- predict: m == 0
    #|- observed: (pending)
    #|- window: 24h
    #|- evidence: path:README.md@abc
  let first_obs = @core.replace_all(
    base_pending,
    "- observed: (pending)",
    "- observed: 2026-11-28T16:05:00Z | missed | m=1 | Initial miss | src log.txt",
  )
  // Pending -> first non-pending observation is permitted
  assert_eq(
    @core.check_sim_history_append_only(base_pending, first_obs, "sim/prefix-demo.md"),
    [],
  )

  // Prepending a fake `observed:` before committed `observed:` MUST FAIL (4.3)
  let dup_obs = @core.replace_all(
    first_obs,
    "- observed: 2026-11-28T16:05:00Z | missed | m=1 | Initial miss | src log.txt",
    "- observed: 2026-11-28T16:05:00Z | met | m=0 | Fake pass | src log.txt\n- observed: 2026-11-28T16:05:00Z | missed | m=1 | Initial miss | src log.txt",
  )
  let dup_errs = @core.check_sim_history_append_only(
    first_obs, dup_obs, "sim/prefix-demo.md",
  )
  assert_true(dup_errs.length() >= 1)
  assert_true(dup_errs[0].contains("duplicate observed:"))

  // Prepending a recheck BEFORE an existing committed recheck MUST FAIL (strict prefix, not subsequence)
  let with_rc1 = first_obs +
    "\n- recheck: 2026-11-29T16:05:00Z | met | m=0 | window 2026-11-28T16:05:00Z..2026-11-29T16:05:00Z | streak=1 | src log.txt\n"
  let prepended_rc = first_obs +
    "\n- recheck: 2026-11-28T17:00:00Z | met | m=0 | window 2026-11-28T16:05:00Z..2026-11-28T17:00:00Z | streak=1 | src log.txt" +
    "\n- recheck: 2026-11-29T16:05:00Z | met | m=0 | window 2026-11-28T16:05:00Z..2026-11-29T16:05:00Z | streak=1 | src log.txt\n"
  let pre_errs = @core.check_sim_history_append_only(
    with_rc1, prepended_rc, "sim/prefix-demo.md",
  )
  assert_true(pre_errs.length() >= 1)
  assert_true(pre_errs[0].contains("append-only history violation"))

  // Appending a new recheck + mutable metadata (`- correction:`) AFTER committed prefix PASSES
  let appended_ok = with_rc1 +
    "- correction: 2026-11-29T17:00:00Z | note\n- recheck: 2026-11-30T16:05:00Z | met | m=0 | window 2026-11-29T16:05:00Z..2026-11-30T16:05:00Z | streak=2 | src log.txt\n"
  assert_eq(
    @core.check_sim_history_append_only(with_rc1, appended_ok, "sim/prefix-demo.md"),
    [],
  )
}
