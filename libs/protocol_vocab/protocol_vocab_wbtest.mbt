///|
/// Comprehensive verification suite covering FIPS 180-4 SHA-256 portability,
/// EVERY scenario of ALG-001 through ALG-010, and the Selune v0.3.0 pilot profiles.

///|
test "digest: FIPS 180-4 SHA-256 vectors and canonical encoding" {
  assert_eq(
    sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_utf8_hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  let e1 = CanonicalEncoder::new("pair")
  e1.field("a", "xy")
  e1.field("b", "z")
  let e2 = CanonicalEncoder::new("pair")
  e2.field("a", "x")
  e2.field("b", "yz")
  assert_true(e1.digest() != e2.digest())
}

///|
test "ALG-001: checked composition boundaries reject role/suite/context mismatch and accept explicit conversion" {
  let (profile, reg) = build_seal_profile()

  // 1. Unresolved primitive is rejected
  let unresolved_ok = try {
    let _ = elaborate("p-unres", Step("does_not_exist", []), profile, reg)
    false
  } catch {
    UnresolvedPrimitive("does_not_exist") => true
    _ => false
  }
  assert_true(unresolved_ok)

  // 2. Direct composition across different role/suite/context WITHOUT conversion is rejected
  let mismatch_term = Seq(Step("seal", ["n1"]), Step("commit_publish", []))
  let mismatch_rejected = try {
    let _ = elaborate("p-mismatch", mismatch_term, profile, reg)
    false
  } catch {
    BoundaryMismatch(RoleMismatch(0, "writer", "publisher")) => true
    _ => false
  }
  assert_true(mismatch_rejected)

  // 3. Pure context mismatch (same wire, role, suite, domain; different context) is rejected
  let ctx_a_port : Port = {
    wire: Ciphertext,
    suite: @ct.CryptoSuite::Sha256,
    domain: "publish",
    role: "publisher",
    context: "ctx-A",
    use_policy: Copyable,
    authority_id: None,
  }
  let ctx_b_port : Port = { ..ctx_a_port, context: "ctx-B" }
  let reg2 = PrimitiveRegistry::new("reg-ctx")
  reg2.register({
    id: "emit_a",
    clause_id: "c.a",
    kind: Operation,
    inputs: [],
    outputs: [ctx_a_port],
    effect_slots: [],
  })
  reg2.register({
    id: "consume_b",
    clause_id: "c.b",
    kind: Operation,
    inputs: [ctx_b_port],
    outputs: [],
    effect_slots: [],
  })
  let prof2 = ProtocolProfile::new(
    "prof-ctx",
    "r1",
    ["emit_a", "consume_b"],
    [
      {
        id: "conv_a_to_b",
        clause_id: "c.conv",
        from: ctx_a_port,
        to: ctx_b_port,
      },
    ],
    [],
  )
  let ctx_mismatch = try {
    let _ = elaborate(
      "p-ctx-bad",
      Seq(Step("emit_a", []), Step("consume_b", [])),
      prof2,
      reg2,
    )
    false
  } catch {
    BoundaryMismatch(ContextMismatch(0, "ctx-A", "ctx-B")) => true
    _ => false
  }
  assert_true(ctx_mismatch)

  // 4. Undeclared conversion is rejected
  let undeclared_conv = try {
    let _ = elaborate(
      "p-conv-missing",
      Seq(Step("emit_a", []), Seq(Convert("no_such_conv"), Step("consume_b", []))),
      prof2,
      reg2,
    )
    false
  } catch {
    UndeclaredConversion("no_such_conv") => true
    _ => false
  }
  assert_true(undeclared_conv)

  // 5. Explicit permitted conversion succeeds for both context-only and role+suite+context boundaries
  let checked_ctx = elaborate(
    "p-ctx-ok",
    Seq(Step("emit_a", []), Seq(Convert("conv_a_to_b"), Step("consume_b", []))),
    prof2,
    reg2,
  )
  assert_eq(checked_ctx.arity(), (0, 0))
  assert_true(checked_ctx.clause_ids.contains("c.conv"))

  let valid_seal_and_commit = Seq(
    Step("seal", ["n1"]),
    Seq(Convert("conv_writer_to_publisher"), Step("commit_publish", [])),
  )
  let checked = elaborate("p-seal-commit", valid_seal_and_commit, profile, reg)
  assert_eq(checked.arity(), (3, 1))
  assert_eq(checked.outputs[0].wire, Commitment)
  assert_eq(checked.outputs[0].role, "publisher")
  assert_eq(checked.outputs[0].suite, @ct.CryptoSuite::Sha256)
  assert_eq(checked.outputs[0].context, "ctx-publish-v1")

  // 6. Depth ceiling enforced
  let shallow_prof = ProtocolProfile::new(
    "prof-shallow",
    "r1",
    ["emit_a"],
    [],
    [],
    ceiling={ ..@ct.ResourceCeiling::default_v030(), max_depth: 1 },
  )
  let too_deep = try {
    let _ = elaborate("p-deep", Seq(Unit, Unit), shallow_prof, reg2)
    false
  } catch {
    TooDeep(1) => true
    _ => false
  }
  assert_true(too_deep)
}

///|
test "ALG-002: explicit copy, discard, and one-use terminal-path validation" {
  let (profile, reg) = build_seal_profile()
  let nonce_port : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-artifact-v1",
    use_policy: OneUse,
    authority_id: Some("nonce-auth"),
  }
  let pt_port : Port = {
    wire: Plaintext,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-artifact-v1",
    use_policy: Discardable,
    authority_id: None,
  }
  let ct_port : Port = {
    wire: Ciphertext,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-artifact-v1",
    use_policy: Copyable,
    authority_id: None,
  }
  let transfer_out_port : Port = { ..nonce_port, role: "auditor" }

  // 1. Copying a one-use nonce MUST be rejected
  let copy_nonce_rejected = try {
    let _ = elaborate("copy-nonce", Copy(nonce_port), profile, reg)
    false
  } catch {
    ForbiddenCopy(p) => p == nonce_port
    _ => false
  }
  assert_true(copy_nonce_rejected)

  // 2. Copying a discardable (non-copyable) secret MUST be rejected
  let copy_pt_rejected = try {
    let _ = elaborate("copy-pt", Copy(pt_port), profile, reg)
    false
  } catch {
    ForbiddenCopy(p) => p == pt_port
    _ => false
  }
  assert_true(copy_pt_rejected)

  // 3. Dropping a one-use nonce without authorized retirement MUST be rejected
  let drop_nonce_rejected = try {
    let _ = elaborate("drop-nonce", Drop(nonce_port), profile, reg)
    false
  } catch {
    ForbiddenDrop(p) => p == nonce_port
    _ => false
  }
  assert_true(drop_nonce_rejected)

  // 4. Copyable public ciphertext permits both Copy and Drop; Discardable permits Drop
  let copied_ct = elaborate("copy-ct", Copy(ct_port), profile, reg)
  assert_eq(copied_ct.arity(), (1, 2))
  let dropped_pt = elaborate("drop-pt", Drop(pt_port), profile, reg)
  assert_eq(dropped_pt.arity(), (1, 0))

  // 5. Terminal path ending with an unconsumed OneUse authority (even in one branch arm!) MUST be rejected
  let leaky_branch = Branch(
    "retry-or-leak",
    Step("retire_nonce", []),
    Identity(nonce_port),
  )
  let checked_leaky = elaborate("leaky-branch", leaky_branch, profile, reg)
  let leak_caught = try {
    validate_terminal_use(checked_leaky, [])
    false
  } catch {
    UnconsumedAuthority(path_id, port) =>
      path_id.contains("right") && port == nonce_port
    _ => false
  }
  assert_true(leak_caught)

  // 6. Explicit authorized retirement preserves the rule on all terminal paths
  let retired = elaborate("retire-ok", Step("retire_nonce", []), profile, reg)
  validate_terminal_use(retired, [])
  assert_true(retired.terminal_paths[0].retired_authorities.contains("nonce-auth"))

  // 7. Explicit consumption preserves the rule
  let consumed = elaborate("consume-ok", Step("seal", ["n1"]), profile, reg)
  validate_terminal_use(consumed, [])
  assert_true(consumed.terminal_paths[0].consumed_authorities.contains("nonce-auth"))

  // 8. Explicit transfer preserves the rule ONLY when declared as an allowed transfer boundary
  let transferred = elaborate(
    "transfer-ok",
    Step("transfer_nonce", []),
    profile,
    reg,
  )
  let undeclared_transfer_rejected = try {
    validate_terminal_use(transferred, [])
    false
  } catch {
    UnconsumedAuthority(_, p) => p == transfer_out_port
    _ => false
  }
  assert_true(undeclared_transfer_rejected)
  validate_terminal_use(transferred, [transfer_out_port])
  assert_true(
    transferred.terminal_paths[0].transferred_authorities.contains("nonce-auth"),
  )

  // 9. Duplicate OneUse authority ID across parallel inputs MUST be rejected
  let dup_auth_rejected = try {
    let _ = elaborate(
      "dup-auth",
      Tensor(Step("retire_nonce", []), Step("retire_nonce", [])),
      profile,
      reg,
    )
    false
  } catch {
    DuplicateOneUseAuthority("nonce-auth") => true
    _ => false
  }
  assert_true(dup_auth_rejected)
}

