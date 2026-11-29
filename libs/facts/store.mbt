///|
fn is_forbidden_merged_key(key : String) -> Bool {
  key == "confidence" ||
  key == "merged_confidence" ||
  key == "combined_score" ||
  key == "merged_provenance" ||
  key == "provenance_classes"
}

///|
fn is_valid_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for ch in s {
    let ok = (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f')
    if !ok {
      return false
    }
  }
  true
}

///|
/// Validate `tc:sha256:<64-lowercase-hex>` format.
pub fn validate_toolchain_digest(tc : String) -> Unit raise FactError {
  if !tc.has_prefix("tc:sha256:") {
    raise InvalidIdentifier(
      "ToolchainDigest must start with 'tc:sha256:': \{tc}",
    )
  }
  let hex = tc[10:].to_owned()
  if !is_valid_hex64(hex) {
    raise InvalidIdentifier(
      "ToolchainDigest must contain 64 lowercase hex chars: \{tc}",
    )
  }
}

///|
/// Validate `rev:<git-sha>` format.
pub fn validate_revision_id(rev : String) -> Unit raise FactError {
  if !rev.has_prefix("rev:") || rev.length() < 11 {
    raise InvalidIdentifier(
      "RevisionId must start with 'rev:' and a commit sha: \{rev}",
    )
  }
}

///|
/// Validate raw untyped edge strings before ingestion (catches `proves`, merged provenance, cross-revision).
pub fn validate_raw_edge_fields(
  shard_revision : String,
  edge_id : String,
  rel_type_raw : String,
  edge_revision : String,
  from_revision : String,
  to_revision : String,
  provenance_raw : String,
  extra_props : Array[(String, String)],
) -> (RelationshipType, ProvenanceClass) raise FactError {
  let rel = parse_relationship_type(rel_type_raw)
  let prov = parse_provenance_class(provenance_raw)
  if edge_revision != shard_revision ||
    from_revision != shard_revision ||
    to_revision != shard_revision {
    raise CrossRevisionEdge(
      "Edge '\{edge_id}' crosses revisions (shard=\{shard_revision}, edge=\{edge_revision}, from=\{from_revision}, to=\{to_revision})",
    )
  }
  for kv in extra_props {
    if is_forbidden_merged_key(kv.0) {
      raise MergedProvenanceForbidden(
        "Edge '\{edge_id}' contains forbidden merged confidence key '\{kv.0}'",
      )
    }
  }
  (rel, prov)
}

///|
/// Strict fact shard ingestion validation (enforces schema v1, single-revision edges, non-merged provenance).
pub fn validate_shard(shard : FactShard) -> Unit raise FactError {
  require_schema_version(shard.schema, fact_schema_v1)
  validate_revision_id(shard.revision)
  validate_toolchain_digest(shard.toolchain_digest)
  match shard.shard_key {
    Some(sk) => require_schema_version(sk.schema_version, fact_schema_v1)
    None => ()
  }
  for ent in shard.entities {
    if ent.revision != shard.revision {
      raise CrossRevisionEdge(
        "Entity '\{ent.entity_id}' revision '\{ent.revision}' != shard revision '\{shard.revision}'",
      )
    }
    for kv in ent.extra_props {
      if is_forbidden_merged_key(kv.0) {
        raise MergedProvenanceForbidden(
          "Entity '\{ent.entity_id}' contains forbidden merged confidence key '\{kv.0}'",
        )
      }
    }
  }
  for edge in shard.edges {
    if edge.revision != shard.revision ||
      edge.from_revision != shard.revision ||
      edge.to_revision != shard.revision {
      raise CrossRevisionEdge(
        "Edge '\{edge.edge_id}' crosses revisions (shard=\{shard.revision}, edge=\{edge.revision}, from=\{edge.from_revision}, to=\{edge.to_revision})",
      )
    }
    for kv in edge.extra_props {
      if is_forbidden_merged_key(kv.0) {
        raise MergedProvenanceForbidden(
          "Edge '\{edge.edge_id}' contains forbidden merged confidence key '\{kv.0}'",
        )
      }
    }
  }
}

///|
/// Ephemeral candidate overlay state tracked in the object store.
#derive(Debug, Eq)
pub(all) struct CandidateOverlay {
  candidate_id : String
  base_manifest_digest : String
  overlay_shards : Map[String, String]
  expires_at_unix_s : Int64
  mut expired : Bool
}

