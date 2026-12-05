///| V032-H-045: Release graph, ontology coverage/freshness (`WD-KG-001`),
/// tracked Markdown link/fragment resolution, `.gitignore`d chapter detection,
/// `graphify-out/ <= 15 MiB` budget, and Diataxis manual index checks (`WD-DOC-001`).

///|
pub const MAX_TRACKED_GRAPHIFY_BYTES : Int64 = 15728640L // 15 MiB

///| Collect every non-empty `"file_path"` string value nested inside an ontology JSON.
fn collect_json_file_paths(v : WJson, out : Array[String]) -> Unit {
  match v {
    JObj(entries) =>
      for pair in entries {
        if pair.0 == "file_path" {
          match pair.1 {
            JStr(s) => {
              let t = trim_ascii(s)
              if t != "" {
                out.push(normalize_rel_path(t))
              }
            }
            _ => ()
          }
        } else {
          collect_json_file_paths(pair.1, out)
        }
      }
    JArr(items) =>
      for it in items {
        collect_json_file_paths(it, out)
      }
    _ => ()
  }
}

///| Extract the commit hex from `- Built from commit: \`<hex>\`` in `GRAPH_REPORT.md`.
fn extract_graph_report_commit(report : String) -> String {
  for line in split_lines(report) {
    let t = trim_ascii(line)
    if t.contains("Built from commit:") {
      let raw = to_fixed_bytes(t)
      let len = raw.length()
      let mut i = 0
      while i < len && raw[i] != b':' {
        i = i + 1
      }
      if i < len {
        i = i + 1
      }
      while i < len &&
            (raw[i] == b' ' || raw[i] == b'\t' || raw[i] == b'`') {
        i = i + 1
      }
      let start = i
      while i < len && is_hex_digit_byte(raw[i]) {
        i = i + 1
      }
      if i - start >= 7 {
        return slice_ascii(t, start, i)
      }
    }
  }
  ""
}

