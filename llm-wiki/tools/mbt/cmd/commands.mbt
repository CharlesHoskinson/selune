///|
/// Native wiki command implementations (`lint`, `index`, `status`, `query`, `log`).

///|
/// Collect all section pages under `<wiki_root>/wiki/{sources,entities,concepts,syntheses}/*.md`.
/// Returns ordered list of `(stem, rel_path)` plus section counts `(sources, entities, concepts, syntheses)`.
fn discover_wiki_pages(
  wiki_root : String,
) -> (Array[(String, String)], (Int, Int, Int, Int)) {
  let wiki_dir = @core.path_join(wiki_root, "wiki")
  let out : Array[(String, String)] = []
  let mut c_sources = 0
  let mut c_entities = 0
  let mut c_concepts = 0
  let mut c_syntheses = 0
  for sec in @core.wiki_sections {
    let sec_dir = @core.path_join(wiki_dir, sec)
    for f in fs_list_dir_sorted(sec_dir) {
      if f.has_suffix(".md") {
        let name = @core.slice(f, 0, f.length() - 3)
        out.push((name, sec + "/" + f))
        match sec {
          "sources" => c_sources = c_sources + 1
          "entities" => c_entities = c_entities + 1
          "concepts" => c_concepts = c_concepts + 1
          "syntheses" => c_syntheses = c_syntheses + 1
          _ => ()
        }
      }
    }
  }
  (out, (c_sources, c_entities, c_concepts, c_syntheses))
}

///|
fn write_wiki_index_file(
  wiki_root : String,
  all_pages : Array[(String, String)],
) -> Result[Unit, String] {
  let wiki_dir = @core.path_join(wiki_root, "wiki")
  let with_text : Array[(String, String, String)] = []
  for pair in all_pages {
    let full = @core.path_join(wiki_dir, pair.1)
    let text = match fs_read_string_opt(full) {
      Some(t) => t
      None => ""
    }
    with_text.push((pair.0, pair.1, text))
  }
  let rendered = @core.render_wiki_index(with_text)
  fs_write_string(@core.path_join(wiki_dir, "index.md"), rendered)
}

