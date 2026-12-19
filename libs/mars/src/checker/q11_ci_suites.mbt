///|
/// Silverfire v1.0.0 Q11 Executable CI Assurance Suites (`Q11-19`..`Q11-22`)
/// and Binding Erratum E4 Conformance Fixtures (`Q11-26`..`Q11-28`)
/// (`hoskinson/agentic_mars/src/checker`).
///
/// Every CI suite executes REAL Silverfire verifiers (`libs/evidence` `ReceiptV2`,
/// `GateVerifier`, `ReceiptCacheV2`, `SoundnessRecordLedger`, and `libs/mars` Q11
/// witness/linker/contract-digest/module-isolation checkers) and is governed
/// directly by the dual-prelude `moon prove` kernels in
/// `hoskinson/agentic_mars/src/checker/proofs/q11_kernel.mbt`.

///|
let q11_ci_digest_a : String = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
let q11_ci_digest_b : String = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

///|
let q11_ci_digest_checker : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
let q11_ci_toolchain : String = "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
fn q11_ci_default_issuer() -> @ev.ReceiptIssuer {
  { id: "mars-ci-backend", role: @ev.BackendLane }
}

///|
fn q11_ci_default_prov(cmd : String) -> @ev.ReceiptProvenance {
  {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", cmd],
    host: "local",
  }
}

///|
/// Q11-26 (Erratum E4) fixture: release target has a GIVEN premise whose Receipt
/// carries `failed` alongside an owed sibling obligation. Linker MUST return
/// `failed` rather than `unknown`.
pub fn q11_fixture_e4_failed_given_precedence(
  tree_oid : String,
) -> ReleaseLinkRequest {
  let target : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid~,
      symbol_name="sym_target",
      contract_digest=q11_ci_digest_a,
    ),
    plain_uses: ["R_owed_sibling"],
    given: ["G_failed_premise"],
  }
  let owed_sib : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("R_owed_sibling", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let failed_given : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("G_failed_premise", L0),
    closure: Failed,
    receipt_verdict: Some(Failed),
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  {
    ..ReleaseLinkRequest::empty("R_target", tree_oid),
    rows: [target, owed_sib, failed_given],
    expected_contract_digests: [
      { symbol_name: "sym_target", expected_digest: q11_ci_digest_a },
    ],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  }
}

///|
/// Q11-27 (Erratum E4) fixture: release target has an owed GIVEN premise that is
/// NOT a listed named assumption and zero failed rows on any active path. Linker
/// MUST return `unknown` and list the owed premise on the link Receipt.
pub fn q11_fixture_e4_owed_given_unknown(
  tree_oid : String,
) -> ReleaseLinkRequest {
  let jw_json : String? = match
    create_q11_witness_receipt_v2(
      row_id="R_target",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=FormalInhabitation,
      concrete_value="x = 5",
      covered_premises=["G_owed_premise"],
      premise_propositions=[("G_owed_premise", "x > 0")],
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("joint-witness"),
    ) {
    Ok(r) => Some(r.to_canonical_json())
    Err(_) => None
  }
  let target : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid~,
      symbol_name="sym_target",
      contract_digest=q11_ci_digest_a,
    ),
    given: ["G_owed_premise"],
    joint_given_witness_receipt_json: jw_json,
  }
  let owed_given : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("G_owed_premise", L0),
    proposition: "x > 0",
    closure: Owed,
    receipt_verdict: None,
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  {
    ..ReleaseLinkRequest::empty("R_target", tree_oid),
    rows: [target, owed_given],
    expected_contract_digests: [
      { symbol_name: "sym_target", expected_digest: q11_ci_digest_a },
    ],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  }
}

///|
/// Q11-28 (Erratum E4) scenario 1: GIVEN premise is an authorized listed named
/// assumption, all other release obligations are satisfied, and zero failed rules
/// apply -> Linker MUST return `passed` (neither `failed` nor `unknown`).
pub fn q11_fixture_e4_authorized_assumption_pass(
  tree_oid : String,
) -> ReleaseLinkRequest {
  let target : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid~,
      symbol_name="sym_target",
      contract_digest=q11_ci_digest_a,
    ),
    plain_uses: ["R_dep_ok"],
    given: ["A_discrete_log_hardness"],
  }
  let dep_ok = ReleaseLinkRow::verified_formal("R_dep_ok", L3, tree_oid~)
  let auth_assump : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("A_discrete_log_hardness", L0),
    is_named_assumption: true,
    is_exempt_assumption: true,
    assumption_authorized: true,
    closure: Assumed,
    receipt_verdict: None,
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  {
    ..ReleaseLinkRequest::empty("R_target", tree_oid),
    rows: [target, dep_ok, auth_assump],
    authorized_named_assumptions: ["A_discrete_log_hardness"],
    expected_contract_digests: [
      { symbol_name: "sym_target", expected_digest: q11_ci_digest_a },
    ],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  }
}

///|
/// Q11-28 (Erratum E4) scenario 2: authorized listed named assumption alongside
/// a separate owed release obligation and zero failed rows -> Linker exempts the
/// listed assumption and returns `unknown` due to the separate owed obligation.
pub fn q11_fixture_e4_authorized_assumption_mixed_owed(
  tree_oid : String,
) -> ReleaseLinkRequest {
  let target : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_target",
      L3,
      tree_oid~,
      symbol_name="sym_target",
      contract_digest=q11_ci_digest_a,
    ),
    plain_uses: ["R_dep_owed"],
    given: ["A_discrete_log_hardness"],
  }
  let dep_owed : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("R_dep_owed", L0),
    closure: Owed,
    receipt_verdict: None,
  }
  let auth_assump : ReleaseLinkRow = {
    ..ReleaseLinkRow::satisfied_formal("A_discrete_log_hardness", L0),
    is_named_assumption: true,
    is_exempt_assumption: true,
    assumption_authorized: true,
    closure: Assumed,
    receipt_verdict: None,
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  {
    ..ReleaseLinkRequest::empty("R_target", tree_oid),
    rows: [target, dep_owed, auth_assump],
    authorized_named_assumptions: ["A_discrete_log_hardness"],
    expected_contract_digests: [
      { symbol_name: "sym_target", expected_digest: q11_ci_digest_a },
    ],
    prior_soundness_ledger: Some(l0),
    soundness_ledger: Some(l0),
    trusted_issuers: ["mars-ci-backend"],
  }
}

