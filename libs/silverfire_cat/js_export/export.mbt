///|
/// Exported JS ESM entrypoints for `site/silverfire-cat/silverfire_cat_mbt.mjs`.

///|
#export_name("list_presets")
pub fn list_presets() -> String {
  @cat.list_presets_json()
}

///|
#export_name("render_preset_json")
pub fn render_preset_json(id : String, counterfactual_id : String) -> String {
  @cat.render_preset_json(id, counterfactual_id)
}

///|
#export_name("render_preset_svg")
pub fn render_preset_svg(
  id : String,
  theme : String,
  counterfactual_id : String,
) -> String {
  @cat.render_preset_svg(id, theme, counterfactual_id)
}

///|
#export_name("render_preset_svg_ex")
pub fn render_preset_svg_ex(
  id : String,
  theme : String,
  counterfactual_id : String,
  width_budget : Int,
  instance_prefix : String,
  inline_mode : Bool,
) -> String {
  @cat.render_preset_svg_ex(
    id,
    theme,
    counterfactual_id,
    width_budget,
    instance_prefix,
    inline_mode,
  )
}

///|
#export_name("validate_custom_smc")
pub fn validate_custom_smc(json_str : String) -> String {
  @cat.validate_custom_smc(json_str)
}

///|
#export_name("validate_custom_smc_ex")
pub fn validate_custom_smc_ex(
  json_str : String,
  width_budget : Int,
  instance_prefix : String,
  inline_mode : Bool,
) -> String {
  @cat.validate_custom_smc_ex(
    json_str,
    width_budget,
    instance_prefix,
    inline_mode,
  )
}

///|
#export_name("export_atlas_presets")
pub fn export_atlas_presets() -> String {
  @cat.export_atlas_presets_json()
}
