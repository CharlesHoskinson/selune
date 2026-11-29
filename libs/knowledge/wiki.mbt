///|
/// Provenance tag for compiled Karpathy-style LLM wiki pages (`llm-wiki/`).
/// Always optional and off the commit critical path (source wins on conflict).
pub let wiki_provenance : String = "llm_wiki_compiled"

///|
#derive(Eq, Debug)
pub(all) struct WikiPageMeta {
  title : String
  page_type : String
  tags : Array[String]
  sources : Array[String]
  last_updated : String
}

///|
#derive(Eq, Debug)
pub(all) struct WikiIndexEntry {
  title : String
  rel_path : String
  summary : String
  section : String
}

///|
#derive(Eq, Debug)
pub(all) struct WikiLogEntry {
  timestamp : String
  op : String
  title : String
  bullets : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct WikiHit {
  rel_path : String
  title : String
  score : Int
  snippet : String
  wikilinks : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) enum WikiState {
  WikiAvailable(Array[WikiIndexEntry], Map[String, String], Array[String])
  WikiUnavailable(String)
  WikiStale(String)
  WikiCorrupt(String)
}

///|
#derive(Eq, Debug)
pub(all) struct WikiContextBundle {
  provenance : String
  status : String
  reason : String
  commit_path_affected : Bool
  source_wins : Bool
  hits : Array[WikiHit]
  sim_warnings : Array[String]
}

///|
fn wiki_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 10 {
      out.push(buf.to_string())
      buf.reset()
    } else if cu != 13 {
      buf.write_char(cu.unsafe_to_char())
    }
  }
  let tail = buf.to_string()
  if tail.length() > 0 || (s.length() > 0 && !s.has_suffix("\n")) {
    out.push(tail)
  }
  out
}

///|
fn wiki_trim(s : String) -> String {
  let mut start = 0
  let mut end_excl = s.length()
  while start < end_excl {
    let c = s.code_unit_at(start).to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      start = start + 1
    } else {
      break
    }
  }
  while end_excl > start {
    let c = s.code_unit_at(end_excl - 1).to_int()
    if c == 32 || c == 9 || c == 13 || c == 10 {
      end_excl = end_excl - 1
    } else {
      break
    }
  }
  let buf = StringBuilder()
  for i = start; i < end_excl; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn wiki_slice(s : String, start : Int, end_excl : Int) -> String {
  let buf = StringBuilder()
  let st = if start < 0 { 0 } else { start }
  let en = if end_excl > s.length() { s.length() } else { end_excl }
  for i = st; i < en; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn wiki_unquote(s : String) -> String {
  let t = wiki_trim(s)
  if t.length() >= 2 {
    let first = t.code_unit_at(0).to_int()
    let last = t.code_unit_at(t.length() - 1).to_int()
    if (first == 34 && last == 34) || (first == 39 && last == 39) {
      return wiki_slice(t, 1, t.length() - 1)
    }
  }
  t
}

///|
fn wiki_index_of(haystack : String, needle : String, start : Int) -> Int {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return start
  }
  if start + nlen > hlen {
    return -1
  }
  for i = start; i <= hlen - nlen; i = i + 1 {
    let mut ok = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return i
    }
  }
  -1
}

///|
fn parse_yaml_list_inline(raw : String) -> Array[String] {
  let t = wiki_trim(raw)
  if t.length() == 0 {
    return []
  }
  let inner = if t.has_prefix("[") && t.has_suffix("]") && t.length() >= 2 {
    wiki_slice(t, 1, t.length() - 1)
  } else {
    t
  }
  let out : Array[String] = []
  let sep = if inner.contains(";") && !inner.contains(",") { ";" } else { "," }
  for part in inner.split(sep) {
    let cleaned = wiki_unquote(part.to_owned())
    if cleaned.length() > 0 {
      out.push(cleaned)
    }
  }
  out
}

