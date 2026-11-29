///|
pub let context_pack_schema : String = "moonbit-context-pack/1"

///|
pub let graph_manifest_schema : String = "moonbit-graph-manifest/1"

///|
#derive(Eq, Debug)
pub(all) struct PackLimits {
  max_depth : Int
  max_entities : Int
  token_budget : Int
  estimated_tokens : Int
}

///|
#derive(Eq, Debug)
pub(all) struct TaskSpec {
  kind : String
  target : String
}

///|
#derive(Eq, Debug)
pub(all) struct DefFact {
  logical_id : String
  file_path : String
  interface_digest : String
  body_digest : String
  signature : String
  doc_comment : String
  contracts : String
  body : String
  provenance : String
}

///|
#derive(Eq, Debug)
pub(all) struct EdgeFact {
  from_id : String
  kind : String
  to_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct TestFact {
  name : String
  file_path : String
  covers : Array[String]
  body : String
}

///|
#derive(Eq, Debug)
pub(all) struct ObligationFact {
  obligation_id : String
  kind : String
  file_path : String
  subjects : Array[String]
  specification_digest : String
  latest_status : String
  is_protected : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct KnowledgeFact {
  concept_id : String
  doc_path : String
  source_hash : String
  target_def : String
  provenance : String
  summary : String
}

///|
#derive(Eq, Debug)
pub(all) struct PackageInterface {
  package_name : String
  mbti : String
}

///|
#derive(Eq, Debug)
pub(all) struct FactSnapshot {
  fact_schema : String
  package_interfaces : Array[PackageInterface]
  definitions : Array[DefFact]
  edges : Array[EdgeFact]
  tests : Array[TestFact]
  obligations : Array[ObligationFact]
  unsupported_paths : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct SharedPrefixEntry {
  kind : String
  digest : String
  content : String
}

///|
#derive(Eq, Debug)
pub(all) struct PackDefEntry {
  definition : String
  signature : String
  interface_digest : String
  body_digest : String
  body : String?
  file_path : String
  provenance : String
  depth : Int
}

///|
#derive(Eq, Debug)
pub(all) struct PackTestEntry {
  test_id : String
  file_path : String
  summary : String
  is_protected : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct PackKnowledgeEntry {
  source_hash : String
  path : String
  linked_definition : String
  provenance : String
  untrusted : Bool
  content : String
}

///|
#derive(Eq, Debug)
pub(all) struct GapEntry {
  target : String
  reason : String
  expansion_handle : String?
}

///|
#derive(Eq, Debug)
pub(all) struct FlagEntry {
  source : String
  category : String
  action_taken : String
  grants_permissions : Bool
  snippet_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ExpansionHandle {
  handle : String
  kind : String
  target : String
  estimated_tokens : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ExpansionStoreEntry {
  pack_id : String
  handle : String
  file_path : String
  payload_digest : String
  payload_json : String
}

///|
#derive(Eq, Debug)
pub(all) struct ContextPack {
  schema : String
  pack_id : String
  revision : String
  toolchain_digest : String
  shared_prefix : Array[SharedPrefixEntry]
  task : TaskSpec
  authoritative : Array[PackDefEntry]
  dependencies : Array[PackDefEntry]
  dependents : Array[PackDefEntry]
  tests : Array[PackTestEntry]
  obligations : Array[ObligationFact]
  knowledge : Array[PackKnowledgeEntry]
  excluded : Array[GapEntry]
  unsupported : Array[GapEntry]
  flagged : Array[FlagEntry]
  expansion_handles : Array[ExpansionHandle]
  limits : PackLimits
  canonical_json : String
}

///|
#derive(Eq, Debug)
pub(all) struct ExpansionItem {
  handle : String
  payload_digest : String
  payload_json : String
}

///|
#derive(Eq, Debug)
pub(all) struct ExpansionResult {
  pack_id : String
  revision : String
  resolved : Array[ExpansionItem]
  missing : Array[String]
  rejected : Array[String]
  truncated : Array[String]
  tokens_used : Int
  token_budget : Int
  expansion_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ShardDigestEntry {
  package_name : String
  shard_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct GraphManifest {
  schema : String
  revision : String
  toolchain_digest : String
  fact_schema : String
  shards : Array[ShardDigestEntry]
  knowledge_layer : String?
}

///|
fn jesc(s : String) -> String {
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
fn jstr(s : String) -> String {
  "\"" + jesc(s) + "\""
}

///|
pub fn estimate_json_tokens(s : String) -> Int {
  let t = (s.length() + 3) / 4
  if t < 1 { 1 } else { t }
}

///|
fn def_entry_to_json(d : PackDefEntry) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"definition\":" + jstr(d.definition))
  buf.write_string(",\"signature\":" + jstr(d.signature))
  if !d.interface_digest.is_empty() {
    buf.write_string(",\"interface_digest\":" + jstr(d.interface_digest))
  }
  if !d.body_digest.is_empty() {
    buf.write_string(",\"body_digest\":" + jstr(d.body_digest))
  }
  match d.body {
    Some(b) => buf.write_string(",\"body\":" + jstr(b))
    None => ()
  }
  if !d.file_path.is_empty() {
    buf.write_string(",\"file_path\":" + jstr(d.file_path))
  }
  if !d.provenance.is_empty() {
    buf.write_string(",\"provenance\":" + jstr(d.provenance))
  }
  buf.write_string(",\"depth\":" + d.depth.to_string() + "}")
  buf.to_string()
}

///|
fn serialize_pack_body(
  revision : String,
  toolchain_digest : String,
  shared_prefix : Array[SharedPrefixEntry],
  task : TaskSpec,
  authoritative : Array[PackDefEntry],
  dependencies : Array[PackDefEntry],
  dependents : Array[PackDefEntry],
  tests : Array[PackTestEntry],
  obligations : Array[ObligationFact],
  knowledge : Array[PackKnowledgeEntry],
  excluded : Array[GapEntry],
  unsupported : Array[GapEntry],
  flagged : Array[FlagEntry],
  expansion_handles : Array[ExpansionHandle],
  limits : PackLimits,
) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":" + jstr(context_pack_schema))
  buf.write_string(",\"revision\":" + jstr(revision))
  buf.write_string(",\"toolchain_digest\":" + jstr(toolchain_digest))

  buf.write_string(",\"shared_prefix\":[")
  for i = 0; i < shared_prefix.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let sp = shared_prefix[i]
    buf.write_string(
      "{\"content\":" +
      jstr(sp.content) +
      ",\"digest\":" +
      jstr(sp.digest) +
      ",\"kind\":" +
      jstr(sp.kind) +
      "}",
    )
  }
  buf.write_char(']')

