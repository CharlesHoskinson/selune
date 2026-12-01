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

  // 7. Explicit consumption preserves the rule (per-instance authority derived from effect alias)
  let consumed = elaborate("consume-ok", Step("seal", ["n1"]), profile, reg)
  validate_terminal_use(consumed, [])
  assert_true(
    consumed.terminal_paths[0].consumed_authorities.contains("nonce-auth@alias:n1"),
  )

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
test "ALG-003 & RB-28 (seal.admit/seal.reserve): shipped seal profile admits independent pair, atomically reserves nonces, rejects aliases/unresolved/double-spend" {
  // Directly use the SHIPPED build_seal_profile() — no private two-primitive registry workaround!
  let (profile, reg) = build_seal_profile()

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
  let phys_nonce_3 : @ct.NonceIdentity = {
    key_id: "k-art-1",
    key_epoch: 1L,
    nonce_hex: "aa0102030405060708090a0b",
  }
  let provider = EffectProvider::new(
    "prov-1",
    [
      ("job1_alias", NonceRes(phys_nonce_1)),
      ("job2_same_phys", NonceRes(phys_nonce_1)),
      ("job3_independent", NonceRes(phys_nonce_2)),
      ("job4_extra", NonceRes(phys_nonce_3)),
      ("cfg_alias_1", StateKeyRes("policy.v1")),
      ("cfg_alias_2", StateKeyRes("policy.v1")),
    ],
  )

  // 1. Two DIFFERENT labels aliasing ONE physical nonce MUST be rejected without reserving!
  let aliased_par = Tensor(
    Step("seal", ["job1_alias"]),
    Step("seal", ["job2_same_phys"]),
  )
  let aliased_rejected = try {
    let _ = provider.admit_protocol("par-alias", aliased_par, profile, reg)
    false
  } catch {
    ConflictingEffects("job1_alias", "job2_same_phys", NonceRes(n)) =>
      n == phys_nonce_1
    DuplicateOneUseAuthority(_) => true
    _ => false
  }
  assert_true(aliased_rejected)
  assert_false(provider.is_nonce_reserved(phys_nonce_1))

  // 2. Unresolved physical effect binding MUST withhold parallel admission and NOT reserve job1!
  let unresolved_par = Tensor(
    Step("seal", ["job1_alias"]),
    Step("seal", ["unbound_label"]),
  )
  let unresolved_rejected = try {
    let _ = provider.admit_protocol("par-unres", unresolved_par, profile, reg)
    false
  } catch {
    UnresolvedEffect("unbound_label") => true
    _ => false
  }
  assert_true(unresolved_rejected)
  assert_false(provider.is_nonce_reserved(phys_nonce_1))

  // 3. Shipped build_seal_profile() cleanly admits two independent seals AND atomically reserves both nonces!
  let indep_par = Tensor(
    Step("seal", ["job1_alias"]),
    Step("seal", ["job3_independent"]),
  )
  let bound = provider.admit_protocol("par-ok", indep_par, profile, reg)
  assert_eq(bound.arity(), (6, 2))
  assert_eq(bound.resolved_effects.length(), 2)
  assert_true(provider.is_nonce_reserved(phys_nonce_1))
  assert_true(provider.is_nonce_reserved(phys_nonce_2))

  // 4. Atomic reservation check (RB-28): a second admission using another alias for phys_nonce_1 MUST fail!
  let second_job_rejected = try {
    let _ = provider.admit_protocol(
      "job-2-same-nonce",
      Step("seal", ["job2_same_phys"]),
      profile,
      reg,
    )
    false
  } catch {
    NonceAlreadyReserved(n) => n == phys_nonce_1
    _ => false
  }
  assert_true(second_job_rejected)

  // 5. Shared resource authorized by profile rule (`law.read_read_commute`) IS eligible!
  let shared_reads = Tensor(
    Step("read_policy", ["cfg_alias_1"]),
    Step("read_policy", ["cfg_alias_2"]),
  )
  let bound_reads = provider.admit_protocol(
    "par-reads",
    shared_reads,
    profile,
    reg,
  )
  assert_true(
    bound_reads.authorized_shared_laws.contains("law.read_read_commute"),
  )

  // 6. seal.reserve: atomic reservation history survives simulated restart and key reimport!
  let restarted = provider.restart_with_reimported_aliases([
    ("reimported_alias", NonceRes(phys_nonce_1)),
    ("fresh_alias", NonceRes(phys_nonce_3)),
  ])
  let reuse_after_reimport = try {
    let _ = restarted.admit_protocol(
      "reuse",
      Step("seal", ["reimported_alias"]),
      profile,
      reg,
    )
    false
  } catch {
    NonceAlreadyReserved(n) => n == phys_nonce_1
    _ => false
  }
  assert_true(reuse_after_reimport)
  // Unused physical nonce still succeeds after restart
  let fresh_ok = restarted.admit_protocol(
    "fresh-after-restart",
    Step("seal", ["fresh_alias"]),
    profile,
    reg,
  )
  assert_eq(fresh_ok.arity(), (3, 1))
  assert_true(restarted.is_nonce_reserved(phys_nonce_3))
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

  // 5. RB-29 multi-step uninformed branch: role executes identical `x` on BOTH branches,
  //    then diverges to `y` vs `z` WITHOUT prior notification -> MUST BE REJECTED!
  let deep_uninformed : BoundedSession = {
    session_id: "deep-uninformed-xy-xz",
    profile_id: "prof-1",
    profile_revision: "r1",
    registry_revision: "reg1",
    roles: ["coordinator", "signer"],
    initial_state: "s0",
    terminal_states: ["done"],
    guards: [
      { guard_id: "gB1", clause_id: "c.b1", predicate_expr: "mode == \"a\"", description: "" },
      { guard_id: "gB2", clause_id: "c.b2", predicate_expr: "mode == \"b\"", description: "" },
      { guard_id: "gX", clause_id: "c.x1", predicate_expr: "true", description: "" },
      { guard_id: "gY", clause_id: "c.y", predicate_expr: "true", description: "" },
      { guard_id: "gZ", clause_id: "c.z", predicate_expr: "true", description: "" },
    ],
    transitions: [
      {
        clause_id: "c.b1",
        from_state: "s0",
        to_state: "a1",
        actor_role: "coordinator",
        recipient_roles: [],
        event_name: "branch_a",
        guard_id: "gB1",
        allowed_effects: [],
        requirement_text: "Branch A.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.b2",
        from_state: "s0",
        to_state: "b1",
        actor_role: "coordinator",
        recipient_roles: [],
        event_name: "branch_b",
        guard_id: "gB2",
        allowed_effects: [],
        requirement_text: "Branch B.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.x1",
        from_state: "a1",
        to_state: "a2",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "step_x",
        guard_id: "gX",
        allowed_effects: ["fx_x"],
        requirement_text: "Common step x on A.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.x2",
        from_state: "b1",
        to_state: "b2",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "step_x",
        guard_id: "gX",
        allowed_effects: ["fx_x"],
        requirement_text: "Common step x on B.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.y",
        from_state: "a2",
        to_state: "done",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "step_y",
        guard_id: "gY",
        allowed_effects: ["fx_y"],
        requirement_text: "Divergent step y.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.z",
        from_state: "b2",
        to_state: "done",
        actor_role: "signer",
        recipient_roles: [],
        event_name: "step_z",
        guard_id: "gZ",
        allowed_effects: ["fx_z"],
        requirement_text: "Divergent step z.",
        crosses_boundary: true,
      },
    ],
    max_steps: 6,
  }
  let deep_rejected = try {
    let _ = project_roles(deep_uninformed)
    false
  } catch {
    UninformedBranch("signer", "s0", _, _) => true
    _ => false
  }
  assert_true(deep_rejected)

  // Once coordinator sends DISTINCT notifications after `x` before `y` vs `z`, projection succeeds!
  let deep_notified : BoundedSession = {
    ..deep_uninformed,
    guards: deep_uninformed.guards +
    [
      { guard_id: "gNY", clause_id: "c.ny", predicate_expr: "true", description: "" },
      { guard_id: "gNZ", clause_id: "c.nz", predicate_expr: "true", description: "" },
    ],
    transitions: [
      deep_uninformed.transitions[0],
      deep_uninformed.transitions[1],
      deep_uninformed.transitions[2],
      deep_uninformed.transitions[3],
      {
        clause_id: "c.ny",
        from_state: "a2",
        to_state: "a3",
        actor_role: "coordinator",
        recipient_roles: ["signer"],
        event_name: "notify_y",
        guard_id: "gNY",
        allowed_effects: [],
        requirement_text: "Notify y.",
        crosses_boundary: true,
      },
      {
        clause_id: "c.nz",
        from_state: "b2",
        to_state: "b3",
        actor_role: "coordinator",
        recipient_roles: ["signer"],
        event_name: "notify_z",
        guard_id: "gNZ",
        allowed_effects: [],
        requirement_text: "Notify z.",
        crosses_boundary: true,
      },
      { ..deep_uninformed.transitions[4], from_state: "a3" },
      { ..deep_uninformed.transitions[5], from_state: "b3" },
    ],
  }
  let _ = project_roles(deep_notified)

  // Indistinguishable notification after `x` (`same_notify` on both arms) followed by `y` vs `z` MUST STILL BE REJECTED!
  let deep_same_notify : BoundedSession = {
    ..deep_notified,
    transitions: deep_notified.transitions.map(fn(t) {
      if t.clause_id == "c.ny" || t.clause_id == "c.nz" {
        { ..t, event_name: "same_notify" }
      } else {
        t
      }
    }),
  }
  let same_notify_rejected = try {
    let _ = project_roles(deep_same_notify)
    false
  } catch {
    UninformedBranch("signer", "s0", _, _) => true
    _ => false
  }
  assert_true(same_notify_rejected)
}