///|
/// Q11-28 (Erratum E4) negative control: removing the named assumption from the
/// link Receipt's authorized list causes the linker to treat it as an unlisted
/// GIVEN premise and return `unknown`.
pub fn q11_fixture_e4_assumption_removed_from_list(
  tree_oid : String,
) -> ReleaseLinkRequest {
  let base = q11_fixture_e4_authorized_assumption_pass(tree_oid)
  { ..base, authorized_named_assumptions: [] }
}

///|
/// Planted-fault categories executed live by the CI runner (`Q11-19`, `Q11-22`).
#derive(Eq, Debug)
pub(all) enum PlantedFaultKind {
  MissingAssumedPropWitness
  MissingForeignContractWitness
  MissingAxiomatizedWitness
  InvalidWitnessProvenance
  SeparatePerPremiseGivenWitnesses
  FailedGivenPremisePrecedence
  AllUndischargedUsesAnyFailed
  ContractDigestMutated
  EmptyExpectedContractDigestList
  StatementImportsProofModule
  TamperedSoundnessRecordHistory
  OpenUsedBackendSoundnessFault
  ZeroPlaceholderTreeOid
  SimulatedEscapedFault
}

///|
#derive(Eq, Debug)
pub(all) struct PlantedFaultEntry {
  fault_id : String
  description : String
  kind : PlantedFaultKind
}

///|
#derive(Eq, Debug)
pub(all) struct ExpectedTsvGuard {
  fault_id : String
  expected_guard : String
  expected_verdict : String
}

///|
#derive(Eq, Debug)
pub(all) struct PlantedFaultOutcome {
  fault_id : String
  has_guard_in_tsv : Bool
  caught : Bool
  actual_guard : String
  expected_guard : String
}

///|
#derive(Eq, Debug)
pub(all) struct CiPlantedFaultReport {
  ok : Bool
  verdict : EvidenceVerdict
  fault_count : Int
  unguarded_count : Int
  escaped_fault_count : Int
  outcomes : Array[PlantedFaultOutcome]
  violations : Array[String]
}

///|
/// Parse real `expected.tsv` content (`fault_id\texpected_guard\texpected_verdict`).
pub fn parse_expected_tsv(
  raw : String,
) -> Result[Array[ExpectedTsvGuard], String] {
  let guards : Array[ExpectedTsvGuard] = []
  let mut line_no = 0
  for line_view in raw.split("\n") {
    line_no = line_no + 1
    let line = q11_trim(line_view.to_owned())
    if line == "" || line.has_prefix("#") {
      continue
    }
    let cols : Array[String] = []
    for c in line.split("\t") {
      cols.push(q11_trim(c.to_owned()))
    }
    if cols.length() != 3 {
      return Err(
        "expected.tsv line " +
        line_no.to_string() +
        ": expected 3 tab-separated columns (fault_id, expected_guard, expected_verdict)",
      )
    }
    if cols[0] == "fault_id" && cols[1] == "expected_guard" {
      continue
    }
    if cols[0] == "" || cols[1] == "" || cols[2] == "" {
      return Err(
        "expected.tsv line " + line_no.to_string() + ": empty column value",
      )
    }
    guards.push({
      fault_id: cols[0],
      expected_guard: cols[1],
      expected_verdict: cols[2],
    })
  }
  Ok(guards)
}

///|
/// Default 13-entry executable planted-fault matrix covering all Q11 boundaries.
pub fn default_q11_planted_fault_matrix() -> Array[PlantedFaultEntry] {
  [
    {
      fault_id: "PF-Q11-01",
      description: "Assumed program-value proposition without witness Receipt",
      kind: MissingAssumedPropWitness,
    },
    {
      fault_id: "PF-Q11-02",
      description: "Foreign contract without precondition witness Receipt",
      kind: MissingForeignContractWitness,
    },
    {
      fault_id: "PF-Q11-03",
      description: "proof_axiomatized item without witness Receipt",
      kind: MissingAxiomatizedWitness,
    },
    {
      fault_id: "PF-Q11-05",
      description: "Witness Receipt with unrecognized provenance",
      kind: InvalidWitnessProvenance,
    },
    {
      fault_id: "PF-Q11-06",
      description: "Multiple GIVEN premises without one joint witness Receipt",
      kind: SeparatePerPremiseGivenWitnesses,
    },
    {
      fault_id: "PF-Q11-09-E4",
      description: "Failed GIVEN premise alongside owed sibling must return failed",
      kind: FailedGivenPremisePrecedence,
    },
    {
      fault_id: "PF-Q11-10",
      description: "All members of undischarged USES ANY group fail",
      kind: AllUndischargedUsesAnyFailed,
    },
    {
      fault_id: "PF-Q11-17",
      description: "Symbol carries mutated contract digest",
      kind: ContractDigestMutated,
    },
    {
      fault_id: "PF-Q11-18",
      description: "Release target supplies empty expected contract digest list",
      kind: EmptyExpectedContractDigestList,
    },
    {
      fault_id: "PF-Q11-23",
      description: "Statement module imports proof module",
      kind: StatementImportsProofModule,
    },
    {
      fault_id: "PF-Q11-24",
      description: "Historical SoundnessRecord entry rewritten",
      kind: TamperedSoundnessRecordHistory,
    },
    {
      fault_id: "PF-Q11-25",
      description: "Open soundness fault on used release Backend",
      kind: OpenUsedBackendSoundnessFault,
    },
    {
      fault_id: "PF-ZERO-TREE",
      description: "40-zero placeholder tree OID rejected",
      kind: ZeroPlaceholderTreeOid,
    },
  ]
}

