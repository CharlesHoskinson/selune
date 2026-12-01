///|
/// Blackbox public-API integration tests verifying external consumers can use
/// `hoskinson/agentic_protocol_vocab` end-to-end across all 4 targets (`native`,
/// `wasm`, `wasm-gc`, `js`) with bit-for-bit identical digests.

///|
test "blackbox: cross-target deterministic digests and end-to-end vocabulary pipeline" {
  let (profile, reg) = @agentic_protocol_vocab.build_seal_profile()
  let term = @agentic_protocol_vocab.ProtocolTerm::Seq(
    Step("seal", ["n1"]),
    Seq(Convert("conv_writer_to_publisher"), Step("commit_publish", [])),
  )
  let checked = @agentic_protocol_vocab.elaborate(
    "blackbox-seal-commit",
    term,
    profile,
    reg,
  )
  @agentic_protocol_vocab.validate_terminal_use(checked, [])

  let phys : @ct.NonceIdentity = {
    key_id: "k-bb-1",
    key_epoch: 1L,
    nonce_hex: "00112233445566778899aabb",
  }
  let prov = @agentic_protocol_vocab.EffectProvider::new("prov-bb", [
    ("n1", NonceRes(phys)),
  ])
  let bound = prov.admit_protocol("blackbox-seal-commit", term, profile, reg)
  assert_eq(bound.arity(), (3, 1))
  assert_eq(bound.resolved_effects.length(), 1)
  assert_true(prov.is_nonce_reserved(phys))

  let sess = @agentic_protocol_vocab.pilot_signing_session()
  let (_, _, _, proj_ctx) = @agentic_protocol_vocab.pilot_signing_projection_context()
  let proj = @agentic_protocol_vocab.project_roles(sess)
  assert_eq(proj.reachable_clause_ids.length(), 5)
  let ears = @agentic_protocol_vocab.emit_ears_artifact(sess, proj_ctx)
  let quint = @agentic_protocol_vocab.emit_quint_artifact(
    sess,
    proj_ctx,
    "phases",
  )
  assert_eq(
    @agentic_protocol_vocab.verify_ears_projection(sess, proj_ctx, ears),
    ValidProjection(ears.binding.artifact_revision_digest),
  )
  assert_eq(
    @agentic_protocol_vocab.verify_quint_projection(sess, proj_ctx, quint),
    ValidProjection(quint.binding.artifact_revision_digest),
  )
  // Digest length and determinism check across all 4 targets
  assert_eq(ears.binding.artifact_revision_digest.to_hex().length(), 64)
  assert_eq(
    ears.binding.artifact_revision_digest,
    quint.binding.artifact_revision_digest,
  )
  assert_eq(
    bound.binding_digest.to_hex(),
    "5745d6e507a1f654925be75004d0ba9a1777d11c6a86a3dc58fb0d2b903b1650",
  )
  assert_eq(
    ears.binding.artifact_revision_digest.to_hex(),
    "8fc6dfad5ebf92573c5ea588457df61a82b4a6e7a1b8b0ddfd6be132500cd79c",
  )
}