///|
test "ALG-003 & seal.admit/seal.reserve: resolved parallel effects reject aliases, unresolved bindings, and reused nonces across restart/reimport" {
  // Use distinct authority IDs on two seal primitives so we isolate ALG-003 physical effect resolution
  let pt : Port = {
    wire: Plaintext,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-1",
    use_policy: Discardable,
    authority_id: None,
  }
  let key : Port = { ..pt, wire: Key }
  let n_a : Port = { ..pt, wire: Nonce, use_policy: OneUse, authority_id: Some("a") }
  let n_b : Port = { ..pt, wire: Nonce, use_policy: OneUse, authority_id: Some("b") }
  let ct : Port = { ..pt, wire: Ciphertext, use_policy: Copyable }

  let reg = PrimitiveRegistry::new("reg-par")
  reg.register({
    id: "seal_a",
    clause_id: "seal.admit.a",
    kind: Consume,
    inputs: [pt, key, n_a],
    outputs: [ct],
    effect_slots: [ReserveNonce],
  })
  reg.register({
    id: "seal_b",
    clause_id: "seal.admit.b",
    kind: Consume,
    inputs: [pt, key, n_b],
    outputs: [ct],
    effect_slots: [ReserveNonce],
  })
  reg.register({
    id: "read_cfg",
    clause_id: "alg003.read",
    kind: Operation,
    inputs: [],
    outputs: [ct],
    effect_slots: [ReadState("cfg")],
  })
  let profile = ProtocolProfile::new(
    "prof-par",
    "r1",
    ["seal_a", "seal_b", "read_cfg"],
    [],
    [
      {
        law_id: "law.read_read_commute",
        left_kind: ReadState("cfg"),
        right_kind: ReadState("cfg"),
        allow_same_resource: true,
      },
    ],
  )

  let phys_nonce_1 : @ct.NonceIdentity = {
    key_id: "k-art-1",
    key_epoch: 1L,
    nonce_hex: "000102030405060708090a0b",
  }
  let phys_nonce_2 : @ct.NonceIdentity = {
    key_id: "k-art-1",
    key_epoch: 1L,
    nonce_hex: "ff0102030405060708090a0b",
  }
  let provider = EffectProvider::new(
    "prov-1",
    [
      ("job1_alias", NonceRes(phys_nonce_1)),
      ("job2_same_phys", NonceRes(phys_nonce_1)),
      ("job3_independent", NonceRes(phys_nonce_2)),
      ("cfg_alias_1", StateKeyRes("policy.v1")),
      ("cfg_alias_2", StateKeyRes("policy.v1")),
    ],
  )

  // 1. Two DIFFERENT labels aliasing ONE physical nonce MUST be rejected!
  let aliased_par = Tensor(
    Step("seal_a", ["job1_alias"]),
    Step("seal_b", ["job2_same_phys"]),
  )
  let aliased_rejected = try {
    let _ = provider.admit_protocol("par-alias", aliased_par, profile, reg)
    false
  } catch {
    ConflictingEffects("job1_alias", "job2_same_phys", NonceRes(n)) =>
      n == phys_nonce_1
    _ => false
  }
  assert_true(aliased_rejected)

  // 2. Unresolved physical effect binding MUST withhold parallel admission!
  let unresolved_par = Tensor(
    Step("seal_a", ["job1_alias"]),
    Step("seal_b", ["unbound_label"]),
  )
  let unresolved_rejected = try {
    let _ = provider.admit_protocol("par-unres", unresolved_par, profile, reg)
    false
  } catch {
    UnresolvedEffect("unbound_label") => true
    _ => false
  }
  assert_true(unresolved_rejected)

  // 3. Physically independent pair IS eligible for parallel admission!
  let indep_par = Tensor(
    Step("seal_a", ["job1_alias"]),
    Step("seal_b", ["job3_independent"]),
  )
  let bound = provider.admit_protocol("par-ok", indep_par, profile, reg)
  assert_eq(bound.arity(), (6, 2))
  assert_eq(bound.resolved_effects.length(), 2)

  // 4. Shared resource authorized by profile rule (`law.read_read_commute`) IS eligible!
  let shared_reads = Tensor(
    Step("read_cfg", ["cfg_alias_1"]),
    Step("read_cfg", ["cfg_alias_2"]),
  )
  let bound_reads = provider.admit_protocol("par-reads", shared_reads, profile, reg)
  assert_true(bound_reads.authorized_shared_laws.contains("law.read_read_commute"))

  // 5. seal.reserve: nonce history survives simulated restart and key reimport!
  provider.reserve_nonce(phys_nonce_1, "req-1")
  let restarted = provider.restart_with_reimported_aliases([
    ("reimported_alias", NonceRes(phys_nonce_1)),
  ])
  let reuse_after_reimport = try {
    let _ = restarted.admit_protocol(
      "reuse",
      Step("seal_a", ["reimported_alias"]),
      profile,
      reg,
    )
    false
  } catch {
    NonceAlreadyReserved(n) => n == phys_nonce_1
    _ => false
  }
  assert_true(reuse_after_reimport)
}

///|
test "ALG-004: bounded role projection rejects uninformed branch & unguarded loop, preserves valid transitions" {
  // 1. Uninformed branch: coordinator picks branch without notifying signer, yet signer has different next steps
  let uninformed_session : BoundedSession = {
    session_id: "uninformed-branch-test",
    profile_id: "prof-1",
    profile_revision: "r1",
    registry_revision: "reg1",
    roles: ["coordinator", "signer"],
    initial_state: "start",
    terminal_states: ["done"],
    guards: [
      { guard_id: "gFast", clause_id: "c.fast", predicate_expr: "mode == fast", description: "" },
      { guard_id: "gSlow", clause_id: "c.slow", predicate_expr: "mode == slow", description: "" },
      { guard_id: "gAct1", clause_id: "c.act1", predicate_expr: "true", description: "" },
      { guard_id: "gAct2", clause_id: "c.act2", predicate_expr: "true", description: "" },
    ],
    transitions: [
      {
        clause_id: "c.fast",
        from_state: "start",
        to_state: "s_fast",
        actor_role: "coordinator",
        recipient_roles: [], // signer NOT informed!
        event_name: "pick_fast",
        guard_id: "gFast",
        allowed_effects: [],
        requirement_text: "Pick fast path.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.slow",
        from_state: "start",
        to_state: "s_slow",
        actor_role: "coordinator",
        recipient_roles: [], // signer NOT informed!
        event_name: "pick_slow",
        guard_id: "gSlow",
        allowed_effects: [],
        requirement_text: "Pick slow path.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.act1",
        from_state: "s_fast",
        to_state: "done",
        actor_role: "signer",
        recipient_roles: ["coordinator"],
        event_name: "sign_fast",
        guard_id: "gAct1",
        allowed_effects: ["fast_share"],
        requirement_text: "Signer signs fast.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.act2",
        from_state: "s_slow",
        to_state: "done",
        actor_role: "signer",
        recipient_roles: ["coordinator"],
        event_name: "sign_slow",
        guard_id: "gAct2",
        allowed_effects: ["slow_share"],
        requirement_text: "Signer signs slow.",
        crosses_boundary: true,
      },
    ],
    max_steps: 6,
  }
  let uninformed_rejected = try {
    let _ = project_roles(uninformed_session)
    false
  } catch {
    UninformedBranch("signer", "start", _, _) => true
    _ => false
  }
  assert_true(uninformed_rejected)

  // 2. Adding explicit branch notifications to signer makes projection succeed!
  let notified_transitions = uninformed_session.transitions.map(fn(t) {
    if t.from_state == "start" {
      { ..t, recipient_roles: ["signer"] }
    } else {
      t
    }
  })
  let notified_session = { ..uninformed_session, transitions: notified_transitions }
  let proj = project_roles(notified_session)
  let signer_m = proj.machine_for("signer").unwrap()
  assert_eq(signer_m.transitions.length(), 4) // 2 Receive branch notifications + 2 Send actions

  // 3. Unguarded loop bypassing a state/event boundary MUST be rejected!
  let bad_loop_session : BoundedSession = {
    session_id: "bad-loop",
    profile_id: "prof-1",
    profile_revision: "r1",
    registry_revision: "reg1",
    roles: ["signer"],
    initial_state: "s0",
    terminal_states: ["done"],
    guards: [
      { guard_id: "gLoop", clause_id: "c.loop", predicate_expr: "true", description: "" },
    ],
    transitions: [
      {
        clause_id: "c.loop",
        from_state: "s0",
        to_state: "s0",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "silent_spin",
        guard_id: "gLoop",
        allowed_effects: [],
        requirement_text: "Unguarded spin.",
        crosses_boundary: false, // bypasses modeled state/event boundary!
      },
    ],
    max_steps: 4,
  }
  let loop_rejected = try {
    let _ = project_roles(bad_loop_session)
    false
  } catch {
    UnguardedLoop("c.loop", "s0", "s0") => true
    _ => false
  }
  assert_true(loop_rejected)

  // 4. Pilot signing session projects cleanly preserving role, event, guard, and allowed effects
  let pilot_sess = pilot_signing_session()
  let pilot_proj = project_roles(pilot_sess)
  assert_eq(pilot_proj.reachable_clause_ids.length(), 5)
  let prov_m = pilot_proj.machine_for("provider").unwrap()
  let mut saw_reserve = false
  let mut saw_finish = false
  for lt in prov_m.transitions {
    if lt.clause_id == "pilot.reserve" &&
      lt.event_name == "reserve" &&
      lt.guard_id == "freshNonce" &&
      lt.allowed_effects == ["reserve_nonce"] {
      saw_reserve = true
    }
    if lt.clause_id == "pilot.finish" &&
      lt.event_name == "finish" &&
      lt.guard_id == "boundRequest" &&
      lt.allowed_effects == ["mark_nonce_spent", "release_share"] {
      saw_finish = true
    }
  }
  assert_true(saw_reserve && saw_finish)
}

