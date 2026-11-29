///|
/// Provenance class for deterministic non-code document extraction (no LLM invoked).
/// Matches the `parser_extracted` enum value in `schemas/moonbit-source-facts.v1.schema.json`.
pub let knowledge_provenance : String = "parser_extracted"

///|
/// Provenance class reserved strictly for genuine external LLM-inferred edges.
pub let llm_knowledge_provenance : String = "llm_inferred"

///|
pub let describes_relation : String = "DESCRIBES"

///|
/// Returns true iff `provenance` is an allowed knowledge-layer provenance class
/// (`parser_extracted` for deterministic document indexing, or `llm_inferred` for real LLM runs).
pub fn is_valid_knowledge_provenance(provenance : String) -> Bool {
  provenance == knowledge_provenance || provenance == llm_knowledge_provenance
}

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
/// Links non-code document text to compiler-resolved LogicalDefIds via deterministic
/// substring matching, emitting DESCRIBES edges labeled provenance="parser_extracted"
/// (NOT "llm_inferred", since no LLM runs here). Refuses code files.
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
/// Compare the `knowledge_layer` digest recorded in a graph manifest against the
/// currently loaded knowledge bundle's digest.
/// Returns `(is_stale, reason)` where `is_stale = false` iff both digests are
/// present, non-empty, and equal.
pub fn check_manifest_knowledge_staleness(
  manifest_knowledge_digest : String?,
  current_knowledge_digest : String?,
) -> (Bool, String) {
  match (manifest_knowledge_digest, current_knowledge_digest) {
    (None, None) => (true, "knowledge_layer_absent")
    (Some(_), None) => (true, "knowledge_layer_missing_on_disk")
    (None, Some(_)) => (true, "manifest_missing_knowledge_layer_digest")
    (Some(m), Some(c)) =>
      if m.is_empty() || c.is_empty() {
        (true, "empty_knowledge_layer_digest")
      } else if m == c {
        (false, "fresh")
      } else {
        (true, "manifest_digest_mismatch:expected=" + m + ",actual=" + c)
      }
  }
}

///|
/// Resolve a `KnowledgeState` from manifest vs current `knowledge_layer` digests
/// so callers (including the CLI) automatically degrade fail-open on digest drift
/// without requiring a manual `--knowledge-stale` flag.
pub fn resolve_knowledge_state_by_manifest(
  manifest_knowledge_digest : String?,
  current_knowledge_digest : String?,
  edges : Array[DescribesEdge],
) -> KnowledgeState {
  match (manifest_knowledge_digest, current_knowledge_digest) {
    (None, None) => Unavailable("manifest_has_no_knowledge_layer")
    _ => {
      let (is_stale, reason) = check_manifest_knowledge_staleness(
        manifest_knowledge_digest,
        current_knowledge_digest,
      )
      if is_stale {
        Stale(reason)
      } else {
        Available(edges)
      }
    }
  }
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
          is_valid_knowledge_provenance(e.provenance) {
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
