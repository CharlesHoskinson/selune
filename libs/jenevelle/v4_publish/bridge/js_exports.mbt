///|
/// JS ESM host-callable exports for `hoskinson/jenevelle/v4_publish/bridge`.

///|
#external
pub type BrowserPromise

///|
extern "js" fn js_promise_from_string_cb(
  run : ((String) -> Unit) -> Unit,
) -> BrowserPromise =
  #|(run) => new Promise((resolve) => { run((res) => resolve(res)); })

///|
extern "js" fn js_promise_from_blob_cb(
  run : ((Bytes) -> Unit, () -> Unit, (String) -> Unit) -> Unit,
) -> BrowserPromise =
  #|(run) => new Promise((resolve, reject) => {
  #|  run(
  #|    (bytes) => resolve(bytes),
  #|    () => resolve(null),
  #|    (err) => reject(new Error(err)),
  #|  );
  #|})

///|
#export_name("v4_bridge_admit_glb")
pub fn v4_bridge_admit_glb(
  manifest_json : String,
  glb_bytes : Bytes,
  profile_mode : String,
) -> String {
  admit_glb_json(manifest_json, glb_bytes, profile_mode)
}

///|
#export_name("v4_bridge_compare_round_trip")
pub fn v4_bridge_compare_round_trip(
  blender_json : String,
  browser_json : String,
  tol_json : String,
) -> String {
  compare_round_trip_json(blender_json, browser_json, tol_json)
}

///|
#export_name("v4_bridge_publish_cas_step")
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
#export_name("v4_bridge_rollback_cas_step")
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
#export_name("v4_bridge_encode_meshopt_vertex")
pub fn v4_bridge_encode_meshopt_vertex(
  raw : Bytes,
  vertex_count : Int,
  byte_stride : Int,
) -> Bytes {
  encode_meshopt_vertex_bytes(raw, vertex_count, byte_stride)
}

///|
#export_name("v4_bridge_compare_admitted_glb_pair")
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
#export_name("v4_bridge_sha256_bytes")
pub fn v4_bridge_sha256_bytes(data : Bytes) -> String {
  sha256_bytes_hex(data)
}

///|
#export_name("browser_publish_async")
pub fn browser_publish_async(
  params_json : String,
  payload : Bytes,
) -> BrowserPromise {
  js_promise_from_string_cb(fn(resolve) {
    browser_publish_cb(params_json, payload, resolve)
  })
}

///|
#export_name("browser_rollback_async")
pub fn browser_rollback_async(params_json : String) -> BrowserPromise {
  js_promise_from_string_cb(fn(resolve) {
    browser_rollback_cb(params_json, resolve)
  })
}

///|
#export_name("browser_read_active_async")
pub fn browser_read_active_async(opts_json : String) -> BrowserPromise {
  js_promise_from_string_cb(fn(resolve) {
    browser_read_active_cb(opts_json, resolve)
  })
}

///|
#export_name("browser_read_blob_async")
pub fn browser_read_blob_async(opts_json : String) -> BrowserPromise {
  js_promise_from_blob_cb(fn(on_found, on_missing, on_err) {
    browser_read_blob_cb(opts_json, on_found, on_missing, on_err)
  })
}