///|
test "ALG-005 & SOL-V030-04/RB-29: typed executable Quint guards, 4-digest binding, and complete structural verification" {
  let sess_v1 = pilot_signing_session()
  let (_, reg_v1, _, ctx_v1) = pilot_signing_projection_context()
  let ears_v1 = emit_ears_artifact(sess_v1, ctx_v1)
  let quint_v1 = emit_quint_artifact(sess_v1, ctx_v1, "phases")

  // Verify typed executable guard evaluation on concrete ModelState
  let fresh_expr = parse_guard_expr(
    "freshNonce",
    "not(nonceReserved) and not(nonceSpent)",
  )
  assert_true(fresh_expr.eval(GuardModelState::default()))
  assert_false(
    fresh_expr.eval({ ..GuardModelState::default(), nonce_reserved: true }),
  )

  // Predicate outside the supported finite typed fragment MUST be rejected!
  let unsupported_guard_rejected = try {
    let _ = parse_guard_expr("bad", "unmodeled_oracle(x) and unknownField")
    false
  } catch {
    UnsupportedGuardPredicate("bad", _) => true
    _ => false
  }
  assert_true(unsupported_guard_rejected)

  // Both artifacts share exact session, checked term, profile, registry, and revision digests
  assert_eq(ears_v1.binding.description_digest, quint_v1.binding.description_digest)
  assert_eq(
    ears_v1.binding.checked_description_digest,
    quint_v1.binding.checked_description_digest,
  )
  assert_eq(ears_v1.binding.profile_digest, quint_v1.binding.profile_digest)
  assert_eq(ears_v1.binding.registry_digest, quint_v1.binding.registry_digest)
  assert_eq(
    ears_v1.binding.artifact_revision_digest,
    quint_v1.binding.artifact_revision_digest,
  )
  assert_eq(
    verify_ears_projection(sess_v1, ctx_v1, ears_v1),
    ValidProjection(ears_v1.binding.artifact_revision_digest),
  )
  assert_eq(
    verify_quint_projection(sess_v1, ctx_v1, quint_v1),
    ValidProjection(quint_v1.binding.artifact_revision_digest),
  )

  // RB-29: Changing the primitive registry (keeping BoundedSession unchanged!) MUST advance revision & reject stale artifacts!
  let mutated_reg = PrimitiveRegistry::new("reg-v0.3.0-1")
  reg_v1.primitives.each(fn(_k, v) { mutated_reg.register(v) })
  mutated_reg.register({
    id: "extra_prim",
    clause_id: "c.extra",
    kind: Operation,
    inputs: [],
    outputs: [],
    effect_slots: [],
  })
  let ctx_mutated_reg : ProjectionContext = {
    ..ctx_v1,
    registry_digest: mutated_reg.digest(),
  }
  match verify_quint_projection(sess_v1, ctx_mutated_reg, quint_v1) {
    StaleRevision(_, _) => ()
    _ => fail("expected StaleRevision when registry digest changes")
  }
  match verify_ears_projection(sess_v1, ctx_mutated_reg, ears_v1) {
    StaleRevision(_, _) => ()
    _ => fail("expected StaleRevision for EARS when registry digest changes")
  }

  // Guard declaration change with stable clause ID advances revision & rejects stale artifacts
  let updated_guards = sess_v1.guards.map(fn(g) {
    if g.guard_id == "boundPackage" {
      {
        ..g,
        predicate_expr: g.predicate_expr + " and stepCount < 8",
      }
    } else {
      g
    }
  })
  let sess_v2 = { ..sess_v1, guards: updated_guards }
  let binding_v2 = compute_revision_binding(sess_v2, ctx_v1)
  assert_eq(binding_v2.clause_ids, ears_v1.binding.clause_ids)
  assert_true(binding_v2.description_digest != ears_v1.binding.description_digest)
  match verify_ears_projection(sess_v2, ctx_v1, ears_v1) {
    StaleRevision(_, _) => ()
    _ => fail("expected StaleRevision for stale EARS artifact")
  }
  match verify_quint_projection(sess_v2, ctx_v1, quint_v1) {
    StaleRevision(_, _) => ()
    _ => fail("expected StaleRevision for stale Quint artifact")
  }

  let quint_v2 = emit_quint_artifact(sess_v2, ctx_v1, "phases")
  let ears_v2 = emit_ears_artifact(sess_v2, ctx_v1)
  assert_eq(
    verify_quint_projection(sess_v2, ctx_v1, quint_v2),
    ValidProjection(quint_v2.binding.artifact_revision_digest),
  )
  assert_eq(
    verify_ears_projection(sess_v2, ctx_v1, ears_v2),
    ValidProjection(ears_v2.binding.artifact_revision_digest),
  )

  // SOL-V030-04 Negative Control (i): Altered active guard body in Quint & EARS -> REJECTED!
  let altered_guard_quint : QuintArtifact = {
    ..quint_v2,
    rendered_quint: quint_v2.rendered_quint.replace(
      old="pure def guard_pilot_bind(st: ModelState): bool = (((st.packageBound and st.contextValid) and (st.phase == \"committed\")) and (st.stepCount < 8))",
      new="pure def guard_pilot_bind(st: ModelState): bool = true",
    ),
  }
  assert_eq(
    verify_quint_projection(sess_v2, ctx_v1, altered_guard_quint),
    AlteredOrDroppedGuard("pilot.bind", "boundPackage"),
  )
  let altered_guard_ears : EarsArtifact = {
    ..ears_v2,
    rendered_markdown: ears_v2.rendered_markdown.replace(
      old="- executable_guard: (((st.packageBound and st.contextValid) and (st.phase == \"committed\")) and (st.stepCount < 8))",
      new="- executable_guard: true",
    ),
  }
  assert_eq(
    verify_ears_projection(sess_v2, ctx_v1, altered_guard_ears),
    AlteredOrDroppedGuard("pilot.bind", "boundPackage"),
  )

  // SOL-V030-04 Negative Control (ii): Guard attached to the WRONG clause (swapped!) -> REJECTED!
  let swapped_quint : QuintArtifact = {
    ..quint_v2,
    rendered_quint: quint_v2.rendered_quint.replace(
      old="guard_pilot_bind(st)",
      new="guard_pilot_reserve(st)",
    ),
  }
  match verify_quint_projection(sess_v2, ctx_v1, swapped_quint) {
    WrongGuardBinding("pilot.bind", _, _) => ()
    _ => fail("expected WrongGuardBinding when guard attached to wrong clause in Quint")
  }
  let swapped_ears : EarsArtifact = {
    ..ears_v2,
    rendered_markdown: ears_v2.rendered_markdown.replace(
      old="- guard: boundPackage :=",
      new="- guard: freshNonce :=",
    ),
  }
  match verify_ears_projection(sess_v2, ctx_v1, swapped_ears) {
    WrongGuardBinding("pilot.bind", "boundPackage", "freshNonce") => ()
    _ => fail("expected WrongGuardBinding when guard attached to wrong clause in EARS")
  }

  // SOL-V030-04 Negative Control (iii): Extra undocumented transition injected -> REJECTED!
  let extra_quint : QuintArtifact = {
    ..quint_v2,
    rendered_quint: quint_v2.rendered_quint.replace(
      old="  }\n}\n",
      new="    // clause: pilot.backdoor | guard: freshNonce\n    all { st.phase == \"ready\", op == \"backdoor\", after == \"spent\", guard_pilot_reserve(st) },\n  }\n}\n",
    ),
  }
  match verify_quint_projection(sess_v2, ctx_v1, extra_quint) {
    ExtraTransition(_) => ()
    _ => fail("expected ExtraTransition for undocumented Quint transition")
  }
  let extra_ears : EarsArtifact = {
    ..ears_v2,
    rendered_markdown: ears_v2.rendered_markdown +
    "### Clause: pilot.backdoor\n- transition: ready --[backdoor]--> spent (actor=provider)\n- guard: freshNonce := true\n- executable_guard: true\n- requirement: Backdoor.\n\n",
  }
  match verify_ears_projection(sess_v2, ctx_v1, extra_ears) {
    ExtraTransition(_) => ()
    _ => fail("expected ExtraTransition for undocumented EARS clause")
  }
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
test "ALG-010 & SOL-V030-03/RB-27: strict verifier proof policy, bound evidence digests, complete context coverage, and privacy-transfer gating" {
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

  let receipt_template : @ct.ProofReceipt = {
    package_name: "hoskinson/agentic_protocol_vocab",
    target: @ct.TargetArch::Native,
    prelude: @ct.ProofPrelude::MachineInt,
    toolchain_version: "0.1.20261126",
    solver_version: "z3-5.3.3",
    whyml_digest: "whyml-digest-1",
    candidate_digest: "cand-v030",
    dependencies: [],
    goals: [],
  }
  let func_ev : FunctionalEvidence = {
    evidence_id: "trace-ev-1",
    trace_digest: sha256_utf8("trace-ok"),
    fragment_name: "bounded-signing-decidable-v1",
    passed: true,
  }
  let claim_assumptions = ["IND-CCA2", "FROST-EUF-CMA"]
  let claim_bound = ComputationalBound("IND-CCA2", "negl(lambda)")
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
  let regraded_premise = RegradedIdealPrivacy(
    "ideal-priv-1",
    "env.regraded.admissible",
    StatisticalBound(1L, 1000000L),
  )
  let closure_premise = ClosureConditionProof(
    "closure-proof-1",
    "sim.resource-boundary.v1",
    "env.regraded.admissible",
  )

  // Helper to construct verifier-owned statement digest, receipt with embedded goal contract digests,
  // policy (including expected_receipt_digest), and matching evidence with ZERO detached goal_contracts.
  let make_bound_proof = fn(
    claim_stub : ReplacementClaim,
    eval_ctxs : Array[String],
    priv_opt : IdealPrivacyPremise?,
  ) -> (VerifierProofPolicy, CryptographicProofEvidence, @ct.ProofReceipt) {
    let stmt_d = canonical_claim_statement_digest(
      claim_stub,
      eval_ctxs,
      obs_policy_digest.to_hex(),
    )
    let c_sim = compute_goal_contract_digest(
      stmt_d,
      "g_sim_1",
      "sim_emulation",
      "forall env. indist(real, sim(ideal))",
    )
    let c_priv = compute_goal_contract_digest(
      stmt_d,
      "g_priv_1",
      "priv_transfer",
      "forall env. ideal_priv(regrade(env)) -> real_priv(env)",
    )
    let gcs = [("g_sim_1", c_sim), ("g_priv_1", c_priv)]
    let rcpt : @ct.ProofReceipt = {
      ..receipt_template,
      goals: [
        {
          symbol: "sim_emulation",
          goal_id: "g_sim_1",
          source_span: "replacement.mbt:1",
          verdict: @ct.ProofGoalVerdict::Proved,
          assumptions: [],
          contract_digest: c_sim,
        },
        {
          symbol: "priv_transfer",
          goal_id: "g_priv_1",
          source_span: "replacement.mbt:2",
          verdict: @ct.ProofGoalVerdict::Proved,
          assumptions: [],
          contract_digest: c_priv,
        },
      ],
    }
    let pol : VerifierProofPolicy = {
      required_prelude: @ct.ProofPrelude::MachineInt,
      expected_candidate_digest: "cand-v030",
      expected_whyml_digest: "whyml-digest-1",
      expected_statement_digest: stmt_d,
      expected_goal_ids: ["g_sim_1", "g_priv_1"],
      expected_goal_contracts: gcs,
      expected_receipt_digest: Some(canonical_proof_receipt_digest(rcpt)),
    }
    let ev : CryptographicProofEvidence = {
      proof_id: "uc-proof-1",
      statement_digest: stmt_d,
      assumptions: claim_assumptions,
      bound: claim_bound,
      simulator_id: Some(sim.simulator_id),
      privacy_premise: priv_opt,
      receipt: Some(rcpt),
    }
    (pol, ev, rcpt)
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

  // 2. SOL-V030-03: Missing declared context (declared 2 contexts, only 1 evaluated!) -> IncompleteContextCoverage!
  match
    verify_replacement_claim(
      bad_replace_claim,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
    ) {
    ClaimRejected(IncompleteContextCoverage(_)) => ()
    _ => fail("expected IncompleteContextCoverage when declared context is unevaluated")
  }

  // 3. Valid contextual replacement passes; mutating effect-composition laws forces recheck!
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
      ["law.commute_disjoint"],
    ) {
    ClaimRejected(StaleEvidenceRecheckRequired(_)) => ()
    _ => fail("expected StaleEvidenceRecheckRequired after law change")
  }

  // 4. RB-27 + SOL-V030-03 Negative & Positive Tests:
  let emul_stub : ReplacementClaim = {
    ..good_replace_claim,
    claim_id: "claim.emul.1",
    claim_kind: SecureEmulation,
    assumptions: claim_assumptions,
    bound: claim_bound,
    simulator: Some(sim),
    crypto_evidence: None,
  }
  let (verifier_policy, crypto_ev_emul, strict_receipt) = make_bound_proof(
    emul_stub,
    ctx_ids_honest,
    None,
  )
  let emul_base : ReplacementClaim = {
    ..emul_stub,
    crypto_evidence: Some(crypto_ev_emul),
  }

  // 4a. SecureEmulation with receipt: None -> REJECTED!
  let emul_no_receipt : ReplacementClaim = {
    ..emul_base,
    crypto_evidence: Some({ ..crypto_ev_emul, receipt: None }),
  }
  match
    verify_replacement_claim(
      emul_no_receipt,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(MissingCryptographicEvidence(_)) => ()
    _ => fail("expected MissingCryptographicEvidence when receipt is None")
  }

  // 4b. Receipt with a Disproved goal -> REJECTED BOTH when proof_policy is omitted AND when supplied!
  let disproved_receipt : @ct.ProofReceipt = {
    ..strict_receipt,
    goals: [
      { ..strict_receipt.goals[0], verdict: @ct.ProofGoalVerdict::Disproved },
    ],
  }
  let emul_disproved : ReplacementClaim = {
    ..emul_base,
    crypto_evidence: Some({ ..crypto_ev_emul, receipt: Some(disproved_receipt) }),
  }
  match
    verify_replacement_claim(
      emul_disproved,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=None,
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt when proof_policy omitted")
  }
  match
    verify_replacement_claim(
      emul_disproved,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt for Disproved goal")
  }

  // 4c. Receipt proving only sibling goal (missing g_priv_1) -> REJECTED by expected_goal_ids!
  let partial_receipt : @ct.ProofReceipt = {
    ..strict_receipt,
    goals: [strict_receipt.goals[0]],
  }
  let emul_partial : ReplacementClaim = {
    ..emul_base,
    crypto_evidence: Some({ ..crypto_ev_emul, receipt: Some(partial_receipt) }),
  }
  match
    verify_replacement_claim(
      emul_partial,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt when expected goal ID is missing")
  }

  // 4d. Mismatched assumptions, bound, or simulator_id -> REJECTED (EvidenceBindingMismatch)!
  let emul_bad_assump : ReplacementClaim = {
    ..emul_base,
    crypto_evidence: Some({ ..crypto_ev_emul, assumptions: ["WEAKER-ASSUMP"] }),
  }
  match
    verify_replacement_claim(
      emul_bad_assump,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(EvidenceBindingMismatch(_)) => ()
    _ => fail("expected EvidenceBindingMismatch for mismatched assumptions")
  }
  let emul_bad_bound : ReplacementClaim = {
    ..emul_base,
    crypto_evidence: Some({ ..crypto_ev_emul, bound: ExactEquivalence }),
  }
  match
    verify_replacement_claim(
      emul_bad_bound,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(EvidenceBindingMismatch(_)) => ()
    _ => fail("expected EvidenceBindingMismatch for mismatched bound")
  }
  let emul_bad_sim : ReplacementClaim = {
    ..emul_base,
    crypto_evidence: Some({ ..crypto_ev_emul, simulator_id: Some("sim.other") }),
  }
  match
    verify_replacement_claim(
      emul_bad_sim,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(EvidenceBindingMismatch(_)) => ()
    _ => fail("expected EvidenceBindingMismatch for mismatched simulator_id")
  }

  // 4e. Claim digest MUST change when functional or cryptographic evidence changes!
  assert_true(emul_base.digest() != emul_no_receipt.digest())
  assert_true(emul_base.digest() != emul_disproved.digest())
  let emul_diff_func : ReplacementClaim = {
    ..emul_base,
    functional_evidence: Some({ ..func_ev, trace_digest: sha256_utf8("other-trace") }),
  }
  assert_true(emul_base.digest() != emul_diff_func.digest())

  // 4f. Valid SecureEmulation with strict verifier statement & goal-contract policy passes!
  match
    verify_replacement_claim(
      emul_base,
      interp_id,
      interp_digest,
      obs_policy_digest,
      base_ctx,
      [equivalent_ctx],
      laws,
      proof_policy=Some(verifier_policy),
    ) {
    ClaimAccepted(d) => assert_eq(d, emul_base.digest())
    _ => fail("expected ClaimAccepted for strictly proved SecureEmulation")
  }

  // 5. PrivacyTransfer rejects missing ideal-privacy premise & challenge-dependent simulator!
  let priv_missing_premise : ReplacementClaim = {
    ..emul_base,
    claim_id: "claim.priv.missing",
    claim_kind: PrivacyTransfer,
    ideal_privacy: Missing,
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
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(MissingIdealPrivacyPremise(_)) => ()
    _ => fail("expected MissingIdealPrivacyPremise")
  }
  let priv_bad_sim : ReplacementClaim = {
    ..priv_missing_premise,
    simulator: Some({ ..sim, world1_simulator_id: "sim.other-world1" }),
    ideal_privacy: regraded_premise,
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
      proof_policy=Some(verifier_policy),
    ) {
    ClaimRejected(ChallengeDependentSimulator(_)) => ()
    _ => fail("expected ChallengeDependentSimulator")
  }

  // 6. PrivacyTransfer succeeds with fixed simulator + bound regraded ideal privacy OR closure proof!
  let priv_regraded_stub : ReplacementClaim = {
    ..priv_missing_premise,
    claim_id: "claim.priv.ok.regraded",
    ideal_privacy: regraded_premise,
    crypto_evidence: None,
  }
  let (pol_regraded, ev_regraded, _) = make_bound_proof(
    priv_regraded_stub,
    ctx_ids_honest,
    Some(regraded_premise),
  )
  let priv_ok_regraded : ReplacementClaim = {
    ..priv_regraded_stub,
    crypto_evidence: Some(ev_regraded),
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
      proof_policy=Some(pol_regraded),
    ) {
    ClaimAccepted(d) => assert_eq(d, priv_ok_regraded.digest())
    _ => fail("expected ClaimAccepted for PrivacyTransfer with regraded ideal privacy")
  }

  let priv_closure_stub : ReplacementClaim = {
    ..priv_missing_premise,
    claim_id: "claim.priv.ok.closure",
    ideal_privacy: closure_premise,
    crypto_evidence: None,
  }
  let (pol_closure, ev_closure, _) = make_bound_proof(
    priv_closure_stub,
    ctx_ids_honest,
    Some(closure_premise),
  )
  let priv_ok_closure : ReplacementClaim = {
    ..priv_closure_stub,
    crypto_evidence: Some(ev_closure),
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
      proof_policy=Some(pol_closure),
    ) {
    ClaimAccepted(d) => assert_eq(d, priv_ok_closure.digest())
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
test "hardening & RB-28: conversion policy invariance, multiset double-spend rejection, sequential double nonce rejection, ambiguous notification" {
  // 1. Convert attempting to weaken OneUse -> Copyable OR forge Copyable -> OneUse MUST be rejected
  let one_use_port : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-1",
    use_policy: OneUse,
    authority_id: Some("a1"),
  }
  let base_copyable : Port = {
    ..one_use_port,
    wire: Ciphertext,
    use_policy: Copyable,
    authority_id: None,
  }
  let laundered_port : Port = { ..one_use_port, use_policy: Copyable }
  let reg = PrimitiveRegistry::new("reg-h")
  reg.register({
    id: "spend_a1",
    clause_id: "c.spend",
    kind: Consume,
    inputs: [one_use_port],
    outputs: [],
    effect_slots: [],
  })
  reg.register({
    id: "mint_a1",
    clause_id: "c.mint",
    kind: Operation,
    inputs: [base_copyable],
    outputs: [one_use_port],
    effect_slots: [],
  })
  let prof = ProtocolProfile::new(
    "prof-h",
    "r1",
    ["spend_a1", "mint_a1"],
    [
      {
        id: "bad_launder",
        clause_id: "c.launder",
        from: one_use_port,
        to: laundered_port,
      },
      {
        id: "bad_forge_oneuse",
        clause_id: "c.forge",
        from: base_copyable,
        to: one_use_port,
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

  // RB-28 exact repro 1: Seq(Copy(base), Tensor(Seq(Convert, spend), Seq(Convert, spend))) MUST BE REJECTED!
  let double_spend_via_conv = Seq(
    Copy(base_copyable),
    Tensor(
      Seq(Convert("bad_forge_oneuse"), Step("spend_a1", [])),
      Seq(Convert("bad_forge_oneuse"), Step("spend_a1", [])),
    ),
  )
  let conv_double_spend_rejected = try {
    let _ = elaborate("rb28-conv", double_spend_via_conv, prof, reg)
    false
  } catch {
    BoundaryMismatch(UsePolicyMismatch(0, Copyable, OneUse)) => true
    _ => false
  }
  assert_true(conv_double_spend_rejected)

  // RB-28 exact repro 2: Multiset authority tracking catches double spend even via a minting primitive!
  let double_spend_via_mint = Seq(
    Copy(base_copyable),
    Tensor(
      Seq(Step("mint_a1", []), Step("spend_a1", [])),
      Seq(Step("mint_a1", []), Step("spend_a1", [])),
    ),
  )
  let multiset_double_spend_rejected = try {
    let _ = elaborate("rb28-multiset", double_spend_via_mint, prof, reg)
    false
  } catch {
    DuplicateOneUseAuthority("a1") => true
    _ => false
  }
  assert_true(multiset_double_spend_rejected)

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
      { guard_id: "g1", clause_id: "c1", predicate_expr: "mode == \"a\"", description: "" },
      { guard_id: "g2", clause_id: "c2", predicate_expr: "mode == \"b\"", description: "" },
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
        event_name: "same_event_label",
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
test "hardening & RB-29/Note-10: independent serial reference parity + divergence, trace sequence index, overflow-free Int64 weights, strict receipt gate" {
  // RB-29: Independent direct serial reference evaluator (does NOT call admit_prepared!)
  let desc_d = sha256_utf8("serial-op")
  let prof_id = "prof.serial"
  let prepare_inc = fn(v : StateView) -> PreparedOperation {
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
  // Independent serial reference computing directly on authoritative StateView
  let independent_serial_ref = fn(v : StateView) -> SerialReferenceOutcome {
    match v.get("x") {
      Some(VInt(cur)) => {
        let nxt = cur + 10L
        let next_st : StateView = {
          version: v.version + 1L,
          timestamp: v.timestamp,
          entries: v.with_entry("x", VInt(nxt)).entries,
        }
        SerialCommitted(next_st, VInt(nxt), [("x", VInt(nxt))])
      }
      _ => SerialRejected(v, "missing x")
    }
  }
  let v1 = StateView::new(1L, 1L, initial_entries=[("x", VInt(5L))])
  let v2 = StateView::new(2L, 2L, initial_entries=[("x", VInt(50L))])
  let prep_v1 = prepare_inc(v1)
  let rej = admit_prepared(v2, prep_v1, prof_id, desc_d)
  assert_eq(
    compare_admission_with_serial_reference(v2, rej, independent_serial_ref),
    SerialStatePreservedOnReject,
  )
  let reeval = admit_or_reevaluate(v2, prep_v1, prof_id, desc_d, prepare_inc)
  assert_eq(
    compare_admission_with_serial_reference(v2, reeval, independent_serial_ref),
    SerialParityOk,
  )
  // RB-29 negative test: buggy prepared op (+11L) disagrees with independent serial reference (+10L) -> SerialParityDiverged!
  let buggy_prep : PreparedOperation = {
    op_id: "buggy-inc",
    profile_id: prof_id,
    description_digest: desc_d,
    eval_view_version: v2.version,
    eval_timestamp: v2.timestamp,
    provisional_output: VInt(61L),
    publications: [("x", VInt(61L))],
    journal: [ReadEntry("x", Some(VInt(50L))), WriteEntry("x", VInt(61L))],
  }
  let buggy_admitted = admit_prepared(v2, buggy_prep, prof_id, desc_d)
  match
    compare_admission_with_serial_reference(
      v2,
      buggy_admitted,
      independent_serial_ref,
    ) {
    SerialParityDiverged(_) => ()
    _ => fail("expected SerialParityDiverged when admitted result differs from independent serial reference")
  }

  // ALG-008 + Note 10: independent observer, state digest mismatch, AND exact divergent index on step-sequence error!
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
    fn(_r, _inp, _st, out) { out == VInt(2L) },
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
  // Note 10: step 2 carries forged step_index 99 -> MUST report divergent position 2 (NOT 99)!
  let bad_seq_trace : ProtocolTrace = {
    trace_id: "t-bad-seq",
    init: root,
    steps: [
      {
        step_index: 1,
        rule_label: "step",
        input: VInt(2L),
        hint: "",
        claimed_output: VInt(2L),
        claimed_next_state_digest: None,
      },
      {
        step_index: 99,
        rule_label: "step",
        input: VInt(2L),
        hint: "",
        claimed_output: VInt(2L),
        claimed_next_state_digest: None,
      },
    ],
  }
  match check_trace(strict_model, bad_seq_trace) {
    Refuted(2, InvalidStepSequence, _) => ()
    _ => fail("expected Refuted(2, InvalidStepSequence) reporting exact divergent step index")
  }

  // ALG-009 + Note 10: deny-overrides-allow, MarginalDifference, AND overflow-free Int64 weights!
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

  let huge_w = 4000000000000000000L
  let huge_a : HistoryDistribution = {
    label: "huge-a",
    histories: [
      { trajectory: ["a", "a"], weight: huge_w },
      { trajectory: ["b", "b"], weight: huge_w },
    ],
  }
  let huge_b : HistoryDistribution = {
    label: "huge-b",
    histories: [
      { trajectory: ["a", "a"], weight: 1L },
      { trajectory: ["b", "b"], weight: 1L },
    ],
  }
  assert_true(marginals_equal(huge_a, huge_b))
  assert_eq(compare_history_distributions(huge_a, huge_b), JointlyEquivalent)

  // Checked Int64 sum overflow returns InvalidDistribution instead of wrapping negative!
  let overflow_dist : HistoryDistribution = {
    label: "overflow",
    histories: [
      { trajectory: ["a"], weight: 6000000000000000000L },
      { trajectory: ["b"], weight: 6000000000000000000L },
    ],
  }
  match compare_history_distributions(overflow_dist, huge_b) {
    InvalidDistribution(_) => ()
    _ => fail("expected InvalidDistribution on Int64 weight sum overflow")
  }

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

  // ALG-010 empty-goal ProofReceipt fails strict verifier gate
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
  let claim_bad_rcpt_stub : ReplacementClaim = {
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
    crypto_evidence: None,
  }
  let stmt_bad_rcpt = canonical_claim_statement_digest(
    claim_bad_rcpt_stub,
    ["ctx.1"],
    odig.to_hex(),
  )
  let cd_g1 = compute_goal_contract_digest(stmt_bad_rcpt, "g1", "sym", "c")
  let claim_bad_rcpt : ReplacementClaim = {
    ..claim_bad_rcpt_stub,
    crypto_evidence: Some({
      proof_id: "p1",
      statement_digest: stmt_bad_rcpt,
      assumptions: ["a"],
      bound: ExactEquivalence,
      simulator_id: Some("sim1"),
      privacy_premise: None,
      receipt: Some(bad_rcpt),
    }),
  }
  let pol : VerifierProofPolicy = {
    required_prelude: @ct.ProofPrelude::MachineInt,
    expected_candidate_digest: "c",
    expected_whyml_digest: "w",
    expected_statement_digest: stmt_bad_rcpt,
    expected_goal_ids: ["g1"],
    expected_goal_contracts: [("g1", cd_g1)],
    expected_receipt_digest: None,
  }
  match
    verify_replacement_claim(
      claim_bad_rcpt,
      "i",
      idig,
      odig,
      ctx,
      [ctx],
      [],
      proof_policy=Some(pol),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt for empty-goal ProofReceipt")
  }
}

///|
test "R2+R3 SOL-V030-03 & m27-5: embedded receipt goal contract digests, receipt digest pinning, statement binding, and extra sibling rejection" {
  let interp_id = "interp.r2.v1"
  let interp_d = sha256_utf8("interp-r2")
  let obs_d = sha256_utf8("obs-r2")
  let laws = ["law.frame"]
  let ctx_ok = AdmittedContext::new("ctx.r2", "env.r2", laws, fn(_s) {
    { label: "r2", histories: [{ trajectory: ["ok"], weight: 1L }] }
  })
  let sim : SimulatorRelation = {
    simulator_id: "sim.r2",
    resource_boundary: "rb.r2",
    adversary_interface: "adv.r2",
    ideal_interface: "ideal.r2",
    regraded_observer_class: "env.regraded",
    world0_simulator_id: "sim.r2",
    world1_simulator_id: "sim.r2",
    established: true,
  }
  let base_stub : ReplacementClaim = {
    claim_id: "claim.r2.emul",
    claim_kind: SecureEmulation,
    interpretation_id: interp_id,
    interpretation_digest: interp_d,
    observation_policy_id: "obs.r2",
    observation_policy_digest: obs_d,
    admitted_context_ids: ["ctx.r2"],
    composition_laws: laws,
    context_law_digest: compute_context_law_digest(["ctx.r2"], laws),
    assumptions: ["IND-CCA2"],
    bound: StatisticalBound(1L, 1000L),
    simulator: Some(sim),
    ideal_privacy: Missing,
    functional_evidence: None,
    crypto_evidence: None,
  }
  let stmt_d = canonical_claim_statement_digest(
    base_stub,
    ["ctx.r2"],
    obs_d.to_hex(),
  )
  assert_true(is_valid_sha256_hex(stmt_d))
  let cd_emul = compute_goal_contract_digest(
    stmt_d,
    "g_emul",
    "thm_emul",
    "emul(real, sim(ideal)) <= 1/1000",
  )
  let rcpt : @ct.ProofReceipt = {
    package_name: "hoskinson/agentic_protocol_vocab",
    target: @ct.TargetArch::Native,
    prelude: @ct.ProofPrelude::MachineInt,
    toolchain_version: "0.1.20261126",
    solver_version: "z3-5.3.3",
    whyml_digest: "whyml-r2-pinned",
    candidate_digest: "cand-r2",
    dependencies: [],
    goals: [
      {
        symbol: "thm_emul",
        goal_id: "g_emul",
        source_span: "r2.mbt:10",
        verdict: @ct.ProofGoalVerdict::Proved,
        assumptions: [],
        contract_digest: cd_emul,
      },
    ],
  }
  let rcpt_digest = canonical_proof_receipt_digest(rcpt)
  assert_true(is_valid_sha256_hex(rcpt_digest))
  let pol : VerifierProofPolicy = {
    required_prelude: @ct.ProofPrelude::MachineInt,
    expected_candidate_digest: "cand-r2",
    expected_whyml_digest: "whyml-r2-pinned",
    expected_statement_digest: stmt_d,
    expected_goal_ids: ["g_emul"],
    expected_goal_contracts: [("g_emul", cd_emul)],
    expected_receipt_digest: Some(rcpt_digest),
  }
  let pol_unpinned_rd : VerifierProofPolicy = { ..pol, expected_receipt_digest: None }
  let ev_ok : CryptographicProofEvidence = {
    proof_id: "pf.r2",
    statement_digest: stmt_d,
    assumptions: ["IND-CCA2"],
    bound: StatisticalBound(1L, 1000L),
    simulator_id: Some("sim.r2"),
    privacy_premise: None,
    receipt: Some(rcpt),
  }
  let claim_ok : ReplacementClaim = { ..base_stub, crypto_evidence: Some(ev_ok) }
  match
    verify_replacement_claim(
      claim_ok,
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol),
    ) {
    ClaimAccepted(_) => ()
    _ => fail("expected ClaimAccepted for verifier-pinned statement & embedded receipt goal contracts")
  }

  // (a) Claim bound differs from verifier-pinned expected_statement_digest EVEN WITH matching goal labels & matching evidence metadata -> REJECTED!
  let weaker_bound = StatisticalBound(1L, 10L)
  let claim_swapped_bound : ReplacementClaim = {
    ..claim_ok,
    bound: weaker_bound,
    crypto_evidence: Some({ ..ev_ok, bound: weaker_bound }),
  }
  match
    verify_replacement_claim(
      claim_swapped_bound,
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol),
    ) {
    ClaimRejected(StatementBindingMismatch(_)) => ()
    _ => fail("expected StatementBindingMismatch when claim bound differs from verifier-pinned statement digest")
  }

  // (b) SOL-V030-03 Round-3 core test: mutating g.contract_digest DIRECTLY inside rcpt.goals
  //     is REJECTED even when expected_receipt_digest is None (and changes canonical_proof_receipt_digest)!
  let wrong_cd = compute_goal_contract_digest(
    stmt_d,
    "g_emul",
    "thm_emul",
    "trivial_true",
  )
  let rcpt_mut_cd : @ct.ProofReceipt = {
    ..rcpt,
    goals: [{ ..rcpt.goals[0], contract_digest: wrong_cd }],
  }
  assert_true(canonical_proof_receipt_digest(rcpt_mut_cd) != rcpt_digest)
  assert_false(
    rcpt_mut_cd.is_strictly_proved_for_goal_contracts(
      @ct.ProofPrelude::MachineInt,
      "cand-r2",
      [("g_emul", cd_emul)],
    ),
  )
  let claim_wrong_contract : ReplacementClaim = {
    ..claim_ok,
    crypto_evidence: Some({ ..ev_ok, receipt: Some(rcpt_mut_cd) }),
  }
  match
    verify_replacement_claim(
      claim_wrong_contract,
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol_unpinned_rd),
    ) {
    ClaimRejected(GoalContractMismatch("g_emul", _, _)) => ()
    _ => fail("expected GoalContractMismatch when receipt goal contract_digest is mutated")
  }
  // And with pinned expected_receipt_digest, receipt tampering is ALSO rejected by receipt digest check!
  match
    verify_replacement_claim(
      claim_wrong_contract,
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt when pinned expected_receipt_digest mismatches")
  }

  // (c) Receipt with mismatched whyml_digest -> REJECTED!
  let claim_bad_whyml : ReplacementClaim = {
    ..claim_ok,
    crypto_evidence: Some({
      ..ev_ok,
      receipt: Some({ ..rcpt, whyml_digest: "whyml-other" }),
    }),
  }
  match
    verify_replacement_claim(
      claim_bad_whyml,
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol_unpinned_rd),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt when whyml_digest disagrees with policy")
  }

  // (d) Kill Fable's surviving mutant m27-5-verdict & extra-goal check:
  //     extra sibling goal with Unknown, Disproved, OR even unexpected Proved -> ALL REJECTED!
  let extra_cd = compute_goal_contract_digest(stmt_d, "g_extra", "helper", "h")
  let rcpt_unknown_sibling : @ct.ProofReceipt = {
    ..rcpt,
    goals: rcpt.goals +
    [
      {
        symbol: "helper_lemma",
        goal_id: "g_extra_sibling",
        source_span: "r2.mbt:99",
        verdict: @ct.ProofGoalVerdict::Unknown,
        assumptions: [],
        contract_digest: extra_cd,
      },
    ],
  }
  match
    verify_replacement_claim(
      {
        ..claim_ok,
        crypto_evidence: Some({ ..ev_ok, receipt: Some(rcpt_unknown_sibling) }),
      },
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol_unpinned_rd),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt for extra sibling goal with verdict Unknown (m27-5)")
  }
  let rcpt_disproved_sibling : @ct.ProofReceipt = {
    ..rcpt,
    goals: rcpt.goals +
    [
      {
        symbol: "helper_lemma",
        goal_id: "g_extra_sibling",
        source_span: "r2.mbt:99",
        verdict: @ct.ProofGoalVerdict::Disproved,
        assumptions: [],
        contract_digest: extra_cd,
      },
    ],
  }
  match
    verify_replacement_claim(
      {
        ..claim_ok,
        crypto_evidence: Some({ ..ev_ok, receipt: Some(rcpt_disproved_sibling) }),
      },
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol_unpinned_rd),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt for extra sibling goal with verdict Disproved (m27-5)")
  }
  let rcpt_extra_proved : @ct.ProofReceipt = {
    ..rcpt,
    goals: rcpt.goals +
    [
      {
        symbol: "helper_lemma",
        goal_id: "g_extra_sibling",
        source_span: "r2.mbt:99",
        verdict: @ct.ProofGoalVerdict::Proved,
        assumptions: [],
        contract_digest: extra_cd,
      },
    ],
  }
  match
    verify_replacement_claim(
      {
        ..claim_ok,
        crypto_evidence: Some({ ..ev_ok, receipt: Some(rcpt_extra_proved) }),
      },
      interp_id,
      interp_d,
      obs_d,
      ctx_ok,
      [ctx_ok],
      laws,
      proof_policy=Some(pol_unpinned_rd),
    ) {
    ClaimRejected(InvalidProofReceipt(_)) => ()
    _ => fail("expected InvalidProofReceipt for unexpected extra Proved goal in receipt")
  }
}

///|
test "R2 RB-29 Part A & B: PrimitiveKind/ceiling/clause_id digest coverage, ProjectionContext digest enforcement, and recipient/direction/branching uninformed-branch rejection" {
  // Part A.1: Fable's exact RB-29 A repro — changing pilot_bind_finish.kind Consume -> AuthorizedRetire with SAME revision string!
  let sess = pilot_signing_session()
  let (prof, reg, checked, ctx) = pilot_signing_projection_context()
  let b0 = compute_revision_binding(sess, ctx)
  let reg2 = PrimitiveRegistry::new(reg.revision)
  reg.primitives.each(fn(_k, v) {
    if v.id == "pilot_bind_finish" {
      reg2.register({ ..v, kind: AuthorizedRetire })
    } else {
      reg2.register(v)
    }
  })
  assert_true(reg2.digest() != reg.digest())
  let term = Seq(
    Step("pilot_reserve_publish", ["pilot_slot"]),
    Step("pilot_bind_finish", []),
  )
  let checked2 = elaborate("pilot-threshold-signing", term, prof, reg2)
  assert_true(checked2.description_digest != checked.description_digest)
  let ctx2 = ProjectionContext::from_checked(checked2, prof, reg2)
  let b2 = compute_revision_binding(sess, ctx2)
  assert_true(b2.artifact_revision_digest != b0.artifact_revision_digest)

  // Part A.2: ProjectionContext::from_checked MUST reject mismatched registry or profile even with SAME revision string!
  let mismatched_reg_rejected = try {
    let _ = ProjectionContext::from_checked(checked, prof, reg2)
    false
  } catch {
    RevisionBindingMismatch(_) => true
    _ => false
  }
  assert_true(mismatched_reg_rejected)

  // Part A.3: Changing profile ceiling OR conversion clause_id MUST change ProtocolProfile::digest and be rejected by from_checked!
  let prof_ceiling = ProtocolProfile::new(
    prof.profile_id,
    prof.revision,
    prof.allowed_primitives,
    [],
    [],
    ceiling={ ..@ct.ResourceCeiling::default_v030(), max_depth: 3 },
  )
  assert_true(prof_ceiling.digest() != prof.digest())
  let mismatched_prof_rejected = try {
    let _ = ProjectionContext::from_checked(checked, prof_ceiling, reg)
    false
  } catch {
    RevisionBindingMismatch(_) => true
    _ => false
  }
  assert_true(mismatched_prof_rejected)

  let p_a : Port = {
    wire: Ciphertext,
    suite: @ct.CryptoSuite::Sha256,
    domain: "d",
    role: "r1",
    context: "c1",
    use_policy: Copyable,
    authority_id: None,
  }
  let p_b : Port = { ..p_a, role: "r2" }
  let prof_conv_a = ProtocolProfile::new(
    "p-conv",
    "r1",
    [],
    [{ id: "c1", clause_id: "clause.A", from: p_a, to: p_b }],
    [],
  )
  let prof_conv_b = ProtocolProfile::new(
    "p-conv",
    "r1",
    [],
    [{ id: "c1", clause_id: "clause.B", from: p_a, to: p_b }],
    [],
  )
  assert_true(prof_conv_a.digest() != prof_conv_b.digest())

  // Kill mutants m29-3/4/5 directly in wbtest: mutating each of checked_desc, profile_digest, registry_digest MUST change artifact_revision_digest!
  let b_mut_checked = compute_revision_binding(sess, {
    ..ctx,
    checked_description_digest: sha256_utf8("mut-checked"),
  })
  let b_mut_prof = compute_revision_binding(sess, {
    ..ctx,
    profile_digest: sha256_utf8("mut-prof"),
  })
  let b_mut_reg = compute_revision_binding(sess, {
    ..ctx,
    registry_digest: sha256_utf8("mut-reg"),
  })
  assert_true(b_mut_checked.artifact_revision_digest != b0.artifact_revision_digest)
  assert_true(b_mut_prof.artifact_revision_digest != b0.artifact_revision_digest)
  assert_true(b_mut_reg.artifact_revision_digest != b0.artifact_revision_digest)

  // Part B: Fable's exact probe RB-29 recipients tests!
  let mk_t = fn(
    clause : String,
    from_s : String,
    to_s : String,
    actor : String,
    rcpts : Array[String],
    ev : String,
  ) -> GlobalTransition {
    {
      clause_id: clause,
      from_state: from_s,
      to_state: to_s,
      actor_role: actor,
      recipient_roles: rcpts,
      event_name: ev,
      guard_id: "gT",
      allowed_effects: [],
      requirement_text: clause,
      crosses_boundary: true,
    }
  }
  let g_true : GuardDecl = {
    guard_id: "gT",
    clause_id: "g",
    predicate_expr: "true",
    description: "",
  }

  // B.1: uninformed `si` sends `x` to `au` on branch a vs `co` on branch b -> REJECTED!
  let sess_diff_rcpt : BoundedSession = {
    session_id: "rb29-diff-rcpt",
    profile_id: "p",
    profile_revision: "r1",
    registry_revision: "reg1",
    roles: ["co", "si", "au"],
    initial_state: "s0",
    terminal_states: ["done"],
    guards: [g_true],
    transitions: [
      mk_t("b1", "s0", "a1", "co", ["au"], "pick_a"),
      mk_t("b2", "s0", "b1", "co", ["au"], "pick_b"),
      mk_t("xa", "a1", "done", "si", ["au"], "x"),
      mk_t("xb", "b1", "done", "si", ["co"], "x"),
    ],
    max_steps: 8,
  }
  let diff_rcpt_rejected = try {
    let _ = project_roles(sess_diff_rcpt)
    false
  } catch {
    UninformedBranch("si", "s0", _, _) => true
    _ => false
  }
  assert_true(diff_rcpt_rejected)

  // B.2: uninformed `si` does Local `x` on branch a vs Send(["au"]) `x` on branch b -> REJECTED!
  let sess_local_vs_send : BoundedSession = {
    ..sess_diff_rcpt,
    session_id: "rb29-local-vs-send",
    transitions: [
      mk_t("b1", "s0", "a1", "co", ["au"], "pick_a"),
      mk_t("b2", "s0", "b1", "co", ["au"], "pick_b"),
      mk_t("xa", "a1", "done", "si", [], "x"),
      mk_t("xb", "b1", "done", "si", ["au"], "x"),
    ],
  }
  let local_vs_send_rejected = try {
    let _ = project_roles(sess_local_vs_send)
    false
  } catch {
    UninformedBranch("si", "s0", _, _) => true
    _ => false
  }
  assert_true(local_vs_send_rejected)

  // B.3: Branching-time check (P29.2e): `si` chooses `y|z` after `x` on branch a vs `x` fixing `y` or `z` on branch b -> REJECTED!
  let sess_branching : BoundedSession = {
    ..sess_diff_rcpt,
    session_id: "rb29-branching-time",
    transitions: [
      mk_t("b1", "s0", "a1", "co", ["au"], "pick_a"),
      mk_t("b2", "s0", "b1", "co", ["au"], "pick_b"),
      mk_t("xa", "a1", "a2", "si", [], "x"),
      mk_t("ya", "a2", "done", "si", [], "y"),
      mk_t("za", "a2", "done", "si", [], "z"),
      mk_t("xb1", "b1", "b2y", "si", [], "x"),
      mk_t("yb", "b2y", "done", "si", [], "y"),
      mk_t("xb2", "b1", "b2z", "si", [], "x"),
      mk_t("zb", "b2z", "done", "si", [], "z"),
    ],
  }
  let branching_rejected = try {
    let _ = project_roles(sess_branching)
    false
  } catch {
    UninformedBranch("si", "s0", _, _) => true
    _ => false
  }
  assert_true(branching_rejected)
}

///|
test "R2 RB-28 new defects 1-3: non-NonceRes fail-closed, case-insensitive nonce hex collision, forbidden ReserveNonce parallel rule" {
  let (profile, reg) = build_seal_profile()

  // Defect 1: ReserveNonce slot bound to StateKeyRes MUST fail closed (never admit silently)!
  let prov_mismatch = EffectProvider::new("prov-d1", [
    ("notnonce", StateKeyRes("policy.v1")),
  ])
  let type_mismatch_rejected = try {
    let _ = prov_mismatch.admit_protocol(
      "job-non-nonce",
      Step("seal", ["notnonce"]),
      profile,
      reg,
    )
    false
  } catch {
    EffectResourceTypeMismatch("notnonce", ReserveNonce, StateKeyRes("policy.v1")) =>
      true
    _ => false
  }
  assert_true(type_mismatch_rejected)

  // Defect 2: Uppercase vs lowercase hex for the SAME physical nonce bytes MUST collide in Tensor AND sequentially!
  let n_lower : @ct.NonceIdentity = {
    key_id: "k-case",
    key_epoch: 1L,
    nonce_hex: "aa0102030405060708090a0b",
  }
  let n_upper : @ct.NonceIdentity = {
    key_id: "k-case",
    key_epoch: 1L,
    nonce_hex: "AA0102030405060708090A0B",
  }
  assert_eq(nonce_identity_key(n_lower), nonce_identity_key(n_upper))
  let prov_case = EffectProvider::new("prov-d2", [
    ("a_low", NonceRes(n_lower)),
    ("a_up", NonceRes(n_upper)),
  ])
  let tensor_case_rejected = try {
    let _ = prov_case.admit_protocol(
      "par-case",
      Tensor(Step("seal", ["a_low"]), Step("seal", ["a_up"])),
      profile,
      reg,
    )
    false
  } catch {
    ConflictingEffects("a_low", "a_up", _) => true
    DuplicateOneUseAuthority(_) => true
    _ => false
  }
  assert_true(tensor_case_rejected)
  // First admission succeeds and reserves canonical lowercase key; second admission with uppercase alias MUST fail!
  let _ = prov_case.admit_protocol("seq-low", Step("seal", ["a_low"]), profile, reg)
  assert_true(prov_case.is_nonce_reserved(n_upper))
  let seq_case_rejected = try {
    let _ = prov_case.admit_protocol("seq-up", Step("seal", ["a_up"]), profile, reg)
    false
  } catch {
    NonceAlreadyReserved(_) => true
    _ => false
  }
  assert_true(seq_case_rejected)

  // Defect 3: ProtocolProfile::new MUST reject any rule allowing parallel ReserveNonce on the same resource!
  let bad_rule_rejected = try {
    let _ = ProtocolProfile::new(
      "prof-bad-nonce-law",
      "r1",
      ["seal"],
      [],
      [
        {
          law_id: "law.illegal_double_nonce",
          left_kind: ReserveNonce,
          right_kind: ReserveNonce,
          allow_same_resource: true,
        },
      ],
    )
    false
  } catch {
    ForbiddenParallelRule("law.illegal_double_nonce") => true
    _ => false
  }
  assert_true(bad_rule_rejected)
}

///|
test "R2 Note 10 overflow mutant killers: 2^62 cross-product MarginalDifference and same-horizon sum overflow" {
  // Kills m10-obs-overflow: 4 * 2^62 == 0 and 8 * 2^62 == 0 in 64-bit wraparound arithmetic!
  let t : Int64 = 4611686018427387904L // 2^62
  let a : HistoryDistribution = {
    label: "A",
    histories: [
      { trajectory: ["x"], weight: 4L },
      { trajectory: ["y"], weight: t - 4L },
    ],
  }
  let b : HistoryDistribution = {
    label: "B",
    histories: [
      { trajectory: ["x"], weight: 8L },
      { trajectory: ["y"], weight: t - 8L },
    ],
  }
  assert_false(marginals_equal(a, b))
  match compare_history_distributions(a, b) {
    MarginalDifference(0, "x", 4L, ta, 8L, tb) => {
      assert_eq(ta, t)
      assert_eq(tb, t)
    }
    _ => fail("expected MarginalDifference on 2^62 cross-product overflow control")
  }

  // Kills m10-obs-sum-guard: SAME horizon (1) on both sides so InvalidDistribution MUST come from sum-overflow guard!
  let sum_ovf : HistoryDistribution = {
    label: "sum-ovf-h1",
    histories: [
      { trajectory: ["x"], weight: 6000000000000000000L },
      { trajectory: ["y"], weight: 6000000000000000000L },
    ],
  }
  let peer_h1 : HistoryDistribution = {
    label: "peer-h1",
    histories: [
      { trajectory: ["x"], weight: 1L },
      { trajectory: ["y"], weight: 1L },
    ],
  }
  assert_false(marginals_equal(sum_ovf, peer_h1))
  match compare_history_distributions(sum_ovf, peer_h1) {
    InvalidDistribution(msg) => assert_true(msg.contains("overflow"))
    _ => fail("expected InvalidDistribution(overflow) on same-horizon 6e18+6e18 sum overflow")
  }
}

///|
test "R3 Fable Note 5: tagged Option authority_id and map-key digest injectivity" {
  // 1. Port.authority_id: None vs Some("") MUST produce distinct canonical strings!
  let p_none : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: "ctx-1",
    use_policy: OneUse,
    authority_id: None,
  }
  let p_empty : Port = { ..p_none, authority_id: Some("") }
  assert_true(p_none.canonical_string() != p_empty.canonical_string())

  // 2. PrimitiveRegistry::digest encodes sorted map key `k` alongside each entry
  let decl : PrimitiveDecl = {
    id: "p1",
    clause_id: "c1",
    kind: Operation,
    inputs: [],
    outputs: [],
    effect_slots: [],
  }
  let r1 = PrimitiveRegistry::new("rev1")
  r1.primitives.set("key_a", decl)
  let r2 = PrimitiveRegistry::new("rev1")
  r2.primitives.set("key_b", decl)
  assert_true(r1.digest() != r2.digest())

  // 3. ProtocolProfile::digest encodes sorted map key `k` alongside each conversion entry
  let conv : ConversionDecl = {
    id: "conv1",
    clause_id: "cc1",
    from: p_none,
    to: { ..p_none, role: "auditor" },
  }
  let prof1 = ProtocolProfile::new("prof", "rev1", [], [], [])
  prof1.conversions.set("ckey_a", conv)
  let prof2 = ProtocolProfile::new("prof", "rev1", [], [], [])
  prof2.conversions.set("ckey_b", conv)
  assert_true(prof1.digest() != prof2.digest())
}
