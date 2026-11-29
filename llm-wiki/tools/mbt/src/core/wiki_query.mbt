///|
/// Pure MoonBit deterministic index-first wiki query engine and rolling log tail parser.
/// Matches `bin/selune wiki query` and `bin/selune wiki log` schemas and fail-open rules.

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
pub(all) struct WikiQueryHit {
  rel_path : String
  title : String
  section : String
  score : Int
  snippet : String
  wikilinks : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct WikiQueryResult {
  status : String
  provenance : String
  commit_path_affected : Bool
  source_wins : Bool
  query : String
  hits : Array[WikiQueryHit]
  sim_matches : Array[String]
}

///|
fn normalize_section_header(raw : String) -> String {
  let s = to_lower_ascii(trim(raw))
  // Strip trailing " (N)" count suffix if present
  if s.has_suffix(")") {
    let open = last_index_of_code(s, 40) // '('
    if open >= 0 {
      let inside = slice(s, open + 1, s.length() - 1)
      let mut all_digits = inside.length() > 0
      for i = 0; i < inside.length(); i = i + 1 {
        if !is_ascii_digit(inside.code_unit_at(i).to_int()) {
          all_digits = false
          break
        }
      }
      if all_digits {
        return trim(slice(s, 0, open))
      }
    }
  }
  s
}

///|
pub fn parse_wiki_index_entries(index_md : String) -> Array[WikiIndexEntry] {
  let out : Array[WikiIndexEntry] = []
  let mut section = "overview"
  for raw in split_lines(index_md) {
    let line = trim(raw)
    if line.has_prefix("## ") {
      section = normalize_section_header(slice(line, 3, line.length()))
      continue
    }
    if line.has_prefix("- [") {
      let close_br = index_of(line, "](", 3)
      if close_br < 0 {
        continue
      }
      let title = trim(slice(line, 3, close_br))
      let close_par = index_of(line, ")", close_br + 2)
      if close_par < 0 {
        continue
      }
      let rel_path = trim(slice(line, close_br + 2, close_par))
      let rest = trim(slice(line, close_par + 1, line.length()))
      let summary = if rest.has_prefix(":") {
        trim(slice(rest, 1, rest.length()))
      } else {
        rest
      }
      if rel_path.length() > 0 {
        out.push({ title, rel_path, summary, section })
      }
    }
  }
  out
}

///|
pub fn tokenize_query(query : String) -> Array[String] {
  let low = to_lower_ascii(query)
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let n = low.length()
  let mut i = 0
  while i < n {
    let start = i
    while i < n {
      let c = low.code_unit_at(i).to_int()
      if is_ascii_lower(c) || is_ascii_digit(c) || c == 95 || c == 45 {
        i = i + 1
      } else {
        break
      }
    }
    if i - start >= 2 {
      let tok = slice(low, start, i)
      if !seen.contains(tok) {
        seen[tok] = true
        out.push(tok)
      }
    }
    while i < n {
      let c = low.code_unit_at(i).to_int()
      if !(is_ascii_lower(c) || is_ascii_digit(c) || c == 95 || c == 45) {
        i = i + 1
      } else {
        break
      }
    }
  }
  out
}

///|
fn is_md_separator_row(line : String) -> Bool {
  if !line.has_prefix("|") || !line.has_suffix("|") || line.length() < 3 {
    return false
  }
  for i = 1; i + 1 < line.length(); i = i + 1 {
    let c = line.code_unit_at(i).to_int()
    if !(c == 32 || c == 9 || c == 45 || c == 58 || c == 124) {
      return false
    }
  }
  true
}

///|
pub fn run_wiki_query(
  query : String,
  entries : Array[WikiIndexEntry],
  pages : Map[String, String],
  sim_md : String?,
  max_hits_raw : Int,
) -> WikiQueryResult {
  let max_hits = if max_hits_raw < 1 {
    1
  } else if max_hits_raw > 20 {
    20
  } else {
    max_hits_raw
  }
  let q_tokens = tokenize_query(query)
  let q_lower = to_lower_ascii(trim(query))

  let doc_freq : Map[String, Int] = Map([])
  for tok in q_tokens {
    doc_freq[tok] = 0
  }
  for e in entries {
    let body = match pages.get(e.rel_path) {
      Some(b) => b
      None => ""
    }
    let comb = to_lower_ascii(e.title + " " + e.summary + " " + body)
    for tok in q_tokens {
      if index_of(comb, tok, 0) >= 0 {
        let prev = match doc_freq.get(tok) {
          Some(n) => n
          None => 0
        }
        doc_freq[tok] = prev + 1
      }
    }
  }

  let total_entries = if entries.length() > 0 { entries.length() } else { 1 }
  let hits : Array[WikiQueryHit] = []
  for e in entries {
    let raw = match pages.get(e.rel_path) {
      Some(b) => b
      None => ""
    }
    let t_low = to_lower_ascii(e.title)
    let s_low = to_lower_ascii(e.summary)
    let b_low = to_lower_ascii(raw)
    let mut score = 0
    if q_lower.length() >= 3 && index_of(t_low, q_lower, 0) >= 0 {
      score = score + 40
    }
    if q_lower.length() >= 3 && index_of(s_low, q_lower, 0) >= 0 {
      score = score + 16
    }
    for tok in q_tokens {
      let df = match doc_freq.get(tok) {
        Some(n) => n
        None => 1
      }
      let idf = if df <= 1 {
        3
      } else if df * 3 <= total_entries {
        2
      } else {
        1
      }
      if index_of(t_low, tok, 0) >= 0 {
        score = score + 12 * idf
      }
      if index_of(s_low, tok, 0) >= 0 {
        score = score + 6 * idf
      }
      let tf_raw = count_non_overlapping(b_low, tok)
      let tf = if tf_raw > 4 { 4 } else { tf_raw }
      score = score + tf * 3 * idf
    }
    if score > 0 {
      let mut snippet = if e.summary.length() > 0 { e.summary } else { e.title }
      for ln in split_lines(raw) {
        let t = trim(ln)
        if t.length() < 12 || t.has_prefix("#") || t.has_prefix("---") {
          continue
        }
        let low = to_lower_ascii(t)
        let mut matched = false
        for tok in q_tokens {
          if index_of(low, tok, 0) >= 0 {
            matched = true
            break
          }
        }
        if matched {
          snippet = if t.length() <= 220 { t } else { slice(t, 0, 217) + "..." }
          break
        }
      }
      let links : Array[String] = []
      let seen_links : Map[String, Bool] = Map([])
      for wl in extract_wikilinks(raw) {
        let clean = trim(wl)
        if clean.length() > 0 && !seen_links.contains(clean) {
          seen_links[clean] = true
          links.push(clean)
          if links.length() >= 12 {
            break
          }
        }
      }
      hits.push({
        rel_path: e.rel_path,
        title: e.title,
        section: e.section,
        score,
        snippet,
        wikilinks: links,
      })
    }
  }

  hits.sort_by(fn(a, b) {
    if a.score != b.score {
      b.score.compare(a.score)
    } else {
      lex_compare(a.rel_path, b.rel_path)
    }
  })
  let trimmed_hits : Array[WikiQueryHit] = []
  for i = 0; i < hits.length() && i < max_hits; i = i + 1 {
    trimmed_hits.push(hits[i])
  }

  let sim_matches : Array[String] = []
  match sim_md {
    Some(text) =>
      for raw in split_lines(text) {
        let ln = trim(raw)
        if ln.length() == 0 || ln.has_prefix("#") || is_md_separator_row(ln) {
          continue
        }
        let low = to_lower_ascii(ln)
        let mut matched = false
        for tok in q_tokens {
          if index_of(low, tok, 0) >= 0 {
            matched = true
            break
          }
        }
        if matched {
          sim_matches.push(
            if ln.length() <= 220 { ln } else { slice(ln, 0, 217) + "..." },
          )
          if sim_matches.length() >= 6 {
            break
          }
        }
      }
    None => ()
  }

  {
    status: "ok",
    provenance: "llm_wiki_compiled",
    commit_path_affected: false,
    source_wins: true,
    query: trim(query),
    hits: trimmed_hits,
    sim_matches,
  }
}

///|
pub fn unavailable_query_result(query : String) -> WikiQueryResult {
  {
    status: "unavailable",
    provenance: "llm_wiki_compiled",
    commit_path_affected: false,
    source_wins: true,
    query: trim(query),
    hits: [],
    sim_matches: [],
  }
}

///|
pub fn WikiQueryResult::to_json(self : WikiQueryResult) -> Json {
  let hit_arr : Array[Json] = []
  for h in self.hits {
    let m : Map[String, Json] = Map([])
    m["rel_path"] = Json::string(h.rel_path)
    m["title"] = Json::string(h.title)
    m["section"] = Json::string(h.section)
    m["score"] = Json::number(h.score.to_double())
    m["snippet"] = Json::string(h.snippet)
    m["wikilinks"] = json_str_array(h.wikilinks)
    hit_arr.push(Json::object(m))
  }
  let obj : Map[String, Json] = Map([])
  obj["status"] = Json::string(self.status)
  obj["provenance"] = Json::string(self.provenance)
  obj["commit_path_affected"] = Json::boolean(self.commit_path_affected)
  obj["source_wins"] = Json::boolean(self.source_wins)
  obj["query"] = Json::string(self.query)
  obj["returned_hits"] = Json::number(self.hits.length().to_double())
  obj["hits"] = Json::array(hit_arr)
  obj["sim_matches"] = json_str_array(self.sim_matches)
  Json::object(obj)
}

///|
pub fn WikiQueryResult::format_text(self : WikiQueryResult) -> String {
  if self.status == "unavailable" {
    return "llm-wiki/wiki/index.md not found (fail-open)."
  }
  let lines : Array[String] = [
    "Wiki query: '" +
    self.query +
    "' (" +
    self.hits.length().to_string() +
    " hits, provenance=" +
    self.provenance +
    ", source_wins=true)",
  ]
  for h in self.hits {
    lines.push(
      "  [" +
      pad_left(h.score.to_string(), 3) +
      "] " +
      h.title +
      " (" +
      h.rel_path +
      ")",
    )
    lines.push("        " + h.snippet)
    if h.wikilinks.length() > 0 {
      let cites : Array[String] = []
      for i = 0; i < h.wikilinks.length() && i < 5; i = i + 1 {
        cites.push("[[" + h.wikilinks[i] + "]]")
      }
      lines.push("        links: " + join_strings(cites, ", "))
    }
  }
  if self.sim_matches.length() > 0 {
    lines.push("SIM matches:")
    for sm in self.sim_matches {
      lines.push("  - " + sm)
    }
  }
  join_strings(lines, "\n")
}

///|
/// Extract the last `count` rolling log blocks from `wiki/log.md`.
pub fn extract_log_tail_blocks(log_md : String, count_raw : Int) -> Array[String] {
  let count = if count_raw < 1 { 1 } else { count_raw }
  let lines = split_lines(log_md)
  let starts : Array[Int] = []
  for i = 0; i < lines.length(); i = i + 1 {
    if lines[i].has_prefix("## [") {
      starts.push(i)
    }
  }
  let total = starts.length()
  let take = if count < total { count } else { total }
  let first_idx = total - take
  let blocks : Array[String] = []
  for j = first_idx; j < total; j = j + 1 {
    let st = starts[j]
    let en = if j + 1 < total { starts[j + 1] } else { lines.length() }
    let seg : Array[String] = []
    for k = st; k < en; k = k + 1 {
      seg.push(lines[k])
    }
    blocks.push(trim_end(join_strings(seg, "\n")))
  }
  blocks
}
