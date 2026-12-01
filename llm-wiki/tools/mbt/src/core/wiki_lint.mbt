///|
/// Pure MoonBit structural wiki linter, frontmatter/summary/index engine,
/// prose hygiene scanner, append-only log validator, claim-date/supersession checker,
/// and SHA-256-pinned SOURCES.tsv parser.

///|
pub let wiki_sections : Array[String] = [
  "sources", "entities", "concepts", "syntheses",
]

///|
pub let required_fm_keys : Array[String] = [
  "title", "type", "tags", "sources", "last_updated",
]

///|
pub let source_required_fm_keys : Array[String] = [
  "date", "source_file", "source_url",
]

///|
pub let valid_log_ops : Array[String] = [
  "commit", "push", "lane-start", "lane-done", "audit", "qa", "decision",
  "issue", "incident", "plan", "build", "queue", "note", "ingest", "lint",
]

///|
pub let valid_tsv_types : Array[String] = [
  "brief", "design", "graph", "ideas", "index", "issue-draft", "lane-report",
  "log", "memory", "notes", "open-questions", "pins", "plan", "profile",
  "readme", "report", "roadmap", "ruling", "spec", "take",
]

///|
pub fn is_valid_log_op(op : String) -> Bool {
  for x in valid_log_ops {
    if x == op {
      return true
    }
  }
  false
}

///|
pub fn is_valid_tsv_type(t : String) -> Bool {
  for x in valid_tsv_types {
    if x == t {
      return true
    }
  }
  false
}

///|
pub fn is_wiki_section(s : String) -> Bool {
  for x in wiki_sections {
    if x == s {
      return true
    }
  }
  false
}

///|
/// Parse YAML frontmatter bounded by `---\n...\n---\n` at byte 0.
pub fn parse_front_matter(text : String) -> (Map[String, String]?, String) {
  let norm = replace_all(text, "\r\n", "\n")
  if !norm.has_prefix("---\n") {
    return (None, text)
  }
  let end_marker = index_of(norm, "\n---\n", 3)
  if end_marker < 0 {
    return (None, text)
  }
  let block = slice(norm, 4, end_marker)
  let body = slice(norm, end_marker + 5, norm.length())
  let fm : Map[String, String] = Map([])
  for line in split_lines(block) {
    if !line.has_prefix(" ") {
      let (k, found, v) = partition(line, ":")
      if found {
        fm[trim(k)] = strip_quotes(trim(v))
      }
    }
  }
  (Some(fm), body)
}

///|
/// Check missing required frontmatter keys, gated by our `moon prove` verified
/// `@proofs.frontmatter_missing_count` kernel.
/// Returns `(missing_count, missing_keys)`.
pub fn check_front_matter_missing(
  fm_opt : Map[String, String]?,
  is_source : Bool,
) -> (Int, Array[String]) {
  let req_count = @proofs.required_frontmatter_count(is_source)
  let keys : Array[String] = []
  for k in required_fm_keys {
    keys.push(k)
  }
  if is_source {
    for k in source_required_fm_keys {
      keys.push(k)
    }
  }
  let missing : Array[String] = []
  let mut present = 0
  for k in keys {
    let ok = match fm_opt {
      Some(fm) =>
        match fm.get(k) {
          Some(v) => v.length() > 0
          None => false
        }
      None => false
    }
    if ok {
      present = present + 1
    } else {
      missing.push(k)
    }
  }
  let missing_count = @proofs.frontmatter_missing_count(req_count, present)
  if missing_count == 0 {
    (0, [])
  } else {
    if missing.length() != missing_count {
      missing.push(
        "frontmatter_missing_count_mismatch(" +
        missing_count.to_string() +
        "!=" +
        missing.length().to_string() +
        ")",
      )
    }
    (missing_count, missing)
  }
}

///|
/// Check missing required frontmatter keys, backed by `check_front_matter_missing`.
pub fn missing_front_matter_keys(
  fm_opt : Map[String, String]?,
  is_source : Bool,
) -> Array[String] {
  check_front_matter_missing(fm_opt, is_source).1
}

