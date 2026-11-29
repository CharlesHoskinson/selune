///|
/// Compute lowercase SHA-256 hex digest of UTF-8 encoded string bytes.
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
/// Compute lowercase HMAC-SHA256 hex digest over UTF-8 key and message bytes.
pub fn hmac_sha256_utf8_hex(key : String, message : String) -> String {
  let k = @utf8.encode(key)
  let m = @utf8.encode(message)
  @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k[:], m[:]))
}

///|
/// Source span coordinates for definitions and call sites (0-based line/col).
#derive(Debug, Eq)
pub(all) struct SourceSpan {
  file_path : String
  start_line : Int32
  start_col : Int32
  end_line : Int32
  end_col : Int32
}

///|
/// Optional attribution metadata (never holds a merged confidence score).
#derive(Debug, Eq)
pub(all) struct ProvenanceMeta {
  extractor : String?
  source_document_hash : String?
  model_id : String?
  prompt_version : String?
}

///|
/// Revision-scoped entity fact record.
#derive(Debug, Eq)
pub(all) struct EntityRecord {
  entity_id : String
  entity_type : EntityType
  revision : String
  package_name : String
  provenance : ProvenanceClass
  logical_id : String?
  interface_digest : String?
  body_digest : String?
  closure_digest : String?
  name : String?
  kind : String?
  visibility : String?
  signature : String?
  doc_comment : String?
  span : SourceSpan?
  extra_props : Array[(String, String)]
  provenance_meta : ProvenanceMeta?
}

///|
/// Revision-scoped edge fact record (from_revision == revision == to_revision).
#derive(Debug, Eq)
pub(all) struct EdgeRecord {
  edge_id : String
  rel_type : RelationshipType
  revision : String
  from_revision : String
  from_id : String
  to_revision : String
  to_id : String
  provenance : ProvenanceClass
  call_site_file : String?
  call_site_line : Int32?
  call_site_col : Int32?
  extra_props : Array[(String, String)]
  provenance_meta : ProvenanceMeta?
}

///|
/// Deterministic shard key inputs per Architecture Sec 11.
#derive(Debug, Eq)
pub(all) struct ShardKey {
  package_source_digest : String
  dependency_interface_digests : Array[(String, String)]
  toolchain_digest : String
  schema_version : String
}

///|
/// Per-package fact shard (`moonbit-source-facts/1`).
#derive(Debug, Eq)
pub(all) struct FactShard {
  schema : String
  revision : String
  toolchain_digest : String
  package_name : String
  shard_key : ShardKey?
  entities : Array[EntityRecord]
  edges : Array[EdgeRecord]
}

///|
/// Manifest cryptographic signature record.
#derive(Debug, Eq)
pub(all) struct ManifestSignature {
  algorithm : String
  key_id : String
  signature_hex : String
}

///|
/// Ephemeral candidate overlay descriptor layered on top of a base manifest.
#derive(Debug, Eq)
pub(all) struct OverlayMeta {
  candidate_id : String
  base_manifest_digest : String
  expires_at_unix_s : Int64
}

///|
/// Immutable content-addressed graph manifest (`moonbit-graph-manifest/1`).
#derive(Debug, Eq)
pub(all) struct GraphManifest {
  schema : String
  revision : String
  toolchain_digest : String
  fact_schema : String
  shards : Array[(String, String)]
  knowledge_layer : String?
  manifest_digest : String?
  parent_revision : String?
  signature : ManifestSignature?
  overlay : OverlayMeta?
}

///|
/// Minimal JSON string escaping for deterministic canonical JSON serialization.
pub fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn sort_pairs(pairs : Array[(String, String)]) -> Array[(String, String)] {
  let out = pairs.copy()
  out.sort_by(fn(a, b) {
    let cmp = a.0.compare(b.0)
    if cmp != 0 {
      cmp
    } else {
      a.1.compare(b.1)
    }
  })
  out
}

