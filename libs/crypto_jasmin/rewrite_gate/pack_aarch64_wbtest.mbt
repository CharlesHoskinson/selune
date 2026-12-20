///|
/// Whitebox tests for Q12-20 (`W4-07` follow-up): strict boolean flag decoding
/// and parity with `libs/evidence/aarch64_pack_policy.mbt` and `mars1 validate-pack`.

///|
test "W4-07 fu: reject non-boolean rewrite_lane_enabled/enabled strings and match boolean parity on identical pack bytes" {
  // Astra exact probe: rewrite_lanes with enabled=false and rewrite_lane_enabled="true" (string!)
  let probe_str_true =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": "true" }
    #|  ]
    #|}
  let r_str_true = validate_crypto_pack_aarch64_cap(probe_str_true)
  assert_false(r_str_true.ok)
  assert_true(
    r_str_true.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[malformed-lane-flag]") }),
  )

  // String "false" on rewrite_lane_enabled MUST also be rejected as malformed
  let probe_str_false =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": "false" }
    #|  ]
    #|}
  let r_str_false = validate_crypto_pack_aarch64_cap(probe_str_false)
  assert_false(r_str_false.ok)
  assert_true(
    r_str_false.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[malformed-lane-flag]") }),
  )

  // String "false" / "true" / integer 0 / 1 / null on enabled or rewrite_enabled MUST be rejected
  for malformed_pack in [
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-m1\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":\"false\",\"rewrite_lane_enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-m2\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":\"true\",\"rewrite_lane_enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-m3\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":1}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-m4\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":0,\"rewrite_lane_enabled\":false}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-m5\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":null}]}",
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-m6\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"x86_64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_enabled\":\"true\"}]}",
  ] {
    let res = validate_crypto_pack_aarch64_cap(malformed_pack)
    assert_false(res.ok)
    assert_true(
      res.diagnostics
      .iter()
      .any(fn(d) { d.contains("Q12-20[malformed-lane-flag]") }),
    )
  }

  // Boolean true on rewrite_lane_enabled -> rejected as forbidden AArch64 rewrite lane
  let probe_bool_true =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": true }
    #|  ]
    #|}
  let r_bool_true = validate_crypto_pack_aarch64_cap(probe_bool_true)
  assert_false(r_bool_true.ok)
  assert_true(
    r_bool_true.diagnostics
    .iter()
    .any(fn(d) { d.contains("Q12-20[aarch64-rewrite-lane-forbidden]") }),
  )

  // Boolean false on both enabled and rewrite_lane_enabled -> admitted
  let probe_bool_false =
    #|{
    #|  "schema": "silverfire-domain-pack/1",
    #|  "pack_name": "w407-fu-parity",
    #|  "version": "1.0.0",
    #|  "license": "Apache-2.0",
    #|  "rewrite_lanes": [
    #|    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": false }
    #|  ]
    #|}
  let r_bool_false = validate_crypto_pack_aarch64_cap(probe_bool_false)
  assert_true(r_bool_false.ok)
}
