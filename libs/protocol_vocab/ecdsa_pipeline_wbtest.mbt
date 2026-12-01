///|
/// Whitebox tests for ECDSA custody-confined signing pipeline (`ECDSA-015`..`ECDSA-019`,
/// `FM-Q3`, `CRYPTO-Q3`, `CRYPTO-Q4`, `ALG-001`..`ALG-005`, `ALG-008`).

///|
fn ecdsa_test_digest_hex(seed : String) -> String {
  sha256_utf8_hex(seed)
}

///|
fn ecdsa_sample_reservation(
  curve? : EcdsaCurve = Secp256k1,
  profile_id? : String = "ecdsa.secp256k1.cip49",
  physical_key_id? : String = "pk1",
  key_epoch? : Int64 = 1L,
  digest_seed? : String = "msg-1",
  retry_idx? : Int = 0,
) -> EcdsaNonceReservationKey {
  {
    curve,
    profile_id,
    physical_key_id,
    key_epoch,
    digest_mod_n_hex: ecdsa_test_digest_hex(digest_seed),
    retry_idx,
  }
}

///|
test "ECDSA-016: checked 8-step signing pipeline elaborates cleanly on secp256k1 and p256 with alias exclusion and single-curve enforcement" {
  // 1. Both secp256k1 and p256 elaborate cleanly and preserve ECDSA-015..019
  for curve in [EcdsaCurve::Secp256k1, EcdsaCurve::P256] {
    let (profile, reg) = build_ecdsa_signing_profile(curve)
    let term = ecdsa_signing_protocol_term()
    let checked = elaborate(
      "ecdsa-sign-" + curve.curve_id(),
      term,
      profile,
      reg,
    )
    validate_terminal_use(checked, [])
    assert_eq(checked.arity(), (2, 1))
    assert_true(checked.clause_ids.contains("ECDSA-015"))
    assert_true(checked.clause_ids.contains("ECDSA-016"))
    assert_true(checked.clause_ids.contains("ECDSA-017"))
    assert_true(checked.clause_ids.contains("ECDSA-018"))
    assert_true(checked.clause_ids.contains("ECDSA-019"))
  }

  // 2. Physical 6-tuple reservation key excludes distinct handle aliases pointing to same pk1 (`FM-Q3`, `ALG-003`)
  let (profile, reg) = build_ecdsa_signing_profile(Secp256k1)
  let res = ecdsa_sample_reservation()
  let prov = build_ecdsa_effect_provider(
    "native-custody-hsm",
    res,
    nonce_alias="handle_h1",
    secondary_alias=Some("handle_h2"),
  )
  let bound1 = prov.admit_protocol(
    "ecdsa-attempt-h1",
    ecdsa_signing_protocol_term(nonce_alias="handle_h1"),
    profile,
    reg,
  )
  assert_eq(bound1.arity(), (2, 1))
  assert_true(prov.is_nonce_reserved(res.to_nonce_identity()))

  // Second admission via alias handle_h2 targeting the exact same physical 6-tuple MUST fail!
  let alias_replay = try {
    let _ = prov.admit_protocol(
      "ecdsa-attempt-h2-alias-replay",
      ecdsa_signing_protocol_term(nonce_alias="handle_h2"),
      profile,
      reg,
    )
    false
  } catch {
    NonceAlreadyReserved(_) => true
    _ => false
  }
  assert_true(alias_replay)

  // Parallel composition of two reserve steps on handle_h1 and handle_h2 MUST fail on physical alias collision!
  let prov_par = build_ecdsa_effect_provider(
    "native-custody-par",
    res,
    nonce_alias="handle_h1",
    secondary_alias=Some("handle_h2"),
  )
  let par_conflict = try {
    let _ = prov_par.admit_protocol(
      "ecdsa-par-alias-conflict",
      Tensor(Step("reserve", ["handle_h1"]), Step("reserve", ["handle_h2"])),
      profile,
      reg,
    )
    false
  } catch {
    ConflictingEffects(_, _, _) => true
    DuplicateOneUseAuthority(a) => a.contains("@phys:")
    _ => false
  }
  assert_true(par_conflict)

  // 3. One-use KeyUse, PrehashedSignCap, Nonce, and PendingRecord reject Copy and Drop (`ALG-002`)
  let ports = ecdsa_signing_ports(Secp256k1)
  for linear_port in [
    ports.key_use,
    ports.prehashed_cap,
    ports.nonce_reservation,
    ports.pending_record,
  ] {
    let copy_denied = try {
      let _ = elaborate("bad-copy", Copy(linear_port), profile, reg)
      false
    } catch {
      ForbiddenCopy(_) => true
      _ => false
    }
    assert_true(copy_denied)
    let drop_denied = try {
      let _ = elaborate("bad-drop", Drop(linear_port), profile, reg)
      false
    } catch {
      ForbiddenDrop(_) => true
      _ => false
    }
    assert_true(drop_denied)
  }

  // 4. Short-circuiting sign_core -> release (skipping self_verify & record) MUST fail `ALG-001`!
  let skip_verify_denied = try {
    let bad = Seq(
      Step("authorize", []),
      Seq(
        Step("bind_transcript", []),
        Seq(
          Step("reserve", ["ecdsa_nonce_slot"]),
          Seq(
            Step("derive_k", []),
            Seq(Step("sign_core", ["native_sign_core"]), Step("release", ["native_release"])),
          ),
        ),
      ),
    )
    let _ = elaborate("bad-skip-self-verify", bad, profile, reg)
    false
  } catch {
    BoundaryMismatch(_) => true
    _ => false
  }
  assert_true(skip_verify_denied)

  // 5. Stopping after sign_core leaves PendingRecord unconsumed (`ALG-002`)
  let unrecorded_term = Seq(
    Step("authorize", []),
    Seq(
      Step("bind_transcript", []),
      Seq(
        Step("reserve", ["ecdsa_nonce_slot"]),
        Seq(Step("derive_k", []), Step("sign_core", ["native_sign_core"])),
      ),
    ),
  )
  let unrecorded_checked = elaborate(
    "ecdsa-unrecorded",
    unrecorded_term,
    profile,
    reg,
  )
  let unconsumed_rejected = try {
    validate_terminal_use(unrecorded_checked, [])
    false
  } catch {
    UnconsumedAuthority(_, p) => p == ports.pending_record
    _ => false
  }
  assert_true(unconsumed_rejected)

  // 6. Cross-curve composition (secp256k1 authorize -> p256 bind_transcript) fails `ALG-001` (`CRYPTO-Q3`)
  let p_secp = ecdsa_signing_ports(Secp256k1)
  let p_p256 = ecdsa_signing_ports(P256)
  let mixed_reg = PrimitiveRegistry::new("mixed-curve-neg-test")
  mixed_reg.register({
    id: "auth_secp",
    clause_id: "ECDSA-015",
    kind: Operation,
    inputs: [p_secp.key_use, p_secp.raw_transcript],
    outputs: [p_secp.key_use, p_secp.authorized_transcript],
    effect_slots: [],
  })
  mixed_reg.register({
    id: "bind_p256",
    clause_id: "ECDSA-018",
    kind: Operation,
    inputs: [p_p256.key_use, p_p256.authorized_transcript],
    outputs: [p_p256.key_use, p_p256.digest_mod_n],
    effect_slots: [],
  })
  let mixed_prof = ProtocolProfile::new(
    "mixed.neg",
    "mixed-1",
    ["auth_secp", "bind_p256"],
    [],
    [],
  )
  let cross_curve_denied = try {
    let _ = elaborate(
      "bad-cross-curve",
      Seq(Step("auth_secp", []), Step("bind_p256", [])),
      mixed_prof,
      mixed_reg,
    )
    false
  } catch {
    BoundaryMismatch(WireMismatch(_, _, _))
    | BoundaryMismatch(DomainMismatch(_, _, _))
    | BoundaryMismatch(ContextMismatch(_, _, _)) => true
    _ => false
  }
  assert_true(cross_curve_denied)
}

