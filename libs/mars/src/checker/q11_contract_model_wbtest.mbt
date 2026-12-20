///|
/// Comprehensive Positive & Negative Executable Test Suite for ALL 28 Requirements
/// `Q11-01`..`Q11-28` (Errata E4 & E5) (`libs/mars/src/checker/q11_contract_model_wbtest.mbt`).

///|
let q11_t_tree : String = "1111111122222222333333334444444455555555"

///|
let q11_t_dig1 : String = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
let q11_t_dig2 : String = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

///|
let q11_t_chk : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
let q11_t_tc : String = "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
fn q11_mk_witness_json(
  row_id : String,
  wkind : String,
  prov : WitnessProvenance,
  concrete : String,
  premises : Array[String],
  item_kind? : WitnessItemKind? = None,
  proposition? : String = "",
  premise_propositions? : Array[(String, String)] = [],
) -> String {
  match
    create_q11_witness_receipt_v2(
      row_id~,
      witness_kind=wkind,
      provenance=prov,
      concrete_value=concrete,
      covered_premises=premises,
      item_kind~,
      proposition~,
      premise_propositions~,
      tree_oid=q11_t_tree,
      checker_digest=q11_t_chk,
      toolchain_digest=q11_t_tc,
      issuer={ id: "mars-witness-lane", role: @ev.BackendLane },
      receipt_provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "check-witness", row_id],
        host: "tyr",
      },
    ) {
    Ok(r) => r.to_canonical_json()
    Err(e) => abort("q11_mk_witness_json failed: " + e)
  }
}

///|
test "Q11-01..Q11-05: propositional witness requirements, exemptions, provenance, and negative controls" {
  // Q11-01 acceptance: assumed program-value proposition with witness Receipt accepted while staying L0
  let w_prop = q11_mk_witness_json(
    "A_val_bounds",
    Q11_WITNESS_KIND_ITEM,
    PrototypeRuntime,
    "amount = 100",
    [],
    item_kind=Some(AssumedProgramValueProp),
    proposition="amount > 0 && amount <= 1000",
  )
  let r01_pos = check_item_witness(
    {
      row_id: "A_val_bounds",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "amount > 0 && amount <= 1000",
      witness_receipt_json: Some(w_prop),
    },
    expected_tree=q11_t_tree,
  )
  assert_true(r01_pos.ok)
  assert_eq(r01_pos.verdict, Passed)
  assert_eq(r01_pos.effective_level, L0)
  assert_eq(r01_pos.provenance, Some(PrototypeRuntime))
  // Q11-01 negative: missing witness Receipt rejected
  let r01_neg = check_item_witness(
    {
      row_id: "A_val_bounds",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "amount > 0 && amount <= 1000",
      witness_receipt_json: None,
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r01_neg.ok)
  assert_eq(r01_neg.verdict, Failed)
  assert_eq(r01_neg.rejection_code, "missing-witness-receipt")

  // Q11-02 acceptance & negative: foreign contract precondition witness
  let w_fc = q11_mk_witness_json(
    "FC_secp256k1_mul",
    Q11_WITNESS_KIND_ITEM,
    FormalInhabitation,
    "ptr_valid = true, limbs = 100",
    [],
    item_kind=Some(ForeignContractItem),
    proposition="ptr_valid && limbs < 2^29",
  )
  let r02_pos = check_item_witness(
    {
      row_id: "FC_secp256k1_mul",
      item_kind: ForeignContractItem,
      states_program_value_prop: false,
      proposition: "ptr_valid && limbs < 2^29",
      witness_receipt_json: Some(w_fc),
    },
    expected_tree=q11_t_tree,
  )
  assert_true(r02_pos.ok)
  assert_eq(r02_pos.provenance, Some(FormalInhabitation))
  let r02_neg = check_item_witness(
    {
      row_id: "FC_secp256k1_mul",
      item_kind: ForeignContractItem,
      states_program_value_prop: false,
      proposition: "ptr_valid && limbs < 2^29",
      witness_receipt_json: None,
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r02_neg.ok)
  assert_eq(r02_neg.rejection_code, "missing-witness-receipt")

  // Q11-03 acceptance & negative: proof_axiomatized item witness
  let w_ax = q11_mk_witness_json(
    "AX_limb_lemma",
    Q11_WITNESS_KIND_ITEM,
    FormalInhabitation,
    "limbs = [1,0,0,0,0]",
    [],
    item_kind=Some(ProofAxiomatizedItem),
    proposition="len(limbs) == 5 && limbs == [1,0,0,0,0]",
  )
  let r03_pos = check_item_witness(
    {
      row_id: "AX_limb_lemma",
      item_kind: ProofAxiomatizedItem,
      states_program_value_prop: false,
      proposition: "len(limbs) == 5 && limbs == [1,0,0,0,0]",
      witness_receipt_json: Some(w_ax),
    },
    expected_tree=q11_t_tree,
  )
  assert_true(r03_pos.ok)
  let r03_neg = check_item_witness(
    {
      row_id: "AX_limb_lemma",
      item_kind: ProofAxiomatizedItem,
      states_program_value_prop: false,
      proposition: "len(limbs) == 5 && limbs == [1,0,0,0,0]",
      witness_receipt_json: None,
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r03_neg.ok)
  assert_eq(r03_neg.rejection_code, "missing-witness-receipt")

  // Q11-04 acceptance: trust-catalog flag & hardness/hardware TrustAssumption exempt without witness
  let r04_flag = check_item_witness(
    {
      row_id: "LeanRuntime.ctorIdx",
      item_kind: TrustCatalogFlagRow,
      states_program_value_prop: false,
      proposition: "",
      witness_receipt_json: None,
    },
    expected_tree=q11_t_tree,
  )
  assert_true(r04_flag.ok)
  assert_false(r04_flag.witness_required)
  assert_true(r04_flag.exempt_named_assumption)
  let r04_hard = check_item_witness(
    {
      row_id: "Assump_ECDLP_Hardness",
      item_kind: HardnessOrHardwareAssumption,
      states_program_value_prop: false,
      proposition: "",
      witness_receipt_json: None,
    },
    expected_tree=q11_t_tree,
  )
  assert_true(r04_hard.ok)
  assert_false(r04_hard.witness_required)
  assert_true(r04_hard.exempt_named_assumption)
  // Q11-04 negative: program-value proposition misclassified as exemption MUST be rejected
  let r04_mis = check_item_witness(
    {
      row_id: "Sneaky_Program_Prop",
      item_kind: TrustCatalogFlagRow,
      states_program_value_prop: true,
      proposition: "x > 0",
      witness_receipt_json: None,
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r04_mis.ok)
  assert_eq(r04_mis.rejection_code, "misclassified-program-value-exemption")

  // Q11-05 acceptance & negative: witness Receipt provenance values
  assert_eq(
    WitnessProvenance::parse("prototype-runtime"),
    Some(PrototypeRuntime),
  )
  assert_eq(
    WitnessProvenance::parse("formal-inhabitation"),
    Some(FormalInhabitation),
  )
  assert_eq(WitnessProvenance::parse(""), None)
  assert_eq(WitnessProvenance::parse("manual-review"), None)
  // Receipt with unrecognized provenance rejected
  let bad_prov_rec = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree=q11_t_tree,
      dirty_count=0,
      row="A_bad_prov",
      method_name="propositional-witness",
      backend="mars-witness-lane",
      checker_digest=q11_t_chk,
      toolchain_digest=q11_t_tc,
      limits={ timeout_s: 30, memory_mb: Some(256), cpu_cores: Some(1) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "mars-witness-lane", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "witness"],
        host: "tyr",
      },
      extensions=[
        { key: "x-witness.kind", value: @ev.ExtString(Q11_WITNESS_KIND_ITEM) },
        {
          key: "x-witness.item-kind",
          value: @ev.ExtString(AssumedProgramValueProp.as_str()),
        },
        { key: "x-witness.proposition", value: @ev.ExtString("x == 0") },
        { key: "x-witness.provenance", value: @ev.ExtString("oracle-guess") },
        { key: "x-witness.target-row", value: @ev.ExtString("A_bad_prov") },
        { key: "x-witness.concrete-value", value: @ev.ExtString("x=0") },
      ],
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => fail("unexpected receipt error")
  }
  let r05_neg = check_item_witness(
    {
      row_id: "A_bad_prov",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "x == 0",
      witness_receipt_json: Some(bad_prov_rec),
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r05_neg.ok)
  assert_eq(r05_neg.rejection_code, "witness-invalid-or-missing-provenance")
  // Borrowed witness from another row MUST be rejected
  let borrowed = check_item_witness(
    {
      row_id: "Other_Row",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "amount > 0 && amount <= 1000",
      witness_receipt_json: Some(w_prop),
    },
    expected_tree=q11_t_tree,
  )
  assert_false(borrowed.ok)
  assert_eq(borrowed.rejection_code, "witness-target-row-mismatch")
}

///|
test "Q11-06: require one joint witness for GIVEN premises (reject contradictory separate per-premise witnesses)" {
  let props : Array[(String, String)] = [
    ("P_pos", "x > 0"),
    ("P_lt10", "x < 10"),
  ]
  let joint_ok = q11_mk_witness_json(
    "R_joint_row",
    Q11_WITNESS_KIND_JOINT_GIVEN,
    FormalInhabitation,
    "x = 5",
    ["P_pos", "P_lt10"],
    premise_propositions=props,
  )
  let pos = check_row_joint_given_witness(
    row_id="R_joint_row",
    given_premises=["P_pos", "P_lt10"],
    premise_propositions=props,
    joint_witness_receipt_json=Some(joint_ok),
    expected_tree=q11_t_tree,
  )
  assert_true(pos.ok)
  assert_eq(pos.verdict, Passed)
  assert_true(pos.missing_premises.is_empty())

  // Negative 1: missing joint witness (even if separate per-premise witnesses existed elsewhere)
  let neg_none = check_row_joint_given_witness(
    row_id="R_joint_row",
    given_premises=["P_pos", "P_lt10"],
    premise_propositions=props,
    joint_witness_receipt_json=None,
    expected_tree=q11_t_tree,
  )
  assert_false(neg_none.ok)
  assert_eq(neg_none.rejection_code, "missing-joint-given-witness")

  // Negative 2: single-premise witness covering only P_pos (omits P_lt10) rejected
  let partial_w = q11_mk_witness_json(
    "R_joint_row",
    Q11_WITNESS_KIND_JOINT_GIVEN,
    PrototypeRuntime,
    "x = 50",
    ["P_pos"],
    premise_propositions=[("P_pos", "x > 0")],
  )
  let neg_partial = check_row_joint_given_witness(
    row_id="R_joint_row",
    given_premises=["P_pos", "P_lt10"],
    premise_propositions=props,
    joint_witness_receipt_json=Some(partial_w),
    expected_tree=q11_t_tree,
  )
  assert_false(neg_partial.ok)
  assert_eq(
    neg_partial.rejection_code,
    "joint-witness-incomplete-given-coverage",
  )
  assert_eq(neg_partial.missing_premises, ["P_lt10"])
}

///|
test "Q11-07..Q11-12: E4/E5 release path traversal, discharged vs undischarged USES ANY, 0-hop/active failed, unknown rules, refuted GIVEN, and L0 exclusion" {
  // Q11-07 acceptance + Q11-08 negative + Q11-09 negative:
  // Plain USES, valid GIVEN (with verified joint witness), discharged USES ANY (selects S_ok, skips F_unselected),
  // and L0 required observation row excluded from Q11-09 path walk.
  let jw_07 = match
    create_q11_witness_receipt_v2(
      row_id="R_target",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=FormalInhabitation,
      concrete_value="x = 7",
      covered_premises=["G_ok"],
      premise_propositions=[("G_ok", "x > 0")],
      tree_oid=q11_t_tree,
      checker_digest=q11_t_chk,
      toolchain_digest=q11_t_tc,
      issuer={ id: "mars-ci-backend", role: @ev.BackendLane },
      receipt_provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "joint-witness"],
        host: "tyr",
      },
    ) {
    Ok(r) => Some(r.to_canonical_json())
    Err(e) => fail(e)
  }
  let target : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="sym_t",
      contract_digest=q11_t_dig1,
    ),
    plain_uses: ["R_plain", "L0_obs"],
    given: ["G_ok"],
    uses_any: [{ members: ["S_ok", "F_unselected"], selected_member: Some("S_ok") }],
    joint_given_witness_receipt_json: jw_07,
  }
  let r_plain = ReleaseLinkRow::verified_formal(
    "R_plain",
    L3,
    tree_oid=q11_t_tree,
  )
  let g_ok : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal("G_ok", L3, tree_oid=q11_t_tree),
    proposition: "x > 0",
  }
  let s_ok = ReleaseLinkRow::verified_formal("S_ok", L2, tree_oid=q11_t_tree)
  let f_unselected : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("F_unselected", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let l0_obs : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("L0_obs", L0),
    is_l0_required_observation: true,
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  let rows_07 = [target, r_plain, g_ok, s_ok, f_unselected, l0_obs]
  let req_07 : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: rows_07,
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes(rows_07),
  }
  let res_07 = link_release_target(req_07)
  assert_eq(res_07.verdict, Passed)
  assert_true(res_07.traversed_rows.contains("R_plain"))
  assert_true(res_07.traversed_rows.contains("G_ok"))
  assert_true(res_07.traversed_rows.contains("S_ok"))
  assert_false(res_07.traversed_rows.contains("F_unselected"))
  assert_false(res_07.traversed_rows.contains("L0_obs"))
  assert_true(res_07.skipped_unselected_members.contains("F_unselected"))

  // Q11-07 negative & Q11-12 negative: computed Refuted statement as GIVEN premise rejected
  let g_refuted : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("G_refuted", L0),
    closure: Refuted,
    receipt_verdict: Some(Disproved),
  }
  let target_ref : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="sym_t",
      contract_digest=q11_t_dig1,
    ),
    given: ["G_refuted"],
  }
  let res_ref = link_release_target({
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: [target_ref, g_refuted],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      target_ref, g_refuted,
    ]),
  })
  assert_eq(res_ref.verdict, Failed)
  assert_true(res_ref.error_codes.contains("refuted-given-premise:G_refuted"))

  // Q11-08 acceptance + Q11-10 negative + Q11-11 acceptance:
  // Undischarged USES ANY group with 3 members (1 failed, 2 owed) -> traverses all 3, yields unknown (not failed!)
  let target_u : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="sym_t",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["U1_fail", "U2_owed", "U3_owed"], selected_member: None }],
  }
  let u1 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U1_fail", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let u2 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U2_owed", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let u3 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U3_owed", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let res_mixed = link_release_target({
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: [target_u, u1, u2, u3],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      target_u, u1, u2, u3,
    ]),
  })
  assert_eq(res_mixed.verdict, Unknown)
  assert_true(res_mixed.traversed_rows.contains("U1_fail"))
  assert_true(res_mixed.traversed_rows.contains("U2_owed"))
  assert_true(res_mixed.traversed_rows.contains("U3_owed"))

  // Q11-09 acceptance: 0-hop failed release target returns failed (not unknown)
  let target_fail : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("R_target", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
    symbol_name: "sym_t",
    contract_digest: q11_t_dig1,
  }
  let res_0hop = link_release_target({
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: [target_fail],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  })
  assert_eq(res_0hop.verdict, Failed)

  // Q11-10 acceptance + Q11-11 negative: undischarged USES ANY group where ALL members fail -> failed!
  let target_allf : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="sym_t",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["AF1", "AF2"], selected_member: None }],
    plain_uses: ["U2_owed"],
  }
  let af1 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("AF1", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let af2 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("AF2", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let res_allf = link_release_target({
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: [target_allf, af1, af2, u2],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      target_allf, af1, af2, u2,
    ]),
  })
  assert_eq(res_allf.verdict, Failed)
}

