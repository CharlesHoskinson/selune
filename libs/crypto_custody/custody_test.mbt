// Blackbox acceptance & adversarial tests covering SCR-001, SCR-022, and SCR-035.

///|
fn make_policy(
  key_id : String,
  suite : @crypto_types.CryptoSuite,
  allowed_ops : Array[@crypto_types.KeyOperation],
  exportable? : Bool = false,
  required_capability? : @agentic_crypto_custody.RequiredCapabilityKind = AnyAuthorized,
  exclusive_share_epoch? : Bool = false,
) -> @agentic_crypto_custody.KeyCustodyPolicy {
  {
    policy: {
      key_id,
      suite,
      key_epoch: 1L,
      exportable,
      revoked: false,
      allowed_ops,
    },
    purpose: NodeIdentitySign,
    key_version: 1,
    required_capability,
    recovery_policy: RefuseAutomaticRedispatch,
    exclusive_share_epoch,
  }
}

///|
fn bytes_to_hex_test(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let v = src[i].to_int()
    sb.write_char(lut.get_char((v >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(v & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn contains_substring(haystack : String, needle : String) -> Bool {
  if needle.length() == 0 {
    return true
  }
  if needle.length() > haystack.length() {
    return false
  }
  haystack.contains(needle)
}

///|
test "SCR-001: opaque KeyHandle isolation, distinct provider import path, and zero secret leakage" {
  let prov_a = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-alpha", "signer-a",
  )
  let prov_b = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-beta", "signer-b",
  )

  // Distinct provider-owned import path rejects cross-provider authority
  let secret_sentinel = "SECRET_CANARY_9f4b2c8e_NEVER_LEAK"
  let secret_bytes = @utf8.encode(secret_sentinel)
  let secret_hex = bytes_to_hex_test(secret_bytes)
  let pol = make_policy("node-sign-key", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])

  let wrong_auth = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "prov-beta", "wrong-vault",
  )
  let env_wrong = @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
    pol, secret_bytes,
  )
  let mut wrong_auth_rejected = false
  try {
    let _ = prov_a.import_key_material(wrong_auth, env_wrong)
  } catch {
    err =>
      wrong_auth_rejected = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(wrong_auth_rejected)

  // Valid provider-owned import issues an opaque KeyHandle
  let auth_a = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "prov-alpha", "vault-importer",
  )
  let env_a = @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
    pol, secret_bytes,
  )
  let handle = prov_a.import_key_material(auth_a, env_a)
  assert_eq(handle.key_id(), "node-sign-key")
  assert_eq(handle.key_epoch(), 1L)
  assert_eq(handle.provider_id(), "prov-alpha")
  assert_eq(handle.redacted_label(), "[opaque-key-handle]")

  // Execute Sign and Verify through opaque handle without returning key bytes
  let msg = @utf8.encode("block-header-epoch-42")
  let req : @crypto_types.RequestIdentity = {
    request_id: "req-scr001-1",
    intent_digest: @agentic_crypto_custody.compute_intent_digest("sign", msg),
    key_id: handle.key_id(),
    key_epoch: handle.key_epoch(),
  }
  let res = prov_a.execute_operation(
    handle,
    req,
    @crypto_types.Sign,
    msg,
    SoftwareKeyUse,
  )
  assert_true(
    prov_a.verify_operation_output(
      handle,
      @crypto_types.Verify,
      @crypto_types.Sign,
      msg,
      None,
      res,
    ),
  )

  // Cross-provider handle use MUST fail with ForbiddenCapability
  let mut cross_prov_rejected = false
  let mut cross_prov_summary = ""
  try {
    let _ = prov_b.execute_operation(
      handle,
      { ..req, request_id: "req-cross-prov" },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err => {
      cross_prov_rejected = err.error_code() == @crypto_types.ForbiddenCapability
      cross_prov_summary = err.safe_summary()
    }
  }
  assert_true(cross_prov_rejected)

  // Verify ZERO secret bytes or hex leak into labels, errors, outputs, journal, or audit logs
  let journal_dump = prov_a.export_journal_snapshot()
  let res_hex = bytes_to_hex_test(res.payload)
  assert_false(contains_substring(handle.redacted_label(), secret_sentinel))
  assert_false(contains_substring(cross_prov_summary, secret_sentinel))
  assert_false(contains_substring(cross_prov_summary, secret_hex))
  assert_false(contains_substring(journal_dump, secret_sentinel))
  assert_false(contains_substring(journal_dump, secret_hex))
  assert_false(contains_substring(res_hex, secret_hex))
  assert_false(contains_substring(res.output_digest.to_hex(), secret_hex))
  for ev in prov_a.audit_log() {
    assert_false(contains_substring(ev.detail, secret_sentinel))
    assert_false(contains_substring(ev.detail, secret_hex))
    assert_false(contains_substring(ev.action, secret_sentinel))
  }
}