///|
/// Pure MoonBit sharded content-addressed object store + revision-scoped typed fact store.
pub struct ShardedObjectStore {
  shards : Map[String, FactShard]
  manifests : Map[String, GraphManifest]
  revision_index : Map[String, String]
  overlays : Map[String, CandidateOverlay]
  revision_entities : Map[String, Array[EntityRecord]]
  revision_edges : Map[String, Array[EdgeRecord]]
  mut shard_writes : Int32
  mut manifest_writes : Int32
}

///|
pub fn ShardedObjectStore::new() -> ShardedObjectStore {
  {
    shards: Map([]),
    manifests: Map([]),
    revision_index: Map([]),
    overlays: Map([]),
    revision_entities: Map([]),
    revision_edges: Map([]),
    shard_writes: 0,
    manifest_writes: 0,
  }
}

///|
fn rev_index_key(revision : String, toolchain_digest : String) -> String {
  revision + "|" + toolchain_digest
}

///|
/// Validate and store a content-addressed shard with structural sharing.
/// Returns `(shard_digest, wrote_new)`. Untouched shards return `wrote_new = false`.
pub fn ShardedObjectStore::write_shard(
  self : ShardedObjectStore,
  shard : FactShard,
) -> (String, Bool) raise FactError {
  validate_shard(shard)
  let digest = compute_shard_digest(shard)
  if self.shards.contains(digest) {
    (digest, false)
  } else {
    self.shards.set(digest, shard)
    self.shard_writes = self.shard_writes + 1
    (digest, true)
  }
}

///|
pub fn ShardedObjectStore::get_shard(
  self : ShardedObjectStore,
  shard_digest : String,
) -> FactShard? {
  self.shards.get(shard_digest)
}

///|
pub fn ShardedObjectStore::shard_count(self : ShardedObjectStore) -> Int32 {
  self.shards.length()
}

///|
pub fn ShardedObjectStore::manifest_count(self : ShardedObjectStore) -> Int32 {
  self.manifests.length()
}

///|
pub fn ShardedObjectStore::total_shard_writes(
  self : ShardedObjectStore,
) -> Int32 {
  self.shard_writes
}

///|
/// Publish an immutable accepted manifest, verifying all referenced shards exist
/// and indexing `(revision, toolchain_digest) -> manifest_digest`.
pub fn ShardedObjectStore::publish_manifest(
  self : ShardedObjectStore,
  revision : String,
  toolchain_digest : String,
  package_shards : Array[(String, String)],
  knowledge_layer? : String,
  parent_revision? : String,
  hmac_key? : String,
  key_id~ : String = "publish-pipeline-v1",
) -> GraphManifest raise FactError {
  validate_revision_id(revision)
  validate_toolchain_digest(toolchain_digest)
  let sorted_shards = sort_pairs(package_shards)
  for pair in sorted_shards {
    match self.shards.get(pair.1) {
      None =>
        raise MissingShard(
          "Missing shard \{pair.1} for package '\{pair.0}' when publishing \{revision}",
        )
      Some(sh) => {
        validate_shard(sh)
        if sh.package_name != pair.0 {
          raise SchemaValidationFailed(
            "Shard \{pair.1} belongs to package '\{sh.package_name}', expected '\{pair.0}' when publishing \{revision}",
          )
        }
        if sh.toolchain_digest != toolchain_digest {
          raise SchemaValidationFailed(
            "Shard \{pair.1} toolchain '\{sh.toolchain_digest}' != manifest toolchain '\{toolchain_digest}'",
          )
        }
        let recomputed = compute_shard_digest(sh)
        if recomputed != pair.1 {
          raise ManifestDigestMismatch(
            "Shard integrity mismatch for package '\{pair.0}': expected \{pair.1}, computed \{recomputed}",
          )
        }
      }
    }
  }
  let base_manifest : GraphManifest = {
    schema: manifest_schema_v1,
    revision,
    toolchain_digest,
    fact_schema: fact_schema_v1,
    shards: sorted_shards,
    knowledge_layer,
    manifest_digest: None,
    parent_revision,
    signature: None,
    overlay: None,
  }
  let signed = match hmac_key {
    Some(k) => sign_manifest_hmac(base_manifest, k, key_id)
    None =>
      {
        ..base_manifest,
        manifest_digest: Some(compute_manifest_digest(base_manifest)),
      }
  }
  let digest = verify_manifest(signed, secret_key?=hmac_key)
  if !self.manifests.contains(digest) {
    self.manifests.set(digest, signed)
    self.manifest_writes = self.manifest_writes + 1
  }
  self.revision_index.set(rev_index_key(revision, toolchain_digest), digest)

  // Materialize single-revision query view preserving distinct provenance classes.
  let ents : Array[EntityRecord] = []
  let edges : Array[EdgeRecord] = []
  let seen_ent : Map[String, Bool] = Map([])
  let seen_edge : Map[String, Bool] = Map([])
  for pair in sorted_shards {
    match self.shards.get(pair.1) {
      Some(sh) => {
        for e in sh.entities {
          let ek = e.entity_id + "|" + e.provenance.to_wire()
          if !seen_ent.contains(ek) {
            seen_ent.set(ek, true)
            ents.push({ ..e, revision, })
          }
        }
        for ed in sh.edges {
          // Provenance is part of edge identity so distinct classes are NEVER merged.
          let dk = ed.rel_type.to_wire() +
            "|" +
            ed.from_id +
            "|" +
            ed.to_id +
            "|" +
            ed.provenance.to_wire()
          if !seen_edge.contains(dk) {
            seen_edge.set(dk, true)
            edges.push({
              ..ed,
              revision,
              from_revision: revision,
              to_revision: revision,
            })
          }
        }
      }
      None => ()
    }
  }
  self.revision_entities.set(revision, ents)
  self.revision_edges.set(revision, edges)
  signed
}