///| V032-H-045 (`WD-KG-001`): Check tracked `graphify-out/` size <= 15 MiB,
/// graph commit freshness against the latest structural commit, ontology JSON
/// integrity & `file_path` resolution, and `libs/*` package coverage in
/// `docs/architecture/selune-ontology.json`.
pub fn check_graph_and_ontology_integrity(
  tracked_graph_files : Array[(String, Int64)],
  graph_report_exists : Bool,
  graph_report_content : String,
  latest_structural_commit : String,
  strict_freshness : Bool,
  ontologies : Array[(String, Bool, String)],
  libs_packages_on_disk : Array[String],
  existing_paths : Map[String, Bool],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail_kg = fn(sev : Severity, title : String, ev : String, rem : String) {
    findings.push({
      id: "WD-KG-001",
      category: "graph-ontology-integrity",
      severity: sev,
      title,
      evidence: ev,
      remediation: rem,
    })
  }

  // 1. Tracked graphify-out/ inventory and <= 15 MiB budget
  if tracked_graph_files.length() == 0 {
    fail_kg(
      Severity::High,
      "Tracked graphify-out inventory missing",
      "graphify-out/: 0 tracked files found",
      "Regenerate and track compact graphify-out/ artifacts (<= 15 MiB total).",
    )
  } else {
    let mut total_bytes : Int64 = 0L
    for gf in tracked_graph_files {
      total_bytes = total_bytes + gf.1
    }
    if total_bytes > MAX_TRACKED_GRAPHIFY_BYTES {
      fail_kg(
        Severity::High,
        "Tracked graphify-out/ output exceeds 15 MiB ceiling",
        "graphify-out/ total tracked size=" +
        total_bytes.to_string() +
        " bytes > limit " +
        MAX_TRACKED_GRAPHIFY_BYTES.to_string() +
        " bytes (15 MiB)",
        "Restrict tracked graphify-out/ artifacts to compact inventory <= 15 MiB and exclude oversized blobs via .gitignore.",
      )
    }
  }

  // 2. GRAPH_REPORT.md commit stamp & freshness against latest structural commit
  if !graph_report_exists || trim_ascii(graph_report_content) == "" {
    fail_kg(
      Severity::High,
      "Knowledge graph report missing",
      "graphify-out/GRAPH_REPORT.md missing or empty",
      "Run graphify update . to generate graphify-out/GRAPH_REPORT.md.",
    )
  } else {
    let gcommit = extract_graph_report_commit(graph_report_content)
    if gcommit == "" {
      fail_kg(
        Severity::High,
        "Knowledge graph report missing Built from commit stamp",
        "graphify-out/GRAPH_REPORT.md lacks `Built from commit: <hex>`",
        "Regenerate graphify-out/GRAPH_REPORT.md with an explicit commit stamp.",
      )
    } else if trim_ascii(latest_structural_commit) != "" {
      let struct_c = trim_ascii(latest_structural_commit)
      let matches = struct_c.has_prefix(gcommit) || gcommit.has_prefix(struct_c)
      if !matches {
        fail_kg(
          if strict_freshness { Severity::High } else { Severity::Medium },
          "Knowledge graph stale against latest structural commit",
          "graphify-out/GRAPH_REPORT.md built at " +
          gcommit +
          " != latest structural commit " +
          slice_ascii(
            struct_c,
            0,
            if struct_c.length() > 12 { 12 } else { struct_c.length() },
          ),
          "Run graphify update . and refresh docs/architecture/selune-ontology.json before cutting a release.",
        )
      }
    }
  }

  // 3. Ontology JSON validity, file_path resolution, and libs/* package coverage
  for ont in ontologies {
    let (ont_path, ont_exists, ont_src) = ont
    let norm_ont = normalize_rel_path(ont_path)
    if !ont_exists || trim_ascii(ont_src) == "" {
      fail_kg(
        Severity::High,
        "Architecture or assurance ontology missing",
        norm_ont + ": file missing or empty",
        "Restore " + norm_ont + " and verify all node references.",
      )
      continue
    }
    let root = match wjson_parse(ont_src) {
      Ok(v) => v
      Err(e) => {
        fail_kg(
          Severity::High,
          "Ontology JSON failed parsing",
          norm_ont + ": " + e,
          "Repair invalid JSON syntax in " + norm_ont + ".",
        )
        continue
      }
    }
    match wjson_get_str(root, "source_rev") {
      Some(rev) if trim_ascii(rev) != "" => ()
      _ =>
        fail_kg(
          Severity::High,
          "Ontology missing source_rev freshness revision",
          norm_ont + ": missing non-empty source_rev",
          "Record source_rev in " + norm_ont + ".",
        )
    }
    let fpaths : Array[String] = []
    collect_json_file_paths(root, fpaths)
    let missing_fp : Array[String] = []
    for fp in fpaths {
      match existing_paths.get(fp) {
        Some(true) => ()
        _ => missing_fp.push(fp)
      }
    }
    if missing_fp.length() > 0 {
      fail_kg(
        Severity::High,
        "Ontology references missing repository file_path",
        norm_ont +
        ": " +
        missing_fp.length().to_string() +
        " missing path(s), e.g. " +
        missing_fp[0],
        "Update dangling file_path entries in " + norm_ont + ".",
      )
    }

    if norm_ont == "docs/architecture/selune-ontology.json" {
      let pkg_nodes : Map[String, Bool] = Map([])
      match wjson_get(root, "nodes") {
        Some(JArr(nodes)) =>
          for nd in nodes {
            if wjson_get_str(nd, "class_id") == Some("Package") {
              match wjson_get_str(nd, "id") {
                Some(nid) =>
                  if nid.has_prefix("pkg:") {
                    pkg_nodes[normalize_rel_path(slice_bytes_from(nid, 4))] = true
                  } else {
                    pkg_nodes[normalize_rel_path(nid)] = true
                  }
                None => ()
              }
            }
          }
        _ =>
          fail_kg(
            Severity::High,
            "Platform ontology missing nodes array",
            norm_ont + ": missing nodes[]",
            "Restore nodes[] in docs/architecture/selune-ontology.json.",
          )
      }
      let missing_pkgs : Array[String] = []
      for pkg in libs_packages_on_disk {
        let norm_pkg = normalize_rel_path(pkg)
        match pkg_nodes.get(norm_pkg) {
          Some(true) => ()
          _ => missing_pkgs.push(norm_pkg)
        }
      }
      if missing_pkgs.length() > 0 {
        let sb = StringBuilder()
        sb.write_string(missing_pkgs.length().to_string())
        sb.write_string(" libs/* package(s) missing from selune-ontology.json: ")
        let lim = if missing_pkgs.length() > 8 { 8 } else { missing_pkgs.length() }
        for i = 0; i < lim; i = i + 1 {
          if i > 0 {
            sb.write_string(", ")
          }
          sb.write_string(missing_pkgs[i])
        }
        fail_kg(
          Severity::High,
          "In-scope package missing from platform ontology",
          sb.to_string(),
          "Register every libs/* package as a Package node in docs/architecture/selune-ontology.json.",
        )
      }
    }
  }
  findings
}