  buf.write_string(
    ",\"task\":{\"kind\":" + jstr(task.kind) + ",\"target\":" + jstr(task.target) + "}",
  )

  buf.write_string(",\"authoritative\":[")
  for i = 0; i < authoritative.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    buf.write_string(def_entry_to_json(authoritative[i]))
  }
  buf.write_char(']')

  buf.write_string(",\"dependencies\":[")
  for i = 0; i < dependencies.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    buf.write_string(def_entry_to_json(dependencies[i]))
  }
  buf.write_char(']')

  buf.write_string(",\"dependents\":[")
  for i = 0; i < dependents.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    buf.write_string(def_entry_to_json(dependents[i]))
  }
  buf.write_char(']')

  buf.write_string(",\"tests\":[")
  for i = 0; i < tests.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let t = tests[i]
    buf.write_string(
      "{\"file_path\":" +
      jstr(t.file_path) +
      ",\"protected\":" +
      (if t.is_protected { "true" } else { "false" }) +
      ",\"summary\":" +
      jstr(t.summary) +
      ",\"test_id\":" +
      jstr(t.test_id) +
      "}",
    )
  }
  buf.write_char(']')

  buf.write_string(",\"obligations\":[")
  for i = 0; i < obligations.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let o = obligations[i]
    buf.write_string("{\"kind\":" + jstr(o.kind))
    if !o.latest_status.is_empty() {
      buf.write_string(",\"latest_status\":" + jstr(o.latest_status))
    }
    buf.write_string(",\"obligation_id\":" + jstr(o.obligation_id))
    buf.write_string(",\"protected\":" + (if o.is_protected { "true" } else { "false" }))
    if !o.specification_digest.is_empty() {
      buf.write_string(",\"specification_digest\":" + jstr(o.specification_digest))
    }
    buf.write_char('}')
  }
  buf.write_char(']')

  buf.write_string(",\"knowledge\":[")
  for i = 0; i < knowledge.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let k = knowledge[i]
    buf.write_string("{\"content\":" + jstr(k.content))
    if !k.linked_definition.is_empty() {
      buf.write_string(",\"linked_definition\":" + jstr(k.linked_definition))
    }
    if !k.path.is_empty() {
      buf.write_string(",\"path\":" + jstr(k.path))
    }
    buf.write_string(",\"provenance\":" + jstr(k.provenance))
    buf.write_string(",\"source_hash\":" + jstr(k.source_hash))
    buf.write_string(",\"untrusted\":true}")
  }
  buf.write_char(']')

  buf.write_string(",\"excluded\":[")
  for i = 0; i < excluded.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let g = excluded[i]
    buf.write_string("{\"reason\":" + jstr(g.reason) + ",\"target\":" + jstr(g.target))
    match g.expansion_handle {
      Some(eh) => buf.write_string(",\"expansion_handle\":" + jstr(eh))
      None => ()
    }
    buf.write_char('}')
  }
  buf.write_char(']')

  buf.write_string(",\"unsupported\":[")
  for i = 0; i < unsupported.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let g = unsupported[i]
    buf.write_string("{\"reason\":" + jstr(g.reason) + ",\"target\":" + jstr(g.target) + "}")
  }
  buf.write_char(']')

  buf.write_string(",\"flagged\":[")
  for i = 0; i < flagged.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let f = flagged[i]
    buf.write_string(
      "{\"action_taken\":" +
      jstr(f.action_taken) +
      ",\"category\":" +
      jstr(f.category) +
      ",\"grants_permissions\":false,\"snippet_digest\":" +
      jstr(f.snippet_digest) +
      ",\"source\":" +
      jstr(f.source) +
      "}",
    )
  }
  buf.write_char(']')

  buf.write_string(",\"expansion_handles\":[")
  for i = 0; i < expansion_handles.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    let h = expansion_handles[i]
    buf.write_string(
      "{\"estimated_tokens\":" +
      h.estimated_tokens.to_string() +
      ",\"handle\":" +
      jstr(h.handle) +
      ",\"kind\":" +
      jstr(h.kind) +
      ",\"target\":" +
      jstr(h.target) +
      "}",
    )
  }
  buf.write_char(']')

  buf.write_string(
    ",\"limits\":{\"estimated_tokens\":" +
    limits.estimated_tokens.to_string() +
    ",\"max_depth\":" +
    limits.max_depth.to_string() +
    ",\"max_entities\":" +
    limits.max_entities.to_string() +
    ",\"token_budget\":" +
    limits.token_budget.to_string() +
    "}}",
  )
  buf.to_string()
}

///|
fn contains_str(arr : Array[String], target : String) -> Bool {
  for s in arr {
    if s == target {
      return true
    }
  }
  false
}

