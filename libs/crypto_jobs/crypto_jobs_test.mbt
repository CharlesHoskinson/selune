///|
/// Blackbox public-API acceptance tests verifying exported `hoskinson/agentic_crypto_jobs`
/// contracts covering `SCR-036`, `seal.admit`, and `seal.reserve`.
test "blackbox: standalone acceptance fixture and public API determinism" {
  let r1 = @agentic_crypto_jobs.run_standalone_acceptance_fixture().unwrap()
  let r2 = @agentic_crypto_jobs.run_standalone_acceptance_fixture().unwrap()
  assert_eq(r1, r2)
  assert_eq(r1.checks_passed, 10)
  assert_true(r1.alias_joint_admission_denied)
  assert_true(r1.reimport_duplicate_rejected)
  assert_eq(r1.worker_parity_digest_1, r1.worker_parity_digest_8)
}

///|
test "blackbox: selective batch admission rejects alias contention and preserves unique physical nonce owners" {
  let p = @agentic_crypto_jobs.KeyProvider::new("bb-provider")
  let k = FixedArray::make(32, b'\x33')
  let _ = p.import_aead_key("primary", k, 1L, [@ct.KeyOperation::Seal, Wrap]).unwrap()
  let _ = p.add_alias("primary", "shadow").unwrap()

  let n_clash = FixedArray::make(12, b'\x11')
  let n_ok = FixedArray::make(12, b'\x22')
  let adm = @agentic_crypto_jobs.admit_batch_selective(
    p,
    @ct.ResourceCeiling::default_v030(),
    [
      {
        request_id: "bb-1",
        key_alias: "primary",
        expected_key_epoch: Some(1L),
        nonce: n_clash,
        intent_digest: @agentic_crypto_jobs.sha256_digest(b"1"),
        payload_bytes: 32,
        aad_bytes: 16,
        recipient_count: 1,
      },
      {
        request_id: "bb-2-alias",
        key_alias: "shadow",
        expected_key_epoch: Some(1L),
        nonce: n_clash,
        intent_digest: @agentic_crypto_jobs.sha256_digest(b"2"),
        payload_bytes: 32,
        aad_bytes: 16,
        recipient_count: 1,
      },
      {
        request_id: "bb-3-indep",
        key_alias: "shadow",
        expected_key_epoch: Some(1L),
        nonce: n_ok,
        intent_digest: @agentic_crypto_jobs.sha256_digest(b"3"),
        payload_bytes: 32,
        aad_bytes: 16,
        recipient_count: 1,
      },
    ],
  )
  assert_eq(adm.admitted.length(), 2)
  assert_eq(adm.rejected.length(), 1)
  assert_eq(adm.rejected[0].code, @ct.ProtocolErrorCode::ConflictDetected)
  assert_eq(adm.rejected[0].request_id, "bb-2-alias")
  assert_true(@agentic_crypto_jobs.verify_unique_physical_nonce_owners(adm.admitted))
}