///|
test "ALG-005: revision-bound EARS & Quint emitters bump revision on guard change and detect dropped guards" {
  let sess_v1 = pilot_signing_session()
  let ears_v1 = emit_ears_artifact(sess_v1)
  let quint_v1 = emit_quint_artifact(sess_v1, "phases")

  // Both artifacts share the exact same canonical description & artifact revision digest
  assert_eq(ears_v1.binding.description_digest, quint_v1.binding.description_digest)
  assert_eq(
    ears_v1.binding.artifact_revision_digest,
    quint_v1.binding.artifact_revision_digest,
  )
  assert_eq(ears_v1.binding.clause_ids, quint_v1.binding.clause_ids)
  assert_eq(verify_ears_projection(sess_v1, ears_v1), ValidProjection(ears_v1.binding.artifact_revision_digest))
  assert_eq(verify_quint_projection(sess_v1, quint_v1), ValidProjection(quint_v1.binding.artifact_revision_digest))

  // Change guard predicate for `boundPackage` while keeping clause ID `"pilot.bind"` stable!
  let updated_guards = sess_v1.guards.map(fn(g) {
    if g.guard_id == "boundPackage" {
      { ..g, predicate_expr: g.predicate_expr + " and pkg.transcript == expected_transcript" }
    } else {
      g
    }
  })
  let sess_v2 = { ..sess_v1, guards: updated_guards }
  let binding_v2 = compute_revision_binding(sess_v2)
  assert_eq(binding_v2.clause_ids, ears_v1.binding.clause_ids)
  assert_true(binding_v2.description_digest != ears_v1.binding.description_digest)
  assert_true(
    binding_v2.artifact_revision_digest != ears_v1.binding.artifact_revision_digest,
  )

  // Stale EARS & Quint artifacts from v1 MUST be rejected against v2!
  match verify_ears_projection(sess_v2, ears_v1) {
    StaleRevision(_, _) => ()
    _ => fail("expected StaleRevision for stale EARS artifact")
  }
  match verify_quint_projection(sess_v2, quint_v1) {
    StaleRevision(_, _) => ()
    _ => fail("expected StaleRevision for stale Quint artifact")
  }

  // Independent observer detects a projection that silently drops the affected guard even with matching header!
  let quint_v2 = emit_quint_artifact(sess_v2, "phases")
  assert_eq(
    verify_quint_projection(sess_v2, quint_v2),
    ValidProjection(quint_v2.binding.artifact_revision_digest),
  )
  let tampered_quint_body = quint_v2.rendered_quint.replace(
    old="condition == \"boundPackage\"",
    new="condition == \"bypassedGuard\"",
  )
  let tampered_quint : QuintArtifact = {
    ..quint_v2,
    rendered_quint: tampered_quint_body,
  }
  assert_eq(
    verify_quint_projection(sess_v2, tampered_quint),
    DroppedGuard("pilot.bind", "boundPackage"),
  )

  let ears_v2 = emit_ears_artifact(sess_v2)
  let tampered_ears : EarsArtifact = {
    ..ears_v2,
    rendered_markdown: ears_v2.rendered_markdown.replace(
      old="- guard: boundPackage :=",
      new="- guard: omitted :=",
    ),
  }
  assert_eq(
    verify_ears_projection(sess_v2, tampered_ears),
    DroppedGuard("pilot.bind", "boundPackage"),
  )
}

///|
test "ALG-006: operational interpretation dual execution correspondence and rewrite law gating" {
  let (profile, reg) = build_seal_profile()
  let term = Seq(
    Step("seal", ["n1"]),
    Seq(Convert("conv_writer_to_publisher"), Step("commit_publish", [])),
  )
  let _ = elaborate("alg006-term", term, profile, reg)

  let desc : InterpretationDescriptor = {
    interpretation_id: "interp.seal.ref",
    profile_id: profile.profile_id,
    supported_ops: [OpStep, OpConvert, OpSeq, OpTensor],
    contracts: [
      {
        primitive_id: "seal",
        input_arity: 3,
        output_arity: 1,
        effect_kinds: ["reserve_nonce"],
        deterministic: true,
        may_fail_with: [@ct.ProtocolErrorCode::NonceAlreadyReserved],
      },
      {
        primitive_id: "commit_publish",
        input_arity: 1,
        output_arity: 1,
        effect_kinds: ["commit_log"],
        deterministic: true,
        may_fail_with: [],
      },
    ],
    rewrite_laws: [
      {
        law_id: "law.commute_disjoint",
        description: "Commute independent disjoint effects",
        required_premises: [CommutingEffects, StateDisjoint],
        allows_reorder: true,
        allows_correlation_change: false,
        allows_feedback_rewrite: false,
      },
    ],
  }

  let ref_eval = fn(
    pid : String,
    aliases : Array[String],
    inputs : Array[SemValue],
    st : StateView,
  ) -> StepOutcome {
    match pid {
      "seal" => {
        let ct_val = VDigest(sha256_utf8(inputs[0].canonical_string() + aliases[0]))
        let next = st.with_entry("sealed:" + aliases[0], ct_val)
        {
          outputs: [ct_val],
          next_state: next,
          effects: [
            {
              effect_kind: "reserve_nonce",
              resource_id: aliases[0],
              detail: "sealed",
              sequence_no: 1,
            },
          ],
          failure: Succeeded,
        }
      }
      "commit_publish" => {
        let comm = VDigest(sha256_utf8("commit:" + inputs[0].canonical_string()))
        let next = st.with_entry("latest_commit", comm)
        {
          outputs: [comm],
          next_state: next,
          effects: [
            {
              effect_kind: "commit_log",
              resource_id: "log",
              detail: "committed",
              sequence_no: 2,
            },
          ],
          failure: Succeeded,
        }
      }
      _ =>
        {
          outputs: [],
          next_state: st,
          effects: [],
          failure: Failed(@ct.ProtocolErrorCode::ForbiddenCapability, "unknown"),
        }
    }
  }

  let ref_interp = ProtocolInterpretation::new(desc, ref_eval)
  let impl_interp = ProtocolInterpretation::new(
    { ..desc, interpretation_id: "interp.seal.impl" },
    ref_eval,
  )
  let buggy_impl = ProtocolInterpretation::new(
    { ..desc, interpretation_id: "interp.seal.buggy" },
    fn(pid, aliases, inputs, st) {
      let out = ref_eval(pid, aliases, inputs, st)
      if pid == "commit_publish" {
        { ..out, outputs: [VStr("tampered-commit")] }
      } else {
        out
      }
    },
  )

  let interp_reg = InterpretationRegistry::new()
  interp_reg.register(ref_interp)
  interp_reg.register(impl_interp)
  assert_true(interp_reg.lookup("interp.seal.ref") is Some(_))

  let init_state = StateView::new(1L, 100L)
  let inputs : Array[SemValue] = [VStr("hello"), VStr("k1"), VStr("nonce1")]
  assert_eq(
    compare_interpretations(
      ref_interp,
      impl_interp,
      term,
      profile,
      reg,
      inputs,
      init_state,
    ),
    Matched,
  )
  match
    compare_interpretations(
      ref_interp,
      buggy_impl,
      term,
      profile,
      reg,
      inputs,
      init_state,
    ) {
    OutputMismatch(_, _) => ()
    _ => fail("expected OutputMismatch for divergent implementation")
  }

  // Rewrite law gating:
  // 1. Unavailable law -> UnsupportedInterpretation
  match
    check_rewrite_law(ref_interp, {
      proposal_id: "rw-1",
      law_id: "law.nonexistent",
      changes_effect_order: true,
      changes_correlation: false,
      changes_feedback: false,
      satisfied_premises: [CommutingEffects],
    }) {
    UnsupportedInterpretation(_) => ()
    _ => fail("expected UnsupportedInterpretation for missing law")
  }
  // 2. Missing required premise -> MissingPremise
  assert_eq(
    check_rewrite_law(ref_interp, {
      proposal_id: "rw-2",
      law_id: "law.commute_disjoint",
      changes_effect_order: true,
      changes_correlation: false,
      changes_feedback: false,
      satisfied_premises: [CommutingEffects], // missing StateDisjoint!
    }),
    MissingPremise("law.commute_disjoint", StateDisjoint),
  )
  // 3. Correlation change disallowed by law -> RewriteRejected
  match
    check_rewrite_law(ref_interp, {
      proposal_id: "rw-3",
      law_id: "law.commute_disjoint",
      changes_effect_order: false,
      changes_correlation: true,
      changes_feedback: false,
      satisfied_premises: [CommutingEffects, StateDisjoint],
    }) {
    RewriteRejected(_) => ()
    _ => fail("expected RewriteRejected when law forbids correlation change")
  }
  // 4. All premises satisfied under authorized law -> RewriteAccepted
  assert_eq(
    check_rewrite_law(ref_interp, {
      proposal_id: "rw-4",
      law_id: "law.commute_disjoint",
      changes_effect_order: true,
      changes_correlation: false,
      changes_feedback: false,
      satisfied_premises: [CommutingEffects, StateDisjoint],
    }),
    RewriteAccepted("law.commute_disjoint"),
  )
}