///|
fn compute_wiki_lint(
  wiki_root : String,
  write_index : Bool,
  baseline? : BaselineConfig = default_baseline_config(),
) -> Result[(@core.WikiLintReport, (Int, Int, Int, Int), Int, Int), String] {
  let repo_root = @core.path_dirname(wiki_root)
  let base_res = resolve_git_baseline(wiki_root, baseline)
  let wiki_dir = @core.path_join(wiki_root, "wiki")
  if !fs_is_dir(wiki_dir) {
    return Err("wiki directory not found: " + wiki_dir)
  }
  let (all_pages, sec_counts) = discover_wiki_pages(wiki_root)
  if write_index {
    match write_wiki_index_file(wiki_root, all_pages) {
      Err(msg) => return Err(msg)
      Ok(_) => ()
    }
  }
  let report = @core.WikiLintReport::new()
  let index_text = match fs_read_string_opt(@core.path_join(wiki_dir, "index.md")) {
    Some(t) => t
    None => return Err("wiki/index.md not found in " + wiki_root)
  }
  let log_path = @core.path_join(wiki_dir, "log.md")
  let log_text = match fs_read_string_opt(log_path) {
    Some(t) => t
    None =>
      match base_res {
        Resolved(git_root, base_sha) =>
          match git_rel_path(log_path, git_root) {
            Some(log_rel) =>
              match git_read_blob_checked(git_root, base_sha, log_rel) {
                BlobContent(_) =>
                  return Err(
                    "log.md: append-only violation: wiki/log.md deleted or missing from candidate (present in baseline " +
                    base_sha +
                    ")",
                  )
                _ => return Err("wiki/log.md not found in " + wiki_root)
              }
            None => return Err("wiki/log.md not found in " + wiki_root)
          }
        _ => return Err("wiki/log.md not found in " + wiki_root)
      }
  }

  let valid : Map[String, Bool] = Map([])
  valid["overview"] = true
  valid["index"] = true
  valid["log"] = true
  let inbound : Map[String, Int] = Map([])
  let allp_map : Map[String, String] = Map([])
  for pair in all_pages {
    valid[pair.0] = true
    inbound[pair.0] = 0
    allp_map[pair.0] = pair.1
  }

  let files : Array[(String, String)] = []
  for pair in all_pages {
    files.push(pair)
  }
  files.push(("overview", "overview.md"))
  files.push(("index", "index.md"))
  files.push(("log", "log.md"))

  // Metadata collected for claim-date/supersession & stale-summary checks
  let source_file_to_pages : Map[String, Array[String]] = Map([])
  let source_page_dates : Map[String, String] = Map([])
  let page_meta : Array[(String, String, String, String, String, Array[String])] = []

  for pair in files {
    let name = pair.0
    let rel = pair.1
    let full = @core.path_join(wiki_dir, rel)
    let text = match fs_read_string_opt(full) {
      Some(t) => t
      None => {
        report.broken_links.push("missing core file: " + rel)
        continue
      }
    }
    let is_section_page = allp_map.contains(name)
    let page_wikilinks = @core.extract_wikilinks(text)
    if is_section_page || name == "overview" {
      let (fm_opt, body) = @core.parse_front_matter(text)
      let is_source = rel.has_prefix("sources/")
      let (missing_count, missing) = @core.check_front_matter_missing(
        fm_opt, is_source,
      )
      if missing_count > 0 {
        report.front_matter.push(
          rel + ": missing " + @core.join_strings(missing, ", "),
        )
      }
      if @core.trim(body).length() < 80 {
        report.empty.push(rel)
      }
      for open_c in @core.check_open_contradictions(body, rel) {
        report.superseded_claims.push(open_c)
      }
      let page_updated = match fm_opt {
        Some(fm) =>
          match fm.get("last_updated") {
            Some(v) => v
            None => ""
          }
        None => ""
      }
      let page_sources_raw = match fm_opt {
        Some(fm) =>
          match fm.get("sources") {
            Some(v) => v
            None => ""
          }
        None => ""
      }
      let page_superseded_by = match fm_opt {
        Some(fm) =>
          match fm.get("superseded_by") {
            Some(v) => @core.trim(v)
            None => ""
          }
        None => ""
      }
      page_meta.push(
        (
          name, rel, page_updated, page_sources_raw, page_superseded_by,
          page_wikilinks,
        ),
      )
      for src_ref in @core.parse_front_matter_sources(page_sources_raw) {
        match source_file_to_pages.get(src_ref) {
          Some(arr) => if !arr.contains(rel) { arr.push(rel) }
          None => source_file_to_pages[src_ref] = [rel]
        }
      }
      if is_source {
        match fm_opt {
          Some(fm) =>
            match fm.get("source_file") {
              Some(sf_raw) =>
                if sf_raw.length() > 0 {
                  for raw_item in @core.split_by_code(sf_raw, 59) {
                    let sf = @core.trim(raw_item)
                    if sf.length() > 0 {
                      match source_file_to_pages.get(sf) {
                        Some(arr) => if !arr.contains(rel) { arr.push(rel) }
                        None => source_file_to_pages[sf] = [rel]
                      }
                      if @core.is_yyyy_mm_dd(page_updated) {
                        match source_page_dates.get(sf) {
                          Some(prev_d) =>
                            if @core.lex_compare(page_updated, prev_d) > 0 {
                              source_page_dates[sf] = page_updated
                            }
                          None => source_page_dates[sf] = page_updated
                        }
                      }
                      if !fs_exists(resolve_repo_path(sf, repo_root)) {
                        report.missing_source_files.push(rel + ": " + sf)
                      }
                    }
                  }
                }
              None => ()
            }
          None => ()
        }
      }
    }
    if is_section_page &&
      @core.index_of(index_text, "](" + rel + ")", 0) < 0 {
      report.not_in_index.push(rel)
    }
    for raw_tgt in page_wikilinks {
      let tgt = @core.trim(raw_tgt)
      if !valid.contains(tgt) {
        report.broken_links.push(rel + " -> [[" + tgt + "]]")
      } else {
        match inbound.get(tgt) {
          Some(prev) =>
            inbound[tgt] = @proofs.record_inbound_edge(
              prev,
              tgt == name,
              false,
            )
          None => ()
        }
      }
    }
    for tgt in @core.extract_mdlinks(text) {
      if @core.index_of(tgt, "://", 0) >= 0 {
        continue
      }
      let dest = @core.path_normalize(
        @core.path_join(@core.path_dirname(full), tgt),
      )
      if !fs_exists(dest) {
        report.broken_links.push(rel + " -> (" + tgt + ")")
      } else {
        let target_stem = @core.path_stem_md(dest)
        match inbound.get(target_stem) {
          Some(prev) =>
            inbound[target_stem] = @proofs.record_inbound_edge(
              prev,
              target_stem == name,
              rel == "index.md",
            )
          None => ()
        }
      }
    }
    for hit in @core.check_prose_hits(text, "wiki/" + rel) {
      if hit.0 == "email" {
        report.email.push(hit.1)
      } else {
        report.dashes.push(hit.1)
      }
    }
    if rel != "log.md" {
      for sh in @core.check_stale_paths(text, "wiki/" + rel) {
        report.stale_paths.push(sh)
      }
    }
    if rel.has_prefix("sources/") &&
      @core.index_of(log_text, "`" + name + "`", 0) < 0 {
      report.sources_without_log.push(rel)
    }
  }

  let index_links = @core.extract_index_section_links(index_text)
  for m in index_links {
    if !fs_exists(@core.path_join(wiki_dir, m)) {
      report.index_missing_file.push(m)
    }
  }
  // Gate index coverage bijection with our `moon prove` verified kernel.
  let total_pages = @proofs.index_section_total(
    sec_counts.0,
    sec_counts.1,
    sec_counts.2,
    sec_counts.3,
  )
  let miss_n = report.not_in_index.length()
  let extra_n = report.index_missing_file.length()
  let index_ok = if miss_n <= total_pages &&
    extra_n <= index_links.length() &&
    index_links.length() == total_pages - miss_n + extra_n {
    @proofs.index_coverage_ok(
      total_pages,
      index_links.length(),
      miss_n,
      extra_n,
    )
  } else {
    false
  }
  if !index_ok &&
    report.not_in_index.is_empty() &&
    report.index_missing_file.is_empty() {
    report.not_in_index.push(
      "index coverage bijection failed (total_pages=" +
      total_pages.to_string() +
      ", indexed_links=" +
      index_links.length().to_string() +
      ")",
    )
  }

  // Extra prose outside wiki/ (CLAUDE.md)
  let claude_path = @core.path_join(wiki_root, "CLAUDE.md")
  match fs_read_string_opt(claude_path) {
    Some(text) => {
      let label = repo_rel(claude_path, repo_root)
      for hit in @core.check_prose_hits(text, label) {
        if hit.0 == "email" {
          report.email.push(hit.1)
        } else {
          report.dashes.push(hit.1)
        }
      }
      for sh in @core.check_stale_paths(text, label) {
        report.stale_paths.push(sh)
      }
    }
    None => ()
  }

  // SOURCES.tsv checks (structural + live SHA-256 drift detection)
  let tsv_path = @core.path_join(@core.path_join(wiki_root, "raw"), "SOURCES.tsv")
  let mut tsv_rows = 0
  match fs_read_string_opt(tsv_path) {
    None => report.sources_tsv.push("raw/SOURCES.tsv does not exist")
    Some(tsv_text) => {
      let (rows, errs, total_r) = @core.parse_sources_tsv(tsv_text)
      tsv_rows = total_r
      for err in errs {
        report.sources_tsv.push(err)
      }
      for row in rows {
        let rno = row.row_num.to_string()
        let resolved = resolve_repo_path(row.path, repo_root)
        if !fs_exists(resolved) {
          report.sources_tsv.push(
            "row " + rno + ": " + row.path + " does not exist",
          )
        } else if !@core.is_valid_tsv_type(row.kind) {
          report.sources_tsv.push(
            "row " +
            rno +
            ": type '" +
            row.kind +
            "' is not one of [" +
            @core.join_strings(@core.valid_tsv_types, ", ") +
            "]",
          )
        } else if !@core.is_yyyy_mm_dd(row.date) {
          report.sources_tsv.push(
            "row " + rno + ": date '" + row.date + "' is not YYYY-MM-DD",
          )
        } else {
          match source_page_dates.get(row.path) {
            Some(prev_d) =>
              if @core.lex_compare(row.date, prev_d) > 0 {
                source_page_dates[row.path] = row.date
              }
            None => source_page_dates[row.path] = row.date
          }
          if row.sha256.length() > 0 {
            match sha256_file_hex(resolved) {
              Some(got_hex) =>
                if got_hex != row.sha256 {
                  let pinned_pref = @core.slice(row.sha256, 0, 12)
                  let live_pref = @core.slice(got_hex, 0, 12)
                  let affected = match source_file_to_pages.get(row.path) {
                    Some(pages) =>
                      if pages.length() > 0 {
                        " (stale summaries: " +
                        @core.join_strings(pages, ", ") +
                        ")"
                      } else {
                        ""
                      }
                    None => ""
                  }
                  report.stale_sources.push(
                    row.path +
                    ": pinned sha256:" +
                    pinned_pref +
                    " drifted to sha256:" +
                    live_pref +
                    affected,
                  )
                }
              None =>
                report.stale_sources.push(
                  row.path + ": unable to read file for sha256 verification",
                )
            }
          }
        }
      }
    }
  }

  // Claim-date & supersession checks across wiki pages
  let superseded_map : Map[String, String] = Map([])
  for meta in page_meta {
    let stem = meta.0
    let rel = meta.1
    let sup = meta.4
    if sup.length() > 0 {
      if sup == stem {
        report.superseded_claims.push(
          rel + ": superseded_by cannot reference itself",
        )
      } else if !valid.contains(sup) {
        report.superseded_claims.push(
          rel + ": superseded_by references unknown page [[" + sup + "]]",
        )
      } else {
        superseded_map[stem] = sup
      }
    }
  }
  for meta in page_meta {
    let stem = meta.0
    let rel = meta.1
    let updated = meta.2
    let sources_raw = meta.3
    let sup = meta.4
    let wlinks = meta.5
    if sup.length() == 0 {
      for stale_claim in @core.check_page_source_dates(
        rel, updated, sources_raw, source_page_dates,
      ) {
        report.superseded_claims.push(stale_claim)
      }
      for raw_tgt in wlinks {
        let tgt = @core.trim(raw_tgt)
        if tgt != stem {
          match superseded_map.get(tgt) {
            Some(replacement) =>
              report.superseded_claims.push(
                rel +
                ": links to superseded page [[" +
                tgt +
                "]] (superseded_by [[" +
                replacement +
                "]])",
              )
            None => ()
          }
        }
      }
    }
  }

  // Rolling log check (strict monotonic order + trusted git baseline append-only prefix check)
  let (log_problems, log_entries, newest) = @core.check_log(log_text)
  for p in log_problems {
    report.log_format.push(p)
  }
  match base_res {
    Failed(msg) => report.log_format.push("baseline: " + msg)
    LocalSkip(Some(w)) => report.baseline_warnings.push(w)
    LocalSkip(None) => ()
    Resolved(git_root, base_sha) => {
      report.baseline_sha = base_sha
      match git_rel_path(log_path, git_root) {
        None =>
          if baseline.require_baseline {
            report.log_format.push(
              "log.md: baseline error: cannot compute git-relative path for '" +
              log_path +
              "' under '" +
              git_root +
              "'",
            )
          } else {
            report.baseline_warnings.push(
              "log.md: cannot compute git-relative path under '" +
              git_root +
              "'",
            )
          }
        Some(log_rel) =>
          match git_read_blob_checked(git_root, base_sha, log_rel) {
            BlobContent(base_log) =>
              match @core.check_log_append_only(base_log, log_text) {
                Some(err) => report.log_format.push(err)
                None => ()
              }
            AbsentInTree => ()
            InvalidEntryType(msg) =>
              if baseline.require_baseline {
                report.log_format.push("log.md: baseline error: " + msg)
              } else {
                report.baseline_warnings.push("log.md: " + msg)
              }
            GitReadError(msg) =>
              if baseline.require_baseline {
                report.log_format.push("log.md: baseline read error: " + msg)
              } else {
                report.baseline_warnings.push("log.md: " + msg)
              }
          }
      }
    }
  }

  // Status page freshness check
  let status_pages : Array[(String, String)] = [
    ("WorkstreamStatus", "syntheses/WorkstreamStatus.md"),
    ("overview", "overview.md"),
  ]
  for sp in status_pages {
    let rel = sp.1
    match fs_read_string_opt(@core.path_join(wiki_dir, rel)) {
      Some(text) => {
        let (fm_opt, _) = @core.parse_front_matter(text)
        let updated = match fm_opt {
          Some(fm) =>
            match fm.get("last_updated") {
              Some(v) => v
              None => ""
            }
          None => ""
        }
        if newest.length() >= 10 &&
          @core.lex_compare(updated, @core.slice(newest, 0, 10)) < 0 {
          let shown_u = if updated.length() > 0 { updated } else { "missing" }
          report.stale_status.push(
            rel +
            ": last_updated " +
            shown_u +
            " is older than the newest log entry (" +
            newest +
            ")",
          )
        }
      }
      None => ()
    }
  }

  // Orphans check using our `moon prove`-verified predicate
  for pair in all_pages {
    let count = match inbound.get(pair.0) {
      Some(c) => if c < 0 { 0 } else { c }
      None => 0
    }
    if @proofs.is_orphan_count(count) {
      report.orphans.push(pair.1)
    }
  }

  // Embedded SIM lint when sim/ exists, or when a trusted baseline must be checked for deleted SIM files
  let check_sim = fs_is_dir(sim_dir(wiki_root)) ||
    baseline.require_baseline ||
    (match base_res {
      Resolved(_, _) => true
      _ => false
    })
  if check_sim {
    let sim_rep = compute_sim_lint(wiki_root, 7, None, baseline~)
    for f in sim_rep.failures {
      report.sim.push(f)
    }
  }

  Ok((report, sec_counts, log_entries, tsv_rows))
}