///| Compute a GitHub Flavored Markdown heading slug (preserving `_`, `-`, ASCII
/// alphanumerics, and non-ASCII UTF-8 letters, collapsing spaces to `-`).
fn gfm_heading_slug(heading : String) -> String {
  let trimmed = trim_ascii(heading)
  let raw = to_fixed_bytes(trimmed)
  let out : Array[Byte] = []
  let mut i = 0
  let len = raw.length()
  while i < len {
    let b = raw[i]
    if b >= b'A' && b <= b'Z' {
      out.push((b.to_int() + 32).to_byte())
      i = i + 1
    } else if (b >= b'a' && b <= b'z') ||
      (b >= b'0' && b <= b'9') ||
      b == b'_' ||
      b == b'-' {
      out.push(b)
      i = i + 1
    } else if b == b' ' {
      out.push(b'-')
      i = i + 1
    } else if b >= 0xC0 && i + 1 < len {
      // Preserve 2-byte Latin-1/Latin-Extended UTF-8 letters (e.g. á, û) lowercased
      // while dropping 3-byte punctuation such as em-dash/en-dash/smart quotes (0xE2...)
      if b == 0xC3 && raw[i + 1] >= 0x80 && raw[i + 1] <= 0x9E {
        out.push(0xC3)
        out.push((raw[i + 1].to_int() + 32).to_byte())
        i = i + 2
      } else if b >= 0xC2 && b <= 0xDF {
        out.push(b)
        out.push(raw[i + 1])
        i = i + 2
      } else if b >= 0xE0 && b <= 0xEF && i + 2 < len {
        // Skip 3-byte punctuation like em-dash (e2 80 94), middle dot, etc.
        i = i + 3
      } else if b >= 0xF0 && i + 3 < len {
        i = i + 4
      } else {
        i = i + 1
      }
    } else {
      i = i + 1
    }
  }
  bytes_array_to_string(out)
}

///| Collect all GFM heading slugs from a Markdown document (skipping fenced code blocks).
fn collect_markdown_heading_slugs(md : String) -> Map[String, Bool] {
  let slugs : Map[String, Bool] = Map([])
  let counts : Map[String, Int] = Map([])
  let mut in_fence = false
  for line in split_lines(md) {
    let t = trim_ascii(line)
    if t.has_prefix("```") || t.has_prefix("~~~") {
      in_fence = !in_fence
      continue
    }
    if in_fence {
      continue
    }
    if t.has_prefix("#") {
      let raw = to_fixed_bytes(t)
      let mut p = 0
      while p < raw.length() && raw[p] == b'#' && p < 6 {
        p = p + 1
      }
      if p > 0 && p < raw.length() && raw[p] == b' ' {
        let heading_text = trim_ascii(slice_bytes_from(t, p + 1))
        let base = gfm_heading_slug(heading_text)
        if base != "" {
          let n = match counts.get(base) {
            Some(c) => c
            None => 0
          }
          counts[base] = n + 1
          if n == 0 {
            slugs[base] = true
          } else {
            slugs[base + "-" + n.to_string()] = true
          }
        }
      }
    }
  }
  slugs
}