///|
test "ALG-007: current-view admission rejects stale view & expired deferred condition, re-evaluates cleanly, and reconciles uncertain provider without double effect" {
  let desc_digest = sha256_utf8("debit-op-v1")
  let profile_id = "profile.ledger.v1"

  let eval_debit = fn(view : StateView, amount : Int64, deadline : Int64) -> PreparedOperation {
    let bal = match view.get("balance") {
      Some(VInt(b)) => b
      _ => 0L
    }
    let next_bal = bal - amount
    {
      op_id: "op-debit",
      profile_id,
      description_digest: desc_digest,
      eval_view_version: view.version,
      eval_timestamp: view.timestamp,
      provisional_output: VInt(next_bal),
      publications: [("new_balance", VInt(next_bal))],
      journal: [
        ReadEntry("balance", Some(VInt(bal))),
        DeferredCond(ValidUntil(deadline)),
        WriteEntry("balance", VInt(next_bal)),
      ],
    }
  }

  let eval_view = StateView::new(1L, 10L, initial_entries=[("balance", VInt(100L))])
  let prepared = eval_debit(eval_view, 30L, 20L)

  // 1. Fresh authoritative view accepts prepared journal directly
  let auth_ok = StateView::new(1L, 15L, initial_entries=[("balance", VInt(100L))])
  match admit_prepared(auth_ok, prepared, profile_id, desc_digest) {
    Admitted(st, out, pubs, reeval) => {
      assert_eq(out, VInt(70L))
      assert_eq(st.get("balance"), Some(VInt(70L)))
      assert_eq(pubs, [("new_balance", VInt(70L))])
      assert_false(reeval)
    }
    _ => fail("expected Admitted on fresh view")
  }

  // 2. Stale view (balance mutated to 250L before admission) rejects prepared result & preserves state!
  let auth_stale = StateView::new(2L, 15L, initial_entries=[("balance", VInt(250L))])
  match admit_prepared(auth_stale, prepared, profile_id, desc_digest) {
    RejectedStaleView("balance", preserved) =>
      assert_eq(preserved.digest(), auth_stale.digest())
    _ => fail("expected RejectedStaleView")
  }

  // 3. Authoritative re-evaluation publishes ONLY its own validated result (220L, not stale 70L)
  match
    admit_or_reevaluate(
      auth_stale,
      prepared,
      profile_id,
      desc_digest,
      fn(v) { eval_debit(v, 30L, 20L) },
    ) {
    Admitted(st, out, pubs, reeval) => {
      assert_true(reeval)
      assert_eq(out, VInt(220L))
      assert_eq(st.get("balance"), Some(VInt(220L)))
      assert_eq(pubs, [("new_balance", VInt(220L))])
    }
    _ => fail("expected authoritative re-evaluation to admit fresh result")
  }

  // 4. Expired deferred condition (`timestamp = 25 > ValidUntil(20)`) rejects stale result & preserves state!
  let auth_expired = StateView::new(1L, 25L, initial_entries=[("balance", VInt(100L))])
  match admit_prepared(auth_expired, prepared, profile_id, desc_digest) {
    RejectedExpiredCondition(ValidUntil(20L), preserved) =>
      assert_eq(preserved.digest(), auth_expired.digest())
    _ => fail("expected RejectedExpiredCondition")
  }

  // 5. Uncertain native provider effect: lost ack reconciles original request; journal replay NEVER dispatches twice!
  let pj = ProviderJournal::new()
  let req : @ct.RequestIdentity = {
    request_id: "prov-req-1",
    intent_digest: sha256_utf8("sign-intent-1"),
    key_id: "k-sign-1",
    key_epoch: 1L,
  }
  let nonce : @ct.NonceIdentity = {
    key_id: "k-sign-1",
    key_epoch: 1L,
    nonce_hex: "aa11bb22cc33",
  }
  let dispatched = pj.dispatch_once(req, nonce)
  assert_eq(dispatched.dispatch_count, 1)
  let _ = pj.mark_ack_lost("prov-req-1", "transport_timeout")

  let prov_prepared : PreparedOperation = {
    op_id: "op-sign",
    profile_id,
    description_digest: desc_digest,
    eval_view_version: 1L,
    eval_timestamp: 10L,
    provisional_output: VStr("share-ref-1"),
    publications: [("share", VStr("share-ref-1"))],
    journal: [
      ProviderCall(req, nonce),
      WriteEntry("signed", VBool(true)),
    ],
  }

  // Replay while unresolved MUST reject without modifying state AND without second dispatch
  match
    admit_or_reevaluate(
      auth_ok,
      prov_prepared,
      profile_id,
      desc_digest,
      fn(_v) { prov_prepared },
      provider_journal=Some(pj),
    ) {
    RejectedProviderUnresolved("prov-req-1", preserved) =>
      assert_eq(preserved.digest(), auth_ok.digest())
    _ => fail("expected RejectedProviderUnresolved")
  }
  assert_eq(pj.lookup("prov-req-1").unwrap().dispatch_count, 1)
  assert_true(pj.is_nonce_locked(nonce))

  // A different request trying to reuse the unresolved nonce MUST be rejected
  let other_req : @ct.RequestIdentity = { ..req, request_id: "prov-req-2" }
  let stolen_nonce_rejected = try {
    let _ = pj.dispatch_once(other_req, nonce)
    false
  } catch {
    NonceLockedByOtherRequest("prov-req-1", _) => true
    _ => false
  }
  assert_true(stolen_nonce_rejected)

  // Reconciling with altered intent digest MUST fail
  let bad_reconcile = try {
    let _ = pj.reconcile(
      { ..req, intent_digest: sha256_utf8("different-intent") },
      @ct.ProviderOutcome::Resolved(sha256_utf8("sig")),
    )
    false
  } catch {
    RequestIdentityMismatch("prov-req-1") => true
    _ => false
  }
  assert_true(bad_reconcile)

  // Reconcile original request -> dispatch_count remains strictly 1, then admission succeeds!
  let reconciled = pj.reconcile(
    req,
    @ct.ProviderOutcome::Resolved(sha256_utf8("sig-ok")),
  )
  assert_eq(reconciled.dispatch_count, 1)
  match
    admit_prepared(
      auth_ok,
      prov_prepared,
      profile_id,
      desc_digest,
      provider_journal=Some(pj),
    ) {
    Admitted(st, out, _, _) => {
      assert_eq(out, VStr("share-ref-1"))
      assert_eq(st.get("signed"), Some(VBool(true)))
    }
    _ => fail("expected Admitted after provider reconciliation")
  }
}