///|
/// Parse YAML frontmatter (`---\n...\n---\n`) from a compiled `llm-wiki/` page.
/// Returns `(Some(WikiPageMeta), body)` when valid frontmatter is present, or `(None, markdown)`.
pub fn parse_wiki_frontmatter(markdown : String) -> (WikiPageMeta?, String) {
  let lines = wiki_split_lines(markdown)
  if lines.length() < 3 || wiki_trim(lines[0]) != "---" {
    return (None, markdown)
  }
  let mut end_idx = -1
  for i = 1; i < lines.length(); i = i + 1 {
    if wiki_trim(lines[i]) == "---" {
      end_idx = i
      break
    }
  }
  if end_idx < 0 {
    return (None, markdown)
  }

  let mut title = ""
  let mut page_type = ""
  let mut last_updated = ""
  let tags : Array[String] = []
  let sources : Array[String] = []
  let mut current_list_key = ""

  for i = 1; i < end_idx; i = i + 1 {
    let raw_line = lines[i]
    let trimmed = wiki_trim(raw_line)
    if trimmed.length() == 0 {
      continue
    }
    if (raw_line.has_prefix(" ") || raw_line.has_prefix("\t")) &&
      trimmed.has_prefix("- ") {
      let item = wiki_unquote(wiki_slice(trimmed, 2, trimmed.length()))
      if item.length() > 0 {
        if current_list_key == "tags" {
          tags.push(item)
        } else if current_list_key == "sources" {
          sources.push(item)
        }
      }
      continue
    }
    let colon = wiki_index_of(raw_line, ":", 0)
    if colon > 0 && !raw_line.has_prefix(" ") {
      let k = wiki_trim(wiki_slice(raw_line, 0, colon))
      let v = wiki_trim(wiki_slice(raw_line, colon + 1, raw_line.length()))
      current_list_key = k
      if k == "title" {
        title = wiki_unquote(v)
      } else if k == "type" {
        page_type = wiki_unquote(v)
      } else if k == "last_updated" {
        last_updated = wiki_unquote(v)
      } else if k == "tags" {
        for item in parse_yaml_list_inline(v) {
          tags.push(item)
        }
      } else if k == "sources" {
        for item in parse_yaml_list_inline(v) {
          sources.push(item)
        }
      }
    }
  }

  let body_buf = StringBuilder()
  for i = end_idx + 1; i < lines.length(); i = i + 1 {
    if i > end_idx + 1 {
      body_buf.write_char('\n')
    }
    body_buf.write_string(lines[i])
  }
  let meta : WikiPageMeta = { title, page_type, tags, sources, last_updated }
  (Some(meta), body_buf.to_string())
}

///|
/// Extract unique `[[Target]]`, `[[Target|Alias]]`, and `[[Target#Anchor]]` targets
/// in deterministic order of first appearance.
pub fn extract_wikilinks(markdown : String) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let mut pos = 0
  let len = markdown.length()
  while pos < len {
    let open = wiki_index_of(markdown, "[[", pos)
    if open < 0 {
      break
    }
    let close = wiki_index_of(markdown, "]]", open + 2)
    if close < 0 {
      break
    }
    let raw_inner = wiki_slice(markdown, open + 2, close)
    // Strip optional |alias or #heading
    let mut end_t = raw_inner.length()
    let bar = wiki_index_of(raw_inner, "|", 0)
    if bar >= 0 && bar < end_t {
      end_t = bar
    }
    let hash = wiki_index_of(raw_inner, "#", 0)
    if hash >= 0 && hash < end_t {
      end_t = hash
    }
    let target = wiki_trim(wiki_slice(raw_inner, 0, end_t))
    if target.length() > 0 && !target.contains("\n") && !seen.contains(target) {
      seen[target] = true
      out.push(target)
    }
    pos = close + 2
  }
  out
}

///|
fn normalize_index_section(heading : String) -> String {
  let lower = wiki_trim(heading).to_lower()
  // Strip optional count suffix like "sources (12)"
  let paren = wiki_index_of(lower, "(", 0)
  let base = if paren > 0 {
    wiki_trim(wiki_slice(lower, 0, paren))
  } else {
    lower
  }
  base
}