///|
/// Extract all `[[target]]`, `[[target|alias]]`, `[[target#anchor]]` wikilink targets.
pub fn extract_wikilinks(text : String) -> Array[String] {
  let out : Array[String] = []
  let n = text.length()
  let mut i = 0
  while i + 3 < n {
    if text.code_unit_at(i).to_int() == 91 &&
      text.code_unit_at(i + 1).to_int() == 91 {
      let start = i + 2
      let mut j = start
      while j < n {
        let c = text.code_unit_at(j).to_int()
        if c == 93 || c == 124 || c == 35 {
          break
        }
        j = j + 1
      }
      if j > start && j < n {
        let target = slice(text, start, j)
        let mut k = j
        let delim = text.code_unit_at(j).to_int()
        if delim == 124 || delim == 35 {
          k = j + 1
          while k < n && text.code_unit_at(k).to_int() != 93 {
            k = k + 1
          }
        }
        if k + 1 < n &&
          text.code_unit_at(k).to_int() == 93 &&
          text.code_unit_at(k + 1).to_int() == 93 {
          out.push(target)
          i = k + 2
          continue
        }
      }
    }
    i = i + 1
  }
  out
}

///|
/// Replace `[[target|alias]]` / `[[target#anchor]]` with `target` (for summary generation).
pub fn replace_wikilinks_with_target(text : String) -> String {
  let buf = StringBuilder()
  let n = text.length()
  let mut i = 0
  let mut seg = 0
  while i + 3 < n {
    if text.code_unit_at(i).to_int() == 91 &&
      text.code_unit_at(i + 1).to_int() == 91 {
      let start = i + 2
      let mut j = start
      while j < n {
        let c = text.code_unit_at(j).to_int()
        if c == 93 || c == 124 || c == 35 {
          break
        }
        j = j + 1
      }
      if j > start && j < n {
        let mut k = j
        let delim = text.code_unit_at(j).to_int()
        if delim == 124 || delim == 35 {
          k = j + 1
          while k < n && text.code_unit_at(k).to_int() != 93 {
            k = k + 1
          }
        }
        if k + 1 < n &&
          text.code_unit_at(k).to_int() == 93 &&
          text.code_unit_at(k + 1).to_int() == 93 {
          buf.write_string(slice(text, seg, i))
          buf.write_string(slice(text, start, j))
          i = k + 2
          seg = i
          continue
        }
      }
    }
    i = i + 1
  }
  buf.write_string(slice(text, seg, n))
  buf.to_string()
}

///|
/// Extract all markdown `.md` link targets `](path.md)` or `](path.md#frag)`.
pub fn extract_mdlinks(text : String) -> Array[String] {
  let out : Array[String] = []
  let n = text.length()
  let mut i = 0
  while i + 4 < n {
    if text.code_unit_at(i).to_int() == 93 &&
      text.code_unit_at(i + 1).to_int() == 40 {
      let start = i + 2
      let mut j = start
      while j < n {
        let c = text.code_unit_at(j).to_int()
        if c == 41 || c == 35 || is_ws_code(c) {
          break
        }
        j = j + 1
      }
      if j > start && j < n {
        let target = slice(text, start, j)
        if target.has_suffix(".md") && target.length() > 3 {
          let mut k = j
          if text.code_unit_at(k).to_int() == 35 {
            k = k + 1
            while k < n && text.code_unit_at(k).to_int() != 41 {
              k = k + 1
            }
          }
          if k < n && text.code_unit_at(k).to_int() == 41 {
            out.push(target)
            i = k + 1
            continue
          }
        }
      }
    }
    i = i + 1
  }
  out
}

///|
/// Extract section links `](sources|entities|concepts|syntheses/...md)` from `index.md`.
pub fn extract_index_section_links(index_text : String) -> Array[String] {
  let out : Array[String] = []
  let n = index_text.length()
  let mut i = 0
  while i + 4 < n {
    if index_text.code_unit_at(i).to_int() == 93 &&
      index_text.code_unit_at(i + 1).to_int() == 40 {
      let start = i + 2
      let mut j = start
      while j < n && index_text.code_unit_at(j).to_int() != 41 {
        j = j + 1
      }
      if j > start && j < n {
        let tgt = slice(index_text, start, j)
        if tgt.has_suffix(".md") &&
          (
            tgt.has_prefix("sources/") ||
            tgt.has_prefix("entities/") ||
            tgt.has_prefix("concepts/") ||
            tgt.has_prefix("syntheses/")
          ) {
          out.push(tgt)
          i = j + 1
          continue
        }
      }
    }
    i = i + 1
  }
  out
}