///|
test "Q11-13..Q11-18: link Receipt unsatisfied paths, leftover premises & assumptions, weakest path level, caller level preservation across discharged L2 foreign contract, and contract-digest gate" {
  // Q11-13 & Q11-14: two distinct paths reaching unsatisfied obligations + named assumption + owed GIVEN
  let jw_13 = match
    create_q11_witness_receipt_v2(
      row_id="R_root",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=FormalInhabitation,
      concrete_value="y = 4",
      covered_premises=["G_owed"],
      premise_propositions=[("G_owed", "y > 0")],
      tree_oid=q11_t_tree,
      checker_digest=q11_t_chk,
      toolchain_digest=q11_t_tc,
      issuer={ id: "mars-ci-backend", role: @ev.BackendLane },
      receipt_provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "joint-witness"],
        host: "tyr",
      },
    ) {
    Ok(r) => Some(r.to_canonical_json())
    Err(e) => fail(e)
  }
  let t13 : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_root",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="sym_root",
      contract_digest=q11_t_dig1,
    ),
    plain_uses: ["B1", "B2"],
    given: ["A_named", "G_owed"],
    joint_given_witness_receipt_json: jw_13,
  }
  let b1 : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal("B1", L3, tree_oid=q11_t_tree),
    plain_uses: ["U_left"],
  }
  let b2 : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal("B2", L3, tree_oid=q11_t_tree),
    plain_uses: ["U_right"],
  }
  let u_left : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U_left", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let u_right : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U_right", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let a_named : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("A_named", L0),
    is_named_assumption: true,
    is_exempt_assumption: true,
    assumption_authorized: true,
    closure: Assumed,
    receipt_verdict: None,
  }
  let g_owed : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("G_owed", L0),
    proposition: "y > 0",
    closure: Owed,
    receipt_verdict: None,
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  let rows13 = [t13, b1, b2, u_left, u_right, a_named, g_owed]
  let req13 : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("R_root", q11_t_tree),
    rows: rows13,
    authorized_named_assumptions: ["A_named"],
    expected_contract_digests: [
      { symbol_name: "sym_root", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes(rows13),
  }
  let res13 = link_release_target(req13)
  assert_eq(res13.verdict, Unknown)
  assert_eq(res13.unsatisfied_obligation_paths.length(), 2)
  assert_true(res13.leftover_premises.contains("G_owed"))
  assert_true(res13.active_named_assumptions.contains("A_named"))
  let rec13_json = match res13.link_receipt {
    Some(r) => r.to_canonical_json()
    None => fail("expected link_receipt")
  }
  assert_true(validate_link_receipt_json(rec13_json, req13).ok)
  // Q11-13 negative control: omitting one unsatisfied path fails validation
  let bad13 = rec13_json.replace(
    old="R_root->B2->U_right",
    new="R_root->B1->U_left",
  )
  assert_false(validate_link_receipt_json(bad13, req13).ok)
  // Q11-14 negative control: omitting active named assumption fails validation
  let bad14 = rec13_json.replace(old="\"A_named\"", new="\"A_other\"")
  assert_false(validate_link_receipt_json(bad14, req13).ok)

  // Q11-15 & Q11-16: L3 caller has one all-L3 path and one path traversing a discharged L2 foreign contract.
  // Caller preserves L3 while link Receipt records L3 on path 1 and L2 as weakest level on path 2!
  let caller : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_caller",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="sym_caller",
      contract_digest=q11_t_dig1,
    ),
    plain_uses: ["R_pure_l3", "FC_l2"],
  }
  let pure_l3 = ReleaseLinkRow::verified_formal(
    "R_pure_l3",
    L3,
    tree_oid=q11_t_tree,
  )
  let fc_l2 = ReleaseLinkRow::verified_foreign_discharged(
    "FC_l2",
    L2,
    tree_oid=q11_t_tree,
    proposition="limbs < 2^29",
    concrete_value="limbs = 10",
    backend="easycrypt",
  )
  let rows15 = [caller, pure_l3, fc_l2]
  let req15 : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("R_caller", q11_t_tree),
    rows: rows15,
    expected_contract_digests: [
      { symbol_name: "sym_caller", expected_digest: q11_t_dig1 },
    ],
    expected_foreign_contracts: [("FC_l2", "fc.FC_l2")],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes(rows15),
  }
  let res15 = link_release_target(req15)
  assert_eq(res15.verdict, Passed)
  // Check caller retained L3 (Q11-16)
  let mut caller_lvl = L0
  for pair in res15.caller_preserved_levels {
    if pair.0 == "R_caller" {
      caller_lvl = pair.1
    }
  }
  assert_eq(caller_lvl, L3)
  // Check path weakest levels: pure path = L3, foreign path = L2 (Q11-15)
  let mut saw_l3_path = false
  let mut saw_l2_fc_path = false
  for p in res15.all_paths {
    let key = q11_join_path_nodes(p.nodes)
    if key == "R_caller->R_pure_l3" && p.weakest_level == L3 {
      saw_l3_path = true
    }
    if key == "R_caller->FC_l2" && p.weakest_level == L2 {
      saw_l2_fc_path = true
    }
  }
  assert_true(saw_l3_path)
  assert_true(saw_l2_fc_path)
  let rec15_json = match res15.link_receipt {
    Some(r) => r.to_canonical_json()
    None => fail("expected link_receipt")
  }
  assert_true(validate_link_receipt_json(rec15_json, req15).ok)
  // Q11-15 negative: claiming L3 on path traversing L2 foreign contract MUST fail validation
  let bad15 = rec15_json.replace(
    old="R_caller->FC_l2=L2",
    new="R_caller->FC_l2=L3",
  )
  assert_false(validate_link_receipt_json(bad15, req15).ok)
  // Q11-16 negative: erroneously downgrading caller level to L2 MUST fail validation
  let bad16 = rec15_json.replace(old="R_caller=L3", new="R_caller=L2")
  assert_false(validate_link_receipt_json(bad16, req15).ok)

  // Q11-17 acceptance & negative: reject changed contract digest, accept matching digest
  let req17_changed : ReleaseLinkRequest = {
    ..req15,
    expected_contract_digests: [
      { symbol_name: "sym_caller", expected_digest: q11_t_dig2 },
    ],
  }
  let res17_changed = link_release_target(req17_changed)
  assert_eq(res17_changed.verdict, Failed)
  assert_false(res17_changed.contract_digest_gate.ok)
  assert_eq(res17_changed.contract_digest_gate.error_code, "ContractDigestMismatch")

  // Q11-18 negative: empty expected contract digest list MUST fail with ContractDigestMismatch
  let req18_empty : ReleaseLinkRequest = {
    ..req15,
    expected_contract_digests: [],
  }
  let res18_empty = link_release_target(req18_empty)
  assert_eq(res18_empty.verdict, Failed)
  assert_false(res18_empty.contract_digest_gate.ok)
  assert_eq(res18_empty.contract_digest_gate.error_code, "ContractDigestMismatch")
}