///|
fn write_kv_pairs_json(
  sb : StringBuilder,
  pairs : Array[(String, String)],
) -> Unit {
  let sorted = sort_pairs(pairs)
  sb.write_char('{')
  for i = 0; i < sorted.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape(sorted[i].0))
    sb.write_char(':')
    sb.write_string(json_escape(sorted[i].1))
  }
  sb.write_char('}')
}

///|
fn write_span_json(sb : StringBuilder, sp : SourceSpan) -> Unit {
  sb.write_string("{\"end_col\":")
  sb.write_string(sp.end_col.to_string())
  sb.write_string(",\"end_line\":")
  sb.write_string(sp.end_line.to_string())
  sb.write_string(",\"file_path\":")
  sb.write_string(json_escape(sp.file_path))
  sb.write_string(",\"start_col\":")
  sb.write_string(sp.start_col.to_string())
  sb.write_string(",\"start_line\":")
  sb.write_string(sp.start_line.to_string())
  sb.write_char('}')
}

///|
/// Canonical JSON encoding for a `ShardKey` (sorted keys).
pub fn ShardKey::to_canonical_json(self : ShardKey) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"dependency_interface_digests\":")
  write_kv_pairs_json(sb, self.dependency_interface_digests)
  sb.write_string(",\"package_source_digest\":")
  sb.write_string(json_escape(self.package_source_digest))
  sb.write_string(",\"schema_version\":")
  sb.write_string(json_escape(self.schema_version))
  sb.write_string(",\"toolchain_digest\":")
  sb.write_string(json_escape(self.toolchain_digest))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Content-addressed shard key digest (`sha256:<hex>`).
pub fn compute_shard_key_digest(key : ShardKey) -> String {
  "sha256:" + sha256_utf8_hex(key.to_canonical_json())
}

///|
fn write_entity_canonical_json_impl(
  sb : StringBuilder,
  ent : EntityRecord,
  include_revision : Bool,
) -> Unit {
  sb.write_string("{\"entity_id\":")
  sb.write_string(json_escape(ent.entity_id))
  sb.write_string(",\"entity_type\":")
  sb.write_string(json_escape(ent.entity_type.to_label()))
  sb.write_string(",\"package\":")
  sb.write_string(json_escape(ent.package_name))
  sb.write_string(",\"properties\":{")
  let fields : Array[(String, String)] = []
  match ent.body_digest {
    Some(v) => fields.push(("body_digest", json_escape(v)))
    None => ()
  }
  match ent.closure_digest {
    Some(v) => fields.push(("closure_digest", json_escape(v)))
    None => ()
  }
  match ent.doc_comment {
    Some(v) => fields.push(("doc_comment", json_escape(v)))
    None => ()
  }
  match ent.interface_digest {
    Some(v) => fields.push(("interface_digest", json_escape(v)))
    None => ()
  }
  match ent.kind {
    Some(v) => fields.push(("kind", json_escape(v)))
    None => ()
  }
  match ent.logical_id {
    Some(v) => fields.push(("logical_id", json_escape(v)))
    None => ()
  }
  match ent.name {
    Some(v) => fields.push(("name", json_escape(v)))
    None => ()
  }
  match ent.signature {
    Some(v) => fields.push(("signature", json_escape(v)))
    None => ()
  }
  match ent.span {
    Some(sp) => {
      let sp_sb = StringBuilder()
      write_span_json(sp_sb, sp)
      fields.push(("span", sp_sb.to_string()))
    }
    None => ()
  }
  match ent.visibility {
    Some(v) => fields.push(("visibility", json_escape(v)))
    None => ()
  }
  for kv in sort_pairs(ent.extra_props) {
    fields.push((kv.0, json_escape(kv.1)))
  }
  fields.sort_by(fn(a, b) { a.0.compare(b.0) })
  for i = 0; i < fields.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape(fields[i].0))
    sb.write_char(':')
    sb.write_string(fields[i].1)
  }
  sb.write_string("},\"provenance\":")
  sb.write_string(json_escape(ent.provenance.to_wire()))
  if include_revision {
    sb.write_string(",\"revision\":")
    sb.write_string(json_escape(ent.revision))
  }
  sb.write_char('}')
}

