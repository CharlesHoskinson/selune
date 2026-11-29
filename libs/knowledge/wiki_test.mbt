///|
test "parse_wiki_frontmatter supports inline and YAML block lists and rejects missing frontmatter" {
  let md = "---\ntitle: \"MARS Obligation Compiler\"\ntype: entity\ntags: [mars, formal-verification, lean4]\nsources:\n  - docs/MARS.md\n  - mars-next/SUMMARY.md\nlast_updated: 2026-11-28\n---\n\n# MARS\n\nCompiles obligations to [[ThreeLevelAssurance]] and [[SelunePlatform|Selune]].\n"
  let (meta_opt, body) = @agentic_knowledge.parse_wiki_frontmatter(md)
  match meta_opt {
    Some(m) => {
      assert_eq(m.title, "MARS Obligation Compiler")
      assert_eq(m.page_type, "entity")
      assert_eq(m.tags, ["mars", "formal-verification", "lean4"])
      assert_eq(m.sources, ["docs/MARS.md", "mars-next/SUMMARY.md"])
      assert_eq(m.last_updated, "2026-11-28")
    }
    None => fail("expected parsed frontmatter")
  }
  assert_true(body.contains("# MARS"))

  let (none_meta, raw) = @agentic_knowledge.parse_wiki_frontmatter("# Plain page\nNo YAML here.\n")
  assert_eq(none_meta, None)
  assert_eq(raw, "# Plain page\nNo YAML here.\n")
}

///|
test "extract_wikilinks deduplicates plain, aliased, and anchored links" {
  let text = "Links to [[SelunePlatform]], [[MarsObligationCompiler|MARS]], [[ThreeLevelAssurance#Level-2]], and again [[SelunePlatform]]."
  assert_eq(
    @agentic_knowledge.extract_wikilinks(text),
    ["SelunePlatform", "MarsObligationCompiler", "ThreeLevelAssurance"],
  )
}

///|
test "parse_wiki_index parses lint.py --write-index sections and entries" {
  let idx = "# Wiki Index\n\n## Overview\n\n- [Overview](overview.md): where the program is\n- [Log](log.md): append-only rolling log\n\n## Entities (2)\n\n- [MARS Obligation Compiler](entities/MarsObligationCompiler.md): Deterministic obligation compiler for Lean and Quint.\n- [Worktree Cells](entities/WorktreeCells.md): Isolated Git worktree cells with single-collector GC.\n\n## Concepts (1)\n\n- [Three-Level Assurance](concepts/ThreeLevelAssurance.md): Separation of test, model, and theorem evidence.\n"
  let entries = @agentic_knowledge.parse_wiki_index(idx)
  assert_eq(entries.length(), 5)
  assert_eq(entries[0].section, "overview")
  assert_eq(entries[0].rel_path, "overview.md")
  assert_eq(entries[2].section, "entities")
  assert_eq(entries[2].title, "MARS Obligation Compiler")
  assert_eq(entries[2].rel_path, "entities/MarsObligationCompiler.md")
  assert_eq(entries[4].section, "concepts")
}

///|
test "parse_wiki_log_tail extracts chronological tail entries" {
  let log_md = "# Log\n\n## [2026-11-28 15:00] build | Initial scaffold\n- Created wiki folders\n- Added lint script\n\n## [2026-11-28 16:00] ingest | Ingested CONTRACTS.md\n- Summarized `contracts`\n\n## [2026-11-28 17:00] audit | Verified lint clean\n- 0 failures\n- 0 orphans\n"
  let tail2 = @agentic_knowledge.parse_wiki_log_tail(log_md, 2)
  assert_eq(tail2.length(), 2)
  assert_eq(tail2[0].timestamp, "2026-11-28 16:00")
  assert_eq(tail2[0].op, "ingest")
  assert_eq(tail2[0].bullets, ["Summarized `contracts`"])
  assert_eq(tail2[1].timestamp, "2026-11-28 17:00")
  assert_eq(tail2[1].op, "audit")
  assert_eq(tail2[1].bullets, ["0 failures", "0 orphans"])
}

///|
test "score_wiki_query, fail_open_wiki_query, and wiki_bundle_to_json" {
  let idx = "## Entities (2)\n\n- [MARS Obligation Compiler](entities/MarsObligationCompiler.md): Deterministic obligation compiler for Lean and Quint.\n- [Worktree Cells](entities/WorktreeCells.md): Isolated Git worktree cells with CAS convergence.\n"
  let entries = @agentic_knowledge.parse_wiki_index(idx)
  let pages : Map[String, String] = Map([])
  pages["entities/MarsObligationCompiler.md"] = "---\ntitle: MARS Obligation Compiler\ntype: entity\ntags: [mars, lean, quint]\nsources: [docs/MARS.md]\nlast_updated: 2026-11-28\n---\n\nMARS compiles obligations into [[ThreeLevelAssurance]] proofs.\n"
  pages["entities/WorktreeCells.md"] = "---\ntitle: Worktree Cells\ntype: entity\ntags: [git, cells]\nsources: [docs/WORKTREE-CELLS-INTEGRATION.md]\nlast_updated: 2026-11-28\n---\n\nCells isolate agent worktrees.\n"

  let bundle = @agentic_knowledge.fail_open_wiki_query(
    "MARS Lean obligations",
    @agentic_knowledge.WikiAvailable(entries, pages, ["sim:stale-metric-drift open"]),
  )
  assert_eq(bundle.provenance, "llm_wiki_compiled")
  assert_eq(bundle.status, "ok")
  assert_eq(bundle.commit_path_affected, false)
  assert_eq(bundle.source_wins, true)
  assert_eq(bundle.hits.length(), 1)
  assert_eq(bundle.hits[0].rel_path, "entities/MarsObligationCompiler.md")
  assert_eq(bundle.hits[0].wikilinks, ["ThreeLevelAssurance"])
  assert_eq(bundle.sim_warnings, ["sim:stale-metric-drift open"])

  let js = @agentic_knowledge.wiki_bundle_to_json(bundle)
  assert_true(js.contains("\"provenance\":\"llm_wiki_compiled\""))
  assert_true(js.contains("\"commit_path_affected\":false"))
  assert_true(js.contains("\"source_wins\":true"))
  assert_true(js.contains("MarsObligationCompiler.md"))

  // Fail-open degradation on unavailable/stale/corrupt wiki
  for st in [
    @agentic_knowledge.WikiUnavailable("llm-wiki missing"),
    @agentic_knowledge.WikiStale("index older than log"),
    @agentic_knowledge.WikiCorrupt("invalid frontmatter"),
  ] {
    let deg = @agentic_knowledge.fail_open_wiki_query("MARS", st)
    assert_eq(deg.status, "degraded")
    assert_eq(deg.commit_path_affected, false)
    assert_eq(deg.source_wins, true)
    assert_eq(deg.hits.length(), 0)
  }
}