///|
test "Q11-19..Q11-23: CI planted-fault matrix, forged-and-honest suites, cached-vs-fresh oracle, unguarded fault rejection, and statement-module proof-import prohibition" {
  // Q11-19 & Q11-22 acceptance: full 13-fault matrix with matching expected.tsv passes
  let mat = default_q11_planted_fault_matrix()
  let tsv = default_q11_expected_tsv()
  let rep19_pos = run_planted_fault_matrix(mat, tsv, q11_t_tree)
  assert_true(rep19_pos.ok)
  assert_eq(rep19_pos.verdict, Passed)
  assert_eq(rep19_pos.unguarded_count, 0)
  assert_eq(rep19_pos.escaped_fault_count, 0)

  // Q11-19 negative control: undetected planted fault reports failed
  let mat_esc = mat.copy()
  mat_esc.push({
    fault_id: "PF-ESCAPED",
    description: "Simulated undetected fault",
    kind: SimulatedEscapedFault,
  })
  let tsv_esc = tsv + "PF-ESCAPED\tsome-guard\tfailed\n"
  let rep19_neg = run_planted_fault_matrix(mat_esc, tsv_esc, q11_t_tree)
  assert_false(rep19_neg.ok)
  assert_eq(rep19_neg.verdict, Failed)
  assert_eq(rep19_neg.escaped_fault_count, 1)

  // Q11-22 acceptance (reject unguarded): fault without matching guard in expected.tsv fails
  let mat_ung = mat.copy()
  mat_ung.push({
    fault_id: "PF-UNGUARDED-NEW",
    description: "Planted fault omitted from expected.tsv",
    kind: MissingAssumedPropWitness,
  })
  let rep22_rej = run_planted_fault_matrix(mat_ung, tsv, q11_t_tree)
  assert_false(rep22_rej.ok)
  assert_eq(rep22_rej.verdict, Failed)
  assert_eq(rep22_rej.unguarded_count, 1)

  // Q11-20 acceptance & negative: forged-and-honest verifier suites
  let rep20_pos = run_forged_and_honest_verifier_suite(q11_t_tree)
  assert_true(rep20_pos.ok)
  assert_eq(rep20_pos.verdict, Passed)
  assert_eq(rep20_pos.honest_count, 5)
  assert_eq(rep20_pos.forged_count, 5)
  assert_eq(rep20_pos.honest_rejected_count, 0)
  assert_eq(rep20_pos.forged_accepted_count, 0)
  let rep20_neg = run_forged_and_honest_verifier_suite(
    q11_t_tree,
    simulate_forged_pass_boundary=Some("link-receipt"),
  )
  assert_false(rep20_neg.ok)
  assert_eq(rep20_neg.verdict, Failed)
  assert_eq(rep20_neg.forged_accepted_count, 1)

  // Q11-21 acceptance & negative: cached-against-fresh oracle comparator
  let rep21_pos = run_cached_against_fresh_oracle(q11_t_tree)
  assert_true(rep21_pos.ok)
  assert_eq(rep21_pos.verdict, Passed)
  assert_eq(rep21_pos.divergence_count, 0)
  let rep21_neg = run_cached_against_fresh_oracle(
    q11_t_tree,
    inject_stale_cache_poisoning=true,
  )
  assert_false(rep21_neg.ok)
  assert_eq(rep21_neg.verdict, Failed)
  assert_eq(rep21_neg.divergence_count, 1)

  // Q11-23 acceptance: statement module importing proof module rejected with module-isolation-error
  let rep23_rej = check_module_import_isolation([
    {
      module_name: "StmtSpec",
      role: StatementModule,
      imports: ["ProofImpl"],
    },
    { module_name: "ProofImpl", role: ProofModule, imports: ["StmtSpec"] },
  ])
  assert_false(rep23_rej.ok)
  assert_eq(rep23_rej.verdict, Failed)
  assert_eq(rep23_rej.error_code, "module-isolation-error")

  // Q11-23 negative control (allowed graph): proof imports statement; statement imports only statement
  let rep23_ok = check_module_import_isolation([
    {
      module_name: "StmtBase",
      role: StatementModule,
      imports: [],
    },
    {
      module_name: "StmtExt",
      role: StatementModule,
      imports: ["StmtBase"],
    },
    {
      module_name: "ProofImpl",
      role: ProofModule,
      imports: ["StmtBase", "StmtExt"],
    },
  ])
  assert_true(rep23_ok.ok)
  assert_eq(rep23_ok.verdict, Passed)
}

///|
test "Q11-25..Q11-28: SoundnessRecord release blocker integration and Erratum E4 conformance fixtures" {
  // Q11-25 acceptance & negative control inside link_release_target
  let l0 = @ev.SoundnessRecordLedger::empty()
  let l_open_cbmc = match
    l0.append(
      entry_id="SR-CBMC-OPEN",
      kind=@ev.Q,
      backend="cbmc",
      status=@ev.Open,
      reviewer_model_family="openai-gpt",
      summary="Open CBMC soundness fault",
      tree_oid=q11_t_tree,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append failed: " + e.to_string())
  }
  let target_lean = ReleaseLinkRow::verified_formal(
    "R_target",
    L3,
    tree_oid=q11_t_tree,
    backend="lean",
    symbol_name="sym_t",
    contract_digest=q11_t_dig1,
  )
  let target_cbmc = ReleaseLinkRow::verified_formal(
    "R_target",
    L2,
    tree_oid=q11_t_tree,
    backend="cbmc",
    symbol_name="sym_t",
    contract_digest=q11_t_dig1,
  )
  // Used backend has open fault -> blocked (failed)
  let res25_block = link_release_target({
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: [target_cbmc],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l_open_cbmc),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([target_cbmc]),
  })
  assert_eq(res25_block.verdict, Failed)
  assert_false(res25_block.soundness_gate_ok)
  assert_eq(res25_block.blocking_soundness_faults.length(), 1)
  // Only unused backend (cbmc) has open fault while release uses lean -> NOT blocked (passed)
  let res25_allow = link_release_target({
    ..ReleaseLinkRequest::empty("R_target", q11_t_tree),
    rows: [target_lean],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l_open_cbmc),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([target_lean]),
  })
  assert_eq(res25_allow.verdict, Passed)
  assert_true(res25_allow.soundness_gate_ok)
  assert_true(res25_allow.blocking_soundness_faults.is_empty())

  // Q11-26 (Erratum E4): failed GIVEN premise alongside owed sibling -> failed, NOT unknown
  let res26 = link_release_target(
    q11_fixture_e4_failed_given_precedence(q11_t_tree),
  )
  assert_eq(res26.verdict, Failed)
  assert_true(res26.verdict != Unknown)

  // Q11-27 (Erratum E4): owed GIVEN premise (unlisted) with zero failed rows -> unknown + listed in leftover_premises
  let res27 = link_release_target(q11_fixture_e4_owed_given_unknown(q11_t_tree))
  assert_eq(res27.verdict, Unknown)
  assert_true(res27.leftover_premises.contains("G_owed_premise"))

  // Q11-28 (Erratum E4) scenario 1: authorized listed named assumption & all other obligations satisfied -> passed
  let res28_pass = link_release_target(
    q11_fixture_e4_authorized_assumption_pass(q11_t_tree),
  )
  assert_eq(res28_pass.verdict, Passed)
  assert_true(
    res28_pass.active_named_assumptions.contains("A_discrete_log_hardness"),
  )
  // Q11-28 scenario 2: authorized listed assumption + separate owed obligation -> unknown due to owed obligation
  let res28_mix = link_release_target(
    q11_fixture_e4_authorized_assumption_mixed_owed(q11_t_tree),
  )
  assert_eq(res28_mix.verdict, Unknown)
  assert_true(
    res28_mix.active_named_assumptions.contains("A_discrete_log_hardness"),
  )
  assert_eq(res28_mix.unsatisfied_obligation_paths.length(), 1)
  // Q11-28 negative control: removing named assumption from authorized list -> unknown
  let res28_unlisted = link_release_target(
    q11_fixture_e4_assumption_removed_from_list(q11_t_tree),
  )
  assert_eq(res28_unlisted.verdict, Unknown)
  assert_true(
    res28_unlisted.leftover_premises.contains("A_discrete_log_hardness"),
  )
}