///|
test "ALG-008: rooted trace conformance checks valid trace, altered output at first divergent step, invalid root, refuted transition, and unsupported rule" {
  let rev = sha256_utf8("signing-trace-model-v1")
  let init_state = StateView::new(0L, 0L, initial_entries=[("phase", VStr("ready"))])
  let genesis = InitWitness::create(
    "profile.trace.v1",
    rev,
    Genesis("g0"),
    init_state,
  )

  let step_fn = fn(
    rule : String,
    input : SemValue,
    hint : String,
    st : StateView,
  ) -> StepDecision {
    if hint == "missing_witness" {
      return StepUndecidable("oracle witness missing for step")
    }
    let phase = match st.get("phase") {
      Some(VStr(p)) => p
      _ => ""
    }
    match (phase, rule) {
      ("ready", "reserve") =>
        ValidStep(st.with_entry("phase", VStr("reserved")), VStr("reserved:" + input.canonical_string()))
      ("reserved", "publish") =>
        ValidStep(st.with_entry("phase", VStr("committed")), VStr("committed"))
      ("committed", "begin") =>
        ValidStep(st.with_entry("phase", VStr("pending")), VStr("pending"))
      ("pending", "finish") =>
        ValidStep(st.with_entry("phase", VStr("spent")), VStr("share:ok"))
      _ => StepRefuted("phase '" + phase + "' cannot apply rule '" + rule + "'")
    }
  }
  let observer = fn(
    rule : String,
    _input : SemValue,
    next_st : StateView,
    claimed_out : SemValue,
  ) -> Bool {
    match rule {
      "finish" =>
        next_st.get("phase") == Some(VStr("spent")) &&
        claimed_out == VStr("share:ok")
      _ => true
    }
  }

  let model = TraceModel::new(
    "profile.trace.v1",
    rev,
    "bounded-signing-decidable-v1",
    [genesis.witness_digest],
    ["reserve", "publish", "begin", "finish"],
    step_fn,
    observer,
  )

  let step1 : TraceStep = {
    step_index: 1,
    rule_label: "reserve",
    input: VStr("n1"),
    hint: "h1",
    claimed_output: VStr("reserved:" + VStr("n1").canonical_string()),
    claimed_next_state_digest: None,
  }
  let step2 : TraceStep = {
    step_index: 2,
    rule_label: "publish",
    input: VUnit,
    hint: "h2",
    claimed_output: VStr("committed"),
    claimed_next_state_digest: None,
  }
  let step3 : TraceStep = {
    step_index: 3,
    rule_label: "begin",
    input: VStr("pkg-1"),
    hint: "h3",
    claimed_output: VStr("pending"),
    claimed_next_state_digest: None,
  }
  let step4 : TraceStep = {
    step_index: 4,
    rule_label: "finish",
    input: VStr("req-1"),
    hint: "h4",
    claimed_output: VStr("share:ok"),
    claimed_next_state_digest: None,
  }

  // 1. Valid trace is accepted
  let valid_trace : ProtocolTrace = {
    trace_id: "t-valid",
    init: genesis,
    steps: [step1, step2, step3, step4],
  }
  match check_trace(model, valid_trace) {
    Accepted(4, final_st, _, frag) => {
      assert_eq(final_st.get("phase"), Some(VStr("spent")))
      assert_eq(frag, "bounded-signing-decidable-v1")
    }
    _ => fail("expected Accepted for valid trace")
  }

  // 2. Verified checkpoint derived from accepted prefix authorizes continuation trace
  let prefix_trace : ProtocolTrace = {
    trace_id: "t-prefix",
    init: genesis,
    steps: [step1, step2],
  }
  let ckpt = derive_checkpoint_witness(model, prefix_trace, "cp-2").unwrap()
  let ckpt_model = TraceModel::new(
    "profile.trace.v1",
    rev,
    "bounded-signing-decidable-v1",
    [genesis.witness_digest, ckpt.witness_digest],
    ["reserve", "publish", "begin", "finish"],
    step_fn,
    observer,
  )
  let cont_trace : ProtocolTrace = {
    trace_id: "t-cont",
    init: ckpt,
    steps: [
      { ..step3, step_index: 1 },
      { ..step4, step_index: 2 },
    ],
  }
  match check_trace(ckpt_model, cont_trace) {
    Accepted(2, final_st, _, _) =>
      assert_eq(final_st.get("phase"), Some(VStr("spent")))
    _ => fail("expected Accepted from verified checkpoint")
  }

  // 3. Altered output rejected at EXACT first divergent step (step 3)
  let altered_trace : ProtocolTrace = {
    trace_id: "t-altered",
    init: genesis,
    steps: [
      step1,
      step2,
      { ..step3, claimed_output: VStr("forged-output") },
      { ..step4, claimed_output: VStr("also-bad") },
    ],
  }
  match check_trace(model, altered_trace) {
    Refuted(3, AlteredOutput, _) => ()
    _ => fail("expected Refuted at first divergent step 3 with AlteredOutput")
  }

  // 4. Invalid / unauthorized root -> scoped refutation at step 0
  let forged_root = InitWitness::create(
    "profile.trace.v1",
    rev,
    Genesis("unauthorized"),
    StateView::new(0L, 0L, initial_entries=[("phase", VStr("pending"))]),
  )
  match check_trace(model, { trace_id: "t-bad-root", init: forged_root, steps: [] }) {
    Refuted(0, InvalidInitRoot, _) => ()
    _ => fail("expected Refuted(0, InvalidInitRoot)")
  }

  // 5. Mismatched / impossible rule transition -> scoped refutation
  let bad_rule_trace : ProtocolTrace = {
    trace_id: "t-bad-trans",
    init: genesis,
    steps: [step1, { ..step4, step_index: 2 }], // finish from reserved is impossible!
  }
  match check_trace(model, bad_rule_trace) {
    Refuted(2, RuleTransitionRefuted, _) => ()
    _ => fail("expected Refuted(2, RuleTransitionRefuted)")
  }

  // 6. Unsupported event outside decidable fragment -> Unsupported (distinct from Refuted!)
  let unsupported_trace : ProtocolTrace = {
    trace_id: "t-unsupported",
    init: genesis,
    steps: [
      step1,
      {
        step_index: 2,
        rule_label: "external_unmodeled_event",
        input: VUnit,
        hint: "h",
        claimed_output: VUnit,
        claimed_next_state_digest: None,
      },
    ],
  }
  match check_trace(model, unsupported_trace) {
    Unsupported(2, UnsupportedRule, _) => ()
    _ => fail("expected Unsupported(2, UnsupportedRule)")
  }

  // 7. Undecidable witness condition -> Unsupported(InsufficientEvidence)
  let undecidable_trace : ProtocolTrace = {
    trace_id: "t-undec",
    init: genesis,
    steps: [step1, { ..step2, hint: "missing_witness" }],
  }
  match check_trace(model, undecidable_trace) {
    Unsupported(2, InsufficientEvidence, _) => ()
    _ => fail("expected Unsupported(2, InsufficientEvidence)")
  }
}