///|
test "ECDSA-018 & CRYPTO-Q3: prehashed pipeline requires PrehashedSignCap and 6-tuple reservation binds every field" {
  // 1. Default profile (allow_prehashed=false) rejects prehashed pipeline
  let (ord_prof, ord_reg) = build_ecdsa_signing_profile(Secp256k1)
  let prehashed_denied_by_default = try {
    let _ = elaborate(
      "ecdsa-prehashed-unpermitted",
      ecdsa_prehashed_signing_protocol_term(),
      ord_prof,
      ord_reg,
    )
    false
  } catch {
    DisallowedPrimitive(id, _) => id == "authorize_prehashed"
    _ => false
  }
  assert_true(prehashed_denied_by_default)

  // 2. Explicit prehashed profile admits prehashed term requiring one-use PrehashedSignCap
  let (pre_prof, pre_reg) = build_ecdsa_signing_profile(
    Secp256k1,
    allow_prehashed=true,
  )
  let pre_checked = elaborate(
    "ecdsa-prehashed-secp256k1",
    ecdsa_prehashed_signing_protocol_term(),
    pre_prof,
    pre_reg,
  )
  validate_terminal_use(pre_checked, [])
  // Prehashed pipeline takes 3 inputs: [KeyUse, PrehashedSignCap, RawPrehashedDigest32]
  assert_eq(pre_checked.arity(), (3, 1))
  let ports = ecdsa_signing_ports(Secp256k1)
  assert_eq(pre_checked.inputs[0], ports.key_use)
  assert_eq(pre_checked.inputs[1], ports.prehashed_cap)
  assert_eq(pre_checked.inputs[2], ports.raw_prehashed_digest)

  // Mixing authorize_prehashed with ordinary bind_transcript MUST fail boundary check!
  let mix_denied = try {
    let _ = elaborate(
      "ecdsa-bad-mix",
      Seq(Step("authorize_prehashed", []), Step("bind_transcript", [])),
      pre_prof,
      pre_reg,
    )
    false
  } catch {
    BoundaryMismatch(ArityMismatch(_, _)) => true
    _ => false
  }
  assert_true(mix_denied)

  // 3. Every one of the 6 reservation fields affects `@ct.NonceIdentity`, and hex case normalizes identically
  let base = ecdsa_sample_reservation()
  let base_id = base.to_nonce_identity()
  let upper_same : EcdsaNonceReservationKey = {
    ..base,
    digest_mod_n_hex: base.digest_mod_n_hex.to_upper(),
  }
  assert_eq(upper_same.to_nonce_identity(), base_id)

  let diff_curve = { ..base, curve: P256 }.to_nonce_identity()
  let diff_profile = { ..base, profile_id: "ecdsa.secp256k1.strict_der" }.to_nonce_identity()
  let diff_pk = { ..base, physical_key_id: "pk2" }.to_nonce_identity()
  let diff_epoch = { ..base, key_epoch: 2L }.to_nonce_identity()
  let diff_digest = { ..base, digest_mod_n_hex: ecdsa_test_digest_hex("msg-2") }.to_nonce_identity()
  let diff_retry = base.next_retry().to_nonce_identity()
  assert_true(diff_curve != base_id)
  assert_true(diff_profile != base_id)
  assert_true(diff_pk != base_id)
  assert_true(diff_epoch != base_id)
  assert_true(diff_digest != base_id)
  assert_true(diff_retry != base_id)
}