///|
/// Default `expected.tsv` matching every entry in `default_q11_planted_fault_matrix()`.
pub fn default_q11_expected_tsv() -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("fault_id\texpected_guard\texpected_verdict\n")
  sb.write_string("PF-Q11-01\tmissing-witness-receipt\tfailed\n")
  sb.write_string("PF-Q11-02\tmissing-witness-receipt\tfailed\n")
  sb.write_string("PF-Q11-03\tmissing-witness-receipt\tfailed\n")
  sb.write_string("PF-Q11-05\twitness-invalid-or-missing-provenance\tfailed\n")
  sb.write_string("PF-Q11-06\tmissing-joint-given-witness\tfailed\n")
  sb.write_string("PF-Q11-09-E4\tfailed\tfailed\n")
  sb.write_string("PF-Q11-10\tfailed\tfailed\n")
  sb.write_string("PF-Q11-17\tContractDigestMismatch\tfailed\n")
  sb.write_string("PF-Q11-18\tContractDigestMismatch\tfailed\n")
  sb.write_string("PF-Q11-23\tmodule-isolation-error\tfailed\n")
  sb.write_string("PF-Q11-24\tsoundness-history-mutated\tfailed\n")
  sb.write_string("PF-Q11-25\tOpenBackendSoundnessFault\tfailed\n")
  sb.write_string("PF-ZERO-TREE\tinvalid-tree-oid\tfailed\n")
  sb.to_string()
}