///|
test "blackbox SOL-V030-03: embedded receipt goal contract_digest is mandatory and rejects mutation" {
  let interp_d = @agentic_protocol_vocab.sha256_utf8("bb-interp")
  let obs_d = @agentic_protocol_vocab.sha256_utf8("bb-obs")
  let ctx = @agentic_protocol_vocab.AdmittedContext::new(
    "ctx.bb",
    "env.bb",
    ["law.frame"],
    fn(_s) { { label: "bb", histories: [{ trajectory: ["ok"], weight: 1L }] } },
  )
  let sim : @agentic_protocol_vocab.SimulatorRelation = {
    simulator_id: "sim.bb",
    resource_boundary: "rb.bb",
    adversary_interface: "adv.bb",
    ideal_interface: "ideal.bb",
    regraded_observer_class: "obs.bb",
    world0_simulator_id: "sim.bb",
    world1_simulator_id: "sim.bb",
    established: true,
  }
  let stub : @agentic_protocol_vocab.ReplacementClaim = {
    claim_id: "claim.bb.emul",
    claim_kind: SecureEmulation,
    interpretation_id: "interp.bb",
    interpretation_digest: interp_d,
    observation_policy_id: "obs.bb",
    observation_policy_digest: obs_d,
    admitted_context_ids: ["ctx.bb"],
    composition_laws: ["law.frame"],
    context_law_digest: @agentic_protocol_vocab.compute_context_law_digest(
      ["ctx.bb"],
      ["law.frame"],
    ),
    assumptions: ["IND-CCA2"],
    bound: ExactEquivalence,
    simulator: Some(sim),
    ideal_privacy: Missing,
    functional_evidence: None,
    crypto_evidence: None,
  }
  let stmt_d = @agentic_protocol_vocab.canonical_claim_statement_digest(
    stub,
    ["ctx.bb"],
    obs_d.to_hex(),
  )
  let cd = @agentic_protocol_vocab.compute_goal_contract_digest(
    stmt_d,
    "g_bb",
    "sym_bb",
    "emul(real, sim(ideal))",
  )
  let rcpt : @ct.ProofReceipt = {
    package_name: "hoskinson/agentic_protocol_vocab",
    target: @ct.TargetArch::Native,
    prelude: @ct.ProofPrelude::MachineInt,
    toolchain_version: "0.1.20261126",
    solver_version: "z3-5.3.3",
    whyml_digest: "whyml-bb",
    candidate_digest: "cand-bb",
    dependencies: [],
    goals: [
      {
        symbol: "sym_bb",
        goal_id: "g_bb",
        source_span: "bb.mbt:1",
        verdict: @ct.ProofGoalVerdict::Proved,
        assumptions: [],
        contract_digest: cd,
      },
    ],
  }
  let pol : @agentic_protocol_vocab.VerifierProofPolicy = {
    required_prelude: @ct.ProofPrelude::MachineInt,
    expected_candidate_digest: "cand-bb",
    expected_whyml_digest: "whyml-bb",
    expected_statement_digest: stmt_d,
    expected_goal_ids: ["g_bb"],
    expected_goal_contracts: [("g_bb", cd)],
    expected_receipt_digest: Some(
      @agentic_protocol_vocab.canonical_proof_receipt_digest(rcpt),
    ),
  }
  let ev : @agentic_protocol_vocab.CryptographicProofEvidence = {
    proof_id: "pf.bb",
    statement_digest: stmt_d,
    assumptions: ["IND-CCA2"],
    bound: ExactEquivalence,
    simulator_id: Some("sim.bb"),
    privacy_premise: None,
    receipt: Some(rcpt),
  }
  match
    @agentic_protocol_vocab.verify_replacement_claim(
      { ..stub, crypto_evidence: Some(ev) },
      "interp.bb",
      interp_d,
      obs_d,
      ctx,
      [ctx],
      ["law.frame"],
      proof_policy=Some(pol),
    ) {
    ClaimAccepted(_) => ()
    _ => fail("expected ClaimAccepted for blackbox embedded contract_digest")
  }
  // Mutating g.contract_digest inside rcpt.goals MUST be rejected even without expected_receipt_digest!
  let bad_cd = @agentic_protocol_vocab.compute_goal_contract_digest(
    stmt_d,
    "g_bb",
    "sym_bb",
    "mutated_contract",
  )
  let bad_rcpt : @ct.ProofReceipt = {
    ..rcpt,
    goals: [{ ..rcpt.goals[0], contract_digest: bad_cd }],
  }
  match
    @agentic_protocol_vocab.verify_replacement_claim(
      { ..stub, crypto_evidence: Some({ ..ev, receipt: Some(bad_rcpt) }) },
      "interp.bb",
      interp_d,
      obs_d,
      ctx,
      [ctx],
      ["law.frame"],
      proof_policy=Some({ ..pol, expected_receipt_digest: None }),
    ) {
    ClaimRejected(GoalContractMismatch("g_bb", _, _)) => ()
    _ => fail("expected GoalContractMismatch when embedded goal contract_digest is mutated")
  }
}