///|
test "ECDSA-015..019: revision-bound EARS and typed Quint projections preserve all clauses and reject drift" {
  for prehashed in [false, true] {
    let session = ecdsa_signing_session(curve=Secp256k1, prehashed~)
    let (_, _, _, ctx) = ecdsa_signing_projection_context(
      curve=Secp256k1,
      prehashed~,
    )

    // Role projection (`ALG-004`) succeeds across caller, custody, journal
    let role_proj = project_roles(session)
    assert_eq(role_proj.machines.length(), 3)

    // EARS projection preserves ECDSA-015..ECDSA-019 and verifies cleanly
    let ears = emit_ears_artifact(session, ctx)
    let emitted_clauses = ears.clauses.map(fn(c) { c.clause_id })
    assert_true(emitted_clauses.contains("ECDSA-015"))
    assert_true(emitted_clauses.contains("ECDSA-016"))
    assert_true(emitted_clauses.contains("ECDSA-017"))
    assert_true(emitted_clauses.contains("ECDSA-018"))
    assert_true(emitted_clauses.contains("ECDSA-019"))
    match verify_ears_projection(session, ctx, ears) {
      ValidProjection(_) => ()
      _ => fail("expected ValidProjection for ECDSA EARS artifact")
    }

    // Typed Quint projection verifies cleanly
    let mod_name = if prehashed {
      "ecdsa_prehashed_projected"
    } else {
      "ecdsa_transcript_projected"
    }
    let quint = emit_quint_artifact(session, ctx, mod_name)
    match verify_quint_projection(session, ctx, quint) {
      ValidProjection(_) => ()
      _ => fail("expected ValidProjection for ECDSA Quint artifact")
    }
    assert_true(quint.rendered_quint.contains("ECDSA-015"))
    assert_true(quint.rendered_quint.contains("ECDSA-017"))
    assert_true(quint.rendered_quint.contains("ECDSA-019"))

    // Stale profile revision MUST be rejected
    let stale_session : BoundedSession = {
      ..session,
      profile_revision: "ecdsa-prof-stale-0",
    }
    let (_, _, _, stale_ctx) = ecdsa_signing_projection_context(
      curve=Secp256k1,
      profile_revision="ecdsa-prof-stale-0",
      prehashed~,
    )
    match verify_quint_projection(stale_session, stale_ctx, quint) {
      StaleRevision(_, _) => ()
      _ => fail("stale ECDSA Quint revision should have been rejected with StaleRevision")
    }
  }
}

