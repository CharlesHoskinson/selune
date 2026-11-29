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
test "summary extraction matches lint.py rules" {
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

  let raw_entry = "---\nid: sample-issue\nroot_cause: Sample root cause\nopened: 2026-11-28\naliases: old-issue\n---\n# sample-issue\n\nSome context note.\n\n## A1 | date=2026-11-28 | audit=r1 | lane=core | model=neon | state=deployed | recorded=2026-11-28T10:00 | deployed_at=2026-11-28T10:00\n- edit: Fixed parser\n- why: Stops crash\n- predict: errs == 0\n- observed: 2026-11-28T12:00 | met | errs=0 | Verified | src report.md\n- recheck: 2026-11-28T14:00 | met | errs=0 | window 2026-11-28T12:00..2026-11-28T14:00 | streak=2 | src collector\n- window: 24h\n- evidence: path:README.md@abc\n"
  let entry = @core.parse_sim_entry("sample-issue.md", "sample-issue", raw_entry)
  assert_eq(entry.id(), "sample-issue")
  assert_eq(entry.aliases(), ["old-issue"])
  assert_eq(entry.status(), "fixed")
  assert_eq(entry.render(), raw_entry)

  let reg_entry = @core.parse_sim_entry(
    "reg-issue.md",
    "reg-issue",
    @core.replace_all(
      raw_entry,
      "recheck: 2026-11-28T14:00 | met | errs=0 | window 2026-11-28T12:00..2026-11-28T14:00 | streak=2",
      "recheck: 2026-11-28T14:00 | missed | errs=1 | window 2026-11-28T12:00..2026-11-28T14:00 | streak=0",
    ),
  )
  assert_eq(reg_entry.status(), "regressed")

  let rendered_sim = @core.render_sim_index([entry, reg_entry])
  assert_true(rendered_sim.contains("Entries 2: open 0, regressed 1, fixed 1."))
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

  assert_eq(@core.check_veil_mc_text(Some("val mcStateBound = true")), 0)
  assert_eq(@core.check_veil_mc_text(Some("val other = true")), 1)
  assert_eq(@core.check_veil_mc_text(None), 1)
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
