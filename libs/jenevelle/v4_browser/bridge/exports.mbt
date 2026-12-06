///|
/// JS ESM bridge exposing pure MoonBit `hoskinson/jenevelle/v4_browser` SSR
/// renderer, Selûne+MD3 stylesheet, pinned revision digest, and CSP validator
/// directly to `tools/jenevelle-v4-browser-qa/server.mjs`.

///|
#export_name("render_route_html")
pub fn render_route_html(
  route_path : String,
  theme_raw : String,
  query_raw : String,
) -> String {
  match @v4b.render_route_document(route_path, theme_raw, query_raw) {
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