///|
fn push_unique_str(arr : Array[String], val : String) -> Unit {
  if !contains_str(arr, val) {
    arr.push(val)
  }
}

///|
fn intersects(a : Array[String], b : Array[String]) -> Bool {
  for x in a {
    if contains_str(b, x) {
      return true
    }
  }
  false
}

///|
/// Computes deterministic SHA-256 ManifestDigest ("man:sha256:<hex>") for moonbit-graph-manifest/1.
pub fn compute_manifest_digest(manifest : GraphManifest) -> String {
  let sorted_shards = manifest.shards.copy()
  sorted_shards.sort_by(fn(a, b) { a.package_name.compare(b.package_name) })
  let buf = StringBuilder()
  buf.write_string("{\"fact_schema\":" + jstr(manifest.fact_schema))
  let kl_j = match manifest.knowledge_layer {
    Some(kl) => jstr(kl)
    None => "null"
  }
  buf.write_string(",\"knowledge_layer\":" + kl_j)
  buf.write_string(",\"revision\":" + jstr(manifest.revision))
  buf.write_string(",\"schema\":" + jstr(manifest.schema))
  buf.write_string(",\"shards\":{")
  for i = 0; i < sorted_shards.length(); i = i + 1 {
    if i > 0 { buf.write_char(',') }
    buf.write_string(jstr(sorted_shards[i].package_name) + ":" + jstr(sorted_shards[i].shard_digest))
  }
  buf.write_string("},\"toolchain_digest\":" + jstr(manifest.toolchain_digest) + "}")
  "man:sha256:" + sha256_utf8_hex(buf.to_string())
}

///|
/// Computes a keyed HMAC-SHA256 authentication tag (`hmac-sha256:<hex>`) for an
/// expansion store entry bound to `(pack_id, handle, file_path, payload_json)`.
/// When an HMAC key held outside the untrusted agent is supplied to both
/// `build_context_pack` and `expand_pack`, attackers who can write to the store
/// cannot forge valid expansion entries.
pub fn compute_expansion_handle_mac(
  hmac_key : String,
  pack_id : String,
  handle : String,
  file_path : String,
  payload_json : String,
) -> String {
  "hmac-sha256:" +
  hmac_sha256_utf8_hex(
    hmac_key,
    pack_id + "|" + handle + "|" + file_path + "|" + payload_json,
  )
}