///|
test "W3-02: reissued wrong-kind, false-value, and inconsistent-joint witnesses fail specifically on semantic validation" {
  // 1a. Reissued valid-digest joint-given-witness presented to item path -> witness-kind-mismatch
  let wrong_kind_1 = q11_mk_witness_json(
    "A_pos",
    Q11_WITNESS_KIND_JOINT_GIVEN,
    FormalInhabitation,
    "x = 1",
    [],
    item_kind=Some(AssumedProgramValueProp),
    proposition="x > 0",
  )
  assert_true(@ev.parse_receipt_v2_json(wrong_kind_1) is Ok(_))
  let r_wk1 = check_item_witness(
    {
      row_id: "A_pos",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "x > 0",
      witness_receipt_json: Some(wrong_kind_1),
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r_wk1.ok)
  assert_eq(r_wk1.rejection_code, "witness-kind-mismatch")

  // 1b. Reissued valid-digest ForeignContractItem witness presented to AssumedProgramValueProp -> witness-kind-mismatch
  let wrong_kind_2 = q11_mk_witness_json(
    "A_pos",
    Q11_WITNESS_KIND_ITEM,
    FormalInhabitation,
    "x = 1",
    [],
    item_kind=Some(ForeignContractItem),
    proposition="x > 0",
  )
  assert_true(@ev.parse_receipt_v2_json(wrong_kind_2) is Ok(_))
  let r_wk2 = check_item_witness(
    {
      row_id: "A_pos",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "x > 0",
      witness_receipt_json: Some(wrong_kind_2),
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r_wk2.ok)
  assert_eq(r_wk2.rejection_code, "witness-kind-mismatch")

  // 2. Reissued valid-digest false-value witness (x = -1 for x > 0) -> witness-proposition-unsatisfied
  let false_val = q11_mk_witness_json(
    "A_pos",
    Q11_WITNESS_KIND_ITEM,
    PrototypeRuntime,
    "x = -1",
    [],
    item_kind=Some(AssumedProgramValueProp),
    proposition="x > 0",
  )
  assert_true(@ev.parse_receipt_v2_json(false_val) is Ok(_))
  let r_fv = check_item_witness(
    {
      row_id: "A_pos",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "x > 0",
      witness_receipt_json: Some(false_val),
    },
    expected_tree=q11_t_tree,
  )
  assert_false(r_fv.ok)
  assert_eq(r_fv.rejection_code, "witness-proposition-unsatisfied")

  // 3. Reissued valid-digest inconsistent joint GIVEN witness (x = 1 violates x > 5) -> joint-witness-inconsistent
  let joint_props : Array[(String, String)] = [
    ("G1", "x > 0"),
    ("G2", "x > 5"),
  ]
  let inc_joint = q11_mk_witness_json(
    "R_j",
    Q11_WITNESS_KIND_JOINT_GIVEN,
    PrototypeRuntime,
    "x = 1",
    ["G1", "G2"],
    premise_propositions=joint_props,
  )
  assert_true(@ev.parse_receipt_v2_json(inc_joint) is Ok(_))
  let r_ij = check_row_joint_given_witness(
    row_id="R_j",
    given_premises=["G1", "G2"],
    premise_propositions=joint_props,
    joint_witness_receipt_json=Some(inc_joint),
    expected_tree=q11_t_tree,
  )
  assert_false(r_ij.ok)
  assert_eq(r_ij.rejection_code, "joint-witness-inconsistent")

  // 4. Conflicting variable bindings inside the same concrete value (x = 1, x = 6) -> joint-witness-inconsistent
  let conflict_joint = q11_mk_witness_json(
    "R_j",
    Q11_WITNESS_KIND_JOINT_GIVEN,
    PrototypeRuntime,
    "x = 1, x = 6",
    ["G1", "G2"],
    premise_propositions=[("G1", "x < 3"), ("G2", "x > 5")],
  )
  let r_cj = check_row_joint_given_witness(
    row_id="R_j",
    given_premises=["G1", "G2"],
    premise_propositions=[("G1", "x < 3"), ("G2", "x > 5")],
    joint_witness_receipt_json=Some(conflict_joint),
    expected_tree=q11_t_tree,
  )
  assert_false(r_cj.ok)
  assert_eq(r_cj.rejection_code, "joint-witness-inconsistent")

  // 5. Valid consistent joint witness (x = 7 satisfies x > 0 and x > 5) -> accepted
  let ok_joint = q11_mk_witness_json(
    "R_j",
    Q11_WITNESS_KIND_JOINT_GIVEN,
    FormalInhabitation,
    "x = 7",
    ["G1", "G2"],
    premise_propositions=joint_props,
  )
  let r_ok = check_row_joint_given_witness(
    row_id="R_j",
    given_premises=["G1", "G2"],
    premise_propositions=joint_props,
    joint_witness_receipt_json=Some(ok_joint),
    expected_tree=q11_t_tree,
  )
  assert_true(r_ok.ok)
  assert_eq(r_ok.verdict, Passed)
}

///|
test "W3-04: unqualified USES ANY selected_member rejected without hiding sibling paths" {
  let l0 = @ev.SoundnessRecordLedger::empty()
  let m_fail : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("M_fail", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let m_owed : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("M_owed", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  // 1. failed + owed with selected_member pointing to failed -> rejected & BOTH traversed (neither skipped!)
  let t_sel_fail : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["M_fail", "M_owed"], selected_member: Some("M_fail") }],
  }
  let r_sf = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_sel_fail, m_fail, m_owed],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_sel_fail, m_fail, m_owed,
    ]),
  })
  assert_eq(r_sf.verdict, Failed)
  assert_true(
    r_sf.error_codes.contains("Q11[unqualified-uses-any-selection]:M_fail"),
  )
  assert_true(r_sf.traversed_rows.contains("M_fail"))
  assert_true(r_sf.traversed_rows.contains("M_owed"))
  assert_true(r_sf.skipped_unselected_members.is_empty())

  // 2. failed + owed with selected_member pointing to owed -> rejected & BOTH traversed (never skips M_fail!)
  let t_sel_owed : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["M_fail", "M_owed"], selected_member: Some("M_owed") }],
  }
  let r_so = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_sel_owed, m_fail, m_owed],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_sel_owed, m_fail, m_owed,
    ]),
  })
  assert_eq(r_so.verdict, Failed)
  assert_true(
    r_so.error_codes.contains("Q11[unqualified-uses-any-selection]:M_owed"),
  )
  assert_true(r_so.traversed_rows.contains("M_fail"))
  assert_true(r_so.traversed_rows.contains("M_owed"))
  assert_true(r_so.skipped_unselected_members.is_empty())

  // 3. unselected failed + owed -> unknown, BOTH traversed
  let t_unsel : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["M_fail", "M_owed"], selected_member: None }],
  }
  let r_unsel = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_unsel, m_fail, m_owed],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_unsel, m_fail, m_owed,
    ]),
  })
  assert_eq(r_unsel.verdict, Unknown)
  assert_true(r_unsel.traversed_rows.contains("M_fail"))
  assert_true(r_unsel.traversed_rows.contains("M_owed"))

  // 4. unselected all-failed -> failed
  let m_fail2 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("M_fail2", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let t_allf : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["M_fail", "M_fail2"], selected_member: None }],
  }
  let r_allf = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_allf, m_fail, m_fail2],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_allf, m_fail, m_fail2,
    ]),
  })
  assert_eq(r_allf.verdict, Failed)

  // 5. valid qualified selected_member alongside failing sibling -> passed, skips failing sibling
  let m_ok = ReleaseLinkRow::verified_formal("M_ok", L2, tree_oid=q11_t_tree)
  let t_qual : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["M_ok", "M_fail"], selected_member: Some("M_ok") }],
  }
  let r_qual = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_qual, m_ok, m_fail],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_qual, m_ok, m_fail,
    ]),
  })
  assert_eq(r_qual.verdict, Passed)
  assert_true(r_qual.traversed_rows.contains("M_ok"))
  assert_false(r_qual.traversed_rows.contains("M_fail"))
  assert_true(r_qual.skipped_unselected_members.contains("M_fail"))

  // 6. transitively unqualified selected_member (self Proved but depends on Owed) -> rejected!
  let m_ind : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal("M_ind", L3, tree_oid=q11_t_tree),
    plain_uses: ["M_owed"],
  }
  let t_ind : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    uses_any: [{ members: ["M_ind", "M_fail"], selected_member: Some("M_ind") }],
  }
  let r_ind = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_ind, m_ind, m_owed, m_fail],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_ind, m_ind, m_owed, m_fail,
    ]),
  })
  assert_eq(r_ind.verdict, Failed)
  assert_true(
    r_ind.error_codes.contains("Q11[unqualified-uses-any-selection]:M_ind"),
  )
}