///|
/// Parse `llm-wiki/wiki/index.md` (emitted by `lint.py --write-index`) into typed `WikiIndexEntry` items.
pub fn parse_wiki_index(index_markdown : String) -> Array[WikiIndexEntry] {
  let entries : Array[WikiIndexEntry] = []
  let mut current_section = "overview"
  for raw_line in wiki_split_lines(index_markdown) {
    let line = wiki_trim(raw_line)
    if line.has_prefix("## ") {
      current_section = normalize_index_section(
        wiki_slice(line, 3, line.length()),
      )
      continue
    }
    if line.has_prefix("- [") {
      let close_br = wiki_index_of(line, "](", 3)
      if close_br < 0 {
        continue
      }
      let title = wiki_trim(wiki_slice(line, 3, close_br))
      let close_par = wiki_index_of(line, ")", close_br + 2)
      if close_par < 0 {
        continue
      }
      let rel_path = wiki_trim(wiki_slice(line, close_br + 2, close_par))
      let rest = wiki_trim(wiki_slice(line, close_par + 1, line.length()))
      let summary = if rest.has_prefix(":") {
        wiki_trim(wiki_slice(rest, 1, rest.length()))
      } else {
        rest
      }
      if rel_path.length() > 0 {
        entries.push({ title, rel_path, summary, section: current_section })
      }
    }
  }
  entries
}

///|
/// Parse the rolling append-only `llm-wiki/wiki/log.md` (`## [YYYY-MM-DD HH:MM] <op> | <title>`)
/// and return the last `max_entries` entries in chronological order.
pub fn parse_wiki_log_tail(
  log_markdown : String,
  max_entries : Int,
) -> Array[WikiLogEntry] {
  if max_entries <= 0 {
    return []
  }
  let all : Array[WikiLogEntry] = []
  let lines = wiki_split_lines(log_markdown)
  let mut cur : WikiLogEntry? = None

  for raw_line in lines {
    let trimmed = wiki_trim(raw_line)
    if trimmed.has_prefix("## [") {
      match cur {
        Some(e) => all.push(e)
        None => ()
      }
      cur = None
      let close_b = wiki_index_of(trimmed, "]", 4)
      let pipe = wiki_index_of(trimmed, "|", if close_b > 0 { close_b } else { 4 })
      if close_b > 4 && pipe > close_b {
        let timestamp = wiki_trim(wiki_slice(trimmed, 4, close_b))
        let op = wiki_trim(wiki_slice(trimmed, close_b + 1, pipe))
        let title = wiki_trim(wiki_slice(trimmed, pipe + 1, trimmed.length()))
        if timestamp.length() > 0 && op.length() > 0 && title.length() > 0 {
          cur = Some({ timestamp, op, title, bullets: [] })
        }
      }
    } else if trimmed.has_prefix("- ") {
      match cur {
        Some(e) => e.bullets.push(wiki_trim(wiki_slice(trimmed, 2, trimmed.length())))
        None => ()
      }
    }
  }
  match cur {
    Some(e) => all.push(e)
    None => ()
  }

  let total = all.length()
  if total <= max_entries {
    return all
  }
  let tail : Array[WikiLogEntry] = []
  for i = total - max_entries; i < total; i = i + 1 {
    tail.push(all[i])
  }
  tail
}

///|
fn is_ascii_alnum(c : Int) -> Bool {
  (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}

///|
fn tokenize_lower(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < text.length(); i = i + 1 {
    let c = text.code_unit_at(i).to_int()
    if is_ascii_alnum(c) || c == 95 || c == 45 {
      let lc = if c >= 65 && c <= 90 { c + 32 } else { c }
      buf.write_char(lc.unsafe_to_char())
    } else {
      let tok = buf.to_string()
      if tok.length() >= 2 {
        out.push(tok)
      }
      buf.reset()
    }
  }
  let tail = buf.to_string()
  if tail.length() >= 2 {
    out.push(tail)
  }
  out
}

///|
fn dedup_strings(xs : Array[String]) -> Array[String] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[String] = []
  for x in xs {
    if !seen.contains(x) {
      seen[x] = true
      out.push(x)
    }
  }
  out
}

