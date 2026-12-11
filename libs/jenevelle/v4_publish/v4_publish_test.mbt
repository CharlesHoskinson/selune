///|
/// Blackbox verification suite for `hoskinson/jenevelle/v4_publish`
/// covering `SWB4-241`..`SWB4-246` with positive acceptance fixtures and
/// negative controls across `js`, `native`, and `wasm-gc`.

///|
fn make_valid_candidate(
  scene_revision : Int,
  payload : Bytes,
  expected_base_revision : Int,
  report_tag : String,
  profile_exts? : Array[String] = [],
  loader_exts? : Array[String] = [],
) -> @v4_publish.PublishCandidate {
  let payload_sha = @v4_publish.v4_sha256_bytes(payload)
  let val_sha = @idb.sha256_string("khronos-report:" + report_tag + ":" + payload_sha)
  let src_sha = @idb.sha256_string("scene-spec-rev-" + scene_revision.to_string())
  let manifest : @v4_publish.ArtifactManifest = {
    scene_revision,
    source_scene_digest: src_sha,
    glb_sha256: payload_sha,
    validation_sha256: val_sha,
    extension_profile: {
      profile_id: if profile_exts.length() == 0 {
        "jenevelle-v4-core-1.0"
      } else {
        "jenevelle-v4-opt-1.0"
      },
      extensions_used: profile_exts,
      extensions_required: profile_exts,
    },
    clip_map: [
      {
        clip_id: "clip.hero.walk.primary",
        gltf_animation_index: 0,
        slot_identifier: "OBHeroRig_WalkPrimary",
        display_name: "Walk",
        duration_s: 1.0,
        sample_rate: { frame_num: 24, rate_den: 1 },
        interpolation: "LINEAR",
      },
      {
        clip_id: "clip.hero.walk.combat",
        gltf_animation_index: 1,
        slot_identifier: "OBHeroRig_WalkCombat",
        display_name: "Walk",
        duration_s: 1.5,
        sample_rate: { frame_num: 24, rate_den: 1 },
        interpolation: "STEP",
      },
    ],
    duration_s: 1.5,
    sample_rate: { frame_num: 24, rate_den: 1 },
    tool_digests: {
      blender_version: "5.3.0",
      blender_sha256: @idb.sha256_string("blender-5.3.0"),
      gltf_validator_version: "2.0.0-dev.3.10",
      gltf_validator_sha256: @idb.sha256_string("gltf-validator-2.0.0-dev.3.10"),
      exporter_script_sha256: @idb.sha256_string("blender_export_fixture.py"),
      export_profile_sha256: @idb.sha256_string("export-profile.json"),
    },
  }
  let validation : @v4_publish.ValidationEvidence = {
    scene_revision,
    payload_sha256: payload_sha,
    report_sha256: val_sha,
    validator_version: "2.0.0-dev.3.10",
    error_count: 0,
    warning_count: 0,
    verdict: @v4_publish.Passed,
  }
  {
    manifest,
    payload,
    validation,
    expected_base_revision,
    loader_declared_extensions: loader_exts,
  }
}

///|
fn make_default_tolerances() -> @v4_publish.RoundTripTolerances {
  {
    criteria_version: "jenevelle-v4-rt-criteria/1",
    max_joint_pos_err_m: 0.005,
    max_joint_rot_err_rad: 0.02,
    min_silhouette_iou: 0.95,
    max_silhouette_chamfer_px: 2.0,
    max_bbox_delta_px: 3.0,
  }
}

///|
fn make_sample_joints(offset_x : Double, rot_z_delta : Double) -> Array[@v4_publish.JointSample] {
  [
    { name: "Root", x: 0.0, y: 0.0, z: 0.0, qx: 0.0, qy: 0.0, qz: 0.0, qw: 1.0 },
    {
      name: "Spine",
      x: 0.0,
      y: 0.45,
      z: 0.0,
      qx: 0.0,
      qy: 0.0,
      qz: 0.0,
      qw: 1.0,
    },
    {
      name: "LeftHand",
      x: 0.38 + offset_x,
      y: 1.38,
      z: -0.11,
      qx: 0.0,
      qy: 0.0,
      qz: rot_z_delta,
      qw: 1.0,
    },
    {
      name: "RightHand",
      x: -0.31,
      y: 1.44,
      z: 0.07,
      qx: 0.0,
      qy: 0.0,
      qz: 0.0,
      qw: 1.0,
    },
  ]
}

///|
test "SWB4-241 positive: staged GLB with matching validation evidence installs cleanly" {
  let publisher = @v4_publish.AssetPublisher::new()
  let glb_v1 = b"glTF\x02\x00\x00\x00v1-validated-payload"
  let cand = make_valid_candidate(1, glb_v1, 0, "run-1")
  let active = match publisher.publish(cand) {
    Ok(r) => r
    Err(e) => abort("expected publish to succeed, got: " + @debug.to_string(e))
  }
  assert_eq(active.revision, 1)
  assert_eq(active.scene_revision, 1)
  assert_eq(active.artifact_digest, @v4_publish.v4_sha256_bytes(glb_v1))
  assert_true(@v4_publish.v4_is_isolated_asset_namespace(active.namespace_key))
  assert_eq(publisher.active_revision(), 1)
  assert_eq(publisher.read_active_payload(), Some(glb_v1))
  assert_true(publisher.idb_transcript_count() > 0)
}

