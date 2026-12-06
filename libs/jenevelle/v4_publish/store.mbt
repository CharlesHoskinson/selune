///|
/// Durable asset storage authority boundary (`R1-H02`, `SWB4-241`, `SWB4-242`,
/// `SWB4-245`, `SWB4-246`).
///
/// Separates immutable content-addressed GLB payload storage (`v4_assets/<sha256>.glb`)
/// from transactional IndexedDB metadata CAS (`jenevelle-v4-assets-meta`).
///
/// Hard invariants:
/// - `AssetPublisher` keeps ZERO process-local `Map` source of truth for active pointers,
///   history, or payload bytes.
/// - `cas_commit_metadata` reads the durable active revision AND compares `expected_base_rev`
///   **inside the single atomic `@idb.TxPlan` (`@idb.ThenStep`)**, aborting the transaction
///   before any write if another tab/writer advanced the revision.
/// - Works generically over any `@idb.IndexedDbPort` (`@idb.BrowserIndexedDb` in production
///   browsers, `@idb.MockIndexedDbPort` with `fork_client`/`simulate_reload` in cross-tab
///   and fresh-instance reload tests).

///|
pub(open) trait DurableAssetStore {
  fn namespace_id(Self) -> String
  fn authority(Self) -> @opfs.StorageAuthority
  fn set_authority(Self, @opfs.StorageAuthority) -> Unit
  fn revision_ceiling(Self) -> Int
  fn inject_fault(Self, AssetStorageFault?) -> Unit
  fn take_fault(Self) -> AssetStorageFault?
  fn peek_fault(Self) -> AssetStorageFault?
  fn write_immutable_blob(Self, String, Bytes) -> Result[Bool, PublishError]
  fn read_blob(Self, String) -> Result[Bytes?, PublishError]
  fn remove_blob(Self, String) -> Result[Bool, PublishError]
  fn has_blob(Self, String) -> Bool
  fn read_active_metadata(Self) -> Result[ActiveAssetReference?, PublishError]
  fn read_history_metadata(
    Self,
    String,
  ) -> Result[(ActiveAssetReference, ValidationEvidence)?, PublishError]
  fn cas_commit_metadata(
    Self,
    Int,
    ActiveAssetReference,
    ValidationEvidence?,
  ) -> Result[ActiveAssetReference, PublishError]
  fn idb_transcript_count(Self) -> Int
}

///|
/// Shared content-addressed OPFS asset namespace (`v4_assets/`), isolated from v3
/// chunk storage and persisted across writer handles and reloads.
pub struct SharedOpfsAssetNamespace {
  priv namespace_id : String
  priv blobs : Map[String, Bytes]
}

///|
pub fn SharedOpfsAssetNamespace::new(
  namespace_id? : String = V4_ASSETS_NAMESPACE,
) -> SharedOpfsAssetNamespace {
  { namespace_id, blobs: Map([]) }
}

///|
pub fn SharedOpfsAssetNamespace::namespace_id(
  self : SharedOpfsAssetNamespace,
) -> String {
  self.namespace_id
}

///|
pub fn SharedOpfsAssetNamespace::has(
  self : SharedOpfsAssetNamespace,
  key : String,
) -> Bool {
  self.blobs.contains(key)
}

///|
pub fn SharedOpfsAssetNamespace::put_immutable(
  self : SharedOpfsAssetNamespace,
  key : String,
  data : Bytes,
) -> Bool {
  if self.blobs.contains(key) {
    false
  } else {
    self.blobs[key] = data
    true
  }
}

///|
pub fn SharedOpfsAssetNamespace::get(
  self : SharedOpfsAssetNamespace,
  key : String,
) -> Bytes? {
  self.blobs.get(key)
}

///|
pub fn SharedOpfsAssetNamespace::remove(
  self : SharedOpfsAssetNamespace,
  key : String,
) -> Bool {
  if self.blobs.contains(key) {
    self.blobs.remove(key)
    true
  } else {
    false
  }
}

