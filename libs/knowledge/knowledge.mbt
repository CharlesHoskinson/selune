///|
pub let knowledge_provenance : String = "llm_inferred"

///|
pub let describes_relation : String = "DESCRIBES"

///|
#derive(Eq, Debug)
pub(all) struct DescribesEdge {
  concept_id : String
  concept_label : String
  relation : String
  target_def : String
  provenance : String
  doc_path : String
  mention : String
}

///|
#derive(Eq, Debug)
pub(all) struct CompilerDefRef {
  logical_id : String
  qualified_name : String
  signature : String
}

///|
#derive(Eq, Debug)
pub(all) enum KnowledgeState {
  Available(Array[DescribesEdge])
  Unavailable(String)
  Stale(String)
  Corrupt(String)
}

///|
#derive(Eq, Debug)
pub(all) struct FailOpenQueryResult {
  target_def : String
  compiler_signature : String
  compiler_provenance : String
  knowledge_status : String
  knowledge_reason : String
  describes : Array[DescribesEdge]
  commit_path_affected : Bool
  source_wins : Bool
}

///|
fn sha256_utf8_hex(s : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(s)))
}

///|
fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Strict non-code path gate: Graphify NEVER extracts MoonBit code or spec obligations.
pub fn is_allowed_non_code_path(path : String) -> (Bool, String) {
  let norm = path.replace_all(old="\\", new="/").to_lower()
  for seg in norm.split("/") {
    let p = seg.to_owned()
    if p == "held_out_tests" || p == "held-out-tests" || p == ".held_out" {
      return (false, "held_out_isolation")
    }
  }
  if norm.has_suffix(".mbt") ||
    norm.has_suffix(".mbti") ||
    norm.has_suffix(".mbtp") ||
    norm.has_suffix(".qnt") {
    return (false, "forbidden_moonbit_or_spec_code")
  }
  if norm.has_suffix(".md") ||
    norm.has_suffix(".markdown") ||
    norm.has_suffix(".yaml") ||
    norm.has_suffix(".yml") ||
    norm.has_suffix(".json") ||
    norm.has_suffix(".toml") ||
    norm.has_suffix(".txt") ||
    norm.has_suffix(".rst") {
    return (true, "allowed_non_code")
  }
  (false, "unsupported_extension")
}

///|
/// Computes the immutable object store key keyed by (doc_hash, model, prompt_version).
pub fn compute_object_store_key(
  doc_hash : String,
  model : String,
  prompt_version : String,
) -> String {
  let payload = "{\"doc_hash\":\"" +
    json_escape(doc_hash) +
    "\",\"model\":\"" +
    json_escape(model) +
    "\",\"prompt_version\":\"" +
    json_escape(prompt_version) +
    "\"}"
  "sha256:" + sha256_utf8_hex(payload)
}

///|
/// Links non-code document text to compiler-resolved LogicalDefIds via DESCRIBES edges
/// strictly labeled provenance="llm_inferred". Refuses code files.
pub fn link_non_code_document(
  doc_path : String,
  concept_id : String,
  concept_label : String,
  doc_text : String,
  compiler_defs : Array[CompilerDefRef],
) -> Array[DescribesEdge] {
  let (allowed, _) = is_allowed_non_code_path(doc_path)
  if !allowed {
    return []
  }
  let edges : Array[DescribesEdge] = []
  for def in compiler_defs {
    if doc_text.contains(def.qualified_name) {
      edges.push({
        concept_id,
        concept_label,
        relation: describes_relation,
        target_def: def.logical_id,
        provenance: knowledge_provenance,
        doc_path,
        mention: def.qualified_name,
      })
    }
  }
  edges
}

///|
/// Fail-open query (Sec 22): degrades cleanly to compiler facts when Graphify/knowledge
/// layer is unavailable, stale, or corrupt, with zero impact on commit correctness.
pub fn query_fail_open(
  target_def : String,
  compiler_signature : String,
  state : KnowledgeState,
) -> FailOpenQueryResult {
  match state {
    Available(edges) => {
      let matched : Array[DescribesEdge] = []
      for e in edges {
        if e.target_def == target_def &&
          e.relation == describes_relation &&
          e.provenance == knowledge_provenance {
          matched.push(e)
        }
      }
      {
        target_def,
        compiler_signature,
        compiler_provenance: "compiler_resolved",
        knowledge_status: "ok",
        knowledge_reason: "fresh_and_available",
        describes: matched,
        commit_path_affected: false,
        source_wins: true,
      }
    }
    Unavailable(reason) =>
      {
        target_def,
        compiler_signature,
        compiler_provenance: "compiler_resolved",
        knowledge_status: "degraded",
        knowledge_reason: "unavailable:" + reason,
        describes: [],
        commit_path_affected: false,
        source_wins: true,
      }
    Stale(reason) =>
      {
        target_def,
        compiler_signature,
        compiler_provenance: "compiler_resolved",
        knowledge_status: "degraded",
        knowledge_reason: "stale:" + reason,
        describes: [],
        commit_path_affected: false,
        source_wins: true,
      }
    Corrupt(reason) =>
      {
        target_def,
        compiler_signature,
        compiler_provenance: "compiler_resolved",
        knowledge_status: "degraded",
        knowledge_reason: "corrupt:" + reason,
        describes: [],
        commit_path_affected: false,
        source_wins: true,
      }
  }
}
