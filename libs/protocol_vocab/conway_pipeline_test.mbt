///|
/// Blackbox cross-target determinism and conformance tests for Cardano Conway
/// STS & CIP-1694 governance protocol vocabulary bindings (`CLG-001`..`CLG-024`,
/// `ALG-001`..`ALG-008`, closing `H-04` / `CLG-023`).

///|
test "conway_pipeline: all 24 clauses CLG-001..CLG-024 bound without gaps or duplicates" {
  let bindings = @agentic_protocol_vocab.conway_clause_bindings()
  assert_eq(bindings.length(), 24)
  for idx = 1; idx <= 24; idx = idx + 1 {
    let cid = if idx < 10 {
      "CLG-00" + idx.to_string()
    } else {
      "CLG-0" + idx.to_string()
    }
    match @agentic_protocol_vocab.lookup_conway_clause_binding(cid) {
      Some(b) => {
        assert_eq(b.clause_id, cid)
        assert_true(b.stage.length() > 0)
        assert_true(b.primitive_or_rule.length() > 0)
        assert_true(b.summary.length() > 0)
      }
      None => fail("missing Conway protocol_vocab binding for " + cid)
    }
  }
}

///|
test "conway_pipeline: Phase2Valid, Phase2Invalid, and CIP-1694 Epoch pipelines elaborate and bind cleanly" {
  let (prof, reg) = @agentic_protocol_vocab.build_conway_ledger_profile(
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
  )
  let prov = @agentic_protocol_vocab.build_conway_effect_provider(
    "conway-sts-provider",
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
    1L,
    "tx-001",
  )

  // 1. Phase2Valid 6-step pipeline (Pre-CERTS UTXOW -> CERTS -> GOV -> UTXOW -> UTXO Fee Settle)
  let valid_bound = prov.admit_protocol(
    "conway-valid-tx-mainnet",
    @agentic_protocol_vocab.conway_valid_tx_protocol_term(),
    prof,
    reg,
  )
  assert_eq(valid_bound.arity(), (4, 2))
  assert_true(
    @agentic_protocol_vocab.is_valid_sha256_hex(
      valid_bound.binding_digest.to_hex(),
    ),
  )

  // 2. Phase2Invalid 3-step collateral-only pipeline (zero cert/gov write slots)
  let collat_bound = prov.admit_protocol(
    "conway-phase2-invalid-mainnet",
    @agentic_protocol_vocab.conway_phase2_invalid_protocol_term(),
    prof,
    reg,
  )
  assert_eq(collat_bound.arity(), (3, 2))
  assert_true(
    @agentic_protocol_vocab.is_valid_sha256_hex(
      collat_bound.binding_digest.to_hex(),
    ),
  )

  // 3. CIP-1694 Epoch 3-step pipeline (RATIFY -> ENACT -> EPOCH)
  let epoch_bound = prov.admit_protocol(
    "conway-epoch-mainnet",
    @agentic_protocol_vocab.conway_epoch_protocol_term(),
    prof,
    reg,
  )
  assert_eq(epoch_bound.arity(), (2, 1))
  assert_true(
    @agentic_protocol_vocab.is_valid_sha256_hex(
      epoch_bound.binding_digest.to_hex(),
    ),
  )

  // 4. Negative check: disabling allow_phase2_invalid fails closed on collateral settlement
  let (strict_prof, strict_reg) = @agentic_protocol_vocab.build_conway_ledger_profile(
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
    allow_phase2_invalid=false,
  )
  let mut rejected = false
  try {
    let _ = @agentic_protocol_vocab.elaborate(
      "conway-phase2-invalid-disallowed",
      @agentic_protocol_vocab.conway_phase2_invalid_protocol_term(),
      strict_prof,
      strict_reg,
    )
  } catch {
    _ => rejected = true
  }
  assert_true(rejected)

  // 5. Cross-target determinism: identical binding digest on re-elaboration
  let (prof2, reg2) = @agentic_protocol_vocab.build_conway_ledger_profile(
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
  )
  let prov2 = @agentic_protocol_vocab.build_conway_effect_provider(
    "conway-sts-provider",
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
    1L,
    "tx-001",
  )
  let valid_bound2 = prov2.admit_protocol(
    "conway-valid-tx-mainnet",
    @agentic_protocol_vocab.conway_valid_tx_protocol_term(),
    prof2,
    reg2,
  )
  assert_eq(valid_bound.binding_digest, valid_bound2.binding_digest)
}