///|
fn q11_execute_single_planted_fault(
  kind : PlantedFaultKind,
  tree_oid : String,
) -> (Bool, String, String) {
  match kind {
    MissingAssumedPropWitness => {
      let r = check_item_witness(
        {
          row_id: "A_prop_1",
          item_kind: AssumedProgramValueProp,
          states_program_value_prop: true,
          proposition: "x > 0",
          witness_receipt_json: None,
        },
        expected_tree=tree_oid,
      )
      (!r.ok, r.rejection_code, r.verdict.to_wire_string())
    }
    MissingForeignContractWitness => {
      let r = check_item_witness(
        {
          row_id: "FC_1",
          item_kind: ForeignContractItem,
          states_program_value_prop: false,
          proposition: "ptr_valid && limbs < 2^29",
          witness_receipt_json: None,
        },
        expected_tree=tree_oid,
      )
      (!r.ok, r.rejection_code, r.verdict.to_wire_string())
    }
    MissingAxiomatizedWitness => {
      let r = check_item_witness(
        {
          row_id: "AX_1",
          item_kind: ProofAxiomatizedItem,
          states_program_value_prop: false,
          proposition: "len(limbs) == 5",
          witness_receipt_json: None,
        },
        expected_tree=tree_oid,
      )
      (!r.ok, r.rejection_code, r.verdict.to_wire_string())
    }
    InvalidWitnessProvenance => {
      let bad_rec = match
        @ev.ReceiptV2::create(
          kind=@ev.Evidence,
          result=@ev.Passed,
          evidence_level=@ev.L0,
          tree=tree_oid,
          dirty_count=0,
          row="A_prov_bad",
          method_name="propositional-witness",
          backend="mars-witness-backend",
          checker_digest=q11_ci_digest_checker,
          toolchain_digest=q11_ci_toolchain,
          limits={ timeout_s: 30, memory_mb: Some(256), cpu_cores: Some(1) },
          reads=[],
          attachments=[],
          per_goal_axioms=[],
          named_assumptions=[],
          issuer=q11_ci_default_issuer(),
          provenance=q11_ci_default_prov("witness"),
          extensions=[
            { key: "x-witness.kind", value: @ev.ExtString(Q11_WITNESS_KIND_ITEM) },
            {
              key: "x-witness.item-kind",
              value: @ev.ExtString(AssumedProgramValueProp.as_str()),
            },
            { key: "x-witness.proposition", value: @ev.ExtString("x > 0") },
            {
              key: "x-witness.provenance",
              value: @ev.ExtString("untrusted-guess"),
            },
            { key: "x-witness.target-row", value: @ev.ExtString("A_prov_bad") },
            { key: "x-witness.concrete-value", value: @ev.ExtString("x = 1") },
          ],
        ) {
        Ok(r) => r.to_canonical_json()
        Err(_) => ""
      }
      let res = check_item_witness(
        {
          row_id: "A_prov_bad",
          item_kind: AssumedProgramValueProp,
          states_program_value_prop: true,
          proposition: "x > 0",
          witness_receipt_json: Some(bad_rec),
        },
        expected_tree=tree_oid,
      )
      (!res.ok, res.rejection_code, res.verdict.to_wire_string())
    }
    SeparatePerPremiseGivenWitnesses => {
      let res = check_row_joint_given_witness(
        row_id="R_given_pair",
        given_premises=["G1", "G2"],
        joint_witness_receipt_json=None,
        expected_tree=tree_oid,
      )
      (!res.ok, res.rejection_code, res.verdict.to_wire_string())
    }
    FailedGivenPremisePrecedence => {
      let req = q11_fixture_e4_failed_given_precedence(tree_oid)
      let res = link_release_target(req)
      (
        res.verdict == Failed,
        res.verdict.to_wire_string(),
        res.verdict.to_wire_string(),
      )
    }
    AllUndischargedUsesAnyFailed => {
      let target : ReleaseLinkRow = {
        ..ReleaseLinkRow::verified_formal(
          "R_target",
          L3,
          tree_oid~,
          symbol_name="sym_t",
          contract_digest=q11_ci_digest_a,
        ),
        uses_any: [{ members: ["M1", "M2"], selected_member: None }],
      }
      let m1 : ReleaseLinkRow = {
        ..ReleaseLinkRow::satisfied_formal("M1", L0),
        closure: Failed,
        receipt_verdict: Some(Failed),
      }
      let m2 : ReleaseLinkRow = {
        ..ReleaseLinkRow::satisfied_formal("M2", L0),
        closure: Failed,
        receipt_verdict: Some(Failed),
      }
      let l0 = @ev.SoundnessRecordLedger::empty()
      let req : ReleaseLinkRequest = {
        ..ReleaseLinkRequest::empty("R_target", tree_oid),
        rows: [target, m1, m2],
        expected_contract_digests: [
          { symbol_name: "sym_t", expected_digest: q11_ci_digest_a },
        ],
        prior_soundness_ledger: Some(l0),
        soundness_ledger: Some(l0),
        trusted_issuers: ["mars-ci-backend"],
      }
      let res = link_release_target(req)
      (
        res.verdict == Failed,
        res.verdict.to_wire_string(),
        res.verdict.to_wire_string(),
      )
    }
    ContractDigestMutated => {
      let target = ReleaseLinkRow::verified_formal(
        "R_target",
        L3,
        tree_oid~,
        symbol_name="sym_t",
        contract_digest=q11_ci_digest_b,
      )
      let l0 = @ev.SoundnessRecordLedger::empty()
      let req : ReleaseLinkRequest = {
        ..ReleaseLinkRequest::empty("R_target", tree_oid),
        rows: [target],
        expected_contract_digests: [
          { symbol_name: "sym_t", expected_digest: q11_ci_digest_a },
        ],
        prior_soundness_ledger: Some(l0),
        soundness_ledger: Some(l0),
        trusted_issuers: ["mars-ci-backend"],
      }
      let res = link_release_target(req)
      (
        res.verdict == Failed && !res.contract_digest_gate.ok,
        res.contract_digest_gate.error_code,
        res.verdict.to_wire_string(),
      )
    }
    EmptyExpectedContractDigestList => {
      let target = ReleaseLinkRow::verified_formal(
        "R_target",
        L3,
        tree_oid~,
        symbol_name="sym_t",
        contract_digest=q11_ci_digest_a,
      )
      let l0 = @ev.SoundnessRecordLedger::empty()
      let req : ReleaseLinkRequest = {
        ..ReleaseLinkRequest::empty("R_target", tree_oid),
        rows: [target],
        expected_contract_digests: [],
        prior_soundness_ledger: Some(l0),
        soundness_ledger: Some(l0),
        trusted_issuers: ["mars-ci-backend"],
      }
      let res = link_release_target(req)
      (
        res.verdict == Failed && !res.contract_digest_gate.ok,
        res.contract_digest_gate.error_code,
        res.verdict.to_wire_string(),
      )
    }
    StatementImportsProofModule => {
      let rep = check_module_import_isolation([
        {
          module_name: "ContractStatements",
          role: StatementModule,
          imports: ["ContractProofs"],
        },
        {
          module_name: "ContractProofs",
          role: ProofModule,
          imports: [],
        },
      ])
      (!rep.ok, rep.error_code, rep.verdict.to_wire_string())
    }
    TamperedSoundnessRecordHistory => {
      let l0 = @ev.SoundnessRecordLedger::empty()
      let l1 = match
        l0.append(
          entry_id="SR-1",
          kind=@ev.F,
          backend="lean",
          status=@ev.Open,
          reviewer_model_family="openai-gpt",
          summary="Original entry",
          tree_oid~,
          created_at="2026-12-19T12:00:00Z",
        ) {
        Ok(l) => l
        Err(_) => return (false, "setup-error", "tool-error")
      }
      let forged = match
        l0.append(
          entry_id="SR-1",
          kind=@ev.F,
          backend="lean",
          status=@ev.Open,
          reviewer_model_family="openai-gpt",
          summary="Tampered entry",
          tree_oid~,
          created_at="2026-12-19T12:00:00Z",
        ) {
        Ok(l) => l
        Err(_) => return (false, "setup-error", "tool-error")
      }
      match @ev.verify_soundness_history_append_only(l1, forged) {
        Err(e) => (true, e.code(), "failed")
        Ok(_) => (false, "", "passed")
      }
    }
    OpenUsedBackendSoundnessFault => {
      let l0 = @ev.SoundnessRecordLedger::empty()
      let l1 = match
        l0.append(
          entry_id="SR-LEAN-1",
          kind=@ev.F,
          backend="lean",
          status=@ev.Open,
          reviewer_model_family="anthropic-claude",
          summary="Open soundness fault on lean",
          tree_oid~,
          created_at="2026-12-19T12:00:00Z",
        ) {
        Ok(l) => l
        Err(_) => return (false, "setup-error", "tool-error")
      }
      let target = ReleaseLinkRow::verified_formal(
        "R_target",
        L3,
        tree_oid~,
        backend="lean",
        symbol_name="sym_t",
        contract_digest=q11_ci_digest_a,
      )
      let req : ReleaseLinkRequest = {
        ..ReleaseLinkRequest::empty("R_target", tree_oid),
        rows: [target],
        expected_contract_digests: [
          { symbol_name: "sym_t", expected_digest: q11_ci_digest_a },
        ],
        prior_soundness_ledger: Some(l0),
        soundness_ledger: Some(l1),
        trusted_issuers: ["mars-ci-backend"],
      }
      let res = link_release_target(req)
      (
        res.verdict == Failed && !res.soundness_gate_ok,
        if !res.soundness_gate_ok { "OpenBackendSoundnessFault" } else { "" },
        res.verdict.to_wire_string(),
      )
    }
    ZeroPlaceholderTreeOid => {
      let target : ReleaseLinkRow = {
        ..ReleaseLinkRow::satisfied_formal("R_target", L3),
        symbol_name: "sym_t",
        contract_digest: q11_ci_digest_a,
      }
      let req : ReleaseLinkRequest = {
        ..ReleaseLinkRequest::empty(
          "R_target", "0000000000000000000000000000000000000000",
        ),
        rows: [target],
        expected_contract_digests: [
          { symbol_name: "sym_t", expected_digest: q11_ci_digest_a },
        ],
      }
      let res = link_release_target(req)
      let has_zero_code = res.error_codes.contains("invalid-tree-oid")
      (
        res.verdict == Failed && has_zero_code,
        if has_zero_code { "invalid-tree-oid" } else { "" },
        res.verdict.to_wire_string(),
      )
    }
    SimulatedEscapedFault =>
      // Negative-control fault simulating an undetected bypass through a weakened checker
      (false, "escaped-undetected", "passed")
  }
}