///|
pub fn SharedOpfsAssetNamespace::blob_count(
  self : SharedOpfsAssetNamespace,
) -> Int {
  self.blobs.length()
}

///|
fn v4_assets_idb_schema() -> @idb.IdbSchema {
  {
    db_name: V4_ASSETS_IDB_NAME,
    version: 1,
    stores: [
      { name: V4_ASSETS_META_STORE, key_path: None, indexes: [] },
      { name: V4_ASSETS_HISTORY_STORE, key_path: None, indexes: [] },
    ],
    migrations: [],
  }
}

///|
fn verdict_from_wire_string(s : String) -> EvidenceVerdict {
  match s {
    "proved" => Proved
    "passed" => Passed
    "failed" => Failed
    "disproved" => Disproved
    "counterexample" => Counterexample
    "timeout" => Timeout
    "unknown" => Unknown
    "unsupported" => Unsupported
    "cancelled" => Cancelled
    "tool-error" => ToolError
    _ => Unknown
  }
}

///|
fn json_str_array(arr : Array[String]) -> @json.Json {
  let out : Array[@json.Json] = []
  for s in arr {
    out.push(@json.Json::string(s))
  }
  @json.Json::array(out)
}

///|
fn json_rational(c : RationalClock) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["frame_num"] = @json.Json::number(c.frame_num.to_double())
  obj["rate_den"] = @json.Json::number(c.rate_den.to_double())
  @json.Json::object(obj)
}

///|
fn encode_manifest_json(m : ArtifactManifest) -> @json.Json {
  let ext_obj : Map[String, @json.Json] = Map([])
  ext_obj["profile_id"] = @json.Json::string(m.extension_profile.profile_id)
  ext_obj["extensions_used"] = json_str_array(m.extension_profile.extensions_used)
  ext_obj["extensions_required"] = json_str_array(
    m.extension_profile.extensions_required,
  )

  let clips_arr : Array[@json.Json] = []
  for c in m.clip_map {
    let co : Map[String, @json.Json] = Map([])
    co["clip_id"] = @json.Json::string(c.clip_id)
    co["gltf_animation_index"] = @json.Json::number(
      c.gltf_animation_index.to_double(),
    )
    co["slot_identifier"] = @json.Json::string(c.slot_identifier)
    co["display_name"] = @json.Json::string(c.display_name)
    co["duration_s"] = @json.Json::number(c.duration_s)
    co["sample_rate"] = json_rational(c.sample_rate)
    co["interpolation"] = @json.Json::string(c.interpolation)
    clips_arr.push(@json.Json::object(co))
  }

  let td : Map[String, @json.Json] = Map([])
  td["blender_version"] = @json.Json::string(m.tool_digests.blender_version)
  td["blender_sha256"] = @json.Json::string(m.tool_digests.blender_sha256)
  td["gltf_validator_version"] = @json.Json::string(
    m.tool_digests.gltf_validator_version,
  )
  td["gltf_validator_sha256"] = @json.Json::string(
    m.tool_digests.gltf_validator_sha256,
  )
  td["exporter_script_sha256"] = @json.Json::string(
    m.tool_digests.exporter_script_sha256,
  )
  td["export_profile_sha256"] = @json.Json::string(
    m.tool_digests.export_profile_sha256,
  )

  let obj : Map[String, @json.Json] = Map([])
  obj["scene_revision"] = @json.Json::number(m.scene_revision.to_double())
  obj["source_scene_digest"] = @json.Json::string(m.source_scene_digest)
  obj["glb_sha256"] = @json.Json::string(m.glb_sha256)
  obj["validation_sha256"] = @json.Json::string(m.validation_sha256)
  obj["extension_profile"] = @json.Json::object(ext_obj)
  obj["clip_map"] = @json.Json::array(clips_arr)
  obj["duration_s"] = @json.Json::number(m.duration_s)
  obj["sample_rate"] = json_rational(m.sample_rate)
  obj["tool_digests"] = @json.Json::object(td)
  @json.Json::object(obj)
}

