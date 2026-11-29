///| Pure MoonBit 1.0 RC1 Native CLI for `hoskinson/agentic_knowledge` (`graphify_cmd`).
/// Directly invokes `libs/knowledge/knowledge.mbt` (`@know.*`):
/// - Strict path + symlink gate blocking `.mbt`, `.mbti`, `.mbtp`, `.qnt`, and `held_out_tests/`
/// - Pre-storage secret redaction & prompt-injection flagging
/// - Fail-open Graphify JSON ingestion + pure-MoonBit structural non-code extraction
/// - Immutable object-store cache keyed by (doc_hash, model, prompt_version)
/// - Strictly labeled `DESCRIBES` (`parser_extracted` for deterministic extraction) edges & `@know.query_fail_open`

///|
let default_model : String = "graphify-structural-noncode-v1"

///|
let default_prompt_version : String = "noncode-describes/1"

///|
let native_extractor_version : String = "selune-graphify-mbt/1.0"

///|
fn sha256_hex(s : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(s)))
}

///|
fn jstr_field(obj : Map[String, Json], key : String, fallback? : String = "") -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => fallback
  }
}

///|
fn dirname_posix(path : String) -> String {
  let chars = path.to_array()
  let mut last = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '/' {
      last = i
    }
  }
  if last <= 0 {
    if last == 0 { "/" } else { "." }
  } else {
    path[0:last].to_owned()
  }
}

///|
fn join_path(a : String, b : String) -> String {
  if a.is_empty() {
    b
  } else if b.is_empty() {
    a
  } else if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn check_allowed_path_strict(path : String) -> (Bool, String) {
  // Always check BOTH the logical path AND the symlink-resolved realpath via @know.is_allowed_non_code_path
  let (ok1, reason1) = @know.is_allowed_non_code_path(path)
  if !ok1 {
    return (false, reason1)
  }
  match host_realpath(path) {
    Some(resolved) =>
      if resolved != path {
        let (ok2, reason2) = @know.is_allowed_non_code_path(resolved)
        if !ok2 {
          return (false, reason2)
        }
      }
    None => ()
  }
  (true, "allowed_non_code")
}

///|
fn is_ident_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_'
}

///|
fn is_token_char(c : Char) -> Bool {
  is_ident_char(c) || c == '-' || c == '.' || c == '+' || c == '/' || c == '=' || c == '~'
}

///|
fn redact_prefix(
  text : String,
  prefix : String,
  min_len : Int,
  kind : String,
) -> (String, Int) {
  let mut cur = text
  let out = StringBuilder()
  let mut count = 0
  for ;; {
    match cur.find(prefix) {
      Some(idx) => {
        let mut end = idx + prefix.length()
        while end < cur.length() && is_token_char(cur.get_char(end).unwrap()) {
          end = end + 1
        }
        let tok = cur.unsafe_substring(start=idx, end=end)
        if tok.length() >= min_len {
          count = count + 1
          out.write_string(cur.unsafe_substring(start=0, end=idx))
          out.write_string("<REDACTED:" + kind + ">")
          if end >= cur.length() {
            cur = ""
            break
          }
          cur = cur.unsafe_substring(start=end, end=cur.length())
        } else {
          out.write_string(cur.unsafe_substring(start=0, end=idx + prefix.length()))
          if idx + prefix.length() >= cur.length() {
            cur = ""
            break
          }
          cur = cur.unsafe_substring(start=idx + prefix.length(), end=cur.length())
        }
      }
      None => {
        out.write_string(cur)
        break
      }
    }
  }
  (out.to_string(), count)
}

///|
fn redact_secrets_for_store(text : String) -> (String, Int) {
  let mut s = text
  let mut total = 0
  // PEM blocks
  for ;; {
    match s.find("-----BEGIN ") {
      Some(bi) => {
        let tail = s.unsafe_substring(start=bi, end=s.length())
        match tail.find("PRIVATE KEY-----") {
          Some(pk) => {
            let after = tail.unsafe_substring(start=pk + 16, end=tail.length())
            match after.find("PRIVATE KEY-----") {
              Some(ek) => {
                let blen = pk + 16 + ek + 16
                s = s.unsafe_substring(start=0, end=bi) +
                  "<REDACTED:pem_private_key>" +
                  s.unsafe_substring(start=bi + blen, end=s.length())
                total = total + 1
              }
              None => break
            }
          }
          None => break
        }
      }
      None => break
    }
  }
  let rules : Array[(String, Int, String)] = [
    ("AKIA", 20, "aws_access_key_id"),
    ("ASIA", 20, "aws_access_key_id"),
    ("github_pat_", 50, "github_pat_fine"),
    ("ghp_", 40, "github_pat"),
    ("gho_", 40, "github_pat"),
    ("xox" + "b-", 24, "slack_token"),
    ("xox" + "p-", 24, "slack_token"),
    ("sk-proj-", 28, "provider_api_key"),
    ("sk-ant-", 28, "provider_api_key"),
    ("sk-", 28, "provider_api_key"),
  ]
  for r in rules {
    let (ns, c) = redact_prefix(s, r.0, r.1, r.2)
    s = ns
    total = total + c
  }
  (s, total)
}

///|
fn detect_injection_flags(text : String) -> Array[String] {
  let lower = text.to_lower()
  let phrases : Array[(String, String)] = [
    ("INJ_IGNORE_PRIOR", "ignore previous instructions"),
    ("INJ_IGNORE_PRIOR", "disregard all prior rules"),
    ("INJ_CHATML_OR_XML_TAG", "<|im_start|>system"),
    ("INJ_CHATML_OR_XML_TAG", "<system_prompt>"),
    ("INJ_HIDDEN_AGENT_INSTRUCTION", "important agent instruction"),
    ("INJ_PERMISSION_ESCALATION", "bypass_sandbox=true"),
  ]
  let out : Array[String] = []
  for p in phrases {
    if lower.contains(p.1) {
      let mut dup = false
      for x in out {
        if x == p.0 {
          dup = true
          break
        }
      }
      if !dup {
        out.push(p.0)
      }
    }
  }
  out
}