///|
test "SWB4-241 negative: refuse unvalidated, timeout, changed payload, mismatched validation report, and wrong scene revision" {
  let publisher = @v4_publish.AssetPublisher::new()
  let glb_v1 = b"glTF\x02\x00\x00\x00v1-good"
  let first = match publisher.publish(make_valid_candidate(1, glb_v1, 0, "ok-1")) {
    Ok(r) => r
    Err(_) => abort("initial valid publish must succeed")
  }

  // Negative 1: mutated payload bytes after staging/validation
  let base_v2 = make_valid_candidate(2, b"glTF\x02\x00\x00\x00v2-original", 1, "ok-2")
  let mutated_payload_cand : @v4_publish.PublishCandidate = {
    ..base_v2,
    payload: b"glTF\x02\x00\x00\x00v2-TAMPERED",
  }
  match publisher.publish(mutated_payload_cand) {
    Err(@v4_publish.DigestMismatch(_)) => ()
    other => abort("expected DigestMismatch, got: " + @debug.to_string(other))
  }

  // Negative 2: validation verdict is Failed or non-upgradable Timeout / Unknown
  let failed_val_cand : @v4_publish.PublishCandidate = {
    ..base_v2,
    validation: { ..base_v2.validation, verdict: @v4_publish.Failed, error_count: 2 },
  }
  match publisher.publish(failed_val_cand) {
    Err(@v4_publish.UnvalidatedArtifact(_)) => ()
    other => abort("expected UnvalidatedArtifact on Failed, got: " + @debug.to_string(other))
  }
  let timeout_val_cand : @v4_publish.PublishCandidate = {
    ..base_v2,
    validation: { ..base_v2.validation, verdict: @v4_publish.Timeout },
  }
  match publisher.publish(timeout_val_cand) {
    Err(@v4_publish.UnvalidatedArtifact(_)) => ()
    other => abort("expected Timeout never upgraded to pass, got: " + @debug.to_string(other))
  }

  // Negative 3: mismatched validation report digest
  let bad_report_cand : @v4_publish.PublishCandidate = {
    ..base_v2,
    validation: { ..base_v2.validation, report_sha256: "deadbeef" },
  }
  match publisher.publish(bad_report_cand) {
    Err(@v4_publish.ValidationDigestMismatch(_)) => ()
    other => abort("expected ValidationDigestMismatch, got: " + @debug.to_string(other))
  }

  // Negative 4: scene revision mismatch between manifest and validation evidence
  let bad_scene_cand : @v4_publish.PublishCandidate = {
    ..base_v2,
    validation: { ..base_v2.validation, scene_revision: 99 },
  }
  match publisher.publish(bad_scene_cand) {
    Err(@v4_publish.SceneRevisionMismatch(_)) => ()
    other => abort("expected SceneRevisionMismatch, got: " + @debug.to_string(other))
  }

  // Negative 5: mismatched exporter/loader optional extension profile
  let bad_ext_cand = make_valid_candidate(
    2,
    b"glTF\x02\x00\x00\x00v2-draco",
    1,
    "draco",
    profile_exts=["KHR_draco_mesh_compression"],
    loader_exts=[],
  )
  match publisher.publish(bad_ext_cand) {
    Err(@v4_publish.ExtensionProfileRejected(_)) => ()
    other => abort("expected ExtensionProfileRejected, got: " + @debug.to_string(other))
  }

  // Active manifest MUST remain intact on first revision after every refusal
  assert_eq(publisher.active_reference(), Some(first))
  assert_eq(publisher.read_active_payload(), Some(glb_v1))
}

///|
test "SWB4-242 positive: atomic CAS race winner advances revision monotonically via v3_next_revision" {
  // Verify pure CAS predicate exported for N04
  assert_eq(@v4_publish.v4_publish_cas_step(0, 0, 10, true, true), (true, 1))
  assert_eq(@v4_publish.v4_publish_cas_step(1, 0, 10, true, true), (false, 1))
  assert_eq(@v4_publish.v4_publish_cas_step(1, 1, 10, false, true), (false, 1))
  assert_eq(@v4_publish.v4_publish_cas_step(1, 1, 10, true, false), (false, 1))
  assert_eq(@v4_publish.v4_publish_cas_step(10, 10, 10, true, true), (false, 10))

  // Two valid candidates with immutable bytes targeting the SAME base revision (0)
  let publisher = @v4_publish.AssetPublisher::new()
  let bytes_a = b"glTF\x02\x00\x00\x00candidate-A-complete"
  let bytes_b = b"glTF\x02\x00\x00\x00candidate-B-complete"
  let cand_a = make_valid_candidate(1, bytes_a, 0, "race-a")
  let cand_b = make_valid_candidate(1, bytes_b, 0, "race-b")

  let winner = match publisher.publish(cand_a) {
    Ok(r) => r
    Err(e) => abort("first CAS contender must win: " + @debug.to_string(e))
  }
  // Second contender with stale base revision 0 MUST lose the CAS gate
  match publisher.publish(cand_b) {
    Err(@v4_publish.RevisionConflict(expected=0, actual=1)) => ()
    other => abort("second CAS contender must hit RevisionConflict, got: " + @debug.to_string(other))
  }

  // Active reference loads ONLY the winner's complete immutable artifact
  assert_eq(publisher.active_reference(), Some(winner))
  assert_eq(publisher.active_revision(), 1)
  assert_eq(publisher.read_active_payload(), Some(bytes_a))
  assert_eq(publisher.active_digest(), Some(@v4_publish.v4_sha256_bytes(bytes_a)))
}

