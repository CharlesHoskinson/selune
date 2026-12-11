///|
/// JS ESM foreign-library export bridge for `tools/jenevelle-v4-review/`.
/// Keeps `hoskinson/jenevelle/v4_review` a pure multi-target (`js`, `native`, `wasm-gc`) library.

///|
#export_name("js_run_canonical_review_json")
pub fn js_run_canonical_review_json(brief_json : String) -> String {
  @rev.js_run_canonical_review_json(brief_json)
}

///|
#export_name("js_render_report_html")
pub fn js_render_report_html(brief_json : String, theme_str : String) -> String {
  @rev.js_render_report_html(brief_json, theme_str)
}

///|
#export_name("js_render_contact_sheet_svg")
pub fn js_render_contact_sheet_svg(
  brief_json : String,
  theme_str : String,
) -> String {
  @rev.js_render_contact_sheet_svg(brief_json, theme_str)
}

///|
#export_name("js_render_trail_overlay_svg")
pub fn js_render_trail_overlay_svg(
  brief_json : String,
  theme_str : String,
) -> String {
  @rev.js_render_trail_overlay_svg(brief_json, theme_str)
}

///|
#export_name("js_render_metric_plots_svg")
pub fn js_render_metric_plots_svg(
  brief_json : String,
  theme_str : String,
) -> String {
  @rev.js_render_metric_plots_svg(brief_json, theme_str)
}

///|
#export_name("js_audit_surface_json")
pub fn js_audit_surface_json(html : String) -> String {
  @rev.js_audit_surface_json(html)
}

///|
#export_name("js_verify_requirement_json")
pub fn js_verify_requirement_json(
  req_id : String,
  brief_json : String,
) -> String {
  @rev.js_verify_requirement_json(req_id, brief_json)
}
