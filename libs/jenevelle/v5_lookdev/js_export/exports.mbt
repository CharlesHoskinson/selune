///|
/// JS ESM foreign-library export bridge for `tools/jenevelle-v5-lookdev/`.
/// Keeps `hoskinson/jenevelle/v5_lookdev` a pure multi-target (`js`, `native`,
/// `wasm-gc`) library with identical `.mbti` across all targets.
/// Uses `FixedArray[T]` at the JS FFI boundary (direct JS `Array` representation).

///|
#export_name("js_compute_roi_metrics_json")
pub fn js_compute_roi_metrics_json(
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  width : Int,
  height : Int,
  ref_linear_rgb : FixedArray[Double],
  cand_linear_rgb : FixedArray[Double],
  ref_display_srgb : FixedArray[Double],
  cand_display_srgb : FixedArray[Double],
  mask_flags : FixedArray[Int],
) -> String {
  @ld.bridge_compute_roi_metrics_json(
    fixture_wire,
    roi_id,
    mask_digest,
    width,
    height,
    Array::from_fixed_array(ref_linear_rgb),
    Array::from_fixed_array(cand_linear_rgb),
    Array::from_fixed_array(ref_display_srgb),
    Array::from_fixed_array(cand_display_srgb),
    Array::from_fixed_array(mask_flags),
  )
}

///|
#export_name("js_seal_envelope_json")
pub fn js_seal_envelope_json(
  profile_id : String,
  engine_wire : String,
  backend_wire : String,
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  sample_num : Int,
  sample_den : Int,
  metric_wire : String,
  t0_lin : String,
  t0_disp : String,
  t1_lin : String,
  t1_disp : String,
  b0_lin : String,
  b0_disp : String,
  b1_lin : String,
  b1_disp : String,
  six_pair_scores : FixedArray[Double],
  fault_ids : FixedArray[String],
  fault_mags : FixedArray[String],
  fault_digests : FixedArray[String],
  fault_scores_b0 : FixedArray[Double],
  fault_scores_b1 : FixedArray[Double],
) -> String {
  @ld.bridge_seal_envelope_json(
    profile_id,
    engine_wire,
    backend_wire,
    fixture_wire,
    roi_id,
    mask_digest,
    sample_num,
    sample_den,
    metric_wire,
    t0_lin,
    t0_disp,
    t1_lin,
    t1_disp,
    b0_lin,
    b0_disp,
    b1_lin,
    b1_disp,
    Array::from_fixed_array(six_pair_scores),
    Array::from_fixed_array(fault_ids),
    Array::from_fixed_array(fault_mags),
    Array::from_fixed_array(fault_digests),
    Array::from_fixed_array(fault_scores_b0),
    Array::from_fixed_array(fault_scores_b1),
  )
}

///|
#export_name("js_validate_identity_pair_json")
pub fn js_validate_identity_pair_json(
  ref_engine_wire : String,
  ref_asset : String,
  ref_profile : String,
  ref_fixture : String,
  ref_mask : String,
  ref_clip : String,
  ref_snum : Int,
  ref_sden : Int,
  ref_cam_digest : String,
  ref_w : Int,
  ref_h : Int,
  ref_hdr : String,
  ref_lights : String,
  ref_ev : Double,
  ref_primaries : String,
  ref_transfer : String,
  ref_tonemap : String,
  cand_asset : String,
  cand_profile : String,
  cand_fixture : String,
  cand_mask : String,
  cand_clip : String,
  cand_snum : Int,
  cand_sden : Int,
  cand_cam_digest : String,
  cand_w : Int,
  cand_h : Int,
  cand_hdr : String,
  cand_lights : String,
  cand_ev : Double,
  cand_primaries : String,
  cand_transfer : String,
  cand_tonemap : String,
) -> String {
  @ld.bridge_validate_identity_pair_json(
    ref_engine_wire, ref_asset, ref_profile, ref_fixture, ref_mask, ref_clip, ref_snum,
    ref_sden, ref_cam_digest, ref_w, ref_h, ref_hdr, ref_lights, ref_ev, ref_primaries,
    ref_transfer, ref_tonemap, cand_asset, cand_profile, cand_fixture, cand_mask,
    cand_clip, cand_snum, cand_sden, cand_cam_digest, cand_w, cand_h, cand_hdr, cand_lights,
    cand_ev, cand_primaries, cand_transfer, cand_tonemap,
  )
}

///|
#export_name("js_verify_rc4_round_trip_json")
pub fn js_verify_rc4_round_trip_json(
  scene_revision : Int,
  expected_scene_revision : Int,
  clip_id : String,
  expected_clip_id : String,
  artifact_digest : String,
  expected_artifact_digest : String,
  sample_num : Int,
  sample_den : Int,
  max_joint_pos_err_m : Double,
  max_joint_rot_err_rad : Double,
  silhouette_iou : Double,
  silhouette_chamfer_px : Double,
  bbox_delta_px : Double,
  shading_excluded : Bool,
) -> String {
  @ld.bridge_verify_rc4_round_trip_json(
    scene_revision, expected_scene_revision, clip_id, expected_clip_id, artifact_digest,
    expected_artifact_digest, sample_num, sample_den, max_joint_pos_err_m, max_joint_rot_err_rad,
    silhouette_iou, silhouette_chamfer_px, bbox_delta_px, shading_excluded,
  )
}

///|
#export_name("js_replay_candidate_contamination_json")
pub fn js_replay_candidate_contamination_json(
  engine_wire : String,
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  metric_wire : String,
  inject_in_positive : Bool,
) -> String {
  @ld.bridge_replay_candidate_contamination_json(
    engine_wire, fixture_wire, roi_id, mask_digest, metric_wire, inject_in_positive,
  )
}

///|
#export_name("js_evaluate_envelope_score_json")
pub fn js_evaluate_envelope_score_json(
  profile_id : String,
  engine_wire : String,
  backend_wire : String,
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  sample_num : Int,
  sample_den : Int,
  metric_wire : String,
  t0_lin : String,
  t0_disp : String,
  t1_lin : String,
  t1_disp : String,
  b0_lin : String,
  b0_disp : String,
  b1_lin : String,
  b1_disp : String,
  six_pair_scores : FixedArray[Double],
  fault_id : String,
  fault_mag : String,
  fault_digest : String,
  fault_score_b0 : Double,
  fault_score_b1 : Double,
  observed_score : Double,
) -> String {
  @ld.bridge_evaluate_envelope_score_json(
    profile_id,
    engine_wire,
    backend_wire,
    fixture_wire,
    roi_id,
    mask_digest,
    sample_num,
    sample_den,
    metric_wire,
    t0_lin,
    t0_disp,
    t1_lin,
    t1_disp,
    b0_lin,
    b0_disp,
    b1_lin,
    b1_disp,
    Array::from_fixed_array(six_pair_scores),
    fault_id,
    fault_mag,
    fault_digest,
    fault_score_b0,
    fault_score_b1,
    observed_score,
  )
}