///| Extract relative Markdown link targets `(line_no, raw_target)` from `md`,
/// skipping fenced code blocks, inline code spans, and inline `$...$` math.
fn extract_markdown_links(md : String) -> Array[(Int, String)] {
  let out : Array[(Int, String)] = []
  let lines = split_lines(md)
  let mut in_fence = false
  for line_idx = 0; line_idx < lines.length(); line_idx = line_idx + 1 {
    let line = lines[line_idx]
    let t = trim_ascii(line)
    if t.has_prefix("```") || t.has_prefix("~~~") {
      in_fence = !in_fence
      continue
    }
    if in_fence {
      continue
    }
    let raw = to_fixed_bytes(line)
    let len = raw.length()
    let mut i = 0
    let mut in_code = false
    let mut in_math = false
    while i < len {
      let b = raw[i]
      if b == b'`' {
        in_code = !in_code
        i = i + 1
        continue
      }
      if in_code {
        i = i + 1
        continue
      }
      if b == b'$' {
        in_math = !in_math
        i = i + 1
        continue
      }
      if in_math {
        i = i + 1
        continue
      }
      if b == b']' && i + 1 < len && raw[i + 1] == b'(' {
        let start = i + 2
        let mut q = start
        let mut pdepth = 1
        while q < len && pdepth > 0 {
          if raw[q] == b'(' {
            pdepth = pdepth + 1
          } else if raw[q] == b')' {
            pdepth = pdepth - 1
            if pdepth == 0 {
              break
            }
          }
          q = q + 1
        }
        if pdepth == 0 && q > start {
          let target = trim_ascii(slice_ascii(line, start, q))
          if target != "" &&
            !target.has_prefix("http://") &&
            !target.has_prefix("https://") &&
            !target.has_prefix("mailto:") &&
            !target.has_prefix("data:") {
            // Strip optional markdown link title `"..."`
            let mut clean_target = target
            let tb = to_fixed_bytes(target)
            for k = 0; k < tb.length(); k = k + 1 {
              if tb[k] == b' ' || tb[k] == b'\t' {
                clean_target = slice_ascii(target, 0, k)
                break
              }
            }
            if clean_target != "" {
              out.push((line_idx + 1, clean_target))
            }
          }
          i = q + 1
          continue
        }
      }
      i = i + 1
    }
  }
  out
}

///| Parse a GitHub line-range fragment (`L123` or `L123-L456`).
fn parse_line_range_fragment(frag : String) -> (Int, Int)? {
  let raw = to_fixed_bytes(frag)
  let len = raw.length()
  if len < 2 || raw[0] != b'L' {
    return None
  }
  let mut i = 1
  let mut a = 0
  let mut da = 0
  while i < len && is_ascii_digit(raw[i]) {
    a = a * 10 + (raw[i].to_int() - 48)
    da = da + 1
    i = i + 1
  }
  if da == 0 {
    return None
  }
  if i == len {
    return Some((a, a))
  }
  if i + 2 <= len && raw[i] == b'-' && raw[i + 1] == b'L' {
    i = i + 2
    let mut b = 0
    let mut db = 0
    while i < len && is_ascii_digit(raw[i]) {
      b = b * 10 + (raw[i].to_int() - 48)
      db = db + 1
      i = i + 1
    }
    if db > 0 && i == len {
      return Some((a, b))
    }
  }
  None
}

///| Lowercase an ASCII/Latin-1 fragment string for case-insensitive GFM slug match.
fn lowercase_slug_bytes(s : String) -> String {
  let raw = to_fixed_bytes(s)
  let out : Array[Byte] = []
  let mut i = 0
  while i < raw.length() {
    let b = raw[i]
    if b >= b'A' && b <= b'Z' {
      out.push((b.to_int() + 32).to_byte())
      i = i + 1
    } else if b == 0xC3 && i + 1 < raw.length() && raw[i + 1] >= 0x80 && raw[i + 1] <= 0x9E {
      out.push(0xC3)
      out.push((raw[i + 1].to_int() + 32).to_byte())
      i = i + 2
    } else {
      out.push(b)
      i = i + 1
    }
  }
  bytes_array_to_string(out)
}

