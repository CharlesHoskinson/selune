///|
/// Whitebox verification of the Selune crypto `silverfire-domain-pack/1` record (`Q10-11`).

///|
test "Q10-11: selune_crypto_domain_pack_json declares schema, x-ecdsa.assumption, and zero L3 kinds" {
  let raw = selune_crypto_domain_pack_json()
  assert_true(raw.contains("\"schema\": \"silverfire-domain-pack/1\""))
  assert_true(raw.contains("\"pack_name\": \"selune-crypto\""))
  assert_true(raw.contains("\"license\": \"Apache-2.0\""))
  assert_true(raw.contains("\"name\": \"x-ecdsa.assumption\""))
  assert_true(raw.contains("\"type\": \"enum(A1|A2|A3|A4|A5)\""))
  assert_true(raw.contains("\"checking_effect\": \"trust-assumption-binding\""))
  assert_true(raw.contains("\"rule_id\": \"CRYPTO-A4-CT\""))
  assert_true(raw.contains("\"rule_id\": \"CRYPTO-A5-SELFVERIFY\""))
  assert_false(raw.contains("\"level\": \"L3\""))
  assert_false(raw.contains("\"disables_core_check\": true"))
}