///|
test "ALG-009: rejected & unresolved attempt observations redact private inputs and joint observer catches correlation-only difference" {
  let policy : DisclosurePolicy = {
    policy_id: "disc.public-audit.v1",
    claim_id: "claim.privacy.v1",
    observer_role: "restricted_auditor",
    allowed_fields: ["query_bucket", "status_tag", "attempt_epoch"],
    forbidden_fields: ["secret_key", "plaintext", "internal_handle"],
    retain_rejected: true,
    retain_unresolved: true,
  }
  let init_st = StateView::new(1L, 50L, initial_entries=[("committed_count", VInt(0L))])
  let rt = ObservedRuntime::new(init_st, policy)

  // 1. Rejected attempt performs a claim-relevant query before aborting:
  //    committed state MUST stay unchanged, permitted query field preserved, private inputs stripped!
  let rej_obs = rt
    .run_attempt(
      "att-1",
      "check_and_seal",
      [
        ("secret_key", "sk-top-secret"),
        ("plaintext", "private-payload"),
        ("unapproved_trace_field", "internal-ptr-0x42"),
        ("attempt_epoch", "1"),
      ],
      fn(_st) {
        RejectAttempt(
          @ct.ProtocolErrorCode::NonceAlreadyReserved,
          [("query_bucket", "bucket-A"), ("status_tag", "duplicate_nonce")],
        )
      },
    )
    .unwrap()
  assert_eq(rt.state().digest(), init_st.digest()) // Protected committed state untouched!
  assert_eq(rej_obs.outcome, RejectedAttempt(@ct.ProtocolErrorCode::NonceAlreadyReserved))
  assert_false(rej_obs.state_committed)
  assert_eq(rej_obs.get_field("query_bucket"), Some("bucket-A"))
  assert_eq(rej_obs.get_field("status_tag"), Some("duplicate_nonce"))
  assert_eq(rej_obs.get_field("secret_key"), None)
  assert_eq(rej_obs.get_field("plaintext"), None)
  assert_eq(rej_obs.get_field("unapproved_trace_field"), None)

  // 2. Unresolved attempt is also retained without mutating committed state
  let unres_obs = rt
    .run_attempt(
      "att-2",
      "remote_sign",
      [("internal_handle", "h-99"), ("attempt_epoch", "2")],
      fn(_st) {
        UnresolvedAttemptAction("provider_timeout", [("status_tag", "pending_ack")])
      },
    )
    .unwrap()
  assert_eq(rt.state().digest(), init_st.digest())
  assert_eq(unres_obs.outcome, UnresolvedAttempt("provider_timeout"))
  assert_eq(unres_obs.get_field("internal_handle"), None)
  assert_eq(unres_obs.get_field("status_tag"), Some("pending_ack"))

  // 3. Accepted attempt commits state and records observation
  let acc_obs = rt
    .run_attempt(
      "att-3",
      "commit_item",
      [("attempt_epoch", "3"), ("plaintext", "secret-2")],
      fn(st) {
        CommitAttempt(
          st.with_entry("committed_count", VInt(1L)),
          [("status_tag", "committed")],
        )
      },
    )
    .unwrap()
  assert_eq(rt.state().get("committed_count"), Some(VInt(1L)))
  assert_true(acc_obs.state_committed)
  assert_eq(rt.observations().length(), 3)
  assert_true(verify_disclosure_boundary(rt.observations(), policy))

  // 4. Correlation-only negative control: identical per-step marginals (50%/50% at step 0 & step 1),
  //    yet different joint trajectory distributions!
  let dist_correlated : HistoryDistribution = {
    label: "correlated-system",
    histories: [
      { trajectory: ["obs0", "obs0"], weight: 1L },
      { trajectory: ["obs1", "obs1"], weight: 1L },
    ],
  }
  let dist_independent : HistoryDistribution = {
    label: "independent-system",
    histories: [
      { trajectory: ["obs0", "obs0"], weight: 1L },
      { trajectory: ["obs0", "obs1"], weight: 1L },
      { trajectory: ["obs1", "obs0"], weight: 1L },
      { trajectory: ["obs1", "obs1"], weight: 1L },
    ],
  }
  // Marginals agree at EVERY single step in isolation...
  assert_true(marginals_equal(dist_correlated, dist_independent))
  // ...YET joint history comparison MUST detect the correlation-only difference (NEVER grant JointlyEquivalent)!
  match compare_history_distributions(dist_correlated, dist_independent) {
    CorrelationOnlyDifference(_, _, _, _, _) => ()
    _ => fail("expected CorrelationOnlyDifference")
  }
  // Identical joint distributions (even with scaled weights) are JointlyEquivalent
  let dist_scaled : HistoryDistribution = {
    label: "correlated-scaled",
    histories: [
      { trajectory: ["obs0", "obs0"], weight: 3L },
      { trajectory: ["obs1", "obs1"], weight: 3L },
    ],
  }
  assert_eq(
    compare_history_distributions(dist_correlated, dist_scaled),
    JointlyEquivalent,
  )
}

///|
test "ALG-010: distinguishing context rejection, stale law/context recheck, simulator binding, and ideal-privacy transfer gating" {
  let interp_id = "interp.protocol.v1"
  let interp_digest = sha256_utf8("interp-v1")
  let obs_policy_digest = sha256_utf8("obs-policy-v1")
  let laws = ["law.commute_disjoint", "law.frame_preserve"]

  // Base observation agrees between "real" and "ideal"...
  let base_ctx = AdmittedContext::new("ctx.base", "env.base", [], fn(_sys) {
    {
      label: "base",
      histories: [
        { trajectory: ["ok"], weight: 1L },
        { trajectory: ["err"], weight: 1L },
      ],
    }
  })
  // ...but admitted distinguishing context exposes a correlation difference on "real" vs "ideal"!
  let distinguishing_ctx = AdmittedContext::new(
    "ctx.replay_probe",
    "env.active",
    ["law.commute_disjoint"],
    fn(sys) {
      if sys == "real" {
        {
          label: "real-in-probe",
          histories: [
            { trajectory: ["a", "a"], weight: 1L },
            { trajectory: ["b", "b"], weight: 1L },
          ],
        }
      } else {
        {
          label: "ideal-in-probe",
          histories: [
            { trajectory: ["a", "a"], weight: 1L },
            { trajectory: ["a", "b"], weight: 1L },
            { trajectory: ["b", "a"], weight: 1L },
            { trajectory: ["b", "b"], weight: 1L },
          ],
        }
      }
    },
  )
  let equivalent_ctx = AdmittedContext::new(
    "ctx.honest_seq",
    "env.seq",
    ["law.commute_disjoint"],
    fn(_sys) {
      {
        label: "seq",
        histories: [{ trajectory: ["init", "commit"], weight: 1L }],
      }
    },
  )

  let strict_receipt : @ct.ProofReceipt = {
    package_name: "hoskinson/agentic_protocol_vocab",
    target: @ct.TargetArch::Native,
    prelude: @ct.ProofPrelude::MachineInt,
    toolchain_version: "0.1.20261126",
    solver_version: "z3-5.3.3",
    whyml_digest: "whyml-digest-1",
    candidate_digest: "cand-v030",
    dependencies: [],
    goals: [
      {
        symbol: "sim_emulation",
        goal_id: "g1",
        source_span: "replacement.mbt:1",
        verdict: @ct.ProofGoalVerdict::Proved,
        assumptions: ["IND-CCA2"],
      },
    ],
  }
  let func_ev : FunctionalEvidence = {
    evidence_id: "trace-ev-1",
    trace_digest: sha256_utf8("trace-ok"),
    fragment_name: "bounded-signing-decidable-v1",
    passed: true,
  }
  let crypto_ev : CryptographicProofEvidence = {
    proof_id: "uc-proof-1",
    assumptions: ["IND-CCA2", "FROST-EUF-CMA"],
    bound: ComputationalBound("IND-CCA2", "negl(lambda)"),
    receipt: Some(strict_receipt),
    required_prelude: Some(@ct.ProofPrelude::MachineInt),
    expected_candidate_digest: Some("cand-v030"),
  }

  // 1. Replacement agrees in base context yet fails in admitted distinguishing context -> REJECTED!
  let ctx_ids_with_probe = ["ctx.honest_seq", "ctx.replay_probe"]
  let bad_replace_claim : ReplacementClaim = {
    claim_id: "claim.replace.bad",
    claim_kind: ContextualReplacement,
    interpretation_id: interp_id,
    interpretation_digest: interp_digest,
    observation_policy_id: "obs.v1",
    observation_policy_digest: obs_policy_digest,
    admitted_context_ids: ctx_ids_with_probe,
    composition_laws: laws,
    context_law_digest: compute_context_law_digest(ctx_ids_with_probe, laws),
    assumptions: ["honest-setup"],
    bound: ExactEquivalence,
    simulator: None,
    ideal_privacy: Missing,
    functional_evidence: Some(func_ev),
    crypto_evidence: None,
  }
  match
    verify_replacement_claim(
      bad_replace_claim,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx, distinguishing_ctx],
      laws,
    ) {
    ClaimRejected(DistinguishedByAdmittedContext("ctx.replay_probe", CorrelationOnlyDifference(_, _, _, _, _))) =>
      ()
    _ => fail("expected DistinguishedByAdmittedContext with CorrelationOnlyDifference")
  }

  // 2. Valid contextual replacement passes; then mutating effect-composition laws forces recheck!
  let ctx_ids_honest = ["ctx.honest_seq"]
  let good_replace_claim : ReplacementClaim = {
    ..bad_replace_claim,
    claim_id: "claim.replace.ok",
    admitted_context_ids: ctx_ids_honest,
    context_law_digest: compute_context_law_digest(ctx_ids_honest, laws),
  }
  match
    verify_replacement_claim(
      good_replace_claim,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimAccepted(_) => ()
    _ => fail("expected ClaimAccepted for valid contextual replacement")
  }
  match
    verify_replacement_claim(
      good_replace_claim,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      ["law.commute_disjoint"], // law set changed -> stale evidence!
    ) {
    ClaimRejected(StaleEvidenceRecheckRequired(_)) => ()
    _ => fail("expected StaleEvidenceRecheckRequired after law change")
  }

  // 3. SecureEmulation rejects functional-only evidence (missing separate crypto proof) and missing simulator
  let sim : SimulatorRelation = {
    simulator_id: "sim.resource-boundary.v1",
    resource_boundary: "provider-api-v1",
    adversary_interface: "adv.static-corrupt",
    ideal_interface: "ideal.f_sign",
    regraded_observer_class: "env.regraded.admissible",
    world0_simulator_id: "sim.resource-boundary.v1",
    world1_simulator_id: "sim.resource-boundary.v1",
    established: true,
  }
  let emul_no_crypto : ReplacementClaim = {
    ..good_replace_claim,
    claim_id: "claim.emul.nocrypto",
    claim_kind: SecureEmulation,
    simulator: Some(sim),
    crypto_evidence: None,
  }
  match
    verify_replacement_claim(
      emul_no_crypto,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimRejected(MissingCryptographicEvidence(_)) => ()
    _ => fail("expected MissingCryptographicEvidence")
  }

  // 4. PrivacyTransfer rejects missing ideal-privacy premise!
  let priv_missing_premise : ReplacementClaim = {
    ..good_replace_claim,
    claim_id: "claim.priv.missing",
    claim_kind: PrivacyTransfer,
    simulator: Some(sim),
    ideal_privacy: Missing,
    crypto_evidence: Some(crypto_ev),
  }
  match
    verify_replacement_claim(
      priv_missing_premise,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimRejected(MissingIdealPrivacyPremise(_)) => ()
    _ => fail("expected MissingIdealPrivacyPremise")
  }

  // 5. PrivacyTransfer rejects challenge-dependent simulator (world0 != world1)
  let priv_bad_sim : ReplacementClaim = {
    ..priv_missing_premise,
    simulator: Some({ ..sim, world1_simulator_id: "sim.other-world1" }),
    ideal_privacy: RegradedIdealPrivacy(
      "ideal-priv-1",
      "env.regraded.admissible",
      ExactEquivalence,
    ),
  }
  match
    verify_replacement_claim(
      priv_bad_sim,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimRejected(ChallengeDependentSimulator(_)) => ()
    _ => fail("expected ChallengeDependentSimulator")
  }

  // 6. PrivacyTransfer succeeds with fixed simulator + regraded ideal privacy OR closure condition + separate evidences
  let priv_ok_regraded : ReplacementClaim = {
    ..priv_missing_premise,
    claim_id: "claim.priv.ok.regraded",
    ideal_privacy: RegradedIdealPrivacy(
      "ideal-priv-1",
      "env.regraded.admissible",
      StatisticalBound(1L, 1000000L),
    ),
  }
  match
    verify_replacement_claim(
      priv_ok_regraded,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimAccepted(_) => ()
    _ => fail("expected ClaimAccepted for PrivacyTransfer with regraded ideal privacy")
  }

  let priv_ok_closure : ReplacementClaim = {
    ..priv_missing_premise,
    claim_id: "claim.priv.ok.closure",
    ideal_privacy: ClosureConditionProof(
      "closure-proof-1",
      "sim.resource-boundary.v1",
      "env.regraded.admissible",
    ),
  }
  match
    verify_replacement_claim(
      priv_ok_closure,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimAccepted(_) => ()
    _ => fail("expected ClaimAccepted for PrivacyTransfer with closure condition")
  }
}