///|
fn starts_with_numbered_item(s : String) -> Bool {
  let n = s.length()
  let mut i = 0
  while i < n && is_ascii_digit(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  i > 0 && i < n && s.code_unit_at(i).to_int() == 46
}

///|
/// Split body into paragraphs separated by blank lines (`\n\s*\n`).
fn split_paragraphs(body : String) -> Array[String] {
  let norm = replace_all(body, "\r\n", "\n")
  let out : Array[String] = []
  let n = norm.length()
  let mut start = 0
  let mut i = 0
  while i < n {
    if norm.code_unit_at(i).to_int() == 10 {
      let mut j = i + 1
      while j < n {
        let c = norm.code_unit_at(j).to_int()
        if c == 10 {
          out.push(slice(norm, start, i))
          // Advance past any additional whitespace-only lines
          let mut k = j + 1
          while k < n {
            let ck = norm.code_unit_at(k).to_int()
            if ck == 32 || ck == 9 || ck == 13 || ck == 10 {
              k = k + 1
            } else {
              break
            }
          }
          // Back up to last newline before non-ws if we consumed spaces on the next line
          let mut nl = k
          while nl > j + 1 && norm.code_unit_at(nl - 1).to_int() != 10 {
            nl = nl - 1
          }
          start = nl
          i = nl - 1
          break
        } else if c == 32 || c == 9 || c == 13 {
          j = j + 1
        } else {
          break
        }
      }
    }
    i = i + 1
  }
  out.push(slice(norm, start, n))
  out
}

///|
/// Extract concise first-sentence summary for `wiki/index.md`.
pub fn extract_summary(body : String) -> String {
  for raw_para in split_paragraphs(body) {
    let stripped = trim(raw_para)
    let kept : Array[String] = []
    for l in split_lines(stripped) {
      if !l.has_prefix("#") {
        kept.push(l)
      }
    }
    let para0 = trim(join_strings(kept, "\n"))
    if para0.length() == 0 ||
      para0.has_prefix("#") ||
      para0.has_prefix("|") ||
      para0.has_prefix(">") ||
      para0.has_prefix("```") ||
      starts_with_numbered_item(para0) {
      continue
    }
    let para1 = if para0.has_prefix("- ") {
      slice(para0, 2, para0.length())
    } else {
      para0
    }
    let para2 = replace_all(replace_wikilinks_with_target(para1), "**", "")
    let para3 = one_line(para2)
    // First sentence: split at (?<=[.!?])\s
    let mut sentence_end = para3.length()
    for i = 0; i + 1 < para3.length(); i = i + 1 {
      let c = para3.code_unit_at(i).to_int()
      if (c == 46 || c == 33 || c == 63) &&
        is_ws_code(para3.code_unit_at(i + 1).to_int()) {
        sentence_end = i + 1
        break
      }
    }
    let s = slice(para3, 0, sentence_end)
    if s.length() <= 180 {
      return s
    }
    let head = slice(s, 0, 177)
    let sp = last_index_of_code(head, 32)
    if sp >= 0 {
      return slice(head, 0, sp) + "..."
    }
    return head + "..."
  }
  ""
}

///|
/// Render deterministic `wiki/index.md` catalog.
/// `pages` contains `(name, rel_path, file_text)`.
pub fn render_wiki_index(pages : Array[(String, String, String)]) -> String {
  let lines : Array[String] = [
    "# Wiki Index",
    "",
    "Every page in the wiki. Rebuild with `./bin/selune wiki lint --write-index` after each ingest.",
    "",
    "## Overview",
    "",
    "- [Overview](overview.md): where the program is, in ten lines, with links",
    "- [Log](log.md): append-only rolling log of every finished workstream step",
    "",
  ]
  let sec_titles : Array[(String, String)] = [
    ("sources", "Sources"),
    ("entities", "Entities"),
    ("concepts", "Concepts"),
    ("syntheses", "Syntheses"),
  ]
  for pair in sec_titles {
    let sec = pair.0
    let heading = pair.1
    let prefix = sec + "/"
    let group : Array[(String, String, String)] = []
    for p in pages {
      if p.1.has_prefix(prefix) {
        group.push(p)
      }
    }
    group.sort_by(fn(a, b) {
      let cmp = lex_compare(to_lower_ascii(a.0), to_lower_ascii(b.0))
      if cmp != 0 {
        cmp
      } else {
        lex_compare(a.0, b.0)
      }
    })
    lines.push("## " + heading + " (" + group.length().to_string() + ")")
    lines.push("")
    for item in group {
      let name = item.0
      let rel = item.1
      let text = item.2
      let (fm_opt, body) = parse_front_matter(text)
      let title = match fm_opt {
        Some(fm) =>
          match fm.get("title") {
            Some(t) => if t.length() > 0 { t } else { name }
            None => name
          }
        None => name
      }
      let s = extract_summary(body)
      if s.length() > 0 {
        lines.push("- [" + title + "](" + rel + "): " + s)
      } else {
        lines.push("- [" + title + "](" + rel + ")")
      }
    }
    lines.push("")
  }
  join_strings(lines, "\n")
}

///|
fn is_email_local_char(c : Int) -> Bool {
  is_ascii_alnum(c) || c == 46 || c == 95 || c == 37 || c == 43 || c == 45
}

///|
fn is_email_domain_char(c : Int) -> Bool {
  is_ascii_alnum(c) || c == 46 || c == 45
}

///|
/// Find all email matches `[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}` on one line.
pub fn find_emails_in_line(line : String) -> Array[String] {
  let out : Array[String] = []
  let n = line.length()
  let mut i = 0
  while i < n {
    if is_email_local_char(line.code_unit_at(i).to_int()) {
      let local_start = i
      while i < n && is_email_local_char(line.code_unit_at(i).to_int()) {
        i = i + 1
      }
      if i < n && line.code_unit_at(i).to_int() == 64 {
        let dom_start = i + 1
        let mut j = dom_start
        while j < n && is_email_domain_char(line.code_unit_at(j).to_int()) {
          j = j + 1
        }
        // Validate domain has a '.' followed by >= 2 ASCII letters (greedy domain suffix match)
        let mut best_end = -1
        let mut dot = j - 1
        while dot > dom_start {
          if line.code_unit_at(dot).to_int() == 46 {
            let mut k = dot + 1
            while k < j && is_ascii_alpha(line.code_unit_at(k).to_int()) {
              k = k + 1
            }
            if k - (dot + 1) >= 2 {
              best_end = k
              break
            }
          }
          dot = dot - 1
        }
        if best_end > dom_start {
          out.push(slice(line, local_start, best_end))
          i = best_end
          continue
        }
      }
    } else {
      i = i + 1
    }
  }
  out
}

///|
pub fn has_em_or_en_dash(line : String) -> Bool {
  for ch in line {
    let code = ch.to_int()
    if code == 0x2014 || code == 0x2013 {
      return true
    }
  }
  false
}

///|
fn is_table_rule(line : String) -> Bool {
  let n = line.length()
  let mut i = 0
  while i < n && is_ws_code(line.code_unit_at(i).to_int()) {
    i = i + 1
  }
  if i < n && line.code_unit_at(i).to_int() == 124 {
    i = i + 1
  }
  while i < n && is_ws_code(line.code_unit_at(i).to_int()) {
    i = i + 1
  }
  if i < n && line.code_unit_at(i).to_int() == 58 {
    i = i + 1
  }
  let mut dashes = 0
  while i < n && line.code_unit_at(i).to_int() == 45 {
    dashes = dashes + 1
    i = i + 1
  }
  dashes >= 3
}

///|
fn strip_inline_code(line : String) -> String {
  let buf = StringBuilder()
  let n = line.length()
  let mut i = 0
  while i < n {
    if line.code_unit_at(i).to_int() == 96 {
      let mut j = i + 1
      while j < n && line.code_unit_at(j).to_int() != 96 {
        j = j + 1
      }
      if j < n {
        i = j + 1
        continue
      }
    }
    let start = i
    i = i + 1
    while i < n && line.code_unit_at(i).to_int() != 96 {
      i = i + 1
    }
    buf.write_string(slice(line, start, i))
  }
  buf.to_string()
}

///|
fn has_spaced_hyphen(prose : String) -> Bool {
  let n = prose.length()
  for i = 0; i + 4 <= n; i = i + 1 {
    if !is_ws_code(prose.code_unit_at(i).to_int()) &&
      prose.code_unit_at(i + 1).to_int() == 32 &&
      prose.code_unit_at(i + 2).to_int() == 45 {
      // Single hyphen: "\S - \S"
      if i + 4 < n &&
        prose.code_unit_at(i + 3).to_int() == 32 &&
        !is_ws_code(prose.code_unit_at(i + 4).to_int()) {
        return true
      }
      // Double hyphen: "\S -- \S"
      if i + 5 < n &&
        prose.code_unit_at(i + 3).to_int() == 45 &&
        prose.code_unit_at(i + 4).to_int() == 32 &&
        !is_ws_code(prose.code_unit_at(i + 5).to_int()) {
        return true
      }
    }
  }
  false
}

///|
/// Check prose hygiene (email, em/en dashes, spaced hyphens).
pub fn check_prose_hits(text : String, label : String) -> Array[(String, String)] {
  let hits : Array[(String, String)] = []
  let mut in_code = false
  let lines = split_lines(text)
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line = lines[idx]
    let line_no = (idx + 1).to_string()
    for addr in find_emails_in_line(line) {
      let pref = slice(addr, 0, if addr.length() < 3 { addr.length() } else { 3 })
      hits.push(
        (
          "email",
          label + ":" + line_no + ": email address " + pref + "...(redacted)",
        ),
      )
    }
    if trim_start(line).has_prefix("```") {
      in_code = !in_code
      continue
    }
    if in_code {
      continue
    }
    if has_em_or_en_dash(line) {
      hits.push(("dashes", label + ":" + line_no + ": em or en dash"))
    } else if !is_table_rule(line) {
      let prose = strip_inline_code(line)
      if has_spaced_hyphen(prose) {
        hits.push(
          ("dashes", label + ":" + line_no + ": spaced hyphen used as a dash"),
        )
      }
    }
  }
  hits
}