///|
fn run_lint(
  wiki_root : String,
  write_index : Bool,
  as_json : Bool,
  baseline? : BaselineConfig = default_baseline_config(),
) -> Int {
  match compute_wiki_lint(wiki_root, write_index, baseline~) {
    Err(msg) => {
      host_eprintln("wiki-tool lint: " + msg)
      1
    }
    Ok((report, sec_counts, log_entries, tsv_rows)) => {
      if as_json {
        println(report.to_json().stringify(indent=2))
      } else {
        println(
          report.format_text(
            sec_counts.0,
            sec_counts.1,
            sec_counts.2,
            sec_counts.3,
            log_entries,
            tsv_rows,
          ),
        )
      }
      if report.failing_categories().length() > 0 {
        1
      } else {
        0
      }
    }
  }
}

///|
fn run_index(wiki_root : String, rebuild : Bool) -> Int {
  if rebuild {
    return run_lint(wiki_root, true, false)
  }
  let idx_path = @core.path_join(@core.path_join(wiki_root, "wiki"), "index.md")
  match fs_read_string_opt(idx_path) {
    Some(text) => {
      println(@core.trim_end_newlines(text))
      0
    }
    None => {
      host_eprintln(
        "llm-wiki/wiki/index.md not found; run `wiki-tool lint --write-index`.",
      )
      1
    }
  }
}