///|
fn encode_active_ref_json(r : ActiveAssetReference) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["revision"] = @json.Json::number(r.revision.to_double())
  obj["epoch"] = @json.Json::number(r.epoch.to_double())
  obj["scene_revision"] = @json.Json::number(r.scene_revision.to_double())
  obj["artifact_digest"] = @json.Json::string(r.artifact_digest)
  obj["validation_digest"] = @json.Json::string(r.validation_digest)
  obj["namespace_key"] = @json.Json::string(r.namespace_key)
  obj["manifest"] = encode_manifest_json(r.manifest)
  match r.restored_from_revision {
    Some(prev) => obj["restored_from_revision"] = @json.Json::number(prev.to_double())
    None => obj["restored_from_revision"] = @json.Json::null()
  }
  @json.Json::object(obj)
}

///|
fn encode_validation_json(v : ValidationEvidence) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["scene_revision"] = @json.Json::number(v.scene_revision.to_double())
  obj["payload_sha256"] = @json.Json::string(v.payload_sha256)
  obj["report_sha256"] = @json.Json::string(v.report_sha256)
  obj["validator_version"] = @json.Json::string(v.validator_version)
  obj["error_count"] = @json.Json::number(v.error_count.to_double())
  obj["warning_count"] = @json.Json::number(v.warning_count.to_double())
  obj["verdict"] = @json.Json::string(v.verdict.to_wire_string())
  @json.Json::object(obj)
}

///|
fn encode_history_entry_json(
  r : ActiveAssetReference,
  v : ValidationEvidence,
) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["reference"] = encode_active_ref_json(r)
  obj["validation"] = encode_validation_json(v)
  @json.Json::object(obj)
}

///|
fn json_get_obj(
  m : Map[String, @json.Json],
  key : String,
) -> Result[Map[String, @json.Json], PublishError] {
  match m.get(key) {
    Some(@json.Json::Object(o)) => Ok(o)
    _ => Err(MetadataCommitFailed("missing object field in metadata: " + key))
  }
}

///|
fn json_get_str(
  m : Map[String, @json.Json],
  key : String,
) -> Result[String, PublishError] {
  match m.get(key) {
    Some(@json.Json::String(s)) => Ok(s)
    _ => Err(MetadataCommitFailed("missing string field in metadata: " + key))
  }
}

///|
fn json_get_num(
  m : Map[String, @json.Json],
  key : String,
) -> Result[Double, PublishError] {
  match m.get(key) {
    Some(@json.Json::Number(n, ..)) => Ok(n)
    _ => Err(MetadataCommitFailed("missing number field in metadata: " + key))
  }
}

///|
fn json_get_int(
  m : Map[String, @json.Json],
  key : String,
) -> Result[Int, PublishError] {
  match json_get_num(m, key) {
    Ok(n) => Ok(n.to_int())
    Err(e) => Err(e)
  }
}

///|
fn json_get_str_array(
  m : Map[String, @json.Json],
  key : String,
) -> Result[Array[String], PublishError] {
  match m.get(key) {
    Some(@json.Json::Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          @json.Json::String(s) => out.push(s)
          _ => return Err(MetadataCommitFailed("non-string element in: " + key))
        }
      }
      Ok(out)
    }
    _ => Err(MetadataCommitFailed("missing array field in metadata: " + key))
  }
}

///|
fn decode_rational_json(
  m : Map[String, @json.Json],
) -> Result[RationalClock, PublishError] {
  let frame_num = match json_get_int(m, "frame_num") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rate_den = match json_get_int(m, "rate_den") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ frame_num, rate_den })
}

