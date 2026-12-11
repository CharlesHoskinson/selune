///|
/// JS ESM bridge exposing pure MoonBit `hoskinson/jenevelle/v4_browser` SSR
/// renderer, Selûne+MD3 stylesheet, CSP validator, AND real compiled `v4_gltf` /
/// `v4_scene` / `v4_render` GLB admission, authoritative manifest clip resolution,
/// skinning, typed ticket settlement, and backend selection to BOTH `server.mjs`
/// and the browser Web Worker.

///|
#export_name("render_route_html")
pub fn render_route_html(
  route_path : String,
  theme_raw : String,
  query_raw : String,
  live_evidence_json : String,
) -> String {
  match
    @v4b.render_route_document_with_evidence(
      route_path,
      theme_raw,
      query_raw,
      live_evidence_json,
    ) {
    Ok(html) => html
    Err(_) => "SSR_ERROR:safety_policy_rejected"
  }
}

///|
#export_name("get_tokens_css")
pub fn get_tokens_css() -> String {
  @v4b.emit_tokens_css()
}

///|
#export_name("get_pinned_revision_sha256")
pub fn get_pinned_revision_sha256() -> String {
  @v4b.pinned_scene_revision_sha256
}

///|
#export_name("get_strict_csp_policy")
pub fn get_strict_csp_policy() -> String {
  @v4b.strict_csp_policy
}

///|
#export_name("validate_csp_js")
pub fn validate_csp_js(html : String, js_source : String) -> String {
  match @v4b.validate_csp_clean(html, js_source) {
    Ok(_) => "ok"
    Err(msg) => "err:" + msg
  }
}

///|
#export_name("v4_glb_admit_and_evaluate")
pub fn v4_glb_admit_and_evaluate(
  glb_b64 : String,
  expected_sha256 : String,
  clip_id : String,
  frame_num : Int,
  rate_num : Int,
  rate_den : Int,
  scene_revision : Int,
  manifest_clip_map_json : String,
) -> String {
  admit_and_evaluate_glb_json(
    glb_b64,
    expected_sha256,
    clip_id,
    frame_num,
    rate_num,
    rate_den,
    scene_revision,
    manifest_clip_map_json,
  )
}

///|
#export_name("v4_settle_worker_ticket")
pub fn v4_settle_worker_ticket(
  active_ticket_id : Int,
  active_gen : Int,
  active_rev : Int,
  reply_ticket_id : Int,
  reply_gen : Int,
  reply_rev : Int,
  expected_digest : String,
  reply_digest : String,
  expected_clip : String,
  reply_clip : String,
) -> String {
  settle_worker_ticket_json(
    active_ticket_id~,
    active_gen~,
    active_rev~,
    reply_ticket_id~,
    reply_gen~,
    reply_rev~,
    expected_digest~,
    reply_digest~,
    expected_clip~,
    reply_clip~,
  )
}

///|
#export_name("v4_select_backend")
pub fn v4_select_backend(
  webgpu_available : Bool,
  webgl2_available : Bool,
  webgpu_reason : String,
  webgl2_reason : String,
) -> String {
  select_backend_json(
    webgpu_available,
    webgl2_available,
    webgpu_reason,
    webgl2_reason,
  )
}