///|
/// Check for `/home/<user>/` or `/mnt/c/` in a line.
/// When `allow_tilde_prefix` is true, matches SIM's `(?<![~\w])/home/[A-Za-z0-9_.-]+/|/mnt/c/`.
pub fn has_stale_path_in_line(
  line : String,
  allow_tilde_prefix : Bool,
) -> Bool {
  if index_of(line, "/mnt/c/", 0) >= 0 {
    return true
  }
  let mut pos = 0
  while true {
    let idx = index_of(line, "/home/", pos)
    if idx < 0 {
      break
    }
    let mut blocked = false
    if allow_tilde_prefix && idx > 0 {
      let prev = line.code_unit_at(idx - 1).to_int()
      if prev == 126 || is_ascii_alnum(prev) || prev == 95 {
        blocked = true
      }
    }
    if !blocked {
      let start = idx + 6
      if start < line.length() {
        let first = line.code_unit_at(start).to_int()
        let ok_first = if allow_tilde_prefix {
          is_ascii_alnum(first) || first == 95 || first == 46 || first == 45
        } else {
          is_ascii_lower(first) || first == 95
        }
        if ok_first {
          let mut j = start + 1
          while j < line.length() {
            let c = line.code_unit_at(j).to_int()
            let ok_ch = if allow_tilde_prefix {
              is_ascii_alnum(c) || c == 95 || c == 46 || c == 45
            } else {
              is_ascii_lower(c) || is_ascii_digit(c) || c == 95 || c == 45
            }
            if ok_ch {
              j = j + 1
            } else {
              break
            }
          }
          if j < line.length() && line.code_unit_at(j).to_int() == 47 {
            return true
          }
        }
      }
    }
    pos = idx + 6
  }
  false
}