///|
fn write_edge_canonical_json_impl(
  sb : StringBuilder,
  edge : EdgeRecord,
  include_revision : Bool,
) -> Unit {
  sb.write_string("{\"edge_id\":")
  sb.write_string(json_escape(edge.edge_id))
  sb.write_string(",\"from_id\":")
  sb.write_string(json_escape(edge.from_id))
  if include_revision {
    sb.write_string(",\"from_revision\":")
    sb.write_string(json_escape(edge.from_revision))
  }
  sb.write_string(",\"properties\":")
  let ep = edge.extra_props.copy()
  match edge.call_site_file {
    Some(f) => ep.push(("call_site_file", f))
    None => ()
  }
  match edge.call_site_line {
    Some(l) => ep.push(("call_site_line", l.to_string()))
    None => ()
  }
  match edge.call_site_col {
    Some(c) => ep.push(("call_site_col", c.to_string()))
    None => ()
  }
  write_kv_pairs_json(sb, ep)
  sb.write_string(",\"provenance\":")
  sb.write_string(json_escape(edge.provenance.to_wire()))
  sb.write_string(",\"rel_type\":")
  sb.write_string(json_escape(edge.rel_type.to_wire()))
  if include_revision {
    sb.write_string(",\"revision\":")
    sb.write_string(json_escape(edge.revision))
  }
  sb.write_string(",\"to_id\":")
  sb.write_string(json_escape(edge.to_id))
  if include_revision {
    sb.write_string(",\"to_revision\":")
    sb.write_string(json_escape(edge.to_revision))
  }
  sb.write_char('}')
}

///|
fn write_shard_canonical_json_impl(
  shard : FactShard,
  include_revision : Bool,
) -> String {
  let ents = shard.entities.copy()
  ents.sort_by(fn(a, b) {
    let cmp = a.entity_id.compare(b.entity_id)
    if cmp != 0 {
      cmp
    } else {
      a.provenance.to_wire().compare(b.provenance.to_wire())
    }
  })
  let edges = shard.edges.copy()
  edges.sort_by(fn(a, b) {
    let cmp = a.edge_id.compare(b.edge_id)
    if cmp != 0 {
      cmp
    } else {
      let c2 = a.rel_type.to_wire().compare(b.rel_type.to_wire())
      if c2 != 0 {
        c2
      } else {
        a.provenance.to_wire().compare(b.provenance.to_wire())
      }
    }
  })

  let sb = StringBuilder()
  sb.write_string("{\"edges\":[")
  for i = 0; i < edges.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_edge_canonical_json_impl(sb, edges[i], include_revision)
  }
  sb.write_string("],\"entities\":[")
  for i = 0; i < ents.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_entity_canonical_json_impl(sb, ents[i], include_revision)
  }
  sb.write_string("],\"package\":")
  sb.write_string(json_escape(shard.package_name))
  if include_revision {
    sb.write_string(",\"revision\":")
    sb.write_string(json_escape(shard.revision))
  }
  sb.write_string(",\"schema\":")
  sb.write_string(json_escape(shard.schema))
  match shard.shard_key {
    Some(sk) => {
      sb.write_string(",\"shard_key\":")
      sb.write_string(sk.to_canonical_json())
    }
    None => ()
  }
  sb.write_string(",\"toolchain_digest\":")
  sb.write_string(json_escape(shard.toolchain_digest))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Deterministic canonical JSON for a `FactShard` (sorted entities, edges, keys).
pub fn FactShard::to_canonical_json(self : FactShard) -> String {
  write_shard_canonical_json_impl(self, true)
}

///|
/// Revision-agnostic canonical JSON for structural sharing across revisions
/// (omits volatile `revision` / `from_revision` / `to_revision` fields while
/// preserving all entities, edges, provenance classes, `package`, `shard_key`, and `toolchain_digest`).
pub fn FactShard::to_revision_agnostic_canonical_json(self : FactShard) -> String {
  write_shard_canonical_json_impl(self, false)
}