///|
test "pilot & sign.bind/sign.recover: threshold signing lifecycle, delayed package rejection, journal-only recovery, and single completion" {
  let n1 : @ct.NonceIdentity = {
    key_id: "frost-key-1",
    key_epoch: 1L,
    nonce_hex: "0102030405060708",
  }
  let prov = PilotSigningProvider::new([("slot_a", n1), ("slot_b_alias", n1)])
  let ctx : PilotSigningContext = {
    suite: @ct.CryptoSuite::FrostEd25519,
    session: "sess-42",
    attempt: 2,
    signer: "signer-1",
    coordinator: "coord-1",
    message: "msg-digest-abc",
    roster: "roster-v1",
    transcript: "tx-v1",
  }
  let signer = prov.reserve("slot_a", ctx, "commit-1")
  assert_eq(prov.phase_of(n1), Some(Reserved))

  // pilot.reserve: second alias resolving to same physical nonce MUST fail
  let dup_alias = try {
    let _ = prov.reserve("slot_b_alias", ctx, "commit-2")
    false
  } catch {
    NonceAlreadyReserved(n) => n == n1
    _ => false
  }
  assert_true(dup_alias)

  // pilot.publish: valid once, repeated publish fails
  signer.publish()
  assert_eq(prov.phase_of(n1), Some(Committed))
  let repeat_pub = try {
    signer.publish()
    false
  } catch {
    InvalidPhase => true
    _ => false
  }
  assert_true(repeat_pub)

  // sign.bind / pilot.bind: delayed valid-shape package from attempt 1 MUST be rejected!
  let delayed_pkg : PilotAuthenticatedPackage = {
    context: { ..ctx, attempt: 1 },
    sender: "coord-1",
    recipient: "signer-1",
    round: 2,
    commitment: "commit-1",
    package_id: "pkg-old",
  }
  let delayed_rejected = try {
    let _ = signer.begin(delayed_pkg)
    false
  } catch {
    WrongPackage => true
    _ => false
  }
  assert_true(delayed_rejected)
  assert_eq(prov.phase_of(n1), Some(Committed))

  // Valid package progresses Committed -> Pending
  let valid_pkg : PilotAuthenticatedPackage = {
    context: ctx,
    sender: "coord-1",
    recipient: "signer-1",
    round: 2,
    commitment: "commit-1",
    package_id: "pkg-current",
  }
  let _lost_req = signer.begin(valid_pkg)
  assert_eq(prov.phase_of(n1), Some(Pending))

  // sign.recover / pilot.recover: simulated crash drops `signer` & `_lost_req`, recover from journal only!
  let recovered_signer = prov.recover("slot_a", ctx)
  let restored_req = recovered_signer.restore_request()
  assert_eq(restored_req.envelope, valid_pkg)
  // Unresolved nonce MUST still reject any new reservation!
  let reuse_while_pending = try {
    let _ = prov.reserve("slot_b_alias", { ..ctx, attempt: 3 }, "commit-3")
    false
  } catch {
    NonceAlreadyReserved(_) => true
    _ => false
  }
  assert_true(reuse_while_pending)

  // pilot.finish: wrong completion fails, valid completes once (true), duplicate is no-op (false)
  let wrong_req : PilotSigningRequest = {
    nonce: n1,
    envelope: { ..valid_pkg, package_id: "pkg-wrong" },
  }
  let wrong_finish = try {
    let _ = prov.complete(wrong_req)
    false
  } catch {
    WrongPackage => true
    _ => false
  }
  assert_true(wrong_finish)
  assert_eq(recovered_signer.read_share(valid_pkg), None)

  assert_true(prov.complete(restored_req))
  assert_eq(prov.phase_of(n1), Some(Spent))
  assert_eq(recovered_signer.read_share(valid_pkg), Some("pkg-current"))
  // Duplicate completion performs no effect
  assert_false(prov.complete(restored_req))
  assert_eq(recovered_signer.read_share(valid_pkg), Some("pkg-current"))
}