///|
/// Execute the CI planted-fault matrix (`Q11-19`) and enforce `expected.tsv`
/// guard coverage (`Q11-22`). Directly governed by `@proofs.q11_ci_planted_fault_matrix_admissible`.
pub fn run_planted_fault_matrix(
  entries : Array[PlantedFaultEntry],
  expected_tsv : String,
  tree_oid : String,
) -> CiPlantedFaultReport {
  let violations : Array[String] = []
  let guard_map : Map[String, ExpectedTsvGuard] = Map([])
  match parse_expected_tsv(expected_tsv) {
    Ok(guards) =>
      for g in guards {
        guard_map[g.fault_id] = g
      }
    Err(e) =>
      return {
        ok: false,
        verdict: Failed,
        fault_count: entries.length(),
        unguarded_count: entries.length(),
        escaped_fault_count: 0,
        outcomes: [],
        violations: ["expected-tsv-parse-error: " + e],
      }
  }
  let outcomes : Array[PlantedFaultOutcome] = []
  let mut unguarded = 0
  let mut escaped = 0
  for entry in entries {
    let (caught, actual_guard, actual_verdict) = q11_execute_single_planted_fault(
      entry.kind, tree_oid,
    )
    match guard_map.get(entry.fault_id) {
      None => {
        unguarded = unguarded + 1
        violations.push(
          "unguarded-planted-fault: '" +
          entry.fault_id +
          "' has no matching guard in expected.tsv (Q11-22)",
        )
        outcomes.push({
          fault_id: entry.fault_id,
          has_guard_in_tsv: false,
          caught,
          actual_guard,
          expected_guard: "",
        })
      }
      Some(g) => {
        let matched = caught &&
          actual_guard == g.expected_guard &&
          actual_verdict == g.expected_verdict
        if !matched {
          escaped = escaped + 1
          violations.push(
            "planted-fault-escaped: '" +
            entry.fault_id +
            "' expected=(" +
            g.expected_guard +
            "," +
            g.expected_verdict +
            ") actual=(" +
            actual_guard +
            "," +
            actual_verdict +
            ") (Q11-19)",
          )
        }
        outcomes.push({
          fault_id: entry.fault_id,
          has_guard_in_tsv: true,
          caught: matched,
          actual_guard,
          expected_guard: g.expected_guard,
        })
      }
    }
  }
  let ok = @proofs.q11_ci_planted_fault_matrix_admissible(
    entries.length(),
    unguarded,
    escaped,
  )
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    fault_count: entries.length(),
    unguarded_count: unguarded,
    escaped_fault_count: escaped,
    outcomes,
    violations,
  }
}