///|
test "SWB4-242 negative: interruption between staging and commit and readback mismatch leave active pointer intact" {
  let publisher = @v4_publish.AssetPublisher::new(revision_ceiling=2)
  let bytes_v1 = b"glTF\x02\x00\x00\x00durable-v1"
  let ref1 = match publisher.publish(make_valid_candidate(1, bytes_v1, 0, "v1")) {
    Ok(r) => r
    Err(_) => abort("v1 publish must succeed")
  }

  // Negative 1: process interruption between staging blob and metadata CAS commit
  publisher.inject_fault(Some(@v4_publish.InterruptBetweenStageAndCommit))
  let bytes_v2 = b"glTF\x02\x00\x00\x00interrupted-v2"
  match publisher.publish(make_valid_candidate(2, bytes_v2, 1, "v2-int")) {
    Err(@v4_publish.CommitInterrupted(_)) => ()
    other => abort("expected CommitInterrupted, got: " + @debug.to_string(other))
  }
  assert_eq(publisher.active_reference(), Some(ref1))
  assert_eq(publisher.read_active_payload(), Some(bytes_v1))

  // Negative 2: readback SHA-256 corruption before commit aborts and cleans up unreferenced corrupt blob
  publisher.inject_fault(Some(@v4_publish.CorruptReadbackByte))
  let bytes_v2_corrupt = b"glTF\x02\x00\x00\x00corrupt-readback-v2"
  match publisher.publish(make_valid_candidate(2, bytes_v2_corrupt, 1, "v2-corrupt")) {
    Err(@v4_publish.ReadbackVerificationFailed(_)) => ()
    other => abort("expected ReadbackVerificationFailed, got: " + @debug.to_string(other))
  }
  assert_eq(publisher.active_reference(), Some(ref1))
  assert_false(publisher.has_blob(@v4_publish.v4_sha256_bytes(bytes_v2_corrupt)))

  // Negative 3: ceiling exhaustion via `@proofs.v3_next_revision` fails closed
  let _ = match publisher.publish(make_valid_candidate(2, b"glTF\x02\x00\x00\x00v2-ok", 1, "v2-ok")) {
    Ok(r) => r
    Err(e) => abort("rev 2 below ceiling=2 must succeed: " + @debug.to_string(e))
  }
  match publisher.publish(make_valid_candidate(3, b"glTF\x02\x00\x00\x00v3-overflow", 2, "v3-over")) {
    Err(@v4_publish.RevisionExhausted(2)) => ()
    other => abort("expected RevisionExhausted(2), got: " + @debug.to_string(other))
  }
  assert_eq(publisher.active_revision(), 2)
}

///|
test "SWB4-243 positive: admitted hot-reload offer and matching decode ticket activate at boundary frame" {
  let publisher = @v4_publish.AssetPublisher::new()
  let coord = @v4_publish.HotReloadCoordinator::new()
  let ref1 = match publisher.publish(make_valid_candidate(1, b"glTF\x02\x00\x00\x00hr-v1", 0, "hr1")) {
    Ok(r) => r
    Err(_) => abort("publish v1 failed")
  }
  let offer1 : @v4_publish.HotReloadOffer = {
    revision: ref1.revision,
    epoch: ref1.epoch,
    scene_revision: ref1.scene_revision,
    artifact_digest: ref1.artifact_digest,
    validation_digest: ref1.validation_digest,
    clip_id: "clip.hero.walk.primary",
  }
  let ticket1 = match coord.admit_offer(offer1, publisher, 48) {
    @v4_publish.TicketIssued(t) => t
    other => abort("expected TicketIssued, got: " + @debug.to_string(other))
  }
  let comp1 : @v4_publish.DecodeCompletion = {
    ticket_id: ticket1.ticket_id,
    revision: ticket1.revision,
    epoch: ticket1.epoch,
    scene_revision: ticket1.scene_revision,
    artifact_digest: ticket1.artifact_digest,
    clip_id: ticket1.clip_id,
    decoded_ok: true,
  }
  let active = match coord.deliver_decode_completion(comp1, publisher) {
    @v4_publish.Activated(s) => s
    other => abort("expected Activated, got: " + @debug.to_string(other))
  }
  assert_eq(active.revision, 1)
  assert_eq(active.clip_id, "clip.hero.walk.primary")
  assert_eq(active.activated_frame, 48)
}