///|
fn build_clean_ecdsa_trace_steps(
  curve : EcdsaCurve,
  profile_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  stored_q_hex : String,
  transcript : String,
  retry_idx : Int,
  start_index? : Int = 1,
) -> Array[TraceStep] {
  let cid = curve.curve_id()
  let digest_hex = sha256_utf8_hex(cid + ":transcript:" + transcript)
  let res_key_obj : EcdsaNonceReservationKey = {
    curve,
    profile_id,
    physical_key_id,
    key_epoch,
    digest_mod_n_hex: digest_hex,
    retry_idx,
  }
  let res_key = sha256_utf8_hex(res_key_obj.canonical_string())
  let k_tag = sha256_utf8_hex("rfc6979:" + res_key + ":" + digest_hex)
  let sig = deterministic_trace_sig(
    curve,
    res_key,
    digest_hex,
    canonicalize_hex_lower(stored_q_hex),
  )
  [
    {
      step_index: start_index,
      rule_label: "authorize",
      input: VStr(cid),
      hint: "",
      claimed_output: VStr("authorized:" + cid),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 1,
      rule_label: "bind_transcript",
      input: VStr(transcript),
      hint: "",
      claimed_output: VStr(digest_hex),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 2,
      rule_label: "reserve",
      input: VUnit,
      hint: "",
      claimed_output: VStr(res_key),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 3,
      rule_label: "derive_k",
      input: VUnit,
      hint: "",
      claimed_output: VStr(k_tag),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 4,
      rule_label: "sign_core",
      input: VUnit,
      hint: "",
      claimed_output: VStr(sig),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 5,
      rule_label: "self_verify",
      input: VUnit,
      hint: "",
      claimed_output: VBool(true),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 6,
      rule_label: "record",
      input: VUnit,
      hint: "",
      claimed_output: VStr("recorded:" + res_key),
      claimed_next_state_digest: None,
    },
    {
      step_index: start_index + 7,
      rule_label: "release",
      input: VUnit,
      hint: "",
      claimed_output: VStr(sig),
      claimed_next_state_digest: None,
    },
  ]
}