///|
/// Content-addressed shard digest (`sha256:<hex>`) keyed by `compute_shard_key_digest`
/// and the revision-agnostic shard body so identical unchanged packages share one shard across revisions.
pub fn compute_shard_digest(shard : FactShard) -> String {
  let body_hex = sha256_utf8_hex(shard.to_revision_agnostic_canonical_json())
  match shard.shard_key {
    Some(sk) => {
      let key_dig = compute_shard_key_digest(sk)
      "sha256:" +
      sha256_utf8_hex(key_dig + "|" + shard.package_name + "|" + body_hex)
    }
    None => "sha256:" + body_hex
  }
}

///|
/// Canonical core JSON for manifest digest computation.
pub fn GraphManifest::to_core_canonical_json(self : GraphManifest) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"fact_schema\":")
  sb.write_string(json_escape(self.fact_schema))
  sb.write_string(",\"knowledge_layer\":")
  match self.knowledge_layer {
    Some(k) => sb.write_string(json_escape(k))
    None => sb.write_string("null")
  }
  match self.overlay {
    Some(ov) => {
      sb.write_string(",\"overlay\":{\"base_manifest_digest\":")
      sb.write_string(json_escape(ov.base_manifest_digest))
      sb.write_string(",\"candidate_id\":")
      sb.write_string(json_escape(ov.candidate_id))
      sb.write_string(",\"expires_at_unix_s\":")
      sb.write_string(ov.expires_at_unix_s.to_string())
      sb.write_char('}')
    }
    None => ()
  }
  match self.parent_revision {
    Some(pr) => {
      sb.write_string(",\"parent_revision\":")
      sb.write_string(json_escape(pr))
    }
    None => ()
  }
  sb.write_string(",\"revision\":")
  sb.write_string(json_escape(self.revision))
  sb.write_string(",\"schema\":")
  sb.write_string(json_escape(self.schema))
  sb.write_string(",\"shards\":")
  write_kv_pairs_json(sb, self.shards)
  sb.write_string(",\"toolchain_digest\":")
  sb.write_string(json_escape(self.toolchain_digest))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Content-addressed manifest digest (`man:sha256:<hex>`).
pub fn compute_manifest_digest(manifest : GraphManifest) -> String {
  "man:sha256:" + sha256_utf8_hex(manifest.to_core_canonical_json())
}

///|
/// Sign a manifest digest with HMAC-SHA256.
pub fn sign_manifest_hmac(
  manifest : GraphManifest,
  secret_key : String,
  key_id : String,
) -> GraphManifest {
  let digest = compute_manifest_digest(manifest)
  let sig_hex = hmac_sha256_utf8_hex(secret_key, digest)
  {
    ..manifest,
    manifest_digest: Some(digest),
    signature: Some({
      algorithm: "hmac-sha256",
      key_id,
      signature_hex: sig_hex,
    }),
  }
}

///|
/// Verify manifest schema version, canonical content digest, and optional HMAC-SHA256 signature.
pub fn verify_manifest(
  manifest : GraphManifest,
  secret_key? : String,
) -> String raise FactError {
  require_schema_version(manifest.schema, manifest_schema_v1)
  require_schema_version(manifest.fact_schema, fact_schema_v1)
  let expected = compute_manifest_digest(manifest)
  match manifest.manifest_digest {
    Some(declared) =>
      if declared != expected {
        raise ManifestDigestMismatch(
          "Manifest digest mismatch: declared=\{declared}, computed=\{expected}",
        )
      }
    None => ()
  }
  match secret_key {
    Some(k) =>
      match manifest.signature {
        None =>
          raise ManifestSignatureInvalid(
            "Manifest signature required but missing",
          )
        Some(sig) => {
          if sig.algorithm != "hmac-sha256" {
            raise ManifestSignatureInvalid(
              "Unsupported signature algorithm: \{sig.algorithm}",
            )
          }
          let expected_sig = hmac_sha256_utf8_hex(k, expected)
          if sig.signature_hex != expected_sig {
            raise ManifestSignatureInvalid(
              "Manifest HMAC-SHA256 signature invalid",
            )
          }
        }
      }
    None => ()
  }
  expected
}