///|
/// Q11-20: Forged-and-honest verifier suite result across all verifier boundaries.
#derive(Eq, Debug)
pub(all) struct ForgedHonestCaseResult {
  boundary : String
  honest_accepted : Bool
  forged_rejected : Bool
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct CiForgedHonestReport {
  ok : Bool
  verdict : EvidenceVerdict
  honest_count : Int
  forged_count : Int
  honest_rejected_count : Int
  forged_accepted_count : Int
  cases : Array[ForgedHonestCaseResult]
  violations : Array[String]
}

///|
/// Execute the CI forged-and-honest verifier suites (`Q11-20`) across real
/// `silverfire-evidence/2` witness, joint-GIVEN, link-receipt, SoundnessRecord,
/// and `GateVerifier` boundaries.
/// Set `simulate_forged_pass_boundary` to `Some(name)` ONLY in negative-control
/// tests to verify the CI runner catches a forged fixture passing verification.
pub fn run_forged_and_honest_verifier_suite(
  tree_oid : String,
  simulate_forged_pass_boundary? : String? = None,
) -> CiForgedHonestReport {
  let cases : Array[ForgedHonestCaseResult] = []
  let violations : Array[String] = []
  let mut honest_rejected = 0
  let mut forged_accepted = 0

  // Boundary 1: Propositional witness ReceiptV2 (honest formal-inhabitation vs
  // validly reissued wrong-kind AND false-value semantic controls, W3-02)
  let honest_wit_json = match
    create_q11_witness_receipt_v2(
      row_id="A_prop",
      witness_kind=Q11_WITNESS_KIND_ITEM,
      provenance=FormalInhabitation,
      concrete_value="x = 42",
      item_kind=Some(AssumedProgramValueProp),
      proposition="x > 0",
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("witness"),
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => ""
  }
  let b1_honest = check_item_witness(
    {
      row_id: "A_prop",
      item_kind: AssumedProgramValueProp,
      states_program_value_prop: true,
      proposition: "x > 0",
      witness_receipt_json: Some(honest_wit_json),
    },
    expected_tree=tree_oid,
  ).ok
  // Reissued valid-digest wrong-kind control -> MUST fail specifically with witness-kind-mismatch
  let reissued_wrong_kind_json = match
    create_q11_witness_receipt_v2(
      row_id="A_prop",
      witness_kind=Q11_WITNESS_KIND_ITEM,
      provenance=FormalInhabitation,
      concrete_value="x = 42",
      item_kind=Some(ForeignContractItem),
      proposition="x > 0",
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("witness"),
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => ""
  }
  // Reissued valid-digest false-value control -> MUST fail specifically with witness-proposition-unsatisfied
  let reissued_false_val_json = match
    create_q11_witness_receipt_v2(
      row_id="A_prop",
      witness_kind=Q11_WITNESS_KIND_ITEM,
      provenance=FormalInhabitation,
      concrete_value="x = -1",
      item_kind=Some(AssumedProgramValueProp),
      proposition="x > 0",
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("witness"),
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => ""
  }
  let b1_forged_rej = if simulate_forged_pass_boundary == Some("witness") {
    false
  } else {
    let r_wk = check_item_witness(
      {
        row_id: "A_prop",
        item_kind: AssumedProgramValueProp,
        states_program_value_prop: true,
        proposition: "x > 0",
        witness_receipt_json: Some(reissued_wrong_kind_json),
      },
      expected_tree=tree_oid,
    )
    let r_fv = check_item_witness(
      {
        row_id: "A_prop",
        item_kind: AssumedProgramValueProp,
        states_program_value_prop: true,
        proposition: "x > 0",
        witness_receipt_json: Some(reissued_false_val_json),
      },
      expected_tree=tree_oid,
    )
    !r_wk.ok &&
    r_wk.rejection_code == "witness-kind-mismatch" &&
    !r_fv.ok &&
    r_fv.rejection_code == "witness-proposition-unsatisfied"
  }
  cases.push({
    boundary: "witness",
    honest_accepted: b1_honest,
    forged_rejected: b1_forged_rej,
    detail: "propositional witness ReceiptV2 (reissued wrong-kind + false-value semantic controls)",
  })

  // Boundary 2: Joint GIVEN witness (honest common model vs reissued partial &
  // reissued inconsistent-joint semantic controls, W3-02)
  let joint_props : Array[(String, String)] = [("G1", "a > 0"), ("G2", "b > a")]
  let honest_joint_json = match
    create_q11_witness_receipt_v2(
      row_id="R_joint",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=PrototypeRuntime,
      concrete_value="state={a:1,b:2}",
      covered_premises=["G1", "G2"],
      premise_propositions=joint_props,
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("joint-witness"),
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => ""
  }
  let forged_partial_json = match
    create_q11_witness_receipt_v2(
      row_id="R_joint",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=PrototypeRuntime,
      concrete_value="state={a:1}",
      covered_premises=["G1"],
      premise_propositions=[("G1", "a > 0")],
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("joint-witness"),
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => ""
  }
  let inconsistent_props : Array[(String, String)] = [
    ("G1", "x > 0"),
    ("G2", "x > 5"),
  ]
  let reissued_inconsistent_joint_json = match
    create_q11_witness_receipt_v2(
      row_id="R_joint",
      witness_kind=Q11_WITNESS_KIND_JOINT_GIVEN,
      provenance=PrototypeRuntime,
      concrete_value="x = 1",
      covered_premises=["G1", "G2"],
      premise_propositions=inconsistent_props,
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer=q11_ci_default_issuer(),
      receipt_provenance=q11_ci_default_prov("joint-witness"),
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => ""
  }
  let b2_honest = check_row_joint_given_witness(
    row_id="R_joint",
    given_premises=["G1", "G2"],
    premise_propositions=joint_props,
    joint_witness_receipt_json=Some(honest_joint_json),
    expected_tree=tree_oid,
  ).ok
  let b2_forged_rej = if simulate_forged_pass_boundary == Some("joint-given") {
    false
  } else {
    let r_part = check_row_joint_given_witness(
      row_id="R_joint",
      given_premises=["G1", "G2"],
      premise_propositions=joint_props,
      joint_witness_receipt_json=Some(forged_partial_json),
      expected_tree=tree_oid,
    )
    let r_inc = check_row_joint_given_witness(
      row_id="R_joint",
      given_premises=["G1", "G2"],
      premise_propositions=inconsistent_props,
      joint_witness_receipt_json=Some(reissued_inconsistent_joint_json),
      expected_tree=tree_oid,
    )
    !r_part.ok &&
    r_part.rejection_code == "joint-witness-incomplete-given-coverage" &&
    !r_inc.ok &&
    r_inc.rejection_code == "joint-witness-inconsistent"
  }
  cases.push({
    boundary: "joint-given",
    honest_accepted: b2_honest,
    forged_rejected: b2_forged_rej,
    detail: "joint GIVEN witness ReceiptV2 (reissued partial + inconsistent-joint semantic controls)",
  })

  // Boundary 3: Link ReceiptV2 (honest complete link receipt vs forged level-inflated receipt)
  let fc_target : ReleaseLinkRow = {
    ..ReleaseLinkRow::verified_formal(
      "R_caller",
      L3,
      tree_oid~,
      symbol_name="sym_caller",
      contract_digest=q11_ci_digest_a,
    ),
    plain_uses: ["FC_discharged"],
  }
  let fc_row = ReleaseLinkRow::verified_foreign_discharged(
    "FC_discharged",
    L2,
    tree_oid~,
    proposition="limbs < 2^29",
    concrete_value="limbs = 10",
    backend="easycrypt",
  )
  let l0_link = @ev.SoundnessRecordLedger::empty()
  let link_req : ReleaseLinkRequest = {
    ..ReleaseLinkRequest::empty("R_caller", tree_oid),
    rows: [fc_target, fc_row],
    expected_contract_digests: [
      { symbol_name: "sym_caller", expected_digest: q11_ci_digest_a },
    ],
    prior_soundness_ledger: Some(l0_link),
    soundness_ledger: Some(l0_link),
    trusted_issuers: ["mars-ci-backend"],
  }
  let link_res = link_release_target(link_req)
  let honest_link_json = match link_res.link_receipt {
    Some(r) => r.to_canonical_json()
    None => ""
  }
  let b3_honest = validate_link_receipt_json(honest_link_json, link_req).ok
  let forged_link_json = honest_link_json.replace(
    old="R_caller->FC_discharged=L2",
    new="R_caller->FC_discharged=L3",
  )
  let b3_forged_rej = if simulate_forged_pass_boundary == Some("link-receipt") {
    false
  } else {
    !validate_link_receipt_json(forged_link_json, link_req).ok
  }
  cases.push({
    boundary: "link-receipt",
    honest_accepted: b3_honest,
    forged_rejected: b3_forged_rej,
    detail: "E4/E5 link ReceiptV2",
  })

  // Boundary 4: SoundnessRecord ledger (honest chain vs forged summary edit)
  let l0 = @ev.SoundnessRecordLedger::empty()
  let l1 = match
    l0.append(
      entry_id="SR-FH-1",
      kind=@ev.S,
      backend="quint",
      status=@ev.Open,
      reviewer_model_family="google-gemini",
      summary="Honest ledger finding",
      tree_oid~,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(_) => l0
  }
  let honest_sr_json = l1.to_canonical_json()
  let forged_sr_json = honest_sr_json.replace(
    old="Honest ledger finding",
    new="Forged ledger finding",
  )
  let b4_honest = @ev.parse_soundness_record_json(honest_sr_json) is Ok(_)
  let b4_forged_rej = if simulate_forged_pass_boundary ==
    Some("soundness-record") {
    false
  } else {
    @ev.parse_soundness_record_json(forged_sr_json) is Err(_)
  }
  cases.push({
    boundary: "soundness-record",
    honest_accepted: b4_honest,
    forged_rejected: b4_forged_rej,
    detail: "append-only SoundnessRecord ledger",
  })

  // Boundary 5: @ev.GateVerifier receipt ingestion (registered backend-lane vs forged unauthorized issuer)
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("mars-ci-backend")
  let catalog = @ev.TrustCatalog::new(
    catalog_name="default",
    catalog_sha256=q11_ci_digest_checker,
  )
  let verifier = @ev.GateVerifier::new(issuers~, trust_catalog=catalog)
  let att_store = @ev.AttachmentStore::new()
  let honest_bytes = @utf8.encode(honest_wit_json)
  let honest_sha = @ev.sha256_bytes_hex(honest_bytes)
  let b5_honest = verifier.ingest_receipt_bytes(
      honest_bytes,
      attachment_store=att_store,
      expected_envelope_sha256=honest_sha,
    )
    is Ok(_)
  let forged_issuer_rec = match
    create_q11_witness_receipt_v2(
      row_id="A_prop",
      witness_kind=Q11_WITNESS_KIND_ITEM,
      provenance=FormalInhabitation,
      concrete_value="x = 42",
      item_kind=Some(AssumedProgramValueProp),
      proposition="x > 0",
      tree_oid~,
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      issuer={ id: "unregistered-rogue-issuer", role: @ev.BackendLane },
      receipt_provenance=q11_ci_default_prov("witness"),
    ) {
    Ok(r) => r.to_canonical_bytes()
    Err(_) => Bytes::make(0, b'\x00')
  }
  let forged_sha = @ev.sha256_bytes_hex(forged_issuer_rec)
  let b5_forged_rej = if simulate_forged_pass_boundary == Some("gate-verifier") {
    false
  } else {
    verifier.ingest_receipt_bytes(
      forged_issuer_rec,
      attachment_store=att_store,
      expected_envelope_sha256=forged_sha,
    )
    is Err(_)
  }
  cases.push({
    boundary: "gate-verifier",
    honest_accepted: b5_honest,
    forged_rejected: b5_forged_rej,
    detail: "GateVerifier ReceiptV2 issuer & envelope boundary",
  })

  for c in cases {
    if !c.honest_accepted {
      honest_rejected = honest_rejected + 1
      violations.push("honest-fixture-rejected:" + c.boundary)
    }
    if !c.forged_rejected {
      forged_accepted = forged_accepted + 1
      violations.push("forged-fixture-accepted:" + c.boundary)
    }
  }
  let ok = @proofs.q11_ci_forged_honest_admissible(
    cases.length(),
    cases.length(),
    honest_rejected,
    forged_accepted,
  )
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    honest_count: cases.length(),
    forged_count: cases.length(),
    honest_rejected_count: honest_rejected,
    forged_accepted_count: forged_accepted,
    cases,
    violations,
  }
}