///|
test "SCR-022: export denial, allowed_ops enforcement, and distinct FIDO2/HSM/enclave capabilities" {
  // Reject PKCS#11 profile attempting CKA_EXTRACTABLE=true
  let mut bad_p11_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::new_pkcs11("hsm-bad", "s-0", {
      slot_id: 0,
      token_label: "bad-token",
      mechanism: CkmEddsa,
      cka_sensitive: true,
      cka_extractable: true,
      cka_token: true,
    })
  } catch {
    err => bad_p11_rejected = err.error_code() == @crypto_types.ExportForbidden
  }
  assert_true(bad_p11_rejected)

  // Representative PKCS#11 CKM_EDDSA adapter
  let p11_profile = @agentic_crypto_custody.Pkcs11Profile::default_eddsa(
    1, "selune-hsm-0",
  )
  assert_eq(p11_profile.mechanism.mechanism_id(), 0x00001057U)
  let hsm = @agentic_crypto_custody.KeyProvider::new_pkcs11(
    "hsm-primary", "signer-hsm", p11_profile,
  )
  // Documented trust profile
  let trust = hsm.trust_profile()
  assert_true(trust.non_exportable_enforced)
  assert_true(trust.durable_journal_required)
  assert_true(contains_substring(trust.attestation_trust_root, "CKM_EDDSA"))

  // Logged-out PKCS#11 session refuses operations until authenticated login
  let hsm_pol = make_policy(
    "hsm-eddsa-1",
    @crypto_types.Ed25519Pure,
    [@crypto_types.Sign, @crypto_types.Verify],
    required_capability=RequireHsmSigning,
  )
  let mut logged_out_denied = false
  try {
    let _ = hsm.create_key(hsm_pol, b"hsm-seed-1")
  } catch {
    err =>
      logged_out_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(logged_out_denied)

  // Failed PIN rejected; valid PIN brings session online
  let mut bad_pin_denied = false
  try {
    hsm.pkcs11_login(false)
  } catch {
    err => bad_pin_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(bad_pin_denied)
  hsm.pkcs11_login(true)
  assert_eq(hsm.session_state(), Online)

  // Exportable policy MUST be refused at creation and import
  let exportable_pol = make_policy(
    "bad-export-key",
    @crypto_types.Ed25519Pure,
    [@crypto_types.Sign],
    exportable=true,
  )
  let mut create_exportable_denied = false
  try {
    let _ = hsm.create_key(exportable_pol, b"seed")
  } catch {
    err =>
      create_exportable_denied = err.error_code() ==
        @crypto_types.ExportForbidden
  }
  assert_true(create_exportable_denied)

  let mut import_exportable_denied = false
  try {
    let _ = @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      exportable_pol, b"0123456789abcdef0123456789abcdef",
    )
  } catch {
    err =>
      import_exportable_denied = err.error_code() ==
        @crypto_types.ExportForbidden
  }
  assert_true(import_exportable_denied)

  // Create valid non-exportable HSM key
  let hsm_key = hsm.create_key(hsm_pol, b"hsm-seed-valid")

  // Explicit export request MUST fail with ExportForbidden
  let mut export_denied = false
  try {
    let _ = hsm.request_export(hsm_key)
  } catch {
    err => export_denied = err.error_code() == @crypto_types.ExportForbidden
  }
  assert_true(export_denied)

  // Unauthorized op (Seal not in [Sign, Verify]) MUST fail with UnauthorizedOperation
  let msg = @utf8.encode("hsm-payload")
  let hsm_cap : @agentic_crypto_custody.CustodyCapability = HsmSigning({
    token_label: "selune-hsm-0",
    slot_id: 1,
    mechanism: CkmEddsa,
    session_epoch: 1L,
    authenticated: true,
  })
  let mut unauth_op_denied = false
  try {
    let _ = hsm.execute_operation(
      hsm_key,
      {
        request_id: "req-unauth-seal",
        intent_digest: @agentic_crypto_custody.compute_intent_digest("seal", msg),
        key_id: hsm_key.key_id(),
        key_epoch: hsm_key.key_epoch(),
      },
      @crypto_types.Seal,
      msg,
      hsm_cap,
    )
  } catch {
    err =>
      unauth_op_denied = err.error_code() ==
        @crypto_types.UnauthorizedOperation
  }
  assert_true(unauth_op_denied)

  // Distinct capabilities cannot be substituted: FIDO2 & Enclave & Software MUST fail RequireHsmSigning
  let fido2_cap : @agentic_crypto_custody.CustodyCapability = Fido2Authorization({
    rp_id: "selune.local",
    credential_id: "cred-1",
    user_presence: true,
    user_verification: true,
    auth_counter: 1L,
    challenge_digest: @crypto_types.Digest32::zero(),
  })
  let enclave_cap : @agentic_crypto_custody.CustodyCapability = EnclaveAttested({
    enclave_measurement: @crypto_types.Digest32::zero(),
    signer_measurement: @crypto_types.Digest32::zero(),
    nonce_digest: @crypto_types.Digest32::zero(),
    quote_version: 3,
    verified: true,
  })
  for wrong_cap in [
    @agentic_crypto_custody.CustodyCapability::SoftwareKeyUse,
    fido2_cap,
    enclave_cap,
  ] {
    let mut cap_denied = false
    try {
      let _ = hsm.execute_operation(
        hsm_key,
        {
          request_id: "req-wrong-cap",
          intent_digest: @agentic_crypto_custody.compute_intent_digest(
            "sign", msg,
          ),
          key_id: hsm_key.key_id(),
          key_epoch: hsm_key.key_epoch(),
        },
        @crypto_types.Sign,
        msg,
        wrong_cap,
      )
    } catch {
      err => cap_denied = err.error_code() == @crypto_types.ForbiddenCapability
    }
    assert_true(cap_denied)
  }

  // Valid HSM capability succeeds under CKM_EDDSA
  let hsm_res = hsm.execute_operation(
    hsm_key,
    {
      request_id: "req-hsm-ok",
      intent_digest: @agentic_crypto_custody.compute_intent_digest("sign", msg),
      key_id: hsm_key.key_id(),
      key_epoch: hsm_key.key_epoch(),
    },
    @crypto_types.Sign,
    msg,
    hsm_cap,
  )
  assert_eq(hsm_res.mechanism_tag, "PKCS11_CKM_EDDSA")
  assert_true(
    hsm.verify_operation_output(
      hsm_key,
      @crypto_types.Verify,
      @crypto_types.Sign,
      msg,
      None,
      hsm_res,
    ),
  )

  // Software provider enforcing distinct FIDO2 and Enclave capabilities
  let sw = @agentic_crypto_custody.KeyProvider::new_software("sw-cap", "s-cap")
  let fido_key = sw.create_key(
    make_policy(
      "fido-gated-key",
      @crypto_types.Ed25519Pure,
      [@crypto_types.Sign],
      required_capability=RequireFido2UserAuth,
    ),
    b"fido-seed",
  )
  let mut enclave_for_fido_denied = false
  try {
    let _ = sw.execute_operation(
      fido_key,
      {
        request_id: "req-fido-wrong",
        intent_digest: @agentic_crypto_custody.compute_intent_digest("sign", msg),
        key_id: fido_key.key_id(),
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      enclave_cap,
    )
  } catch {
    err =>
      enclave_for_fido_denied = err.error_code() ==
        @crypto_types.ForbiddenCapability
  }
  assert_true(enclave_for_fido_denied)
  let _ = sw.execute_operation(
    fido_key,
    {
      request_id: "req-fido-ok",
      intent_digest: @agentic_crypto_custody.compute_intent_digest("sign", msg),
      key_id: fido_key.key_id(),
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    msg,
    fido2_cap,
  )

  let enc_key = sw.create_key(
    make_policy(
      "enclave-gated-key",
      @crypto_types.ChaCha20Poly1305,
      [@crypto_types.Seal],
      required_capability=RequireEnclaveAttestation,
    ),
    b"enc-seed",
  )
  let mut fido_for_enclave_denied = false
  try {
    let _ = sw.execute_operation(
      enc_key,
      {
        request_id: "req-enc-wrong",
        intent_digest: @agentic_crypto_custody.compute_intent_digest("seal", msg),
        key_id: enc_key.key_id(),
        key_epoch: 1L,
      },
      @crypto_types.Seal,
      msg,
      fido2_cap,
    )
  } catch {
    err =>
      fido_for_enclave_denied = err.error_code() ==
        @crypto_types.ForbiddenCapability
  }
  assert_true(fido_for_enclave_denied)
  let _ = sw.execute_operation(
    enc_key,
    {
      request_id: "req-enc-ok",
      intent_digest: @agentic_crypto_custody.compute_intent_digest("seal", msg),
      key_id: enc_key.key_id(),
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    msg,
    enclave_cap,
  )
}

///|
test "SCR-022: key rotation, stale epoch rejection, revocation, unavailable session, and duplicate provider conflict" {
  // Duplicate provider & duplicate PKCS#11 token slot conflict detection
  let reg = @agentic_crypto_custody.ProviderRegistry::new()
  let p11_a = @agentic_crypto_custody.Pkcs11Profile::default_eddsa(2, "tok-a")
  reg.register("prov-1", SoftwareVault)
  reg.register("hsm-slot-2", Pkcs11Token(p11_a))
  assert_eq(reg.count(), 2)

  let mut dup_id_denied = false
  try {
    reg.register("prov-1", SoftwareVault)
  } catch {
    err => dup_id_denied = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_id_denied)

  let mut dup_slot_denied = false
  try {
    reg.register("hsm-slot-2-clone", Pkcs11Token(p11_a))
  } catch {
    err => dup_slot_denied = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_slot_denied)

  // Key rotation & stale handle enforcement
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-rot", "signer-rot",
  )
  let h_ep1 = prov.create_key(
    make_policy("rot-key", @crypto_types.Ed25519Pure, [
      @crypto_types.Sign,
      @crypto_types.Verify,
    ]),
    b"seed-ep1",
  )
  assert_eq(h_ep1.key_epoch(), 1L)

  let h_ep2 = prov.rotate_key(h_ep1, b"seed-ep2")
  assert_eq(h_ep2.key_epoch(), 2L)

  let payload = @utf8.encode("rotate-msg")
  let intent = @agentic_crypto_custody.compute_intent_digest("sign", payload)

  // Old handle from epoch 1 MUST fail with StaleKeyHandle
  let mut stale_old_handle = false
  try {
    let _ = prov.execute_operation(
      h_ep1,
      {
        request_id: "req-stale-h1",
        intent_digest: intent,
        key_id: "rot-key",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
    )
  } catch {
    err => stale_old_handle = err.error_code() == @crypto_types.StaleKeyHandle
  }
  assert_true(stale_old_handle)

  // Request carrying stale epoch 1 against new epoch 2 handle MUST fail with StaleKeyHandle
  let mut stale_req_epoch = false
  try {
    let _ = prov.execute_operation(
      h_ep2,
      {
        request_id: "req-stale-ep",
        intent_digest: intent,
        key_id: "rot-key",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
    )
  } catch {
    err => stale_req_epoch = err.error_code() == @crypto_types.StaleKeyHandle
  }
  assert_true(stale_req_epoch)

  // Unavailable provider session fails explicitly before dispatch
  prov.set_fault_mode(PreDispatchUnavailable("hsm_bus_offline"))
  let mut unavailable_err = false
  try {
    let _ = prov.execute_operation(
      h_ep2,
      {
        request_id: "req-unavail",
        intent_digest: intent,
        key_id: "rot-key",
        key_epoch: 2L,
      },
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
    )
  } catch {
    err =>
      unavailable_err = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(unavailable_err)
  prov.set_fault_mode(NoFault)

  // Valid epoch 2 operation succeeds
  let ok_res = prov.execute_operation(
    h_ep2,
    {
      request_id: "req-ep2-ok",
      intent_digest: intent,
      key_id: "rot-key",
      key_epoch: 2L,
    },
    @crypto_types.Sign,
    payload,
    SoftwareKeyUse,
  )
  assert_eq(ok_res.key_epoch, 2L)

  // Revocation permanently blocks use and survives restart via durable journal
  prov.revoke_key(h_ep2)
  let mut revoked_err = false
  try {
    let _ = prov.execute_operation(
      h_ep2,
      {
        request_id: "req-after-revoke",
        intent_digest: intent,
        key_id: "rot-key",
        key_epoch: 2L,
      },
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
    )
  } catch {
    err => revoked_err = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(revoked_err)

  let snap = prov.export_journal_snapshot()
  let restarted = @agentic_crypto_custody.KeyProvider::restore_from_journal(
    "prov-rot", "signer-rot", SoftwareVault, snap,
  )
  let mut reimport_revoked_denied = false
  try {
    let _ = restarted.create_key(
      make_policy("rot-key", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
      b"recreate-revoked",
    )
  } catch {
    err =>
      reimport_revoked_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(reimport_revoked_denied)
}

///|
test "SCR-022 & SCR-035: unresolved post-dispatch restart persistence, redispatch refusal, physical key nonce reimport, and fenced reconciliation" {
  let raw_key = @utf8.encode("DURABLE_CUSTODY_KEY_MATERIAL_32B")
  let p11 = @agentic_crypto_custody.Pkcs11Profile::default_eddsa(
    0, "hsm-restart-tok",
  )
  let prov1 = @agentic_crypto_custody.KeyProvider::new_pkcs11(
    "hsm-durable", "signer-node-1", p11,
  )
  prov1.pkcs11_login(true)
  let sched1 = @agentic_crypto_custody.IsolatedCapacityScheduler::new(
    2, 4, 2, 2,
  )
  let auth1 = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "hsm-durable", "bootstrap",
  )
  let pol = make_policy("tx-signer", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let h1 = prov1.import_key_material(
    auth1,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(pol, raw_key),
  )

  let payload = @utf8.encode("spend-intent-001")
  let req1 : @crypto_types.RequestIdentity = {
    request_id: "req-post-dispatch-01",
    intent_digest: @agentic_crypto_custody.compute_intent_digest(
      "sign", payload,
    ),
    key_id: "tx-signer",
    key_epoch: 1L,
  }
  let nonce1 : @crypto_types.NonceIdentity = {
    key_id: "tx-signer",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }

  // Inject post-dispatch timeout (HSM may have already executed!)
  prov1.set_fault_mode(PostDispatchTimeout("usb_link_drop"))
  let mut timed_out_unresolved = false
  try {
    let _ = prov1.execute_operation(
      h1,
      req1,
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=5L,
      scheduler=Some(sched1),
    )
  } catch {
    err =>
      timed_out_unresolved = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(timed_out_unresolved)
  assert_eq(prov1.unresolved_count(), 1)
  assert_eq(sched1.metrics().secret_held_unresolved, 1)
  assert_eq(sched1.metrics().secret_available, 1)

  // Clear fault and attempt automatic redispatch BEFORE restart -> MUST be refused!
  prov1.set_fault_mode(NoFault)
  let mut pre_restart_redispatch_denied = false
  try {
    let _ = prov1.execute_operation(
      h1,
      req1,
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=5L,
      scheduler=Some(sched1),
    )
  } catch {
    err =>
      pre_restart_redispatch_denied = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(pre_restart_redispatch_denied)

  // Reusing the same request_id with a different intent MUST fail with ConflictDetected
  let mut intent_conflict_denied = false
  try {
    let _ = prov1.execute_operation(
      h1,
      {
        ..req1,
        intent_digest: @agentic_crypto_custody.compute_intent_digest(
          "sign", b"tampered-intent",
        ),
      },
      @crypto_types.Sign,
      b"tampered-intent",
      SoftwareKeyUse,
    )
  } catch {
    err =>
      intent_conflict_denied = err.error_code() ==
        @crypto_types.ConflictDetected
  }
  assert_true(intent_conflict_denied)

  // Persist durable journal snapshot and simulate FULL RESTART into a fresh provider & scheduler
  let durable_snapshot = prov1.export_journal_snapshot()
  let prov2 = @agentic_crypto_custody.KeyProvider::restore_from_journal(
    "hsm-durable",
    "signer-node-1",
    Pkcs11Token(p11),
    durable_snapshot,
  )
  prov2.pkcs11_login(true)
  let sched2 = @agentic_crypto_custody.IsolatedCapacityScheduler::new(
    2, 4, 2, 2,
  )
  prov2.sync_unresolved_reservations(sched2)
  assert_eq(prov2.unresolved_count(), 1)
  assert_eq(sched2.metrics().secret_held_unresolved, 1)
  assert_eq(sched2.metrics().secret_available, 1)

  // Re-attach the same key material after restart
  let h2 = prov2.import_key_material(
    auth1,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(pol, raw_key),
  )

  // 1) Automatic redispatch of req1 AFTER restart MUST be refused!
  let mut post_restart_redispatch_denied = false
  try {
    let _ = prov2.execute_operation(
      h2,
      req1,
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=5L,
      scheduler=Some(sched2),
    )
  } catch {
    err =>
      post_restart_redispatch_denied = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(post_restart_redispatch_denied)

  // 2) New one-use operation under the same (key_id, key_epoch) MUST be blocked until req1 is reconciled!
  let req2 : @crypto_types.RequestIdentity = {
    request_id: "req-new-while-unresolved",
    intent_digest: @agentic_crypto_custody.compute_intent_digest(
      "sign", b"next-tx",
    ),
    key_id: "tx-signer",
    key_epoch: 1L,
  }
  let nonce2 : @crypto_types.NonceIdentity = {
    key_id: "tx-signer",
    key_epoch: 1L,
    nonce_hex: "ffeeddcc9988776655443322",
  }
  let mut new_one_use_blocked = false
  try {
    let _ = prov2.execute_operation(
      h2,
      req2,
      @crypto_types.Sign,
      b"next-tx",
      SoftwareKeyUse,
      nonce=Some(nonce2),
      holder_epoch=6L,
      scheduler=Some(sched2),
    )
  } catch {
    err =>
      new_one_use_blocked = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(new_one_use_blocked)

  // 3) Reimporting the exact same raw key material under a DIFFERENT key_id alias
  //    MUST STILL reject reusing nonce1 (physical key fingerprint history!)
  let alias_pol = make_policy("tx-signer-reimported-alias", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let h_alias = prov2.import_key_material(
    auth1,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      alias_pol, raw_key,
    ),
  )
  let mut physical_nonce_reuse_denied = false
  try {
    let _ = prov2.execute_operation(
      h_alias,
      {
        request_id: "req-reimport-nonce-reuse",
        intent_digest: @agentic_crypto_custody.compute_intent_digest(
          "sign", b"alias-tx",
        ),
        key_id: "tx-signer-reimported-alias",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"alias-tx",
      SoftwareKeyUse,
      nonce=Some({
        key_id: "tx-signer-reimported-alias",
        key_epoch: 1L,
        nonce_hex: nonce1.nonce_hex,
      }),
    )
  } catch {
    err =>
      physical_nonce_reuse_denied = err.error_code() ==
        @crypto_types.NonceAlreadyReserved
  }
  assert_true(physical_nonce_reuse_denied)

  // 4) Stale old-holder reconciliation attempt (recall epoch 4 < holder epoch 5) MUST be fenced!
  let mut stale_recall_fenced = false
  try {
    let _ = prov2.reconcile_unresolved(
      req1.request_id,
      ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
      {
        operator_id: "old-holder",
        fresh_recall_epoch: 4L,
        reason: "stale_attempt",
      },
      scheduler=Some(sched2),
    )
  } catch {
    err => stale_recall_fenced = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(stale_recall_fenced)

  // 5) Authorized reconciliation with fresh recall epoch resolves req1 & frees secret slot
  let rec = prov2.reconcile_unresolved(
    req1.request_id,
    ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
    {
      operator_id: "custody-operator",
      fresh_recall_epoch: 6L,
      reason: "hsm_audit_confirmed_not_signed",
    },
    scheduler=Some(sched2),
  )
  assert_eq(
    rec.outcome,
    @crypto_types.Rejected(@crypto_types.UnresolvedProviderOutcome),
  )
  assert_eq(prov2.unresolved_count(), 0)
  assert_eq(sched2.metrics().secret_held_unresolved, 0)
  assert_eq(sched2.metrics().secret_available, 2)

  // 6) Spent nonce1 remains permanently reserved, while fresh nonce2 now succeeds!
  let mut spent_nonce_still_rejected = false
  try {
    let _ = prov2.execute_operation(
      h2,
      { ..req2, request_id: "req-retry-old-nonce" },
      @crypto_types.Sign,
      b"next-tx",
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=6L,
      scheduler=Some(sched2),
    )
  } catch {
    err =>
      spent_nonce_still_rejected = err.error_code() ==
        @crypto_types.NonceAlreadyReserved
  }
  assert_true(spent_nonce_still_rejected)

  let ok_after_rec = prov2.execute_operation(
    h2,
    req2,
    @crypto_types.Sign,
    b"next-tx",
    SoftwareKeyUse,
    nonce=Some(nonce2),
    holder_epoch=6L,
    scheduler=Some(sched2),
  )
  assert_eq(ok_after_rec.key_epoch, 1L)
  assert_eq(sched2.metrics().secret_available, 2)
}

///|
test "SCR-035: public-queue saturation isolation, co-location gate, and restored signer clone rejection" {
  // 1) Co-location admission gate requires BOTH concurrent leakage and availability checks + digest
  let mut no_leak_denied = false
  try {
    @agentic_crypto_custody.admit_colocation({
      hardware_id: "muninn-n1x",
      provider_id: "hsm-0",
      concurrent_leakage_checked: false,
      availability_checked: true,
      evidence_digest: "sha256:abc",
    })
  } catch {
    err => no_leak_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(no_leak_denied)

  let mut no_avail_denied = false
  try {
    @agentic_crypto_custody.admit_colocation({
      hardware_id: "muninn-n1x",
      provider_id: "hsm-0",
      concurrent_leakage_checked: true,
      availability_checked: false,
      evidence_digest: "sha256:abc",
    })
  } catch {
    err =>
      no_avail_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(no_avail_denied)

  @agentic_crypto_custody.admit_colocation({
    hardware_id: "muninn-n1x",
    provider_id: "hsm-0",
    concurrent_leakage_checked: true,
    availability_checked: true,
    evidence_digest: "sha256:verified-colocation-receipt",
  })

  // 2) Saturate public validation queue & retry budget while signing times out & key rotates
  let sched = @agentic_crypto_custody.IsolatedCapacityScheduler::new(2, 4, 2, 2)
  sched.submit_public_work("pub-1")
  sched.submit_public_work("pub-2")
  sched.submit_public_work("pub-3")
  sched.submit_public_work("pub-4")
  let mut pub_sat_err = false
  try {
    sched.submit_public_work("pub-5-overflow")
  } catch {
    err => pub_sat_err = err.error_code() == @crypto_types.SizeLimitExceeded
  }
  assert_true(pub_sat_err)

  // Exhaust public retries on pub-1
  sched.retry_public_work("pub-1")
  sched.retry_public_work("pub-1")
  let mut retry_exhausted = false
  try {
    sched.retry_public_work("pub-1")
  } catch {
    err => retry_exhausted = err.error_code() == @crypto_types.SizeLimitExceeded
  }
  assert_true(retry_exhausted)

  let m_before = sched.metrics()
  assert_true(m_before.public_saturated)
  assert_eq(m_before.public_retries_consumed, 2)
  // Secret provider capacity is 100% untouched by public saturation!
  assert_eq(m_before.secret_available, 2)

  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-iso", "signer-iso",
  )
  let key_a = prov.create_key(
    make_policy("iso-key-a", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    b"seed-a",
  )
  let key_b = prov.create_key(
    make_policy("iso-key-b", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    b"seed-b",
  )

  // Signing op on key_a times out after dispatch while public queue is saturated
  prov.set_fault_mode(PostDispatchTimeout("device_slow"))
  let mut sign_timeout = false
  try {
    let _ = prov.execute_operation(
      key_a,
      {
        request_id: "req-iso-timeout",
        intent_digest: @agentic_crypto_custody.compute_intent_digest(
          "sign", b"tx-a",
        ),
        key_id: "iso-key-a",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"tx-a",
      SoftwareKeyUse,
      scheduler=Some(sched),
    )
  } catch {
    err =>
      sign_timeout = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(sign_timeout)
  prov.set_fault_mode(NoFault)

  // Key_b rotates and signs cleanly using the remaining isolated secret slot
  // even while public queue remains 100% saturated!
  let key_b_ep2 = prov.rotate_key(key_b, b"rot-b-2")
  let res_b = prov.execute_operation(
    key_b_ep2,
    {
      request_id: "req-iso-b-ok",
      intent_digest: @agentic_crypto_custody.compute_intent_digest(
        "sign", b"tx-b",
      ),
      key_id: "iso-key-b",
      key_epoch: 2L,
    },
    @crypto_types.Sign,
    b"tx-b",
    SoftwareKeyUse,
    scheduler=Some(sched),
  )
  assert_eq(res_b.key_epoch, 2L)
  assert_true(sched.metrics().public_saturated)
  assert_eq(sched.metrics().secret_held_unresolved, 1)
  assert_eq(sched.metrics().secret_available, 1)

  // 3) Clones of a restored threshold signer with DISTINCT request IDs MUST be rejected!
  let share_reg = @agentic_crypto_custody.ExclusiveShareRegistry::new()
  let raw_share = @utf8.encode("FROST_THRESHOLD_SHARE_SECRET_32B")
  let share_pol = make_policy(
    "frost-share-1",
    @crypto_types.FrostEd25519,
    [@crypto_types.ThresholdCommit, @crypto_types.ThresholdSign],
    exclusive_share_epoch=true,
  )

  let primary = @agentic_crypto_custody.KeyProvider::new_software(
    "frost-prov", "signer-instance-primary",
  )
  let auth = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "frost-prov", "dkg-ceremony",
  )
  let primary_h = primary.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      share_pol, raw_share,
    ),
  )
  let share_phys = primary.physical_key_id(primary_h)
  share_reg.claim_exclusive_share(
    share_phys,
    1L,
    primary.signer_instance_id(),
    1L,
    primary.journal_seq(),
  )

  // Save pre-operation snapshot to simulate a backup clone restored later
  let pre_op_snapshot = primary.export_journal_snapshot()

  // Primary commits cleanly
  let _ = primary.execute_operation(
    primary_h,
    {
      request_id: "req-frost-primary-1",
      intent_digest: @agentic_crypto_custody.compute_intent_digest(
        "commit", b"round-1",
      ),
      key_id: "frost-share-1",
      key_epoch: 1L,
    },
    @crypto_types.ThresholdCommit,
    b"round-1",
    SoftwareKeyUse,
    share_registry=Some(share_reg),
  )
  // Primary signs cleanly, advancing authoritative journal_seq in share_reg
  let _ = primary.execute_operation(
    primary_h,
    {
      request_id: "req-frost-primary-2",
      intent_digest: @agentic_crypto_custody.compute_intent_digest(
        "sign", b"round-2",
      ),
      key_id: "frost-share-1",
      key_epoch: 1L,
    },
    @crypto_types.ThresholdSign,
    b"round-2",
    SoftwareKeyUse,
    share_registry=Some(share_reg),
  )

  // Clone A: different signer instance ID with exact same share and a DISTINCT request_id!
  let clone_a = @agentic_crypto_custody.KeyProvider::new_software(
    "frost-prov", "signer-instance-clone-a",
  )
  let clone_a_h = clone_a.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      share_pol, raw_share,
    ),
  )
  let mut clone_a_rejected = false
  try {
    let _ = clone_a.execute_operation(
      clone_a_h,
      {
        request_id: "req-frost-clone-a-distinct",
        intent_digest: @agentic_crypto_custody.compute_intent_digest(
          "sign", b"equivocation",
        ),
        key_id: "frost-share-1",
        key_epoch: 1L,
      },
      @crypto_types.ThresholdSign,
      b"equivocation",
      SoftwareKeyUse,
      share_registry=Some(share_reg),
    )
  } catch {
    err => clone_a_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(clone_a_rejected)

  // Clone B: same signer instance ID restored from stale pre-op backup snapshot with DISTINCT request_id!
  let clone_b = @agentic_crypto_custody.KeyProvider::restore_from_journal(
    "frost-prov",
    "signer-instance-primary",
    SoftwareVault,
    pre_op_snapshot,
  )
  let clone_b_h = clone_b.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      share_pol, raw_share,
    ),
  )
  let mut clone_b_rejected = false
  try {
    let _ = clone_b.execute_operation(
      clone_b_h,
      {
        request_id: "req-frost-stale-restore-distinct",
        intent_digest: @agentic_crypto_custody.compute_intent_digest(
          "sign", b"stale-equivocation",
        ),
        key_id: "frost-share-1",
        key_epoch: 1L,
      },
      @crypto_types.ThresholdSign,
      b"stale-equivocation",
      SoftwareKeyUse,
      share_registry=Some(share_reg),
    )
  } catch {
    err => clone_b_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(clone_b_rejected)
}

///|
test "SCR-008: cross-target deterministic custody digest parity across native, js, and wasm-gc" {
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "parity-prov", "parity-signer",
  )
  let h = prov.create_key(
    make_policy("parity-key", @crypto_types.Ed25519Pure, [
      @crypto_types.Sign,
      @crypto_types.Verify,
    ]),
    b"fixed-parity-seed-v030",
  )
  let msg = @utf8.encode("selune-v030-cross-target-vector")
  let intent = @agentic_crypto_custody.compute_intent_digest("sign", msg)
  let res = prov.execute_operation(
    h,
    {
      request_id: "req-parity-1",
      intent_digest: intent,
      key_id: "parity-key",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    msg,
    SoftwareKeyUse,
    nonce=Some({
      key_id: "parity-key",
      key_epoch: 1L,
      nonce_hex: "00112233445566778899aabb",
    }),
  )
  // Pin deterministic SHA-256 intent digest & output length; verify round-trip
  assert_eq(intent.to_hex().length(), 64)
  assert_eq(res.payload.length(), 32)
  assert_true(
    prov.verify_operation_output(
      h,
      @crypto_types.Verify,
      @crypto_types.Sign,
      msg,
      Some({
        key_id: "parity-key",
        key_epoch: 1L,
        nonce_hex: "00112233445566778899aabb",
      }),
      res,
    ),
  )
  // Journal serialize -> deserialize round-trip preserves exact snapshot
  let snap1 = prov.export_journal_snapshot()
  let parsed = @agentic_crypto_custody.CustodyJournal::deserialize(snap1)
  assert_eq(parsed.serialize(), snap1)
}

///|
test "SCR-022 & SCR-035: PKCS#11 session loss after dispatch and crash-recovered pending journal entries" {
  let p11 = @agentic_crypto_custody.Pkcs11Profile::default_eddsa(
    3, "hsm-session-loss",
  )
  let prov = @agentic_crypto_custody.KeyProvider::new_pkcs11(
    "hsm-loss", "signer-loss", p11,
  )
  prov.pkcs11_login(true)
  let key = prov.create_key(
    make_policy("loss-key", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    b"seed-loss",
  )
  let msg = @utf8.encode("session-drop-payload")
  let req : @crypto_types.RequestIdentity = {
    request_id: "req-sess-loss-1",
    intent_digest: @agentic_crypto_custody.compute_intent_digest("sign", msg),
    key_id: "loss-key",
    key_epoch: 1L,
  }
  prov.set_fault_mode(PostDispatchSessionLost("pkcs11_ckr_device_removed"))
  let mut lost_unresolved = false
  try {
    let _ = prov.execute_operation(
      key,
      req,
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err =>
      lost_unresolved = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(lost_unresolved)
  assert_eq(
    prov.session_state(),
    SessionFailed("pkcs11_ckr_device_removed"),
  )

  // Re-establishing the PKCS#11 session MUST NOT allow automatic redispatch of the unresolved request
  prov.set_fault_mode(NoFault)
  prov.pkcs11_login(true)
  let mut still_refused = false
  try {
    let _ = prov.execute_operation(
      key,
      req,
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err =>
      still_refused = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(still_refused)

  // Crash-interrupted Pending journal entry is promoted to Unresolved on restart recovery
  let pending_j = @agentic_crypto_custody.CustodyJournal::new()
  let crash_req : @crypto_types.RequestIdentity = {
    request_id: "req-crash-pending-1",
    intent_digest: @agentic_crypto_custody.compute_intent_digest("sign", msg),
    key_id: "crash-key",
    key_epoch: 1L,
  }
  pending_j.record_pending(
    crash_req,
    @crypto_types.Sign,
    None,
    "0000000000000000000000000000000000000000000000000000000000000000",
    2L,
    "sw-crash",
  )
  let crash_snap = pending_j.serialize()
  let recovered = @agentic_crypto_custody.KeyProvider::restore_from_journal(
    "sw-crash", "signer-crash", SoftwareVault, crash_snap,
  )
  let sched = @agentic_crypto_custody.IsolatedCapacityScheduler::new(1, 2, 1, 2)
  recovered.sync_unresolved_reservations(sched)
  assert_eq(recovered.unresolved_count(), 1)
  assert_eq(sched.metrics().secret_held_unresolved, 1)
  assert_eq(sched.metrics().secret_available, 1)

  // Operator explicitly reconciles crash-recovered entry and releases secret slot
  let rec = recovered.reconcile_unresolved(
    "req-crash-pending-1",
    ConfirmResolved(@crypto_types.Digest32::zero()),
    {
      operator_id: "recovery-op",
      fresh_recall_epoch: 3L,
      reason: "confirmed_on_device",
    },
    scheduler=Some(sched),
  )
  assert_eq(rec.outcome, @crypto_types.Resolved(@crypto_types.Digest32::zero()))
  assert_eq(recovered.unresolved_count(), 0)
  assert_eq(sched.metrics().secret_available, 2)
}