///|
pub fn check_stale_paths(text : String, label : String) -> Array[String] {
  let out : Array[String] = []
  let lines = split_lines(text)
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    if has_stale_path_in_line(lines[idx], false) {
      out.push(
        label +
        ":" +
        (idx + 1).to_string() +
        ": absolute home path or drive mount (write ~/ instead)",
      )
    }
  }
  out
}

///|
/// Parse one rolling log header `## [YYYY-MM-DD HH:MM] <op> | <title>`.
pub fn parse_log_header(line : String) -> (String, String, String)? {
  if !line.has_prefix("## [") || line.length() < 26 {
    return None
  }
  let stamp = slice(line, 4, 20)
  if !is_yyyy_mm_dd_hh_mm(stamp) || stamp.code_unit_at(10).to_int() != 32 {
    return None
  }
  if line.code_unit_at(20).to_int() != 93 || line.code_unit_at(21).to_int() != 32 {
    return None
  }
  let rest = slice(line, 22, line.length())
  let pipe = index_of(rest, " | ", 0)
  if pipe <= 0 {
    return None
  }
  let op = slice(rest, 0, pipe)
  for i = 0; i < op.length(); i = i + 1 {
    let c = op.code_unit_at(i).to_int()
    if !is_ascii_lower(c) && c != 45 {
      return None
    }
  }
  let title = slice(rest, pipe + 3, rest.length())
  if title.length() == 0 || is_ws_code(title.code_unit_at(0).to_int()) {
    return None
  }
  Some((stamp, op, title))
}