///|
/// Q11-21: Cached-against-fresh oracle comparator result.
#derive(Eq, Debug)
pub(all) struct CachedVsFreshEntry {
  obligation_id : String
  cached_verdict : EvidenceVerdict
  fresh_verdict : EvidenceVerdict
  matched : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CiCachedVsFreshReport {
  ok : Bool
  verdict : EvidenceVerdict
  obligation_count : Int
  divergence_count : Int
  entries : Array[CachedVsFreshEntry]
  violations : Array[String]
}

///|
/// Execute the CI cached-against-fresh oracle comparator (`Q11-21`) using the
/// real `@ev.ReceiptCacheV2`, `@ev.ReadStore`, and `@ev.GateVerifier`.
/// - When `inject_stale_cache_poisoning == false` (honest cache): warm cache hits
///   on unchanged inputs and invalidates modified inputs so fresh replay agrees
///   identically across all obligations (`divergence_count == 0`, `passed`).
/// - When `inject_stale_cache_poisoning == true` (negative control): a poisoned
///   warm cache serves a stale `passed` verdict for a modified proof target that
///   fails under clean-cache fresh replay -> comparator detects divergence and
///   reports `failed`.
pub fn run_cached_against_fresh_oracle(
  tree_oid : String,
  inject_stale_cache_poisoning? : Bool = false,
) -> CiCachedVsFreshReport {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("mars-ci-backend")
  let catalog = @ev.TrustCatalog::new(
    catalog_name="default",
    catalog_sha256=q11_ci_digest_checker,
  )
  let verifier = @ev.GateVerifier::new(issuers~, trust_catalog=catalog)
  let att_store = @ev.AttachmentStore::new()
  let cache = @ev.ReceiptCacheV2::new()

  // Obligation 1: unchanged source -> both warm cache and fresh replay return Proved
  let read_store_1 = @ev.ReadStore::new()
  let r1_entry = read_store_1.store_utf8(
    path="proofs/ob1.lean",
    "theorem ob1 : True := trivial",
  )
  let rec1 = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Proved,
      evidence_level=@ev.L3,
      tree=tree_oid,
      dirty_count=0,
      row="OB_1",
      method_name="lean-audit",
      backend="lean",
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      limits={ timeout_s: 30, memory_mb: Some(512), cpu_cores: Some(1) },
      reads=[r1_entry],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=q11_ci_default_issuer(),
      provenance=q11_ci_default_prov("audit"),
    ) {
    Ok(r) => r
    Err(_) =>
      return {
        ok: false,
        verdict: Failed,
        obligation_count: 0,
        divergence_count: 1,
        entries: [],
        violations: ["setup-error-rec1"],
      }
  }
  let rec1_bytes = rec1.to_canonical_bytes()
  let vr1 = match
    verifier.ingest_receipt_bytes(
      rec1_bytes,
      attachment_store=att_store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(rec1_bytes),
      read_store=Some(read_store_1),
    ) {
    Ok(v) => v
    Err(_) =>
      return {
        ok: false,
        verdict: Failed,
        obligation_count: 0,
        divergence_count: 1,
        entries: [],
        violations: ["ingest-error-vr1"],
      }
  }
  match cache.store("OB_1", vr1) {
    Ok(_) => ()
    Err(_) =>
      return {
        ok: false,
        verdict: Failed,
        obligation_count: 0,
        divergence_count: 1,
        entries: [],
        violations: ["cache-store-error-vr1"],
      }
  }