///|
test "W3-05: mandatory SoundnessRecord history rejects omitted history, shorter rollback, and replacement chain, and accepts appended resolution" {
  let t = ReleaseLinkRow::verified_formal(
    "R_t",
    L3,
    tree_oid=q11_t_tree,
    backend="lean",
    symbol_name="sym_t",
    contract_digest=q11_t_dig1,
  )
  let l0 = @ev.SoundnessRecordLedger::empty()
  let l_open = match
    l0.append(
      entry_id="SR-LEAN-OPEN",
      kind=@ev.Q,
      backend="lean",
      status=@ev.Open,
      reviewer_model_family="openai-gpt",
      summary="Open Lean fault",
      tree_oid=q11_t_tree,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let l_replace = match
    l0.append(
      entry_id="SR-QUINT-REPL",
      kind=@ev.N,
      backend="quint",
      status=@ev.Open,
      reviewer_model_family="google-gemini",
      summary="Replacement chain hiding lean fault",
      tree_oid=q11_t_tree,
      created_at="2026-12-19T12:05:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let l_resolved = match
    l_open.append(
      entry_id="SR-LEAN-RES",
      kind=@ev.Q,
      backend="lean",
      status=@ev.Resolved,
      resolves_entry_id="SR-LEAN-OPEN",
      reviewer_model_family="anthropic-claude",
      summary="Resolved Lean fault",
      tree_oid=q11_t_tree,
      created_at="2026-12-19T13:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let base : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("R_t", q11_t_tree),
    rows: [t],
    expected_contract_digests: [
      { symbol_name: "sym_t", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([t]),
  }
  // (a) omitted history (neither ledger nor prior, or only one supplied) -> rejected!
  let r_omit_both = link_release_target(base)
  assert_eq(r_omit_both.verdict, Failed)
  assert_false(r_omit_both.soundness_gate_ok)
  assert_true(
    r_omit_both.error_codes.contains("Q11-24/25[missing-soundness-history]"),
  )
  let r_omit_prior = link_release_target({ ..base, soundness_ledger: Some(l0) })
  assert_eq(r_omit_prior.verdict, Failed)
  assert_false(r_omit_prior.soundness_gate_ok)
  assert_true(
    r_omit_prior.error_codes.contains("Q11-24/25[missing-soundness-history]"),
  )

  // (b) valid shorter prefix (rollback/truncation to l0 after l_open) -> rejected!
  let r_rollback = link_release_target({
    ..base,
    prior_soundness_ledger: Some(l_open),
    soundness_ledger: Some(l0),
  })
  assert_eq(r_rollback.verdict, Failed)
  assert_false(r_rollback.soundness_gate_ok)

  // (c) replacement chain after opening used-backend fault -> rejected!
  let r_replace = link_release_target({
    ..base,
    prior_soundness_ledger: Some(l_open),
    soundness_ledger: Some(l_replace),
  })
  assert_eq(r_replace.verdict, Failed)
  assert_false(r_replace.soundness_gate_ok)

  // (d) legitimate appended resolution entry -> accepted!
  let r_ok = link_release_target({
    ..base,
    prior_soundness_ledger: Some(l_open),
    soundness_ledger: Some(l_resolved),
  })
  assert_eq(r_ok.verdict, Passed)
  assert_true(r_ok.soundness_gate_ok)
}

///|
test "W3-01: linker rejects duplicate IDs, unverified proof claims, unbacked foreign_discharged, missing witnesses, and untrusted issuers" {
  let l0 = @ev.SoundnessRecordLedger::empty()
  // 1. Unverified proof claim (no ReceiptV2) -> rejected
  let unverified_t : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L3),
    symbol_name: "x",
    contract_digest: q11_t_dig1,
  }
  let r1 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [unverified_t],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  })
  assert_eq(r1.verdict, Failed)
  assert_true(r1.error_codes.contains("Q11[unverified-proof-claim]:T"))

  // 2. Duplicate row ID T prepending failed row before verified row -> rejected with duplicate-row-id
  let failed_t : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
    symbol_name: "x",
    contract_digest: q11_t_dig1,
  }
  let verified_t = ReleaseLinkRow::verified_formal(
    "T",
    L3,
    tree_oid=q11_t_tree,
    symbol_name="x",
    contract_digest=q11_t_dig1,
  )
  let r2 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [failed_t, verified_t],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  })
  assert_eq(r2.verdict, Failed)
  assert_true(r2.error_codes.contains("Q11[duplicate-row-id]:T"))

  // 3. Unbacked foreign_discharged=true without EasyCrypt discharge receipt -> rejected
  let t_fc : ReleaseLinkRow = {
    ..verified_t,
    plain_uses: ["U"],
  }
  let unbacked_u : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U", L2, backend="easycrypt"),
    closure: Owed,
    is_foreign_contract: true,
    foreign_discharged: true,
  }
  let r3 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_fc, unbacked_u],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([t_fc, unbacked_u]),
  })
  assert_eq(r3.verdict, Failed)
  assert_true(r3.error_codes.contains("Q11[unverified-foreign-discharge]:U"))

  // 4. Non-exempt GIVEN without joint GIVEN witness -> rejected inside linker!
  let g_non_exempt : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal("G1", L3, tree_oid=q11_t_tree),
    proposition: "x > 0",
  }
  let t_no_jw : ReleaseLinkRow = {
    ..verified_t,
    given: ["G1"],
  }
  let r4 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [t_no_jw, g_non_exempt],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([
      t_no_jw, g_non_exempt,
    ]),
  })
  assert_eq(r4.verdict, Failed)
  assert_true(
    r4.error_codes.contains(
      "Q11[joint-given-witness-failed]:T:missing-joint-given-witness",
    ),
  )

  // 5. Untrusted issuer on receipt -> rejected by GateVerifier!
  let r5 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [verified_t],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: q11_t_dig1 }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["other-issuer-only"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([verified_t]),
  })
  assert_eq(r5.verdict, Failed)
}

///|
test "W3-03: release link receipt binds canonical graph, expected/observed contracts, input receipts, soundness head, and rejects reuse/different-target/extra-assumption" {
  let l0 = @ev.SoundnessRecordLedger::empty()
  let row_a = ReleaseLinkRow::verified_formal(
    "T",
    L3,
    tree_oid=q11_t_tree,
    symbol_name="x",
    contract_digest=q11_t_dig1,
  )
  let row_b = ReleaseLinkRow::verified_formal(
    "T",
    L3,
    tree_oid=q11_t_tree,
    symbol_name="x",
    contract_digest=q11_t_dig2,
  )
  let req_a : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_a],
    expected_contract_digests: [
      { symbol_name: "x", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([row_a]),
  }
  let req_b : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_b],
    expected_contract_digests: [
      { symbol_name: "x", expected_digest: q11_t_dig2 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([row_b]),
  }
  let res_a = link_release_target(req_a)
  let res_b = link_release_target(req_b)
  assert_eq(res_a.verdict, Passed)
  assert_eq(res_b.verdict, Passed)
  let rec_a = match res_a.link_receipt {
    Some(r) => r
    None => fail("missing rec_a")
  }
  let rec_b = match res_b.link_receipt {
    Some(r) => r
    None => fail("missing rec_b")
  }
  // 1. Replacing a*64 with b*64 MUST produce DIFFERENT canonical bytes and DIFFERENT receipt_sha256!
  assert_true(rec_a.to_canonical_json() != rec_b.to_canonical_json())
  assert_true(rec_a.receipt_sha256() != rec_b.receipt_sha256())
  // 2. Reusing receipt from graph a*64 on graph b*64 MUST be REJECTED!
  let reuse_ab = validate_link_receipt_json(rec_a.to_canonical_json(), req_b)
  assert_false(reuse_ab.ok)
  // 3. Reissued receipt with DIFFERENT target MUST be REJECTED!
  let row_other = ReleaseLinkRow::verified_formal(
    "T_other",
    L3,
    tree_oid=q11_t_tree,
    symbol_name="x",
    contract_digest=q11_t_dig1,
  )
  let req_other : ReleaseLinkRequest = {
    ..req_a,
    release_target: "T_other",
    rows: [row_other],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes([row_other]),
  }
  let rec_other = match link_release_target(req_other).link_receipt {
    Some(r) => r
    None => fail("missing rec_other")
  }
  let diff_target = validate_link_receipt_json(
    rec_other.to_canonical_json(),
    req_a,
  )
  assert_false(diff_target.ok)
  // 4. Reissued receipt with EXTRA named assumption MUST be REJECTED (exact equality, NOT subset!)
  let extra_assump_rec = match
    @ev.ReceiptV2::create(
      kind=rec_a.kind(),
      result=rec_a.result(),
      evidence_level=rec_a.evidence_level(),
      tree=rec_a.tree(),
      dirty_count=rec_a.dirty_count(),
      row=rec_a.row(),
      method_name=rec_a.method_name(),
      backend=rec_a.backend(),
      checker_digest=rec_a.checker_digest(),
      toolchain_digest=rec_a.toolchain_digest(),
      limits=rec_a.limits(),
      reads=rec_a.reads(),
      attachments=rec_a.attachments(),
      per_goal_axioms=rec_a.per_goal_axioms(),
      named_assumptions=["SNEAKY_EXTRA_ASSUMPTION"],
      issuer=rec_a.issuer(),
      provenance=rec_a.provenance(),
      extensions=rec_a.extensions(),
      parent_digests=rec_a.parent_digests(),
    ) {
    Ok(r) => r
    Err(e) => fail("create extra assump rec failed: " + @debug.to_string(e))
  }
  let extra_chk = validate_link_receipt_json(
    extra_assump_rec.to_canonical_json(),
    req_a,
  )
  assert_false(extra_chk.ok)
}

///|
test "W3-06: CI suites execute real MARS fresh checking, measure hits/invalidations, use fault-specific TSV guards, separate witnesses, reissued controls, and MARS loader module isolation" {
  // 1. Expected TSV has zero generic "failed" guards and covers all 14 faults including PF-JOINT-UNSAT
  let mat = default_q11_planted_fault_matrix()
  assert_eq(mat.length(), 14)
  let tsv = default_q11_expected_tsv()
  let guards = match parse_expected_tsv(tsv) {
    Ok(gs) => gs
    Err(e) => fail(e)
  }
  assert_eq(guards.length(), 14)
  for g in guards {
    assert_true(g.expected_guard != "failed")
  }
  let pf_rep = run_planted_fault_matrix(mat, tsv, q11_t_tree)
  assert_true(pf_rep.ok)
  assert_eq(pf_rep.fault_count, 14)
  assert_eq(pf_rep.unguarded_count, 0)
  assert_eq(pf_rep.escaped_fault_count, 0)

  // 2. Cached-vs-fresh runs real MARS obligations, measures hits & invalidations, and catches poisoned cache store
  let cf_honest = run_cache_agreement_suite(q11_t_tree)
  assert_true(cf_honest.ok)
  assert_eq(cf_honest.divergence_count, 0)
  assert_eq(cf_honest.cache_hits, 1)
  assert_eq(cf_honest.cache_invalidations, 1)
  assert_eq(cf_honest.entries[0].cached_verdict, Passed)
  assert_eq(cf_honest.entries[0].fresh_verdict, Passed)
  assert_eq(cf_honest.entries[1].cached_verdict, Failed)
  assert_eq(cf_honest.entries[1].fresh_verdict, Failed)

  let cf_poison = run_cache_agreement_suite(
    q11_t_tree,
    inject_stale_cache_poisoning=true,
  )
  assert_false(cf_poison.ok)
  assert_eq(cf_poison.divergence_count, 1)
  assert_eq(cf_poison.cache_hits, 2)
  assert_eq(cf_poison.cache_invalidations, 0)
  assert_eq(cf_poison.entries[1].cached_verdict, Passed)
  assert_eq(cf_poison.entries[1].fresh_verdict, Failed)

  // 3. Forged-and-honest verifier suite passes all 5 boundaries with validly reissued semantic controls
  let fh_rep = run_forged_and_honest_verifier_suite(q11_t_tree)
  assert_true(fh_rep.ok)
  assert_eq(fh_rep.honest_count, 5)
  assert_eq(fh_rep.forged_count, 5)
  assert_eq(fh_rep.honest_rejected_count, 0)
  assert_eq(fh_rep.forged_accepted_count, 0)

  // 4. Real MARS parser + imported-module loader module isolation (honest proof->statement vs bad statement->proof)
  let stmt_src =
    #|mars 1.0
    #|module StmtReal version 1.0.0
    #|requirement S_REAL:
    #|  status open
    #|  intent "Real MARS statement"
    #|end
    #|
  let stmt_doc = @syntax.parse_mars("stmt_real.mars", stmt_src)
  let proof_src = "mars 1.0\nmodule ProofReal version 1.0.0\nimport s from \"stmt_real.mars\" sha256 \"" +
    stmt_doc.source_sha256 +
    "\"\nevidence P_REAL:\n  kind test\n  label design\nend\n"
  let proof_doc = @syntax.parse_mars("proof_real.mars", proof_src)
  let imp_stmt : ImportedModule = {
    alias_name: "s",
    prefix: "s.",
    module_name: stmt_doc.name,
    declared_path: "stmt_real.mars",
    sha256: stmt_doc.source_sha256,
    doc: stmt_doc,
  }
  let ok_iso = check_mars_document_module_isolation(proof_doc, [imp_stmt])
  assert_true(ok_iso.ok)

  let bad_stmt_src = "mars 1.0\nmodule BadStmtReal version 1.0.0\nimport p from \"proof_real.mars\" sha256 \"" +
    proof_doc.source_sha256 +
    "\"\nrequirement S_BAD:\n  status open\n  intent \"Bad MARS statement importing proof\"\nend\n"
  let bad_stmt_doc = @syntax.parse_mars("bad_stmt_real.mars", bad_stmt_src)
  let imp_proof : ImportedModule = {
    alias_name: "p",
    prefix: "p.",
    module_name: proof_doc.name,
    declared_path: "proof_real.mars",
    sha256: proof_doc.source_sha256,
    doc: proof_doc,
  }
  let imp_stmt_nested : ImportedModule = {
    alias_name: "s",
    prefix: "p.s.",
    module_name: stmt_doc.name,
    declared_path: "stmt_real.mars",
    sha256: stmt_doc.source_sha256,
    doc: stmt_doc,
  }
  let bad_iso = check_mars_document_module_isolation(
    bad_stmt_doc,
    [imp_proof, imp_stmt_nested],
  )
  assert_false(bad_iso.ok)
  assert_eq(bad_iso.error_code, "module-isolation-error")
}