///|
test "ALG-008 & FM-Q3: rooted ECDSA trace replays clean signing, crash-unresolved recovery, and exact-step altered observation rejection" {
  let curve = EcdsaCurve::Secp256k1
  let profile_id = curve.default_profile_id()
  let stored_q = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let model_rev = sha256_utf8("ecdsa-trace-model-rev-1")
  let genesis_state = ecdsa_trace_genesis_state(
    curve,
    profile_id,
    "pk1",
    1L,
    stored_q,
  )
  let init_witness = InitWitness::create(
    profile_id,
    model_rev,
    Genesis("ecdsa-custody-genesis"),
    genesis_state,
  )
  let model = ecdsa_signing_trace_model(
    curve,
    profile_id,
    model_rev,
    [init_witness.witness_digest],
  )

  // (a) Clean successful 8-step signing trace -> Accepted
  let clean_steps = build_clean_ecdsa_trace_steps(
    curve,
    profile_id,
    "pk1",
    1L,
    stored_q,
    "tx-payload-clean",
    0,
  )
  let clean_trace : ProtocolTrace = {
    trace_id: "ecdsa-clean-sign-1",
    init: init_witness,
    steps: clean_steps,
  }
  match check_trace(model, clean_trace) {
    Accepted(n, final_st, _, frag) => {
      assert_eq(n, 8)
      assert_eq(frag, "ecdsa-custody-signing-v1")
      assert_eq(final_st.get("phase"), Some(VStr("released")))
      assert_eq(final_st.get("self_verified"), Some(VBool(true)))
    }
    _ => fail("expected clean ECDSA trace Accepted")
  }

  // (b) Interrupted crash-unresolved recovery trace -> checkpoint -> reject retry 0 reuse -> succeed at retry 1
  let prefix_steps = clean_steps[:5].to_owned()
  let res_key_retry0 = match clean_steps[2].claimed_output {
    VStr(k) => k
    _ => ""
  }
  prefix_steps.push({
    step_index: 6,
    rule_label: "crash_after_sign",
    input: VUnit,
    hint: "",
    claimed_output: VStr("unresolved:" + res_key_retry0),
    claimed_next_state_digest: None,
  })
  prefix_steps.push({
    step_index: 7,
    rule_label: "restart_recover",
    input: VUnit,
    hint: "",
    claimed_output: VInt(1L),
    claimed_next_state_digest: None,
  })
  let crash_recovery_trace : ProtocolTrace = {
    trace_id: "ecdsa-crash-unresolved-recovery",
    init: init_witness,
    steps: prefix_steps,
  }
  let recovered_ckpt = match derive_checkpoint_witness(
    model,
    crash_recovery_trace,
    "after-restart-recover",
  ) {
    Some(w) => w
    None => fail("expected verified checkpoint after crash_after_sign + restart_recover")
  }
  assert_eq(recovered_ckpt.initial_state.get("phase"), Some(VStr("recovered")))
  assert_eq(
    recovered_ckpt.initial_state.get("unresolved_reservations"),
    Some(VList([VStr(res_key_retry0)])),
  )

  let model_with_ckpt = ecdsa_signing_trace_model(
    curve,
    profile_id,
    model_rev,
    [init_witness.witness_digest, recovered_ckpt.witness_digest],
  )

  // Attempting to reuse retry_idx=0 after recovery MUST be refuted at step 3 (`reserve`)!
  let reuse_retry0_trace : ProtocolTrace = {
    trace_id: "ecdsa-illegal-retry0-reuse",
    init: recovered_ckpt,
    steps: [clean_steps[0], clean_steps[1], clean_steps[2]],
  }
  match check_trace(model_with_ckpt, reuse_retry0_trace) {
    Refuted(3, RuleTransitionRefuted, _) => ()
    _ => fail("expected Refuted(3, RuleTransitionRefuted) for unresolved retry_idx=0 reuse")
  }

  // Advancing to retry_idx=1 and signing cleanly succeeds while retaining retry_idx=0 unresolved!
  let retry1_steps : Array[TraceStep] = [
    {
      step_index: 1,
      rule_label: "advance_retry",
      input: VUnit,
      hint: "",
      claimed_output: VInt(1L),
      claimed_next_state_digest: None,
    },
  ]
  for st in build_clean_ecdsa_trace_steps(
    curve,
    profile_id,
    "pk1",
    1L,
    stored_q,
    "tx-payload-clean",
    1,
    start_index=2,
  ) {
    retry1_steps.push(st)
  }
  let retry1_trace : ProtocolTrace = {
    trace_id: "ecdsa-retry1-success",
    init: recovered_ckpt,
    steps: retry1_steps,
  }
  match check_trace(model_with_ckpt, retry1_trace) {
    Accepted(n, final_st, _, _) => {
      assert_eq(n, 9)
      assert_eq(final_st.get("phase"), Some(VStr("released")))
      assert_eq(
        final_st.get("unresolved_reservations"),
        Some(VList([VStr(res_key_retry0)])),
      )
    }
    _ => fail("expected retry_idx=1 trace Accepted")
  }

  // (c) Altered observations rejected at their exact first divergent step (`FM-Q3`)
  // c1. Tamper step 6 (`self_verify`) claimed output -> Refuted(6, AlteredOutput)
  let bad_verify_steps = clean_steps.copy()
  bad_verify_steps[5] = { ..bad_verify_steps[5], claimed_output: VBool(false) }
  match
    check_trace(
      model,
      { trace_id: "ecdsa-altered-step6", init: init_witness, steps: bad_verify_steps },
    ) {
    Refuted(6, AlteredOutput, _) => ()
    _ => fail("expected Refuted(6, AlteredOutput)")
  }

  // c2. Tamper step 8 (`release`) claimed signature bytes -> Refuted(8, AlteredOutput)
  let bad_release_steps = clean_steps.copy()
  bad_release_steps[7] = {
    ..bad_release_steps[7],
    claimed_output: VStr("forged_signature_bytes"),
  }
  match
    check_trace(
      model,
      { trace_id: "ecdsa-altered-step8", init: init_witness, steps: bad_release_steps },
    ) {
    Refuted(8, AlteredOutput, _) => ()
    _ => fail("expected Refuted(8, AlteredOutput)")
  }

  // c3. Tamper step 5 (`sign_core`) state digest -> Refuted(5, StateDigestMismatch)
  let bad_digest_steps = clean_steps.copy()
  bad_digest_steps[4] = {
    ..bad_digest_steps[4],
    claimed_next_state_digest: Some(sha256_utf8("forged-state-digest")),
  }
  match
    check_trace(
      model,
      { trace_id: "ecdsa-altered-digest5", init: init_witness, steps: bad_digest_steps },
    ) {
    Refuted(5, StateDigestMismatch, _) => ()
    _ => fail("expected Refuted(5, StateDigestMismatch)")
  }

  // c4. Faulted `sign_core` (`hint="fault_d"`) fails closed at step 6 (`self_verify`) (`CRYPTO-Q4`)
  let fault_steps = clean_steps[:6].to_owned()
  let bad_sig = sha256_utf8_hex(
    "faulted:" +
    res_key_retry0 +
    ":" +
    sha256_utf8_hex("secp256k1:transcript:tx-payload-clean"),
  )
  fault_steps[4] = {
    ..fault_steps[4],
    hint: "fault_d",
    claimed_output: VStr(bad_sig),
  }
  match
    check_trace(
      model,
      { trace_id: "ecdsa-fault-d-self-verify", init: init_witness, steps: fault_steps },
    ) {
    Refuted(6, RuleTransitionRefuted, _) => ()
    _ => fail("expected Refuted(6, RuleTransitionRefuted) on faulted d")
  }

  // c5. Forged `release` directly after `sign_core` at step 6 -> Refuted(6, RuleTransitionRefuted)
  let bypass_steps = clean_steps[:5].to_owned()
  bypass_steps.push({
    step_index: 6,
    rule_label: "release",
    input: VUnit,
    hint: "",
    claimed_output: clean_steps[4].claimed_output,
    claimed_next_state_digest: None,
  })
  match
    check_trace(
      model,
      { trace_id: "ecdsa-bypass-record", init: init_witness, steps: bypass_steps },
    ) {
    Refuted(6, RuleTransitionRefuted, _) => ()
    _ => fail("expected Refuted(6, RuleTransitionRefuted) on release-before-record")
  }

  // c6. Prehashed admission without PrehashedSignCap fails at step 2 (`ECDSA-018`)
  let prehash_without_cap : ProtocolTrace = {
    trace_id: "ecdsa-prehash-no-cap",
    init: init_witness,
    steps: [
      clean_steps[0],
      {
        step_index: 2,
        rule_label: "bind_prehashed",
        input: VStr(sha256_utf8_hex("raw-prehash")),
        hint: "",
        claimed_output: VStr(sha256_utf8_hex("raw-prehash")),
        claimed_next_state_digest: None,
      },
    ],
  }
  match check_trace(model, prehash_without_cap) {
    Refuted(2, RuleTransitionRefuted, _) => ()
    _ => fail("expected Refuted(2, RuleTransitionRefuted) when PrehashedSignCap absent")
  }
}