///|
fn decode_manifest_json(
  m : Map[String, @json.Json],
) -> Result[ArtifactManifest, PublishError] {
  let scene_revision = match json_get_int(m, "scene_revision") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_scene_digest = match json_get_str(m, "source_scene_digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let glb_sha256 = match json_get_str(m, "glb_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let validation_sha256 = match json_get_str(m, "validation_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ext_m = match json_get_obj(m, "extension_profile") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let profile_id = match json_get_str(ext_m, "profile_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let extensions_used = match json_get_str_array(ext_m, "extensions_used") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let extensions_required = match
    json_get_str_array(ext_m, "extensions_required") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let clip_map : Array[ClipMappingEntry] = []
  match m.get("clip_map") {
    Some(@json.Json::Array(items)) =>
      for item in items {
        match item {
          @json.Json::Object(co) => {
            let clip_id = match json_get_str(co, "clip_id") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let gltf_animation_index = match
              json_get_int(co, "gltf_animation_index") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let slot_identifier = match json_get_str(co, "slot_identifier") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let display_name = match json_get_str(co, "display_name") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let duration_s = match json_get_num(co, "duration_s") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let sr_m = match json_get_obj(co, "sample_rate") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let sample_rate = match decode_rational_json(sr_m) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            let interpolation = match json_get_str(co, "interpolation") {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            clip_map.push({
              clip_id,
              gltf_animation_index,
              slot_identifier,
              display_name,
              duration_s,
              sample_rate,
              interpolation,
            })
          }
          _ =>
            return Err(
              MetadataCommitFailed("malformed clip_map entry in metadata"),
            )
        }
      }
    _ => return Err(MetadataCommitFailed("missing clip_map array in metadata"))
  }

  let duration_s = match json_get_num(m, "duration_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sr_m = match json_get_obj(m, "sample_rate") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sample_rate = match decode_rational_json(sr_m) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let td_m = match json_get_obj(m, "tool_digests") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let blender_version = match json_get_str(td_m, "blender_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let blender_sha256 = match json_get_str(td_m, "blender_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let gltf_validator_version = match
    json_get_str(td_m, "gltf_validator_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let gltf_validator_sha256 = match
    json_get_str(td_m, "gltf_validator_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let exporter_script_sha256 = match
    json_get_str(td_m, "exporter_script_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let export_profile_sha256 = match
    json_get_str(td_m, "export_profile_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  Ok({
    scene_revision,
    source_scene_digest,
    glb_sha256,
    validation_sha256,
    extension_profile: { profile_id, extensions_used, extensions_required },
    clip_map,
    duration_s,
    sample_rate,
    tool_digests: {
      blender_version,
      blender_sha256,
      gltf_validator_version,
      gltf_validator_sha256,
      exporter_script_sha256,
      export_profile_sha256,
    },
  })
}

///|
fn decode_active_ref_json(
  j : @json.Json,
) -> Result[ActiveAssetReference, PublishError] {
  let obj = match j {
    @json.Json::Object(o) => o
    _ => return Err(MetadataCommitFailed("active metadata is not JSON object"))
  }
  let revision = match json_get_int(obj, "revision") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let epoch = match json_get_int(obj, "epoch") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let scene_revision = match json_get_int(obj, "scene_revision") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let artifact_digest = match json_get_str(obj, "artifact_digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let validation_digest = match json_get_str(obj, "validation_digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let namespace_key = match json_get_str(obj, "namespace_key") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let man_m = match json_get_obj(obj, "manifest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let manifest = match decode_manifest_json(man_m) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let restored_from_revision : Int? = match obj.get("restored_from_revision") {
    Some(@json.Json::Number(n, ..)) => Some(n.to_int())
    _ => None
  }
  Ok({
    revision,
    epoch,
    scene_revision,
    artifact_digest,
    validation_digest,
    namespace_key,
    manifest,
    restored_from_revision,
  })
}

///|
fn decode_validation_json(
  j : @json.Json,
) -> Result[ValidationEvidence, PublishError] {
  let obj = match j {
    @json.Json::Object(o) => o
    _ => return Err(MetadataCommitFailed("validation record is not JSON object"))
  }
  let scene_revision = match json_get_int(obj, "scene_revision") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let payload_sha256 = match json_get_str(obj, "payload_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let report_sha256 = match json_get_str(obj, "report_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let validator_version = match json_get_str(obj, "validator_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let error_count = match json_get_int(obj, "error_count") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let warning_count = match json_get_int(obj, "warning_count") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let verdict_str = match json_get_str(obj, "verdict") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    scene_revision,
    payload_sha256,
    report_sha256,
    validator_version,
    error_count,
    warning_count,
    verdict: verdict_from_wire_string(verdict_str),
  })
}

///|
fn decode_history_entry_json(
  j : @json.Json,
) -> Result[(ActiveAssetReference, ValidationEvidence), PublishError] {
  let obj = match j {
    @json.Json::Object(o) => o
    _ => return Err(MetadataCommitFailed("history record is not JSON object"))
  }
  let ref_j = match obj.get("reference") {
    Some(v) => v
    None => return Err(MetadataCommitFailed("history record missing reference"))
  }
  let val_j = match obj.get("validation") {
    Some(v) => v
    None => return Err(MetadataCommitFailed("history record missing validation"))
  }
  let active_ref = match decode_active_ref_json(ref_j) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let val = match decode_validation_json(val_j) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok((active_ref, val))
}

///|
/// Durable OPFS + IndexedDB asset store handle backed by an injected
/// `SharedOpfsAssetNamespace` and `@idb.IndexedDbPort`.
pub struct DurableIdbOpfsStore[P] {
  priv idb_port : P
  priv opfs_ns : SharedOpfsAssetNamespace
  priv mut authority : @opfs.StorageAuthority
  priv revision_ceiling : Int
  priv mut injected_fault : AssetStorageFault?
  priv abort_next_idb_tx : ((String) -> Unit)?
  priv transcript_counter : () -> Int
}

///|
pub fn[P : @idb.IndexedDbPort] DurableIdbOpfsStore::new(
  idb_port : P,
  opfs_ns : SharedOpfsAssetNamespace,
  authority? : @opfs.StorageAuthority = @opfs.OpfsAuthority,
  revision_ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
  abort_hook? : ((String) -> Unit)? = None,
  transcript_counter? : () -> Int = fn() { 0 },
) -> DurableIdbOpfsStore[P] {
  let schema = v4_assets_idb_schema()
  let _ = @idb.IndexedDbPort::open(idb_port, schema, fn(_st) { () }, fn(_res) {
    ()
  })
  {
    idb_port,
    opfs_ns,
    authority,
    revision_ceiling,
    injected_fault: None,
    abort_next_idb_tx: abort_hook,
    transcript_counter,
  }
}

///|
/// Production browser authority constructor bound to `@idb.BrowserIndexedDb`
/// and an isolated `v4_assets` namespace.
pub fn DurableIdbOpfsStore::new_browser(
  client_id? : String = "v4-browser-publisher",
  authority? : @opfs.StorageAuthority = @opfs.OpfsAuthority,
  revision_ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
) -> DurableIdbOpfsStore[@idb.BrowserIndexedDb] {
  let idb_port = @idb.BrowserIndexedDb::new(
    client_id~,
    revision_limit=revision_ceiling,
  )
  let opfs_ns = SharedOpfsAssetNamespace::new()
  DurableIdbOpfsStore::new(idb_port, opfs_ns, authority~, revision_ceiling~)
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with namespace_id(
  self,
) {
  self.opfs_ns.namespace_id()
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with authority(
  self,
) {
  self.authority
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with set_authority(
  self,
  authority,
) {
  self.authority = authority
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with revision_ceiling(
  self,
) {
  self.revision_ceiling
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with inject_fault(
  self,
  fault,
) {
  self.injected_fault = fault
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with take_fault(
  self,
) {
  let f = self.injected_fault
  self.injected_fault = None
  f
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with peek_fault(
  self,
) {
  self.injected_fault
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with write_immutable_blob(
  self,
  key,
  data,
) {
  if !v4_is_isolated_asset_namespace(key) {
    return Err(BlobWriteFailed("storage key escapes v4_assets namespace: " + key))
  }
  Ok(self.opfs_ns.put_immutable(key, data))
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with read_blob(
  self,
  key,
) {
  Ok(self.opfs_ns.get(key))
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with remove_blob(
  self,
  key,
) {
  Ok(self.opfs_ns.remove(key))
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with has_blob(
  self,
  key,
) {
  self.opfs_ns.has(key)
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with read_active_metadata(
  self,
) {
  let plan = @idb.TxPlan::new(
    [V4_ASSETS_META_STORE],
    @idb.ReadOnly,
    [@idb.Get(store=V4_ASSETS_META_STORE, key=@idb.StringKey("active"))],
    durability=@idb.StrictDurability,
  )
  let mut result : Result[ActiveAssetReference?, PublishError] = Err(
    MetadataCommitFailed("idb read_active_metadata did not settle"),
  )
  let _ = @idb.IndexedDbPort::run_tx(self.idb_port, plan, fn(res) {
    match res {
      Err(e) =>
        result = Err(
          MetadataCommitFailed("idb read_active failed: " + @debug.to_string(e)),
        )
      Ok(outcome) =>
        if outcome.results.length() == 0 {
          result = Ok(None)
        } else {
          match outcome.results[0] {
            @idb.ValueResult(None) => result = Ok(None)
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              match decode_active_ref_json(j) {
                Ok(r) => result = Ok(Some(r))
                Err(e) => result = Err(e)
              }
            @idb.ValueResult(Some(_)) =>
              result = Err(
                MetadataCommitFailed("active metadata value is not JsonVal"),
              )
            _ =>
              result = Err(
                MetadataCommitFailed("unexpected step result for active metadata"),
              )
          }
        }
    }
  })
  result
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with read_history_metadata(
  self,
  digest,
) {
  let plan = @idb.TxPlan::new(
    [V4_ASSETS_HISTORY_STORE],
    @idb.ReadOnly,
    [
      @idb.Get(
        store=V4_ASSETS_HISTORY_STORE,
        key=@idb.StringKey("digest:" + digest),
      ),
    ],
    durability=@idb.StrictDurability,
  )
  let mut result : Result[(ActiveAssetReference, ValidationEvidence)?, PublishError] = Err(
    MetadataCommitFailed("idb read_history_metadata did not settle"),
  )
  let _ = @idb.IndexedDbPort::run_tx(self.idb_port, plan, fn(res) {
    match res {
      Err(e) =>
        result = Err(
          MetadataCommitFailed("idb read_history failed: " + @debug.to_string(e)),
        )
      Ok(outcome) =>
        if outcome.results.length() == 0 {
          result = Ok(None)
        } else {
          match outcome.results[0] {
            @idb.ValueResult(None) => result = Ok(None)
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              match decode_history_entry_json(j) {
                Ok(pair) => result = Ok(Some(pair))
                Err(e) => result = Err(e)
              }
            _ =>
              result = Err(
                MetadataCommitFailed("unexpected history metadata format"),
              )
          }
        }
    }
  })
  result
}

///|
/// Single atomic IndexedDB metadata compare-and-swap transaction (`R1-H02`).
/// Reads the durable active revision from `V4_ASSETS_META_STORE["active"]`,
/// verifies `durable_rev == expected_base_rev` and monotonic advancement via
/// `@proofs.v3_next_revision`, and writes active + history entries strictly
/// inside that single `@idb.ReadWrite` transaction (`@idb.ThenStep`).
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with cas_commit_metadata(
  self,
  expected_base_rev,
  candidate_ref,
  validation_opt,
) {
  match self.injected_fault {
    Some(MetadataTxAbort(reason)) => {
      self.injected_fault = None
      match self.abort_next_idb_tx {
        Some(hook) => hook(reason)
        None => return Err(MetadataCommitFailed("metadata tx aborted: " + reason))
      }
    }
    _ => ()
  }

  let mut cas_conflict : (Int, Int)? = None
  let mut cas_exhausted : Int? = None
  let mut committed_ref : ActiveAssetReference? = None
  let ceiling = self.revision_ceiling

  let cas_step = @idb.ThenStep(
    first=@idb.Get(store=V4_ASSETS_META_STORE, key=@idb.StringKey("active")),
    next=fn(first_res) {
      let durable_rev = match first_res {
        @idb.ValueResult(None) => 0
        @idb.ValueResult(Some(@idb.JsonVal(j))) =>
          match decode_active_ref_json(j) {
            Ok(existing) => existing.revision
            Err(_) =>
              return Err(
                @idb.TxAborted("corrupt durable active metadata during CAS"),
              )
          }
        _ =>
          return Err(
            @idb.TxAborted("unexpected active metadata value during CAS"),
          )
      }

      // CRITICAL IN-TRANSACTION CAS CHECK against durable state (R1-H02)
      if durable_rev != expected_base_rev {
        cas_conflict = Some((expected_base_rev, durable_rev))
        return Err(
          @idb.RevisionConflict(
            expected={ epoch: 0, revision: expected_base_rev },
            actual={ epoch: 0, revision: durable_rev },
          ),
        )
      }

      let (admit, next_rev) = v4_publish_cas_step(
        durable_rev,
        expected_base_rev,
        ceiling,
        true,
        true,
      )
      if !admit {
        cas_exhausted = Some(durable_rev)
        return Err(@idb.RevisionExhausted({ epoch: 0, revision: durable_rev }))
      }

      let final_ref : ActiveAssetReference = { ..candidate_ref, revision: next_rev }
      committed_ref = Some(final_ref)
      let active_val = @idb.JsonVal(encode_active_ref_json(final_ref))
      let steps : Array[@idb.TxStep] = [
        @idb.Put(
          store=V4_ASSETS_META_STORE,
          key=@idb.StringKey("active"),
          value=active_val,
        ),
        @idb.Put(
          store=V4_ASSETS_HISTORY_STORE,
          key=@idb.StringKey("rev:" + next_rev.to_string()),
          value=active_val,
        ),
      ]
      match validation_opt {
        Some(v) =>
          steps.push(
            @idb.Put(
              store=V4_ASSETS_HISTORY_STORE,
              key=@idb.StringKey("digest:" + final_ref.artifact_digest),
              value=@idb.JsonVal(encode_history_entry_json(final_ref, v)),
            ),
          )
        None => ()
      }
      Ok(steps)
    },
  )

  let plan = @idb.TxPlan::new(
    [V4_ASSETS_META_STORE, V4_ASSETS_HISTORY_STORE],
    @idb.ReadWrite,
    [cas_step],
    durability=@idb.StrictDurability,
  )

  let mut tx_err : PublishError? = None
  let mut tx_committed = false
  let _ = @idb.IndexedDbPort::run_tx(self.idb_port, plan, fn(res) {
    match res {
      Ok(outcome) =>
        if outcome.committed {
          tx_committed = true
        } else {
          tx_err = Some(MetadataCommitFailed("idb CAS transaction did not commit"))
        }
      Err(idb_err) =>
        match cas_conflict {
          Some((exp, act)) =>
            tx_err = Some(RevisionConflict(expected=exp, actual=act))
          None =>
            match cas_exhausted {
              Some(cur) => tx_err = Some(RevisionExhausted(cur))
              None =>
                tx_err = Some(
                  MetadataCommitFailed(
                    "idb CAS tx failed: " + @debug.to_string(idb_err),
                  ),
                )
            }
        }
    }
  })

  match tx_err {
    Some(e) => Err(e)
    None =>
      if tx_committed {
        match committed_ref {
          Some(r) => Ok(r)
          None =>
            Err(MetadataCommitFailed("CAS committed without final active ref"))
        }
      } else {
        Err(MetadataCommitFailed("idb CAS transaction callback did not settle"))
      }
  }
}

///|
pub impl[P : @idb.IndexedDbPort] DurableAssetStore for DurableIdbOpfsStore[P] with idb_transcript_count(
  self,
) {
  (self.transcript_counter)()
}

///|
/// Multi-tab / reload-persistent durable cluster sharing one OPFS `v4_assets/`
/// namespace and one persistent IndexedDB backing cluster across independent
/// writer handles (`open_writer`, `reload_writer`, `open_fresh_after_crash`).
pub struct SharedDurableAssetCluster {
  priv root_idb : @idb.MockIndexedDbPort
  priv opfs_ns : SharedOpfsAssetNamespace
  priv authority : @opfs.StorageAuthority
  priv revision_ceiling : Int
}

///|
pub fn SharedDurableAssetCluster::new(
  authority? : @opfs.StorageAuthority = @opfs.OpfsAuthority,
  revision_ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
) -> SharedDurableAssetCluster {
  let root_idb = @idb.MockIndexedDbPort::new(
    client_id="v4-cluster-root",
    revision_limit=revision_ceiling,
  )
  let opfs_ns = SharedOpfsAssetNamespace::new()
  let schema = v4_assets_idb_schema()
  let _ = @idb.IndexedDbPort::open(root_idb, schema, fn(_st) { () }, fn(_res) {
    ()
  })
  { root_idb, opfs_ns, authority, revision_ceiling }
}

///|
fn wrap_mock_port(
  port : @idb.MockIndexedDbPort,
  opfs_ns : SharedOpfsAssetNamespace,
  authority : @opfs.StorageAuthority,
  revision_ceiling : Int,
) -> DurableIdbOpfsStore[@idb.MockIndexedDbPort] {
  DurableIdbOpfsStore::new(
    port,
    opfs_ns,
    authority~,
    revision_ceiling~,
    abort_hook=Some(fn(reason) {
      port.inject_fault(@idb.CommitAbortAfterWrite(reason))
    }),
    transcript_counter=fn() { port.transcript().length() },
  )
}

///|
/// Opens an independent writer/tab handle sharing durable OPFS + IndexedDB storage.
pub fn SharedDurableAssetCluster::open_writer(
  self : SharedDurableAssetCluster,
  client_id : String,
) -> DurableIdbOpfsStore[@idb.MockIndexedDbPort] {
  let forked = self.root_idb.fork_client(client_id)
  wrap_mock_port(forked, self.opfs_ns, self.authority, self.revision_ceiling)
}

///|
/// Closes an existing handle and opens a brand-new reloaded handle against the
/// exact same durable IndexedDB + OPFS bytes (`simulate_reload`).
pub fn SharedDurableAssetCluster::reload_writer(
  self : SharedDurableAssetCluster,
  prev : DurableIdbOpfsStore[@idb.MockIndexedDbPort],
  new_client_id? : String = "",
) -> DurableIdbOpfsStore[@idb.MockIndexedDbPort] {
  let reloaded = prev.idb_port.simulate_reload(client_id=new_client_id)
  wrap_mock_port(reloaded, self.opfs_ns, self.authority, self.revision_ceiling)
}

///|
/// Opens a completely fresh post-crash handle against persisted durable storage.
pub fn SharedDurableAssetCluster::open_fresh_after_crash(
  self : SharedDurableAssetCluster,
  client_id : String,
) -> DurableIdbOpfsStore[@idb.MockIndexedDbPort] {
  self.open_writer(client_id)
}

///|
pub fn SharedDurableAssetCluster::blob_count(
  self : SharedDurableAssetCluster,
) -> Int {
  self.opfs_ns.blob_count()
}