///|
/// Validate `wiki/log.md` rolling log rules (strict monotonic chronological ordering).
pub fn check_log(text : String) -> (Array[String], Int, String) {
  let problems : Array[String] = []
  let entries : Array[String] = []
  let lines = split_lines(text)
  let starts : Array[Int] = []
  for i = 0; i < lines.length(); i = i + 1 {
    if lines[i].has_prefix("## ") {
      starts.push(i)
    }
  }
  for n = 0; n < starts.length(); n = n + 1 {
    let i = starts[n]
    let head = lines[i]
    let line_no = (i + 1).to_string()
    match parse_log_header(head) {
      None => {
        let preview = slice(head, 0, if head.length() < 70 { head.length() } else { 70 })
        problems.push("log.md:" + line_no + ": bad header: " + preview)
      }
      Some((stamp, op, _title)) => {
        if !is_valid_log_op(op) {
          problems.push("log.md:" + line_no + ": unknown op '" + op + "'")
        }
        let end_idx = if n + 1 < starts.length() {
          starts[n + 1]
        } else {
          lines.length()
        }
        let mut body_count = 0
        let mut bullet_count = 0
        for k = i + 1; k < end_idx; k = k + 1 {
          if trim(lines[k]).length() > 0 {
            body_count = body_count + 1
            if lines[k].has_prefix("- ") {
              bullet_count = bullet_count + 1
            }
          }
        }
        if bullet_count != body_count {
          problems.push(
            "log.md:" + line_no + ": entry body must be bullets only",
          )
        }
        if bullet_count < 1 || bullet_count > 4 {
          problems.push(
            "log.md:" +
            line_no +
            ": " +
            bullet_count.to_string() +
            " bullets (need 1 to 4)",
          )
        }
        if entries.length() > 0 {
          let prev = entries[entries.length() - 1]
          if lex_compare(stamp, prev) < 0 {
            problems.push(
              "log.md:" +
              line_no +
              ": time " +
              stamp +
              " is earlier than the entry before (" +
              prev +
              ")",
            )
          }
          entries.push(if lex_compare(stamp, prev) > 0 { stamp } else { prev })
        } else {
          entries.push(stamp)
        }
      }
    }
  }
  let newest = if entries.length() > 0 {
    entries[entries.length() - 1]
  } else {
    ""
  }
  (problems, entries.length(), newest)
}

///|
/// Verify append-only preservation of `wiki/log.md` against a committed baseline prefix.
/// Returns `Some(problem)` if existing committed history was rewritten, truncated, or altered.
pub fn check_log_append_only(
  committed_prefix : String,
  current_text : String,
) -> String? {
  let base_norm = trim_end_newlines(replace_all(committed_prefix, "\r\n", "\n"))
  if base_norm.length() == 0 {
    return None
  }
  let cur_norm = replace_all(current_text, "\r\n", "\n")
  if !cur_norm.has_prefix(base_norm) {
    return Some(
      "log.md: append-only violation: committed baseline prefix was modified or truncated",
    )
  }
  if cur_norm.length() > base_norm.length() &&
    cur_norm.code_unit_at(base_norm.length()).to_int() != 10 {
    return Some(
      "log.md: append-only violation: last committed line was mutated inline",
    )
  }
  None
}

///|
/// Normalize and validate a SHA-256 hex digest (accepts 64 hex chars with optional `sha256:` prefix).
pub fn normalize_sha256_hex(raw : String) -> String? {
  let trimmed = trim(raw)
  let body = if trimmed.has_prefix("sha256:") {
    slice(trimmed, 7, trimmed.length())
  } else {
    trimmed
  }
  if body.length() != 64 {
    return None
  }
  for i = 0; i < 64; i = i + 1 {
    if hex_val(body.code_unit_at(i).to_int()) < 0 {
      return None
    }
  }
  Some(to_lower_ascii(body))
}

///|
/// Scan a page body's `## Contradictions` section for explicitly open/unresolved contradiction bullets.
pub fn check_open_contradictions(
  body : String,
  rel : String,
) -> Array[String] {
  let out : Array[String] = []
  let lines = split_lines(body)
  let mut in_contradictions = false
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let line = trim(lines[idx])
    if line.has_prefix("## ") {
      in_contradictions = to_lower_ascii(line) == "## contradictions"
      continue
    }
    if !in_contradictions {
      continue
    }
    if line.has_prefix("- ") {
      let rest = to_lower_ascii(trim(slice(line, 2, line.length())))
      if rest.has_prefix("[open]") || rest.has_prefix("unresolved:") {
        let preview = slice(
          line,
          0,
          if line.length() < 90 { line.length() } else { 90 },
        )
        out.push(
          rel +
          ":" +
          (idx + 1).to_string() +
          ": unresolved contradiction: " +
          preview,
        )
      }
    }
  }
  out
}

