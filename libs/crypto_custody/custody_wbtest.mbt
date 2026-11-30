// Whitebox tests verifying internal cryptographic parity and slot zeroization invariants.

///|
test "whitebox: internal HMAC-SHA256 matches RFC 4231 Case 2 vector bit-for-bit" {
  let key = bytes_to_fixed(@utf8.encode("Jefe"))
  let msg = @utf8.encode("what do ya want for nothing?")
  let mac = hmac_sha256_internal(key, msg)
  let digest = @crypto_types.Digest32::from_fixed(mac).unwrap()
  assert_eq(
    digest.to_hex(),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
}

///|
test "whitebox: slot secret bytes and import envelope are overwritten with zeros on import, rotate, revoke, and close" {
  let prov = KeyProvider::new_software("sw-wb", "signer-wb")
  let auth = ProviderImportAuthority::issue("sw-wb", "ops-import")
  let pol : KeyCustodyPolicy = {
    policy: {
      key_id: "wb-zero-key",
      suite: @crypto_types.Ed25519Pure,
      key_epoch: 1L,
      exportable: false,
      revoked: false,
      allowed_ops: [@crypto_types.Sign, @crypto_types.Verify],
    },
    purpose: NodeIdentitySign,
    key_version: 1,
    required_capability: AnyAuthorized,
    recovery_policy: RefuseAutomaticRedispatch,
    exclusive_share_epoch: false,
  }
  let raw = @utf8.encode("SUPER_SECRET_MATERIAL_DO_NOT_LEAK_32B")
  let env = KeyImportEnvelope::seal_for_import(pol, raw)
  let h1 = prov.import_key_material(auth, env)

  // Transient import envelope buffer must be zeroized immediately after import
  let mut env_acc = 0
  for b in env.raw_material {
    env_acc = env_acc | b.to_int()
  }
  assert_eq(env_acc, 0)

  // Live slot 0 holds non-zero secret
  let mut live_acc = 0
  for b in prov.slots[0].secret {
    live_acc = live_acc | b.to_int()
  }
  assert_true(live_acc != 0)

  // Rotate: old slot 0 must be zeroized and marked !live
  let h2 = prov.rotate_key(h1, b"rot-seed-1")
  let mut old_acc = 0
  for b in prov.slots[0].secret {
    old_acc = old_acc | b.to_int()
  }
  assert_eq(old_acc, 0)
  assert_false(prov.slots[0].live)

  // Revoke h2: slot 1 must be zeroized and marked revoked
  prov.revoke_key(h2)
  let mut rev_acc = 0
  for b in prov.slots[1].secret {
    rev_acc = rev_acc | b.to_int()
  }
  assert_eq(rev_acc, 0)
  assert_true(prov.slots[1].custody_policy.policy.revoked)

  // Create another key and close handle: slot 2 must be zeroized
  let pol2 : KeyCustodyPolicy = {
    ..pol,
    policy: { ..pol.policy, key_id: "wb-close-key" },
  }
  let h3 = prov.create_key(pol2, b"seed-close")
  prov.close_handle(h3)
  let mut close_acc = 0
  for b in prov.slots[2].secret {
    close_acc = close_acc | b.to_int()
  }
  assert_eq(close_acc, 0)
  assert_false(prov.slots[2].live)
}