///|
test "hardening: conversion cannot weaken OneUse, sequential double nonce reservation rejected, ambiguous branch notification rejected" {
  // 1. Convert attempting to launder OneUse -> Copyable MUST be rejected
  let one_use_port : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-1",
    use_policy: OneUse,
    authority_id: Some("a1"),
  }
  let laundered_port : Port = { ..one_use_port, use_policy: Copyable }
  let reg = PrimitiveRegistry::new("reg-h")
  let prof = ProtocolProfile::new(
    "prof-h",
    "r1",
    [],
    [
      {
        id: "bad_launder",
        clause_id: "c.launder",
        from: one_use_port,
        to: laundered_port,
      },
    ],
    [],
  )
  let launder_rejected = try {
    let _ = elaborate("launder", Convert("bad_launder"), prof, reg)
    false
  } catch {
    BoundaryMismatch(UsePolicyMismatch(0, OneUse, Copyable)) => true
    _ => false
  }
  assert_true(launder_rejected)

  // 2. Sequential double ReserveNonce resolving to the same physical nonce MUST be rejected
  let ct : Port = {
    wire: Ciphertext,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-1",
    use_policy: Copyable,
    authority_id: None,
  }
  reg.register({
    id: "step_nonce_1",
    clause_id: "c.sn1",
    kind: Operation,
    inputs: [],
    outputs: [ct],
    effect_slots: [ReserveNonce],
  })
  reg.register({
    id: "step_nonce_2",
    clause_id: "c.sn2",
    kind: Operation,
    inputs: [ct],
    outputs: [ct],
    effect_slots: [ReserveNonce],
  })
  let prof_seq = ProtocolProfile::new(
    "prof-seq",
    "r1",
    ["step_nonce_1", "step_nonce_2"],
    [],
    [],
  )
  let phys : @ct.NonceIdentity = {
    key_id: "k1",
    key_epoch: 1L,
    nonce_hex: "deadbeef",
  }
  let prov = EffectProvider::new(
    "prov-seq",
    [("al1", NonceRes(phys)), ("al2", NonceRes(phys))],
  )
  let seq_double_rejected = try {
    let _ = prov.admit_protocol(
      "seq-dup",
      Seq(Step("step_nonce_1", ["al1"]), Step("step_nonce_2", ["al2"])),
      prof_seq,
      reg,
    )
    false
  } catch {
    ConflictingEffects("al1", "al2", NonceRes(n)) => n == phys
    _ => false
  }
  assert_true(seq_double_rejected)

  // 3. Ambiguous same-event notification to signer on two distinct branches MUST be rejected!
  let ambig_sess : BoundedSession = {
    session_id: "ambig-branch",
    profile_id: "p1",
    profile_revision: "r1",
    registry_revision: "reg1",
    roles: ["coordinator", "signer"],
    initial_state: "s0",
    terminal_states: ["done"],
    guards: [
      { guard_id: "g1", clause_id: "c1", predicate_expr: "x == 1", description: "" },
      { guard_id: "g2", clause_id: "c2", predicate_expr: "x == 2", description: "" },
      { guard_id: "g3", clause_id: "c3", predicate_expr: "true", description: "" },
      { guard_id: "g4", clause_id: "c4", predicate_expr: "true", description: "" },
    ],
    transitions: [
      {
        clause_id: "c1",
        from_state: "s0",
        to_state: "s1",
        actor_role: "coordinator",
        recipient_roles: ["signer"],
        event_name: "same_event_label",
        guard_id: "g1",
        allowed_effects: [],
        requirement_text: "Branch 1.",
        crosses_boundary: true,
      },
      {
        clause_id: "c2",
        from_state: "s0",
        to_state: "s2",
        actor_role: "coordinator",
        recipient_roles: ["signer"],
        event_name: "same_event_label", // indistinguishable event!
        guard_id: "g2",
        allowed_effects: [],
        requirement_text: "Branch 2.",
        crosses_boundary: true,
      },
      {
        clause_id: "c3",
        from_state: "s1",
        to_state: "done",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "act_one",
        guard_id: "g3",
        allowed_effects: [],
        requirement_text: "Act one.",
        crosses_boundary: true,
      },
      {
        clause_id: "c4",
        from_state: "s2",
        to_state: "done",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "act_two",
        guard_id: "g4",
        allowed_effects: [],
        requirement_text: "Act two.",
        crosses_boundary: true,
      },
    ],
    max_steps: 5,
  }
  let ambig_rejected = try {
    let _ = project_roles(ambig_sess)
    false
  } catch {
    UninformedBranch("signer", "s0", _, _) => true
    _ => false
  }
  assert_true(ambig_rejected)
}

///|
test "hardening: ALG-007 serial reference parity, ALG-008 independent observer & state digest check, ALG-009 deny-overrides-allow, ALG-010 strict receipt gate" {
  // ALG-007 serial reference comparison
  let desc_d = sha256_utf8("serial-op")
  let prof_id = "prof.serial"
  let serial_fn = fn(v : StateView) -> PreparedOperation {
    let cur = match v.get("x") {
      Some(VInt(n)) => n
      _ => 0L
    }
    let nxt = cur + 10L
    {
      op_id: "inc",
      profile_id: prof_id,
      description_digest: desc_d,
      eval_view_version: v.version,
      eval_timestamp: v.timestamp,
      provisional_output: VInt(nxt),
      publications: [("x", VInt(nxt))],
      journal: [ReadEntry("x", Some(VInt(cur))), WriteEntry("x", VInt(nxt))],
    }
  }
  let v1 = StateView::new(1L, 1L, initial_entries=[("x", VInt(5L))])
  let v2 = StateView::new(2L, 2L, initial_entries=[("x", VInt(50L))])
  let prep_v1 = serial_fn(v1)
  let rej = admit_prepared(v2, prep_v1, prof_id, desc_d)
  assert_eq(
    compare_admission_with_serial_reference(v2, rej, serial_fn, prof_id, desc_d),
    SerialStatePreservedOnReject,
  )
  let reeval = admit_or_reevaluate(v2, prep_v1, prof_id, desc_d, serial_fn)
  assert_eq(
    compare_admission_with_serial_reference(v2, reeval, serial_fn, prof_id, desc_d),
    SerialParityOk,
  )

  // ALG-008 independent output observer failure & state digest mismatch
  let mrev = sha256_utf8("m-obs")
  let st0 = StateView::new(0L, 0L, initial_entries=[("k", VInt(1L))])
  let root = InitWitness::create("p", mrev, Genesis("g"), st0)
  let strict_model = TraceModel::new(
    "p",
    mrev,
    "frag",
    [root.witness_digest],
    ["step"],
    fn(_r, inp, _h, st) { ValidStep(st.with_entry("k", inp), inp) },
    fn(_r, _inp, _st, out) { out == VInt(2L) }, // independent observer only accepts 2L
  )
  let ind_fail_trace : ProtocolTrace = {
    trace_id: "t-ind",
    init: root,
    steps: [
      {
        step_index: 1,
        rule_label: "step",
        input: VInt(9L),
        hint: "",
        claimed_output: VInt(9L),
        claimed_next_state_digest: None,
      },
    ],
  }
  match check_trace(strict_model, ind_fail_trace) {
    Refuted(1, IndependentObservationFailed, _) => ()
    _ => fail("expected IndependentObservationFailed")
  }
  let bad_st_digest_trace : ProtocolTrace = {
    trace_id: "t-stdigest",
    init: root,
    steps: [
      {
        step_index: 1,
        rule_label: "step",
        input: VInt(2L),
        hint: "",
        claimed_output: VInt(2L),
        claimed_next_state_digest: Some(@ct.Digest32::zero()),
      },
    ],
  }
  match check_trace(strict_model, bad_st_digest_trace) {
    Refuted(1, StateDigestMismatch, _) => ()
    _ => fail("expected StateDigestMismatch")
  }

  // ALG-009 deny-overrides-allow + MarginalDifference distinct from CorrelationOnlyDifference
  let deny_wins_pol : DisclosurePolicy = {
    policy_id: "p-deny",
    claim_id: "c-deny",
    observer_role: "auditor",
    allowed_fields: ["secret_key", "tag"],
    forbidden_fields: ["secret_key"],
    retain_rejected: true,
    retain_unresolved: true,
  }
  assert_false(deny_wins_pol.permits_field("secret_key"))
  assert_true(deny_wins_pol.permits_field("tag"))

  let d_m1 : HistoryDistribution = {
    label: "m1",
    histories: [{ trajectory: ["a"], weight: 1L }],
  }
  let d_m2 : HistoryDistribution = {
    label: "m2",
    histories: [{ trajectory: ["b"], weight: 1L }],
  }
  match compare_history_distributions(d_m1, d_m2) {
    MarginalDifference(0, _, _, _, _, _) => ()
    _ => fail("expected MarginalDifference")
  }

  // ALG-010 invalid ProofReceipt (empty goals) fails replacement gate
  let bad_rcpt : @ct.ProofReceipt = {
    package_name: "p",
    target: @ct.TargetArch::Native,
    prelude: @ct.ProofPrelude::MachineInt,
    toolchain_version: "0.1.20261126",
    solver_version: "z3-5.3.3",
    whyml_digest: "w",
    candidate_digest: "c",
    dependencies: [],
    goals: [],
  }
  let ctx = AdmittedContext::new("ctx.1", "e", [], fn(_s) { d_m1 })
  let idig = sha256_utf8("i")
  let odig = sha256_utf8("o")
  let claim_bad_rcpt : ReplacementClaim = {
    claim_id: "c-bad-rcpt",
    claim_kind: SecureEmulation,
    interpretation_id: "i",
    interpretation_digest: idig,
    observation_policy_id: "o",
    observation_policy_digest: odig,
    admitted_context_ids: ["ctx.1"],
    composition_laws: [],
    context_law_digest: compute_context_law_digest(["ctx.1"], []),
    assumptions: ["a"],
    bound: ExactEquivalence,
    simulator: Some({
      simulator_id: "sim1",
      resource_boundary: "rb",
      adversary_interface: "adv",
      ideal_interface: "ideal",
      regraded_observer_class: "obs",
      world0_simulator_id: "sim1",
      world1_simulator_id: "sim1",
      established: true,
    }),
    ideal_privacy: Missing,
    functional_evidence: None,
    crypto_evidence: Some({
      proof_id: "p1",
      assumptions: ["a"],
      bound: ExactEquivalence,
      receipt: Some(bad_rcpt),
      required_prelude: Some(@ct.ProofPrelude::MachineInt),
      expected_candidate_digest: Some("c"),
    }),
  }
  match
    verify_replacement_claim(claim_bad_rcpt, "i", idig, odig, ctx, [ctx], []) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt for empty-goal ProofReceipt")
  }
}
