///|
/// Non-JS target mirrors for `v4_publish/bridge` so `pkg.generated.mbti` is
/// byte-identical across `js`, `native`, and `wasm-gc`.

///|
#external
pub type BrowserPromise

///|
fn unsupported_promise() -> BrowserPromise {
  abort("browser_*_async APIs are only supported on the js target")
}

///|
pub fn v4_bridge_admit_glb(
  manifest_json : String,
  glb_bytes : Bytes,
  profile_mode : String,
) -> String {
  admit_glb_json(manifest_json, glb_bytes, profile_mode)
}

///|
pub fn v4_bridge_compare_round_trip(
  blender_json : String,
  browser_json : String,
  tol_json : String,
) -> String {
  compare_round_trip_json(blender_json, browser_json, tol_json)
}

///|
pub fn v4_bridge_publish_cas_step(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  evidence_valid : Bool,
  bytes_verified : Bool,
) -> String {
  publish_cas_step_json(
    current_rev,
    expected_base_rev,
    ceiling,
    evidence_valid,
    bytes_verified,
  )
}

///|
pub fn v4_bridge_rollback_cas_step(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  target_prior_rev : Int,
  authority_current : Bool,
  target_admitted : Bool,
  target_bytes_verified : Bool,
) -> String {
  rollback_cas_step_json(
    current_rev,
    expected_base_rev,
    ceiling,
    target_prior_rev,
    authority_current,
    target_admitted,
    target_bytes_verified,
  )
}

///|
pub fn v4_bridge_encode_meshopt_vertex(
  raw : Bytes,
  vertex_count : Int,
  byte_stride : Int,
) -> Bytes {
  encode_meshopt_vertex_bytes(raw, vertex_count, byte_stride)
}

///|
pub fn v4_bridge_compare_admitted_glb_pair(
  core_manifest_json : String,
  core_glb : Bytes,
  opt_manifest_json : String,
  opt_glb : Bytes,
  opt_profile_mode : String,
) -> String {
  compare_admitted_glb_pair_json(
    core_manifest_json,
    core_glb,
    opt_manifest_json,
    opt_glb,
    opt_profile_mode,
  )
}

///|
pub fn v4_bridge_sha256_bytes(data : Bytes) -> String {
  sha256_bytes_hex(data)
}

///|
pub fn browser_publish_async(
  _params_json : String,
  _payload : Bytes,
) -> BrowserPromise {
  unsupported_promise()
}

///|
pub fn browser_rollback_async(_params_json : String) -> BrowserPromise {
  unsupported_promise()
}

///|
pub fn browser_read_active_async(_opts_json : String) -> BrowserPromise {
  unsupported_promise()
}

///|
pub fn browser_read_blob_async(_opts_json : String) -> BrowserPromise {
  unsupported_promise()
}