///|
test "W3-01 r3: reject smoke/test/passed discharge, foreign_contract_ref mismatch, L0 dirty smoke receipt, nonzero exit, omitted envelope; accept valid EasyCrypt discharge + direct envelope" {
  let l0 = @ev.SoundnessRecordLedger::empty()
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let dig_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk

  let rec_t = create_q11_evidence_receipt_v2(
    row_id="T",
    result=Proved,
    evidence_level=L3,
    symbol_name="x",
    contract_digest=dig_a,
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let good_u_dis = create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.U",
    evidence_level=L2,
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let bad_u_dis = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L2,
    tree=q11_t_tree,
    dirty_count=0,
    row="U",
    method_name="smoke",
    backend="test",
    checker_digest=chk,
    toolchain_digest=tc,
    limits={ timeout_s: 60, memory_mb: Some(512), cpu_cores: Some(1) },
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer~,
    provenance=prov,
    extensions=[
      { key: "x-discharge.kind", value: @ev.ExtString(Q11_DISCHARGE_KIND_FOREIGN) },
      { key: "x-discharge.target-row", value: @ev.ExtString("U") },
      { key: "x-discharge.foreign-contract-ref", value: @ev.ExtString("fc.U") },
    ],
  ).unwrap().to_canonical_json()
  let wrong_ref_u_dis = create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.UNRELATED",
    evidence_level=L2,
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let rec_u_wit = create_q11_witness_receipt_v2(
    row_id="U",
    witness_kind=Q11_WITNESS_KIND_ITEM,
    provenance=FormalInhabitation,
    concrete_value="limbs = 16",
    item_kind=Some(ForeignContractItem),
    proposition="limbs < 2^29",
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let row_t : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L3, backend="lean"),
    symbol_name: "x",
    contract_digest: dig_a,
    plain_uses: ["U"],
  }
  let row_u : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U", L2, backend="easycrypt"),
    is_foreign_contract: true,
    foreign_discharged: false,
    foreign_contract_ref: Some("fc.U"),
    proposition: "limbs < 2^29",
    closure: Owed,
    receipt_verdict: None,
  }
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let env_u_good = @ev.sha256_bytes_hex(@utf8.encode(good_u_dis))
  let env_u_bad = @ev.sha256_bytes_hex(@utf8.encode(bad_u_dis))
  let env_u_wrong_ref = @ev.sha256_bytes_hex(@utf8.encode(wrong_ref_u_dis))
  let env_u_wit = @ev.sha256_bytes_hex(@utf8.encode(rec_u_wit))

  // (a) Smoke/test/passed discharge -> REJECTED!
  let res_a = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, bad_u_dis, rec_u_wit],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_bad),
      ("witness:U", env_u_wit),
    ],
  })
  assert_eq(res_a.verdict, Failed)
  assert_true(
    res_a.error_codes.contains("Q11[unverified-foreign-discharge]:U:policy-violation"),
  )

  // (a2) EasyCrypt discharge for WRONG foreign_contract_ref -> REJECTED!
  let res_a2 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, wrong_ref_u_dis, rec_u_wit],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_wrong_ref),
      ("witness:U", env_u_wit),
    ],
  })
  assert_eq(res_a2.verdict, Failed)
  assert_true(
    res_a2.error_codes.contains("Q11[unverified-foreign-discharge]:U:policy-violation"),
  )

  // (b) L0 smoke receipt with dirty_count=3 and result=Passed -> REJECTED!
  let bad_l0_rec = create_q11_evidence_receipt_v2(
    row_id="T_l0",
    result=Passed,
    evidence_level=L0,
    symbol_name="y",
    contract_digest=dig_a,
    tree_oid=q11_t_tree,
    dirty_count=3,
    backend="test",
    method_name="smoke",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let row_t_l0 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T_l0", L0, backend=""),
    symbol_name: "y",
    contract_digest: dig_a,
  }
  let env_l0 = @ev.sha256_bytes_hex(@utf8.encode(bad_l0_rec))
  let res_b = link_release_target({
    ..ReleaseLinkRequest::empty("T_l0", q11_t_tree),
    rows: [row_t_l0],
    expected_contract_digests: [{ symbol_name: "y", expected_digest: dig_a }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [bad_l0_rec],
    expected_receipt_envelopes: [("T_l0", env_l0)],
  })
  assert_eq(res_b.verdict, Failed)
  assert_true(res_b.error_codes.contains("Q11[dirty-receipt-rejected]:T_l0"))
  assert_true(
    res_b.error_codes.contains(
      "Q11[proof-policy-violation]:T_l0:result-passed-cannot-grant-proof-credit",
    ),
  )

  // (b2) Clean L3 receipt with result=Proved but nonzero exit_code -> REJECTED!
  let bad_exit_rec = create_q11_evidence_receipt_v2(
    row_id="T",
    result=Proved,
    evidence_level=L3,
    symbol_name="x",
    contract_digest=dig_a,
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance={ ..prov, exit_code: 1 },
  ).unwrap().to_canonical_json()
  let row_t_only : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L3, backend="lean"),
    symbol_name: "x",
    contract_digest: dig_a,
  }
  let res_b2 = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t_only],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [bad_exit_rec],
    expected_receipt_envelopes: [
      ("T", @ev.sha256_bytes_hex(@utf8.encode(bad_exit_rec))),
    ],
  })
  assert_eq(res_b2.verdict, Failed)
  assert_true(res_b2.error_codes.contains("Q11[nonzero-receipt-exit-code]:T"))

  // (c) Omitted expected envelope for valid trusted receipt -> REJECTED!
  let res_c = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t_only],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t],
    expected_receipt_envelopes: [],
  })
  assert_eq(res_c.verdict, Failed)
  assert_true(res_c.error_codes.contains("Q11[missing-expected-envelope]"))

  // (d) Genuine positive control using direct unkeyed envelope list ("", sha256) -> PASSED!
  let res_ok = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_foreign_contracts: [("U", "fc.U")],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, good_u_dis, rec_u_wit],
    expected_receipt_envelopes: [("", env_t), ("", env_u_good), ("", env_u_wit)],
  })
  assert_eq(res_ok.verdict, Passed)
}

///|
test "W3-02 r3: exact BigInt arithmetic prevents Int64 overflow in item witness, joint GIVEN witness, JSON witness, and DoS guards" {
  // 1. Direct evaluator checks: zero wraparound on Int64::MAX + 1, Int64::MAX + 1 arithmetic, 2^63, and -Int64::MIN
  assert_eq(
    eval_q11_witness_proposition("x < 3", "x = 9223372036854775808"),
    Ok(false),
  )
  assert_eq(
    eval_q11_witness_proposition("x < 3", "{\"x\": 9223372036854775808}"),
    Ok(false),
  )
  assert_eq(
    eval_q11_witness_proposition("x + 1 < 0", "x = 9223372036854775807"),
    Ok(false),
  )
  assert_eq(
    eval_q11_witness_proposition("2^63 < 0", "x = 0"),
    Ok(false),
  )
  assert_eq(
    eval_q11_witness_proposition("x == 2^63", "x = 9223372036854775808"),
    Ok(true),
  )
  assert_eq(
    eval_q11_witness_proposition("-x < 0", "x = -9223372036854775808"),
    Ok(false),
  )
  assert_eq(
    eval_q11_witness_proposition("-x > 0", "x = -9223372036854775808"),
    Ok(true),
  )
  assert_eq(
    eval_q11_witness_proposition("x * x > 0", "x = 9223372036854775807"),
    Ok(true),
  )
  // DoS guards: >128 digit literal, exponent > 1024, negative exponent -> Err
  let huge_digits = "1" + "0".repeat(128)
  assert_true(eval_q11_witness_proposition("x > 0", "x = " + huge_digits) is Err(_))
  assert_true(eval_q11_witness_proposition("2^1025 > 0", "x = 0") is Err(_))
  assert_true(eval_q11_witness_proposition("2^-1 > 0", "x = 0") is Err(_))

  // 2. Item witness checks through check_item_witness for all 3 overflow vectors
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "witness"],
    host: "tyr",
  }
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk

  let item_cases : Array[(String, String)] = [
    ("x < 3", "x = 9223372036854775808"),
    ("x + 1 < 0", "x = 9223372036854775807"),
    ("-x < 0", "x = -9223372036854775808"),
  ]
  for pair in item_cases {
    let (prop, val) = pair
    let wit_json = create_q11_witness_receipt_v2(
      row_id="U",
      witness_kind=Q11_WITNESS_KIND_ITEM,
      provenance=FormalInhabitation,
      concrete_value=val,
      item_kind=Some(ForeignContractItem),
      proposition=prop,
      tree_oid=q11_t_tree,
      backend="easycrypt",
      checker_digest=chk,
      toolchain_digest=tc,
      issuer~,
      receipt_provenance=prov,
    ).unwrap().to_canonical_json()
    let wres = check_item_witness(
      {
        row_id: "U",
        item_kind: ForeignContractItem,
        states_program_value_prop: true,
        proposition: prop,
        witness_receipt_json: Some(wit_json),
      },
      expected_tree=q11_t_tree,
    )
    assert_false(wres.ok)
    assert_eq(wres.rejection_code, "witness-proposition-unsatisfied")
  }

  // 3. Joint-GIVEN witness checks through check_row_joint_given_witness for all 3 overflow vectors
  for pair in item_cases {
    let (prop, val) = pair
    let jw_json = create_q11_witness_receipt_v2(
      row_id="T",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=FormalInhabitation,
      concrete_value=val,
      covered_premises=["G1"],
      premise_propositions=[("G1", prop)],
      tree_oid=q11_t_tree,
      backend="lean",
      checker_digest=chk,
      toolchain_digest=tc,
      issuer~,
      receipt_provenance=prov,
    ).unwrap().to_canonical_json()
    let jres = check_row_joint_given_witness(
      row_id="T",
      given_premises=["G1"],
      premise_propositions=[("G1", prop)],
      joint_witness_receipt_json=Some(jw_json),
      expected_tree=q11_t_tree,
    )
    assert_false(jres.ok)
    assert_eq(jres.rejection_code, "joint-witness-inconsistent")
  }
}