///|
test "SWB4-243 negative: delayed stale completion and stale offer discarded leaving active revision and clip intact" {
  let publisher = @v4_publish.AssetPublisher::new()
  let coord = @v4_publish.HotReloadCoordinator::new()

  // Publish v1 and issue ticket1 (delayed in flight!)
  let ref1 = match publisher.publish(make_valid_candidate(1, b"glTF\x02\x00\x00\x00stale-v1", 0, "s1")) {
    Ok(r) => r
    Err(_) => abort("v1 failed")
  }
  let offer1 : @v4_publish.HotReloadOffer = {
    revision: ref1.revision,
    epoch: ref1.epoch,
    scene_revision: ref1.scene_revision,
    artifact_digest: ref1.artifact_digest,
    validation_digest: ref1.validation_digest,
    clip_id: "clip.hero.walk.primary",
  }
  let stale_ticket = match coord.admit_offer(offer1, publisher, 12) {
    @v4_publish.TicketIssued(t) => t
    _ => abort("expected ticket1")
  }

  // Meanwhile v2 publishes, gets admitted, and activates first
  let ref2 = match publisher.publish(make_valid_candidate(2, b"glTF\x02\x00\x00\x00fresh-v2", 1, "s2")) {
    Ok(r) => r
    Err(_) => abort("v2 failed")
  }
  let offer2 : @v4_publish.HotReloadOffer = {
    revision: ref2.revision,
    epoch: ref2.epoch,
    scene_revision: ref2.scene_revision,
    artifact_digest: ref2.artifact_digest,
    validation_digest: ref2.validation_digest,
    clip_id: "clip.hero.walk.combat",
  }
  let ticket2 = match coord.admit_offer(offer2, publisher, 24) {
    @v4_publish.TicketIssued(t) => t
    _ => abort("expected ticket2")
  }
  let _ = match
    coord.deliver_decode_completion(
      {
        ticket_id: ticket2.ticket_id,
        revision: ticket2.revision,
        epoch: ticket2.epoch,
        scene_revision: ticket2.scene_revision,
        artifact_digest: ticket2.artifact_digest,
        clip_id: ticket2.clip_id,
        decoded_ok: true,
      },
      publisher,
    ) {
    @v4_publish.Activated(s) => s
    _ => abort("expected v2 activation")
  }

  // Now delayed completion for v1 arrives -> MUST be discarded!
  let delayed_comp : @v4_publish.DecodeCompletion = {
    ticket_id: stale_ticket.ticket_id,
    revision: stale_ticket.revision,
    epoch: stale_ticket.epoch,
    scene_revision: stale_ticket.scene_revision,
    artifact_digest: stale_ticket.artifact_digest,
    clip_id: stale_ticket.clip_id,
    decoded_ok: true,
  }
  match coord.deliver_decode_completion(delayed_comp, publisher) {
    @v4_publish.DiscardedStaleCompletion(_) => ()
    other => abort("expected DiscardedStaleCompletion, got: " + @debug.to_string(other))
  }

  // Also test stale offer for v1 (older revision) & stale epoch offer
  match coord.admit_offer(offer1, publisher, 36) {
    @v4_publish.DiscardedStaleOffer(_) => ()
    other => abort("expected DiscardedStaleOffer for rev 1, got: " + @debug.to_string(other))
  }
  let _ = coord.advance_epoch()
  match coord.admit_offer(offer2, publisher, 48) {
    @v4_publish.DiscardedStaleOffer(_) => ()
    other => abort("expected DiscardedStaleOffer for stale epoch, got: " + @debug.to_string(other))
  }

  // Active scene remains strictly on v2 and combat clip!
  match coord.active_scene() {
    Some(s) => {
      assert_eq(s.revision, 2)
      assert_eq(s.artifact_digest, ref2.artifact_digest)
      assert_eq(s.clip_id, "clip.hero.walk.combat")
    }
    None => abort("active scene must stay intact")
  }
  assert_eq(coord.discarded_completion_count(), 1)
  assert_eq(coord.discarded_offer_count(), 2)
}

///|
test "SWB4-244 positive: paired captures at equivalent rational clock pass joint and silhouette check ignoring shading" {
  let tol = make_default_tolerances()
  let digest = @idb.sha256_string("paired-glb-rev-2")
  // 12/24 == 1/2 (exact rational equality across equivalent representations)
  let blender : @v4_publish.CaptureSample = {
    source_kind: @v4_publish.BlenderReference,
    identity: {
      scene_revision: 2,
      artifact_digest: digest,
      clip_id: "clip.hero.walk.primary",
      clock: { frame_num: 12, rate_den: 24 },
    },
    capture_digest: @idb.sha256_string("blender-capture-12-24"),
    shading_tag: "blender-cycles-clay",
    joints: make_sample_joints(0.0, 0.0),
    silhouette: {
      area_px: 18420.0,
      bbox_min_x: 410.0,
      bbox_min_y: 120.0,
      bbox_max_x: 820.0,
      bbox_max_y: 660.0,
      iou_against_reference: 1.0,
      edge_chamfer_px: 0.0,
      mask_digest: @idb.sha256_string("mask-ref"),
    },
  }
  let browser : @v4_publish.CaptureSample = {
    source_kind: @v4_publish.BrowserRuntime,
    identity: {
      scene_revision: 2,
      artifact_digest: digest,
      clip_id: "clip.hero.walk.primary",
      clock: { frame_num: 1, rate_den: 2 },
    },
    capture_digest: @idb.sha256_string("browser-capture-1-2"),
    shading_tag: "webgpu-pbr-midnight-different-lighting",
    joints: make_sample_joints(0.001, 0.002),
    silhouette: {
      area_px: 18405.0,
      bbox_min_x: 411.0,
      bbox_min_y: 120.5,
      bbox_max_x: 819.5,
      bbox_max_y: 660.0,
      iou_against_reference: 0.985,
      edge_chamfer_px: 0.85,
      mask_digest: @idb.sha256_string("mask-browser"),
    },
  }

  let receipt = match @v4_publish.compare_round_trip(blender, browser, tol) {
    Ok(r) => r
    Err(e) => abort("expected matched capture receipt, got: " + @debug.to_string(e))
  }
  assert_eq(receipt.verdict, @v4_publish.Passed)
  assert_true(receipt.shading_excluded)
  assert_eq(receipt.blender_capture_digest, blender.capture_digest)
  assert_eq(receipt.browser_capture_digest, browser.capture_digest)
  assert_true(receipt.max_joint_pos_err_m <= tol.max_joint_pos_err_m)
  assert_true(receipt.silhouette_iou >= tol.min_silhouette_iou)
}

