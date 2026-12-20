///|
/// Whitebox tests for `libs/evidence/aarch64_pack_policy.mbt` (`W4-07`).

///|
test "W4-07 shared decode_strict_opt_bool rejects all non-boolean JSON types" {
  let obj : Map[String, Json] = {
    "b_true": Json::boolean(true),
    "b_false": Json::boolean(false),
    "s_true": Json::string("true"),
    "s_false": Json::string("false"),
    "n_one": Json::number(1.0),
    "n_zero": Json::number(0.0),
    "v_null": Json::null(),
    "v_arr": Json::array([]),
    "v_obj": Json::object({}),
  }
  assert_eq(decode_strict_opt_bool(obj, "missing"), Ok(None))
  assert_eq(decode_strict_opt_bool(obj, "b_true"), Ok(Some(true)))
  assert_eq(decode_strict_opt_bool(obj, "b_false"), Ok(Some(false)))
  for bad_key in [
    "s_true", "s_false", "n_one", "n_zero", "v_null", "v_arr", "v_obj",
  ] {
    match decode_strict_opt_bool(obj, bad_key) {
      Ok(_) => fail("expected non-boolean error for " + bad_key)
      Err(msg) => assert_eq(msg, "non-boolean flag '" + bad_key + "'")
    }
  }
}

///|
test "W4-07 shared validate_aarch64_pack_json handles string vs boolean flags identically" {
  // String "true" -> Q12-20[malformed-lane-flag]
  let r_st = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":\"true\"}]}",
  )
  assert_false(r_st.ok)
  assert_eq(r_st.verdict, Failed)
  assert_true(
    r_st.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[malformed-lane-flag]") }),
  )

  // String "false" -> Q12-20[malformed-lane-flag]
  let r_sf = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":\"false\"}]}",
  )
  assert_false(r_sf.ok)
  assert_true(
    r_sf.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[malformed-lane-flag]") }),
  )

  // String "false" on enabled -> Q12-20[malformed-lane-flag]
  let r_ef = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":\"false\",\"rewrite_lane_enabled\":false}]}",
  )
  assert_false(r_ef.ok)
  assert_true(
    r_ef.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[malformed-lane-flag]") }),
  )

  // Boolean true -> Q12-20[aarch64-rewrite-lane-forbidden]
  let r_bt = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":true}]}",
  )
  assert_false(r_bt.ok)
  assert_true(
    r_bt.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[aarch64-rewrite-lane-forbidden]") }),
  )

  // Boolean false -> admitted
  let r_bf = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":false}]}",
  )
  assert_true(r_bf.ok)
  assert_eq(r_bf.verdict, Passed)
  assert_eq(r_bf.aarch64_entries_checked, 1)

  // AArch64 > L1 -> Q12-20[aarch64-level-cap-exceeded]
  let r_l2 = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"targets\":[{\"arch\":\"aarch64\",\"ceiling\":\"L2\"}]}",
  )
  assert_false(r_l2.ok)
  assert_true(
    r_l2.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[aarch64-level-cap-exceeded]") }),
  )

  // Non-AArch64 contradictory -> Q12-20[contradictory-lane-flags]
  let r_cx = validate_aarch64_pack_json(
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"p\",\"rewrite_lanes\":[{\"arch\":\"x86_64\",\"level\":\"L2\",\"enabled\":false,\"rewrite_lane_enabled\":true}]}",
  )
  assert_false(r_cx.ok)
  assert_true(
    r_cx.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[contradictory-lane-flags]") }),
  )
}