///|
fn run_status(wiki_root : String, as_json : Bool) -> Int {
  match compute_wiki_lint(wiki_root, false) {
    Err(msg) => {
      host_eprintln("wiki-tool status: " + msg)
      1
    }
    Ok((report, sec_counts, log_entries, tsv_rows)) => {
      let total_pages = @proofs.index_section_total(
        sec_counts.0,
        sec_counts.1,
        sec_counts.2,
        sec_counts.3,
      )
      let sim_entries = load_sim_entries(wiki_root).length()
      let total_failures = report.failure_count()
      let orphans = report.orphans.length()
      let stale_sources = report.stale_sources.length()
      let ok = total_failures == 0
      if as_json {
        let pages_obj : Map[String, Json] = Map([])
        pages_obj["total"] = Json::number(total_pages.to_double())
        pages_obj["sources"] = Json::number(sec_counts.0.to_double())
        pages_obj["entities"] = Json::number(sec_counts.1.to_double())
        pages_obj["concepts"] = Json::number(sec_counts.2.to_double())
        pages_obj["syntheses"] = Json::number(sec_counts.3.to_double())
        let obj : Map[String, Json] = Map([])
        obj["status"] = Json::string(if ok { "PASS" } else { "FAIL" })
        obj["pages"] = Json::object(pages_obj)
        obj["log_entries"] = Json::number(log_entries.to_double())
        obj["sources_tsv_rows"] = Json::number(tsv_rows.to_double())
        obj["sim_entries"] = Json::number(sim_entries.to_double())
        obj["failures"] = Json::number(total_failures.to_double())
        obj["orphans"] = Json::number(orphans.to_double())
        obj["stale_sources"] = Json::number(stale_sources.to_double())
        obj["failing_categories"] = @core.json_str_array(
          report.failing_categories(),
        )
        println(Json::object(obj).stringify(indent=2))
      } else {
        println("llm-wiki status: " + (if ok { "PASS" } else { "FAIL" }))
        println(
          "  Pages  : " +
          total_pages.to_string() +
          " (sources=" +
          sec_counts.0.to_string() +
          ", entities=" +
          sec_counts.1.to_string() +
          ", concepts=" +
          sec_counts.2.to_string() +
          ", syntheses=" +
          sec_counts.3.to_string() +
          ")",
        )
        println("  SIM    : " + sim_entries.to_string() + " root-cause entries")
        println(
          "  Lint   : failures=" +
          total_failures.to_string() +
          ", orphans=" +
          orphans.to_string() +
          ", stale_sources=" +
          stale_sources.to_string(),
        )
        let fail_cats = report.failing_categories()
        if fail_cats.length() > 0 {
          let parts : Array[String] = []
          for pair in report.entries_in_order() {
            if !@core.is_warning_only_category(pair.0) && pair.1.length() > 0 {
              parts.push(pair.0 + "(" + pair.1.length().to_string() + ")")
            }
          }
          println("  Failing: " + @core.join_strings(parts, ", "))
        }
      }
      if ok {
        0
      } else {
        1
      }
    }
  }
}