///| V032-H-045 (`WD-DOC-001`): Check tracked document links & heading fragments
/// in a clean git tree (catching `.gitignore`d or untracked chapters, missing
/// targets, and broken fragments), plus Diataxis rubric presence and four-quadrant
/// manual index coverage (`tutorials.md`, `how-to-guides.md`, `reference.md`,
/// `explanation.md`).
pub fn check_release_doc_integrity(
  manual_docs : Map[String, String],
  extra_target_docs : Map[String, String],
  existing_paths : Map[String, Bool],
  ignored_paths : Map[String, Bool],
  tracked_paths : Map[String, Bool],
  diataxis_rubric_exists : Bool,
  strict_fragments : Bool,
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let emit = fn(sev : Severity, title : String, ev : String) {
    findings.push({
      id: "WD-DOC-001",
      category: "doc-integrity",
      severity: sev,
      title,
      evidence: ev,
      remediation: "Ensure every published manual chapter and link target is tracked in git (not .gitignored), resolves cleanly with valid #fragments, and maintains all four Diataxis quadrants.",
    })
  }

  // 1. Diataxis rubric & four-quadrant manual index coverage
  if !diataxis_rubric_exists {
    emit(
      Severity::High,
      "Diataxis editorial rubric missing",
      "docs/diataxis-framework/DIATAXIS-RUBRIC.md not found",
    )
  }
  let readme_rel = "docs/silverfire-manual/README.md"
  match manual_docs.get(readme_rel) {
    None =>
      emit(
        Severity::High,
        "Published Silverfire manual index missing",
        readme_rel + " not found",
      )
    Some(readme_txt) => {
      let required_quadrants : Array[(String, String)] = [
        ("manual/tutorials.md", "docs/silverfire-manual/manual/tutorials.md"),
        (
          "manual/how-to-guides.md",
          "docs/silverfire-manual/manual/how-to-guides.md",
        ),
        ("manual/reference.md", "docs/silverfire-manual/manual/reference.md"),
        (
          "manual/explanation.md",
          "docs/silverfire-manual/manual/explanation.md",
        ),
      ]
      for q in required_quadrants {
        let (rel_link, full_rel) = q
        if !readme_txt.contains(rel_link) {
          emit(
            Severity::High,
            "Diataxis manual quadrant omitted from published index",
            readme_rel + " does not index " + rel_link,
          )
        }
        match manual_docs.get(full_rel) {
          None =>
            emit(
              Severity::High,
              "Diataxis manual quadrant chapter missing",
              full_rel + " missing on disk",
            )
          Some(qtxt) =>
            if !trim_ascii(qtxt).has_prefix("#") {
              emit(
                Severity::High,
                "Diataxis manual quadrant chapter missing top-level heading",
                full_rel + " must open with a `#` document title",
              )
            }
        }
        match ignored_paths.get(full_rel) {
          Some(true) =>
            emit(
              Severity::High,
              "Diataxis manual quadrant chapter is .gitignored",
              full_rel + " is matched by .gitignore",
            )
          _ => ()
        }
      }
    }
  }

  // Precompute heading slugs & line counts for known docs
  let slug_cache : Map[String, Map[String, Bool]] = Map([])
  let line_count_cache : Map[String, Int] = Map([])
  let get_doc_text = fn(p : String) -> String? {
    match manual_docs.get(p) {
      Some(t) => Some(t)
      None => extra_target_docs.get(p)
    }
  }
  let enforce_tracked = !tracked_paths.is_empty()

  // 2. Link, .gitignore/tracked-tree, and #fragment resolution across manual_docs
  manual_docs.each(fn(doc_path, doc_txt) {
    let norm_doc = normalize_rel_path(doc_path)
    match ignored_paths.get(norm_doc) {
      Some(true) =>
        emit(
          Severity::High,
          "Published manual chapter is matched by .gitignore",
          norm_doc + " is ignored by .gitignore",
        )
      _ => ()
    }
    let links = extract_markdown_links(doc_txt)
    for pair in links {
      let (line_no, raw_target) = pair
      // Split file_part and optional #fragment
      let tb = to_fixed_bytes(raw_target)
      let mut hash_pos = -1
      for k = 0; k < tb.length(); k = k + 1 {
        if tb[k] == b'#' {
          hash_pos = k
          break
        }
      }
      let file_part = if hash_pos >= 0 {
        slice_ascii(raw_target, 0, hash_pos)
      } else {
        raw_target
      }
      let frag = if hash_pos >= 0 {
        slice_bytes_from(raw_target, hash_pos + 1)
      } else {
        ""
      }
      let resolved = if file_part == "" {
        norm_doc
      } else {
        normalize_rel_path(resolve_relative_path(norm_doc, file_part))
      }
      let target_exists = match existing_paths.get(resolved) {
        Some(true) => true
        _ =>
          match get_doc_text(resolved) {
            Some(_) => true
            None => false
          }
      }
      if !target_exists {
        emit(
          Severity::High,
          "Broken relative link in published documentation",
          norm_doc +
          ":" +
          line_no.to_string() +
          " -> " +
          raw_target +
          " (resolved=" +
          resolved +
          " does not exist)",
        )
        continue
      }
      match ignored_paths.get(resolved) {
        Some(true) => {
          emit(
            Severity::High,
            "Published documentation links to .gitignored target",
            norm_doc +
            ":" +
            line_no.to_string() +
            " -> " +
            raw_target +
            " (" +
            resolved +
            " is ignored by .gitignore)",
          )
          continue
        }
        _ => ()
      }
      if enforce_tracked &&
        resolved.has_prefix("docs/silverfire-manual/") &&
        !(tracked_paths.get(resolved) is Some(true)) {
        emit(
          Severity::High,
          "Published documentation links to untracked manual target",
          norm_doc +
          ":" +
          line_no.to_string() +
          " -> " +
          raw_target +
          " (" +
          resolved +
          " is not tracked in git)",
        )
        continue
      }
      if frag != "" {
        match get_doc_text(resolved) {
          None => ()
          Some(target_txt) => {
            match parse_line_range_fragment(frag) {
              Some((a, b)) => {
                let lc = match line_count_cache.get(resolved) {
                  Some(n) => n
                  None => {
                    let n = split_lines(target_txt).length()
                    line_count_cache[resolved] = n
                    n
                  }
                }
                if a < 1 || b < a || b > lc {
                  emit(
                    Severity::High,
                    "Out-of-bounds line fragment in published documentation",
                    norm_doc +
                    ":" +
                    line_no.to_string() +
                    " -> " +
                    raw_target +
                    " (max_lines=" +
                    lc.to_string() +
                    ")",
                  )
                }
              }
              None => {
                let slugs = match slug_cache.get(resolved) {
                  Some(s) => s
                  None => {
                    let s = collect_markdown_heading_slugs(target_txt)
                    slug_cache[resolved] = s
                    s
                  }
                }
                let want = lowercase_slug_bytes(frag)
                if !(slugs.get(want) is Some(true)) {
                  let is_core_index = norm_doc == readme_rel ||
                    norm_doc.has_prefix("docs/silverfire-manual/manual/")
                  let sev = if strict_fragments || is_core_index {
                    Severity::High
                  } else {
                    Severity::Medium
                  }
                  emit(
                    sev,
                    "Unresolved heading fragment in published documentation",
                    norm_doc +
                    ":" +
                    line_no.to_string() +
                    " -> " +
                    raw_target +
                    " (missing #" +
                    frag +
                    ")",
                  )
                }
              }
            }
          }
        }
      }
    }
  })
  findings
}