///|
/// Split a `sources:` frontmatter value (semicolon or comma separated) into trimmed non-empty tokens.
pub fn parse_front_matter_sources(raw : String) -> Array[String] {
  let out : Array[String] = []
  let cleaned = trim(raw)
  if cleaned.length() == 0 || cleaned == "[]" {
    return out
  }
  for part in split_by_code(cleaned, 59) { // ';'
    for sub in split_by_code(part, 44) { // ','
      let item = strip_quotes(trim(sub))
      if item.length() > 0 && item != "[]" {
        out.push(item)
      }
    }
  }
  out
}

///|
/// Flag wiki pages whose `last_updated` date predates any cited source's recorded `date`.
pub fn check_page_source_dates(
  rel : String,
  page_updated : String,
  page_sources_raw : String,
  source_dates : Map[String, String],
) -> Array[String] {
  let out : Array[String] = []
  if !is_yyyy_mm_dd(page_updated) {
    return out
  }
  for src in parse_front_matter_sources(page_sources_raw) {
    match source_dates.get(src) {
      Some(src_date) =>
        if is_yyyy_mm_dd(src_date) && lex_compare(page_updated, src_date) < 0 {
          out.push(
            rel +
            ": last_updated " +
            page_updated +
            " predates cited source " +
            src +
            " (" +
            src_date +
            ")",
          )
        }
      None => ()
    }
  }
  out
}

///|
#derive(Eq, Debug)
pub(all) struct SourcesTsvRow {
  row_num : Int
  path : String
  kind : String
  date : String
  note : String
  sha256 : String
}

///|
/// Parse and structurally validate `raw/SOURCES.tsv` (existence and live SHA-256 drift
/// checked by host caller). Accepts both legacy 4-column (`path, type, date, note`)
/// and pinned 5-column (`path, type, date, note, sha256`) headers.
pub fn parse_sources_tsv(
  text : String,
) -> (Array[SourcesTsvRow], Array[String], Int) {
  let rows : Array[SourcesTsvRow] = []
  let errors : Array[String] = []
  let lines = split_lines(text)
  if lines.length() == 0 {
    errors.push(
      "header is [''], expected path, type, date, note[, sha256]",
    )
    return (rows, errors, 0)
  }
  let head = split_by_code(lines[0], 9) // '\t'
  let has_sha256_col = if head == ["path", "type", "date", "note", "sha256"] {
    true
  } else if head == ["path", "type", "date", "note"] {
    false
  } else {
    errors.push(
      "header is [" +
      join_strings(head, ", ") +
      "], expected path, type, date, note[, sha256]",
    )
    false
  }
  let expected_cols = if has_sha256_col { 5 } else { 4 }
  let mut total_rows = 0
  for idx = 1; idx < lines.length(); idx = idx + 1 {
    let line = lines[idx]
    if trim(line).length() == 0 {
      continue
    }
    total_rows = total_rows + 1
    let row_num = idx + 1
    let cols = split_by_code(line, 9)
    if cols.length() != expected_cols ||
      trim(cols[0]).length() == 0 ||
      trim(cols[1]).length() == 0 ||
      trim(cols[2]).length() == 0 ||
      trim(cols[3]).length() == 0 ||
      (has_sha256_col && trim(cols[4]).length() == 0) {
      errors.push(
        "row " +
        row_num.to_string() +
        ": needs " +
        expected_cols.to_string() +
        " non-empty columns",
      )
    } else if has_sha256_col {
      match normalize_sha256_hex(cols[4]) {
        Some(hex) =>
          rows.push({
            row_num,
            path: cols[0],
            kind: cols[1],
            date: cols[2],
            note: cols[3],
            sha256: hex,
          })
        None =>
          errors.push(
            "row " +
            row_num.to_string() +
            ": invalid sha256 digest '" +
            cols[4] +
            "'",
          )
      }
    } else {
      rows.push({
        row_num,
        path: cols[0],
        kind: cols[1],
        date: cols[2],
        note: cols[3],
        sha256: "",
      })
    }
  }
  (rows, errors, total_rows)
}

///|
pub(all) struct WikiLintReport {
  not_in_index : Array[String]
  index_missing_file : Array[String]
  broken_links : Array[String]
  front_matter : Array[String]
  missing_source_files : Array[String]
  sources_tsv : Array[String]
  dashes : Array[String]
  email : Array[String]
  sources_without_log : Array[String]
  log_format : Array[String]
  stale_paths : Array[String]
  stale_status : Array[String]
  empty : Array[String]
  sim : Array[String]
  orphans : Array[String]
  superseded_claims : Array[String]
  stale_sources : Array[String]
  mut baseline_sha : String
  baseline_warnings : Array[String]
}

