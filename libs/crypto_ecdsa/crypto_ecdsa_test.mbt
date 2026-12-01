///|
/// Instrumented blackbox mock of `@agentic_crypto_ecdsa.GuardedSecretVault` for 4-target blackbox tests.
priv struct BlackboxVaultMock {
  mut flags : UInt
  mut next_handle : UInt64
  slots : Map[UInt64, Bytes]
  mut alloc_count : Int
  mut free_count : Int
  mut read_count : Int
  mut wipe_count : Int
  mut derive_k_count : Int
}

///|
fn BlackboxVaultMock::new(
  flags? : UInt = @agentic_crypto_ecdsa.VAULT_REQUIRED_POLICY_FLAGS,
) -> BlackboxVaultMock {
  {
    flags,
    next_handle: 100UL,
    slots: Map([]),
    alloc_count: 0,
    free_count: 0,
    read_count: 0,
    wipe_count: 0,
    derive_k_count: 0,
  }
}

///|
fn BlackboxVaultMock::as_vault(
  self : BlackboxVaultMock,
) -> @agentic_crypto_ecdsa.GuardedSecretVault {
  {
    policy_flags: fn() { self.flags },
    alloc_secret: fn(secret_be32) {
      if secret_be32.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      let h = self.next_handle
      self.next_handle = self.next_handle + 1UL
      self.slots.set(h, secret_be32)
      self.alloc_count = self.alloc_count + 1
      Ok(h)
    },
    free_secret: fn(handle) {
      match self.slots.get(handle) {
        Some(_) => {
          self.slots.remove(handle)
          self.free_count = self.free_count + 1
          Ok(())
        }
        None => Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
    },
    read_u64_le4: fn(handle, out4) {
      if out4.length() < 4 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      match self.slots.get(handle) {
        Some(raw) =>
          match @core.U256::from_be_bytes(raw) {
            Ok(u) => {
              out4[0] = u.l0
              out4[1] = u.l1
              out4[2] = u.l2
              out4[3] = u.l3
              self.read_count = self.read_count + 1
              Ok(())
            }
            Err(e) => Err(e)
          }
        None => Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
    },
    wipe_u64_array: fn(buf) {
      for i = 0; i < buf.length(); i = i + 1 {
        buf[i] = 0UL
      }
      self.wipe_count = self.wipe_count + 1
    },
    derive_k_rfc6979: fn(secret_handle, digest32, order_be32, retry_idx) {
      let x_octets = match self.slots.get(secret_handle) {
        Some(b) => b
        None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
      let dig = match @crypto_types.Digest32::from_bytes(digest32) {
        Some(d) => d
        None => return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      let r_idx = retry_idx.reinterpret_as_int()
      let k_bytes = if order_be32 == @field.secp256k1_n().to_be_bytes() {
        let d_sec = match @field.SecretScalarSecp256k1::from_be_bytes(x_octets) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        match @agentic_crypto_ecdsa.derive_k_secp256k1(d_sec, dig, retry_idx=r_idx) {
          Ok(k) => k.to_nonzero_for_signing().to_be_bytes()
          Err(e) => return Err(e)
        }
      } else {
        let d_sec = match @field.SecretScalarP256::from_be_bytes(x_octets) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        match @agentic_crypto_ecdsa.derive_k_p256(d_sec, dig, retry_idx=r_idx) {
          Ok(k) => k.to_nonzero_for_signing().to_be_bytes()
          Err(e) => return Err(e)
        }
      }
      let kh = self.next_handle
      self.next_handle = self.next_handle + 1UL
      self.slots.set(kh, k_bytes)
      self.derive_k_count = self.derive_k_count + 1
      Ok(kh)
    },
  }
}

///|
test "public_api_ecdsa_verify_and_custody_blackbox" {
  // Exercise all blackbox test imports cleanly
  let pub_hex = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let dig_hex = "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf"
  let r_hex = "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501"
  let s_low_hex = "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57"
  let s_high_hex = "c58718c2700754aab1ec3ef09c6f27e4327f4b5251e62af2874ff72b5f8106ea"

  let ok_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    pub_hex,
    dig_hex,
    r_hex + s_low_hex,
  )
  assert_eq(ok_json, "{\"outcome\":\"Valid\",\"code\":0,\"reason\":\"Valid\"}")

  let high_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    pub_hex,
    dig_hex,
    r_hex + s_high_hex,
  )
  assert_true(high_json.contains("\"outcome\":\"InvalidSignature\""))
  assert_true(high_json.contains("\"reason\":\"HighSRejected\""))

  let bad_json = @agentic_crypto_ecdsa.verify_profile_hex_json(
    "Secp256k1Cip49",
    "00",
    dig_hex,
    r_hex + s_low_hex,
  )
  assert_true(bad_json.contains("\"outcome\":\"MalformedInputError\""))

  // Verify derive_k public entrypoints & basic field/curve/core/vocab/types roundtrip
  let priv_bytes = @core.U256::one().to_be_bytes()
  let d = @field.SecretScalarSecp256k1::from_be_bytes(priv_bytes).unwrap()
  let dig = @crypto_types.Digest32::from_bytes(@codec.hex_to_bytes(dig_hex)).unwrap()
  let k = @agentic_crypto_ecdsa.derive_k_secp256k1(d, dig).unwrap()
  let pt = @curve.scalar_mul_base_ct_secp256k1(k).to_affine().unwrap()
  assert_eq(@codec.bytes_to_hex(@field.fp_to_fn_secp256k1(pt.x()).to_be_bytes()), r_hex)

  let seed = @codec.hex_to_bytes(
    "1112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f30",
  )
  let mv = BlackboxVaultMock::new()
  let sink = @custody.MemoryJournalSink::new()
  let signer = @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink(
    @crypto_types.TargetArch::Native,
    seed,
    sink,
    vault=mv.as_vault(),
  ).unwrap()
  let handle = signer.import_secp256k1_key("bb-k1", "phys-bb-1", 1L, d).unwrap()
  assert_eq(handle.curve(), @vocab.EcdsaCurve::Secp256k1)
  assert_eq(handle.key_id(), "bb-k1")
  assert_eq(handle.key_epoch(), 1L)
  assert_eq(mv.alloc_count, 1)
  assert_eq(mv.read_count, 1)
  assert_eq(mv.wipe_count, 1)
  signer.close()
  assert_eq(mv.free_count, 1)
  assert_eq(mv.slots.length(), 0)
}

///|
/// Blackbox regression test for `SOL-02` & `SOL-03`:
/// - A volatile (`sink: None`) signer CANNOT release a signature on EITHER `secp256k1` or `P-256`
///   via `sign_transcript` OR `sign_prehashed` (even with a valid strict `GuardedSecretVault`!).
/// - A signer with missing `vault` (`None`) or weak `policy_flags` (missing `MLOCK`, `DONTFORK`,
///   `DONTDUMP`, or `GUARD_PAGES`) FAILS CLOSED on construction, import, AND sign!
test "SOL-02 & SOL-03 blackbox: volatile sink=None and weak/missing GuardedSecretVault fail closed on secp256k1 and P-256" {
  let seed = @codec.hex_to_bytes(
    "3132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f50",
  )
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(5UL).to_be_bytes(),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(11UL).to_be_bytes(),
  ).unwrap()

  // 1. SOL-02: volatile (sink: None) signer with valid strict vault MUST fail closed on every sign!
  let mv_vol = BlackboxVaultMock::new()
  let (vol_signer, vol_auth) = @agentic_crypto_ecdsa.EcdsaCustodySigner::new_with_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed,
    "vol-neg-control",
    vault=Some(mv_vol.as_vault()),
  ).unwrap()
  let h_vol_k1 = vol_signer.import_secp256k1_key_with_policy(
    "vol-k1",
    "phys-vol-k1",
    1L,
    d_k1,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_vol_p2 = vol_signer.import_p256_key_with_policy(
    "vol-p2",
    "phys-vol-p2",
    1L,
    d_p2,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_vol_k1 = vol_signer.authorize_prehashed_cap(vol_auth, h_vol_k1, "vol-k1").unwrap()
  let cap_vol_p2 = vol_signer.authorize_prehashed_cap(vol_auth, h_vol_p2, "vol-p2").unwrap()

  let tr = @codec.Transcript::new({
    protocol_id: "selune.ecdsa.v1",
    version: 1,
    suite: @crypto_types.CryptoSuite::Sha256,
    role: "custody-signer",
    message_type: "selune.ecdsa.sol02-vol-test",
  })
  tr.append_bytes("payload", b"must-not-sign-without-durable-sink")
  let dig = @codec.sha256_digest(b"sol02-volatile-prehash")

  assert_eq(
    vol_signer.sign_transcript(h_vol_k1, "Secp256k1Cip49", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    vol_signer.sign_transcript(h_vol_p2, "P256FipsCustody", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    vol_signer.sign_prehashed(h_vol_k1, "Secp256k1Cip49", dig, cap_vol_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    vol_signer.sign_prehashed(h_vol_p2, "P256FipsCustody", dig, cap_vol_p2),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(mv_vol.derive_k_count, 0)
  vol_signer.close()
  assert_eq(mv_vol.slots.length(), 0)

  // 2. SOL-03: missing vault (None) rejects key import immediately
  let no_vault_signer = @agentic_crypto_ecdsa.EcdsaCustodySigner::new(
    @crypto_types.TargetArch::Native,
    seed,
  ).unwrap()
  assert_eq(
    no_vault_signer.import_secp256k1_key("nv-k1", "phys-nv-k1", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    no_vault_signer.import_p256_key("nv-p2", "phys-nv-p2", 1L, d_p2),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // 3. SOL-03: missing ANY single required flag (MLOCK, DONTFORK, DONTDUMP, GUARD_PAGES) fails closed!
  let weak_flags : Array[UInt] = [
    0U,
    @agentic_crypto_ecdsa.VAULT_REQUIRED_POLICY_FLAGS ^ @agentic_crypto_ecdsa.VAULT_FLAG_MLOCK,
    @agentic_crypto_ecdsa.VAULT_REQUIRED_POLICY_FLAGS ^ @agentic_crypto_ecdsa.VAULT_FLAG_DONTFORK,
    @agentic_crypto_ecdsa.VAULT_REQUIRED_POLICY_FLAGS ^ @agentic_crypto_ecdsa.VAULT_FLAG_DONTDUMP,
    @agentic_crypto_ecdsa.VAULT_REQUIRED_POLICY_FLAGS ^ @agentic_crypto_ecdsa.VAULT_FLAG_GUARD_PAGES,
  ]
  for wf in weak_flags {
    let weak_mv = BlackboxVaultMock::new(flags=wf)
    assert_false(weak_mv.as_vault().has_strict_policy())
    assert_true(
      @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink(
        @crypto_types.TargetArch::Native,
        seed,
        @custody.MemoryJournalSink::new(),
        vault=weak_mv.as_vault(),
      )
        is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
    // Volatile constructor + weak vault also fails closed on import
    let vs = @agentic_crypto_ecdsa.EcdsaCustodySigner::new(
      @crypto_types.TargetArch::Native,
      seed,
      vault=Some(weak_mv.as_vault()),
    ).unwrap()
    assert_eq(
      vs.import_secp256k1_key("w-k1", "phys-w-k1", 1L, d_k1),
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
    assert_eq(weak_mv.alloc_count, 0)
  }

  // 4. Dynamic policy drop AFTER import (e.g. forked child loses DONTFORK or MLOCK) fails closed on sign!
  let dyn_mv = BlackboxVaultMock::new()
  let dyn_sink = @custody.MemoryJournalSink::new()
  let dyn_signer = @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink(
    @crypto_types.TargetArch::Native,
    seed,
    dyn_sink,
    vault=dyn_mv.as_vault(),
  ).unwrap()
  let h_dyn = dyn_signer.import_secp256k1_key("dyn-k1", "phys-dyn-k1", 1L, d_k1).unwrap()
  dyn_mv.flags = @agentic_crypto_ecdsa.VAULT_REQUIRED_POLICY_FLAGS ^
    @agentic_crypto_ecdsa.VAULT_FLAG_DONTFORK
  assert_eq(
    dyn_signer.sign_transcript(h_dyn, "Secp256k1Cip49", tr),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(dyn_mv.derive_k_count, 0)
  assert_eq(dyn_signer.journal_entry_count(), 0)
  dyn_signer.close()
  assert_eq(dyn_mv.slots.length(), 0)
}

///|
/// Blackbox regression test for `CR-02` / `CR-07` / `D1-F1` / `MED-01` / `D1-F3`:
/// - External callers have NO `PrehashedSignCap::issue` and NO `PrehashAuthority` constructor.
/// - Standard `import_*_key` keys (`allow_prehashed = false`) CANNOT be granted a `PrehashedSignCap`
///   (`ForbiddenCapability`) even when presenting a valid `PrehashAuthority`.
/// - Only an explicit `PrehashAuthority` + `EcdsaKeyImportPolicy::with_prehashed()` key can mint
///   a physically-bound `PrehashedSignCap`.
/// - Caps from stale epochs, revoked keys, wrong keys, or a different signer lineage fail closed.
/// - Compile-time target posture (`current_target_capability`) enforces signing on Native ONLY.
test "CR-02 & CR-07 blackbox: PrehashAuthority + per-key opt-in policy + stale/revoked/wrong-key/lineage cap enforcement" {
  let seed_a = @codec.hex_to_bytes(
    "2122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f40",
  )
  let seed_b = @codec.hex_to_bytes(
    "a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0",
  )
  let d1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(5UL).to_be_bytes(),
  ).unwrap()
  let d2 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(7UL).to_be_bytes(),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(11UL).to_be_bytes(),
  ).unwrap()

  let mv_a = BlackboxVaultMock::new()
  let mv_b = BlackboxVaultMock::new()

  // Blank authority_id rejected
  assert_true(
    @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed_a,
      @custody.MemoryJournalSink::new(),
      "   \t",
      vault=mv_a.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let (signer_a, auth_a) = @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed_a,
    @custody.MemoryJournalSink::new(),
    "custody-hsm-policy-a",
    vault=mv_a.as_vault(),
  ).unwrap()
  assert_eq(auth_a.authority_id(), "custody-hsm-policy-a")
  let (signer_b, auth_b) = @agentic_crypto_ecdsa.EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed_b,
    @custody.MemoryJournalSink::new(),
    "custody-hsm-policy-b",
    vault=mv_b.as_vault(),
  ).unwrap()

  // 1. Standard import_secp256k1_key / import_p256_key (allow_prehashed=false) MUST fail closed with ForbiddenCapability!
  let h_std_k1 = signer_a.import_secp256k1_key("std-k1", "phys-std-k1", 1L, d1).unwrap()
  let h_std_p2 = signer_a.import_p256_key("std-p2", "phys-std-p2", 1L, d_p2).unwrap()
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_std_k1, "should-fail-std-k1")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_std_p2, "should-fail-std-p2")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // 2. Explicit opt-in key + matching PrehashAuthority succeeds; cross-signer PrehashAuthority fails!
  let h_opt_k1 = signer_a.import_secp256k1_key_with_policy(
    "opt-k1",
    "phys-opt-k1",
    1L,
    d1,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_opt_k1_other = signer_a.import_secp256k1_key_with_policy(
    "opt-k1-other",
    "phys-opt-k1-other",
    1L,
    d2,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_opt_b = signer_b.import_secp256k1_key_with_policy(
    "opt-k1",
    "phys-opt-k1",
    1L,
    d1,
    @agentic_crypto_ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()

  assert_true(
    signer_a.authorize_prehashed_cap(auth_b, h_opt_k1, "cross-lineage")
      is Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, " \n ")
      is Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  let cap_a = signer_a.authorize_prehashed_cap(auth_a, h_opt_k1, "cip49-utxo").unwrap()
  let cap_b = signer_b.authorize_prehashed_cap(auth_b, h_opt_b, "cip49-utxo").unwrap()
  let dig1 = @codec.sha256_digest(b"cr07-blackbox-msg-1")
  let dig2 = @codec.sha256_digest(b"cr07-blackbox-msg-2")

  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_other, "Secp256k1Cip49", dig1, cap_a),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_b),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )

  // Valid cap obeys compile-time target posture AND exercises guarded vault on native
  if @agentic_crypto_ecdsa.current_target_capability().sign_supported {
    let wipes_before = mv_a.wipe_count
    let frees_before = mv_a.free_count
    let sig_out = signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_a).unwrap()
    assert_eq(sig_out.retry_idx, 0)
    assert_eq(mv_a.derive_k_count, 1)
    assert_eq(mv_a.wipe_count, wipes_before + 2)
    assert_eq(mv_a.free_count, frees_before + 1)
  } else {
    assert_eq(
      signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig1, cap_a),
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
    )
  }

  // 3. Rotate key to epoch 2 (standard policy): old epoch-1 handle freed in vault & rejected!
  let frees_before_rot = mv_a.free_count
  let h_opt_k1_e2 = signer_a.import_secp256k1_key("opt-k1", "phys-opt-k1", 2L, d2).unwrap()
  assert_eq(mv_a.free_count, frees_before_rot + 1)
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1, "Secp256k1Cip49", dig2, cap_a),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_e2, "Secp256k1Cip49", dig2, cap_a),
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_e2, "after-downgrade-to-standard")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer_a.stored_public_key(h_opt_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )

  // 4. Revoke key: frees guarded vault slot AND blocks sign/authorize/stored_public_key!
  let cap_other = signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_other, "before-revoke").unwrap()
  let frees_before_rev = mv_a.free_count
  assert_eq(signer_a.revoke_key(h_opt_k1_other), Ok(()))
  assert_eq(mv_a.free_count, frees_before_rev + 1)
  assert_eq(
    signer_a.sign_prehashed(h_opt_k1_other, "Secp256k1Cip49", dig2, cap_other),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_true(
    signer_a.authorize_prehashed_cap(auth_a, h_opt_k1_other, "after-revoke")
      is Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    signer_a.stored_public_key(h_opt_k1_other),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  signer_a.close()
  signer_b.close()
  assert_eq(mv_a.slots.length(), 0)
  assert_eq(mv_b.slots.length(), 0)
}