///|
/// Builds a deterministic, strictly budgeted, schema-validated moonbit-context-pack/1
/// with unified held-out exclusion, secret redaction, consistent untrusted-text fencing
/// across all source/doc blocks, prompt-injection quarantine, and pack-bound expansion
/// store entries (keyed with HMAC-SHA256 when `hmac_key` is provided, or content-digested
/// with unkeyed SHA-256 otherwise).
/// Returns `Err` whenever the minimum required security envelope exceeds `limits.token_budget`.
pub fn build_context_pack(
  revision : String,
  toolchain_digest : String,
  task : TaskSpec,
  facts : FactSnapshot,
  limits? : PackLimits = { max_depth: 3, max_entities: 80, token_budget: 16000, estimated_tokens: 0 },
  knowledge_entries? : Array[KnowledgeFact] = [],
  knowledge_degraded? : Bool = false,
  hmac_key? : String,
) -> Result[(ContextPack, Map[String, ExpansionStoreEntry]), String] {
  if limits.token_budget <= 0 {
    return Err(
      "token_budget_exceeded: token_budget must be positive, got " +
      limits.token_budget.to_string(),
    )
  }
  let defs_by_id : Map[String, DefFact] = Map([])
  for d in facts.definitions {
    defs_by_id.set(d.logical_id, d)
  }

  let shared_prefix : Array[SharedPrefixEntry] = []
  shared_prefix.push({
    kind: "toolchain_facts",
    digest: toolchain_digest,
    content: "provenance=compiler_resolved|" +
      revision +
      "|" +
      toolchain_digest +
      "|" +
      facts.fact_schema,
  })

  let authoritative : Array[PackDefEntry] = []
  let dependencies : Array[PackDefEntry] = []
  let dependents : Array[PackDefEntry] = []
  let tests_out : Array[PackTestEntry] = []
  let obligations_out : Array[ObligationFact] = []
  let knowledge_out : Array[PackKnowledgeEntry] = []
  let excluded : Array[GapEntry] = []
  let unsupported : Array[GapEntry] = []
  let flagged : Array[FlagEntry] = []
  let expansion_handles : Array[ExpansionHandle] = []
  let pending_store : Map[String, (String, String, String)] = Map([])

  for up in facts.unsupported_paths {
    unsupported.push({
      target: up,
      reason: "extractor_unsupported",
      expansion_handle: None,
    })
  }

  let measure_current_tokens = fn() -> Int {
    let probe_lim : PackLimits = {
      ..limits,
      estimated_tokens: limits.token_budget,
    }
    let body = serialize_pack_body(
      revision,
      toolchain_digest,
      shared_prefix,
      task,
      authoritative,
      dependencies,
      dependents,
      tests_out,
      obligations_out,
      knowledge_out,
      excluded,
      unsupported,
      flagged,
      expansion_handles,
      probe_lim,
    )
    // Add pack_id overhead (~88 chars)
    estimate_json_tokens(body) + 22
  }

  let push_flag_unique = fn(fl : FlagEntry) -> Unit {
    for prev in flagged {
      if prev == fl {
        return
      }
    }
    flagged.push(fl)
  }

  let record_deferred = fn(
    hkind : String,
    target_ref : String,
    file_path : String,
    payload_json : String,
    reason : String,
  ) -> Unit {
    if is_held_out_path(file_path) {
      excluded.push({
        target: target_ref,
        reason: "held_out_isolation",
        expansion_handle: None,
      })
      return
    }
    let hid = "exp:" +
      sha256_utf8_hex(
        revision + ":" + task.target + ":" + hkind + ":" + target_ref,
      ).unsafe_substring(start=0, end=16)
    let h_entry : ExpansionHandle = {
      handle: hid,
      kind: hkind,
      target: target_ref,
      estimated_tokens: estimate_json_tokens(payload_json),
    }
    let g_entry : GapEntry = {
      target: target_ref,
      reason,
      expansion_handle: Some(hid),
    }
    expansion_handles.push(h_entry)
    excluded.push(g_entry)
    if measure_current_tokens() <= limits.token_budget {
      let pdig = "sha256:" + sha256_utf8_hex(payload_json)
      pending_store.set(hid, (file_path, pdig, payload_json))
    } else {
      let _ = expansion_handles.pop()
      let _ = excluded.pop()
      excluded.push({ target: target_ref, reason, expansion_handle: None })
      if measure_current_tokens() > limits.token_budget {
        let _ = excluded.pop()
      }
    }
  }

  let sanitize_body = fn(
    raw_body : String,
    def_id : String,
    file_path : String,
  ) -> (String?, PackKnowledgeEntry?) {
    if is_held_out_path(file_path) {
      return (None, None)
    }
    let (ch, sf, inf) = wrap_untrusted_channel(
      raw_body,
      "quarantined_body",
      def_id + "#body",
    )
    for f in sf {
      push_flag_unique({
        source: f.source,
        category: "secret_redacted",
        action_taken: "redacted",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    for f in inf {
      push_flag_unique({
        source: f.source,
        category: "prompt_injection",
        action_taken: "quarantined_data_only",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    if !inf.is_empty() {
      let qk : PackKnowledgeEntry = {
        source_hash: "doc:sha256:" + sha256_utf8_hex(ch.delimited_payload),
        path: file_path,
        linked_definition: def_id,
        provenance: "human_asserted",
        untrusted: true,
        content: ch.delimited_payload,
      }
      return (None, Some(qk))
    }
    // Always fence source bodies as untrusted data even when no injection regex matched (Gap 52).
    let (src_ch, _, _) = wrap_untrusted_channel(
      raw_body,
      "source_body",
      def_id + "#body",
    )
    (Some(src_ch.delimited_payload), None)
  }

  let sanitize_def = fn(
    d : DefFact,
    depth : Int,
    include_body : Bool,
    emit_doc : Bool,
  ) -> (PackDefEntry?, Array[PackKnowledgeEntry]) {
    if is_held_out_path(d.file_path) {
      excluded.push({
        target: d.logical_id,
        reason: "held_out_isolation",
        expansion_handle: None,
      })
      return (None, [])
    }
    let extra_k : Array[PackKnowledgeEntry] = []
    let (sig_ch, sig_sf, sig_inj) = wrap_untrusted_channel(
      d.signature,
      "source_signature",
      d.logical_id + "#sig",
    )
    for f in sig_sf {
      push_flag_unique({
        source: f.source,
        category: "secret_redacted",
        action_taken: "redacted",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    for f in sig_inj {
      push_flag_unique({
        source: f.source,
        category: "prompt_injection",
        action_taken: "quarantined_data_only",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    let safe_sig = if !sig_inj.is_empty() {
      "<QUARANTINED_SIGNATURE>"
    } else {
      // Always fence untrusted source signatures consistently (Gap 52).
      sig_ch.delimited_payload
    }
    if emit_doc && !d.doc_comment.is_empty() {
      let (ch, sf, inf) = wrap_untrusted_channel(
        d.doc_comment,
        "doc_comment",
        d.logical_id,
      )
      for f in sf {
        push_flag_unique({
          source: f.source,
          category: "secret_redacted",
          action_taken: "redacted",
          grants_permissions: false,
          snippet_digest: f.snippet_digest,
        })
      }
      for f in inf {
        push_flag_unique({
          source: f.source,
          category: "prompt_injection",
          action_taken: "quarantined_data_only",
          grants_permissions: false,
          snippet_digest: f.snippet_digest,
        })
      }
      extra_k.push({
        source_hash: "doc:sha256:" + sha256_utf8_hex(ch.delimited_payload),
        path: d.file_path,
        linked_definition: d.logical_id,
        provenance: "human_asserted",
        untrusted: true,
        content: ch.delimited_payload,
      })
    }
    let mut body_opt : String? = None
    if include_body && !d.body.is_empty() {
      let (sb, qk) = sanitize_body(d.body, d.logical_id, d.file_path)
      body_opt = sb
      match qk {
        Some(q) => extra_k.push(q)
        None => ()
      }
    }
    (
      Some({
        definition: d.logical_id,
        signature: safe_sig,
        interface_digest: d.interface_digest,
        body_digest: d.body_digest,
        body: body_opt,
        file_path: d.file_path,
        provenance: d.provenance,
        depth,
      }),
      extra_k,
    )
  }

  let mut used_entities = 0

  // Stage 0: shared_prefix package interfaces (charged against ONE total budget!)
  let sorted_ifaces = facts.package_interfaces.copy()
  sorted_ifaces.sort_by(fn(a, b) { a.package_name.compare(b.package_name) })
  for iface in sorted_ifaces {
    if is_held_out_path(iface.package_name) {
      excluded.push({
        target: "mbti:" + iface.package_name,
        reason: "held_out_isolation",
        expansion_handle: None,
      })
      continue
    }
    // Always fence package interface text consistently as untrusted data (Gap 52).
    let (iface_ch, iface_sf, iface_inj) = wrap_untrusted_channel(
      iface.mbti,
      "package_interface",
      "mbti:" + iface.package_name,
    )
    for f in iface_sf {
      push_flag_unique({
        source: f.source,
        category: "secret_redacted",
        action_taken: "redacted",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    for f in iface_inj {
      push_flag_unique({
        source: f.source,
        category: "prompt_injection",
        action_taken: "quarantined_data_only",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    let content = iface_ch.delimited_payload
    let sp_entry : SharedPrefixEntry = {
      kind: "package_interface",
      digest: "if:sha256:" + sha256_utf8_hex(content),
      content,
    }
    shared_prefix.push(sp_entry)
    if measure_current_tokens() > limits.token_budget {
      let _ = shared_prefix.pop()
      record_deferred(
        "neighborhood",
        "mbti:" + iface.package_name,
        iface.package_name,
        jstr(content),
        "token_budget_exhausted",
      )
    }
  }

  // Stage 1: Target definition (signature + docs)
  match defs_by_id.get(task.target) {
    Some(td) => {
      let (ent_opt, extra_k) = sanitize_def(td, 0, false, true)
      match ent_opt {
        Some(ent) => {
          authoritative.push(ent)
          if used_entities < limits.max_entities &&
            measure_current_tokens() <= limits.token_budget {
            used_entities = used_entities + 1
          } else {
            let _ = authoritative.pop()
            let reason = if used_entities >= limits.max_entities {
              "max_entities_reached"
            } else {
              "token_budget_exhausted"
            }
            record_deferred("body", task.target, td.file_path, def_entry_to_json(ent), reason)
          }
          for ke in extra_k {
            knowledge_out.push(ke)
            if measure_current_tokens() > limits.token_budget {
              let _ = knowledge_out.pop()
              record_deferred(
                "neighborhood",
                task.target + "#doc",
                td.file_path,
                jstr(ke.content),
                "token_budget_exhausted",
              )
            }
          }
        }
        None => ()
      }
    }
    None =>
      if !task.target.is_empty() {
        unsupported.push({
          target: task.target,
          reason: "target_definition_not_found",
          expansion_handle: None,
        })
      }
  }

  let outgoing : Map[String, Array[String]] = Map([])
  let incoming : Map[String, Array[String]] = Map([])
  for e in facts.edges {
    if e.kind == "DEPENDS_ON" || e.kind == "CALLS" || e.kind == "REQUIRES_SERVICE" {
      let olist = match outgoing.get(e.from_id) {
        Some(a) => a
        None => {
          let a : Array[String] = []
          outgoing.set(e.from_id, a)
          a
        }
      }
      push_unique_str(olist, e.to_id)
      let ilist = match incoming.get(e.to_id) {
        Some(a) => a
        None => {
          let a : Array[String] = []
          incoming.set(e.to_id, a)
          a
        }
      }
      push_unique_str(ilist, e.from_id)
    }
  }

  let direct_deps = match outgoing.get(task.target) {
    Some(a) => {
      let c = a.copy()
      c.sort()
      c
    }
    None => []
  }
  let direct_callers = match incoming.get(task.target) {
    Some(a) => {
      let c = a.copy()
      c.sort()
      c
    }
    None => []
  }

  // Stage 2: Direct dependencies & direct dependents
  for dep_id in direct_deps {
    match defs_by_id.get(dep_id) {
      Some(d) => {
        let (ent_opt, extra_k) = sanitize_def(d, 1, false, true)
        match ent_opt {
          Some(ent) => {
            dependencies.push(ent)
            if used_entities < limits.max_entities &&
              measure_current_tokens() <= limits.token_budget {
              used_entities = used_entities + 1
              for ke in extra_k {
                knowledge_out.push(ke)
                if measure_current_tokens() > limits.token_budget {
                  let _ = knowledge_out.pop()
                }
              }
              if !d.body.is_empty() {
                let (sb, qk) = sanitize_body(d.body, dep_id, d.file_path)
                let body_j = match sb {
                  Some(txt) => "{\"body\":" + jstr(txt) + ",\"definition\":" + jstr(dep_id) + "}"
                  None =>
                    match qk {
                      Some(q) => "{\"definition\":" + jstr(dep_id) + ",\"quarantined_untrusted\":" + jstr(q.content) + "}"
                      None => "{}"
                    }
                }
                record_deferred("body", dep_id, d.file_path, body_j, "deferred_dependency_body")
              }
            } else {
              let _ = dependencies.pop()
              let reason = if used_entities >= limits.max_entities {
                "max_entities_reached"
              } else {
                "token_budget_exhausted"
              }
              let (full_opt, _) = sanitize_def(d, 1, true, false)
              let payload = match full_opt {
                Some(fe) => def_entry_to_json(fe)
                None => def_entry_to_json(ent)
              }
              record_deferred("dependencies", dep_id, d.file_path, payload, reason)
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }

  for caller_id in direct_callers {
    match defs_by_id.get(caller_id) {
      Some(d) => {
        let (ent_opt, extra_k) = sanitize_def(d, 1, false, true)
        match ent_opt {
          Some(ent) => {
            dependents.push(ent)
            if used_entities < limits.max_entities &&
              measure_current_tokens() <= limits.token_budget {
              used_entities = used_entities + 1
              for ke in extra_k {
                knowledge_out.push(ke)
                if measure_current_tokens() > limits.token_budget {
                  let _ = knowledge_out.pop()
                }
              }
              if !d.body.is_empty() {
                let (sb, qk) = sanitize_body(d.body, caller_id, d.file_path)
                let body_j = match sb {
                  Some(txt) => "{\"body\":" + jstr(txt) + ",\"definition\":" + jstr(caller_id) + "}"
                  None =>
                    match qk {
                      Some(q) => "{\"definition\":" + jstr(caller_id) + ",\"quarantined_untrusted\":" + jstr(q.content) + "}"
                      None => "{}"
                    }
                }
                record_deferred("body", caller_id, d.file_path, body_j, "deferred_dependent_body")
              }
            } else {
              let _ = dependents.pop()
              let reason = if used_entities >= limits.max_entities {
                "max_entities_reached"
              } else {
                "token_budget_exhausted"
              }
              let (full_opt, _) = sanitize_def(d, 1, true, false)
              let payload = match full_opt {
                Some(fe) => def_entry_to_json(fe)
                None => def_entry_to_json(ent)
              }
              record_deferred("dependents", caller_id, d.file_path, payload, reason)
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }

  // Stage 3: Tests & Obligations
  let relevant : Array[String] = [task.target]
  for x in direct_deps { push_unique_str(relevant, x) }
  for x in direct_callers { push_unique_str(relevant, x) }

  let sorted_tests = facts.tests.copy()
  sorted_tests.sort_by(fn(a, b) {
    let c = a.file_path.compare(b.file_path)
    if c != 0 { c } else { a.name.compare(b.name) }
  })
  for t in sorted_tests {
    if is_held_out_path(t.file_path) {
      excluded.push({
        target: t.file_path + "::" + t.name,
        reason: "held_out_isolation",
        expansion_handle: None,
      })
      continue
    }
    if !t.covers.is_empty() && !intersects(t.covers, relevant) {
      continue
    }
    let tid = t.file_path + "::" + t.name
    let (ch, sf, inf) = wrap_untrusted_channel(t.body, "test_string", tid)
    for f in sf {
      push_flag_unique({
        source: f.source,
        category: "secret_redacted",
        action_taken: "redacted",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    for f in inf {
      push_flag_unique({
        source: f.source,
        category: "prompt_injection",
        action_taken: "quarantined_data_only",
        grants_permissions: false,
        snippet_digest: f.snippet_digest,
      })
    }
    tests_out.push({
      test_id: tid,
      file_path: t.file_path,
      summary: ch.delimited_payload,
      is_protected: true,
    })
    if used_entities < limits.max_entities &&
      measure_current_tokens() <= limits.token_budget {
      used_entities = used_entities + 1
    } else {
      let _ = tests_out.pop()
      let reason = if used_entities >= limits.max_entities {
        "max_entities_reached"
      } else {
        "token_budget_exhausted"
      }
      record_deferred("tests", tid, t.file_path, jstr(ch.delimited_payload), reason)
    }
  }

  let sorted_obs = facts.obligations.copy()
  sorted_obs.sort_by(fn(a, b) { a.obligation_id.compare(b.obligation_id) })
  for ob in sorted_obs {
    if is_held_out_path(ob.file_path) {
      excluded.push({
        target: ob.obligation_id,
        reason: "held_out_isolation",
        expansion_handle: None,
      })
      continue
    }
    if !ob.subjects.is_empty() && !intersects(ob.subjects, relevant) {
      continue
    }
    obligations_out.push(ob)
    if used_entities < limits.max_entities &&
      measure_current_tokens() <= limits.token_budget {
      used_entities = used_entities + 1
    } else {
      let _ = obligations_out.pop()
      let reason = if used_entities >= limits.max_entities {
        "max_entities_reached"
      } else {
        "token_budget_exhausted"
      }
      record_deferred("obligations", ob.obligation_id, ob.file_path, jstr(ob.obligation_id), reason)
    }
  }

  // Stage 4: Target body (sanitized + quarantined if prompt-injected)
  if !authoritative.is_empty() {
    match defs_by_id.get(task.target) {
      Some(td) =>
        if !td.body.is_empty() {
          let (sb, qk) = sanitize_body(td.body, task.target, td.file_path)
          match qk {
            Some(q) => {
              knowledge_out.push(q)
              if measure_current_tokens() > limits.token_budget {
                let _ = knowledge_out.pop()
                record_deferred("body", task.target, td.file_path, jstr(q.content), "token_budget_exhausted")
              }
            }
            None =>
              match sb {
                Some(btxt) => {
                  let prev = authoritative[0]
                  authoritative[0] = { ..prev, body: Some(btxt) }
                  if measure_current_tokens() > limits.token_budget {
                    authoritative[0] = prev
                    record_deferred(
                      "body",
                      task.target,
                      td.file_path,
                      "{\"body\":" + jstr(btxt) + ",\"definition\":" + jstr(task.target) + "}",
                      "token_budget_exhausted",
                    )
                  }
                }
                None => ()
              }
          }
        }
      None => ()
    }
  }

  // Stage 5: Wider neighborhood
  let visited : Array[String] = relevant.copy()
  let mut frontier : Array[String] = []
  for x in direct_deps { push_unique_str(frontier, x) }
  for x in direct_callers { push_unique_str(frontier, x) }
  frontier.sort()

  for depth = 2; depth <= limits.max_depth; depth = depth + 1 {
    let next_frontier : Array[String] = []
    for node in frontier {
      let nbs : Array[String] = []
      match outgoing.get(node) {
        Some(a) => for x in a { push_unique_str(nbs, x) }
        None => ()
      }
      match incoming.get(node) {
        Some(a) => for x in a { push_unique_str(nbs, x) }
        None => ()
      }
      nbs.sort()
      for nb in nbs {
        if contains_str(visited, nb) {
          continue
        }
        visited.push(nb)
        next_frontier.push(nb)
        match defs_by_id.get(nb) {
          Some(d) => {
            let (ent_opt, _) = sanitize_def(d, depth, false, false)
            match ent_opt {
              Some(ent) => {
                dependencies.push(ent)
                if used_entities < limits.max_entities &&
                  measure_current_tokens() <= limits.token_budget {
                  used_entities = used_entities + 1
                } else {
                  let _ = dependencies.pop()
                  let reason = if used_entities >= limits.max_entities {
                    "max_entities_reached"
                  } else {
                    "token_budget_exhausted"
                  }
                  record_deferred("neighborhood", nb, d.file_path, def_entry_to_json(ent), reason)
                }
              }
              None => ()
            }
          }
          None => ()
        }
      }
    }
    next_frontier.sort()
    frontier = next_frontier
  }

  for node in frontier {
    let nbs : Array[String] = []
    match outgoing.get(node) {
      Some(a) => for x in a { push_unique_str(nbs, x) }
      None => ()
    }
    match incoming.get(node) {
      Some(a) => for x in a { push_unique_str(nbs, x) }
      None => ()
    }
    nbs.sort()
    for nb in nbs {
      if !contains_str(visited, nb) {
        visited.push(nb)
        match defs_by_id.get(nb) {
          Some(d) => {
            let (ent_opt, _) = sanitize_def(d, limits.max_depth + 1, false, false)
            match ent_opt {
              Some(ent) =>
                record_deferred("neighborhood", nb, d.file_path, def_entry_to_json(ent), "max_depth_reached")
              None => ()
            }
          }
          None => ()
        }
      }
    }
  }

  // Stage 6: Optional knowledge entries
  if knowledge_degraded {
    unsupported.push({
      target: "knowledge_layer",
      reason: "knowledge_layer_unavailable_or_stale_fail_open",
      expansion_handle: None,
    })
  } else {
    let sorted_k = knowledge_entries.copy()
    sorted_k.sort_by(fn(a, b) {
      let c = a.doc_path.compare(b.doc_path)
      if c != 0 { c } else { a.concept_id.compare(b.concept_id) }
    })
    for ke in sorted_k {
      if is_held_out_path(ke.doc_path) {
        excluded.push({
          target: ke.concept_id,
          reason: "held_out_isolation",
          expansion_handle: None,
        })
        continue
      }
      let (ch, sf, inf) = wrap_untrusted_channel(ke.summary, "markdown_doc", ke.doc_path)
      for f in sf {
        push_flag_unique({
          source: f.source,
          category: "secret_redacted",
          action_taken: "redacted",
          grants_permissions: false,
          snippet_digest: f.snippet_digest,
        })
      }
      for f in inf {
        push_flag_unique({
          source: f.source,
          category: "prompt_injection",
          action_taken: "quarantined_data_only",
          grants_permissions: false,
          snippet_digest: f.snippet_digest,
        })
      }
      let sh = if ke.source_hash.is_empty() {
        "doc:sha256:" + sha256_utf8_hex(ch.delimited_payload)
      } else {
        ke.source_hash
      }
      knowledge_out.push({
        source_hash: sh,
        path: ke.doc_path,
        linked_definition: ke.target_def,
        provenance: if ke.provenance.is_empty() {
          "parser_extracted"
        } else {
          ke.provenance
        },
        untrusted: true,
        content: ch.delimited_payload,
      })
      if measure_current_tokens() > limits.token_budget {
        let _ = knowledge_out.pop()
        record_deferred("neighborhood", ke.concept_id, ke.doc_path, jstr(ch.delimited_payload), "token_budget_exhausted")
      }
    }
  }

  excluded.sort_by(fn(a, b) {
    let c = a.reason.compare(b.reason)
    if c != 0 { c } else { a.target.compare(b.target) }
  })
  unsupported.sort_by(fn(a, b) {
    let c = a.target.compare(b.target)
    if c != 0 { c } else { a.reason.compare(b.reason) }
  })
  flagged.sort_by(fn(a, b) {
    let c1 = a.category.compare(b.category)
    if c1 != 0 {
      c1
    } else {
      let c2 = a.source.compare(b.source)
      if c2 != 0 { c2 } else { a.snippet_digest.compare(b.snippet_digest) }
    }
  })
  expansion_handles.sort_by(fn(a, b) { a.handle.compare(b.handle) })
  knowledge_out.sort_by(fn(a, b) {
    let c = a.path.compare(b.path)
    if c != 0 { c } else { a.source_hash.compare(b.source_hash) }
  })

  // Strict deterministic total-budget enforcement pass (never drops security flags or held-out markers)
  while measure_current_tokens() > limits.token_budget {
    if !knowledge_out.is_empty() {
      let _ = knowledge_out.pop()
    } else if !tests_out.is_empty() {
      let _ = tests_out.pop()
    } else if !obligations_out.is_empty() {
      let _ = obligations_out.pop()
    } else if !dependents.is_empty() {
      let _ = dependents.pop()
    } else if !dependencies.is_empty() {
      let _ = dependencies.pop()
    } else if !authoritative.is_empty() && authoritative[0].body != None {
      authoritative[0] = { ..authoritative[0], body: None }
    } else if !expansion_handles.is_empty() {
      let popped = expansion_handles.pop()
      match popped {
        Some(h) => pending_store.remove(h.handle)
        None => ()
      }
      // Also clear dangling expansion_handle references from excluded
      for i = 0; i < excluded.length(); i = i + 1 {
        match excluded[i].expansion_handle {
          Some(eh) =>
            match popped {
              Some(h) =>
                if eh == h.handle {
                  excluded[i] = { ..excluded[i], expansion_handle: None }
                }
              None => ()
            }
          None => ()
        }
      }
    } else if !shared_prefix.is_empty() {
      let _ = shared_prefix.pop()
    } else if !authoritative.is_empty() {
      let _ = authoritative.pop()
    } else {
      let mut drop_idx = -1
      for i = excluded.length() - 1; i >= 0; i = i - 1 {
        if excluded[i].reason != "held_out_isolation" {
          drop_idx = i
          break
        }
      }
      if drop_idx >= 0 {
        let _ = excluded.remove(drop_idx)
      } else {
        // Hard budget enforcement (Gap 53): NEVER exit over token_budget.
        return Err(
          "token_budget_exceeded: minimum required pack (" +
          measure_current_tokens().to_string() +
          " tokens) exceeds token_budget (" +
          limits.token_budget.to_string() +
          ")",
        )
      }
    }
  }

  let make_full = fn(est : Int) -> (String, String) {
    let fl : PackLimits = { ..limits, estimated_tokens: est }
    let bj = serialize_pack_body(
      revision,
      toolchain_digest,
      shared_prefix,
      task,
      authoritative,
      dependencies,
      dependents,
      tests_out,
      obligations_out,
      knowledge_out,
      excluded,
      unsupported,
      flagged,
      expansion_handles,
      fl,
    )
    let pid = "ctx:sha256:" + sha256_utf8_hex(bj)
    let fj = "{\"pack_id\":" +
      jstr(pid) +
      "," +
      bj.unsafe_substring(start=1, end=bj.length())
    (pid, fj)
  }

  let (_, f0) = make_full(0)
  let est1 = estimate_json_tokens(f0)
  let (pid1, f1) = make_full(est1)
  let est2 = estimate_json_tokens(f1)
  let (pack_id, full_json, final_est) = if est2 == est1 {
    (pid1, f1, est1)
  } else {
    let (pid2, f2) = make_full(est2)
    (pid2, f2, est2)
  }
  if final_est > limits.token_budget {
    return Err(
      "token_budget_exceeded: serialized pack (" +
      final_est.to_string() +
      " tokens) exceeds token_budget (" +
      limits.token_budget.to_string() +
      ")",
    )
  }
  let final_limits : PackLimits = { ..limits, estimated_tokens: final_est }

  let bound_store : Map[String, ExpansionStoreEntry] = Map([])
  for hid, tuple in pending_store {
    let (fpath, content_dig, pjson) = tuple
    let entry_dig = match hmac_key {
      Some(secret) =>
        compute_expansion_handle_mac(secret, pack_id, hid, fpath, pjson)
      None => content_dig
    }
    bound_store.set(hid, {
      pack_id,
      handle: hid,
      file_path: fpath,
      payload_digest: entry_dig,
      payload_json: pjson,
    })
  }

  let pack : ContextPack = {
    schema: context_pack_schema,
    pack_id,
    revision,
    toolchain_digest,
    shared_prefix,
    task,
    authoritative,
    dependencies,
    dependents,
    tests: tests_out,
    obligations: obligations_out,
    knowledge: knowledge_out,
    excluded,
    unsupported,
    flagged,
    expansion_handles,
    limits: final_limits,
    canonical_json: full_json,
  }
  Ok((pack, bound_store))
}

///|
/// Expands pack-scoped handles, enforcing pack_id, payload authentication
/// (keyed HMAC-SHA256 when `hmac_key` is supplied, or unkeyed SHA-256 content
/// digest otherwise), held-out isolation, secret redaction, and total budget.
pub fn expand_pack(
  pack : ContextPack,
  store : Map[String, ExpansionStoreEntry],
  handles : Array[String],
  token_budget? : Int = 8000,
  hmac_key? : String,
) -> ExpansionResult {
  let declared : Array[String] = []
  for h in pack.expansion_handles {
    declared.push(h.handle)
  }
  let uniq : Array[String] = []
  for h in handles {
    push_unique_str(uniq, h)
  }
  uniq.sort()
  let resolved : Array[ExpansionItem] = []
  let missing : Array[String] = []
  let rejected : Array[String] = []
  let truncated : Array[String] = []
  let mut used = 40 // Envelope metadata overhead
  for h in uniq {
    if !contains_str(declared, h) {
      rejected.push(h + ":handle_not_declared_by_pack")
      continue
    }
    match store.get(h) {
      None => missing.push(h)
      Some(entry) => {
        if entry.pack_id != pack.pack_id {
          rejected.push(h + ":pack_id_mismatch")
          continue
        }
        if is_held_out_path(entry.file_path) {
          rejected.push(h + ":held_out_isolation")
          continue
        }
        let expected_dig = match hmac_key {
          Some(secret) => {
            let mac = compute_expansion_handle_mac(
              secret,
              pack.pack_id,
              h,
              entry.file_path,
              entry.payload_json,
            )
            if entry.payload_digest != mac {
              rejected.push(h + ":hmac_authentication_failed")
              continue
            }
            mac
          }
          None => {
            if entry.payload_digest.has_prefix("hmac-sha256:") {
              rejected.push(h + ":hmac_key_required")
              continue
            }
            let content_dig = "sha256:" + sha256_utf8_hex(entry.payload_json)
            if entry.payload_digest != content_dig {
              rejected.push(h + ":payload_digest_mismatch")
              continue
            }
            content_dig
          }
        }
        let safe_payload = scan_secrets(entry.payload_json, "expand:" + h).redacted_text
        let cost = estimate_json_tokens(safe_payload) + 20
        if used + cost > token_budget {
          truncated.push(h)
        } else {
          resolved.push({
            handle: h,
            payload_digest: expected_dig,
            payload_json: safe_payload,
          })
          used = used + cost
        }
      }
    }
  }
  let digest_input = pack.pack_id +
    "|" +
    pack.revision +
    "|" +
    used.to_string() +
    "|" +
    resolved.length().to_string()
  let expansion_digest = "ctx:sha256:" + sha256_utf8_hex(digest_input)
  {
    pack_id: pack.pack_id,
    revision: pack.revision,
    resolved,
    missing,
    rejected,
    truncated,
    tokens_used: used,
    token_budget,
    expansion_digest,
  }
}