///|
test "W3-03 r3: MARS release link receipt emits and validates byte-exact stage2-graph-sha256, row-contract-digests, and stage2-release-link-graph read" {
  let l0 = @ev.SoundnessRecordLedger::empty()
  let row_t : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "T",
      L3,
      tree_oid=q11_t_tree,
      symbol_name="x",
      contract_digest=q11_t_dig1,
    ),
    plain_uses: ["B", "A"],
    uses_any: [{ members: ["D", "C"], selected_member: Some("C") }],
  }
  let row_a = ReleaseLinkRow::verified_formal("A", L3, tree_oid=q11_t_tree)
  let row_b = ReleaseLinkRow::verified_formal("B", L3, tree_oid=q11_t_tree)
  let row_c = ReleaseLinkRow::verified_formal("C", L2, tree_oid=q11_t_tree)
  let row_d : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("D", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let rows = [row_t, row_a, row_b, row_c, row_d]
  let req : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows,
    expected_contract_digests: [
      { symbol_name: "x", expected_digest: q11_t_dig1 },
    ],
    expected_checker_digests: [q11_t_chk],
    expected_toolchain_digests: [q11_t_tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    expected_receipt_envelopes: q11_fixture_receipt_envelopes(rows),
  }
  let res = link_release_target(req)
  assert_eq(res.verdict, Passed)
  let rec = res.link_receipt.unwrap()
  let exts = rec.extensions()

  // Verify byte-exact canonical domain string hash independently
  let expected_domain =
    "domain=silverfire-stage2-release-link-graph/1\n" +
    "target=T\n" +
    "node=A||fc0|na0|[]|[]\n" +
    "node=B||fc0|na0|[]|[]\n" +
    "node=C||fc0|na0|[]|[]\n" +
    "node=D||fc0|na0|[]|[]\n" +
    "node=T|" + q11_t_dig1 + "|fc0|na0|[\"A\",\"B\"]|[\"[\\\"C\\\",\\\"D\\\"]\"]\n"
  let expected_s2_sha = @ev.sha256_utf8_hex(expected_domain)
  assert_eq(
    q11_ext_string(exts, "x-release.stage2-graph-sha256"),
    Some(expected_s2_sha),
  )
  assert_eq(
    q11_ext_string_array(exts, "x-release.row-contract-digests"),
    Some(["T=" + q11_t_dig1]),
  )
  // Legacy extensions stay intact
  assert_true(q11_ext_string(exts, "x-release.graph-sha256") is Some(_))
  assert_true(q11_ext_string_array(exts, "x-release.expected-contracts") is Some(_))
  assert_true(q11_ext_string_array(exts, "x-release.observed-contracts") is Some(_))
  assert_eq(q11_ext_string(exts, "x-link.target"), Some("T"))
  assert_eq(q11_ext_string(exts, "x-release.target"), Some("T"))
  // stage2-release-link-graph is in reads[] with exact sha256
  let mut found_s2_read = false
  for rd in rec.reads() {
    if rd.path == "stage2-release-link-graph" && rd.sha256 == expected_s2_sha {
      found_s2_read = true
    }
  }
  assert_true(found_s2_read)
  // Honest validation passes
  assert_true(validate_link_receipt_json(rec.to_canonical_json(), req).ok)

  // Negative 1: Reissued receipt missing x-release.stage2-graph-sha256 -> REJECTED!
  let exts_no_s2 : Array[@ev.ExtensionSlot] = []
  for e in exts {
    if e.key != "x-release.stage2-graph-sha256" {
      exts_no_s2.push(e)
    }
  }
  let rec_no_s2 = @ev.ReceiptV2::create(
    kind=rec.kind(),
    result=rec.result(),
    evidence_level=rec.evidence_level(),
    tree=rec.tree(),
    dirty_count=rec.dirty_count(),
    row=rec.row(),
    method_name=rec.method_name(),
    backend=rec.backend(),
    checker_digest=rec.checker_digest(),
    toolchain_digest=rec.toolchain_digest(),
    limits=rec.limits(),
    reads=rec.reads(),
    attachments=rec.attachments(),
    per_goal_axioms=rec.per_goal_axioms(),
    named_assumptions=rec.named_assumptions(),
    issuer=rec.issuer(),
    provenance=rec.provenance(),
    extensions=exts_no_s2,
    parent_digests=rec.parent_digests(),
  ).unwrap()
  let v_no_s2 = validate_link_receipt_json(rec_no_s2.to_canonical_json(), req)
  assert_false(v_no_s2.ok)
  assert_true(v_no_s2.violations.contains("missing-release-stage2-graph-sha256"))

  // Negative 2: Reissued receipt with mutated x-release.row-contract-digests -> REJECTED!
  let exts_bad_rcd : Array[@ev.ExtensionSlot] = []
  for e in exts {
    if e.key == "x-release.row-contract-digests" {
      exts_bad_rcd.push({
        key: e.key,
        value: @ev.ExtStringArray(["T=" + q11_t_dig2]),
      })
    } else {
      exts_bad_rcd.push(e)
    }
  }
  let rec_bad_rcd = @ev.ReceiptV2::create(
    kind=rec.kind(),
    result=rec.result(),
    evidence_level=rec.evidence_level(),
    tree=rec.tree(),
    dirty_count=rec.dirty_count(),
    row=rec.row(),
    method_name=rec.method_name(),
    backend=rec.backend(),
    checker_digest=rec.checker_digest(),
    toolchain_digest=rec.toolchain_digest(),
    limits=rec.limits(),
    reads=rec.reads(),
    attachments=rec.attachments(),
    per_goal_axioms=rec.per_goal_axioms(),
    named_assumptions=rec.named_assumptions(),
    issuer=rec.issuer(),
    provenance=rec.provenance(),
    extensions=exts_bad_rcd,
    parent_digests=rec.parent_digests(),
  ).unwrap()
  let v_bad_rcd = validate_link_receipt_json(rec_bad_rcd.to_canonical_json(), req)
  assert_false(v_bad_rcd.ok)
  assert_true(
    v_bad_rcd.violations.contains("link-receipt-row-contract-digests-mismatch"),
  )
}

