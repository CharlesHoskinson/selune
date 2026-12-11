///|
/// Whitebox tests for `v4_browser/bridge` closing `R2-H02` and `R2-H03`.

///|
test "R2-H03 typed worker ticket settlement with independent gen/rev and content identity binding" {
  let valid_digest = "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22"
  let wrong_digest = "000000000000000000000000000000000000000000000000000000000000dead"

  // 1. Positive independent-counter test: active_gen=2, active_rev=1 matching reply_gen=2, reply_rev=1
  let (ok_pos, v_pos, code_pos, _) = settle_worker_reply_ticket({
    active_ticket_id: 7,
    active_gen: 2,
    active_rev: 1,
    reply_ticket_id: 7,
    reply_gen: 2,
    reply_rev: 1,
    expected_digest: valid_digest,
    reply_digest: valid_digest,
    expected_clip: "walk_cycle_01",
    reply_clip: "walk_cycle_01",
  })
  assert_true(ok_pos)
  assert_eq(v_pos, "passed")
  assert_eq(code_pos, "TICKET_ADMITTED")

  // 2. Negative control: matching gen=2, rev=1 & clip, WRONG digest -> refused DIGEST_MISMATCH
  let (ok_dig, v_dig, code_dig, _) = settle_worker_reply_ticket({
    active_ticket_id: 7,
    active_gen: 2,
    active_rev: 1,
    reply_ticket_id: 7,
    reply_gen: 2,
    reply_rev: 1,
    expected_digest: valid_digest,
    reply_digest: wrong_digest,
    expected_clip: "walk_cycle_01",
    reply_clip: "walk_cycle_01",
  })
  assert_false(ok_dig)
  assert_eq(v_dig, "failed")
  assert_eq(code_dig, "DIGEST_MISMATCH")

  // 3. Negative control: empty expected digest -> refused DIGEST_MISMATCH
  let (ok_empty_dig, _, code_empty_dig, _) = settle_worker_reply_ticket({
    active_ticket_id: 7,
    active_gen: 2,
    active_rev: 1,
    reply_ticket_id: 7,
    reply_gen: 2,
    reply_rev: 1,
    expected_digest: "",
    reply_digest: valid_digest,
    expected_clip: "walk_cycle_01",
    reply_clip: "walk_cycle_01",
  })
  assert_false(ok_empty_dig)
  assert_eq(code_empty_dig, "DIGEST_MISMATCH")

  // 4. Negative control: matching gen=2, rev=1 & digest, WRONG clip -> refused CLIP_MISMATCH
  let (ok_clip, v_clip, code_clip, _) = settle_worker_reply_ticket({
    active_ticket_id: 7,
    active_gen: 2,
    active_rev: 1,
    reply_ticket_id: 7,
    reply_gen: 2,
    reply_rev: 1,
    expected_digest: valid_digest,
    reply_digest: valid_digest,
    expected_clip: "walk_cycle_01",
    reply_clip: "alt_pose_02",
  })
  assert_false(ok_clip)
  assert_eq(v_clip, "failed")
  assert_eq(code_clip, "CLIP_MISMATCH")

  // 5. Negative control: independent stale generation (reply_gen=1 vs active_gen=2, rev=1) -> STALE_HOT_RELOAD_TICKET
  let (ok_sgen, v_sgen, code_sgen, _) = settle_worker_reply_ticket({
    active_ticket_id: 7,
    active_gen: 2,
    active_rev: 1,
    reply_ticket_id: 7,
    reply_gen: 1,
    reply_rev: 1,
    expected_digest: valid_digest,
    reply_digest: valid_digest,
    expected_clip: "walk_cycle_01",
    reply_clip: "walk_cycle_01",
  })
  assert_false(ok_sgen)
  assert_eq(v_sgen, "counterexample")
  assert_eq(code_sgen, "STALE_HOT_RELOAD_TICKET")

  // 6. Negative control: independent stale revision (reply_rev=1 vs active_rev=2, gen=2) -> STALE_HOT_RELOAD_TICKET
  let (ok_srev, v_srev, code_srev, _) = settle_worker_reply_ticket({
    active_ticket_id: 7,
    active_gen: 2,
    active_rev: 2,
    reply_ticket_id: 7,
    reply_gen: 2,
    reply_rev: 1,
    expected_digest: valid_digest,
    reply_digest: valid_digest,
    expected_clip: "walk_cycle_01",
    reply_clip: "walk_cycle_01",
  })
  assert_false(ok_srev)
  assert_eq(v_srev, "counterexample")
  assert_eq(code_srev, "STALE_HOT_RELOAD_TICKET")
}

///|
test "R2-H02 authoritative manifest clip map rejects empty/unknown clips and out-of-range frames" {
  let manifest = "{\"walk_cycle_01\":{\"animation_index\":0,\"frame_count\":25,\"rate_num\":24,\"rate_den\":1},\"alt_pose_02\":{\"animation_index\":1,\"frame_count\":25,\"rate_num\":24,\"rate_den\":1}}"
  match parse_manifest_clip_map_json(manifest) {
    Ok(entries) => assert_eq(entries.length(), 2)
    Err(e) => abort("expected valid manifest parse: " + e)
  }
  assert_true(parse_manifest_clip_map_json("") is Err(_))
  assert_true(parse_manifest_clip_map_json("{}") is Err(_))

  // Unknown clip MUST be refused before GLB decode (NEVER aliased to index 0!)
  let res_unknown = admit_and_evaluate_glb_json(
    "",
    "",
    "unlisted-audit-clip",
    0,
    24,
    1,
    1,
    manifest,
  )
  assert_true(res_unknown.contains("\"ok\":false"))
  assert_true(res_unknown.contains("\"UNKNOWN_CLIP_ID\""))

  // Negative frame (-1) MUST be refused (NEVER clamped to 0!)
  let res_neg = admit_and_evaluate_glb_json(
    "",
    "",
    "walk_cycle_01",
    -1,
    24,
    1,
    1,
    manifest,
  )
  assert_true(res_neg.contains("\"ok\":false"))
  assert_true(res_neg.contains("\"INVALID_CAPTURE_SAMPLE\""))

  // Out-of-range upper frame (25 >= frame_count 25) MUST be refused
  let res_hi = admit_and_evaluate_glb_json(
    "",
    "",
    "walk_cycle_01",
    25,
    24,
    1,
    1,
    manifest,
  )
  assert_true(res_hi.contains("\"ok\":false"))
  assert_true(res_hi.contains("\"INVALID_CAPTURE_SAMPLE\""))

  // Non-positive rate MUST be refused
  let res_rate = admit_and_evaluate_glb_json(
    "",
    "",
    "walk_cycle_01",
    0,
    0,
    1,
    1,
    manifest,
  )
  assert_true(res_rate.contains("\"ok\":false"))
  assert_true(res_rate.contains("\"INVALID_CAPTURE_SAMPLE\""))
}