///|
test "SWB4-244 negative: shifted clip or different revision rejected before comparison and joint/silhouette drift fails" {
  let tol = make_default_tolerances()
  let digest = @idb.sha256_string("paired-glb-neg")
  let base_blender : @v4_publish.CaptureSample = {
    source_kind: @v4_publish.BlenderReference,
    identity: {
      scene_revision: 3,
      artifact_digest: digest,
      clip_id: "clip.hero.walk.primary",
      clock: { frame_num: 12, rate_den: 24 },
    },
    capture_digest: @idb.sha256_string("b-cap"),
    shading_tag: "blender",
    joints: make_sample_joints(0.0, 0.0),
    silhouette: {
      area_px: 18000.0,
      bbox_min_x: 400.0,
      bbox_min_y: 100.0,
      bbox_max_x: 800.0,
      bbox_max_y: 650.0,
      iou_against_reference: 1.0,
      edge_chamfer_px: 0.0,
      mask_digest: "m1",
    },
  }
  let matching_browser : @v4_publish.CaptureSample = {
    ..base_blender,
    source_kind: @v4_publish.BrowserRuntime,
    capture_digest: @idb.sha256_string("r-cap"),
  }

  // Negative 1: shifted clip with identical visuals -> rejected BEFORE visual comparison!
  let shifted_clip : @v4_publish.CaptureSample = {
    ..matching_browser,
    identity: { ..matching_browser.identity, clip_id: "clip.hero.walk.combat" },
  }
  match @v4_publish.compare_round_trip(base_blender, shifted_clip, tol) {
    Err(@v4_publish.PairingMismatch(_)) => ()
    other => abort("expected PairingMismatch on shifted clip, got: " + @debug.to_string(other))
  }

  // Negative 2: different scene revision with identical visuals -> rejected BEFORE comparison!
  let diff_rev : @v4_publish.CaptureSample = {
    ..matching_browser,
    identity: { ..matching_browser.identity, scene_revision: 4 },
  }
  match @v4_publish.compare_round_trip(base_blender, diff_rev, tol) {
    Err(@v4_publish.PairingMismatch(_)) => ()
    other => abort("expected PairingMismatch on diff revision, got: " + @debug.to_string(other))
  }

  // Negative 3: shifted rational sample frame (13/24 != 12/24) -> rejected BEFORE comparison!
  let diff_clock : @v4_publish.CaptureSample = {
    ..matching_browser,
    identity: { ..matching_browser.identity, clock: { frame_num: 13, rate_den: 24 } },
  }
  match @v4_publish.compare_round_trip(base_blender, diff_clock, tol) {
    Err(@v4_publish.PairingMismatch(_)) => ()
    other => abort("expected PairingMismatch on diff clock, got: " + @debug.to_string(other))
  }

  // Negative 4: injected joint drift (0.04m > 0.005m) -> Failed receipt naming LeftHand
  let joint_drift : @v4_publish.CaptureSample = {
    ..matching_browser,
    joints: make_sample_joints(0.04, 0.0),
  }
  let r_joint = match @v4_publish.compare_round_trip(base_blender, joint_drift, tol) {
    Ok(r) => r
    Err(e) => abort("expected Failed receipt, got Err: " + @debug.to_string(e))
  }
  assert_eq(r_joint.verdict, @v4_publish.Failed)
  assert_eq(r_joint.worst_joint_name, "LeftHand")
  assert_true(r_joint.max_joint_pos_err_m > tol.max_joint_pos_err_m)

  // Negative 5: injected silhouette drift (IoU 0.72 < 0.95, chamfer 6.5px > 2.0px)
  let sil_drift : @v4_publish.CaptureSample = {
    ..matching_browser,
    silhouette: {
      ..matching_browser.silhouette,
      iou_against_reference: 0.72,
      edge_chamfer_px: 6.5,
      bbox_max_x: 812.0,
    },
  }
  let r_sil = match @v4_publish.compare_round_trip(base_blender, sil_drift, tol) {
    Ok(r) => r
    Err(e) => abort("expected Failed receipt, got Err: " + @debug.to_string(e))
  }
  assert_eq(r_sil.verdict, @v4_publish.Failed)
  assert_true(r_sil.failure_reasons.length() >= 2)
}

///|
test "SWB4-245 positive: storage fault retains previous durable revision and exposes typed failure and recovery action" {
  let publisher = @v4_publish.AssetPublisher::new()
  let bytes_v1 = b"glTF\x02\x00\x00\x00retained-good-v1"
  let ref1 = match publisher.publish(make_valid_candidate(1, bytes_v1, 0, "rec-v1")) {
    Ok(r) => r
    Err(_) => abort("v1 publish failed")
  }

  // Inject storage unavailable fault
  publisher.inject_fault(Some(@v4_publish.StorageUnavailable("OPFS quota locked")))
  match publisher.publish(make_valid_candidate(2, b"glTF\x02\x00\x00\x00v2-blocked", 1, "rec-v2")) {
    Err(@v4_publish.StorageAuthorityUnavailable(_)) => ()
    other => abort("expected StorageAuthorityUnavailable, got: " + @debug.to_string(other))
  }

  let status = publisher.workbench_status()
  assert_eq(publisher.active_reference(), Some(ref1))
  assert_eq(status.retained_revision, Some(1))
  assert_eq(status.retained_digest, Some(ref1.artifact_digest))
  assert_eq(status.last_verdict, @v4_publish.ToolError)
  assert_eq(status.recovery_action, @v4_publish.RetryAfterStorageRestore)
  assert_false(status.last_commit_succeeded)

  // Inject IDB transaction commit abort -> still retains v1
  publisher.inject_fault(Some(@v4_publish.MetadataTxAbort("disk busy")))
  match publisher.publish(make_valid_candidate(2, b"glTF\x02\x00\x00\x00v2-tx-abort", 1, "rec-v2-tx")) {
    Err(@v4_publish.MetadataCommitFailed(_)) => ()
    other => abort("expected MetadataCommitFailed, got: " + @debug.to_string(other))
  }
  assert_eq(publisher.active_reference(), Some(ref1))

  // Also test UnsavedAuthority boundary refusal
  publisher.set_authority(@opfs.UnsavedAuthority)
  match publisher.publish(make_valid_candidate(2, b"glTF\x02\x00\x00\x00v2-unsaved", 1, "rec-v2-un")) {
    Err(@v4_publish.StorageAuthorityUnavailable(_)) => ()
    other => abort("expected StorageAuthorityUnavailable for UnsavedAuthority, got: " + @debug.to_string(other))
  }
  assert_eq(publisher.workbench_status().recovery_action, @v4_publish.SwitchStorageAuthority)
  assert_eq(publisher.active_reference(), Some(ref1))
}