///|
pub fn ShardedObjectStore::lookup_manifest(
  self : ShardedObjectStore,
  revision : String,
  toolchain_digest : String,
  hmac_key? : String,
) -> GraphManifest? raise FactError {
  match self.revision_index.get(rev_index_key(revision, toolchain_digest)) {
    None => None
    Some(md) =>
      match self.manifests.get(md) {
        None => None
        Some(m) => {
          let _ = verify_manifest(m, secret_key?=hmac_key)
          Some(m)
        }
      }
  }
}

///|
/// Create an ephemeral candidate overlay over an accepted base manifest.
pub fn ShardedObjectStore::create_overlay(
  self : ShardedObjectStore,
  candidate_id : String,
  base_manifest_digest : String,
  local_shards : Array[(String, FactShard)],
  ttl_s : Int64,
  now_unix_s : Int64,
) -> CandidateOverlay raise FactError {
  if !self.manifests.contains(base_manifest_digest) {
    raise MissingShard("Unknown base manifest: \{base_manifest_digest}")
  }
  let ov_map : Map[String, String] = Map([])
  for item in local_shards {
    let (dig, _) = self.write_shard(item.1)
    ov_map.set(item.0, dig)
  }
  let overlay : CandidateOverlay = {
    candidate_id,
    base_manifest_digest,
    overlay_shards: ov_map,
    expires_at_unix_s: now_unix_s + ttl_s,
    expired: false,
  }
  self.overlays.set(candidate_id, overlay)
  overlay
}

///|
/// Resolve effective package -> shard_digest mapping for a candidate overlay.
/// Rejects expired or abandoned overlays cleanly.
pub fn ShardedObjectStore::resolve_overlay_shards(
  self : ShardedObjectStore,
  candidate_id : String,
  now_unix_s : Int64,
) -> Map[String, String] raise FactError {
  match self.overlays.get(candidate_id) {
    None => raise OverlayExpired("Unknown candidate overlay: \{candidate_id}")
    Some(ov) => {
      if ov.expired || now_unix_s > ov.expires_at_unix_s {
        raise OverlayExpired("Candidate overlay '\{candidate_id}' has expired")
      }
      match self.manifests.get(ov.base_manifest_digest) {
        None =>
          raise MissingShard(
            "Base manifest missing: \{ov.base_manifest_digest}",
          )
        Some(base) => {
          let eff : Map[String, String] = Map([])
          for pair in base.shards {
            eff.set(pair.0, pair.1)
          }
          for pkg, dig in ov.overlay_shards {
            eff.set(pkg, dig)
          }
          eff
        }
      }
    }
  }
}

///|
/// Expire overlays whose TTL passed and garbage-collect unreferenced shards.
/// Shards referenced by ANY accepted manifest are never deleted.
pub fn ShardedObjectStore::expire_and_gc_overlays(
  self : ShardedObjectStore,
  now_unix_s : Int64,
) -> (Int32, Int32) {
  let mut expired_count = 0
  for _, ov in self.overlays {
    if !ov.expired && now_unix_s > ov.expires_at_unix_s {
      ov.expired = true
      expired_count = expired_count + 1
    }
  }
  let live_shards : Map[String, Bool] = Map([])
  for _, man in self.manifests {
    for pair in man.shards {
      live_shards.set(pair.1, true)
    }
  }
  for _, ov in self.overlays {
    if !ov.expired {
      for _, dig in ov.overlay_shards {
        live_shards.set(dig, true)
      }
    }
  }
  let to_remove : Array[String] = []
  for dig, _ in self.shards {
    if !live_shards.contains(dig) {
      to_remove.push(dig)
    }
  }
  for dig in to_remove {
    self.shards.remove(dig)
  }
  (expired_count, to_remove.length())
}

