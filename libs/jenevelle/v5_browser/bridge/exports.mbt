///|
/// Compiled MoonBit JS ES-module bridge (`hoskinson/jenevelle/v5_browser/bridge`)
/// for the real integrated Jenevelle v5 candidate (`N10-B2`).
/// Served strictly in the deferred / compiled-payload category (NEVER pulled
/// into the `<= 16,384 B` eager initial loader closure).

///|
#export_name("v5_strict_csp_policy")
pub fn v5_strict_csp_policy() -> String {
  @v5b.V5_STRICT_CSP_POLICY
}

///|
/// Runs the complete integrated 10-package MoonBit v5 candidate pipeline
/// (`v5_material` + `v5_shader` + `v5_lighting` + `v5_ibl` + `v5_postfx` +
/// `v5_lookdev` + `v5_webgpu_hw` + `v5_proofs` + `v5_render` + `v5_browser`)
/// and returns a deterministic JSON summary.
#export_name("v5_assemble_candidate_json")
pub fn v5_assemble_candidate_json(
  backend : String,
  tree : String,
  scene_revision : String,
  artifact_sha256 : String,
  profile_sha256 : String,
  generation : Int,
) -> String {
  let frame : @v5r.FrameInput = {
    tree,
    scene_revision,
    artifact_sha256,
    clip: "walk_cycle_01",
    rational_sample: { num: 0, den: 24 },
    scene_ticket: 1,
    renderer_generation: generation,
    profile_sha256,
  }
  let target : @v5r.CandidateBackendTarget = match backend {
    "webgpu" => @v5r.CandidateWebGpu
    _ => @v5r.CandidateWebGl2
  }
  match
    @v5r.assemble_v5_candidate_frame(
      frame,
      target,
      None,
      @v5r.default_candidate_lights(),
      @v5r.default_candidate_coverage_requests(),
      4096,
    ) {
    Err(reason) => "{\"ok\":false,\"error\":\"" + reason + "\"}"
    Ok(c) =>
      "{\"ok\":true,\"backend\":\"" +
      c.backend_target.label() +
      "\",\"material_digest_sha256\":\"" +
      c.material_digest_sha256 +
      "\",\"material_ubo_bytes\":" +
      c.material_ubo_bytes.to_string() +
      ",\"fragment_unit_count\":" +
      c.fragment_unit_count.to_string() +
      ",\"upload_arena_bytes_used\":" +
      c.upload_arena_bytes_used.to_string() +
      ",\"selected_light_count\":" +
      c.selected_light_count.to_string() +
      ",\"environment_mode\":\"" +
      c.environment_mode +
      "\",\"post_pass_count\":" +
      c.post_pass_count.to_string() +
      ",\"lookdev_fixture_count\":" +
      c.lookdev_fixture_count.to_string() +
      ",\"hardware_evidence_class\":\"" +
      c.hardware_evidence_class +
      "\",\"opaque_draw_count\":" +
      c.opaque_draw_count.to_string() +
      ",\"blend_draw_count\":" +
      c.blend_draw_count.to_string() +
      "}"
  }
}

///|
/// Exercises the kernel-gated (`@v5_proofs.can_attach_evidence`) release
/// evidence attachment check from JS.
#export_name("v5_admit_evidence_json")
pub fn v5_admit_evidence_json(
  requirement_id : String,
  candidate_tree : String,
  receipt_tree : String,
  scope_str : String,
  observed_verdict_str : String,
  claimed_verdict_str : String,
  observed_tier_str : String,
  claimed_tier_str : String,
  receipt_sha256 : String,
) -> String {
  let scope = match @v5r.EvidenceScope::parse(scope_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_scope\"}"
    Some(s) => s
  }
  let obs_v = match @v5r.EvidenceVerdict::parse(observed_verdict_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_observed_verdict\"}"
    Some(v) => v
  }
  let clm_v = match @v5r.EvidenceVerdict::parse(claimed_verdict_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_claimed_verdict\"}"
    Some(v) => v
  }
  let obs_t = match @v5r.EvidenceTier::parse(observed_tier_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_observed_tier\"}"
    Some(t) => t
  }
  let clm_t = match @v5r.EvidenceTier::parse(claimed_tier_str) {
    None => return "{\"ok\":false,\"reason\":\"invalid_claimed_tier\"}"
    Some(t) => t
  }
  let req : @v5r.ReceiptAttachmentRequest = {
    requirement_id,
    candidate_tree,
    receipt_tree,
    expected_scope: scope,
    receipt_scope: scope,
    observed_verdict: obs_v,
    claimed_verdict: clm_v,
    observed_tier: obs_t,
    claimed_tier: clm_t,
    receipt_path: "receipts/jenevelle-v5/n10/wave2b2-receipt.json",
    receipt_sha256,
  }
  match @v5r.admit_evidence_receipt(req) {
    Err(@v5r.KernelAttachmentRefused(reason~, ..)) =>
      "{\"ok\":false,\"reason\":\"" + reason + "\"}"
    Err(_) => "{\"ok\":false,\"reason\":\"invalid_receipt_metadata\"}"
    Ok(rec) =>
      "{\"ok\":true,\"requirement_id\":\"" +
      rec.requirement_id +
      "\",\"verdict\":\"" +
      rec.verdict.label() +
      "\",\"tier\":\"" +
      rec.tier.label() +
      "\"}"
  }
}