///|
test "conway_pipeline: revision-bound EARS/Quint projections and ALG-008 trace conformance" {
  let session = @agentic_protocol_vocab.conway_ledger_session(
    network=@agentic_protocol_vocab.ConwayNetwork::Mainnet,
  )
  let (_, _, _, ctx) = @agentic_protocol_vocab.conway_ledger_projection_context(
    network=@agentic_protocol_vocab.ConwayNetwork::Mainnet,
  )
  let ears = @agentic_protocol_vocab.emit_ears_artifact(session, ctx)
  let quint = @agentic_protocol_vocab.emit_quint_artifact(
    session,
    ctx,
    "cardano_conway_projected",
  )
  match @agentic_protocol_vocab.verify_ears_projection(session, ctx, ears) {
    @agentic_protocol_vocab.ProjectionVerifyResult::ValidProjection(d) =>
      assert_eq(d, ears.binding.artifact_revision_digest)
    _ => fail("expected ValidProjection for Conway EARS artifact")
  }
  match @agentic_protocol_vocab.verify_quint_projection(session, ctx, quint) {
    @agentic_protocol_vocab.ProjectionVerifyResult::ValidProjection(d) =>
      assert_eq(d, quint.binding.artifact_revision_digest)
    _ => fail("expected ValidProjection for Conway Quint artifact")
  }

  // Rooted ALG-008 trace model exercises valid tx, collateral, tag mismatch, and epoch boundary
  let genesis = @agentic_protocol_vocab.conway_trace_genesis_state(
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
    10000L,
    1000L,
    500L,
  )
  let profile_id = @agentic_protocol_vocab.ConwayNetwork::Mainnet.default_profile_id()
  let rev_enc = @agentic_protocol_vocab.CanonicalEncoder::new("conway-trace-rev")
  rev_enc.field("version", "v0.3.0")
  let rev = rev_enc.digest()
  let init_wit = @agentic_protocol_vocab.InitWitness::create(
    profile_id,
    rev,
    @agentic_protocol_vocab.RootKind::Genesis("conway-mainnet-genesis"),
    genesis,
  )
  let model = @agentic_protocol_vocab.conway_ledger_trace_model(
    @agentic_protocol_vocab.ConwayNetwork::Mainnet,
    profile_id,
    rev,
    [init_wit.witness_digest],
  )
  let trace : @agentic_protocol_vocab.ProtocolTrace = {
    trace_id: "conway-e2e-trace-1",
    init: init_wit,
    steps: [
      {
        step_index: 1,
        rule_label: "apply_valid_tx",
        input: @agentic_protocol_vocab.SemValue::VList([
          @agentic_protocol_vocab.SemValue::VInt(20L),
          @agentic_protocol_vocab.SemValue::VInt(150L),
          @agentic_protocol_vocab.SemValue::VInt(25L),
        ]),
        hint: "phase2_valid",
        claimed_output: @agentic_protocol_vocab.SemValue::VInt(20L),
        claimed_next_state_digest: None,
      },
      {
        step_index: 2,
        rule_label: "apply_phase2_invalid",
        input: @agentic_protocol_vocab.SemValue::VList([
          @agentic_protocol_vocab.SemValue::VBool(false),
          @agentic_protocol_vocab.SemValue::VBool(false),
          @agentic_protocol_vocab.SemValue::VInt(50L),
        ]),
        hint: "collateral_only",
        claimed_output: @agentic_protocol_vocab.SemValue::VInt(70L),
        claimed_next_state_digest: None,
      },
      {
        step_index: 3,
        rule_label: "reject_tag_mismatch",
        input: @agentic_protocol_vocab.SemValue::VList([
          @agentic_protocol_vocab.SemValue::VBool(false),
          @agentic_protocol_vocab.SemValue::VBool(true),
        ]),
        hint: "mismatch",
        claimed_output: @agentic_protocol_vocab.SemValue::VBool(false),
        claimed_next_state_digest: None,
      },
      {
        step_index: 4,
        rule_label: "ratify_enact_epoch",
        input: @agentic_protocol_vocab.SemValue::VList([
          @agentic_protocol_vocab.SemValue::VInt(600L),
          @agentic_protocol_vocab.SemValue::VInt(600L),
          @agentic_protocol_vocab.SemValue::VInt(1L),
          @agentic_protocol_vocab.SemValue::VInt(2L),
          @agentic_protocol_vocab.SemValue::VInt(1L),
        ]),
        hint: "enact",
        claimed_output: @agentic_protocol_vocab.SemValue::VInt(2L),
        claimed_next_state_digest: None,
      },
    ],
  }
  match @agentic_protocol_vocab.check_trace(model, trace) {
    @agentic_protocol_vocab.TraceVerdict::Accepted(n, final_st, _, frag) => {
      assert_eq(n, 4)
      assert_eq(frag, "cardano-conway-sts-v1")
      assert_eq(
        final_st.get("phase"),
        Some(@agentic_protocol_vocab.SemValue::VStr("epoch_reconciled")),
      )
      assert_eq(
        final_st.get("treasury"),
        Some(@agentic_protocol_vocab.SemValue::VInt(1025L)),
      )
      assert_eq(
        final_st.get("donations"),
        Some(@agentic_protocol_vocab.SemValue::VInt(0L)),
      )
    }
    _ => fail("expected Accepted for clean Conway STS trace")
  }

  // Negative trace controls: double delaying action and zero-denom ratification rejected
  let bad_delay_trace : @agentic_protocol_vocab.ProtocolTrace = {
    ..trace,
    trace_id: "conway-bad-delaying-trace",
    steps: [
      {
        step_index: 1,
        rule_label: "ratify_enact_epoch",
        input: @agentic_protocol_vocab.SemValue::VList([
          @agentic_protocol_vocab.SemValue::VInt(600L),
          @agentic_protocol_vocab.SemValue::VInt(600L),
          @agentic_protocol_vocab.SemValue::VInt(1L),
          @agentic_protocol_vocab.SemValue::VInt(2L),
          @agentic_protocol_vocab.SemValue::VInt(2L),
        ]),
        hint: "enact",
        claimed_output: @agentic_protocol_vocab.SemValue::VInt(2L),
        claimed_next_state_digest: None,
      },
    ],
  }
  match @agentic_protocol_vocab.check_trace(model, bad_delay_trace) {
    @agentic_protocol_vocab.TraceVerdict::Refuted(
      1,
      @agentic_protocol_vocab.RefutationKind::RuleTransitionRefuted,
      _,
    ) => ()
    _ => fail("expected Refuted(1, RuleTransitionRefuted) when delaying_cnt == 2")
  }

  let bad_zero_denom_trace : @agentic_protocol_vocab.ProtocolTrace = {
    ..trace,
    trace_id: "conway-bad-zero-denom-trace",
    steps: [
      {
        step_index: 1,
        rule_label: "ratify_enact_epoch",
        input: @agentic_protocol_vocab.SemValue::VList([
          @agentic_protocol_vocab.SemValue::VInt(0L),
          @agentic_protocol_vocab.SemValue::VInt(0L),
          @agentic_protocol_vocab.SemValue::VInt(1L),
          @agentic_protocol_vocab.SemValue::VInt(2L),
          @agentic_protocol_vocab.SemValue::VInt(0L),
        ]),
        hint: "enact",
        claimed_output: @agentic_protocol_vocab.SemValue::VInt(2L),
        claimed_next_state_digest: None,
      },
    ],
  }
  match @agentic_protocol_vocab.check_trace(model, bad_zero_denom_trace) {
    @agentic_protocol_vocab.TraceVerdict::Refuted(
      1,
      @agentic_protocol_vocab.RefutationKind::RuleTransitionRefuted,
      _,
    ) => ()
    _ => fail("expected Refuted(1, RuleTransitionRefuted) when enacting with zero denominator")
  }
}