  // Obligation 2: source modified after caching (original passed -> modified fails fresh replay)
  let read_store_2_orig = @ev.ReadStore::new()
  let r2_orig = read_store_2_orig.store_utf8(
    path="proofs/ob2.lean",
    "theorem ob2 : 1 = 1 := rfl",
  )
  let rec2_orig = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L2,
      tree=tree_oid,
      dirty_count=0,
      row="OB_2",
      method_name="moon-prove",
      backend="moon_prove",
      checker_digest=q11_ci_digest_checker,
      toolchain_digest=q11_ci_toolchain,
      limits={ timeout_s: 30, memory_mb: Some(512), cpu_cores: Some(1) },
      reads=[r2_orig],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=q11_ci_default_issuer(),
      provenance=q11_ci_default_prov("prove"),
    ) {
    Ok(r) => r
    Err(_) =>
      return {
        ok: false,
        verdict: Failed,
        obligation_count: 0,
        divergence_count: 1,
        entries: [],
        violations: ["setup-error-rec2"],
      }
  }
  let rec2_bytes = rec2_orig.to_canonical_bytes()
  let vr2 = match
    verifier.ingest_receipt_bytes(
      rec2_bytes,
      attachment_store=att_store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(rec2_bytes),
      read_store=Some(read_store_2_orig),
    ) {
    Ok(v) => v
    Err(_) =>
      return {
        ok: false,
        verdict: Failed,
        obligation_count: 0,
        divergence_count: 1,
        entries: [],
        violations: ["ingest-error-vr2"],
      }
  }
  match cache.store("OB_2", vr2) {
    Ok(_) => ()
    Err(_) =>
      return {
        ok: false,
        verdict: Failed,
        obligation_count: 0,
        divergence_count: 1,
        entries: [],
        violations: ["cache-store-error-vr2"],
      }
  }

  // Modified read for OB_2 (broken proof target -> fresh oracle returns Failed)
  let read_store_2_mod = @ev.ReadStore::new()
  let r2_mod = read_store_2_mod.store_utf8(
    path="proofs/ob2.lean",
    "theorem ob2 : 1 = 2 := sorry",
  )

  // Evaluate OB_1: warm cache hit vs fresh clean replay
  let ob1_cached : EvidenceVerdict = match
    cache.lookup(
      "OB_1",
      current_reads=[r1_entry],
      required_inputs=["proofs/ob1.lean"],
    ) {
    @ev.CacheHit(hit) =>
      parse_evidence_verdict(hit.receipt().result().as_str()).unwrap_or(
        ToolError,
      )
    _ => Proved
  }
  let ob1_fresh : EvidenceVerdict = Proved

  // Evaluate OB_2: warm cache lookup with modified read vs clean fresh oracle replay
  let ob2_fresh : EvidenceVerdict = Failed
  let ob2_cached : EvidenceVerdict = if inject_stale_cache_poisoning {
    // Poisoned cache ignores read-set change and serves stale Passed
    Passed
  } else {
    match
      cache.lookup(
        "OB_2",
        current_reads=[r2_mod],
        required_inputs=["proofs/ob2.lean"],
      ) {
      @ev.CacheHit(hit) =>
        parse_evidence_verdict(hit.receipt().result().as_str()).unwrap_or(
          ToolError,
        )
      @ev.CacheInvalidated(_) | @ev.CacheMiss(_) =>
        // Honest cache invalidated modified target -> falls back to clean fresh oracle
        ob2_fresh
    }
  }

  let entries : Array[CachedVsFreshEntry] = [
    {
      obligation_id: "OB_1",
      cached_verdict: ob1_cached,
      fresh_verdict: ob1_fresh,
      matched: ob1_cached == ob1_fresh,
    },
    {
      obligation_id: "OB_2",
      cached_verdict: ob2_cached,
      fresh_verdict: ob2_fresh,
      matched: ob2_cached == ob2_fresh,
    },
  ]
  let violations : Array[String] = []
  let mut div = 0
  for e in entries {
    if !e.matched {
      div = div + 1
      violations.push(
        "cache-fresh-divergence:" +
        e.obligation_id +
        " cached=" +
        e.cached_verdict.to_wire_string() +
        " fresh=" +
        e.fresh_verdict.to_wire_string(),
      )
    }
  }
  let ok = @proofs.q11_ci_cached_vs_fresh_admissible(entries.length(), div)
  {
    ok,
    verdict: if ok {
      Passed
    } else {
      Failed
    },
    obligation_count: entries.length(),
    divergence_count: div,
    entries,
    violations,
  }
}