///|
/// Query entities in a single revision matching optional filters.
pub fn ShardedObjectStore::find_definitions(
  self : ShardedObjectStore,
  revision : String,
  name_contains? : String,
  package_filter? : String,
  kind_filter? : String,
) -> Array[EntityRecord] {
  let out : Array[EntityRecord] = []
  match self.revision_entities.get(revision) {
    None => out
    Some(ents) => {
      for e in ents {
        let is_def = match e.entity_type {
          LogicalDefinition | DefinitionVersion => true
          _ => false
        }
        if !is_def {
          continue
        }
        match package_filter {
          Some(p) => if e.package_name != p { continue }
          None => ()
        }
        match kind_filter {
          Some(k) =>
            match e.kind {
              Some(ek) => if ek != k { continue }
              None => continue
            }
          None => ()
        }
        match name_contains {
          Some(q) => {
            let name_hit = match e.name {
              Some(n) => n.contains(q)
              None => false
            }
            let lid_hit = match e.logical_id {
              Some(l) => l.contains(q)
              None => false
            }
            if !name_hit && !lid_hit {
              continue
            }
          }
          None => ()
        }
        out.push(e)
      }
      out
    }
  }
}

///|
/// Return all edges between two endpoints in one revision (distinct provenance classes preserved).
pub fn ShardedObjectStore::edges_between(
  self : ShardedObjectStore,
  revision : String,
  from_id : String,
  to_id : String,
) -> Array[EdgeRecord] {
  let out : Array[EdgeRecord] = []
  match self.revision_edges.get(revision) {
    None => out
    Some(edges) => {
      for e in edges {
        if e.from_id == from_id && e.to_id == to_id {
          out.push(e)
        }
      }
      out
    }
  }
}

///|
/// Bounded BFS traversal over `DEPENDS_ON` / `CALLS` edges in one revision.
pub fn ShardedObjectStore::traverse_dependencies(
  self : ShardedObjectStore,
  revision : String,
  start_id : String,
  outbound : Bool,
  max_depth : Int32,
  authoritative_only~ : Bool = false,
) -> Array[(Int32, EdgeRecord)] {
  let hits : Array[(Int32, EdgeRecord)] = []
  match self.revision_edges.get(revision) {
    None => hits
    Some(all_edges) => {
      let visited : Map[String, Bool] = Map([])
      visited.set(start_id, true)
      let queue : Array[(String, Int32)] = [(start_id, 0)]
      let mut head = 0
      while head < queue.length() {
        let (cur, depth) = queue[head]
        head = head + 1
        if depth >= max_depth {
          continue
        }
        for e in all_edges {
          let rel_ok = match e.rel_type {
            DEPENDS_ON | CALLS => true
            _ => false
          }
          if !rel_ok {
            continue
          }
          if authoritative_only && !e.provenance.is_authoritative_code() {
            continue
          }
          let matches = if outbound { e.from_id == cur } else { e.to_id == cur }
          if matches {
            hits.push((depth + 1, e))
            let nxt = if outbound { e.to_id } else { e.from_id }
            if !visited.contains(nxt) {
              visited.set(nxt, true)
              queue.push((nxt, depth + 1))
            }
          }
        }
      }
      hits
    }
  }
}

///|
/// Export revision entities and edges for downstream exporters (`libs/export`).
pub fn ShardedObjectStore::export_revision_facts(
  self : ShardedObjectStore,
  revision : String,
) -> (Array[EntityRecord], Array[EdgeRecord]) {
  let ents = match self.revision_entities.get(revision) {
    Some(a) => a.copy()
    None => []
  }
  let edges = match self.revision_edges.get(revision) {
    Some(a) => a.copy()
    None => []
  }
  (ents, edges)
}

///|
/// Schema migration & forward-compatibility guard: parses JSON header and enforces v1 schema.
pub fn check_json_schema_version(
  raw_json : String,
  expected_schema : String,
) -> String raise FactError {
  let parsed = @json.parse(raw_json) catch {
    err => raise ParseError("Invalid JSON: \{err}")
  }
  match parsed {
    Object(map) =>
      match map.get("schema") {
        Some(String(ver)) => {
          require_schema_version(ver, expected_schema)
          ver
        }
        _ => raise UnsupportedSchemaVersion("Missing string 'schema' field")
      }
    _ => raise ParseError("Expected top-level JSON object")
  }
}