///|
pub fn WikiLintReport::new() -> WikiLintReport {
  {
    not_in_index: [],
    index_missing_file: [],
    broken_links: [],
    front_matter: [],
    missing_source_files: [],
    sources_tsv: [],
    dashes: [],
    email: [],
    sources_without_log: [],
    log_format: [],
    stale_paths: [],
    stale_status: [],
    empty: [],
    sim: [],
    orphans: [],
    superseded_claims: [],
    stale_sources: [],
    baseline_sha: "",
    baseline_warnings: [],
  }
}

///|
/// Warning-only lint categories (reported prominently without blocking exit status).
/// Note: `orphans` is a hard FAILURE matching `llm-wiki/CLAUDE.md` ("Zero failures and zero orphans are required").
pub fn is_warning_only_category(k : String) -> Bool {
  k == "stale_sources"
}

///|
pub fn WikiLintReport::entries_in_order(
  self : WikiLintReport,
) -> Array[(String, Array[String])] {
  [
    ("not_in_index", self.not_in_index),
    ("index_missing_file", self.index_missing_file),
    ("broken_links", self.broken_links),
    ("front_matter", self.front_matter),
    ("missing_source_files", self.missing_source_files),
    ("sources_tsv", self.sources_tsv),
    ("dashes", self.dashes),
    ("email", self.email),
    ("sources_without_log", self.sources_without_log),
    ("log_format", self.log_format),
    ("stale_paths", self.stale_paths),
    ("stale_status", self.stale_status),
    ("empty", self.empty),
    ("sim", self.sim),
    ("orphans", self.orphans),
    ("superseded_claims", self.superseded_claims),
    ("stale_sources", self.stale_sources),
  ]
}

///|
pub fn WikiLintReport::failing_categories(
  self : WikiLintReport,
) -> Array[String] {
  let out : Array[String] = []
  for pair in self.entries_in_order() {
    if !is_warning_only_category(pair.0) && pair.1.length() > 0 {
      out.push(pair.0)
    }
  }
  out
}

///|
pub fn WikiLintReport::failure_count(self : WikiLintReport) -> Int {
  let mut total = 0
  for pair in self.entries_in_order() {
    if !is_warning_only_category(pair.0) {
      total = total + pair.1.length()
    }
  }
  total
}

///|
pub fn WikiLintReport::to_json(self : WikiLintReport) -> Json {
  let obj : Map[String, Json] = Map([])
  for pair in self.entries_in_order() {
    obj[pair.0] = json_str_array(pair.1)
  }
  if self.baseline_sha.length() > 0 {
    obj["baseline_sha"] = Json::string(self.baseline_sha)
  }
  if self.baseline_warnings.length() > 0 {
    obj["baseline_warnings"] = json_str_array(self.baseline_warnings)
  }
  Json::object(obj)
}

///|
pub fn WikiLintReport::format_text(
  self : WikiLintReport,
  sources_count : Int,
  entities_count : Int,
  concepts_count : Int,
  syntheses_count : Int,
  log_entries : Int,
  tsv_rows : Int,
) -> String {
  let total_pages = @proofs.index_section_total(
    sources_count, entities_count, concepts_count, syntheses_count,
  )
  let base_suffix = if self.baseline_sha.length() > 0 {
    "; baseline " + self.baseline_sha
  } else {
    ""
  }
  let lines : Array[String] = [
    "# Wiki lint: " +
    total_pages.to_string() +
    " pages sources " +
    sources_count.to_string() +
    ", entities " +
    entities_count.to_string() +
    ", concepts " +
    concepts_count.to_string() +
    ", syntheses " +
    syntheses_count.to_string() +
    "; log entries " +
    log_entries.to_string() +
    "; SOURCES.tsv rows " +
    tsv_rows.to_string() +
    base_suffix,
  ]
  for w in self.baseline_warnings {
    lines.push("warn: " + w)
  }
  for pair in self.entries_in_order() {
    let k = pair.0
    let v = pair.1
    let tag = if is_warning_only_category(k) {
      if v.length() > 0 { "warn" } else { "ok" }
    } else if v.length() > 0 {
      "FAIL"
    } else {
      "ok"
    }
    lines.push("")
    lines.push("## " + k + " (" + v.length().to_string() + ") " + tag)
    for item in v {
      lines.push("- " + item)
    }
  }
  let failures = self.failing_categories()
  lines.push("")
  if failures.length() > 0 {
    lines.push("RESULT: FAIL " + join_strings(failures, ", "))
  } else {
    lines.push("RESULT: PASS")
  }
  join_strings(lines, "\n")
}