///|
fn run_query(
  wiki_root : String,
  query_text : String,
  max_hits : Int,
  as_json : Bool,
) -> Int {
  let q = @core.trim(query_text)
  if q.length() == 0 {
    host_eprintln(
      "Usage: wiki-tool query <text...> [--root DIR] [--max-hits N] [--json]",
    )
    return 2
  }
  let wiki_dir = host_realpath(@core.path_join(wiki_root, "wiki"))
  let index_path = @core.path_join(wiki_dir, "index.md")
  let index_text = match fs_read_string_opt(index_path) {
    Some(t) => t
    None => {
      let res = @core.unavailable_query_result(q)
      if as_json {
        println(res.to_json().stringify(indent=2))
      } else {
        println(res.format_text())
      }
      return 0
    }
  }
  let entries = @core.parse_wiki_index_entries(index_text)
  let pages : Map[String, String] = Map([])
  for e in entries {
    if e.rel_path == "log.md" {
      continue
    }
    let resolved = host_realpath(@core.path_join(wiki_dir, e.rel_path))
    if resolved.has_prefix(wiki_dir + "/") {
      match fs_read_string_opt(resolved) {
        Some(t) => pages[e.rel_path] = t
        None => ()
      }
    }
  }
  let sim_md = fs_read_string_opt(@core.path_join(wiki_root, "SIM.md"))
  let res = @core.run_wiki_query(q, entries, pages, sim_md, max_hits)
  if as_json {
    println(res.to_json().stringify(indent=2))
  } else {
    println(res.format_text())
  }
  0
}

///|
fn run_log(wiki_root : String, tail_n : Int, as_json : Bool) -> Int {
  let log_path = @core.path_join(@core.path_join(wiki_root, "wiki"), "log.md")
  let text = match fs_read_string_opt(log_path) {
    Some(t) => t
    None => {
      host_eprintln("llm-wiki/wiki/log.md not found in " + wiki_root)
      return 1
    }
  }
  let blocks = @core.extract_log_tail_blocks(text, tail_n)
  if as_json {
    let obj : Map[String, Json] = Map([])
    obj["count"] = Json::number(blocks.length().to_double())
    obj["entries"] = @core.json_str_array(blocks)
    println(Json::object(obj).stringify(indent=2))
  } else {
    for b in blocks {
      println(b)
      println("")
    }
  }
  0
}