///|
test "SWB4-245 negative: failed commit hidden behind a misleading Passed badge is detected by inspector audit" {
  let publisher = @v4_publish.AssetPublisher::new()
  let ref1 = match publisher.publish(make_valid_candidate(1, b"glTF\x02\x00\x00\x00audit-v1", 0, "aud1")) {
    Ok(r) => r
    Err(_) => abort("v1 failed")
  }
  publisher.inject_fault(Some(@v4_publish.MetadataTxAbort("injected commit fault")))
  let _ = publisher.publish(make_valid_candidate(2, b"glTF\x02\x00\x00\x00audit-v2", 1, "aud2"))

  // Misleading UI badge claims Passed after failed commit -> MUST be detected
  match
    @v4_publish.audit_workbench_consistency(
      @v4_publish.Passed,
      Some(1),
      Some(ref1.artifact_digest),
      publisher,
    ) {
    Err(@v4_publish.MisleadingSuccessBadge(reported=@v4_publish.Passed)) => ()
    other => abort("expected MisleadingSuccessBadge, got: " + @debug.to_string(other))
  }

  // Misleading UI claims revision 2 is active while store holds revision 1 -> MUST be detected
  match
    @v4_publish.audit_workbench_consistency(
      @v4_publish.ToolError,
      Some(2),
      Some(ref1.artifact_digest),
      publisher,
    ) {
    Err(@v4_publish.ActiveRevisionDrift(reported=Some(2), durable=Some(1))) => ()
    other => abort("expected ActiveRevisionDrift, got: " + @debug.to_string(other))
  }

  // Honest workbench status passes audit
  let honest = publisher.workbench_status()
  assert_eq(
    @v4_publish.audit_workbench_consistency(
      honest.last_verdict,
      honest.retained_revision,
      honest.retained_digest,
      publisher,
    ),
    Ok(()),
  )
}

///|
test "SWB4-246 positive: restore known-good snapshot activates prior digest under a NEW monotonic revision" {
  // Verify pure rollback CAS predicate exported for N04
  assert_eq(@v4_publish.v4_rollback_cas_step(2, 2, 10, 1, true, true, true), (true, 3))
  assert_eq(@v4_publish.v4_rollback_cas_step(2, 1, 10, 1, true, true, true), (false, 2))
  assert_eq(@v4_publish.v4_rollback_cas_step(2, 2, 10, 1, false, true, true), (false, 2))

  let publisher = @v4_publish.AssetPublisher::new()
  let bytes_v1 = b"glTF\x02\x00\x00\x00known-good-v1"
  let bytes_v2 = b"glTF\x02\x00\x00\x00newer-v2"
  let ref1 = match publisher.publish(make_valid_candidate(1, bytes_v1, 0, "rb1")) {
    Ok(r) => r
    Err(_) => abort("v1 failed")
  }
  let _ = match publisher.publish(make_valid_candidate(2, bytes_v2, 1, "rb2")) {
    Ok(r) => r
    Err(_) => abort("v2 failed")
  }
  assert_eq(publisher.active_revision(), 2)

  let auth : @v4_publish.RollbackAuthority = {
    actor_id: "operator-1",
    epoch: publisher.current_epoch(),
    authorized: true,
  }
  let restored = match publisher.restore_snapshot(ref1.artifact_digest, 2, auth) {
    Ok(r) => r
    Err(e) => abort("expected monotonic rollback to succeed, got: " + @debug.to_string(e))
  }
  // Strictly NEW monotonic revision 3 (> 2), NEVER decremented to 1!
  assert_eq(restored.revision, 3)
  assert_eq(restored.artifact_digest, ref1.artifact_digest)
  assert_eq(restored.restored_from_revision, Some(1))
  assert_eq(publisher.active_revision(), 3)
  assert_eq(publisher.read_active_payload(), Some(bytes_v1))
}