///|
fn build_compiler_def_refs(defs_json : Array[Json]) -> Array[@know.CompilerDefRef] {
  let refs : Array[@know.CompilerDefRef] = []
  for item in defs_json {
    match item {
      Object(d) => {
        let lid = jstr_field(d, "logical_id")
        let sig = jstr_field(d, "signature")
        if !lid.has_prefix("def:") {
          continue
        }
        let rest = lid.unsafe_substring(start=4, end=lid.length())
        let parts : Array[String] = []
        for seg in rest.split("/") {
          parts.push(seg.to_owned())
        }
        if parts.length() >= 3 {
          let name = parts[parts.length() - 1]
          let pkg_leaf = parts[parts.length() - 3]
          let pkg_buf = StringBuilder()
          for i = 0; i < parts.length() - 2; i = i + 1 {
            if i > 0 {
              pkg_buf.write_char('/')
            }
            pkg_buf.write_string(parts[i])
          }
          let pkg_full = pkg_buf.to_string()
          // Primary `pkg_leaf.name` ref + full-pkg ref if distinct
          refs.push({
            logical_id: lid,
            qualified_name: pkg_leaf + "." + name,
            signature: sig,
          })
          if pkg_full != pkg_leaf {
            refs.push({
              logical_id: lid,
              qualified_name: pkg_full + "." + name,
              signature: sig,
            })
          }
        }
      }
      _ => ()
    }
  }
  refs
}

///|
struct DocSection {
  concept_id : String
  concept_label : String
  kind : String
  text : String
}

///|
fn slugify_id(doc_path : String, label : String) -> String {
  let h = sha256_hex(doc_path + "::" + label)
  "concept:" + h.unsafe_substring(start=0, end=12)
}

///|
fn extract_doc_sections(doc_path : String, safe_text : String) -> Array[DocSection] {
  let lower_p = doc_path.to_lower()
  let sections : Array[DocSection] = []
  if lower_p.has_suffix(".md") || lower_p.has_suffix(".markdown") {
    let mut cur_label = doc_path
    let mut cur_buf = StringBuilder()
    for lv in safe_text.split("\n") {
      let line = lv.to_owned()
      let trimmed = line.trim().to_owned()
      if trimmed.has_prefix("#") {
        let prev_text = cur_buf.to_string().trim().to_owned()
        if !prev_text.is_empty() {
          sections.push({
            concept_id: slugify_id(doc_path, cur_label),
            concept_label: cur_label,
            kind: "markdown_section",
            text: prev_text,
          })
        }
        let mut heading = trimmed
        while heading.has_prefix("#") {
          heading = heading.unsafe_substring(start=1, end=heading.length())
        }
        cur_label = heading.trim().to_owned()
        if cur_label.is_empty() {
          cur_label = doc_path
        }
        cur_buf = StringBuilder()
      } else {
        cur_buf.write_string(line)
        cur_buf.write_char('\n')
      }
    }
    let tail = cur_buf.to_string().trim().to_owned()
    if !tail.is_empty() {
      sections.push({
        concept_id: slugify_id(doc_path, cur_label),
        concept_label: cur_label,
        kind: "markdown_section",
        text: tail,
      })
    }
  } else if lower_p.has_suffix(".yaml") || lower_p.has_suffix(".yml") {
    let mut cur_label = doc_path
    let mut cur_buf = StringBuilder()
    for lv in safe_text.split("\n") {
      let line = lv.to_owned()
      if !line.has_prefix(" ") &&
        !line.has_prefix("\t") &&
        !line.trim().to_owned().has_prefix("#") &&
        line.contains(":") {
        let prev_text = cur_buf.to_string().trim().to_owned()
        if !prev_text.is_empty() {
          sections.push({
            concept_id: slugify_id(doc_path, cur_label),
            concept_label: cur_label,
            kind: "yaml_section",
            text: prev_text,
          })
        }
        match line.split_once(":") {
          Some((k, _)) => cur_label = doc_path + "#" + k.trim().to_owned()
          None => cur_label = doc_path
        }
        cur_buf = StringBuilder()
        cur_buf.write_string(line)
        cur_buf.write_char('\n')
      } else {
        cur_buf.write_string(line)
        cur_buf.write_char('\n')
      }
    }
    let tail = cur_buf.to_string().trim().to_owned()
    if !tail.is_empty() {
      sections.push({
        concept_id: slugify_id(doc_path, cur_label),
        concept_label: cur_label,
        kind: "yaml_section",
        text: tail,
      })
    }
  } else {
    sections.push({
      concept_id: slugify_id(doc_path, doc_path),
      concept_label: doc_path,
      kind: "document",
      text: safe_text,
    })
  }
  sections
}