///|
fn count_token_hits(haystack_lower : String, token : String, cap : Int) -> Int {
  let mut count = 0
  let mut pos = 0
  let tlen = token.length()
  if tlen == 0 {
    return 0
  }
  while count < cap {
    let idx = wiki_index_of(haystack_lower, token, pos)
    if idx < 0 {
      break
    }
    count = count + 1
    pos = idx + tlen
  }
  count
}

///|
fn extract_best_snippet(
  entry : WikiIndexEntry,
  body : String,
  q_tokens : Array[String],
) -> String {
  if body.length() > 0 {
    for raw_line in wiki_split_lines(body) {
      let line = wiki_trim(raw_line)
      if line.length() < 12 || line.has_prefix("#") || line.has_prefix("---") {
        continue
      }
      let low = line.to_lower()
      for tok in q_tokens {
        if low.contains(tok) {
          if line.length() <= 220 {
            return line
          }
          return wiki_slice(line, 0, 217) + "..."
        }
      }
    }
  }
  if entry.summary.length() > 0 {
    return entry.summary
  }
  entry.title
}

///|
/// Deterministic BM25-inspired token-overlap search over `wiki/index.md` entries,
/// frontmatter tags, and optional page bodies (`pages_by_rel`).
/// Pure integer scoring guarantees identical ordering across `wasm`, `native`, and `js`.
pub fn score_wiki_query(
  query : String,
  entries : Array[WikiIndexEntry],
  pages_by_rel : Map[String, String],
  max_hits? : Int = 8,
) -> Array[WikiHit] {
  let q_tokens = dedup_strings(tokenize_lower(query))
  if q_tokens.length() == 0 || entries.length() == 0 || max_hits <= 0 {
    return []
  }
  let q_lower = wiki_trim(query).to_lower()

  // Compute document frequency per query token for deterministic IDF boost
  let doc_freq : Map[String, Int] = Map([])
  for tok in q_tokens {
    doc_freq[tok] = 0
  }
  let total_docs = entries.length()
  for entry in entries {
    let body_raw = pages_by_rel.get(entry.rel_path).unwrap_or("")
    let combined = (entry.title + " " + entry.summary + " " + body_raw).to_lower()
    for tok in q_tokens {
      if combined.contains(tok) {
        doc_freq[tok] = doc_freq.get(tok).unwrap_or(0) + 1
      }
    }
  }

  let scored : Array[WikiHit] = []
  for entry in entries {
    let raw_page = pages_by_rel.get(entry.rel_path).unwrap_or("")
    let (meta_opt, body) = if raw_page.length() > 0 {
      parse_wiki_frontmatter(raw_page)
    } else {
      (None, "")
    }
    let title_low = entry.title.to_lower()
    let summary_low = entry.summary.to_lower()
    let body_low = body.to_lower()
    let tags_buf = StringBuilder()
    match meta_opt {
      Some(m) =>
        for t in m.tags {
          tags_buf.write_string(t.to_lower())
          tags_buf.write_char(' ')
        }
      None => ()
    }
    let tags_low = tags_buf.to_string()

    let mut score = 0
    if q_lower.length() >= 3 && title_low.contains(q_lower) {
      score = score + 40
    }
    if q_lower.length() >= 3 && summary_low.contains(q_lower) {
      score = score + 16
    }

    for tok in q_tokens {
      let df = doc_freq.get(tok).unwrap_or(1)
      // Deterministic IDF multiplier in [1, 3]: rarer terms score higher
      let idf = if df <= 1 {
        3
      } else if df * 3 <= total_docs {
        2
      } else {
        1
      }
      if title_low.contains(tok) {
        score = score + 12 * idf
      }
      if tags_low.contains(tok) {
        score = score + 10 * idf
      }
      if summary_low.contains(tok) {
        score = score + 6 * idf
      }
      let body_tf = count_token_hits(body_low, tok, 4)
      if body_tf > 0 {
        score = score + body_tf * 3 * idf
      }
    }

    if score > 0 {
      let snippet = extract_best_snippet(entry, body, q_tokens)
      let links = extract_wikilinks(raw_page)
      scored.push({
        rel_path: entry.rel_path,
        title: entry.title,
        score,
        snippet,
        wikilinks: links,
      })
    }
  }

  // Deterministic sort: score descending, then rel_path ascending
  scored.sort_by(fn(a, b) {
    if a.score != b.score {
      b.score - a.score
    } else {
      a.rel_path.compare(b.rel_path)
    }
  })

  if scored.length() <= max_hits {
    return scored
  }
  let out : Array[WikiHit] = []
  for i = 0; i < max_hits; i = i + 1 {
    out.push(scored[i])
  }
  out
}