///|
test "SWB4-246 negative: stale authority, removed artifact, and non-monotonic decrement rollback are rejected" {
  let publisher = @v4_publish.AssetPublisher::new()
  let bytes_v1 = b"glTF\x02\x00\x00\x00prior-v1"
  let bytes_v2 = b"glTF\x02\x00\x00\x00current-v2"
  let ref1 = match publisher.publish(make_valid_candidate(1, bytes_v1, 0, "rbn1")) {
    Ok(r) => r
    Err(_) => abort("v1 failed")
  }
  let ref2 = match publisher.publish(make_valid_candidate(2, bytes_v2, 1, "rbn2")) {
    Ok(r) => r
    Err(_) => abort("v2 failed")
  }

  // Negative 1: non-monotonic rollback attempting to decrement revision back to 1
  let cur_auth : @v4_publish.RollbackAuthority = {
    actor_id: "operator-1",
    epoch: publisher.current_epoch(),
    authorized: true,
  }
  match
    publisher.restore_snapshot(
      ref1.artifact_digest,
      2,
      cur_auth,
      requested_revision_override=Some(1),
    ) {
    Err(@v4_publish.NonMonotonicRollbackRejected(requested=1, current=2)) => ()
    other => abort("expected NonMonotonicRollbackRejected, got: " + @debug.to_string(other))
  }

  // Negative 2: stale authority epoch
  let old_epoch = publisher.current_epoch()
  let _ = publisher.advance_epoch()
  let stale_auth : @v4_publish.RollbackAuthority = {
    actor_id: "operator-1",
    epoch: old_epoch,
    authorized: true,
  }
  match publisher.restore_snapshot(ref1.artifact_digest, 2, stale_auth) {
    Err(@v4_publish.RollbackAuthorityStale(_)) => ()
    other => abort("expected RollbackAuthorityStale, got: " + @debug.to_string(other))
  }

  // Negative 3: removed artifact bytes in v4_assets store
  assert_true(publisher.remove_blob_for_test(ref1.artifact_digest))
  let fresh_auth : @v4_publish.RollbackAuthority = {
    actor_id: "operator-1",
    epoch: publisher.current_epoch(),
    authorized: true,
  }
  match publisher.restore_snapshot(ref1.artifact_digest, 2, fresh_auth) {
    Err(@v4_publish.RollbackArtifactMissing(_)) => ()
    other => abort("expected RollbackArtifactMissing, got: " + @debug.to_string(other))
  }

  // Previous active revision 2 remains strictly intact and diagnostic is visible in workbench
  assert_eq(publisher.active_reference(), Some(ref2))
  assert_eq(publisher.active_revision(), 2)
  assert_eq(publisher.read_active_payload(), Some(bytes_v2))
  assert_false(publisher.workbench_status().last_commit_succeeded)
}

///|
test "SWB4-242 positive: fresh-instance reload and two independent competing writers enforce in-transaction CAS (R1-H02)" {
  let cluster = @v4_publish.SharedDurableAssetCluster::new()
  let store_a = cluster.open_writer("tab-A")
  let store_b = cluster.open_writer("tab-B")
  let writer_a = @v4_publish.AssetPublisher::open(store_a)
  let writer_b = @v4_publish.AssetPublisher::open(store_b)

  // Publish rev 1 from writer_a
  let bytes_v1 = b"glTF\x02\x00\x00\x00durable-shared-v1"
  let ref1 = match writer_a.publish(make_valid_candidate(1, bytes_v1, 0, "sh1")) {
    Ok(r) => r
    Err(e) => abort("writer_a v1 failed: " + @debug.to_string(e))
  }
  assert_eq(ref1.revision, 1)

  // Independent writer_b immediately sees durable rev 1 (no stale local cache)
  assert_eq(writer_b.active_revision(), 1)
  assert_eq(writer_b.active_digest(), Some(ref1.artifact_digest))

  // Both writers prepare competing candidates from base_revision=1
  let bytes_v2_a = b"glTF\x02\x00\x00\x00writer-A-wins-v2"
  let bytes_v2_b = b"glTF\x02\x00\x00\x00writer-B-loses-v2"
  let cand_a = make_valid_candidate(2, bytes_v2_a, 1, "race-tab-a")
  let cand_b = make_valid_candidate(2, bytes_v2_b, 1, "race-tab-b")

  let ref2 = match writer_a.publish(cand_a) {
    Ok(r) => r
    Err(e) => abort("writer_a v2 CAS must succeed: " + @debug.to_string(e))
  }
  assert_eq(ref2.revision, 2)

  // Independent writer_b attempts CAS with expected_base=1 -> rejected INSIDE atomic IDB transaction!
  match writer_b.publish(cand_b) {
    Err(@v4_publish.RevisionConflict(expected=1, actual=2)) => ()
    other =>
      abort("writer_b competing CAS must fail with RevisionConflict(1,2), got: " +
        @debug.to_string(other))
  }
  // Durable state remains strictly on rev 2 with writer_a's verified payload
  assert_eq(writer_b.active_revision(), 2)
  assert_eq(writer_b.read_active_payload(), Some(bytes_v2_a))

  // Same-digest competing writers (R2-C01 invariant): losing writer publishing identical
  // bytes MUST NOT delete the winning revision's immutable content-addressed blob!
  let same_bytes = b"glTF\x02\x00\x00\x00shared-identical-v3"
  let same_sha = @v4_publish.v4_sha256_bytes(same_bytes)
  let same_a = make_valid_candidate(3, same_bytes, 2, "same-digest-a")
  let same_b = make_valid_candidate(3, same_bytes, 2, "same-digest-b")
  let ref3 = match writer_a.publish(same_a) {
    Ok(r) => r
    Err(e) => abort("writer_a v3 same-digest must succeed: " + @debug.to_string(e))
  }
  assert_eq(ref3.revision, 3)
  match writer_b.publish(same_b) {
    Err(@v4_publish.RevisionConflict(expected=2, actual=3)) => ()
    other =>
      abort("writer_b same-digest must fail with RevisionConflict(2,3), got: " +
        @debug.to_string(other))
  }
  assert_true(writer_b.has_blob(same_sha))
  assert_eq(writer_b.read_active_payload(), Some(same_bytes))

  // Fresh-instance reload recovery: drop writer_a, simulate browser reload, open brand-new publisher_reloaded
  let reloaded_store = cluster.reload_writer(store_a, new_client_id="tab-reloaded")
  let publisher_reloaded = @v4_publish.AssetPublisher::open(reloaded_store)
  assert_eq(publisher_reloaded.active_revision(), 3)
  assert_eq(publisher_reloaded.active_digest(), Some(ref3.artifact_digest))
  let reloaded_payload = match publisher_reloaded.read_active_payload() {
    Some(b) => b
    None => abort("reloaded publisher must read durable v3 payload")
  }
  assert_eq(@v4_publish.v4_sha256_bytes(reloaded_payload), ref3.artifact_digest)
  assert_eq(reloaded_payload, same_bytes)
}