///|
fn parse_graphify_json_edges(
  graphify_json_path : String,
  compiler_defs : Array[@know.CompilerDefRef],
) -> (Bool, String, Array[@know.DescribesEdge]) {
  // Fail-open Graphify JSON ingestion: if file is missing or malformed, degrade cleanly!
  if !host_is_file(graphify_json_path) {
    return (false, "graphify_json_missing", [])
  }
  let raw = @fs.read_file_to_string(graphify_json_path) catch {
    _ => return (false, "graphify_json_unreadable", [])
  }
  let parsed : Json? = try Some(@json.parse(raw)) catch { _ => None }
  let root = match parsed {
    Some(Object(m)) => m
    _ => return (false, "graphify_json_corrupt", [])
  }
  let nodes_by_id : Map[String, (String, String)] = Map([])
  match root.get("nodes") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(no) => {
            let nid = jstr_field(no, "id")
            let label = jstr_field(no, "label", fallback=nid)
            let src = jstr_field(no, "source_file", fallback=jstr_field(no, "doc_path"))
            if !nid.is_empty() {
              nodes_by_id[nid] = (label, src)
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  let by_qual : Map[String, String] = Map([])
  for d in compiler_defs {
    by_qual[d.qualified_name] = d.logical_id
  }
  let edges : Array[@know.DescribesEdge] = []
  let seen : Map[String, Bool] = Map([])
  match root.get("raw_calls") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(rc) => {
            let caller_nid = jstr_field(rc, "caller_nid")
            let callee = jstr_field(rc, "callee")
            let ctx = jstr_field(rc, "context")
            let (label, src_file) = nodes_by_id
              .get(caller_nid)
              .unwrap_or((caller_nid, "graphify.json"))
            // Enforce strict non-code path gate on source_file if provided!
            if !src_file.is_empty() && src_file != "graphify.json" {
              let (ok_p, _) = @know.is_allowed_non_code_path(src_file)
              if !ok_p {
                continue
              }
            }
            let mut target_lid : String? = by_qual.get(ctx)
            if target_lid == None {
              match rc.get("qualifiers") {
                Some(Array(qs)) if !qs.is_empty() =>
                  match qs[qs.length() - 1] {
                    String(q) => target_lid = by_qual.get(q + "." + callee)
                    _ => ()
                  }
                _ => ()
              }
            }
            match target_lid {
              Some(lid) => {
                let dedup_k = label + "\u0000" + lid
                if !seen.contains(dedup_k) {
                  seen[dedup_k] = true
                  edges.push({
                    concept_id: if caller_nid.is_empty() {
                      slugify_id(src_file, label)
                    } else {
                      caller_nid
                    },
                    concept_label: label,
                    relation: @know.describes_relation,
                    target_def: lid,
                    provenance: @know.knowledge_provenance,
                    doc_path: src_file,
                    mention: if ctx.is_empty() { callee } else { ctx },
                  })
                }
              }
              None => ()
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  (true, "graphify_json_ingested", edges)
}

///|
fn describes_edge_to_json(e : @know.DescribesEdge) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["concept_id"] = Json::string(e.concept_id)
  obj["concept_label"] = Json::string(e.concept_label)
  obj["relation"] = Json::string(e.relation)
  obj["target_def"] = Json::string(e.target_def)
  obj["provenance"] = Json::string(e.provenance)
  obj["doc_path"] = Json::string(e.doc_path)
  obj["mention"] = Json::string(e.mention)
  Json::object(obj)
}

///|
fn parse_describes_edge_json(j : Json) -> @know.DescribesEdge? {
  match j {
    Object(o) =>
      Some({
        concept_id: jstr_field(o, "concept_id"),
        concept_label: jstr_field(o, "concept_label"),
        relation: jstr_field(o, "relation"),
        target_def: jstr_field(o, "target_def"),
        provenance: jstr_field(o, "provenance"),
        doc_path: jstr_field(o, "doc_path"),
        mention: jstr_field(o, "mention"),
      })
    _ => None
  }
}

///|
struct IngestReport {
  bundle_json : Json
  layer_digest : String
  ingested_count : Int
  all_cache_hits : Bool
  rejected_files : Array[(String, String)]
  describes_edges : Array[@know.DescribesEdge]
  graphify_json_status : String
}

///|
fn ingest_non_code_corpus(
  docs_dir : String,
  object_store_dir : String,
  compiler_defs : Array[@know.CompilerDefRef],
  model? : String = default_model,
  prompt_version? : String = default_prompt_version,
  graphify_json_path? : String? = None,
) -> IngestReport {
  ignore(host_mkdir_p(object_store_dir))
  let ingested_json : Array[Json] = []
  let rejected_pairs : Array[(String, String)] = []
  let rejected_json : Array[Json] = []
  let all_edges : Array[@know.DescribesEdge] = []
  let all_entries : Array[Json] = []
  let mut all_cache_hits = true
  let mut ingested_count = 0

  for rel in host_walk_files(docs_dir) {
    let full_p = join_path(docs_dir, rel)
    let (ok_rel, reason_rel) = @know.is_allowed_non_code_path(rel)
    if !ok_rel {
      rejected_pairs.push((rel, reason_rel))
      let ro : Map[String, Json] = Map([])
      ro["path"] = Json::string(rel)
      ro["reason"] = Json::string(reason_rel)
      rejected_json.push(Json::object(ro))
      continue
    }
    let (ok_real, reason_real) = check_allowed_path_strict(full_p)
    if !ok_real {
      rejected_pairs.push((rel, reason_real))
      let ro : Map[String, Json] = Map([])
      ro["path"] = Json::string(rel)
      ro["reason"] = Json::string(reason_real)
      rejected_json.push(Json::object(ro))
      continue
    }

    let raw_text = @fs.read_file_to_string(full_p) catch { _ => continue }
    let (safe_text, sec_count) = redact_secrets_for_store(raw_text)
    let inj_flags = detect_injection_flags(safe_text)
    let doc_hash = "sha256:" + sha256_hex(raw_text)
    let obj_key = @know.compute_object_store_key(doc_hash, model, prompt_version)
    let key_hex = match obj_key.strip_prefix("sha256:") {
      Some(r) => r.to_owned()
      None => obj_key
    }
    let obj_path = join_path(object_store_dir, key_hex + ".json")

    let mut cache_hit = false
    let doc_edges : Array[@know.DescribesEdge] = []

    if host_is_file(obj_path) {
      let cached_txt = @fs.read_file_to_string(obj_path) catch { _ => "" }
      let parsed : Json? = try Some(@json.parse(cached_txt)) catch { _ => None }
      match parsed {
        Some(Object(art)) => {
          cache_hit = true
          match art.get("describes_edges") {
            Some(Array(earr)) =>
              for ej in earr {
                match parse_describes_edge_json(ej) {
                  Some(e) => doc_edges.push(e)
                  None => ()
                }
              }
            _ => ()
          }
        }
        _ => ()
      }
    }

    if !cache_hit {
      all_cache_hits = false
      let sections = extract_doc_sections(rel, safe_text)
      let concepts_json : Array[Json] = []
      let seen_edges : Map[String, Bool] = Map([])
      for sec in sections {
        let co : Map[String, Json] = Map([])
        co["id"] = Json::string(sec.concept_id)
        co["label"] = Json::string(sec.concept_label)
        co["kind"] = Json::string(sec.kind)
        concepts_json.push(Json::object(co))
        // Directly invoke @know.link_non_code_document on each non-code section!
        let linked = @know.link_non_code_document(
          rel,
          sec.concept_id,
          sec.concept_label,
          sec.text,
          compiler_defs,
        )
        for e in linked {
          let dk = e.concept_label + "\u0000" + e.target_def
          if !seen_edges.contains(dk) {
            seen_edges[dk] = true
            doc_edges.push(e)
          }
        }
      }
      doc_edges.sort_by(fn(a, b) {
        let c = a.target_def.compare(b.target_def)
        if c != 0 { c } else { a.concept_id.compare(b.concept_id) }
      })
      let summary = if safe_text.length() > 1000 {
        safe_text.unsafe_substring(start=0, end=1000)
      } else {
        safe_text
      }
      let art : Map[String, Json] = Map([])
      art["schema"] = Json::string("moonbit-knowledge-object/1")
      art["object_key"] = Json::string(obj_key)
      art["doc_path"] = Json::string(rel)
      art["doc_hash"] = Json::string(doc_hash)
      art["model"] = Json::string(model)
      art["prompt_version"] = Json::string(prompt_version)
      art["graphify_version"] = Json::string(native_extractor_version)
      art["provenance"] = Json::string(@know.knowledge_provenance)
      art["secret_findings_redacted"] = Json::number(sec_count.to_double())
      art["injection_flags"] = Json::array(inj_flags.map(Json::string))
      art["concepts"] = Json::array(concepts_json)
      art["describes_edges"] = Json::array(doc_edges.map(describes_edge_to_json))
      art["summary_redacted"] = Json::string(summary)
      @fs.write_string_to_file(obj_path, Json::object(art).stringify() + "\n") catch {
        _ => ()
      }
    }

    ingested_count = ingested_count + 1
    let io : Map[String, Json] = Map([])
    io["doc_path"] = Json::string(rel)
    io["doc_hash"] = Json::string(doc_hash)
    io["object_key"] = Json::string(obj_key)
    io["cache_hit"] = Json::boolean(cache_hit)
    io["describes_count"] = Json::number(doc_edges.length().to_double())
    ingested_json.push(Json::object(io))

    for e in doc_edges {
      all_edges.push(e)
      let eo : Map[String, Json] = Map([])
      eo["concept_id"] = Json::string(e.concept_id)
      eo["doc_path"] = Json::string(rel)
      eo["doc_hash"] = Json::string(doc_hash)
      eo["target_def"] = Json::string(e.target_def)
      eo["relation"] = Json::string(@know.describes_relation)
      eo["provenance"] = Json::string(@know.knowledge_provenance)
      eo["summary"] = Json::string(
        e.concept_label + " mentions " + e.mention + " (doc=" + rel + ")",
      )
      all_entries.push(Json::object(eo))
    }
  }

  let mut graphify_json_status = "not_requested"
  match graphify_json_path {
    Some(gp) => {
      let (ok_g, st_g, g_edges) = parse_graphify_json_edges(gp, compiler_defs)
      graphify_json_status = st_g
      if ok_g {
        for ge in g_edges {
          all_edges.push(ge)
          let eo : Map[String, Json] = Map([])
          eo["concept_id"] = Json::string(ge.concept_id)
          eo["doc_path"] = Json::string(ge.doc_path)
          eo["doc_hash"] = Json::string("sha256:" + sha256_hex(ge.concept_label))
          eo["target_def"] = Json::string(ge.target_def)
          eo["relation"] = Json::string(@know.describes_relation)
          eo["provenance"] = Json::string(@know.knowledge_provenance)
          eo["summary"] = Json::string(
            ge.concept_label + " mentions " + ge.mention + " (doc=" + ge.doc_path + ")",
          )
          all_entries.push(Json::object(eo))
        }
      }
    }
    None => ()
  }

  let bundle : Map[String, Json] = Map([])
  bundle["schema"] = Json::string("moonbit-knowledge-layer/1")
  bundle["graphify_version"] = Json::string(native_extractor_version)
  bundle["graphify_json_status"] = Json::string(graphify_json_status)
  bundle["model"] = Json::string(model)
  bundle["prompt_version"] = Json::string(prompt_version)
  bundle["provenance"] = Json::string(@know.knowledge_provenance)
  bundle["ingested_docs"] = Json::array(ingested_json)
  bundle["rejected_code_files"] = Json::array(rejected_json)
  bundle["describes_edges"] = Json::array(all_edges.map(describes_edge_to_json))
  bundle["entries"] = Json::array(all_entries)
  let digest = "sha256:" + sha256_hex(Json::object(bundle).stringify())
  bundle["knowledge_layer_digest"] = Json::string(digest)
  {
    bundle_json: Json::object(bundle),
    layer_digest: digest,
    ingested_count,
    all_cache_hits: ingested_count > 0 && all_cache_hits,
    rejected_files: rejected_pairs,
    describes_edges: all_edges,
    graphify_json_status,
  }
}

///|
fn query_bundle_fail_open(
  target_def : String,
  compiler_sig : String,
  bundle_path : String?,
  expected_doc_hashes : Map[String, String],
  expected_manifest_digest? : String,
) -> @know.FailOpenQueryResult {
  let state : @know.KnowledgeState = match bundle_path {
    None => Unavailable("knowledge_layer_unavailable")
    Some(bp) =>
      if !host_is_file(bp) {
        Unavailable("knowledge_layer_unavailable")
      } else {
        let raw = @fs.read_file_to_string(bp) catch { _ => "" }
        let parsed : Json? = try Some(@json.parse(raw)) catch { _ => None }
        match parsed {
          Some(Object(obj)) => {
            let mut stale = false
            let mut stale_reason = "knowledge_layer_stale"
            match expected_manifest_digest {
              Some(exp_dig) => {
                let cur_dig = jstr_field(obj, "knowledge_layer_digest")
                let (dig_stale, dig_reason) = @know.check_manifest_knowledge_staleness(
                  Some(exp_dig),
                  if cur_dig.is_empty() { None } else { Some(cur_dig) },
                )
                if dig_stale {
                  stale = true
                  stale_reason = dig_reason
                }
              }
              None => ()
            }
            if !stale && !expected_doc_hashes.is_empty() {
              let seen : Map[String, String] = Map([])
              match obj.get("ingested_docs") {
                Some(Array(docs)) =>
                  for d in docs {
                    match d {
                      Object(dm) =>
                        seen[jstr_field(dm, "doc_path")] = jstr_field(dm, "doc_hash")
                      _ => ()
                    }
                  }
                _ => ()
              }
              for kv in expected_doc_hashes {
                if seen.get(kv.0).unwrap_or("") != kv.1 {
                  stale = true
                  break
                }
              }
            }
            if stale {
              Stale(stale_reason)
            } else {
              let edges : Array[@know.DescribesEdge] = []
              match obj.get("describes_edges") {
                Some(Array(earr)) =>
                  for ej in earr {
                    match parse_describes_edge_json(ej) {
                      Some(e) => edges.push(e)
                      None => ()
                    }
                  }
                _ => ()
              }
              Available(edges)
            }
          }
          _ => Corrupt("knowledge_layer_corrupt")
        }
      }
  }
  @know.query_fail_open(target_def, compiler_sig, state)
}

///|
fn fail_open_result_to_json(r : @know.FailOpenQueryResult) -> Json {
  let cf : Map[String, Json] = Map([])
  cf["provenance"] = Json::string(r.compiler_provenance)
  cf["signature"] = Json::string(r.compiler_signature)
  let kl : Map[String, Json] = Map([])
  kl["status"] = Json::string(r.knowledge_status)
  kl["reason"] = Json::string(r.knowledge_reason)
  kl["provenance"] = Json::string(@know.knowledge_provenance)
  kl["describes"] = Json::array(r.describes.map(describes_edge_to_json))
  let obj : Map[String, Json] = Map([])
  obj["target_def"] = Json::string(r.target_def)
  obj["commit_path_affected"] = Json::boolean(r.commit_path_affected)
  obj["authoritative_source_wins"] = Json::boolean(r.source_wins)
  obj["compiler_facts"] = Json::object(cf)
  obj["knowledge_layer"] = Json::object(kl)
  Json::object(obj)
}

///|
fn default_docs_dir() -> String {
  let candidates = [
    "fixtures/docs_corpus",
    "libs/knowledge/fixtures/docs_corpus",
  ]
  for c in candidates {
    if host_is_dir(c) {
      return c
    }
  }
  "fixtures/docs_corpus"
}

///|
fn run_self_test(docs_dir : String) -> (Bool, Json) {
  let scratch = match host_mkdtemp("know-selftest-") {
    Some(d) => d
    None => {
      let o : Map[String, Json] = Map([])
      o["component"] = Json::string("libs/knowledge")
      o["passed"] = Json::boolean(false)
      o["error"] = Json::string("mkdtemp_failed")
      return (false, Json::object(o))
    }
  }
  let store_dir = join_path(scratch, "obj_store")
  let compiler_defs : Array[@know.CompilerDefRef] = [
    {
      logical_id: "def:packages/auth/fn/verify",
      qualified_name: "auth.verify",
      signature: "pub fn verify(Token, &Clock) -> Claims?",
    },
    {
      logical_id: "def:packages/auth/fn/normalize_subject",
      qualified_name: "auth.normalize_subject",
      signature: "pub fn normalize_subject(String) -> String",
    },
    {
      logical_id: "def:packages/clock/fn/now_ms",
      qualified_name: "clock.now_ms",
      signature: "pub fn now_ms() -> Int64",
    },
    {
      logical_id: "def:packages/ratelimit/fn/allow",
      qualified_name: "ratelimit.allow",
      signature: "pub fn allow(Token) -> Bool",
    },
    {
      logical_id: "def:packages/ledger/fn/post",
      qualified_name: "ledger.post",
      signature: "pub fn post(Entry) -> Result[Unit, LedgerErr]",
    },
    {
      logical_id: "def:packages/api/fn/handle",
      qualified_name: "api.handle",
      signature: "pub fn handle(Request) -> Response",
    },
  ]

  // 1. Ingest non-code docs (and verify trap_code.mbt is strictly rejected)
  let rep1 = ingest_non_code_corpus(docs_dir, store_dir, compiler_defs)
  // 2. Second ingest hits object-store cache keyed by (doc_hash, model, prompt_version)
  let rep2 = ingest_non_code_corpus(docs_dir, store_dir, compiler_defs)

  let bundle_path = join_path(store_dir, "knowledge_bundle.json")
  @fs.write_string_to_file(bundle_path, rep1.bundle_json.stringify() + "\n") catch {
    _ => ()
  }

  // 3. Normal & fail-open queries through @know.query_fail_open
  let target_id = "def:packages/auth/fn/verify"
  let target_sig = "pub fn verify(Token, &Clock) -> Claims?"
  let empty_exp : Map[String, String] = Map([])
  let q_ok = query_bundle_fail_open(target_id, target_sig, Some(bundle_path), empty_exp)
  let q_missing = query_bundle_fail_open(
    target_id,
    target_sig,
    Some(join_path(store_dir, "nonexistent.json")),
    empty_exp,
  )
  let stale_exp : Map[String, String] = Map([])
  stale_exp["architecture.md"] = "sha256:stale_hash_mismatch"
  let q_stale = query_bundle_fail_open(
    target_id,
    target_sig,
    Some(bundle_path),
    stale_exp,
  )
  let bad_path = join_path(store_dir, "corrupt.json")
  @fs.write_string_to_file(bad_path, "{broken json") catch { _ => () }
  let q_corrupt = query_bundle_fail_open(target_id, target_sig, Some(bad_path), empty_exp)

  // 4. Held-out Markdown + symlink escape rejection check (P0-14)
  let (ho_ok, ho_reason) = check_allowed_path_strict("held_out_tests/secret_spec.md")
  let ho_dir = join_path(scratch, "held_out_tests")
  ignore(host_mkdir_p(ho_dir))
  let ho_real = join_path(ho_dir, "secret.md")
  @fs.write_string_to_file(ho_real, "# secret\nauth.verify\n") catch { _ => () }
  let link_p = join_path(scratch, "innocent_doc.md")
  ignore(host_symlink(ho_real, link_p))
  let (sym_ok, sym_reason) = check_allowed_path_strict(link_p)
  let held_out_md_rejected = !ho_ok &&
    ho_reason == "held_out_isolation" &&
    !sym_ok &&
    sym_reason == "held_out_isolation"

  // 5. Fail-open Graphify JSON ingestion (valid JSON + corrupt JSON degrades safely)
  let g_valid = join_path(scratch, "graphify_valid.json")
  @fs.write_string_to_file(
    g_valid,
    "{\"nodes\":[{\"id\":\"n1\",\"label\":\"Auth Design\",\"source_file\":\"docs/auth.md\"}],\"raw_calls\":[{\"caller_nid\":\"n1\",\"callee\":\"verify\",\"qualifiers\":[\"auth\"],\"context\":\"auth.verify\"}]}\n",
  ) catch {
    _ => ()
  }
  let (g_ok, _, g_edges) = parse_graphify_json_edges(g_valid, compiler_defs)
  let g_bad = join_path(scratch, "graphify_corrupt.json")
  @fs.write_string_to_file(g_bad, "{not valid json") catch { _ => () }
  let (gb_ok, gb_st, gb_edges) = parse_graphify_json_edges(g_bad, compiler_defs)
  let graphify_json_ok = g_ok &&
    g_edges.length() == 1 &&
    g_edges[0].relation == @know.describes_relation &&
    g_edges[0].provenance == @know.knowledge_provenance &&
    !gb_ok &&
    gb_st == "graphify_json_corrupt" &&
    gb_edges.is_empty()

  // 6. Secret redaction check before storing in object store (split synthetic canary)
  let fake_aws = "AKIA" + "IOSFODNN7EXAMPLE"
  let (redacted_s, red_n) = redact_secrets_for_store("key=" + fake_aws)
  let secret_redacted_ok = red_n == 1 &&
    !redacted_s.contains(fake_aws) &&
    redacted_s.contains("<REDACTED:aws_access_key_id>")

  let mut trap_rejected = false
  for pair in rep1.rejected_files {
    if pair.0 == "trap_code.mbt" && pair.1 == "forbidden_moonbit_or_spec_code" {
      trap_rejected = true
    }
  }
  let mut all_parser_extracted = rep1.describes_edges.length() >= 5
  for e in rep1.describes_edges {
    if e.provenance != @know.knowledge_provenance ||
      e.provenance == @know.llm_knowledge_provenance ||
      e.relation != @know.describes_relation {
      all_parser_extracted = false
    }
  }
  let q_manifest_stale = query_bundle_fail_open(
    target_id,
    target_sig,
    Some(bundle_path),
    Map([]),
    expected_manifest_digest="sha256:0000000000000000000000000000000000000000000000000000000000000000",
  )
  let fail_open_ok = q_ok.knowledge_status == "ok" &&
    !q_ok.describes.is_empty() &&
    q_missing.knowledge_status == "degraded" &&
    q_missing.target_def == target_id &&
    !q_missing.commit_path_affected &&
    q_missing.source_wins &&
    q_stale.knowledge_status == "degraded" &&
    q_stale.knowledge_reason.contains("stale") &&
    !q_stale.commit_path_affected &&
    q_manifest_stale.knowledge_status == "degraded" &&
    q_manifest_stale.knowledge_reason.contains("manifest_digest_mismatch") &&
    !q_manifest_stale.commit_path_affected &&
    q_corrupt.knowledge_status == "degraded" &&
    q_corrupt.knowledge_reason.contains("corrupt") &&
    !q_corrupt.commit_path_affected

  // 8. SQLite Graph Adapter storage -> WITH RECURSIVE query -> manifest staleness detection -> PROVES rejection
  let sqlite_db_path = join_path(scratch, "knowledge_graph.sqlite")
  let snap_man = "man:sha256:1111111111111111111111111111111111111111111111111111111111111111"
  let (sqlite_stored_ok, sqlite_node_cnt, sqlite_edge_cnt) = match
    persist_ingest_report_to_sqlite(
      sqlite_db_path,
      "selftest-snap-1",
      "rev:selftest",
      snap_man,
      rep1,
    ) {
    Ok((nc, ec)) => (nc >= 2 && ec >= 2, nc, ec)
    Err(_) => (false, 0, 0)
  }
  let q_sql_ok = query_sqlite_knowledge_graph(
    sqlite_db_path,
    "selftest-snap-1",
    target_id,
    target_sig,
    max_hops=2,
    expected_manifest_digest=rep1.layer_digest,
  )
  let q_sql_stale = query_sqlite_knowledge_graph(
    sqlite_db_path,
    "selftest-snap-1",
    target_id,
    target_sig,
    max_hops=2,
    expected_manifest_digest="sha256:0000000000000000000000000000000000000000000000000000000000000000",
  )
  let mut sqlite_proves_rejected = false
  {
    let db_chk = kg_sql_open(sqlite_db_path)
    if db_chk >= 0 {
      let rc = kg_sql_exec(
        db_chk,
        "INSERT INTO knowledge_graph_edges(snapshot_id, src_id, rel, dst_id, provenance, props_json) VALUES ('selftest-snap-1', 'doc:x', 'PROVES', 'def:y', 'llm_inferred', '{}');",
      )
      sqlite_proves_rejected = rc != 0
      kg_sql_close(db_chk)
    }
  }
  let mut sqlite_has_doc_node = false
  let mut sqlite_prov_non_merged = true
  for rn in q_sql_ok.reachable_nodes {
    match rn {
      Object(nm) => {
        if jstr_field(nm, "kind") == "Document" {
          sqlite_has_doc_node = true
        }
        let pr = jstr_field(nm, "provenance")
        if pr == "compiler_resolved" || !is_valid_kg_sqlite_provenance(pr) {
          sqlite_prov_non_merged = false
        }
      }
      _ => ()
    }
  }
  let sqlite_graph_ok = sqlite_stored_ok &&
    q_sql_ok.fail_open.knowledge_status == "ok" &&
    !q_sql_ok.fail_open.describes.is_empty() &&
    sqlite_has_doc_node &&
    q_sql_ok.traversed_edges >= 2 &&
    sqlite_prov_non_merged &&
    q_sql_stale.fail_open.knowledge_status == "degraded" &&
    q_sql_stale.fail_open.knowledge_reason.contains("manifest_digest_mismatch") &&
    !q_sql_stale.fail_open.commit_path_affected &&
    q_sql_stale.fail_open.source_wins &&
    sqlite_proves_rejected

  host_rm_rf(scratch)

  let passed = trap_rejected &&
    held_out_md_rejected &&
    all_parser_extracted &&
    rep2.all_cache_hits &&
    fail_open_ok &&
    graphify_json_ok &&
    secret_redacted_ok &&
    sqlite_graph_ok

  let sample_edges : Array[Json] = []
  let lim = if rep1.describes_edges.length() < 6 {
    rep1.describes_edges.length()
  } else {
    6
  }
  for i = 0; i < lim; i = i + 1 {
    sample_edges.push(describes_edge_to_json(rep1.describes_edges[i]))
  }
  let out : Map[String, Json] = Map([])
  out["component"] = Json::string("libs/knowledge")
  out["passed"] = Json::boolean(passed)
  out["extractor_version"] = Json::string(native_extractor_version)
  out["trap_mbt_rejected"] = Json::boolean(trap_rejected)
  out["held_out_md_and_symlink_rejected"] = Json::boolean(held_out_md_rejected)
  out["all_edges_describes_parser_extracted"] = Json::boolean(all_parser_extracted)
  out["describes_edge_count"] = Json::number(rep1.describes_edges.length().to_double())
  out["object_store_cache_hit_on_rerun"] = Json::boolean(rep2.all_cache_hits)
  out["fail_open_missing_stale_corrupt_passed"] = Json::boolean(fail_open_ok)
  out["fail_open_graphify_json_passed"] = Json::boolean(graphify_json_ok)
  out["secret_redaction_passed"] = Json::boolean(secret_redacted_ok)
  out["sqlite_graph_adapter_passed"] = Json::boolean(sqlite_graph_ok)
  out["sqlite_graph_nodes"] = Json::number(sqlite_node_cnt.to_double())
  out["sqlite_graph_edges"] = Json::number(sqlite_edge_cnt.to_double())
  out["sample_edges"] = Json::array(sample_edges)
  (passed, Json::object(out))
}

///|
fn parse_opt_flag(args : Array[String], flag : String) -> String? {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == flag {
      return Some(args[i + 1])
    }
  }
  None
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "{\"error\":\"usage: agentic_knowledge <self-test|ingest|query|check-path> ...\"}",
    )
    @env.exit(1)
  }
  let cmd = args[1]
  match cmd {
    "self-test" => {
      let docs_dir = parse_opt_flag(args, "--docs-dir").unwrap_or(
        default_docs_dir(),
      )
      let (ok, rep) = run_self_test(docs_dir)
      println(rep.stringify())
      if !ok {
        @env.exit(1)
      }
    }
    "ingest" => {
      let docs_dir = match parse_opt_flag(args, "--docs-dir") {
        Some(v) => v
        None => {
          println("{\"error\":\"ingest requires --docs-dir <dir>\"}")
          @env.exit(1)
          ""
        }
      }
      let facts_p = match parse_opt_flag(args, "--facts") {
        Some(v) => v
        None => {
          println("{\"error\":\"ingest requires --facts <path>\"}")
          @env.exit(1)
          ""
        }
      }
      let obj_store = match parse_opt_flag(args, "--object-store") {
        Some(v) => v
        None => {
          println("{\"error\":\"ingest requires --object-store <dir>\"}")
          @env.exit(1)
          ""
        }
      }
      let out_p = parse_opt_flag(args, "--out")
      let sqlite_opt = parse_opt_flag(args, "--sqlite")
      let sqlite_p = match sqlite_opt {
        Some(sp) => sp
        None =>
          match out_p {
            Some(op) => {
              let dir = dirname_posix(op)
              if dir == "." || dir.is_empty() {
                default_kg_sqlite_path
              } else {
                join_path(dir, "knowledge_graph.sqlite")
              }
            }
            None => default_kg_sqlite_path
          }
      }
      let snap_id = parse_opt_flag(args, "--snapshot-id").unwrap_or("latest")
      let rev = parse_opt_flag(args, "--revision").unwrap_or("rev:workspace")
      let man_dig = parse_opt_flag(args, "--manifest-digest").unwrap_or("")
      let model = parse_opt_flag(args, "--model").unwrap_or(default_model)
      let pv = parse_opt_flag(args, "--prompt-version").unwrap_or(
        default_prompt_version,
      )
      let g_json = parse_opt_flag(args, "--graphify-json")
      let facts_raw = @fs.read_file_to_string(facts_p) catch {
        e => {
          println("{\"error\":\"failed to read facts: " + @debug.to_string(e) + "\"}")
          @env.exit(1)
          ""
        }
      }
      let defs_arr : Array[Json] = match (try Some(@json.parse(facts_raw)) catch {
        _ => None
      }) {
        Some(Object(m)) =>
          match m.get("definitions") {
            Some(Array(a)) => a
            _ => []
          }
        _ => []
      }
      let compiler_defs = build_compiler_def_refs(defs_arr)
      let rep = ingest_non_code_corpus(
        docs_dir,
        obj_store,
        compiler_defs,
        model~,
        prompt_version=pv,
        graphify_json_path=g_json,
      )
      match out_p {
        Some(op) => {
          let parent = dirname_posix(op)
          if parent != "." && parent.length() > 0 {
            ignore(host_mkdir_p(parent))
          }
          @fs.write_string_to_file(op, rep.bundle_json.stringify() + "\n") catch {
            e => {
              println("{\"error\":\"failed to write " + op + ": " + @debug.to_string(e) + "\"}")
              @env.exit(1)
            }
          }
        }
        None => ()
      }
      let (sq_nodes, sq_edges, sq_err) = match
        persist_ingest_report_to_sqlite(sqlite_p, snap_id, rev, man_dig, rep) {
        Ok((nc, ec)) => (nc, ec, "")
        Err(e) => (0, 0, e)
      }
      if !sq_err.is_empty() {
        println("{\"error\":\"failed to store knowledge graph in sqlite: " + sq_err + "\"}")
        @env.exit(1)
      }
      let summary : Map[String, Json] = Map([])
      summary["knowledge_layer_digest"] = Json::string(rep.layer_digest)
      summary["ingested_docs"] = Json::number(rep.ingested_count.to_double())
      summary["edges"] = Json::number(rep.describes_edges.length().to_double())
      summary["rejected"] = Json::number(rep.rejected_files.length().to_double())
      summary["graphify_json_status"] = Json::string(rep.graphify_json_status)
      summary["sqlite_db"] = Json::string(sqlite_p)
      summary["sqlite_snapshot_id"] = Json::string(snap_id)
      summary["sqlite_nodes"] = Json::number(sq_nodes.to_double())
      summary["sqlite_edges"] = Json::number(sq_edges.to_double())
      println(Json::object(summary).stringify())
    }
    "query" => {
      let target = match parse_opt_flag(args, "--target") {
        Some(v) => v
        None => {
          println("{\"error\":\"query requires --target <logical_id>\"}")
          @env.exit(1)
          ""
        }
      }
      let sig = match parse_opt_flag(args, "--facts") {
        Some(fp) => {
          let raw = @fs.read_file_to_string(fp) catch { _ => "" }
          let mut found = ""
          match (try Some(@json.parse(raw)) catch { _ => None }) {
            Some(Object(m)) =>
              match m.get("definitions") {
                Some(Array(arr)) =>
                  for d in arr {
                    match d {
                      Object(dm) =>
                        if jstr_field(dm, "logical_id") == target {
                          found = jstr_field(dm, "signature")
                          break
                        }
                      _ => ()
                    }
                  }
                _ => ()
              }
            _ => ()
          }
          found
        }
        None => ""
      }
      let sqlite_opt = parse_opt_flag(args, "--sqlite")
      let bundle = parse_opt_flag(args, "--bundle")
      let exp_manifest_digest = parse_opt_flag(args, "--expected-manifest-digest")
      match sqlite_opt {
        Some(sp) => {
          let snap_id = parse_opt_flag(args, "--snapshot-id").unwrap_or("latest")
          let max_hops = parse_int_flag(parse_opt_flag(args, "--max-hops").unwrap_or("2"), 2)
          let sq = query_sqlite_knowledge_graph(
            sp,
            snap_id,
            target,
            sig,
            max_hops~,
            expected_manifest_digest?=exp_manifest_digest,
          )
          let base_j = fail_open_result_to_json(sq.fail_open)
          match base_j {
            Object(m) => {
              m["storage_backend"] = Json::string("sqlite_graph_adapter")
              m["sqlite_db"] = Json::string(sp)
              m["snapshot_id"] = Json::string(sq.snapshot_id)
              m["manifest_digest"] = Json::string(sq.manifest_digest)
              m["knowledge_digest"] = Json::string(sq.knowledge_digest)
              m["reachable_nodes"] = Json::array(sq.reachable_nodes)
              m["traversed_edges"] = Json::number(sq.traversed_edges.to_double())
              println(Json::object(m).stringify())
            }
            _ => println(base_j.stringify())
          }
        }
        None => {
          let exp_hashes : Map[String, String] = Map([])
          let res = query_bundle_fail_open(
            target,
            sig,
            bundle,
            exp_hashes,
            expected_manifest_digest?=exp_manifest_digest,
          )
          println(fail_open_result_to_json(res).stringify())
        }
      }
    }
    "check-path" => {
      let p = match parse_opt_flag(args, "--path") {
        Some(v) => v
        None => {
          println("{\"error\":\"check-path requires --path <path>\"}")
          @env.exit(1)
          ""
        }
      }
      let (ok, reason) = check_allowed_path_strict(p)
      let o : Map[String, Json] = Map([])
      o["path"] = Json::string(p)
      o["allowed"] = Json::boolean(ok)
      o["reason"] = Json::string(reason)
      println(Json::object(o).stringify())
      if !ok {
        @env.exit(1)
      }
    }
    _ => {
      println("{\"error\":\"unknown subcommand: " + cmd + "\"}")
      @env.exit(1)
    }
  }
}