///|
/// Fail-open query over the optional `llm-wiki/` compiled knowledge base.
/// Never touches or blocks the commit critical path (`commit_path_affected = false`, `source_wins = true`).
pub fn fail_open_wiki_query(
  query : String,
  state : WikiState,
  max_hits? : Int = 8,
) -> WikiContextBundle {
  match state {
    WikiAvailable(entries, pages_by_rel, sim_warnings) => {
      let hits = score_wiki_query(query, entries, pages_by_rel, max_hits~)
      let copy_sim : Array[String] = []
      for w in sim_warnings {
        copy_sim.push(w)
      }
      {
        provenance: wiki_provenance,
        status: "ok",
        reason: "fresh_and_available",
        commit_path_affected: false,
        source_wins: true,
        hits,
        sim_warnings: copy_sim,
      }
    }
    WikiUnavailable(reason) =>
      {
        provenance: wiki_provenance,
        status: "degraded",
        reason: "unavailable:" + reason,
        commit_path_affected: false,
        source_wins: true,
        hits: [],
        sim_warnings: [],
      }
    WikiStale(reason) =>
      {
        provenance: wiki_provenance,
        status: "degraded",
        reason: "stale:" + reason,
        commit_path_affected: false,
        source_wins: true,
        hits: [],
        sim_warnings: [],
      }
    WikiCorrupt(reason) =>
      {
        provenance: wiki_provenance,
        status: "degraded",
        reason: "corrupt:" + reason,
        commit_path_affected: false,
        source_wins: true,
        hits: [],
        sim_warnings: [],
      }
  }
}

///|
fn wiki_json_str_array(items : Array[String]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_char('"')
    buf.write_string(json_escape(items[i]))
    buf.write_char('"')
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Serialize a `WikiContextBundle` to compact deterministic JSON.
pub fn wiki_bundle_to_json(bundle : WikiContextBundle) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"commit_path_affected\":")
  buf.write_string(if bundle.commit_path_affected { "true" } else { "false" })
  buf.write_string(",\"hits\":[")
  for i = 0; i < bundle.hits.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let h = bundle.hits[i]
    buf.write_string("{\"rel_path\":\"")
    buf.write_string(json_escape(h.rel_path))
    buf.write_string("\",\"score\":")
    buf.write_string(h.score.to_string())
    buf.write_string(",\"snippet\":\"")
    buf.write_string(json_escape(h.snippet))
    buf.write_string("\",\"title\":\"")
    buf.write_string(json_escape(h.title))
    buf.write_string("\",\"wikilinks\":")
    buf.write_string(wiki_json_str_array(h.wikilinks))
    buf.write_char('}')
  }
  buf.write_string("],\"provenance\":\"")
  buf.write_string(json_escape(bundle.provenance))
  buf.write_string("\",\"reason\":\"")
  buf.write_string(json_escape(bundle.reason))
  buf.write_string("\",\"sim_warnings\":")
  buf.write_string(wiki_json_str_array(bundle.sim_warnings))
  buf.write_string(",\"source_wins\":")
  buf.write_string(if bundle.source_wins { "true" } else { "false" })
  buf.write_string(",\"status\":\"")
  buf.write_string(json_escape(bundle.status))
  buf.write_string("\"}")
  buf.to_string()
}
