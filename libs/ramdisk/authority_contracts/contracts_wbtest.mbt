///|
test "authority_contracts: denial exit codes, reader mask, and limit attenuation" {
  assert_eq(DenialCode::RuntimeUnavailable.exit_code(), 1)
  assert_eq(DenialCode::InvalidInput.exit_code(), 2)
  assert_eq(DenialCode::AuthorizationDenied.exit_code(), 3)
  assert_eq(DenialCode::QuotaExceeded.exit_code(), 4)
  assert_eq(DenialCode::LeaseFreshnessDenied.exit_code(), 5)
  assert_eq(CAP_READER_PROFILE_MASK & CAP_CHECKPOINT, 0UL)
  assert_eq(CAP_READER_PROFILE_MASK & CAP_KG_INGEST, 0UL)
  assert_true((CAP_READER_PROFILE_MASK & CAP_KG_QUERY) != 0UL)

  let parent : TenantLimits = {
    max_bytes: 67108864L,
    max_inodes: 4096L,
    max_pinned_generations: 10,
    max_lease_turns: 50,
    max_lease_tokens: 200000L,
    max_lease_ttl_ms: 3600000L,
  }
  let child : TenantLimits = { ..parent, max_bytes: 33554432L }
  let broader : TenantLimits = { ..parent, max_inodes: 8192L }
  assert_true(TenantLimits::attenuates_within(child, parent))
  assert_false(TenantLimits::attenuates_within(broader, parent))
}