///|
test "W3-01 fu: reject omitted foreign_contract_ref with fc.UNRELATED discharge and reject untrusted checker/toolchain digests" {
  let l0 = @ev.SoundnessRecordLedger::empty()
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let dig_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk
  let fake_chk = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  let fake_tc = "tc:sha256:ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

  let rec_t = create_q11_evidence_receipt_v2(
    row_id="T",
    result=Proved,
    evidence_level=L3,
    symbol_name="x",
    contract_digest=dig_a,
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let rec_u_unrelated = create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.UNRELATED",
    evidence_level=L2,
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let rec_u_wit = create_q11_witness_receipt_v2(
    row_id="U",
    witness_kind=Q11_WITNESS_KIND_ITEM,
    provenance=FormalInhabitation,
    concrete_value="limbs = 16",
    item_kind=Some(ForeignContractItem),
    proposition="limbs < 2^29",
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let env_u_unrel = @ev.sha256_bytes_hex(@utf8.encode(rec_u_unrelated))
  let env_u_wit = @ev.sha256_bytes_hex(@utf8.encode(rec_u_wit))

  // Astra bypass 1a: U omits foreign_contract_ref + no expected_foreign_contracts + pinned fc.UNRELATED EasyCrypt discharge -> MUST FAIL!
  let row_t : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L3, backend="lean"),
    symbol_name: "x",
    contract_digest: dig_a,
    plain_uses: ["U"],
  }
  let row_u_no_ref : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("U", L2, backend="easycrypt"),
    is_foreign_contract: true,
    foreign_discharged: false,
    foreign_contract_ref: None,
    proposition: "limbs < 2^29",
    closure: Owed,
    receipt_verdict: None,
  }
  let res_bypass1a = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u_no_ref],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, rec_u_unrelated, rec_u_wit],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_unrel),
      ("witness:U", env_u_wit),
    ],
  })
  assert_eq(res_bypass1a.verdict, Failed)
  assert_true(
    res_bypass1a.error_codes.contains("Q11[missing-expected-foreign-contract]:U"),
  )

  // Astra bypass 1b: U omits foreign_contract_ref WITH expected_foreign_contracts=[("U","fc.U")] + pinned fc.UNRELATED discharge -> MUST FAIL!
  let res_bypass1b = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u_no_ref],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_foreign_contracts: [("U", "fc.U")],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, rec_u_unrelated, rec_u_wit],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_unrel),
      ("witness:U", env_u_wit),
    ],
  })
  assert_eq(res_bypass1b.verdict, Failed)
  assert_true(
    res_bypass1b.error_codes.contains("Q11[foreign-contract-ref-mismatch]:U"),
  )
  assert_true(
    res_bypass1b.error_codes.contains(
      "Q11[unverified-foreign-discharge]:U:policy-violation",
    ),
  )

  // Astra bypass 1c: U sets foreign_contract_ref="fc.UNRELATED" while expected is "fc.U" -> MUST FAIL!
  let row_u_unrel_ref : ReleaseLinkRow = {
    ..row_u_no_ref,
    foreign_contract_ref: Some("fc.UNRELATED"),
  }
  let res_bypass1c = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u_unrel_ref],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_foreign_contracts: [("U", "fc.U")],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, rec_u_unrelated, rec_u_wit],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_unrel),
      ("witness:U", env_u_wit),
    ],
  })
  assert_eq(res_bypass1c.verdict, Failed)
  assert_true(
    res_bypass1c.error_codes.contains("Q11[foreign-contract-ref-mismatch]:U"),
  )

  // Astra bypass 2a & 2b: Single L3 row T with forged toolchain_digest (tc:sha256:f*64) and checker_digest (e*64) -> MUST FAIL!
  let rec_t_forged = create_q11_evidence_receipt_v2(
    row_id="T",
    result=Proved,
    evidence_level=L3,
    symbol_name="x",
    contract_digest=dig_a,
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=fake_chk,
    toolchain_digest=fake_tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_t_forged = @ev.sha256_bytes_hex(@utf8.encode(rec_t_forged))
  let row_t_single : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L3, backend="lean"),
    symbol_name: "x",
    contract_digest: dig_a,
  }
  let res_bypass2a = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t_single],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t_forged],
    expected_receipt_envelopes: [("T", env_t_forged)],
  })
  assert_eq(res_bypass2a.verdict, Failed)
  assert_true(res_bypass2a.error_codes.contains("Q11[untrusted-checker-digest]:T"))
  assert_true(
    res_bypass2a.error_codes.contains("Q11[untrusted-toolchain-digest]:T"),
  )

  let res_bypass2b = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t_single],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t_forged],
    expected_receipt_envelopes: [("T", env_t_forged)],
  })
  assert_eq(res_bypass2b.verdict, Failed)
  assert_true(res_bypass2b.error_codes.contains("Q11[untrusted-checker-digest]:T"))
  assert_true(
    res_bypass2b.error_codes.contains("Q11[untrusted-toolchain-digest]:T"),
  )

  // Untrusted digests on foreign discharge & item witness & joint-GIVEN witness -> MUST FAIL!
  let rec_u_good = create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.U",
    evidence_level=L2,
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_u_good = @ev.sha256_bytes_hex(@utf8.encode(rec_u_good))
  let rec_u_wit_forged = create_q11_witness_receipt_v2(
    row_id="U",
    witness_kind=Q11_WITNESS_KIND_ITEM,
    provenance=FormalInhabitation,
    concrete_value="limbs = 16",
    item_kind=Some(ForeignContractItem),
    proposition="limbs < 2^29",
    tree_oid=q11_t_tree,
    backend="easycrypt",
    checker_digest=fake_chk,
    toolchain_digest=fake_tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_u_wit_forged = @ev.sha256_bytes_hex(@utf8.encode(rec_u_wit_forged))
  let row_u_good : ReleaseLinkRow = {
    ..row_u_no_ref,
    foreign_contract_ref: Some("fc.U"),
  }
  let res_forged_wit = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u_good],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_foreign_contracts: [("U", "fc.U")],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, rec_u_good, rec_u_wit_forged],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_good),
      ("witness:U", env_u_wit_forged),
    ],
  })
  assert_eq(res_forged_wit.verdict, Failed)
  assert_true(
    res_forged_wit.error_codes.contains("Q11[untrusted-checker-digest]:U"),
  )
  assert_true(
    res_forged_wit.error_codes.contains("Q11[untrusted-toolchain-digest]:U"),
  )

  // Forged checker/toolchain digest on joint-GIVEN witness -> MUST FAIL!
  let rec_jw_forged = create_q11_witness_receipt_v2(
    row_id="T",
    witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
    provenance=FormalInhabitation,
    concrete_value="x = 5",
    covered_premises=["G1"],
    premise_propositions=[("G1", "x > 0")],
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=fake_chk,
    toolchain_digest=fake_tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_jw_forged = @ev.sha256_bytes_hex(@utf8.encode(rec_jw_forged))
  let rec_g1 = create_q11_evidence_receipt_v2(
    row_id="G1",
    result=Proved,
    evidence_level=L3,
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_g1 = @ev.sha256_bytes_hex(@utf8.encode(rec_g1))
  let row_t_given : ReleaseLinkRow = { ..row_t_single, given: ["G1"] }
  let row_g1 : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("G1", L3, backend="lean"),
    proposition: "x > 0",
  }
  let res_forged_jw = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t_given, row_g1],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, rec_g1, rec_jw_forged],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("G1", env_g1),
      ("joint:T", env_jw_forged),
    ],
  })
  assert_eq(res_forged_jw.verdict, Failed)
  assert_true(
    res_forged_jw.error_codes.contains("Q11[untrusted-checker-digest]:T"),
  )
  assert_true(
    res_forged_jw.error_codes.contains("Q11[untrusted-toolchain-digest]:T"),
  )

  // Genuine positive control with explicit expected_foreign_contracts + checker/toolchain digests -> PASS!
  let res_pass = link_release_target({
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t, row_u_good],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_foreign_contracts: [("U", "fc.U")],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t, rec_u_good, rec_u_wit],
    expected_receipt_envelopes: [
      ("T", env_t),
      ("discharge:U", env_u_good),
      ("witness:U", env_u_wit),
    ],
  })
  assert_eq(res_pass.verdict, Passed)
}

///|
test "SF90-08: link_release_target verifies declared reads and proof attachments via Q01 ReadStore and AttachmentStore and rejects missing or altered inputs" {
  let dig_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-20T00:00:00Z",
    finished_at: "2026-12-20T00:00:01Z",
    exit_code: 0,
    tool: "lean",
    command: ["lake", "build", "MarsAudit"],
    host: "tyr",
  }
  let lean_src = @utf8.encode(
    "theorem sf90_08_audit_ok : 1 + 1 = 2 := rfl\n",
  )
  let lean_sha = @ev.sha256_bytes_hex(lean_src)
  let rs_ok = @ev.ReadStore::new()
  rs_ok.put_unverified_raw("libs/mars/lean/MarsAudit.lean", lean_src)
  let att_ok = @ev.AttachmentStore::new()
  let att_ref = att_ok.store_bytes(
    name="libs/mars/lean/MarsAudit.lean",
    media_type="text/plain",
    lean_src,
  )
  let rec_t = create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=L3,
    symbol_name="x",
    contract_digest=dig_a,
    tree_oid=q11_t_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
    reads=[{ path: "libs/mars/lean/MarsAudit.lean", sha256: lean_sha }],
    attachments=[att_ref],
  ).unwrap().to_canonical_json()
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let l0 = @ev.SoundnessRecordLedger::empty()
  let row_t : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("T", L3, backend="lean"),
    symbol_name: "x",
    contract_digest: dig_a,
  }
  let req : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("T", q11_t_tree),
    rows: [row_t],
    expected_contract_digests: [{ symbol_name: "x", expected_digest: dig_a }],
    expected_checker_digests: [chk],
    expected_toolchain_digests: [tc],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
    trusted_receipt_jsons: [rec_t],
    expected_receipt_envelopes: [("T", env_t)],
  }

  // 1. Positive: verified read_store + verified attachment_store -> PASS!
  let res_ok = link_release_target(
    req,
    attachment_store=Some(att_ok),
    read_store=Some(rs_ok),
  )
  assert_eq(res_ok.verdict, Passed)
  assert_eq(res_ok.error_codes.length(), 0)
  let link_json = res_ok.link_receipt.unwrap().to_canonical_json()
  let val_ok = validate_link_receipt_json(
    link_json,
    req,
    attachment_store=Some(att_ok),
    read_store=Some(rs_ok),
  )
  assert_true(val_ok.ok)

  // 2. Negative: missing read file -> ReadUnavailable!
  let rs_empty = @ev.ReadStore::new()
  let res_miss_rd = link_release_target(
    req,
    attachment_store=Some(att_ok),
    read_store=Some(rs_empty),
  )
  assert_eq(res_miss_rd.verdict, Failed)
  assert_true(
    res_miss_rd.error_codes.iter().any(fn(c) { c.contains("ReadUnavailable") }),
  )

  // 3. Negative: altered read bytes -> ReadDigestMismatch!
  let rs_bad = @ev.ReadStore::new()
  rs_bad.put_unverified_raw(
    "libs/mars/lean/MarsAudit.lean",
    @utf8.encode("theorem tampered : True := trivial\n"),
  )
  let res_bad_rd = link_release_target(
    req,
    attachment_store=Some(att_ok),
    read_store=Some(rs_bad),
  )
  assert_eq(res_bad_rd.verdict, Failed)
  assert_true(
    res_bad_rd.error_codes
    .iter()
    .any(fn(c) { c.contains("ReadDigestMismatch") }),
  )

  // 4. Negative: missing attachment -> AttachmentMissing!
  let att_empty = @ev.AttachmentStore::new()
  let res_miss_att = link_release_target(
    req,
    attachment_store=Some(att_empty),
    read_store=Some(rs_ok),
  )
  assert_eq(res_miss_att.verdict, Failed)
  assert_true(
    res_miss_att.error_codes
    .iter()
    .any(fn(c) { c.contains("AttachmentMissing") }),
  )

  // 5. Negative: altered attachment bytes (same length, 1 byte flipped) -> AttachmentDigestMismatch!
  let att_bad = @ev.AttachmentStore::new()
  att_bad.put_unverified_raw(
    lean_sha,
    @utf8.encode("theorem sf90_08_audit_no : 1 + 1 = 2 := rfl\n"),
  )
  let res_bad_att = link_release_target(
    req,
    attachment_store=Some(att_bad),
    read_store=Some(rs_ok),
  )
  assert_eq(res_bad_att.verdict, Failed)
  assert_true(
    res_bad_att.error_codes
    .iter()
    .any(fn(c) { c.contains("AttachmentDigestMismatch") }),
  )
}