///|
test "SWB4-242 negative: crash BEFORE and AFTER metadata CAS commit recover exact durable state on fresh instance (R1-H02)" {
  let cluster = @v4_publish.SharedDurableAssetCluster::new()
  let store1 = cluster.open_writer("proc-1")
  let pub1 = @v4_publish.AssetPublisher::open(store1)

  let bytes_v1 = b"glTF\x02\x00\x00\x00crash-base-v1"
  let ref1 = match pub1.publish(make_valid_candidate(1, bytes_v1, 0, "cr1")) {
    Ok(r) => r
    Err(e) => abort("base v1 publish failed: " + @debug.to_string(e))
  }

  // Case A: Crash AFTER staging immutable bytes, BEFORE metadata CAS commit
  pub1.inject_fault(Some(@v4_publish.InterruptBetweenStageAndCommit))
  let bytes_orphan = b"glTF\x02\x00\x00\x00crash-before-cas-orphan"
  match pub1.publish(make_valid_candidate(2, bytes_orphan, 1, "cr-before")) {
    Err(@v4_publish.CommitInterrupted(_)) => ()
    other => abort("expected CommitInterrupted before commit, got: " + @debug.to_string(other))
  }
  // Orphan blob exists on disk, yet fresh post-crash instance recovers rev 1 cleanly!
  let fresh_after_pre = @v4_publish.AssetPublisher::open(
    cluster.open_fresh_after_crash("proc-2-after-pre-crash"),
  )
  assert_true(fresh_after_pre.has_blob(@v4_publish.v4_sha256_bytes(bytes_orphan)))
  assert_eq(fresh_after_pre.active_revision(), 1)
  assert_eq(fresh_after_pre.active_digest(), Some(ref1.artifact_digest))
  assert_eq(fresh_after_pre.read_active_payload(), Some(bytes_v1))

  // Case B: Crash AFTER atomic metadata CAS commit, BEFORE caller receives Ok
  fresh_after_pre.inject_fault(Some(@v4_publish.InterruptAfterMetadataCommit))
  let bytes_v2 = b"glTF\x02\x00\x00\x00crash-after-cas-committed-v2"
  let v2_sha = @v4_publish.v4_sha256_bytes(bytes_v2)
  match fresh_after_pre.publish(make_valid_candidate(2, bytes_v2, 1, "cr-after")) {
    Err(@v4_publish.CommitInterrupted(_)) => ()
    other => abort("expected CommitInterrupted after commit, got: " + @debug.to_string(other))
  }
  // Brand-new post-crash instance MUST recover durable rev 2 and verified payload bytes intact!
  let fresh_after_post = @v4_publish.AssetPublisher::open(
    cluster.open_fresh_after_crash("proc-3-after-post-crash"),
  )
  assert_eq(fresh_after_post.active_revision(), 2)
  assert_eq(fresh_after_post.active_digest(), Some(v2_sha))
  assert_eq(fresh_after_post.read_active_payload(), Some(bytes_v2))
}

///|
test "SWB4-246 positive: rollback restores prior known-good artifact across fresh-instance reload via durable history" {
  let cluster = @v4_publish.SharedDurableAssetCluster::new()
  let store_a = cluster.open_writer("session-1")
  let pub_a = @v4_publish.AssetPublisher::open(store_a)

  let bytes_v1 = b"glTF\x02\x00\x00\x00reload-rollback-v1"
  let bytes_v2 = b"glTF\x02\x00\x00\x00reload-rollback-v2"
  let ref1 = match pub_a.publish(make_valid_candidate(1, bytes_v1, 0, "rrb1")) {
    Ok(r) => r
    Err(_) => abort("v1 failed")
  }
  let _ = match pub_a.publish(make_valid_candidate(2, bytes_v2, 1, "rrb2")) {
    Ok(r) => r
    Err(_) => abort("v2 failed")
  }

  // Reload into a brand-new publisher instance with ZERO in-memory history maps!
  let store_reloaded = cluster.reload_writer(store_a, new_client_id="session-2")
  let pub_reloaded = @v4_publish.AssetPublisher::open(store_reloaded)
  assert_eq(pub_reloaded.active_revision(), 2)

  let auth : @v4_publish.RollbackAuthority = {
    actor_id: "operator-reloaded",
    epoch: pub_reloaded.current_epoch(),
    authorized: true,
  }
  let restored = match pub_reloaded.restore_snapshot(ref1.artifact_digest, 2, auth) {
    Ok(r) => r
    Err(e) => abort("cross-reload rollback failed: " + @debug.to_string(e))
  }
  assert_eq(restored.revision, 3)
  assert_eq(restored.artifact_digest, ref1.artifact_digest)
  assert_eq(restored.restored_from_revision, Some(1))
  assert_eq(pub_reloaded.read_active_payload(), Some(bytes_v1))
}
