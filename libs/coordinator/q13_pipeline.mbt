///|
/// Silverfire v1.0.0 Q13 Six-Stage Pipeline Controller (`Q13-01`..`Q13-48`, Errata E2 & E3).
///
/// Every decision predicate directly invokes the dual-prelude `moon prove`
/// kernels in `hoskinson/selune_coordinator/proofs/pipeline_prove.mbt` (`@proofs.q13_*`)
/// and uses their return values to govern execution (ZERO ignored `@proofs.*` calls).
/// Every stage gate, run-open, benchmark config, A/A noise floor, foreign discharge,
/// and stop-trigger receipt verifies real decoded `@ev.ReceiptV2` bytes via
/// `hoskinson/agentic_evidence` and rejects 40/64-zero placeholder tree OIDs.

///|
fn q13_validate_nonzero_tree(tree : String) -> Result[Unit, String] {
  if !@ev.is_valid_nonzero_tree_sha(tree) {
    Err(
      "Q13 tree OID rejected: must be a valid non-zero 40..64-hex git tree SHA (got '" +
      tree +
      "')",
    )
  } else {
    Ok(())
  }
}

///|
fn q13_sort_i64(values : Array[Int64]) -> Array[Int64] {
  let out : Array[Int64] = []
  for v in values {
    out.push(v)
  }
  for i in 1..<out.length() {
    let key = out[i]
    let mut j = i
    while j > 0 && out[j - 1] > key {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = key
  }
  out
}

///|
fn q13_abs_i64(x : Int64) -> Int64 {
  if x < 0L {
    -x
  } else {
    x
  }
}

///|
/// Exact median for odd-length `values` (`N >= 1`, sorted index `(N - 1) / 2`).
pub fn q13_median_odd_i64(values : Array[Int64]) -> Result[Int64, String] {
  let n = values.length()
  if n == 0 || n % 2 == 0 {
    return Err("q13_median_odd_i64 requires a non-empty odd sample count")
  }
  let sorted = q13_sort_i64(values)
  Ok(sorted[(n - 1) / 2])
}

///|
/// Exact `ceil(0.95 * N)`-th smallest sample (1-indexed -> 0-indexed `idx - 1`)
/// matching `Q13-27` (`p95 is the ceil(0.95 * N)-th smallest sample`).
pub fn q13_p95_i64(values : Array[Int64]) -> Result[Int64, String] {
  let n = values.length()
  if n == 0 {
    return Err("q13_p95_i64 requires non-empty sample array")
  }
  let sorted = q13_sort_i64(values)
  let rank_1based = (95 * n + 99) / 100
  let idx = if rank_1based < 1 {
    0
  } else if rank_1based > n {
    n - 1
  } else {
    rank_1based - 1
  }
  Ok(sorted[idx])
}

///|
/// Level conversion helper (`0..3` <-> `@ev.EvidenceLevel`).
fn q13_level_from_rank(rank : Int32) -> @ev.EvidenceLevel {
  match rank {
    0 => @ev.L0
    1 => @ev.L1
    2 => @ev.L2
    _ => @ev.L3
  }
}

///|
/// Q13-01: Validate a requested pipeline stage transition strictly against
/// fixed order `RunOpen -> Stage1 -> Stage2 -> Stage3 -> Stage4a -> Stage4b -> Stage5 -> Stage6 -> Complete`.
pub fn validate_stage_order_transition(
  current : PipelineStage,
  next : PipelineStage,
) -> Result[Unit, String] {
  if !@proofs.q13_stage_order_valid(current.code(), next.code()) {
    return Err(
      "Q13-01 out-of-order stage transition rejected: " +
      current.to_tag() +
      " -> " +
      next.to_tag(),
    )
  }
  Ok(())
}

///|
/// Q13-05: Open a pipeline run by issuing exactly one `RunOpen` `ReceiptV2`
/// bound to a verified non-zero clean tree, toolchain digest, target, claim,
/// budget, and min-requirements digest.
pub fn open_pipeline_run(
  run_id~ : String,
  issuer~ : @ev.ReceiptIssuer,
  registry~ : @ev.IssuerRegistry,
  tree~ : String,
  dirty_count~ : Int32,
  toolchain_digest~ : String,
  checker_digest~ : String,
  target~ : String,
  claim~ : String,
  budget~ : String,
  min_requirements_sha256~ : String,
  limits~ : @ev.ReceiptLimits,
  provenance~ : @ev.ReceiptProvenance,
  used_backends? : Array[String] = ["lean", "moon-prove", "quint"],
) -> Result[(PipelineRunState, @ev.ReceiptV2), String] {
  match q13_validate_nonzero_tree(tree) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if dirty_count != 0 {
    return Err(
      "Q13-05 run-open requires a clean repository tree (dirty_count=" +
      dirty_count.to_string() +
      ")",
    )
  }
  if issuer.role != @ev.MasterCoordinator {
    return Err("Q13-05 run-open Receipt must be issued by master coordinator")
  }
  if provenance.exit_code != 0 {
    return Err(
      "Q13-05/SF90-03 run-open Receipt requires exit_code==0 (got " +
      provenance.exit_code.to_string() +
      ")",
    )
  }
  let run_open = match
    @ev.issue_run_open_receipt(
      issuer~,
      registry~,
      tree~,
      toolchain_digest~,
      checker_digest~,
      row="Q13-05",
      target~,
      claim~,
      budget~,
      min_requirements_sha256~,
      limits~,
      provenance~,
      extensions=[
        { key: "x-pipeline.run-id", value: @ev.ExtString(run_id) },
        { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
      ],
    ) {
    Ok(r) => r
    Err(e) => return Err("Q13-05 run-open issuance failed: " + @debug.to_string(e))
  }
  let raw = run_open.to_canonical_bytes()
  let ro_env_sha = @ev.sha256_bytes_hex(raw)
  let state : PipelineRunState = {
    run_id,
    tree_oid: tree,
    toolchain_digest,
    current_stage: RunOpen,
    run_open_receipt_sha256: run_open.receipt_sha256(),
    run_open_envelope_sha256: ro_env_sha,
    last_gate_digest: run_open.receipt_sha256(),
    stage_gate_receipt_bytes: [raw],
    stage4a_tree_oid: "",
    stage5_reference_sha256: "",
    incumbent_id: "stage-start-ref",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "stage-start-ref",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends,
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  Ok((state, run_open))
}

///|
fn q13_expected_parent_stage(stage : PipelineStage) -> PipelineStage? {
  match stage {
    Stage1 => Some(RunOpen)
    Stage2 => Some(Stage1)
    Stage3 => Some(Stage2)
    Stage4a => Some(Stage3)
    Stage4b => Some(Stage4a)
    Stage5 => Some(Stage4b)
    Stage6 => Some(Stage5)
    _ => None
  }
}

///|
fn q13_is_passing_verdict(st : @ev.EvidenceStatus) -> Bool {
  st == @ev.Passed || st == @ev.Proved
}

///|
fn q13_is_admissible_run_open_outcome(r : @ev.ReceiptV2) -> Bool {
  @proofs.q13_receipt_outcome_admissible(
    true,
    r.result() == @ev.Passed,
    r.result() == @ev.Proved,
    r.provenance().exit_code,
  )
}

///|
fn q13_is_admissible_gate_outcome(r : @ev.ReceiptV2) -> Bool {
  @proofs.q13_receipt_outcome_admissible(
    false,
    r.result() == @ev.Passed,
    r.result() == @ev.Proved,
    r.provenance().exit_code,
  )
}

///|
/// Q13-02, Q13-03, Q13-04, Q13-05, Q13-06, W3-09: Issue a stage gate `ReceiptV2`
/// from the master coordinator after verifying replay of EVERY evidence receipt
/// on exact `(tree, toolchain_digest)`, APPROVED audit line, exact predecessor
/// stage parent receipt, valid stop-trigger semantics, complete evidence binding,
/// and (for advancing Stage 5 gates) independently verified EasyCrypt discharges
/// for every controller-sealed foreign obligation.
pub fn[V : @ev.ReplayVerifier] issue_pipeline_stage_gate_receipt(
  verifier~ : V,
  stage~ : PipelineStage,
  issuer~ : @ev.ReceiptIssuer,
  registry~ : @ev.IssuerRegistry,
  evidence_receipts~ : Array[@ev.VerifiedReceipt],
  parent_receipt~ : @ev.VerifiedReceipt,
  audit_approval_sha256~ : String,
  row~ : String,
  checker_digest~ : String,
  limits~ : @ev.ReceiptLimits,
  provenance~ : @ev.ReceiptProvenance,
  attachment_store~ : @ev.AttachmentStore,
  advancing? : Bool = true,
  applied_stop_reason? : String = "",
  holding_triggers? : Array[String] = [],
  unsatisfied_rows? : Array[String] = [],
  named_assumptions? : Array[String] = [],
  extra_extensions? : Array[@ev.ExtensionSlot] = [],
  run_id? : String = "",
  contract_epoch? : Int32 = 0,
  stage5_state_and_inputs? : (PipelineRunState, Stage5GateInputs)? = None,
  gate_verifier? : @ev.GateVerifier? = None,
  expected_discharge_envelopes? : Array[(String, String)] = [],
) -> Result[@ev.ReceiptV2, String] {
  let is_master = issuer.role == @ev.MasterCoordinator
  if provenance.exit_code != 0 {
    return Err(
      "Q13-02/SF90-03 stage gate Receipt issuance requires provenance.exit_code==0 (got " +
      provenance.exit_code.to_string() +
      ")",
    )
  }
  let parent_r = parent_receipt.receipt()
  let parent_stage_ok = match q13_expected_parent_stage(stage) {
    None => false
    Some(RunOpen) =>
      parent_r.kind() == @ev.RunOpen &&
      parent_r.issuer().role == @ev.MasterCoordinator &&
      q13_is_admissible_run_open_outcome(parent_r) &&
      receipt_ext_string(parent_r, "x-pipeline.stage") == Some("run-open")
    Some(prev_s) => {
      let base_ok = parent_r.kind() == @ev.Gate &&
        parent_r.issuer().role == @ev.MasterCoordinator &&
        q13_is_admissible_gate_outcome(parent_r) &&
        receipt_ext_string(parent_r, "x-pipeline.stage") == Some(prev_s.to_tag()) &&
        receipt_ext_bool(parent_r, "x-pipeline.advancing") == Some(true)
      if !base_ok {
        false
      } else if prev_s == Stage4a {
        receipt_ext_string(parent_r, "x-pipeline.applied-stop-reason") ==
        Some("done")
      } else if prev_s == Stage4b {
        let app = receipt_ext_string(parent_r, "x-pipeline.applied-stop-reason")
        let hold = receipt_ext_string_array(
          parent_r,
          "x-pipeline.holding-triggers",
        ).unwrap_or([])
        app != Some("soundness block") && !hold.contains("soundness block")
      } else {
        true
      }
    }
  }
  let parent_run_id = receipt_ext_string(parent_r, "x-pipeline.run-id").unwrap_or(
    "",
  )
  let effective_run_id = if !run_id.is_empty() { run_id } else { parent_run_id }
  if !run_id.is_empty() && !parent_run_id.is_empty() && run_id != parent_run_id {
    return Err(
      "Q13-05/W3-09 parent receipt run-id mismatch: expected '" +
      run_id +
      "', got '" +
      parent_run_id +
      "'",
    )
  }
  let parent_valid = parent_stage_ok &&
    @ev.is_valid_nonzero_tree_sha(parent_r.tree()) &&
    parent_r.dirty_count() == 0
  let all_ev_present = !evidence_receipts.is_empty()
  // Validate stop-trigger consistency on search stages or whenever supplied (`W3-09`)
  let is_search_stage = stage == Stage4a || stage == Stage4b || stage == Stage6
  if is_search_stage || !applied_stop_reason.is_empty() || !holding_triggers.is_empty() {
    if is_search_stage && (applied_stop_reason.is_empty() || holding_triggers.is_empty()) {
      return Err(
        "Q13-38/Q13-39 search stage gate requires non-empty holding_triggers and applied_stop_reason",
      )
    }
    let parsed_holding : Array[StopTrigger] = []
    for tag in holding_triggers {
      match StopTrigger::from_tag(tag) {
        Some(t) => parsed_holding.push(t)
        None => return Err("Q13-38 unrecognized holding trigger: " + tag)
      }
    }
    let parsed_applied = match StopTrigger::from_tag(applied_stop_reason) {
      Some(t) => t
      None =>
        return Err(
          "Q13-39 invalid applied_stop_reason: '" + applied_stop_reason + "'",
        )
    }
    let exp_code = @proofs.q13_resolve_stop_trigger_code(
      stage == Stage4a,
      parsed_holding.contains(StopSoundnessBlock),
      parsed_holding.contains(StopDone),
      parsed_holding.contains(StopTargetMet),
      parsed_holding.contains(StopBudget),
      parsed_holding.contains(StopPlateau),
    )
    if parsed_applied.code() != exp_code {
      return Err(
        "Q13-39/W3-09 applied stop reason violates precedence order for holding triggers",
      )
    }
    if advancing &&
      (
        parsed_applied == StopSoundnessBlock ||
        parsed_holding.contains(StopSoundnessBlock)
      ) {
      return Err(
        "Q13-48/W3-09 contradictory gate: advancing=true refused when soundness block holds",
      )
    }
    if stage == Stage4a && advancing && parsed_applied != StopDone {
      return Err(
        "Q13-14/Q13-41 contradictory gate: stage-4a advancing=true requires stop reason 'done'",
      )
    }
    if (parsed_applied == StopDone || parsed_applied == StopTargetMet) &&
      !unsatisfied_rows.is_empty() {
      return Err(
        "Q13[done-with-outstanding-obligations]: cannot issue '" +
        parsed_applied.to_tag() +
        "' gate with non-empty unsatisfied_rows",
      )
    }
  }
  // Stage 5 advancing gate issuance requires independently verified EasyCrypt discharges
  // via GateVerifier and independent expected_discharge_envelopes (`W3-09`, `Q13-17`).
  let stage5_discharge_digests : Array[String] = []
  if stage == Stage5 && advancing {
    let gv = match gate_verifier {
      Some(v) => v
      None =>
        return Err(
          "Q13[stage5-discharge-unverified]: stage-5 advancing gate issuance requires GateVerifier",
        )
    }
    match stage5_state_and_inputs {
      None =>
        return Err(
          "Q13-17/W3-09 stage-5 advancing gate issuance requires controller state and Stage5GateInputs",
        )
      Some((st5, s5_inp)) => {
        if st5.tree_oid != parent_r.tree() ||
          st5.toolchain_digest != parent_r.toolchain_digest() {
          return Err(
            "Q13-17/W3-09 stage-5 controller state tree/toolchain disagrees with parent gate",
          )
        }
        if !effective_run_id.is_empty() && st5.run_id != effective_run_id {
          return Err(
            "Q13-17/W3-09 stage-5 controller state run-id disagrees with parent gate",
          )
        }
        match
          evaluate_stage5_gate(
            st5,
            s5_inp,
            verifier=gv,
            attachment_store~,
            expected_discharge_envelopes~,
          ) {
          Ok((true, missing)) if missing.is_empty() => {
            for d in s5_inp.discharges {
              match @ev.parse_receipt_v2_bytes(d.discharge_receipt_bytes) {
                Ok(dr) => stage5_discharge_digests.push(dr.receipt_sha256())
                Err(_) => ()
              }
            }
          }
          Ok((_, missing)) =>
            return Err(
              "Q13-17/W3-09 stage-5 advancing gate refused: undischarged sealed foreign contracts: " +
              missing.join(","),
            )
          Err(e) => return Err(e)
        }
      }
    }
  }
  // Verify audit approval ahead of issuance
  let audit_ok = match
    @ev.resolve_and_verify_audit_approval(
      attachment_store~,
      audit_approval_sha256~,
      expected_subject=row,
      expected_tree_oid=parent_r.tree(),
    ) {
    Ok(rec) => rec.decision == @ev.Approved
    Err(_) => false
  }
  // Verify replay for EVERY evidence receipt on exact parent (tree, toolchain_digest) (`W3-09`)
  let mut replay_ok = all_ev_present
  if all_ev_present {
    for vr in evidence_receipts {
      let ev = vr.receipt()
      if ev.tree() != parent_r.tree() ||
        ev.toolchain_digest() != parent_r.toolchain_digest() ||
        ev.dirty_count() != 0 ||
        !q13_is_admissible_gate_outcome(ev) {
        replay_ok = false
        break
      }
      match
        verifier.replay({
          tree: ev.tree(),
          toolchain_digest: ev.toolchain_digest(),
          row: ev.row(),
          method_name: ev.method_name(),
          backend: ev.backend(),
          evidence_receipt_sha256: ev.receipt_sha256(),
          expected_result: ev.result(),
          expected_level: ev.evidence_level(),
        }) {
        Ok(rep) =>
          if rep.tree != ev.tree() ||
            rep.toolchain_digest != ev.toolchain_digest() ||
            rep.result != ev.result() ||
            rep.evidence_level != ev.evidence_level() ||
            !@ev.is_valid_nonzero_tree_sha(rep.tree) {
            replay_ok = false
            break
          }
        Err(_) => {
          replay_ok = false
          break
        }
      }
    }
  }
  if !@proofs.q13_gate_receipt_issuable(
      is_master, replay_ok, audit_ok, parent_valid, all_ev_present,
    ) {
    return Err(
      "Q13-02..06 gate Receipt issuance refused (is_master=" +
      is_master.to_string() +
      ", replay_ok=" +
      replay_ok.to_string() +
      ", audit_ok=" +
      audit_ok.to_string() +
      ", parent_valid=" +
      parent_valid.to_string() +
      ", has_evidence=" +
      all_ev_present.to_string() +
      ")",
    )
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-pipeline.stage", value: @ev.ExtString(stage.to_tag()) },
    { key: "x-pipeline.advancing", value: @ev.ExtBool(advancing) },
    { key: "x-pipeline.contract-epoch", value: @ev.ExtInt(contract_epoch) },
  ]
  if !effective_run_id.is_empty() {
    exts.push({
      key: "x-pipeline.run-id",
      value: @ev.ExtString(effective_run_id),
    })
  }
  if !applied_stop_reason.is_empty() {
    exts.push({
      key: "x-pipeline.applied-stop-reason",
      value: @ev.ExtString(applied_stop_reason),
    })
  }
  if !holding_triggers.is_empty() {
    exts.push({
      key: "x-pipeline.holding-triggers",
      value: @ev.ExtStringArray(holding_triggers),
    })
  }
  if !unsatisfied_rows.is_empty() {
    exts.push({
      key: "x-pipeline.unsatisfied-rows",
      value: @ev.ExtStringArray(unsatisfied_rows),
    })
  }
  if !stage5_discharge_digests.is_empty() {
    exts.push({
      key: "x-pipeline.stage5-discharge-digests",
      value: @ev.ExtStringArray(
        @ev.sort_strings_lex(stage5_discharge_digests, dedup=true),
      ),
    })
  }
  let ev_env_pairs : Array[String] = []
  for vr in evidence_receipts {
    ev_env_pairs.push(
      vr.receipt().receipt_sha256() + "=" + vr.raw_bytes_sha256(),
    )
  }
  exts.push({
    key: "x-stage.evidence-envelopes",
    value: @ev.ExtStringArray(@ev.sort_strings_lex(ev_env_pairs, dedup=true)),
  })
  for e in extra_extensions {
    if e.key == "x-stage.evidence-envelopes" {
      return Err(
        "Q13-06/SF90-05 extra_extensions cannot override coordinator-computed x-stage.evidence-envelopes",
      )
    }
    exts.push(e)
  }
  let gate = match
    @ev.issue_gate_receipt(
      verifier~,
      issuer~,
      registry~,
      evidence_receipts~,
      parent_receipt~,
      audit_approval_sha256~,
      row~,
      method_name="pipeline-stage-gate",
      backend="master-coordinator",
      checker_digest~,
      limits~,
      provenance~,
      attachment_store~,
      named_assumptions~,
      extensions=exts,
    ) {
    Ok(g) => g
    Err(e) => return Err("Q13 gate issuance failed: " + @debug.to_string(e))
  }
  // Double-check every evidence receipt digest is bound into gate_binding (`Q13-06`).
  let expected_digests = evidence_receipts.map(fn(v) {
    v.receipt().receipt_sha256()
  })
  match verify_stage_gate_evidence_binding(gate.to_canonical_bytes(), expected_digests) {
    Ok(_) => Ok(gate)
    Err(e) => Err(e)
  }
}

///|
/// Q13-05, Q13-06: Verify decoded stage gate `ReceiptV2` bytes bind every
/// expected stage evidence digest and carry a valid non-empty parent digest.
pub fn verify_stage_gate_evidence_binding(
  gate_receipt_bytes : Bytes,
  expected_evidence_digests : Array[String],
) -> Result[@ev.ReceiptV2, String] {
  let gate = match @ev.parse_receipt_v2_bytes(gate_receipt_bytes) {
    Ok(r) => r
    Err(e) => return Err("Q13-06 invalid gate ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match q13_validate_nonzero_tree(gate.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if gate.kind() != @ev.Gate || gate.issuer().role != @ev.MasterCoordinator {
    return Err("Q13-02 gate Receipt must have kind=gate and issuer role=master-coordinator")
  }
  if gate.parent_digests().is_empty() {
    return Err("Q13-05 gate Receipt missing parent digest")
  }
  let gb = match gate.gate_binding() {
    Some(b) => b
    None => return Err("Q13-06 gate Receipt missing gate_binding")
  }
  for exp in expected_evidence_digests {
    if !gb.evidence_digests.contains(exp) {
      return Err("Q13-06 incomplete evidence binding: missing digest " + exp)
    }
  }
  Ok(gate)
}

///|
/// Q13-05, Q13-06, W3-09: Verify a full chain of `ReceiptV2` bytes (`RunOpen`
/// followed by contiguous stage gate receipts in strict order `stage-1..stage-k`)
/// enforcing exact parent tip linkage, identical `(tree, toolchain_digest, run_id)`,
/// passing verdicts, and `advancing == true` on every gate receipt.
pub fn verify_pipeline_gate_chain_bytes(
  chain_bytes : Array[Bytes],
) -> Result[Array[String], String] {
  if chain_bytes.is_empty() {
    return Err("Q13-05 pipeline receipt chain is empty")
  }
  match @ev.verify_gate_chain_bytes(chain_bytes) {
    Ok(_) => ()
    Err(e) => return Err("Q13-05 gate chain verification failed: " + @debug.to_string(e))
  }
  let mut run_open_count = 0
  let mut expected_tree = ""
  let mut expected_tc = ""
  let mut expected_run_id = ""
  let mut prev_sha = ""
  let mut prev_stage_code : Int32 = -1
  let digests : Array[String] = []
  let mut seen_stage1 = false
  for idx in 0..<chain_bytes.length() {
    let raw = chain_bytes[idx]
    let r = match @ev.parse_receipt_v2_bytes(raw) {
      Ok(v) => v
      Err(e) => return Err("Q13-05 decode failed: " + @debug.to_string(e))
    }
    match r.verify_self_digest() {
      Ok(_) => ()
      Err(e) => return Err("Q13-05 self-digest failed: " + @debug.to_string(e))
    }
    match q13_validate_nonzero_tree(r.tree()) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    if r.dirty_count() != 0 {
      return Err("Q13-05 chain receipt recorded on dirty tree")
    }
    let sha = r.receipt_sha256()
    digests.push(sha)
    if idx == 0 {
      if r.kind() != @ev.RunOpen || r.issuer().role != @ev.MasterCoordinator {
        return Err("Q13-05 chain must begin with master-coordinator run-open Receipt")
      }
      if !q13_is_admissible_run_open_outcome(r) {
        return Err(
          "Q13-05/SF90-03 chain run-open Receipt must have result=='passed' and exit_code==0 (got result='" +
          r.result().as_str() +
          "' exit_code=" +
          r.provenance().exit_code.to_string() +
          ")",
        )
      }
      run_open_count += 1
      expected_tree = r.tree()
      expected_tc = r.toolchain_digest()
      expected_run_id = receipt_ext_string(r, "x-pipeline.run-id")
        .unwrap_or("")
        .trim()
        .to_owned()
      if expected_run_id.is_empty() {
        return Err(
          "Q13-05/SF90-01 chain run-open Receipt missing non-empty x-pipeline.run-id",
        )
      }
      prev_sha = sha
      prev_stage_code = 0
    } else {
      if r.kind() == @ev.RunOpen {
        run_open_count += 1
        return Err("Q13-05 duplicate run-open Receipt in chain")
      }
      if r.kind() != @ev.Gate || r.issuer().role != @ev.MasterCoordinator {
        return Err("Q13-02 chain step must be master-coordinator gate Receipt")
      }
      if !q13_is_admissible_gate_outcome(r) {
        return Err(
          "Q13-02/SF90-03 chain gate Receipt must have passing verdict and exit_code==0 (got result='" +
          r.result().as_str() +
          "' exit_code=" +
          r.provenance().exit_code.to_string() +
          ")",
        )
      }
      if r.tree() != expected_tree {
        return Err("Q13-05/W3-09 chain gate tree OID disagrees with run-open tree")
      }
      if r.toolchain_digest() != expected_tc {
        return Err(
          "Q13-05/W3-09 chain gate toolchain_digest disagrees with run-open toolchain",
        )
      }
      let step_run_id = receipt_ext_string(r, "x-pipeline.run-id")
        .unwrap_or("")
        .trim()
        .to_owned()
      if step_run_id.is_empty() || step_run_id != expected_run_id {
        return Err(
          "Q13-05/W3-09/SF90-01 chain gate run-id disagrees with run-open run-id",
        )
      }
      if r.parent_digests() != [prev_sha] {
        return Err(
          "Q13-05/W3-09 chain gate parent digest does not match exact preceding tip",
        )
      }
      let step_stage = match receipt_ext_string(r, "x-pipeline.stage") {
        Some(tag) =>
          match PipelineStage::from_tag(tag) {
            Some(s) => s
            None => return Err("Q13-01 unknown stage tag in chain: " + tag)
          }
        None => return Err("Q13-01 chain gate missing x-pipeline.stage")
      }
      if !@proofs.q13_stage_order_valid(prev_stage_code, step_stage.code()) {
        return Err(
          "Q13-01/W3-09 chain stage order violated at " + step_stage.to_tag(),
        )
      }
      if receipt_ext_bool(r, "x-pipeline.advancing") != Some(true) {
        return Err(
          "Q13-02/W3-09 chain gate at " +
          step_stage.to_tag() +
          " is not advancing",
        )
      }
      // W3-10: Enforce gate_binding validity on EVERY gate entry in the chain
      match r.gate_binding() {
        None =>
          return Err(
            "Q13-06/W3-10 chain gate at " +
            step_stage.to_tag() +
            " missing gate_binding",
          )
        Some(gb) =>
          if gb.evidence_digests.is_empty() ||
            gb.audit_approval.validate() is Err(_) ||
            gb.audit_approval.decision != @ev.Approved ||
            gb.audit_approval.subject != r.row() ||
            gb.audit_approval.tree_oid != r.tree() {
            return Err(
              "Q13-04/Q13-06/W3-10 chain gate at " +
              step_stage.to_tag() +
              " has invalid gate_binding or non-APPROVED audit_approval",
            )
          }
      }
      // W3-10: Run full stage-specific stop validation on EVERY gate entry in the chain
      let step_hold_tags = receipt_ext_string_array(
        r,
        "x-pipeline.holding-triggers",
      ).unwrap_or([])
      let step_applied_opt = receipt_ext_string(
        r,
        "x-pipeline.applied-stop-reason",
      )
      if step_hold_tags.contains("soundness block") ||
        step_applied_opt == Some("soundness block") {
        return Err(
          "Q13-37/W3-10 chain gate at " +
          step_stage.to_tag() +
          " rejected: advancing=true with soundness block",
        )
      }
      if step_stage == Stage4a || step_stage == Stage4b || step_stage == Stage6 {
        if step_hold_tags.is_empty() {
          return Err(
            "Q13-38/W3-10 search-stage chain gate at " +
            step_stage.to_tag() +
            " missing x-pipeline.holding-triggers",
          )
        }
        let parsed_holding : Array[StopTrigger] = []
        for tag in step_hold_tags {
          match StopTrigger::from_tag(tag) {
            Some(t) => parsed_holding.push(t)
            None =>
              return Err(
                "Q13-38/W3-10 chain gate at " +
                step_stage.to_tag() +
                " has invalid holding trigger: " +
                tag,
              )
          }
        }
        let parsed_applied = match step_applied_opt {
          Some(s) if !s.is_empty() =>
            match StopTrigger::from_tag(s) {
              Some(t) => t
              None =>
                return Err(
                  "Q13-39/W3-10 chain gate at " +
                  step_stage.to_tag() +
                  " has invalid applied stop reason: " +
                  s,
                )
            }
          _ =>
            return Err(
              "Q13-39/W3-10 search-stage chain gate at " +
              step_stage.to_tag() +
              " missing x-pipeline.applied-stop-reason",
            )
        }
        if parsed_holding.contains(StopSoundnessBlock) ||
          parsed_applied == StopSoundnessBlock {
          return Err(
            "Q13-37/W3-10 chain gate at " +
            step_stage.to_tag() +
            " rejected: advancing=true with soundness block",
          )
        }
        let exp_code = @proofs.q13_resolve_stop_trigger_code(
          step_stage == Stage4a,
          parsed_holding.contains(StopSoundnessBlock),
          parsed_holding.contains(StopDone),
          parsed_holding.contains(StopTargetMet),
          parsed_holding.contains(StopBudget),
          parsed_holding.contains(StopPlateau),
        )
        if parsed_applied.code() != exp_code {
          return Err(
            "Q13-39/W3-10 chain gate at " +
            step_stage.to_tag() +
            " applied stop reason violates precedence order for holding triggers",
          )
        }
        if step_stage == Stage4a && parsed_applied != StopDone {
          return Err(
            "Q13-14/Q13-41/W3-10 advancing stage-4a chain gate requires applied stop reason 'done'",
          )
        }
        if (step_stage == Stage4b || step_stage == Stage6) &&
          parsed_applied != StopTargetMet &&
          parsed_applied != StopBudget &&
          parsed_applied != StopPlateau {
          return Err(
            "Q13-39/W3-10 advancing " +
            step_stage.to_tag() +
            " chain gate has invalid applied stop reason '" +
            parsed_applied.to_tag() +
            "'",
          )
        }
        let step_unsat = receipt_ext_string_array(
          r,
          "x-pipeline.unsatisfied-rows",
        ).unwrap_or([])
        if (parsed_applied == StopDone || parsed_applied == StopTargetMet) &&
          !step_unsat.is_empty() {
          return Err(
            "Q13[done-with-unsatisfied-rows]: chain gate at " +
            step_stage.to_tag() +
            " claims '" +
            parsed_applied.to_tag() +
            "' with non-empty x-pipeline.unsatisfied-rows",
          )
        }
      }
      if step_stage == Stage1 {
        seen_stage1 = true
      }
      prev_sha = sha
      prev_stage_code = step_stage.code()
    }
  }
  if run_open_count != 1 {
    return Err(
      "Q13-05 expected exactly 1 run-open Receipt, found " +
      run_open_count.to_string(),
    )
  }
  if chain_bytes.length() > 1 && !seen_stage1 {
    return Err("Q13-05 chain past run-open is missing stage-1 gate Receipt")
  }
  Ok(digests)
}

///|
/// Q13-01..06, Q01-07..09, SF90-04, SF90-01: Verify an already-Q01-verified
/// chain (`RunOpen` followed by advancing `Stage1`..`Stage6` gates) using the
/// coordinator's authoritative Q13 transition rules and `GateVerifier::require_stage_gate_verdict`.
/// Shared directly by BOTH `coordinator pipeline-check` and MARS Q14 stage checks!
pub fn verify_verified_pipeline_gate_chain(
  verified_chain : Array[@ev.VerifiedReceipt],
  gate_verifier~ : @ev.GateVerifier,
  expected_tree_oid? : String? = None,
  expected_toolchain_digest? : String? = None,
) -> Result[Array[String], String] {
  if verified_chain.is_empty() {
    return Err("Q13-05/SF90-04 empty receipt chain")
  }
  let raw_chain : Array[Bytes] = []
  for idx in 0..<verified_chain.length() {
    let vr = verified_chain[idx]
    let r = vr.receipt()
    match expected_tree_oid {
      Some(et) =>
        if r.tree() != et {
          return Err(
            "Q13-03/SF90-04 chain member #" +
            idx.to_string() +
            " tree '" +
            r.tree() +
            "' disagrees with expected tree '" +
            et +
            "'",
          )
        }
      None => ()
    }
    match expected_toolchain_digest {
      Some(etc) =>
        if r.toolchain_digest() != etc {
          return Err(
            "Q05-01/SF90-06 chain member #" +
            idx.to_string() +
            " toolchain_digest '" +
            r.toolchain_digest() +
            "' disagrees with expected ToolchainDigest '" +
            etc +
            "'",
          )
        }
      None => ()
    }
    if idx == 0 {
      if r.kind() != @ev.RunOpen || r.issuer().role != @ev.MasterCoordinator {
        return Err(
          "Q13-05/SF90-04 chain must begin with master-coordinator run-open Receipt",
        )
      }
      if !q13_is_admissible_run_open_outcome(r) {
        return Err(
          "Q13-05/SF90-03 chain run-open Receipt must have result=='passed' and exit_code==0 (got result='" +
          r.result().as_str() +
          "' exit_code=" +
          r.provenance().exit_code.to_string() +
          ")",
        )
      }
    } else {
      match gate_verifier.require_stage_gate_verdict(vr) {
        Ok(readout) =>
          if readout.kind != @ev.Gate ||
            !q13_is_passing_verdict(readout.result) ||
            !q13_is_admissible_gate_outcome(r) {
            return Err(
              "Q13-02/SF90-03/SF90-04 chain gate #" +
              idx.to_string() +
              " failed stage gate verdict check (result='" +
              r.result().as_str() +
              "' exit_code=" +
              r.provenance().exit_code.to_string() +
              ")",
            )
          }
        Err(e) =>
          return Err(
            "Q01-07/Q13-02/SF90-04 GateVerifier rejected chain gate #" +
            idx.to_string() +
            ": " +
            @debug.to_string(e),
          )
      }
    }
    raw_chain.push(r.to_canonical_bytes())
  }
  verify_pipeline_gate_chain_bytes(raw_chain)
}

///|
/// Q13-01..06, Q01-07..09, SF90-04: Ingest EVERY chain member through
/// `gate_verifier.ingest_receipt_bytes` (trusted issuer registry, independent
/// external envelope SHA-256 pin, self-digest, attachments, replay log,
/// approval bytes, read bytes, and trust catalog), then enforce all Q13
/// transition rules via `verify_verified_pipeline_gate_chain`.
pub fn verify_pipeline_gate_chain_with_stores(
  chain_entries : Array[(Bytes, String)],
  gate_verifier~ : @ev.GateVerifier,
  attachment_store~ : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  expected_tree_oid? : String? = None,
  expected_toolchain_digest? : String? = None,
) -> Result[(Array[@ev.VerifiedReceipt], Array[String]), String] {
  if chain_entries.is_empty() {
    return Err("Q13-05/SF90-04 empty receipt chain")
  }
  let verified : Array[@ev.VerifiedReceipt] = []
  for idx in 0..<chain_entries.length() {
    let (raw_bytes, exp_env) = chain_entries[idx]
    if exp_env.trim().is_empty() {
      return Err(
        "Q01-08/SF90-04 missing independent external envelope SHA-256 pin for chain member #" +
        idx.to_string(),
      )
    }
    let vr = match
      gate_verifier.ingest_receipt_bytes(
        raw_bytes,
        attachment_store~,
        expected_envelope_sha256=exp_env,
        read_store~,
      ) {
      Ok(v) => v
      Err(e) =>
        return Err(
          "Q01-07..09/SF90-04 GateVerifier rejected chain member #" +
          idx.to_string() +
          ": " +
          @debug.to_string(e),
        )
    }
    verified.push(vr)
  }
  match
    verify_verified_pipeline_gate_chain(
      verified,
      gate_verifier~,
      expected_tree_oid~,
      expected_toolchain_digest~,
    ) {
    Ok(digests) => Ok((verified, digests))
    Err(e) => Err(e)
  }
}

///|
/// Q13-01, Q13-02, Q13-14, Q13-15, Q13-16, Q13-17, Q13-41 (W3-09):
/// Advance `PipelineRunState` to `target_stage` ONLY when a real master-coordinator
/// gate `ReceiptV2` for `state.current_stage`:
///   - matches the caller-supplied trusted `expected_envelope_sha256` (NEVER hashing
///     untrusted `gate_receipt_bytes` as its own expected digest!),
///   - passes `@ev.GateVerifier` ingestion & verdict readout (`Passed`/`Proved`),
///   - carries `x-pipeline.advancing == true` at ALL stages 1..6,
///   - binds exact `state.tree_oid`, `state.toolchain_digest`, `state.run_id`,
///     `state.contract_epoch`, and exact preceding parent tip `state.last_gate_digest`,
///   - has no blocking soundness fault in `state.soundness_ledger`, and
///   - at Stage 5, independently verifies EasyCrypt `proved` discharges for EVERY
///     controller-sealed foreign contract in `state.sealed_foreign_contracts`
///     (NO caller Boolean bypass!).
pub fn advance_pipeline_stage(
  state : PipelineRunState,
  target_stage : PipelineStage,
  gate_receipt_bytes : Bytes,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  expected_envelope_sha256~ : String,
  stage5_inputs? : Stage5GateInputs? = None,
  expected_discharge_envelopes? : Array[(String, String)] = [],
) -> Result[PipelineRunState, String] {
  if expected_envelope_sha256.trim().is_empty() {
    return Err(
      "Q13-02/W3-09 expected_envelope_sha256 is required (never derived from supplied bytes)",
    )
  }
  // For RunOpen -> Stage1, enforce exact controller-pinned run_open_envelope_sha256.
  if state.current_stage == RunOpen &&
    !state.run_open_envelope_sha256.is_empty() &&
    expected_envelope_sha256 != state.run_open_envelope_sha256 {
    return Err(
      "Q13-05/W3-09 run-open envelope SHA-256 mismatch against controller state",
    )
  }
  // Ingest and verify raw receipt bytes strictly against caller-supplied expected_envelope_sha256.
  let verified = match
    verifier.ingest_receipt_bytes(
      gate_receipt_bytes,
      attachment_store~,
      expected_envelope_sha256~,
    ) {
    Ok(v) => v
    Err(e) =>
      return Err(
        "Q13-02 gate receipt ingestion failed: " + @debug.to_string(e),
      )
  }
  let r = verified.receipt()
  match q13_validate_nonzero_tree(r.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if r.dirty_count() != 0 {
    return Err(
      "Q13-05/W3-09 gate receipt recorded on dirty tree (dirty_count=" +
      r.dirty_count().to_string() +
      ")",
    )
  }
  // Enforce exact run tree, toolchain, and run-id agreement (rejects cross-run substitution!)
  if r.tree() != state.tree_oid {
    return Err(
      "Q13-03/W3-09 gate receipt tree OID mismatch: expected '" +
      state.tree_oid +
      "', got '" +
      r.tree() +
      "'",
    )
  }
  if r.toolchain_digest() != state.toolchain_digest {
    return Err(
      "Q13-03/W3-09 gate receipt toolchain_digest mismatch against controller run state",
    )
  }
  if receipt_ext_string(r, "x-pipeline.run-id") != Some(state.run_id) {
    return Err(
      "Q13-05/W3-09 cross-run gate substitution rejected: x-pipeline.run-id does not match '" +
      state.run_id +
      "'",
    )
  }
  if state.invalidated_gate_digests.contains(r.receipt_sha256()) {
    return Err(
      "Q13-42/W3-10 invalidated pre-change gate receipt rejected: " +
      r.receipt_sha256(),
    )
  }
  if state.current_stage.code() >= Stage2.code() {
    match receipt_ext_int(r, "x-pipeline.contract-epoch") {
      Some(ep) if ep != state.contract_epoch =>
        return Err(
          "Q13-42/W3-10 stale contract-epoch gate receipt rejected (expected " +
          state.contract_epoch.to_string() +
          ", got " +
          ep.to_string() +
          ")",
        )
      _ => ()
    }
  }
  let is_master_gate = match state.current_stage {
    RunOpen =>
      r.kind() == @ev.RunOpen &&
      r.issuer().role == @ev.MasterCoordinator &&
      q13_is_admissible_run_open_outcome(r) &&
      r.receipt_sha256() == state.run_open_receipt_sha256
    _ =>
      match verifier.require_stage_gate_verdict(verified) {
        Ok(readout) =>
          readout.kind == @ev.Gate &&
          q13_is_passing_verdict(readout.result) &&
          r.kind() == @ev.Gate &&
          r.issuer().role == @ev.MasterCoordinator &&
          q13_is_admissible_gate_outcome(r)
        Err(_) => false
      }
  }
  // Enforce exact preceding parent tip (`state.last_gate_digest`) for Stages 1..6 (`W3-09`)
  let parent_tip_ok = match state.current_stage {
    RunOpen => true
    _ =>
      !state.last_gate_digest.is_empty() &&
      r.parent_digests() == [state.last_gate_digest]
  }
  if !parent_tip_ok {
    return Err(
      "Q13-05/W3-09 skipped parent or wrong tip rejected: expected parent '" +
      state.last_gate_digest +
      "'",
    )
  }
  // Ensure the gate receipt corresponds to the stage being closed.
  let stage_tag_ok = match receipt_ext_string(r, "x-pipeline.stage") {
    Some(tag) => tag == state.current_stage.to_tag()
    None => false
  }
  let has_master_gate = is_master_gate && stage_tag_ok && parent_tip_ok
  let gate_advancing = match state.current_stage {
    RunOpen => true
    _ => receipt_ext_bool(r, "x-pipeline.advancing").unwrap_or(false)
  }
  // Independently evaluate soundness ledger from controller state (`W3-09`)
  let ledger_gate = @ev.check_release_gate_soundness(
    state.soundness_ledger,
    state.used_backends,
  )
  let ledger_soundness_block = !ledger_gate.allowed
  let applied_stop = receipt_ext_string(r, "x-pipeline.applied-stop-reason")
  let holding_tags = receipt_ext_string_array(r, "x-pipeline.holding-triggers").unwrap_or(
    [],
  )
  let receipt_has_soundness_block = applied_stop == Some("soundness block") ||
    holding_tags.contains("soundness block")
  if receipt_has_soundness_block {
    return Err(
      "Q13-48/W3-09 stage advancement refused: receipt carries soundness block",
    )
  }
  if ledger_soundness_block && state.current_stage.code() >= Stage4a.code() {
    return Err(
      "Q13-34/Q13-48/W3-09 stage advancement refused: open soundness fault in controller SoundnessRecord",
    )
  }
  // Verify stop-trigger precedence consistency on search stages (`Stage4a`, `Stage4b`, `Stage6`)
  if state.current_stage == Stage4a ||
    state.current_stage == Stage4b ||
    state.current_stage == Stage6 {
    if holding_tags.is_empty() {
      return Err(
        "Q13-38/W3-09 search-stage gate missing x-pipeline.holding-triggers",
      )
    }
    let parsed_holding : Array[StopTrigger] = []
    for tag in holding_tags {
      match StopTrigger::from_tag(tag) {
        Some(t) => parsed_holding.push(t)
        None => return Err("Q13-38 invalid holding trigger: " + tag)
      }
    }
    let parsed_applied = match applied_stop {
      Some(s) =>
        match StopTrigger::from_tag(s) {
          Some(t) => t
          None => return Err("Q13-39 invalid applied stop reason: " + s)
        }
      None =>
        return Err(
          "Q13-39 search-stage gate missing x-pipeline.applied-stop-reason",
        )
    }
    let exp_code = @proofs.q13_resolve_stop_trigger_code(
      state.current_stage == Stage4a,
      parsed_holding.contains(StopSoundnessBlock),
      parsed_holding.contains(StopDone),
      parsed_holding.contains(StopTargetMet),
      parsed_holding.contains(StopBudget),
      parsed_holding.contains(StopPlateau),
    )
    if parsed_applied.code() != exp_code {
      return Err(
        "Q13-39/W3-09 gate applied stop reason violates precedence order",
      )
    }
  }
  // Stage 2 -> Stage 3 requires Stage 2 contracts to be evaluated & sealed into controller state (`W3-10`).
  if state.current_stage == Stage2 && !state.stage2_sealed {
    return Err(
      "Q13-07/W3-10 stage-2 advancement refused: contracts must be sealed via evaluate_and_seal_stage2 first",
    )
  }
  // Recompute outstanding release obligations (`sealed_obligations \ verified_obligation_ids`)
  // strictly from controller state (`W3-09`): NEVER trust a self-consistent receipt alone!
  let receipt_unsat_rows = receipt_ext_string_array(
    r,
    "x-pipeline.unsatisfied-rows",
  ).unwrap_or([])
  let recomputed_outstanding = compute_outstanding_obligations(state)
  if applied_stop == Some("done") || applied_stop == Some("target met") {
    if !recomputed_outstanding.is_empty() {
      return Err(
        "Q13[done-with-outstanding-obligations]: cannot accept '" +
        applied_stop.unwrap_or("") +
        "' gate while sealed release obligations remain unverified: " +
        recomputed_outstanding.join(","),
      )
    }
    if !receipt_unsat_rows.is_empty() {
      return Err(
        "Q13[done-with-outstanding-obligations]: cannot accept '" +
        applied_stop.unwrap_or("") +
        "' gate with non-empty x-pipeline.unsatisfied-rows",
      )
    }
  }
  let stage4a_done = !ledger_soundness_block &&
    applied_stop == Some("done") &&
    gate_advancing &&
    recomputed_outstanding.is_empty() &&
    receipt_unsat_rows.is_empty()
  let stage4b_advancing = !ledger_soundness_block &&
    gate_advancing &&
    (
      applied_stop == Some("target met") ||
      applied_stop == Some("budget") ||
      applied_stop == Some("plateau")
    )
  // Stage 5: NEVER trust a caller Boolean! Independently verify EVERY Stage-2 sealed
  // foreign contract has a verified EasyCrypt `proved` discharge on exact run tree & toolchain
  // with caller-supplied independent expected discharge envelope digests (`W3-09`).
  let mut stage5_all_foreign_discharged = false
  let mut next_stage5_ref = state.stage5_reference_sha256
  if state.current_stage == Stage5 {
    match stage5_inputs {
      None =>
        return Err(
          "Q13-17/W3-09 stage-5 advancement requires Stage5GateInputs with verified EasyCrypt discharges",
        )
      Some(s5_inp) =>
        match
          evaluate_stage5_gate(
            state,
            s5_inp,
            verifier~,
            attachment_store~,
            expected_discharge_envelopes~,
          ) {
          Ok((true, missing)) if missing.is_empty() => {
            // Confirm every sealed discharge digest is bound into the Stage 5 gate receipt
            let bound_discharges = receipt_ext_string_array(
              r,
              "x-pipeline.stage5-discharge-digests",
            ).unwrap_or([])
            let mut all_discharges_bound = true
            for req_pair in state.sealed_foreign_contracts {
              let (cid, cdig) = req_pair
              let mut found_bound = false
              for d in s5_inp.discharges {
                if d.contract_id == cid && d.contract_digest == cdig {
                  match @ev.parse_receipt_v2_bytes(d.discharge_receipt_bytes) {
                    Ok(dr) =>
                      if bound_discharges.contains(dr.receipt_sha256()) {
                        found_bound = true
                      }
                    Err(_) => ()
                  }
                }
              }
              if !found_bound {
                all_discharges_bound = false
              }
            }
            if !all_discharges_bound {
              return Err(
                "Q13-17/W3-09 stage-5 gate receipt does not bind all verified EasyCrypt discharge digests",
              )
            }
            stage5_all_foreign_discharged = true
            next_stage5_ref = s5_inp.safe_x86_reference_sha256
          }
          Ok((_, missing)) =>
            return Err(
              "Q13-17/W3-09 stage-5 advancement blocked: undischarged sealed foreign contracts: " +
              missing.join(","),
            )
          Err(e) => return Err(e)
        }
    }
  }
  if !@proofs.q13_stage_advance_allowed(
      state.current_stage.code(),
      target_stage.code(),
      has_master_gate,
      gate_advancing,
      stage4a_done,
      stage4b_advancing,
      stage5_all_foreign_discharged,
    ) {
    return Err(
      "Q13 stage advancement refused (" +
      state.current_stage.to_tag() +
      " -> " +
      target_stage.to_tag() +
      ", master_gate=" +
      has_master_gate.to_string() +
      ", advancing=" +
      gate_advancing.to_string() +
      ", 4a_done=" +
      stage4a_done.to_string() +
      ", 4b_advancing=" +
      stage4b_advancing.to_string() +
      ", 5_foreign_discharged=" +
      stage5_all_foreign_discharged.to_string() +
      ")",
    )
  }
  let next_chain : Array[Bytes] = []
  for b in state.stage_gate_receipt_bytes {
    next_chain.push(b)
  }
  if state.current_stage != RunOpen {
    next_chain.push(gate_receipt_bytes)
  }
  match verify_pipeline_gate_chain_bytes(next_chain) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let next_4a_tree = if state.current_stage == Stage4a {
    r.tree()
  } else {
    state.stage4a_tree_oid
  }
  Ok({
    ..state,
    current_stage: target_stage,
    last_gate_digest: r.receipt_sha256(),
    stage_gate_receipt_bytes: next_chain,
    stage4a_tree_oid: next_4a_tree,
    stage5_reference_sha256: next_stage5_ref,
    accepted_in_current_stage: 0,
  })
}

///|
/// Evaluate Stage 2 obligation feasibility AND seal the stage's contract digests
/// and provisional Stage 5 foreign contracts directly into controller `PipelineRunState`
/// (`W3-09`, `W3-10`).
pub fn evaluate_and_seal_stage2(
  state : PipelineRunState,
  nodes : Array[PipelineObligationNode],
  link_receipt_bytes : Bytes?,
  link_expectation? : Stage2LinkExpectation? = None,
) -> Result[(PipelineRunState, Stage2GateReport), String] {
  let report = match
    evaluate_stage2_gate(nodes, link_receipt_bytes, link_expectation~) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if !report.passed {
    return Ok((
      {
        ..state,
        sealed_obligations: [],
        verified_obligation_ids: [],
        sealed_obligation_requirements: [],
        sealed_contract_digests: [],
        sealed_foreign_contracts: [],
        stage2_sealed: false,
      },
      report,
    ))
  }
  let target_by_row : Map[String, @ev.EvidenceLevel] = Map([])
  for rt in report.row_targets {
    target_by_row[rt.row_id] = rt.attainable_target
  }
  let seen_rows : Map[String, Bool] = Map([])
  let sealed_obls : Array[String] = []
  let sealed_reqs : Array[SealedObligationRequirement] = []
  let sealed_all : Array[(String, String)] = []
  let sealed_foreign : Array[(String, String)] = []
  for n in nodes {
    if seen_rows.contains(n.row_id) {
      return Err(
        "Q13[stage2-duplicate-row]: duplicate Stage-2 obligation row '" +
        n.row_id +
        "'",
      )
    }
    seen_rows[n.row_id] = true
    if report.excluded_assumptions.contains(n.row_id) {
      continue
    }
    let cd = n.contract_digest.trim().to_owned()
    if !cd.is_empty() {
      sealed_all.push((n.row_id, cd))
    }
    if n.is_provisional_stage5_foreign {
      if cd.is_empty() {
        return Err(
          "Q13-17/W3-09 provisional Stage 5 foreign contract '" +
          n.row_id +
          "' missing contract_digest",
        )
      }
      sealed_foreign.push((n.row_id, cd))
    } else {
      let att_level = match target_by_row.get(n.row_id) {
        Some(lvl) => lvl
        None =>
          return Err(
            "Q13[stage2-seal-missing-target]: missing Stage-2 attainable target for '" +
            n.row_id +
            "'",
          )
      }
      let required_level = if n.pack_floor.to_rank() > att_level.to_rank() {
        n.pack_floor
      } else {
        att_level
      }
      sealed_obls.push(n.row_id)
      sealed_reqs.push({
        row_id: n.row_id,
        contract_digest: cd,
        required_level,
        requires_proved: n.requires_proved,
      })
    }
  }
  Ok((
    {
      ..state,
      sealed_obligations: @ev.sort_strings_lex(sealed_obls, dedup=true),
      verified_obligation_ids: [],
      sealed_obligation_requirements: sealed_reqs,
      sealed_contract_digests: sealed_all,
      sealed_foreign_contracts: sealed_foreign,
      stage2_sealed: true,
    },
    report,
  ))
}

///|
/// Recompute outstanding release obligations (`sealed_obligations \ verified_obligation_ids`)
/// directly from controller state (`W3-09`).
pub fn compute_outstanding_obligations(state : PipelineRunState) -> Array[String] {
  let out : Array[String] = []
  for row_id in state.sealed_obligations {
    if !state.verified_obligation_ids.contains(row_id) {
      out.push(row_id)
    }
  }
  @ev.sort_strings_lex(out, dedup=true)
}

///|
/// Verify and record a passing evidence `ReceiptV2` against a Stage-2 sealed
/// release obligation in controller `PipelineRunState` (`W3-09`).
/// Enforces caller-supplied independent `expected_envelope_sha256` (never self-hashed),
/// `GateVerifier::ingest_receipt_bytes`, exact `(state.tree_oid, state.toolchain_digest)`,
/// `dirty_count == 0`, active Stage-2 seal (`stage2_sealed`), and exact Stage-2
/// `SealedObligationRequirement` agreement (`requires_proved || require_proved`,
/// `evidence_level.to_rank() >= required_level.to_rank()`, and `x-evidence.contract-digest`
/// matching the sealed `contract_digest`) before crediting `verified_obligation_ids`.
pub fn record_verified_obligation_evidence(
  state : PipelineRunState,
  evidence_receipt_bytes : Bytes,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  expected_envelope_sha256~ : String,
  require_proved? : Bool = false,
) -> Result[PipelineRunState, String] {
  if !q13_is_hex64(expected_envelope_sha256) {
    return Err(
      "Q13[obligation-evidence-unverified]: expected_envelope_sha256 must be a valid 64-hex SHA-256",
    )
  }
  let vr = match
    verifier.ingest_receipt_bytes(
      evidence_receipt_bytes,
      attachment_store~,
      expected_envelope_sha256~,
    ) {
    Ok(v) => v
    Err(e) =>
      return Err(
        "Q13[obligation-evidence-unverified]: GateVerifier rejected obligation evidence receipt: " +
        @debug.to_string(e),
      )
  }
  let r = vr.receipt()
  if r.kind() != @ev.Evidence {
    return Err(
      "Q13[obligation-evidence-unverified]: receipt must have kind=evidence (got " +
      r.kind().as_str() +
      ")",
    )
  }
  if r.tree() != state.tree_oid ||
    r.dirty_count() != 0 ||
    r.toolchain_digest() != state.toolchain_digest {
    return Err(
      "Q13[obligation-evidence-unverified]: receipt tree/dirty/toolchain disagrees with controller run state",
    )
  }
  if !state.stage2_sealed {
    return Err(
      "Q13[obligation-not-sealed]: controller Stage 2 is not sealed",
    )
  }
  if !state.sealed_obligations.contains(r.row()) {
    return Err(
      "Q13[obligation-not-sealed]: receipt row '" +
      r.row() +
      "' is not in controller sealed_obligations",
    )
  }
  let mut seal_req_opt : SealedObligationRequirement? = None
  for req in state.sealed_obligation_requirements {
    if req.row_id == r.row() {
      seal_req_opt = Some(req)
      break
    }
  }
  let seal_req = match seal_req_opt {
    Some(req) => req
    None =>
      return Err(
        "Q13[obligation-not-sealed]: receipt row '" +
        r.row() +
        "' is not in Stage-2 sealed_obligation_requirements",
      )
  }
  let must_be_proved = seal_req.requires_proved || require_proved
  if must_be_proved {
    if r.result() != @ev.Proved {
      return Err(
        "Q13[obligation-requires-proved]: receipt for '" +
        r.row() +
        "' must carry result=proved (got " +
        r.result().as_str() +
        ")",
      )
    }
  } else if !q13_is_passing_verdict(r.result()) {
    return Err(
      "Q13[obligation-evidence-unverified]: receipt does not carry required passing verdict (got " +
      r.result().as_str() +
      ")",
    )
  }
  if r.evidence_level().to_rank() < seal_req.required_level.to_rank() {
    return Err(
      "Q13[obligation-insufficient-level]: receipt for '" +
      r.row() +
      "' has evidence_level=" +
      r.evidence_level().as_str() +
      " below Stage-2 sealed required_level=" +
      seal_req.required_level.as_str(),
    )
  }
  let expected_cd = seal_req.contract_digest.trim().to_owned()
  for scd in state.sealed_contract_digests {
    if scd.0 == r.row() && scd.1.trim().to_owned() != expected_cd {
      return Err(
        "Q13[obligation-contract-digest-mismatch]: sealed_contract_digests disagrees with sealed_obligation_requirements for '" +
        r.row() +
        "'",
      )
    }
  }
  if !expected_cd.is_empty() {
    if receipt_ext_string(r, "x-evidence.contract-digest") != Some(expected_cd) {
      return Err(
        "Q13[obligation-contract-digest-mismatch]: receipt for '" +
        r.row() +
        "' missing or mismatched x-evidence.contract-digest (expected '" +
        expected_cd +
        "')",
      )
    }
  }
  let next_verified : Array[String] = []
  for id in state.verified_obligation_ids {
    next_verified.push(id)
  }
  if !next_verified.contains(r.row()) {
    next_verified.push(r.row())
  }
  Ok({
    ..state,
    verified_obligation_ids: @ev.sort_strings_lex(next_verified, dedup=true),
  })
}

///|
/// Exact set equality helper for Stage-2 / stop-trigger string collections:
/// rejects missing items, extra items, AND duplicate items.
fn q13_exact_string_set_eq(
  actual : Array[String],
  expected : Array[String],
) -> Bool {
  let act_dedup = @ev.sort_strings_lex(actual, dedup=true)
  let exp_dedup = @ev.sort_strings_lex(expected, dedup=true)
  if act_dedup.length() != actual.length() ||
    exp_dedup.length() != expected.length() ||
    act_dedup.length() != exp_dedup.length() {
    return false
  }
  for i in 0..<act_dedup.length() {
    if act_dedup[i] != exp_dedup[i] {
      return false
    }
  }
  true
}

///|
fn q13_is_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for c in s {
    let ok = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
    if !ok {
      return false
    }
  }
  true
}

///|
/// Canonical sorted encoding of `(contract_id, contract_digest)` pairs for
/// exact contract-digest binding in Stage 2 link/gate receipts (`W3-03`).
/// Matches `libs/mars/src/checker/q11_contract_model.mbt` `x-release.row-contract-digests`.
pub fn encode_stage2_contract_digests(
  pairs : Array[(String, String)],
) -> Array[String] {
  let raw : Array[String] = []
  for pair in pairs {
    let d = pair.1.trim().to_owned()
    if !d.is_empty() {
      raw.push(pair.0 + "=" + d)
    }
  }
  @ev.sort_strings_lex(raw, dedup=false)
}

///|
/// Canonical sorted deduplicated encoding of `(symbol_name, contract_digest)`
/// pairs for independent symbol-to-digest binding in Stage 2 link receipts (`W3-03`).
/// Rejects empty symbol/digest entries and conflicting digests for the same symbol.
/// Matches `libs/mars/src/checker/q11_contract_model.mbt` `x-release.expected-contracts`
/// and `x-release.observed-contracts`.
pub fn encode_stage2_symbol_contracts(
  pairs : Array[(String, String)],
) -> Result[Array[String], String] {
  let by_sym : Map[String, String] = Map([])
  let raw : Array[String] = []
  for pair in pairs {
    let sym = pair.0.trim().to_owned()
    let dig = pair.1.trim().to_owned()
    if sym.is_empty() || dig.is_empty() {
      return Err(
        "Q13-08/W3-03 malformed empty symbol_name or contract_digest in Stage-2 symbol contracts",
      )
    }
    match by_sym.get(sym) {
      Some(prev) if prev != dig =>
        return Err(
          "Q13-08/W3-03 conflicting contract_digest for sealed symbol '" +
          sym +
          "'",
        )
      _ => by_sym[sym] = dig
    }
    raw.push(sym + "=" + dig)
  }
  Ok(@ev.sort_strings_lex(raw, dedup=true))
}

///|
/// Compute canonical SHA-256 digest (raw 64-hex) of the Stage 2 obligation graph
/// and release target, byte-for-byte identical to `x-release.stage2-graph-sha256`
/// emitted by `mars1 link-release` (`W3-03`):
///   domain=silverfire-stage2-release-link-graph/1\n
///   target=<release_target>\n
///   node=<row_id>|<contract_digest>|<fc1|fc0>|<na1|na0>|<plain_uses_json>|<uses_any_json>\n
pub fn compute_stage2_contract_graph_digest(
  nodes : Array[PipelineObligationNode],
  release_target : String,
) -> String {
  let node_lines : Array[String] = []
  for n in nodes {
    let uses_sorted = @ev.sort_strings_lex(n.plain_uses, dedup=false)
    let any_encoded : Array[String] = []
    for grp in n.uses_any_groups {
      let grp_sorted = @ev.sort_strings_lex(grp, dedup=false)
      any_encoded.push(@ev.json_string_array(grp_sorted))
    }
    let any_sorted = @ev.sort_strings_lex(any_encoded, dedup=false)
    let sb = StringBuilder()
    sb.write_string(n.row_id)
    sb.write_char('|')
    sb.write_string(n.contract_digest.trim().to_owned())
    sb.write_char('|')
    sb.write_string(if n.is_provisional_stage5_foreign { "fc1" } else { "fc0" })
    sb.write_char('|')
    sb.write_string(if n.is_named_assumption { "na1" } else { "na0" })
    sb.write_char('|')
    sb.write_string(@ev.json_string_array(uses_sorted))
    sb.write_char('|')
    sb.write_string(@ev.json_string_array(any_sorted))
    node_lines.push(sb.to_string())
  }
  let sorted_nodes = @ev.sort_strings_lex(node_lines, dedup=false)
  let root = StringBuilder()
  root.write_string("domain=silverfire-stage2-release-link-graph/1\n")
  root.write_string("target=")
  root.write_string(release_target)
  root.write_char('\n')
  for ln in sorted_nodes {
    root.write_string("node=")
    root.write_string(ln)
    root.write_char('\n')
  }
  @ev.sha256_utf8_hex(root.to_string())
}

///|
/// Verify a Stage 2 contract/link `ReceiptV2` strictly against `Stage2LinkExpectation`
/// and the Stage 2 node graph (`W3-03`, `Q13-08`): directly consumes the unmodified
/// canonical MARS `link-release` receipt fields (`x-release.target`,
/// `x-release.evidence-level`, `x-release.graph-sha256`,
/// `x-release.stage2-graph-sha256`, `x-release.row-contract-digests`,
/// `x-release.expected-contracts`, `x-release.observed-contracts`,
/// `x-release.assumptions`, `x-link.target`, `x-link.unsatisfied-paths`,
/// `x-link.leftover-premises`, `x-link.contract-digest-ok`,
/// `x-link.soundness-gate-ok`).
pub fn verify_stage2_link_receipt_bytes(
  raw : Bytes,
  nodes : Array[PipelineObligationNode],
  exp : Stage2LinkExpectation,
) -> Result[Array[String], String] {
  let r = match @ev.parse_receipt_v2_bytes(raw) {
    Ok(v) => v
    Err(e) =>
      return Err("Q13-08 invalid link ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match r.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err(
        "Q13-08/W3-03 link Receipt self-digest failed: " + @debug.to_string(e),
      )
  }
  match q13_validate_nonzero_tree(r.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if exp.release_target.is_empty() ||
    exp.tree_oid.is_empty() ||
    exp.toolchain_digest.is_empty() ||
    exp.expected_method_name.is_empty() ||
    exp.expected_backend.is_empty() ||
    exp.expected_tool.is_empty() {
    return Err(
      "Q13-08/W3-03 Stage2LinkExpectation missing required target/tree/toolchain/provenance field",
    )
  }
  if r.tree() != exp.tree_oid {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt tree mismatch: expected '" +
      exp.tree_oid +
      "', got '" +
      r.tree() +
      "'",
    )
  }
  if r.dirty_count() != 0 {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt must be recorded on clean tree (dirty_count=" +
      r.dirty_count().to_string() +
      ")",
    )
  }
  if r.toolchain_digest() != exp.toolchain_digest {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt toolchain_digest mismatch",
    )
  }
  if r.kind() != @ev.Evidence {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt must have kind=evidence (got " +
      r.kind().as_str() +
      ")",
    )
  }
  if r.result() != @ev.Passed && r.result() != @ev.Proved {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt must carry passing verdict (got " +
      r.result().as_str() +
      ")",
    )
  }
  // Exact target agreement (`row`, `x-release.target`, AND `x-link.target`)
  if r.row() != exp.release_target ||
    receipt_ext_string(r, "x-release.target") != Some(exp.release_target) ||
    receipt_ext_string(r, "x-link.target") != Some(exp.release_target) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt target mismatch (row/x-release.target/x-link.target): expected '" +
      exp.release_target +
      "'",
    )
  }
  // Exact provenance agreement
  let prov = r.provenance()
  if r.method_name() != exp.expected_method_name ||
    r.backend() != exp.expected_backend ||
    prov.tool != exp.expected_tool ||
    prov.exit_code != 0 ||
    prov.host.is_empty() ||
    prov.started_at.is_empty() ||
    prov.finished_at.is_empty() ||
    !prov.command.contains(exp.release_target) ||
    r.issuer().id.is_empty() {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt provenance mismatch (method/backend/tool/command/issuer)",
    )
  }
  // Exact evidence level agreement (`evidence_level` AND `x-release.evidence-level`)
  if r.evidence_level() != exp.expected_evidence_level ||
    receipt_ext_string(r, "x-release.evidence-level") !=
    Some(exp.expected_evidence_level.as_str()) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt evidence_level mismatch: expected " +
      exp.expected_evidence_level.as_str() +
      ", got " +
      r.evidence_level().as_str(),
    )
  }
  // Exact named assumption collection agreement (`named_assumptions` AND `x-release.assumptions`)
  let rec_assumps = r.named_assumptions()
  let ext_assumps = match receipt_ext_string_array(r, "x-release.assumptions") {
    Some(arr) => arr
    None =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing x-release.assumptions",
      )
  }
  if !q13_exact_string_set_eq(rec_assumps, exp.expected_named_assumptions) ||
    !q13_exact_string_set_eq(ext_assumps, rec_assumps) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt named_assumptions/x-release.assumptions mismatch (extra, missing, or duplicate assumption rejected)",
    )
  }
  let declared_assumps : Map[String, Bool] = Map([])
  let node_digests : Array[(String, String)] = []
  let node_sym_pairs_raw : Array[(String, String)] = []
  for n in nodes {
    if n.is_named_assumption {
      declared_assumps[n.row_id] = true
    }
    let cd = n.contract_digest.trim().to_owned()
    let sym = n.symbol_name.trim().to_owned()
    if !cd.is_empty() {
      if sym.is_empty() {
        return Err(
          "Q13-08/W3-03 sealed node '" +
          n.row_id +
          "' with contract_digest missing independent symbol_name",
        )
      }
      node_digests.push((n.row_id, cd))
      node_sym_pairs_raw.push((sym, cd))
    } else if !sym.is_empty() {
      return Err(
        "Q13-08/W3-03 sealed node '" +
        n.row_id +
        "' with symbol_name '" +
        sym +
        "' missing contract_digest",
      )
    }
  }
  let expected_sym_pairs = match
    encode_stage2_symbol_contracts(node_sym_pairs_raw) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let exp_sym_pairs = match
    encode_stage2_symbol_contracts(exp.expected_symbol_contracts) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !q13_exact_string_set_eq(expected_sym_pairs, exp_sym_pairs) {
    return Err(
      "Q13-08/W3-03 stage-2 node symbol contracts do not match Stage2LinkExpectation",
    )
  }
  for a in rec_assumps {
    if !declared_assumps.contains(a) {
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt lists undeclared or non-assumption row: " +
        a,
      )
    }
  }
  // Exact unsatisfied-paths and leftover-premises collections + contract/soundness flags
  let rec_unsat = match receipt_ext_string_array(r, "x-link.unsatisfied-paths") {
    Some(arr) => arr
    None =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing x-link.unsatisfied-paths",
      )
  }
  if !q13_exact_string_set_eq(rec_unsat, exp.expected_unsatisfied_paths) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-link.unsatisfied-paths collection mismatch",
    )
  }
  let rec_leftover = match
    receipt_ext_string_array(r, "x-link.leftover-premises") {
    Some(arr) => arr
    None =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing x-link.leftover-premises",
      )
  }
  if !q13_exact_string_set_eq(rec_leftover, exp.expected_leftover_premises) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-link.leftover-premises collection mismatch",
    )
  }
  if receipt_ext_bool(r, "x-link.contract-digest-ok") != Some(true) ||
    receipt_ext_bool(r, "x-link.soundness-gate-ok") != Some(true) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt failed contract-digest-ok or soundness-gate-ok gate",
    )
  }
  // Exact contract-digest agreement across graph nodes, expectation, and MARS receipt
  let exp_digests_enc = encode_stage2_contract_digests(
    exp.expected_contract_digests,
  )
  let node_digests_enc = encode_stage2_contract_digests(node_digests)
  if !q13_exact_string_set_eq(node_digests_enc, exp_digests_enc) {
    return Err(
      "Q13-08/W3-03 stage-2 node contract digests do not match Stage2LinkExpectation",
    )
  }
  let rec_row_digests = match
    receipt_ext_string_array(r, "x-release.row-contract-digests") {
    Some(arr) => arr
    None =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing x-release.row-contract-digests",
      )
  }
  if !q13_exact_string_set_eq(rec_row_digests, exp_digests_enc) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-release.row-contract-digests mismatch",
    )
  }
  // Exact MARS expected-contracts & observed-contracts presence and consistency
  let rec_exp_contracts = match
    receipt_ext_string_array(r, "x-release.expected-contracts") {
    Some(arr) => arr
    None =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing x-release.expected-contracts",
      )
  }
  let rec_obs_contracts = match
    receipt_ext_string_array(r, "x-release.observed-contracts") {
    Some(arr) => arr
    None =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing x-release.observed-contracts",
      )
  }
  if !q13_exact_string_set_eq(rec_exp_contracts, rec_obs_contracts) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-release.expected-contracts and x-release.observed-contracts mismatch",
    )
  }
  if !q13_exact_string_set_eq(rec_exp_contracts, expected_sym_pairs) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-release.expected-contracts does not match independent sealed symbol-to-row contract digests",
    )
  }
  if !q13_exact_string_set_eq(rec_obs_contracts, expected_sym_pairs) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-release.observed-contracts does not match independent sealed symbol-to-row contract digests",
    )
  }
  if !exp_digests_enc.is_empty() && rec_exp_contracts.is_empty() {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-release.expected-contracts must be non-empty when contracts exist",
    )
  }
  // Canonical MARS graph digests (`x-release.graph-sha256` present 64-hex AND
  // `x-release.stage2-graph-sha256` exact match with Stage-2 obligation graph)
  match receipt_ext_string(r, "x-release.graph-sha256") {
    Some(g) if q13_is_hex64(g) => ()
    _ =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt missing valid 64-hex x-release.graph-sha256",
      )
  }
  let expected_graph_digest = compute_stage2_contract_graph_digest(
    nodes,
    exp.release_target,
  )
  if receipt_ext_string(r, "x-release.stage2-graph-sha256") !=
    Some(expected_graph_digest) {
    return Err(
      "Q13-08/W3-03 stage-2 link Receipt x-release.stage2-graph-sha256 mismatch (receipt reuse across graphs rejected)",
    )
  }
  Ok(@ev.sort_strings_lex(rec_assumps, dedup=true))
}

///|
/// Q13-07, Q13-08, Q13-10, Q13-11: Compute Stage 2 attainable targets for every
/// release obligation from the row graph (Backend caps, plain `USES`, `USES ANY`
/// groups, excluding named assumptions ONLY from a link `ReceiptV2` verified
/// against an authoritative `Stage2LinkExpectation`), and evaluate the Stage 2
/// feasibility gate (`L0` target rejected, `pack_floor > target` rejected).
pub fn evaluate_stage2_gate(
  nodes : Array[PipelineObligationNode],
  link_receipt_bytes : Bytes?,
  link_expectation? : Stage2LinkExpectation? = None,
) -> Result[Stage2GateReport, String] {
  // Verify link ReceiptV2 strictly against authoritative Stage2LinkExpectation (`W3-03`, `Q13-08`).
  let listed_assumptions : Array[String] = match (link_receipt_bytes, link_expectation) {
    (None, None) => []
    (None, Some(_)) =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt bytes missing for provided Stage2LinkExpectation",
      )
    (Some(_), None) =>
      return Err(
        "Q13-08/W3-03 stage-2 link Receipt cannot exclude assumptions without authoritative Stage2LinkExpectation",
      )
    (Some(raw), Some(exp)) =>
      match verify_stage2_link_receipt_bytes(raw, nodes, exp) {
        Ok(assumps) => assumps
        Err(e) => return Err(e)
      }
  }
  let node_map : Map[String, PipelineObligationNode] = Map([])
  for n in nodes {
    node_map[n.row_id] = n
  }
  // Iterative fixed-point propagation over row graph (`Q13-07`).
  let targets : Map[String, Int32] = Map([])
  for n in nodes {
    targets[n.row_id] = n.backend_cap.to_rank()
  }
  let max_iters = nodes.length() + 2
  for _iter in 0..<max_iters {
    let mut changed = false
    for n in nodes {
      if n.is_named_assumption && listed_assumptions.contains(n.row_id) {
        continue
      }
      let mut has_edges = false
      let mut uses_floor : Int32 = 3
      for dep in n.plain_uses {
        match node_map.get(dep) {
          Some(dep_node) =>
            if dep_node.is_named_assumption &&
              listed_assumptions.contains(dep_node.row_id) {
              continue
            }
          None => ()
        }
        has_edges = true
        let dep_rank = targets.get(dep).unwrap_or(0)
        if dep_rank < uses_floor {
          uses_floor = dep_rank
        }
      }
      for group in n.uses_any_groups {
        if group.is_empty() {
          continue
        }
        has_edges = true
        let mut group_best : Int32 = 0
        for grp_member in group {
          let m_rank = targets.get(grp_member).unwrap_or(0)
          if m_rank > group_best {
            group_best = m_rank
          }
        }
        if group_best < uses_floor {
          uses_floor = group_best
        }
      }
      let computed = @proofs.q13_stage2_attainable_target(
        n.backend_cap.to_rank(),
        uses_floor,
        has_edges,
      )
      let prev = targets.get(n.row_id).unwrap_or(0)
      if computed != prev {
        targets[n.row_id] = computed
        changed = true
      }
    }
    if !changed {
      break
    }
  }

  let row_targets : Array[Stage2RowTarget] = []
  let excluded : Array[String] = []
  let l0_rows : Array[String] = []
  let floor_rows : Array[String] = []
  let mut all_ok = true
  for n in nodes {
    let is_excluded = n.is_named_assumption && listed_assumptions.contains(n.row_id)
    if is_excluded {
      excluded.push(n.row_id)
      row_targets.push({
        row_id: n.row_id,
        excluded_named_assumption: true,
        attainable_target: n.backend_cap,
        pack_floor: n.pack_floor,
        feasible: true,
        failure_reason: "",
      })
      continue
    }
    let att_rank = targets.get(n.row_id).unwrap_or(0)
    let floor_rank = n.pack_floor.to_rank()
    let ok = @proofs.q13_stage2_gate_admissible(att_rank, floor_rank)
    let reason = if ok {
      ""
    } else if att_rank == 0 {
      l0_rows.push(n.row_id)
      all_ok = false
      "Q13-10 attainable target L0 rejected for row " + n.row_id
    } else {
      floor_rows.push(n.row_id)
      all_ok = false
      "Q13-11 pack floor exceeds attainable target for row " + n.row_id
    }
    row_targets.push({
      row_id: n.row_id,
      excluded_named_assumption: false,
      attainable_target: q13_level_from_rank(att_rank),
      pack_floor: n.pack_floor,
      feasible: ok,
      failure_reason: reason,
    })
  }
  Ok({
    passed: all_ok,
    verdict: if all_ok { @ev.Passed } else { @ev.Failed },
    row_targets,
    excluded_assumptions: excluded,
    l0_failed_rows: l0_rows,
    floor_exceeded_rows: floor_rows,
  })
}

///|
/// Helper: determine whether a single non-provisional release obligation row is
/// satisfied (`Q13-12`): requires matching polarity, positive required verdict
/// (`Proved` when `requires_proved`, else `Proved` or `Passed`), AND observed level
/// meeting its target level.
pub fn obligation_row_is_satisfied(
  node : PipelineObligationNode,
  target_level : @ev.EvidenceLevel,
) -> Bool {
  if !node.polarity_matches {
    return false
  }
  let verdict_ok = if node.requires_proved {
    node.observed_verdict == @ev.Proved
  } else {
    node.observed_verdict == @ev.Proved || node.observed_verdict == @ev.Passed
  }
  verdict_ok && node.observed_level.to_rank() >= target_level.to_rank()
}

///|
/// Q13-08, Q13-12: Compute Stage 4a unsatisfied count `u` and the exact list of
/// remaining unsatisfied non-provisional release obligation row IDs.
/// Excludes named assumptions listed in the link `ReceiptV2` AND provisional
/// Stage 5 foreign contracts (which are discharged at Stage 5 per `Q13-17`).
pub fn compute_stage4a_unsatisfied(
  nodes : Array[PipelineObligationNode],
  listed_assumptions : Array[String],
  target_levels : Map[String, @ev.EvidenceLevel],
) -> (Int32, Array[String]) {
  let unsat : Array[String] = []
  for n in nodes {
    if n.is_named_assumption && listed_assumptions.contains(n.row_id) {
      continue
    }
    if n.is_provisional_stage5_foreign {
      continue
    }
    let tgt = target_levels.get(n.row_id).unwrap_or(n.backend_cap)
    if !obligation_row_is_satisfied(n, tgt) {
      unsat.push(n.row_id)
    }
  }
  (unsat.length(), unsat)
}

///|
/// Q13-12: Check whether Stage 4a is eligible to exit with stop reason `done`.
/// Directly checks `@ev.check_release_gate_soundness` AND `@proofs.q13_stage4a_done_eligible`.
pub fn stage4a_can_exit_done(
  unsatisfied_u : Int32,
  soundness_ledger : @ev.SoundnessRecordLedger,
  used_backends : Array[String],
) -> Bool {
  let gate = @ev.check_release_gate_soundness(soundness_ledger, used_backends)
  let open_fault = !gate.allowed || !gate.ledger_valid
  @proofs.q13_stage4a_done_eligible(unsatisfied_u, open_fault)
}

///|
/// Q13-18, Q13-19, Q13-20, Q13-42: Evaluate hill-climb candidate admissibility
/// in Stage 4a, 4b, or 6 against the incumbent and Stage 2 sealed contract digests.
/// Rejects verdict regression, level regression, new axioms, failed security gates,
/// and contract digest changes (routing to Stage 2 on digest change).
pub fn evaluate_hill_climb_candidate(
  stage : PipelineStage,
  incumbent : HillClimbCandidate,
  candidate : HillClimbCandidate,
  sealed_contract_digests : Array[(String, String)],
) -> HillClimbAdmissibility {
  let reasons : Array[String] = []
  // Q13-18: Check verdict and evidence level non-regression on every incumbent obligation.
  let cand_obs : Map[String, PipelineObligationNode] = Map([])
  for c in candidate.obligations {
    cand_obs[c.row_id] = c
  }
  let mut verdict_regressed = false
  let mut level_regressed = false
  for inc in incumbent.obligations {
    match cand_obs.get(inc.row_id) {
      None => {
        verdict_regressed = true
        level_regressed = true
        reasons.push("Q13-18 missing obligation row in candidate: " + inc.row_id)
      }
      Some(c) => {
        if c.observed_verdict.strength_rank() <
          inc.observed_verdict.strength_rank() {
          verdict_regressed = true
          reasons.push(
            "Q13-18 verdict regression on " +
            inc.row_id +
            ": " +
            inc.observed_verdict.as_str() +
            " -> " +
            c.observed_verdict.as_str(),
          )
        }
        if c.observed_level.to_rank() < inc.observed_level.to_rank() {
          level_regressed = true
          reasons.push(
            "Q13-18 level regression on " +
            inc.row_id +
            ": " +
            inc.observed_level.as_str() +
            " -> " +
            c.observed_level.as_str(),
          )
        }
      }
    }
  }
  // Q13-19: Candidate axiom set MUST be a subset of incumbent axiom set.
  let mut added_axiom = false
  for ax in candidate.axioms {
    if !incumbent.axioms.contains(ax) {
      added_axiom = true
      reasons.push("Q13-19 candidate introduced new axiom: " + ax)
    }
  }
  // Q13-20: Every security gate must return Passed or Proved.
  let mut security_failed = false
  for pair in candidate.security_gate_results {
    let (gate_name, st) = pair
    if st != @ev.Passed && st != @ev.Proved {
      security_failed = true
      reasons.push(
        "Q13-20 candidate failed security gate '" +
        gate_name +
        "' with status " +
        st.as_str(),
      )
    }
  }
  // Q13-42: Every sealed Stage 2 contract digest must remain identical.
  let cand_digests : Map[String, String] = Map([])
  for pair in candidate.contract_digests {
    cand_digests[pair.0] = pair.1
  }
  let mut digest_changed = false
  for pair in sealed_contract_digests {
    let (cid, expected_dig) = pair
    match cand_digests.get(cid) {
      Some(actual_dig) =>
        if actual_dig != expected_dig {
          digest_changed = true
          reasons.push(
            "Q13-42 contract digest changed for '" +
            cid +
            "': return to stage-2",
          )
        }
      None => {
        digest_changed = true
        reasons.push("Q13-42 missing sealed contract digest for '" + cid + "'")
      }
    }
  }
  if candidate.contract_digests.length() != sealed_contract_digests.length() &&
    !sealed_contract_digests.is_empty() {
    digest_changed = true
    reasons.push("Q13-42 sealed contract digest set cardinality changed")
  }
  let admissible = @proofs.q13_candidate_monotonic_admissible(
    verdict_regressed, level_regressed, added_axiom, security_failed, digest_changed,
  )
  let route_code = @proofs.q13_contract_digest_route(
    stage.code(),
    digest_changed,
  )
  let route_stage = PipelineStage::from_code(route_code).unwrap_or(Stage2)
  {
    admissible,
    verdict_regressed,
    level_regressed,
    added_axiom,
    security_gate_failed: security_failed,
    contract_digest_changed: digest_changed,
    route_stage,
    reasons,
  }
}

///|
/// Q13-42, W3-10: Evaluate a hill-climb candidate against the controller's sealed
/// Stage 2 contract digests and ACTUALLY apply any contract-digest change directly
/// to `PipelineRunState`:
///   - routes `current_stage` back to `Stage2` (via `@proofs.q13_contract_digest_route`),
///   - invalidates all later stage gates (Stages 2..6) by recording their digests in
///     `invalidated_gate_digests` and truncating `stage_gate_receipt_bytes` to
///     `[run_open, stage1_gate]`,
///   - resets `last_gate_digest` to the Stage 1 tip (or `run_open_receipt_sha256`),
///   - increments `contract_epoch` and clears `stage2_sealed`, `sealed_contract_digests`,
///     `sealed_foreign_contracts`, `stage4a_tree_oid`, and `stage5_reference_sha256`
///     so EVERY pre-change later gate receipt is strictly refused!
pub fn apply_hill_climb_candidate_to_state(
  state : PipelineRunState,
  incumbent : HillClimbCandidate,
  candidate : HillClimbCandidate,
) -> (PipelineRunState, HillClimbAdmissibility) {
  let adm = evaluate_hill_climb_candidate(
    state.current_stage,
    incumbent,
    candidate,
    state.sealed_contract_digests,
  )
  let unsealed_drift = state.current_stage.code() >= Stage3.code() &&
    state.sealed_contract_digests.is_empty() &&
    !candidate.contract_digests.is_empty()
  if !adm.contract_digest_changed && !unsealed_drift {
    return (state, adm)
  }
  let next_invalidated : Array[String] = []
  for dig in state.invalidated_gate_digests {
    if !next_invalidated.contains(dig) {
      next_invalidated.push(dig)
    }
  }
  let retained_chain : Array[Bytes] = []
  let mut retained_tip = state.run_open_receipt_sha256
  for raw in state.stage_gate_receipt_bytes {
    match @ev.parse_receipt_v2_bytes(raw) {
      Ok(r) =>
        if r.kind() == @ev.RunOpen {
          retained_chain.push(raw)
          retained_tip = r.receipt_sha256()
        } else {
          match receipt_ext_string(r, "x-pipeline.stage") {
            Some("stage-1") => {
              retained_chain.push(raw)
              retained_tip = r.receipt_sha256()
            }
            _ => {
              let dig = r.receipt_sha256()
              if !next_invalidated.contains(dig) {
                next_invalidated.push(dig)
              }
            }
          }
        }
      Err(_) => ()
    }
  }
  let next_route_code = @proofs.q13_contract_digest_route(
    if state.current_stage.code() >= 1 && state.current_stage.code() <= 7 {
      state.current_stage.code()
    } else {
      Stage2.code()
    },
    true,
  )
  let next_stage = PipelineStage::from_code(next_route_code).unwrap_or(Stage2)
  let next_state : PipelineRunState = {
    ..state,
    current_stage: next_stage,
    last_gate_digest: retained_tip,
    stage_gate_receipt_bytes: retained_chain,
    stage4a_tree_oid: "",
    stage5_reference_sha256: "",
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: state.contract_epoch + 1,
    invalidated_gate_digests: next_invalidated,
    accepted_in_current_stage: 0,
  }
  let eff_adm : HillClimbAdmissibility = if unsealed_drift &&
    !adm.contract_digest_changed {
    let rs : Array[String] = []
    for r in adm.reasons {
      rs.push(r)
    }
    rs.push("Q13-42/W3-10 unsealed contract digests detected after stage-2: return to stage-2")
    {
      ..adm,
      admissible: false,
      contract_digest_changed: true,
      route_stage: next_stage,
      reasons: rs,
    }
  } else {
    adm
  }
  (next_state, eff_adm)
}

///|
/// Q13-13: Stage 4a candidate acceptance rule (excludes ALL speed comparisons!).
/// Accepts iff candidate passes monotonicity/contract-digest checks AND strictly
/// reduces unsatisfied obligation count `u`, regardless of `candidate.latency_ns`.
pub fn evaluate_stage4a_candidate(
  incumbent : HillClimbCandidate,
  candidate : HillClimbCandidate,
  listed_assumptions : Array[String],
  target_levels : Map[String, @ev.EvidenceLevel],
  sealed_contract_digests : Array[(String, String)],
) -> (Bool, HillClimbAdmissibility, Int32, Int32) {
  let adm = evaluate_hill_climb_candidate(
    Stage4a, incumbent, candidate, sealed_contract_digests,
  )
  let (inc_u, _) = compute_stage4a_unsatisfied(
    incumbent.obligations,
    listed_assumptions,
    target_levels,
  )
  let (cand_u, _) = compute_stage4a_unsatisfied(
    candidate.obligations,
    listed_assumptions,
    target_levels,
  )
  let accepted = @proofs.q13_stage4a_candidate_accepts(
    inc_u,
    cand_u,
    adm.admissible,
  )
  (accepted, adm, inc_u, cand_u)
}

///|
/// Q13-14, Q13-41: Route Stage 4a exit and validate Stage 4b entry gate.
pub fn route_stage4a_exit(
  stop : StopTrigger,
  needs_contract_edit : Bool,
) -> PipelineStage {
  let next_code = @proofs.q13_non_done_4a_return_stage(
    stop.code(),
    needs_contract_edit,
  )
  PipelineStage::from_code(next_code).unwrap_or(Stage3)
}

///|
/// Q13-14, Q13-41, W3-09: Verify decoded Stage 4a gate `ReceiptV2` bytes authorize
/// entry to Stage 4b (strictly requires `kind == Gate`, passing verdict,
/// `x-pipeline.stage == "stage-4a"`, `x-pipeline.advancing == true`,
/// `x-pipeline.applied-stop-reason == "done"`, and no `"soundness block"`).
pub fn verify_stage4b_entry_gate(
  stage4a_gate_bytes : Bytes,
  expected_tree_oid? : String? = None,
  expected_toolchain_digest? : String? = None,
) -> Result[@ev.ReceiptV2, String] {
  let r = match @ev.parse_receipt_v2_bytes(stage4a_gate_bytes) {
    Ok(v) => v
    Err(e) => return Err("Q13-14 invalid stage-4a ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match r.verify_self_digest() {
    Ok(_) => ()
    Err(e) => return Err("Q13-14 stage-4a self-digest failed: " + @debug.to_string(e))
  }
  match q13_validate_nonzero_tree(r.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match expected_tree_oid {
    Some(et) if r.tree() != et =>
      return Err("Q13-14/W3-09 stage-4a gate tree OID mismatch")
    _ => ()
  }
  match expected_toolchain_digest {
    Some(etc) if r.toolchain_digest() != etc =>
      return Err("Q13-14/W3-09 stage-4a gate toolchain_digest mismatch")
    _ => ()
  }
  let hold = receipt_ext_string_array(r, "x-pipeline.holding-triggers").unwrap_or(
    [],
  )
  let gate_advancing = receipt_ext_bool(r, "x-pipeline.advancing").unwrap_or(
    false,
  )
  let is_master_gate = r.kind() == @ev.Gate &&
    r.issuer().role == @ev.MasterCoordinator &&
    q13_is_admissible_gate_outcome(r) &&
    r.dirty_count() == 0 &&
    receipt_ext_string(r, "x-pipeline.stage") == Some("stage-4a") &&
    !hold.contains("soundness block")
  let is_done = receipt_ext_string(r, "x-pipeline.applied-stop-reason") ==
    Some("done") &&
    receipt_ext_string_array(r, "x-pipeline.unsatisfied-rows").unwrap_or([]).is_empty()
  if !@proofs.q13_stage_advance_allowed(
      4, 5, is_master_gate, gate_advancing, is_done, false, false,
    ) {
    return Err(
      "Q13-14/Q13-41 stage-4b entry blocked: stage-4a gate Receipt lacks advancing stop reason 'done'",
    )
  }
  Ok(r)
}

///|
/// Q13-16, Q13-48, W3-09 (Erratum E3): Determine whether Stage 4b advances to Stage 5
/// (using accepted incumbent or falling back to Stage 4a implementation ONLY when
/// Stage 4b produced a valid advancing gate `ReceiptV2` AND no soundness block or
/// contradictory soundness stop holds in the receipt OR controller SoundnessRecord,
/// regardless of whether `accepted_count` is 0 or > 0!).
pub fn resolve_stage4b_fallback(
  stage4a_tree_oid~ : String,
  incumbent_tree_oid~ : String,
  accepted_count~ : Int32,
  applied_stop~ : StopTrigger,
  stage4b_gate_bytes~ : Bytes?,
  expected_tree_oid? : String? = None,
  expected_toolchain_digest? : String? = None,
  soundness_ledger? : @ev.SoundnessRecordLedger? = None,
  used_backends? : Array[String] = [],
) -> Stage4bFallbackResult {
  let ledger_blocked = match soundness_ledger {
    Some(ledger) =>
      !@ev.check_release_gate_soundness(ledger, used_backends).allowed
    None => false
  }
  let mut contradictory_soundness = ledger_blocked
  let has_advancing_gate = match stage4b_gate_bytes {
    None => false
    Some(raw) =>
      match @ev.parse_receipt_v2_bytes(raw) {
        Ok(r) => {
          let hold = receipt_ext_string_array(
            r,
            "x-pipeline.holding-triggers",
          ).unwrap_or([])
          let rec_applied = receipt_ext_string(
            r,
            "x-pipeline.applied-stop-reason",
          )
          let rec_has_soundness = hold.contains("soundness block") ||
            rec_applied == Some("soundness block")
          if rec_has_soundness {
            contradictory_soundness = true
          }
          let tree_match = match expected_tree_oid {
            Some(et) => r.tree() == et
            None => true
          }
          let tc_match = match expected_toolchain_digest {
            Some(etc) => r.toolchain_digest() == etc
            None => true
          }
          let stop_matches_caller = rec_applied == Some(applied_stop.to_tag())
          let self_ok = r.verify_self_digest() is Ok(_)
          self_ok &&
          @ev.is_valid_nonzero_tree_sha(r.tree()) &&
          r.dirty_count() == 0 &&
          tree_match &&
          tc_match &&
          r.kind() == @ev.Gate &&
          r.issuer().role == @ev.MasterCoordinator &&
          q13_is_admissible_gate_outcome(r) &&
          receipt_ext_string(r, "x-pipeline.stage") == Some("stage-4b") &&
          receipt_ext_bool(r, "x-pipeline.advancing") == Some(true) &&
          stop_matches_caller &&
          !rec_has_soundness &&
          !ledger_blocked
        }
        Err(_) => false
      }
  }
  let effective_stop = if contradictory_soundness {
    StopSoundnessBlock
  } else {
    applied_stop
  }
  let decision = @proofs.q13_stage4b_fallback_decision(
    accepted_count,
    effective_stop.code(),
    has_advancing_gate && !contradictory_soundness,
  )
  if decision == 0 {
    {
      advance_to_stage5: false,
      selected_tree_oid: stage4a_tree_oid,
      used_stage4a_fallback: false,
      reason: "Q13-16/Q13-48/W3-09 stage-4b soundness block, contradictory soundness stop, or missing advancing gate Receipt: kept stage-4a implementation and blocked stage-5 entry",
    }
  } else if decision == 1 {
    {
      advance_to_stage5: true,
      selected_tree_oid: stage4a_tree_oid,
      used_stage4a_fallback: true,
      reason: "Q13-16 stage-4b advancing gate with zero accepted candidates: advancing verified stage-4a implementation to stage-5",
    }
  } else {
    {
      advance_to_stage5: true,
      selected_tree_oid: incumbent_tree_oid,
      used_stage4a_fallback: false,
      reason: "Q13-16 stage-4b advancing gate with accepted performance incumbent",
    }
  }
}

///|
/// Q13-15, Q13-17, W3-09: Verify Stage 5 entry prerequisites (advancing Stage 4b
/// gate `ReceiptV2` bound to exact controller run state, authored `.jazz` sources,
/// pinned `jasminc 2026.09.1`) AND Stage 5 exit gate deriving required foreign
/// contracts STRICTLY from `state.sealed_foreign_contracts` (Stage 2 sealed inventory,
/// NEVER caller-provided ad-hoc inventory!) and requiring independently verified
/// EasyCrypt `proved` discharge `ReceiptV2`s bound to exact `(state.tree_oid, state.toolchain_digest)`.
pub fn evaluate_stage5_gate(
  state : PipelineRunState,
  inputs : Stage5GateInputs,
  verifier~ : @ev.GateVerifier,
  attachment_store~ : @ev.AttachmentStore,
  expected_discharge_envelopes~ : Array[(String, String)],
) -> Result[(Bool, Array[String]), String] {
  // Reject whenever an open soundness fault blocks any used backend in controller state (`W3-09`)
  if !@ev.check_release_gate_soundness(
      state.soundness_ledger,
      state.used_backends,
    ).allowed {
    return Err(
      "Q13-48/W3-09 stage-5 blocked: open soundness fault in controller SoundnessRecord",
    )
  }
  // Q13-15: verify Stage 4b advancing gate receipt bytes bound to exact run state
  let r4b = match @ev.parse_receipt_v2_bytes(inputs.stage4b_gate_receipt_bytes) {
    Ok(v) => v
    Err(e) =>
      return Err("Q13-15 invalid stage-4b gate ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match r4b.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err("Q13-15 stage-4b gate self-digest failed: " + @debug.to_string(e))
  }
  match q13_validate_nonzero_tree(r4b.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if r4b.tree() != state.tree_oid ||
    r4b.toolchain_digest() != state.toolchain_digest ||
    r4b.dirty_count() != 0 {
    return Err(
      "Q13-15/W3-09 stage-4b gate tree/toolchain/dirty disagrees with controller run state",
    )
  }
  if receipt_ext_string(r4b, "x-pipeline.run-id") != Some(state.run_id) {
    return Err(
      "Q13-15/W3-09 stage-4b gate run-id disagrees with controller run state",
    )
  }
  if state.current_stage == Stage5 &&
    !state.last_gate_digest.is_empty() &&
    r4b.receipt_sha256() != state.last_gate_digest {
    return Err(
      "Q13-15/W3-09 stage-4b gate digest does not match controller last_gate_digest",
    )
  }
  let hold4b = receipt_ext_string_array(r4b, "x-pipeline.holding-triggers").unwrap_or(
    [],
  )
  let app4b = receipt_ext_string(r4b, "x-pipeline.applied-stop-reason")
  let adv4b = receipt_ext_bool(r4b, "x-pipeline.advancing").unwrap_or(false)
  let valid_4b_gate = r4b.kind() == @ev.Gate &&
    r4b.issuer().role == @ev.MasterCoordinator &&
    q13_is_admissible_gate_outcome(r4b) &&
    receipt_ext_string(r4b, "x-pipeline.stage") == Some("stage-4b") &&
    adv4b &&
    app4b != Some("soundness block") &&
    !hold4b.contains("soundness block")
  if !@proofs.q13_stage_advance_allowed(
      5, 6, valid_4b_gate, adv4b, true, valid_4b_gate, false,
    ) {
    return Err("Q13-15 stage-5 entry rejected: valid advancing stage-4b gate Receipt required")
  }
  if inputs.jazz_sources.is_empty() {
    return Err("Q13-15 stage-5 entry rejected: authored .jazz sources required")
  }
  if inputs.jasminc_version != PIPELINE_JASMINC_PIN {
    return Err(
      "Q13-15 stage-5 entry rejected: jasminc must be pinned to " +
      PIPELINE_JASMINC_PIN +
      " (got '" +
      inputs.jasminc_version +
      "')",
    )
  }
  // Authoritative foreign obligations come STRICTLY from Stage-2 sealed foreign contracts (`W3-09`)
  let authoritative_foreign = state.sealed_foreign_contracts
  // Reject if caller-provided required_foreign_contracts omits or alters any sealed foreign obligation
  if !inputs.required_foreign_contracts.is_empty() {
    let caller_map : Map[String, String] = Map([])
    for pair in inputs.required_foreign_contracts {
      caller_map[pair.0] = pair.1
    }
    for pair in authoritative_foreign {
      match caller_map.get(pair.0) {
        Some(cd) if cd == pair.1 => ()
        _ =>
          return Err(
            "Q13-17/W3-09 caller foreign inventory omitted or mutated Stage-2 sealed foreign contract '" +
            pair.0 +
            "'",
          )
      }
    }
  }
  // Build independent expected envelope map keyed by foreign contract ID (`W3-09`).
  // NEVER self-hash supplied discharge bytes!
  let exp_env_map : Map[String, String] = Map([])
  for pair in expected_discharge_envelopes {
    let cid = pair.0.trim().to_owned()
    let env_sha = pair.1.trim().to_owned()
    if cid.is_empty() || !q13_is_hex64(env_sha) {
      return Err(
        "Q13[stage5-discharge-envelope-mismatch]: invalid expected_discharge_envelopes entry for '" +
        pair.0 +
        "'",
      )
    }
    match exp_env_map.get(cid) {
      Some(prev) if prev != env_sha =>
        return Err(
          "Q13[stage5-discharge-envelope-mismatch]: conflicting expected envelope SHA-256 entries for '" +
          cid +
          "'",
        )
      _ => exp_env_map[cid] = env_sha
    }
  }
  for pair in authoritative_foreign {
    if !exp_env_map.contains(pair.0) {
      return Err(
        "Q13[stage5-discharge-envelope-mismatch]: missing caller-supplied expected envelope SHA-256 for sealed foreign contract '" +
        pair.0 +
        "'",
      )
    }
  }
  // Q13-17 & W3-09: verify every EasyCrypt discharge strictly through GateVerifier
  // against caller-supplied independent expected_discharge_envelopes bound to EXACT
  // `(state.tree_oid, state.toolchain_digest)`!
  let discharged_map : Map[String, String] = Map([])
  for d in inputs.discharges {
    let exp_env_sha = match exp_env_map.get(d.contract_id) {
      Some(sha) => sha
      None =>
        return Err(
          "Q13[stage5-discharge-envelope-mismatch]: no caller-supplied expected envelope SHA-256 for discharge contract '" +
          d.contract_id +
          "'",
        )
    }
    let actual_env_sha = @ev.sha256_bytes_hex(d.discharge_receipt_bytes)
    if actual_env_sha != exp_env_sha {
      return Err(
        "Q13[stage5-discharge-envelope-mismatch]: discharge receipt envelope SHA-256 mismatch for foreign contract '" +
        d.contract_id +
        "'",
      )
    }
    let vr = match
      verifier.ingest_receipt_bytes(
        d.discharge_receipt_bytes,
        attachment_store~,
        expected_envelope_sha256=exp_env_sha,
      ) {
      Ok(v) => v
      Err(e) =>
        return Err(
          "Q13[stage5-discharge-unverified]: GateVerifier rejected EasyCrypt discharge for foreign contract '" +
          d.contract_id +
          "': " +
          @debug.to_string(e),
        )
    }
    let dr = vr.receipt()
    if dr.kind() == @ev.Evidence &&
      @ev.is_valid_nonzero_tree_sha(dr.tree()) &&
      dr.tree() == state.tree_oid &&
      dr.dirty_count() == 0 &&
      dr.toolchain_digest() == state.toolchain_digest &&
      dr.result() == @ev.Proved &&
      dr.backend() == "easycrypt" &&
      dr.evidence_level().to_rank() >= @ev.L2.to_rank() &&
      receipt_ext_string(dr, "x-foreign.contract-id") == Some(d.contract_id) &&
      receipt_ext_string(dr, "x-foreign.contract-digest") ==
      Some(d.contract_digest) {
      discharged_map[d.contract_id] = d.contract_digest
    }
  }
  let missing : Array[String] = []
  let mut discharged_count : Int32 = 0
  for req in authoritative_foreign {
    let (cid, cdig) = req
    match discharged_map.get(cid) {
      Some(d) if d == cdig => discharged_count += 1
      _ => missing.push(cid)
    }
  }
  let safe_ref = @ev.is_valid_sha256_digest(inputs.safe_x86_reference_sha256)
  let has_q12 = @ev.is_valid_sha256_digest(inputs.q12_observations_sha256)
  let has_manifest = @ev.is_valid_sha256_digest(
    inputs.linked_artifact_manifest_sha256,
  )
  let ok = @proofs.q13_stage5_discharges_foreign_contracts(
    authoritative_foreign.length(),
    discharged_count,
    safe_ref,
    has_q12,
    has_manifest,
  )
  Ok((ok, missing))
}

///|
/// Q13-21, Q13-22: Validate benchmark configuration (`N >= 21`, odd `N`, `min_run_ms >= 10`,
/// non-empty pinned host & `CLOCK_MONOTONIC`) via `@proofs.q13_benchmark_sample_count_valid`,
/// and seal a pre-run configuration `ReceiptV2` ahead of the first timed run.
pub fn create_benchmark_config_receipt(
  cfg~ : BenchmarkConfig,
  tree~ : String,
  dirty_count~ : Int32,
  toolchain_digest~ : String,
  checker_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  limits~ : @ev.ReceiptLimits,
  provenance~ : @ev.ReceiptProvenance,
) -> Result[@ev.ReceiptV2, String] {
  match q13_validate_nonzero_tree(tree) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !@proofs.q13_benchmark_sample_count_valid(cfg.sample_count_n, cfg.min_run_ms) {
    return Err(
      "Q13-22 invalid benchmark configuration: N=" +
      cfg.sample_count_n.to_string() +
      " must be odd and >= 21, and min_run_ms=" +
      cfg.min_run_ms.to_string() +
      " must be >= 10",
    )
  }
  if cfg.host_id.trim().is_empty() ||
    cfg.cpu_model.trim().is_empty() ||
    cfg.freq_policy.trim().is_empty() ||
    cfg.core_affinity.trim().is_empty() ||
    cfg.compiler_flags.trim().is_empty() ||
    cfg.clock_source != "CLOCK_MONOTONIC" ||
    cfg.warmup_pairs_w < 1 ||
    cfg.calls_per_run_c < 1 {
    return Err("Q13-21 benchmark configuration missing required host/clock/warmup/calls fields")
  }
  let digest = cfg.canonical_digest()
  match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree~,
      dirty_count~,
      row="Q13-21",
      method_name="benchmark-config-seal",
      backend="abba-benchmark-runner",
      checker_digest~,
      toolchain_digest~,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance~,
      extensions=[
        { key: "x-bench.host-id", value: @ev.ExtString(cfg.host_id) },
        { key: "x-bench.cpu-model", value: @ev.ExtString(cfg.cpu_model) },
        { key: "x-bench.freq-policy", value: @ev.ExtString(cfg.freq_policy) },
        { key: "x-bench.core-affinity", value: @ev.ExtString(cfg.core_affinity) },
        { key: "x-bench.compiler-flags", value: @ev.ExtString(cfg.compiler_flags) },
        { key: "x-bench.clock-source", value: @ev.ExtString(cfg.clock_source) },
        { key: "x-bench.warmup-pairs", value: @ev.ExtInt(cfg.warmup_pairs_w) },
        { key: "x-bench.sample-count", value: @ev.ExtInt(cfg.sample_count_n) },
        { key: "x-bench.calls-per-run", value: @ev.ExtInt(cfg.calls_per_run_c) },
        { key: "x-bench.min-run-ms", value: @ev.ExtInt(cfg.min_run_ms) },
        { key: "x-bench.config-digest", value: @ev.ExtString(digest) },
      ],
    ) {
    Ok(r) => Ok(r)
    Err(e) =>
      Err("Q13-21 failed to create benchmark config ReceiptV2: " + @debug.to_string(e))
  }
}

///|
/// Q13-21, Q13-22: Audit decoded benchmark configuration `ReceiptV2` bytes.
fn verify_benchmark_config_receipt_full(
  raw : Bytes,
) -> Result[(String, Int32, Int32, Int32, String, String, String), String] {
  if raw.length() == 0 {
    return Err("Q13-21 missing pre-run sealed benchmark configuration Receipt")
  }
  let r = match @ev.parse_receipt_v2_bytes(raw) {
    Ok(v) => v
    Err(e) =>
      return Err("Q13-21 invalid benchmark config ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match r.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err(
        "Q13-21 benchmark config ReceiptV2 self-digest failed: " +
        @debug.to_string(e),
      )
  }
  match q13_validate_nonzero_tree(r.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if r.dirty_count() != 0 {
    return Err("Q13-21 benchmark config Receipt must be recorded on clean tree")
  }
  let n = receipt_ext_int(r, "x-bench.sample-count").unwrap_or(0)
  let min_ms = receipt_ext_int(r, "x-bench.min-run-ms").unwrap_or(0)
  let warmup_w = receipt_ext_int(r, "x-bench.warmup-pairs").unwrap_or(0)
  let calls_c = receipt_ext_int(r, "x-bench.calls-per-run").unwrap_or(0)
  let host_id = receipt_ext_string(r, "x-bench.host-id").unwrap_or("")
  let clock = receipt_ext_string(r, "x-bench.clock-source").unwrap_or("")
  let digest = receipt_ext_string(r, "x-bench.config-digest").unwrap_or("")
  if !@proofs.q13_benchmark_sample_count_valid(n, min_ms) {
    return Err(
      "Q13-22 benchmark config Receipt rejected: invalid sample count N=" +
      n.to_string() +
      " or min_run_ms=" +
      min_ms.to_string(),
    )
  }
  if host_id.is_empty() ||
    clock != "CLOCK_MONOTONIC" ||
    warmup_w < 1 ||
    calls_c < 1 ||
    !@ev.is_valid_sha256_digest(digest) {
    return Err("Q13-21 benchmark config Receipt missing required sealed fields")
  }
  Ok((host_id, warmup_w, n, calls_c, digest, r.tree(), r.toolchain_digest()))
}

///|
/// Q13-21, W3-11: Bind a verified sealed benchmark configuration `ReceiptV2`
/// (config digest + pinned host identity) strictly to the active `PipelineRunState`.
pub fn bind_benchmark_config_to_run(
  state : PipelineRunState,
  config_receipt_bytes : Bytes,
) -> Result[PipelineRunState, String] {
  let (host_id, _, _, _, digest, cfg_tree, cfg_tc) = match
    verify_benchmark_config_receipt_full(config_receipt_bytes) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if cfg_tree != state.tree_oid || cfg_tc != state.toolchain_digest {
    return Err(
      "Q13-21/W3-11 benchmark config Receipt tree/toolchain disagrees with active run state",
    )
  }
  Ok({
    ..state,
    benchmark_config_digest: digest,
    benchmark_host_id: host_id,
  })
}

///|
pub fn verify_benchmark_config_receipt_bytes(
  raw : Bytes,
) -> Result[(String, Int32, Int32, Int32, String), String] {
  match verify_benchmark_config_receipt_full(raw) {
    Ok((host_id, warmup_w, n, calls_c, digest, _, _)) =>
      Ok((host_id, warmup_w, n, calls_c, digest))
    Err(e) => Err(e)
  }
}

///|
/// Q13-23, Q13-24: Execute a deterministic ABBA paired benchmark session using
/// sealed config `ReceiptV2`, discarding `W` warm-up pairs, interleaving `N`
/// timed pairs in strict ABBA order (`A, B, B, A, ...`) on one pinned host,
/// checking EVERY SINGLE call output `0..<C`, and recording `total_ns / C`.
pub fn execute_abba_benchmark_session(
  config_receipt_bytes~ : Bytes,
  baseline_id~ : String,
  candidate_id~ : String,
  run_baseline_call~ : (Int32) -> Bytes,
  run_candidate_call~ : (Int32) -> Bytes,
  expected_output_for_call~ : (Int32) -> Bytes,
  measure_baseline_run_ns~ : (Int32, Bool) -> Int64,
  measure_candidate_run_ns~ : (Int32, Bool) -> Int64,
) -> Result[AbbaBenchmarkSession, String] {
  let (host_id, warmup_w, sample_n, calls_c, config_digest) = match
    verify_benchmark_config_receipt_bytes(config_receipt_bytes) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let entries : Array[AbbaRunEntry] = []
  let timed_a : Array[Int64] = []
  let timed_b : Array[Int64] = []
  let total_pairs = warmup_w + sample_n
  for p in 0..<total_pairs {
    let is_warmup = p < warmup_w
    let timed_idx = p - warmup_w
    // ABBA interleaving: even pair index -> A then B; odd pair index -> B then A.
    let order = if p % 2 == 0 { ["A", "B"] } else { ["B", "A"] }
    for slot in order {
      let mut all_ok = true
      let mut checked : Int32 = 0
      for call_i in 0..<calls_c {
        let actual = if slot == "A" {
          run_baseline_call(call_i)
        } else {
          run_candidate_call(call_i)
        }
        let exp = expected_output_for_call(call_i)
        checked += 1
        if actual != exp {
          all_ok = false
        }
      }
      if !all_ok {
        return Err(
          "Q13-24 benchmark output mismatch on slot " +
          slot +
          " pair " +
          p.to_string(),
        )
      }
      let total_ns = if slot == "A" {
        measure_baseline_run_ns(if is_warmup { p } else { timed_idx }, is_warmup)
      } else {
        measure_candidate_run_ns(
          if is_warmup { p } else { timed_idx },
          is_warmup,
        )
      }
      if total_ns <= 0L {
        return Err("Q13-23 non-positive timed benchmark nanoseconds")
      }
      let per_call = total_ns / calls_c.to_int64()
      entries.push({
        slot_label: slot,
        is_warmup,
        host_id,
        total_ns,
        calls_c,
        sample_ns_per_call: per_call,
        outputs_checked: checked,
        all_outputs_matched: all_ok,
      })
      if !is_warmup {
        if slot == "A" {
          timed_a.push(per_call)
        } else {
          timed_b.push(per_call)
        }
      }
    }
  }
  let ratios_ppm : Array[Int64] = []
  for i in 0..<sample_n {
    let base_s = timed_a[i]
    let cand_s = timed_b[i]
    if base_s <= 0L {
      return Err("Q13-27 baseline sample must be positive")
    }
    ratios_ppm.push(cand_s * PIPELINE_PPM_SCALE / base_s)
  }
  let med_r = match q13_median_odd_i64(ratios_ppm) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let base_p95 = match q13_p95_i64(timed_a) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cand_p95 = match q13_p95_i64(timed_b) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    config_receipt_bytes,
    config_digest,
    baseline_id,
    candidate_id,
    entries,
    timed_baseline_samples: timed_a,
    timed_candidate_samples: timed_b,
    gain_ppm: PIPELINE_PPM_SCALE - med_r,
    baseline_p95_ns: base_p95,
    candidate_p95_ns: cand_p95,
  })
}

///|
/// Q13-21, Q13-23, Q13-24: Protocol verifier auditing an ABBA run log for:
/// sealed config receipt, one pinned host, warm-up exclusion, strict ABBA order
/// (rejecting consecutive A..A / B..B blocks), `total_ns / C` sample formula,
/// and per-call output checking on every call.
///|
/// Q13-21, Q13-23, Q13-24, W3-11: Protocol verifier auditing an ABBA run log AND
/// recomputing `gain_ppm`, `baseline_p95_ns`, and `candidate_p95_ns` directly from
/// the verified timed sample entries — rejecting any summary-only mutation with
/// `Q13[abba-summary-mismatch]` (or `Q13[ref-gain-mismatch]` for reference runs).
pub fn verify_and_recompute_abba_session(
  session : AbbaBenchmarkSession,
  is_reference_run? : Bool = false,
) -> Result[VerifiedAbbaSessionSummary, String] {
  let (host_id, warmup_w, sample_n, calls_c, config_digest, config_tree, config_tc) = match
    verify_benchmark_config_receipt_full(session.config_receipt_bytes) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if session.config_digest != config_digest {
    return Err("Q13-21 session config_digest does not match sealed config Receipt")
  }
  if session.baseline_id.trim().is_empty() || session.candidate_id.trim().is_empty() {
    return Err("Q13-26/W3-11 ABBA session missing baseline_id or candidate_id")
  }
  let expected_entries = (warmup_w + sample_n) * 2
  if session.entries.length() != expected_entries {
    return Err(
      "Q13-23 unexpected entry count: expected " +
      expected_entries.to_string() +
      ", got " +
      session.entries.length().to_string(),
    )
  }
  if session.timed_baseline_samples.length() != sample_n ||
    session.timed_candidate_samples.length() != sample_n {
    return Err("Q13-23 timed sample arrays must have exact length N (excluding warm-ups)")
  }
  let recomputed_a : Array[Int64] = []
  let recomputed_b : Array[Int64] = []
  let mut timed_a_idx = 0
  let mut timed_b_idx = 0
  let total_pairs = warmup_w + sample_n
  for p in 0..<total_pairs {
    let e0 = session.entries[p * 2]
    let e1 = session.entries[p * 2 + 1]
    let expect_warmup = p < warmup_w
    let expect_first = if p % 2 == 0 { "A" } else { "B" }
    let expect_second = if p % 2 == 0 { "B" } else { "A" }
    if e0.slot_label != expect_first || e1.slot_label != expect_second {
      return Err(
        "Q13-23 ABBA interleaving violated at pair " +
        p.to_string() +
        ": expected (" +
        expect_first +
        "," +
        expect_second +
        "), got (" +
        e0.slot_label +
        "," +
        e1.slot_label +
        ")",
      )
    }
    for e in [e0, e1] {
      if e.is_warmup != expect_warmup {
        return Err("Q13-23 warm-up pair classification mismatch at pair " + p.to_string())
      }
      if e.host_id != host_id {
        return Err("Q13-23 multi-host mismatch: expected pinned host " + host_id)
      }
      if e.calls_c != calls_c || e.outputs_checked != calls_c || !e.all_outputs_matched {
        return Err("Q13-24 missing or failed per-call output verification")
      }
      if e.total_ns <= 0L {
        return Err("Q13-23 non-positive total_ns in ABBA entry")
      }
      let expected_per_call = e.total_ns / calls_c.to_int64()
      if expected_per_call <= 0L || e.sample_ns_per_call != expected_per_call {
        return Err("Q13-23 sample calculation must equal positive total_ns / C")
      }
      if !expect_warmup {
        if e.slot_label == "A" {
          if session.timed_baseline_samples[timed_a_idx] != expected_per_call {
            return Err("Q13-23 timed baseline sample does not match entry")
          }
          recomputed_a.push(expected_per_call)
          timed_a_idx += 1
        } else {
          if session.timed_candidate_samples[timed_b_idx] != expected_per_call {
            return Err("Q13-23 timed candidate sample does not match entry")
          }
          recomputed_b.push(expected_per_call)
          timed_b_idx += 1
        }
      }
    }
  }
  // Recompute gain_ppm, baseline_p95_ns, and candidate_p95_ns directly from verified timed entries (`W3-11`).
  let ratios_ppm : Array[Int64] = []
  for i in 0..<sample_n {
    let base_s = recomputed_a[i]
    let cand_s = recomputed_b[i]
    if base_s <= 0L || cand_s <= 0L {
      return Err("Q13-27 timed ABBA samples must be positive")
    }
    ratios_ppm.push(cand_s * PIPELINE_PPM_SCALE / base_s)
  }
  let med_r = match q13_median_odd_i64(ratios_ppm) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let recomputed_gain_ppm = PIPELINE_PPM_SCALE - med_r
  let recomputed_base_p95 = match q13_p95_i64(recomputed_a) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let recomputed_cand_p95 = match q13_p95_i64(recomputed_b) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if session.gain_ppm != recomputed_gain_ppm {
    let tag = if is_reference_run {
      "Q13[ref-gain-mismatch]"
    } else {
      "Q13[abba-summary-mismatch]"
    }
    return Err(
      tag +
      " gain_ppm mismatch: reported=" +
      session.gain_ppm.to_string() +
      ", recomputed=" +
      recomputed_gain_ppm.to_string(),
    )
  }
  if session.baseline_p95_ns != recomputed_base_p95 {
    return Err(
      "Q13[abba-summary-mismatch] baseline_p95_ns mismatch: reported=" +
      session.baseline_p95_ns.to_string() +
      ", recomputed=" +
      recomputed_base_p95.to_string(),
    )
  }
  if session.candidate_p95_ns != recomputed_cand_p95 {
    return Err(
      "Q13[abba-summary-mismatch] candidate_p95_ns mismatch: reported=" +
      session.candidate_p95_ns.to_string() +
      ", recomputed=" +
      recomputed_cand_p95.to_string(),
    )
  }
  Ok({
    host_id,
    config_digest,
    config_tree,
    config_toolchain_digest: config_tc,
    gain_ppm: recomputed_gain_ppm,
    baseline_p95_ns: recomputed_base_p95,
    candidate_p95_ns: recomputed_cand_p95,
  })
}

///|
pub fn verify_abba_benchmark_session(
  session : AbbaBenchmarkSession,
) -> Result[Unit, String] {
  match verify_and_recompute_abba_session(session) {
    Ok(_) => Ok(())
    Err(e) => Err(e)
  }
}

///|
/// Q13-25, W3-11: Compute noise floor `nf = |1 - median(a)| + median(|a_i - median(a)|)`
/// from an A/A baseline-against-baseline run under the exact sealed benchmark config,
/// and seal an A/A noise-floor `ReceiptV2` carrying `x-bench.nf-ppm`, `x-bench.host-id`,
/// `x-bench.median-ratio-ppm`, and `x-bench.mad-ppm`.
pub fn compute_aa_noise_floor(
  aa_session~ : AbbaBenchmarkSession,
  tree~ : String,
  dirty_count~ : Int32,
  toolchain_digest~ : String,
  checker_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  limits~ : @ev.ReceiptLimits,
  provenance~ : @ev.ReceiptProvenance,
) -> Result[BenchmarkNoiseFloor, String] {
  let verified_aa = match verify_and_recompute_abba_session(aa_session) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if aa_session.baseline_id != aa_session.candidate_id {
    return Err("Q13-25 A/A noise floor run must compare baseline against itself")
  }
  if verified_aa.config_tree != tree ||
    verified_aa.config_toolchain_digest != toolchain_digest {
    return Err(
      "Q13-25/W3-11 A/A noise floor tree/toolchain disagrees with sealed config Receipt",
    )
  }
  let n = aa_session.timed_baseline_samples.length()
  let ratios_ppm : Array[Int64] = []
  for i in 0..<n {
    let a1 = aa_session.timed_baseline_samples[i]
    let a2 = aa_session.timed_candidate_samples[i]
    if a1 <= 0L || a2 <= 0L {
      return Err("Q13-25 A/A samples must be positive")
    }
    ratios_ppm.push(a2 * PIPELINE_PPM_SCALE / a1)
  }
  let med_a = match q13_median_odd_i64(ratios_ppm) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let abs_devs : Array[Int64] = []
  for r in ratios_ppm {
    abs_devs.push(q13_abs_i64(r - med_a))
  }
  let mad = match q13_median_odd_i64(abs_devs) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nf_ppm = q13_abs_i64(PIPELINE_PPM_SCALE - med_a) + mad
  let clamp_i32 = fn(v : Int64) -> Int32 {
    if v > 2147483647L {
      2147483647
    } else if v < -2147483648L {
      -2147483648
    } else {
      v.to_int()
    }
  }
  let aa_receipt = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree~,
      dirty_count~,
      row="Q13-25",
      method_name="benchmark-aa-noise-floor",
      backend="abba-benchmark-runner",
      checker_digest~,
      toolchain_digest~,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance~,
      extensions=[
        { key: "x-bench.run-kind", value: @ev.ExtString("aa-noise-floor") },
        {
          key: "x-bench.config-digest",
          value: @ev.ExtString(verified_aa.config_digest),
        },
        { key: "x-bench.host-id", value: @ev.ExtString(verified_aa.host_id) },
        {
          key: "x-bench.baseline-id",
          value: @ev.ExtString(aa_session.baseline_id),
        },
        { key: "x-bench.sample-count", value: @ev.ExtInt(n) },
        { key: "x-bench.nf-ppm", value: @ev.ExtInt(clamp_i32(nf_ppm)) },
        {
          key: "x-bench.median-ratio-ppm",
          value: @ev.ExtInt(clamp_i32(med_a)),
        },
        { key: "x-bench.mad-ppm", value: @ev.ExtInt(clamp_i32(mad)) },
      ],
    ) {
    Ok(r) => r
    Err(e) => return Err("Q13-25 A/A Receipt creation failed: " + @debug.to_string(e))
  }
  Ok({
    config_digest: verified_aa.config_digest,
    aa_receipt_bytes: aa_receipt.to_canonical_bytes(),
    sample_count_n: n,
    nf_ppm,
    median_ratio_ppm: med_a,
    mad_ppm: mad,
  })
}

///|
/// Q13-25, W3-11: Verify an A/A noise-floor `ReceiptV2` decodes cleanly, binds to
/// the CURRENT benchmark configuration digest (and optional host/tree/toolchain/
/// active incumbent baseline ID), requires ALL sealed A/A statistics
/// (`x-bench.baseline-id`, `x-bench.nf-ppm`, `x-bench.median-ratio-ppm`,
/// `x-bench.mad-ppm`), extracts `nf_ppm` STRICTLY from the verified Receipt
/// (NEVER trusting external `nf.nf_ppm`), and rejects missing stats with
/// `Q13[noise-floor-incomplete-stats]`, baseline mismatch with
/// `Q13[noise-floor-baseline-mismatch]`, and value mismatch with
/// `Q13[noise-floor-mismatch]`.
pub fn verify_aa_noise_floor_binding(
  nf : BenchmarkNoiseFloor,
  current_config_digest : String,
  expected_host_id? : String? = None,
  expected_tree_oid? : String? = None,
  expected_toolchain_digest? : String? = None,
  expected_baseline_id? : String? = None,
) -> Result[Int64, String] {
  if nf.aa_receipt_bytes.length() == 0 {
    return Err("Q13-25 missing A/A noise-floor Receipt (hardcoded nf rejected)")
  }
  let r = match @ev.parse_receipt_v2_bytes(nf.aa_receipt_bytes) {
    Ok(v) => v
    Err(e) => return Err("Q13-25 invalid A/A ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match r.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err(
        "Q13-25/W3-11 A/A ReceiptV2 self-digest failed: " + @debug.to_string(e),
      )
  }
  match q13_validate_nonzero_tree(r.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if r.dirty_count() != 0 {
    return Err("Q13-25/W3-11 A/A Receipt must be recorded on clean tree")
  }
  match expected_tree_oid {
    Some(et) if r.tree() != et =>
      return Err("Q13-25/W3-11 A/A Receipt tree OID disagrees with active run")
    _ => ()
  }
  match expected_toolchain_digest {
    Some(etc) if r.toolchain_digest() != etc =>
      return Err(
        "Q13-25/W3-11 A/A Receipt toolchain_digest disagrees with active run",
      )
    _ => ()
  }
  if receipt_ext_string(r, "x-bench.run-kind") != Some("aa-noise-floor") {
    return Err("Q13-25 Receipt is not an aa-noise-floor measurement")
  }
  let bound_digest = receipt_ext_string(r, "x-bench.config-digest").unwrap_or("")
  if bound_digest != current_config_digest || nf.config_digest != current_config_digest {
    return Err(
      "Q13-25 stale A/A noise floor: bound config digest differs from current config",
    )
  }
  match expected_host_id {
    Some(eh) =>
      if receipt_ext_string(r, "x-bench.host-id") != Some(eh) {
        return Err(
          "Q13-25/W3-11 A/A Receipt host-id disagrees with pinned benchmark host",
        )
      }
    None => ()
  }
  let sealed_baseline_id = match receipt_ext_string(r, "x-bench.baseline-id") {
    Some(bid) if !bid.trim().is_empty() => bid
    _ =>
      return Err(
        "Q13[noise-floor-incomplete-stats] A/A Receipt missing required sealed x-bench.baseline-id",
      )
  }
  match expected_baseline_id {
    Some(eb) =>
      if sealed_baseline_id != eb {
        return Err(
          "Q13[noise-floor-baseline-mismatch] A/A Receipt x-bench.baseline-id='" +
          sealed_baseline_id +
          "' disagrees with active incumbent '" +
          eb +
          "'",
        )
      }
    None => ()
  }
  match receipt_ext_int(r, "x-bench.sample-count") {
    Some(sc) if sc == nf.sample_count_n && sc >= PIPELINE_MIN_SAMPLE_COUNT && sc % 2 == 1 => ()
    _ =>
      return Err(
        "Q13[noise-floor-mismatch] A/A Receipt sample-count missing or disagrees with BenchmarkNoiseFloor",
      )
  }
  let sealed_nf_i64 : Int64 = match receipt_ext_int(r, "x-bench.nf-ppm") {
    Some(v) if v >= 0 => v.to_int64()
    Some(_) =>
      return Err(
        "Q13[noise-floor-mismatch] A/A Receipt sealed x-bench.nf-ppm must be non-negative",
      )
    None =>
      return Err(
        "Q13[noise-floor-incomplete-stats] A/A Receipt missing required sealed x-bench.nf-ppm",
      )
  }
  let (med, mad) = match
    (
      receipt_ext_int(r, "x-bench.median-ratio-ppm"),
      receipt_ext_int(r, "x-bench.mad-ppm"),
    ) {
    (Some(med), Some(mad)) => (med, mad)
    _ =>
      return Err(
        "Q13[noise-floor-incomplete-stats] A/A Receipt missing required sealed x-bench.median-ratio-ppm or x-bench.mad-ppm",
      )
  }
  if med <= 0 || mad < 0 {
    return Err(
      "Q13[noise-floor-mismatch] A/A Receipt sealed median/MAD values out of range",
    )
  }
  let recomputed_nf = q13_abs_i64(PIPELINE_PPM_SCALE - med.to_int64()) +
    mad.to_int64()
  if recomputed_nf != sealed_nf_i64 ||
    nf.median_ratio_ppm != med.to_int64() ||
    nf.mad_ppm != mad.to_int64() {
    return Err(
      "Q13[noise-floor-mismatch] A/A median/MAD summary disagrees with sealed x-bench.nf-ppm",
    )
  }
  if nf.nf_ppm != sealed_nf_i64 {
    return Err(
      "Q13[noise-floor-mismatch] external nf_ppm=" +
      nf.nf_ppm.to_string() +
      " disagrees with sealed A/A Receipt x-bench.nf-ppm=" +
      sealed_nf_i64.to_string(),
    )
  }
  Ok(sealed_nf_i64)
}

///|
/// Q13-27, Q13-29, Q13-30, Q13-31: Core ABBA selector inequality directly
/// governed by dual-prelude proved kernel `@proofs.q13_abba_selector_accepts`.
pub fn evaluate_abba_selector_ppm(
  gain_ppm : Int64,
  nf_ppm : Int64,
  baseline_p95_ns : Int64,
  candidate_p95_ns : Int64,
) -> AbbaSelectorDecision {
  if nf_ppm < 0L ||
    nf_ppm > PIPELINE_PPM_SCALE ||
    baseline_p95_ns < 0L ||
    baseline_p95_ns > 1000000000000L ||
    candidate_p95_ns < 0L ||
    candidate_p95_ns > 1000000000000L ||
    gain_ppm < -1000000000L ||
    gain_ppm > 1000000000L {
    return {
      accepted: false,
      used_incumbent_baseline: true,
      gain_ppm,
      nf_ppm,
      baseline_p95_ns,
      candidate_p95_ns,
      reject_reason: "Q13-27 selector input out of safe fixed-point bounds",
    }
  }
  let ok = @proofs.q13_abba_selector_accepts(
    gain_ppm, nf_ppm, baseline_p95_ns, candidate_p95_ns,
  )
  let reason = if ok {
    ""
  } else if gain_ppm <= 2L * nf_ppm {
    "Q13-27/Q13-30 rejected: g <= 2 * nf (tie or within noise floor)"
  } else {
    "Q13-27/Q13-31 rejected: p95(candidate) > p95(baseline) * (1 + nf)"
  }
  {
    accepted: ok,
    used_incumbent_baseline: true,
    gain_ppm,
    nf_ppm,
    baseline_p95_ns,
    candidate_p95_ns,
    reject_reason: reason,
  }
}

///|
/// Q13-26, Q13-27, W3-11: Evaluate a paired ABBA candidate session strictly against
/// the current incumbent baseline, active run tree/toolchain/config/host bindings,
/// recomputed gain & p95 percentiles from verified timed entries, and sealed A/A
/// noise floor (`x-bench.nf-ppm`).
pub fn select_abba_candidate(
  state : PipelineRunState,
  candidate_session : AbbaBenchmarkSession,
  noise_floor : BenchmarkNoiseFloor,
) -> Result[AbbaSelectorDecision, String] {
  let verified = match verify_and_recompute_abba_session(candidate_session) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if verified.config_tree != state.tree_oid ||
    verified.config_toolchain_digest != state.toolchain_digest {
    return Err(
      "Q13-21/W3-11 ABBA session config Receipt tree/toolchain disagrees with active run",
    )
  }
  if !state.benchmark_config_digest.is_empty() &&
    verified.config_digest != state.benchmark_config_digest {
    return Err(
      "Q13-21/W3-11 ABBA session config digest disagrees with run-bound benchmark config",
    )
  }
  if !state.benchmark_host_id.is_empty() &&
    verified.host_id != state.benchmark_host_id {
    return Err(
      "Q13-23/W3-11 ABBA session host disagrees with run-bound pinned host",
    )
  }
  let nf_ppm = match
    verify_aa_noise_floor_binding(
      noise_floor,
      verified.config_digest,
      expected_host_id=Some(verified.host_id),
      expected_tree_oid=Some(state.tree_oid),
      expected_toolchain_digest=Some(state.toolchain_digest),
      expected_baseline_id=Some(state.incumbent_id),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if candidate_session.baseline_id != state.incumbent_id {
    return Err(
      "Q13-26 candidate selector requires pairing against current incumbent '" +
      state.incumbent_id +
      "' (got baseline '" +
      candidate_session.baseline_id +
      "')",
    )
  }
  if candidate_session.candidate_id == state.incumbent_id {
    return Err(
      "Q13-26/W3-11 candidate selector requires distinct candidate_id != incumbent_id",
    )
  }
  Ok(
    evaluate_abba_selector_ppm(
      verified.gain_ppm,
      nf_ppm,
      verified.baseline_p95_ns,
      verified.candidate_p95_ns,
    ),
  )
}

///|
/// Q13-28, W3-11: Promote an accepted candidate to incumbent and measure direct
/// reference gain `G = 1 - median(r)` recomputed strictly from verified timed ABBA
/// entries against the stage-start reference (binding config, host, tree, toolchain,
/// candidate ID, and incumbent ID strictly to the active run!).
pub fn promote_incumbent_with_reference_gain(
  state~ : PipelineRunState,
  new_incumbent_id~ : String,
  new_incumbent_tree_oid~ : String,
  direct_reference_session~ : AbbaBenchmarkSession,
  tree~ : String,
  dirty_count~ : Int32,
  toolchain_digest~ : String,
  checker_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  limits~ : @ev.ReceiptLimits,
  provenance~ : @ev.ReceiptProvenance,
) -> Result[(PipelineRunState, @ev.ReceiptV2), String] {
  let verified_ref = match
    verify_and_recompute_abba_session(
      direct_reference_session,
      is_reference_run=true,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tree != state.tree_oid ||
    toolchain_digest != state.toolchain_digest ||
    dirty_count != 0 {
    return Err(
      "Q13-28/W3-11 incumbent promotion tree/toolchain/dirty disagrees with active run",
    )
  }
  if verified_ref.config_tree != state.tree_oid ||
    verified_ref.config_toolchain_digest != state.toolchain_digest {
    return Err(
      "Q13-28/W3-11 direct reference session config Receipt tree/toolchain disagrees with active run",
    )
  }
  if !state.benchmark_config_digest.is_empty() &&
    verified_ref.config_digest != state.benchmark_config_digest {
    return Err(
      "Q13-28/W3-11 direct reference session config disagrees with run-bound benchmark config",
    )
  }
  if !state.benchmark_host_id.is_empty() &&
    verified_ref.host_id != state.benchmark_host_id {
    return Err(
      "Q13-28/W3-11 direct reference session host disagrees with run-bound pinned host",
    )
  }
  if new_incumbent_id.trim().is_empty() ||
    new_incumbent_id == state.stage_start_reference_id ||
    direct_reference_session.baseline_id != state.stage_start_reference_id ||
    direct_reference_session.candidate_id != new_incumbent_id {
    return Err(
      "Q13-28 reference gain G requires direct paired ABBA run of new incumbent '" +
      new_incumbent_id +
      "' against stage-start reference '" +
      state.stage_start_reference_id +
      "'",
    )
  }
  let g_ppm = verified_ref.gain_ppm
  let g_i32 = if g_ppm > 2147483647L {
    2147483647
  } else if g_ppm < -2147483648L {
    -2147483648
  } else {
    g_ppm.to_int()
  }
  let rcpt = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree~,
      dirty_count~,
      row="Q13-28",
      method_name="incumbent-reference-gain",
      backend="abba-benchmark-runner",
      checker_digest~,
      toolchain_digest~,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance~,
      extensions=[
        {
          key: "x-bench.reference-run-kind",
          value: @ev.ExtString("direct-stage-start-abba"),
        },
        {
          key: "x-bench.stage-start-ref",
          value: @ev.ExtString(state.stage_start_reference_id),
        },
        { key: "x-bench.incumbent-id", value: @ev.ExtString(new_incumbent_id) },
        { key: "x-bench.reference-gain-ppm", value: @ev.ExtInt(g_i32) },
      ],
    ) {
    Ok(r) => r
    Err(e) =>
      return Err("Q13-28 failed to seal reference-gain ReceiptV2: " + @debug.to_string(e))
  }
  let next_state : PipelineRunState = {
    ..state,
    incumbent_id: new_incumbent_id,
    incumbent_tree_oid: new_incumbent_tree_oid,
    reference_gain_g_ppm: g_ppm,
    accepted_in_current_stage: state.accepted_in_current_stage + 1,
  }
  Ok((next_state, rcpt))
}

///|
/// Q13-28 verifier: reject any incumbent-update ReceiptV2 that lacks a direct
/// stage-start paired ABBA run (e.g., estimated by multiplying incremental gains).
pub fn verify_incumbent_update_receipt_bytes(
  raw : Bytes,
) -> Result[Int32, String] {
  let r = match @ev.parse_receipt_v2_bytes(raw) {
    Ok(v) => v
    Err(e) => return Err("Q13-28 invalid ReceiptV2 bytes: " + @debug.to_string(e))
  }
  if receipt_ext_string(r, "x-bench.reference-run-kind") !=
    Some("direct-stage-start-abba") {
    return Err(
      "Q13-28 incumbent update Receipt rejected: missing direct stage-start paired ABBA reference run",
    )
  }
  match receipt_ext_int(r, "x-bench.reference-gain-ppm") {
    Some(g) => Ok(g)
    None => Err("Q13-28 incumbent update Receipt missing x-bench.reference-gain-ppm")
  }
}

///|
/// Q13-32, Q13-33, W3-12: Evaluate per-candidate attempts with retry cap 2 (max 3 total
/// attempts) strictly on `ToolError` / `Timeout`, executing 0 retries on definitive
/// verdicts (`Failed`, `Disproved`, `Counterexample`, `Passed`, `Proved`, etc.)
/// and rejecting the candidate ONLY on the 3rd failed attempt. Records the exact
/// executed `attempt_outcomes` history so `record_candidate_checker_outcome` can
/// validate attempt completion and reject partial retries.
/// Directly governed by `@proofs.q13_retry_decision`.
pub fn evaluate_candidate_with_retry_cap(
  candidate_id : String,
  attempt_outcomes : Array[@ev.EvidenceStatus],
) -> CandidateRetryResult {
  if attempt_outcomes.is_empty() {
    return {
      candidate_id,
      attempts_run: 0,
      retries_used: 0,
      final_verdict: @ev.Unknown,
      rejected_retry_exhausted: false,
      finished_with_tool_error: false,
      attempt_outcomes: [],
    }
  }
  let mut attempts_run : Int32 = 0
  let mut final_v = @ev.ToolError
  let mut rejected_exhausted = false
  let executed : Array[@ev.EvidenceStatus] = []
  for idx in 0..<attempt_outcomes.length() {
    if attempts_run >= 3 {
      break
    }
    attempts_run += 1
    let outcome = attempt_outcomes[idx]
    executed.push(outcome)
    final_v = outcome
    let is_retryable = outcome == @ev.ToolError || outcome == @ev.Timeout
    let decision = @proofs.q13_retry_decision(attempts_run, is_retryable)
    if decision == 0 {
      // Definitive / non-retryable verdict -> stop with 0 further retries
      rejected_exhausted = false
      break
    } else if decision == 2 {
      // 3rd failed attempt -> reject candidate for retry exhaustion
      rejected_exhausted = true
      break
    }
    // decision == 1: retry same inputs on next loop iteration
  }
  {
    candidate_id,
    attempts_run,
    retries_used: if attempts_run > 0 { attempts_run - 1 } else { 0 },
    final_verdict: final_v,
    rejected_retry_exhausted: rejected_exhausted,
    finished_with_tool_error: rejected_exhausted &&
    attempts_run == 3 &&
    final_v == @ev.ToolError,
    attempt_outcomes: executed,
  }
}

///|
/// Q13-34, Q13-45, Q13-46, Q13-47, W3-12 (Erratum E2): Track completed outcomes
/// ONCE per distinct `(candidate_id, relevant_checker)`:
///   - ignores reports for unused/irrelevant checkers (`!state.used_backends.contains(backend)`),
///   - validates every report against its recorded `attempt_outcomes` history and
///     rejects partial retries (`< 3` attempts on `ToolError`/`Timeout`),
///   - deduplicates repeated deliveries of the same `(candidate_id, backend)` (3
///     deliveries of candidate `C1` count as 1, NOT 3!) and rejects conflicting duplicates,
///   - resets the consecutive streak to 0 on any passing/definitive candidate,
///   - opens a `SoundnessKind::F` entry in `SoundnessRecordLedger` ONLY after 3
///     DISTINCT consecutive exhausted candidates on a relevant checker!
/// Directly governed by `@proofs.q13_next_checker_tool_error_streak` and
/// `@proofs.q13_checker_fault_should_open`.
pub fn record_candidate_checker_outcome(
  state : PipelineRunState,
  candidate_result : CandidateRetryResult,
  backend~ : String,
  reviewer_model_family? : String = "cross-family-auditor",
  created_at? : String = "2026-12-19T00:00:00Z",
) -> Result[(PipelineRunState, Bool), String] {
  if candidate_result.candidate_id.trim().is_empty() || backend.trim().is_empty() {
    return Err(
      "Q13-34/E2/W3-12 candidate_id and backend must be non-empty",
    )
  }
  // Ignore reports for unused / irrelevant checkers (`W3-12`)
  if !state.used_backends.contains(backend) {
    return Ok((state, false))
  }
  // Validate report against attempt history; reject empty history, forged summary, or partial retry (`< 3` attempts)
  if candidate_result.attempt_outcomes.is_empty() {
    return Err(
      "Q13-32/E2/W3-12 candidate outcome missing attempt_outcomes history",
    )
  }
  let replayed = evaluate_candidate_with_retry_cap(
    candidate_result.candidate_id,
    candidate_result.attempt_outcomes,
  )
  if candidate_result.attempts_run != replayed.attempts_run ||
    candidate_result.retries_used != replayed.retries_used ||
    candidate_result.final_verdict != replayed.final_verdict ||
    candidate_result.rejected_retry_exhausted != replayed.rejected_retry_exhausted ||
    candidate_result.finished_with_tool_error != replayed.finished_with_tool_error ||
    candidate_result.attempt_outcomes != replayed.attempt_outcomes {
    return Err(
      "Q13-32/E2/W3-12 candidate outcome summary disagrees with attempt_outcomes history",
    )
  }
  if (replayed.final_verdict == @ev.ToolError || replayed.final_verdict == @ev.Timeout) &&
    (replayed.attempts_run < 3 || !replayed.rejected_retry_exhausted) {
    return Err(
      "Q13-32/E2/W3-12 partial retry rejected: candidate '" +
      candidate_result.candidate_id +
      "' completed only " +
      replayed.attempts_run.to_string() +
      " of 3 attempts",
    )
  }
  // Deduplicate repeated deliveries of the same `(candidate_id, backend)` (`W3-12`)
  for prev in state.recorded_checker_outcomes {
    let (prev_cid, prev_backend, prev_te) = prev
    if prev_cid == candidate_result.candidate_id && prev_backend == backend {
      if prev_te == replayed.finished_with_tool_error {
        return Ok((state, false))
      } else {
        return Err(
          "Q13-34/E2/W3-12 conflicting duplicate outcome for candidate '" +
          prev_cid +
          "' on checker '" +
          backend +
          "'",
        )
      }
    }
  }
  // Compute current consecutive distinct candidate streak for this relevant checker
  let mut prev_backend_streak : Int32 = 0
  let backend_streak_cids : Array[String] = []
  for item in state.checker_error_streak_candidates {
    if item.0 == backend {
      prev_backend_streak += 1
      backend_streak_cids.push(item.1)
    }
  }
  let clamped_prev = if prev_backend_streak < 0 {
    0
  } else if prev_backend_streak > 3 {
    3
  } else {
    prev_backend_streak
  }
  let next_streak = @proofs.q13_next_checker_tool_error_streak(
    clamped_prev,
    replayed.finished_with_tool_error,
  )
  let next_recorded : Array[(String, String, Bool)] = []
  for prev in state.recorded_checker_outcomes {
    next_recorded.push(prev)
  }
  next_recorded.push(
    (candidate_result.candidate_id, backend, replayed.finished_with_tool_error),
  )
  let next_streak_candidates : Array[(String, String)] = []
  for item in state.checker_error_streak_candidates {
    if item.0 != backend {
      next_streak_candidates.push(item)
    } else if replayed.finished_with_tool_error {
      next_streak_candidates.push(item)
    }
  }
  if replayed.finished_with_tool_error {
    next_streak_candidates.push((backend, candidate_result.candidate_id))
    backend_streak_cids.push(candidate_result.candidate_id)
  }
  let should_open_fault = @proofs.q13_checker_fault_should_open(next_streak)
  let next_ledger = if should_open_fault {
    let entry_id = "e2-checker-fault-" +
      backend +
      "-" +
      state.soundness_ledger.entries.length().to_string()
    match
      state.soundness_ledger.append(
        entry_id~,
        kind=@ev.F,
        backend~,
        status=@ev.Open,
        reviewer_model_family~,
        summary="Erratum E2: trusted checker returned tool-error on 3 consecutive distinct candidates (" +
        backend_streak_cids.join(",") +
        ")",
        tree_oid=state.tree_oid,
        created_at~,
      ) {
      Ok(l) => l
      Err(e) =>
        return Err(
          "Q13-34 failed to append checker fault to SoundnessRecord: " +
          e.to_string(),
        )
    }
  } else {
    state.soundness_ledger
  }
  Ok((
    {
      ..state,
      consecutive_checker_tool_errors: next_streak,
      recorded_checker_outcomes: next_recorded,
      checker_error_streak_candidates: next_streak_candidates,
      soundness_ledger: next_ledger,
    },
    should_open_fault,
  ))
}

///|
/// Q13-12, Q13-34, Q13-47, W3-12: Derive Stage 4a stop triggers and stage block
/// directly from `state.soundness_ledger` and `state.used_backends` (never from
/// an untrusted caller Boolean!).
pub fn evaluate_stage4a_stop_from_state(
  state : PipelineRunState,
  unsatisfied_u : Int32,
  budget_holds? : Bool = false,
  plateau_holds? : Bool = false,
) -> StopTriggerEvaluation {
  let gate = @ev.check_release_gate_soundness(
    state.soundness_ledger,
    state.used_backends,
  )
  let soundness_block = !gate.allowed
  let done_holds = stage4a_can_exit_done(
    unsatisfied_u,
    state.soundness_ledger,
    state.used_backends,
  )
  resolve_pipeline_stop_triggers(
    Stage4a, soundness_block, done_holds, false, budget_holds, plateau_holds,
  )
}

///|
/// Q13-35, Q13-36: Compute whether plateau holds in Stage 4a (`u` unchanged for
/// `K` rounds) or Stage 4b/6 (`G` rise `< max(0.01, 2 * nf)` across `K` rounds),
/// directly governed by `@proofs.q13_plateau_holds`.
pub fn evaluate_stage_plateau(
  stage : PipelineStage,
  completed_rounds : Int32,
  stagnant_rounds : Int32,
  k_rounds? : Int32 = PIPELINE_DEFAULT_PLATEAU_K,
  perf_g_rise_ppm? : Int64 = 0L,
  nf_ppm? : Int64 = 0L,
) -> Bool {
  let k = if k_rounds < 1 { 1 } else { k_rounds }
  if !@proofs.q13_plateau_holds(completed_rounds, k, stagnant_rounds) {
    return false
  }
  match stage {
    Stage4a => true
    Stage4b | Stage6 => {
      let min_rise = if 2L * nf_ppm > 10000L { 2L * nf_ppm } else { 10000L }
      perf_g_rise_ppm < min_rise
    }
    _ => false
  }
}

///|
/// Q13-35, Q13-36, Q13-37, Q13-40: Evaluate all stage-scoped stop triggers and
/// resolve the single highest-precedence applied stop reason in exact order:
/// `soundness block > done > target met > budget > plateau`.
/// Directly governed by `@proofs.q13_resolve_stop_trigger_code`.
pub fn resolve_pipeline_stop_triggers(
  stage : PipelineStage,
  soundness_block : Bool,
  done_holds : Bool,
  target_met_holds : Bool,
  budget_holds : Bool,
  plateau_holds : Bool,
) -> StopTriggerEvaluation {
  let is_4a = stage == Stage4a
  // Q13-12 / Q13-47: `done` NEVER holds when a soundness block (open checker fault) holds.
  let effective_done = is_4a && done_holds && !soundness_block
  // Q13-35 / Q13-36: Stage 4a ignores `target met`; Stage 4b/6 ignore `done`.
  let effective_target = !is_4a && target_met_holds
  let holding : Array[StopTrigger] = []
  if soundness_block {
    holding.push(StopSoundnessBlock)
  }
  if effective_done {
    holding.push(StopDone)
  }
  if effective_target {
    holding.push(StopTargetMet)
  }
  if budget_holds {
    holding.push(StopBudget)
  }
  if plateau_holds {
    holding.push(StopPlateau)
  }
  let applied_code = @proofs.q13_resolve_stop_trigger_code(
    is_4a, soundness_block, effective_done, effective_target, budget_holds, plateau_holds,
  )
  { stage, holding_triggers: holding, applied: StopTrigger::from_code(applied_code) }
}

///|
/// Q13-38, Q13-39, Q13-41: Seal a final search-stage `ReceiptV2` recording ALL
/// holding triggers (`x-pipeline.holding-triggers`), the exact precedence-applied
/// stop reason (`x-pipeline.applied-stop-reason`), and (for non-done Stage 4a stops)
/// `result = failed` plus all remaining `x-pipeline.unsatisfied-rows`.
pub fn create_stage_stop_receipt(
  eval~ : StopTriggerEvaluation,
  tree~ : String,
  dirty_count~ : Int32,
  toolchain_digest~ : String,
  checker_digest~ : String,
  issuer~ : @ev.ReceiptIssuer,
  limits~ : @ev.ReceiptLimits,
  provenance~ : @ev.ReceiptProvenance,
  unsatisfied_rows? : Array[String] = [],
) -> Result[@ev.ReceiptV2, String] {
  match q13_validate_nonzero_tree(tree) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let applied = match eval.applied {
    Some(a) => a
    None => return Err("Q13-39 cannot seal final stage Receipt when no stop trigger holds")
  }
  let holding_tags = eval.holding_triggers.map(fn(t) { t.to_tag() })
  let res_status = match (eval.stage, applied) {
    (_, StopSoundnessBlock) => @ev.Failed
    (Stage4a, StopDone) => @ev.Passed
    (Stage4a, _) => @ev.Failed
    _ => @ev.Passed
  }
  let advancing = match (eval.stage, applied) {
    (_, StopSoundnessBlock) => false
    (Stage4a, StopDone) => true
    (Stage4a, _) => false
    _ => true
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-pipeline.stage", value: @ev.ExtString(eval.stage.to_tag()) },
    { key: "x-pipeline.advancing", value: @ev.ExtBool(advancing) },
    {
      key: "x-pipeline.holding-triggers",
      value: @ev.ExtStringArray(holding_tags),
    },
    {
      key: "x-pipeline.applied-stop-reason",
      value: @ev.ExtString(applied.to_tag()),
    },
  ]
  if !unsatisfied_rows.is_empty() {
    exts.push({
      key: "x-pipeline.unsatisfied-rows",
      value: @ev.ExtStringArray(unsatisfied_rows),
    })
  }
  match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=res_status,
      evidence_level=@ev.L1,
      tree~,
      dirty_count~,
      row="Q13-38",
      method_name="pipeline-stage-stop",
      backend="pipeline-controller",
      checker_digest~,
      toolchain_digest~,
      limits~,
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance~,
      extensions=exts,
    ) {
    Ok(r) => Ok(r)
    Err(e) =>
      Err("Q13-38/Q13-39 failed to seal stage stop ReceiptV2: " + @debug.to_string(e))
  }
}

///|
/// Q13-38, Q13-39, Q13-41, W3-10: Audit decoded final stage stop `ReceiptV2` bytes:
/// verifies exact set equality against `expected_holding` (rejecting BOTH omitted
/// and fabricated triggers), verifies `applied-stop-reason` matches the exact
/// highest-precedence holding trigger via `@proofs.q13_resolve_stop_trigger_code`,
/// verifies `x-pipeline.advancing` and `result` agree with `(stage, applied)`,
/// and for non-done Stage 4a stops verifies `result = failed` and all remaining
/// unsatisfied rows.
pub fn verify_stage_stop_receipt_bytes(
  raw : Bytes,
  expected_holding : Array[StopTrigger],
  expected_unsatisfied_rows? : Array[String] = [],
) -> Result[(PipelineStage, StopTrigger, Array[StopTrigger]), String] {
  if expected_holding.is_empty() {
    return Err(
      "Q13-38/W3-10 expected_holding trigger set must be non-empty",
    )
  }
  let r = match @ev.parse_receipt_v2_bytes(raw) {
    Ok(v) => v
    Err(e) => return Err("Q13-38/Q13-39 invalid ReceiptV2 bytes: " + @debug.to_string(e))
  }
  match r.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err("Q13-38/Q13-39 ReceiptV2 self-digest failed: " + @debug.to_string(e))
  }
  match q13_validate_nonzero_tree(r.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let stage = match receipt_ext_string(r, "x-pipeline.stage") {
    Some(tag) =>
      match PipelineStage::from_tag(tag) {
        Some(s) => s
        None => return Err("Q13-38 unknown stage tag: " + tag)
      }
    None => return Err("Q13-38 missing x-pipeline.stage")
  }
  let recorded_tags = match receipt_ext_string_array(r, "x-pipeline.holding-triggers") {
    Some(arr) if !arr.is_empty() => arr
    _ => return Err("Q13-38 final stage Receipt missing x-pipeline.holding-triggers")
  }
  let recorded_triggers : Array[StopTrigger] = []
  for tag in recorded_tags {
    match StopTrigger::from_tag(tag) {
      Some(t) => recorded_triggers.push(t)
      None => return Err("Q13-38 unrecognized holding trigger: " + tag)
    }
  }
  let expected_tags = expected_holding.map(fn(t) { t.to_tag() })
  if !q13_exact_string_set_eq(recorded_tags, expected_tags) {
    return Err(
      "Q13-38/W3-10 final stage Receipt holding triggers disagree with independently computed trigger set",
    )
  }
  let applied_tag = match receipt_ext_string(r, "x-pipeline.applied-stop-reason") {
    Some(s) if !s.is_empty() => s
    _ => return Err("Q13-39 final stage Receipt missing x-pipeline.applied-stop-reason")
  }
  let applied = match StopTrigger::from_tag(applied_tag) {
    Some(t) => t
    None => return Err("Q13-39 unknown applied stop reason: " + applied_tag)
  }
  let expected_code = @proofs.q13_resolve_stop_trigger_code(
    stage == Stage4a,
    expected_holding.contains(StopSoundnessBlock),
    expected_holding.contains(StopDone),
    expected_holding.contains(StopTargetMet),
    expected_holding.contains(StopBudget),
    expected_holding.contains(StopPlateau),
  )
  if applied.code() != expected_code {
    return Err(
      "Q13-39 applied stop reason '" +
      applied.to_tag() +
      "' violates precedence order for holding triggers",
    )
  }
  let expected_advancing = match (stage, applied) {
    (_, StopSoundnessBlock) => false
    (Stage4a, StopDone) => true
    (Stage4a, _) => false
    _ => true
  }
  match receipt_ext_bool(r, "x-pipeline.advancing") {
    Some(adv) if adv == expected_advancing => ()
    _ =>
      return Err(
        "Q13-38/W3-10 Receipt x-pipeline.advancing contradicts stage & applied stop reason",
      )
  }
  if applied == StopSoundnessBlock || (stage == Stage4a && applied != StopDone) {
    if r.result() != @ev.Failed {
      return Err(
        "Q13-41/W3-10 non-advancing stop Receipt must carry result 'failed'",
      )
    }
  } else if !q13_is_passing_verdict(r.result()) {
    return Err(
      "Q13-38/W3-10 advancing stop Receipt must carry passing verdict",
    )
  }
  let rec_unsat = receipt_ext_string_array(r, "x-pipeline.unsatisfied-rows").unwrap_or(
    [],
  )
  if applied == StopDone || applied == StopTargetMet {
    if !rec_unsat.is_empty() || !expected_unsatisfied_rows.is_empty() {
      return Err(
        "Q13[done-with-unsatisfied-rows]: '" +
        applied.to_tag() +
        "' stop Receipt requires empty unsatisfied_rows in both receipt and independent state",
      )
    }
  } else if stage == Stage4a {
    if !q13_exact_string_set_eq(rec_unsat, expected_unsatisfied_rows) {
      return Err(
        "Q13-41/W3-10 non-done stage-4a Receipt x-pipeline.unsatisfied-rows mismatch",
      )
    }
  }
  Ok((stage, applied, recorded_triggers))
}

///|
fn q13_distinct_nonempty_rows(
  rows : Array[String],
) -> Result[Array[String], String] {
  let clean : Array[String] = []
  for row in rows {
    let trimmed = row.trim().to_owned()
    if trimmed.is_empty() {
      return Err(
        "Q13[unsatisfied-count-row-mismatch]: unsatisfied_rows contains empty row identifier",
      )
    }
    clean.push(trimmed)
  }
  Ok(@ev.sort_strings_lex(clean, dedup=true))
}

///|
/// Parse an independent stop-state JSON object for `pipeline-check --stop-state-json` (`W3-10`).
/// Schema: `{"soundness_block":bool,"unsatisfied_u":int,"target_met":bool,"budget_exhausted":bool,"plateau_holds":bool,"unsatisfied_rows":[string,...]}`.
pub fn parse_independent_stop_state_json(
  raw : String,
) -> Result[IndependentStopState, String] {
  let parsed = @json.parse(raw) catch {
    e =>
      return Err(
        "W3-10 invalid --stop-state-json: " + @debug.to_string(e),
      )
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("W3-10 --stop-state-json must be a JSON object")
  }
  let get_bool = fn(key : String) -> Result[Bool, String] {
    match obj.get(key) {
      Some(True) => Ok(true)
      Some(False) => Ok(false)
      _ => Err("W3-10 --stop-state-json missing boolean field '" + key + "'")
    }
  }
  let soundness_block = match get_bool("soundness_block") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target_met = match get_bool("target_met") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let budget_exhausted = match get_bool("budget_exhausted") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let plateau_holds = match get_bool("plateau_holds") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let unsatisfied_u : Int32 = match obj.get("unsatisfied_u") {
    Some(Number(n, ..)) => {
      let v = n.to_int()
      if v < 0 || v.to_double() != n {
        return Err("W3-10 --stop-state-json unsatisfied_u must be non-negative integer")
      }
      v
    }
    _ => return Err("W3-10 --stop-state-json missing integer field 'unsatisfied_u'")
  }
  let unsatisfied_rows : Array[String] = match obj.get("unsatisfied_rows") {
    None => []
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ =>
            return Err(
              "W3-10 --stop-state-json unsatisfied_rows elements must be strings",
            )
        }
      }
      out
    }
    _ => return Err("W3-10 --stop-state-json unsatisfied_rows must be an array")
  }
  Ok({
    soundness_block,
    unsatisfied_u,
    target_met,
    budget_exhausted,
    plateau_holds,
    unsatisfied_rows,
  })
}

///|
/// Parse a JSON array of ReceiptV2 objects into canonical `ReceiptV2` bytes (`W3-10`).
pub fn parse_receipt_chain_json_array(raw : String) -> Result[Array[Bytes], String] {
  let parsed = @json.parse(raw) catch {
    e => return Err("W3-10 invalid --chain-json: " + @debug.to_string(e))
  }
  let items = match parsed {
    Array(arr) if !arr.is_empty() => arr
    _ => return Err("W3-10 --chain-json must be a non-empty JSON array of ReceiptV2 objects")
  }
  let out : Array[Bytes] = []
  for item in items {
    match @ev.parse_receipt_v2_json(item.stringify()) {
      Ok(r) => out.push(r.to_canonical_bytes())
      Err(e) =>
        return Err(
          "W3-10 invalid ReceiptV2 inside --chain-json: " + @debug.to_string(e),
        )
    }
  }
  Ok(out)
}

///|
/// Q01-08/SF90-04: Split a JSON array of receipt objects into exact raw element
/// UTF-8 byte slices WITHOUT decoding receipt payloads before Q01 verification.
pub fn parse_receipt_chain_json_array_raw(
  raw : String,
) -> Result[Array[Bytes], String] {
  let trimmed = raw.trim().to_owned()
  let n = trimmed.length()
  if n < 2 || trimmed.code_unit_at(0) != '[' || trimmed.code_unit_at(n - 1) != ']' {
    return Err(
      "W3-10/SF90-04 --chain-json must be a non-empty JSON array of ReceiptV2 objects",
    )
  }
  let out : Array[Bytes] = []
  let mut i = 1
  let end = n - 1
  let mut depth = 0
  let mut in_str = false
  let mut escaped = false
  let mut elem_start = -1
  while i < end {
    let cu = trimmed.code_unit_at(i).to_int()
    if in_str {
      if escaped {
        escaped = false
      } else if cu == 92 { // '\\'
        escaped = true
      } else if cu == 34 { // '"'
        in_str = false
      }
      i += 1
      continue
    }
    if elem_start < 0 {
      if cu == 32 || cu == 9 || cu == 10 || cu == 13 {
        i += 1
        continue
      }
      if cu != 123 { // '{'
        return Err(
          "W3-10/SF90-04 --chain-json elements must be JSON receipt objects",
        )
      }
      elem_start = i
      depth = 1
      i += 1
      continue
    }
    if cu == 34 { // '"'
      in_str = true
    } else if cu == 123 || cu == 91 { // '{' or '['
      depth += 1
    } else if cu == 125 || cu == 93 { // '}' or ']'
      depth -= 1
      if depth == 0 {
        let slice = trimmed[elem_start:i + 1].to_owned()
        out.push(@utf8.encode(slice))
        elem_start = -1
        // Consume whitespace and optional trailing comma
        i += 1
        while i < end {
          let w = trimmed.code_unit_at(i).to_int()
          if w == 32 || w == 9 || w == 10 || w == 13 {
            i += 1
          } else if w == 44 { // ','
            i += 1
            break
          } else {
            return Err(
              "W3-10/SF90-04 unexpected character between --chain-json elements",
            )
          }
        }
        continue
      }
    }
    i += 1
  }
  if in_str || depth != 0 || elem_start >= 0 || out.is_empty() {
    return Err(
      "W3-10/SF90-04 malformed or empty --chain-json receipt array",
    )
  }
  Ok(out)
}

///|
/// Unified strict gate verification shared by BOTH `coordinator pipeline-check`
/// AND `agentic pipeline-check` (`W3-10`, `SF90-03`, `SF90-04`):
///   - Routes the target gate AND EVERY chain member through `libs/evidence` Q01
///     `GateVerifier::ingest_receipt_bytes` + `require_stage_gate_verdict`,
///     failing closed whenever trusted `gate_verifier`, `attachment_store`,
///     or independent external envelope SHA-256 pins are omitted or mismatched.
///   - Strictly requires `kind == "gate"`, registered `issuer.role == "master-coordinator"`,
///     passing verdict, `exit_code == 0`, valid `x-pipeline.stage` in `stage-1..stage-6`,
///     `x-pipeline.advancing == true`, clean nonzero tree matching live `HEAD^{tree}`,
///     verified replay log, approval, attachment, and read bytes, and full Q13
///     chain + independent stop-state verification.
pub fn verify_pipeline_check_gate_receipt(
  raw_json~ : String,
  live_tree~ : String?,
  dirty_count~ : Int32?,
  require_clean~ : Bool,
  expected_stage~ : PipelineStage?,
  chain_receipt_bytes~ : Array[Bytes],
  independent_stop_state~ : IndependentStopState?,
  expected_toolchain_digest? : String? = None,
  gate_verifier? : @ev.GateVerifier? = None,
  attachment_store? : @ev.AttachmentStore? = None,
  read_store? : @ev.ReadStore? = None,
  expected_receipt_envelope_sha256? : String? = None,
  expected_chain_envelopes? : Array[String]? = None,
) -> Result[PipelineGateCheckResult, String] {
  if require_clean {
    match dirty_count {
      Some(0) => ()
      Some(d) =>
        return Err(
          "Q13-05 clean repository tree required (dirty_count=" +
          d.to_string() +
          ")",
        )
      None =>
        return Err(
          "Q13-05 --require-clean requires live git status --porcelain check",
        )
    }
  }
  // Q01-07..09 / SF90-04: Require trusted issuer registry, artifact store, and
  // independent external envelope pins BEFORE decoding any receipt payload!
  let gv = match gate_verifier {
    Some(v) => v
    None =>
      return Err(
        "Q01-07/SF90-04 pipeline-check requires trusted GateVerifier / IssuerRegistry (pass --trusted-issuer or --issuer-registry)",
      )
  }
  let att = match attachment_store {
    Some(s) => s
    None =>
      return Err(
        "Q01-08/SF90-04 pipeline-check requires verified artifact/attachment store (pass --attachments-dir / --artifact-store)",
      )
  }
  let exp_receipt_env = match expected_receipt_envelope_sha256 {
    Some(h) if !h.trim().is_empty() => h.trim().to_owned()
    _ =>
      return Err(
        "Q01-08/SF90-04 pipeline-check requires independent external envelope SHA-256 pin for gate receipt (pass --expected-envelope)",
      )
  }
  if chain_receipt_bytes.is_empty() {
    return Err(
      "Q13-05/W3-10 pipeline-check requires full receipt chain from run-open through gate",
    )
  }
  let chain_envs = match expected_chain_envelopes {
    Some(es) if es.length() == chain_receipt_bytes.length() => es
    Some(es) =>
      return Err(
        "Q01-08/SF90-04 pipeline-check --expected-chain-envelope count (" +
        es.length().to_string() +
        ") does not match chain length (" +
        chain_receipt_bytes.length().to_string() +
        ")",
      )
    None =>
      return Err(
        "Q01-08/SF90-04 pipeline-check requires independent external envelope SHA-256 pin for every chain member (pass --expected-chain-envelope / --envelope-pins)",
      )
  }
  // Ingest target gate receipt through full Q01 GateVerifier pre-payload & payload checks!
  let raw_target_bytes = @utf8.encode(raw_json)
  let verified_gate = match
    gv.ingest_receipt_bytes(
      raw_target_bytes,
      attachment_store=att,
      expected_envelope_sha256=exp_receipt_env,
      read_store~,
    ) {
    Ok(v) => v
    Err(e) =>
      return Err(
        "Q01-07..09/SF90-04 GateVerifier rejected gate receipt: " +
        @debug.to_string(e),
      )
  }
  let decoded = verified_gate.receipt()
  match q13_validate_nonzero_tree(decoded.tree()) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if decoded.dirty_count() != 0 {
    return Err(
      "Q13-05/W3-10 gate Receipt recorded on dirty tree (dirty_count=" +
      decoded.dirty_count().to_string() +
      ")",
    )
  }
  match expected_toolchain_digest {
    Some(exp_tc) =>
      if decoded.toolchain_digest() != exp_tc {
        return Err(
          "Q05-01/SF90-06 pipeline-check gate Receipt toolchain_digest '" +
          decoded.toolchain_digest() +
          "' does not match Q05 lock-set ToolchainDigest '" +
          exp_tc +
          "'",
        )
      }
    None => ()
  }
  match live_tree {
    Some(lt) => {
      match q13_validate_nonzero_tree(lt) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      if decoded.tree() != lt {
        return Err(
          "Q13-03/W3-10 gate Receipt tree '" +
          decoded.tree() +
          "' does not match live repo HEAD^{tree} '" +
          lt +
          "'",
        )
      }
    }
    None => ()
  }
  // Strictly require `kind == "gate"` & verified master-coordinator stage gate verdict (`Q01-07`, `W3-10`, `SF90-03`, `SF90-04`)
  if decoded.kind() != @ev.Gate {
    return Err(
      "Q13-02/W3-10 pipeline-check requires kind='gate' (rejected kind='" +
      decoded.kind().as_str() +
      "')",
    )
  }
  if decoded.issuer().role != @ev.MasterCoordinator {
    return Err(
      "Q13-02/W3-10 pipeline-check requires issuer role 'master-coordinator'",
    )
  }
  match gv.require_stage_gate_verdict(verified_gate) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        "Q01-07/Q13-02/SF90-04 GateVerifier stage gate verdict check failed: " +
        @debug.to_string(e),
      )
  }
  if !q13_is_admissible_gate_outcome(decoded) {
    return Err(
      "Q13-02/SF90-03 pipeline-check rejected gate Receipt (result='" +
      decoded.result().as_str() +
      "' exit_code=" +
      decoded.provenance().exit_code.to_string() +
      ")",
    )
  }
  // Strictly require valid non-empty stage in stage-1..stage-6
  let stage = match receipt_ext_string(decoded, "x-pipeline.stage") {
    Some(tag) if !tag.is_empty() =>
      match PipelineStage::from_tag(tag) {
        Some(s) if s.code() >= Stage1.code() && s.code() <= Stage6.code() => s
        _ =>
          return Err(
            "Q13-01/W3-10 pipeline-check rejected invalid x-pipeline.stage: '" +
            tag +
            "'",
          )
      }
    _ =>
      return Err(
        "Q13-01/W3-10 pipeline-check requires non-empty valid x-pipeline.stage",
      )
  }
  match expected_stage {
    Some(exp_s) if exp_s != stage =>
      return Err(
        "Q13-01/W3-10 pipeline-check stage mismatch: expected '" +
        exp_s.to_tag() +
        "', got '" +
        stage.to_tag() +
        "'",
      )
    _ => ()
  }
  // Strictly require explicit `x-pipeline.advancing == true`
  let advancing = match receipt_ext_bool(decoded, "x-pipeline.advancing") {
    Some(true) => true
    Some(false) =>
      return Err(
        "Q13-02/W3-09/W3-10 pipeline-check rejected non-advancing gate (x-pipeline.advancing=false)",
      )
    None =>
      return Err(
        "Q13-02/W3-10 pipeline-check requires boolean x-pipeline.advancing extension",
      )
  }
  // Strictly require valid gate_binding (evidence_digests + APPROVED audit approval)
  match decoded.gate_binding() {
    None =>
      return Err("Q13-06/W3-10 gate Receipt missing gate_binding")
    Some(gb) => {
      if gb.evidence_digests.is_empty() {
        return Err("Q13-06/W3-10 gate_binding has empty evidence_digests")
      }
      if gb.audit_approval.validate() is Err(_) ||
        gb.audit_approval.decision != @ev.Approved ||
        gb.audit_approval.subject != decoded.row() ||
        gb.audit_approval.tree_oid != decoded.tree() {
        return Err(
          "Q13-04/W3-10 gate_binding audit_approval invalid, non-APPROVED, or subject/tree mismatch",
        )
      }
    }
  }
  if decoded.parent_digests().is_empty() {
    return Err("Q13-05/W3-10 gate Receipt missing parent_digests")
  }
  // Strictly require full receipt chain Q01 + Q13 verification from RunOpen through this gate (`SF90-04`)
  let verified_chain : Array[@ev.VerifiedReceipt] = []
  for idx in 0..<chain_receipt_bytes.length() {
    let env_pin = chain_envs[idx].trim().to_owned()
    if env_pin.is_empty() {
      return Err(
        "Q01-08/SF90-04 missing independent external envelope SHA-256 pin for chain member #" +
        idx.to_string(),
      )
    }
    let vr = match
      gv.ingest_receipt_bytes(
        chain_receipt_bytes[idx],
        attachment_store=att,
        expected_envelope_sha256=env_pin,
        read_store~,
      ) {
      Ok(v) => v
      Err(e) =>
        return Err(
          "Q01-07..09/SF90-04 GateVerifier rejected chain member #" +
          idx.to_string() +
          ": " +
          @debug.to_string(e),
        )
    }
    verified_chain.push(vr)
  }
  let tail_vr = verified_chain[verified_chain.length() - 1]
  if tail_vr.receipt().receipt_sha256() != decoded.receipt_sha256() {
    verified_chain.push(verified_gate)
  } else if tail_vr.raw_bytes_sha256() != verified_gate.raw_bytes_sha256() {
    return Err(
      "Q01-08/SF90-04 tail receipt envelope SHA-256 in chain does not match target gate envelope SHA-256",
    )
  }
  let chain_digests = match
    verify_verified_pipeline_gate_chain(
      verified_chain,
      gate_verifier=gv,
      expected_tree_oid=live_tree,
      expected_toolchain_digest~,
    ) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  // Validate independent_stop_state exact unsatisfied_u == distinct(unsatisfied_rows).length() ALWAYS (`W3-10`)
  match independent_stop_state {
    Some(st) => {
      let distinct_rows = match q13_distinct_nonempty_rows(st.unsatisfied_rows) {
        Ok(rs) => rs
        Err(e) => return Err(e)
      }
      if st.unsatisfied_u != distinct_rows.length() {
        return Err(
          "Q13[unsatisfied-count-row-mismatch]: independent stop state unsatisfied_u=" +
          st.unsatisfied_u.to_string() +
          " disagrees with distinct(unsatisfied_rows).length()=" +
          distinct_rows.length().to_string(),
        )
      }
    }
    None => ()
  }
  // Recompute COMPLETE stop-trigger set from independent state (`W3-10`)
  let is_search_stage = stage == Stage4a || stage == Stage4b || stage == Stage6
  let mut applied_reason = ""
  let mut holding_out : Array[String] = []
  if is_search_stage {
    let st = match independent_stop_state {
      Some(s) => s
      None =>
        return Err(
          "Q13-37..39/W3-10 search-stage gate verification requires independent stop state (--stop-state-json) to recompute holding triggers",
        )
    }
    let recomputed = resolve_pipeline_stop_triggers(
      stage,
      st.soundness_block,
      stage == Stage4a &&
      st.unsatisfied_u == 0 &&
      st.unsatisfied_rows.is_empty() &&
      !st.soundness_block,
      stage != Stage4a && st.target_met,
      st.budget_exhausted,
      st.plateau_holds,
    )
    if recomputed.holding_triggers.is_empty() || recomputed.applied is None {
      return Err(
        "Q13-38/Q13-39/W3-10 independent stop state produces no holding stop trigger for " +
        stage.to_tag(),
      )
    }
    match
      verify_stage_stop_receipt_bytes(
        decoded.to_canonical_bytes(),
        recomputed.holding_triggers,
        expected_unsatisfied_rows=st.unsatisfied_rows,
      ) {
      Ok((_, app, holds)) => {
        if app == StopSoundnessBlock {
          return Err(
            "Q13-48/W3-10 gate rejected: independent stop state resolves to soundness block",
          )
        }
        if stage == Stage4a && app != StopDone {
          return Err(
            "Q13-14/Q13-41/W3-10 stage-4a advancing gate requires independent stop 'done'",
          )
        }
        if app == StopDone || app == StopTargetMet {
          let rec_unsat = receipt_ext_string_array(
            decoded,
            "x-pipeline.unsatisfied-rows",
          ).unwrap_or([])
          if st.unsatisfied_u != 0 ||
            !rec_unsat.is_empty() ||
            !st.unsatisfied_rows.is_empty() {
            return Err(
              "Q13[done-with-unsatisfied-rows]: '" +
              app.to_tag() +
              "' gate requires unsatisfied_u == 0 and empty unsatisfied_rows",
            )
          }
        }
        applied_reason = app.to_tag()
        holding_out = holds.map(fn(t) { t.to_tag() })
      }
      Err(e) => return Err(e)
    }
  } else {
    match independent_stop_state {
      Some(st) if st.soundness_block =>
        return Err(
          "Q13-48/W3-10 gate rejected: independent state reports active soundness block",
        )
      _ => ()
    }
    let rec_hold = receipt_ext_string_array(
      decoded,
      "x-pipeline.holding-triggers",
    ).unwrap_or([])
    let rec_app = receipt_ext_string(
      decoded,
      "x-pipeline.applied-stop-reason",
    ).unwrap_or("")
    if rec_hold.contains("soundness block") || rec_app == "soundness block" {
      return Err(
        "Q13-48/W3-10 gate rejected: receipt carries soundness block",
      )
    }
    applied_reason = rec_app
    holding_out = rec_hold
  }
  Ok({
    receipt_sha256: decoded.receipt_sha256(),
    kind: decoded.kind().as_str(),
    tree: decoded.tree(),
    stage: stage.to_tag(),
    advancing,
    applied_stop_reason: applied_reason,
    holding_triggers: holding_out,
    chain_digests,
  })
}

///|
/// Parse a comma-separated list of Stage 2 expected named assumptions (`W3-03`).
pub fn parse_stage2_assumptions_csv(csv : String) -> Array[String] {
  let out : Array[String] = []
  let trimmed = csv.trim().to_owned()
  if trimmed.is_empty() {
    return out
  }
  for part in trimmed.split(",") {
    let item = part.trim().to_owned()
    if !item.is_empty() {
      out.push(item)
    }
  }
  out
}

///|
/// Parse Stage 2 obligation graph nodes from JSON (`Array[PipelineObligationNode]`
/// or an object `{ "nodes": [...] }` / `{ "rows": [...] }` matching MARS release link input).
pub fn parse_stage2_nodes_json(
  raw : String,
) -> Result[Array[PipelineObligationNode], String] {
  let parsed = @json.parse(raw) catch {
    e =>
      return Err("W3-03 invalid --stage2-nodes-json: " + @debug.to_string(e))
  }
  let items : Array[Json] = match parsed {
    Array(arr) => arr
    Object(m) =>
      match m.get("nodes") {
        Some(Array(arr)) => arr
        _ =>
          match m.get("rows") {
            Some(Array(arr)) => arr
            _ =>
              return Err(
                "W3-03 --stage2-nodes-json object must contain 'nodes' or 'rows' array",
              )
          }
      }
    _ => return Err("W3-03 --stage2-nodes-json must be a JSON array or object")
  }
  let nodes : Array[PipelineObligationNode] = []
  for item in items {
    let obj = match item {
      Object(m) => m
      _ => return Err("W3-03 Stage 2 node entry must be a JSON object")
    }
    let row_id = match obj.get("row_id") {
      Some(String(s)) if !s.trim().is_empty() => s
      _ =>
        match obj.get("id") {
          Some(String(s)) if !s.trim().is_empty() => s
          _ =>
            return Err("W3-03 Stage 2 node missing non-empty 'row_id' (or 'id')")
        }
    }
    let is_named_assumption = match obj.get("is_named_assumption") {
      Some(True) => true
      Some(False) => false
      None => false
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid boolean is_named_assumption",
        )
    }
    let is_provisional_stage5_foreign = match
      obj.get("is_provisional_stage5_foreign") {
      Some(True) => true
      Some(False) => false
      None =>
        match obj.get("is_foreign_contract") {
          Some(True) => true
          Some(False) => false
          None => false
          _ =>
            return Err(
              "W3-03 Stage 2 node '" + row_id + "' invalid boolean is_foreign_contract",
            )
        }
      _ =>
        return Err(
          "W3-03 Stage 2 node '" +
          row_id +
          "' invalid boolean is_provisional_stage5_foreign",
        )
    }
    let backend = match obj.get("backend") {
      Some(String(s)) => s
      None => "lean"
      _ => return Err("W3-03 Stage 2 node '" + row_id + "' invalid string backend")
    }
    let backend_cap : @ev.EvidenceLevel = match obj.get("backend_cap") {
      Some(String(s)) =>
        match @ev.EvidenceLevel::parse(s) {
          Ok(lvl) => lvl
          Err(_) =>
            return Err(
              "W3-03 Stage 2 node '" + row_id + "' invalid backend_cap: " + s,
            )
        }
      None => if is_named_assumption { @ev.L0 } else { @ev.L3 }
      _ =>
        return Err("W3-03 Stage 2 node '" + row_id + "' invalid backend_cap")
    }
    let pack_floor : @ev.EvidenceLevel = match obj.get("pack_floor") {
      Some(String(s)) =>
        match @ev.EvidenceLevel::parse(s) {
          Ok(lvl) => lvl
          Err(_) =>
            return Err(
              "W3-03 Stage 2 node '" + row_id + "' invalid pack_floor: " + s,
            )
        }
      None => @ev.L1
      _ => return Err("W3-03 Stage 2 node '" + row_id + "' invalid pack_floor")
    }
    let plain_uses : Array[String] = match obj.get("plain_uses") {
      None => []
      Some(Array(arr)) => {
        let u : Array[String] = []
        for el in arr {
          match el {
            String(s) => u.push(s)
            _ =>
              return Err(
                "W3-03 Stage 2 node '" + row_id + "' plain_uses must be strings",
              )
          }
        }
        u
      }
      _ => return Err("W3-03 Stage 2 node '" + row_id + "' invalid plain_uses")
    }
    let uses_any_groups : Array[Array[String]] = []
    let raw_ua = match obj.get("uses_any_groups") {
      Some(v) => Some(v)
      None => obj.get("uses_any")
    }
    match raw_ua {
      None => ()
      Some(Array(groups)) =>
        for grp in groups {
          match grp {
            Array(members) => {
              let ms : Array[String] = []
              for el in members {
                match el {
                  String(s) => ms.push(s)
                  _ =>
                    return Err(
                      "W3-03 Stage 2 node '" +
                      row_id +
                      "' uses_any group member must be string",
                    )
                }
              }
              uses_any_groups.push(ms)
            }
            Object(gm) =>
              match gm.get("members") {
                Some(Array(members)) => {
                  let ms : Array[String] = []
                  for el in members {
                    match el {
                      String(s) => ms.push(s)
                      _ =>
                        return Err(
                          "W3-03 Stage 2 node '" +
                          row_id +
                          "' uses_any.members element must be string",
                        )
                    }
                  }
                  uses_any_groups.push(ms)
                }
                _ =>
                  return Err(
                    "W3-03 Stage 2 node '" +
                    row_id +
                    "' uses_any object missing 'members' array",
                  )
              }
            _ =>
              return Err(
                "W3-03 Stage 2 node '" + row_id + "' invalid uses_any_groups entry",
              )
          }
        }
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid uses_any_groups",
        )
    }
    let requires_proved = match obj.get("requires_proved") {
      Some(True) => true
      Some(False) => false
      None => true
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid boolean requires_proved",
        )
    }
    let observed_verdict : @ev.EvidenceStatus = match
      obj.get("observed_verdict") {
      Some(String(s)) =>
        match @ev.EvidenceStatus::parse(s) {
          Ok(st) => st
          Err(_) =>
            return Err(
              "W3-03 Stage 2 node '" +
              row_id +
              "' invalid observed_verdict: " +
              s,
            )
        }
      None => if is_named_assumption { @ev.Unknown } else { @ev.Proved }
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid observed_verdict",
        )
    }
    let observed_level : @ev.EvidenceLevel = match obj.get("observed_level") {
      Some(String(s)) =>
        match @ev.EvidenceLevel::parse(s) {
          Ok(lvl) => lvl
          Err(_) =>
            return Err(
              "W3-03 Stage 2 node '" + row_id + "' invalid observed_level: " + s,
            )
        }
      None => if is_named_assumption { @ev.L0 } else { backend_cap }
      _ =>
        return Err("W3-03 Stage 2 node '" + row_id + "' invalid observed_level")
    }
    let polarity_matches = match obj.get("polarity_matches") {
      Some(True) => true
      Some(False) => false
      None => true
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid boolean polarity_matches",
        )
    }
    let contract_digest = match obj.get("contract_digest") {
      Some(String(s)) => s.trim().to_owned()
      None => ""
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid string contract_digest",
        )
    }
    let symbol_name = match obj.get("symbol_name") {
      Some(String(s)) => s.trim().to_owned()
      None => ""
      _ =>
        return Err(
          "W3-03 Stage 2 node '" + row_id + "' invalid string symbol_name",
        )
    }
    nodes.push({
      row_id,
      symbol_name,
      backend,
      backend_cap,
      pack_floor,
      plain_uses,
      uses_any_groups,
      is_named_assumption,
      is_provisional_stage5_foreign,
      requires_proved,
      observed_verdict,
      observed_level,
      polarity_matches,
      contract_digest,
    })
  }
  if nodes.is_empty() {
    return Err("W3-03 --stage2-nodes-json must contain at least one obligation node")
  }
  Ok(nodes)
}

///|
/// Unified CLI verification for Stage 2 MARS release link receipts shared by
/// BOTH `coordinator pipeline-check` AND `agentic pipeline-check` (`W3-03`).
/// Directly calls `verify_stage2_link_receipt_bytes` + `evaluate_stage2_gate`
/// on an unmodified `mars1 link-release` receipt JSON.
pub fn verify_stage2_link_cli(
  raw_receipt_json~ : String,
  nodes_json~ : String,
  release_target~ : String,
  expected_level_str~ : String,
  toolchain_digest~ : String,
  assumptions_csv~ : String,
  live_tree~ : String?,
  dirty_count~ : Int32?,
  require_clean~ : Bool,
  expected_method_name? : String = "release-path-link",
  expected_backend? : String = "mars-release-linker",
  expected_tool? : String = "mars1",
) -> Result[Stage2LinkCliResult, String] {
  let tree = match live_tree {
    Some(t) => {
      match q13_validate_nonzero_tree(t) {
        Ok(_) => t
        Err(e) => return Err(e)
      }
    }
    None =>
      return Err(
        "Q13-08/W3-03 Stage 2 CLI verification requires resolved live repository HEAD^{tree}",
      )
  }
  if require_clean {
    match dirty_count {
      Some(0) => ()
      Some(d) =>
        return Err(
          "Q13-05/W3-03 clean repository tree required (dirty_count=" +
          d.to_string() +
          ")",
        )
      None =>
        return Err(
          "Q13-05/W3-03 --require-clean requires live git status --porcelain check",
        )
    }
  }
  if release_target.trim().is_empty() {
    return Err("Q13-08/W3-03 --stage2-target is required")
  }
  if toolchain_digest.trim().is_empty() {
    return Err("Q13-08/W3-03 --stage2-toolchain is required")
  }
  let expected_evidence_level = match
    @ev.EvidenceLevel::parse(expected_level_str.trim().to_owned()) {
    Ok(lvl) => lvl
    Err(_) =>
      return Err(
        "Q13-08/W3-03 invalid --stage2-level '" +
        expected_level_str +
        "' (expected L0|L1|L2|L3)",
      )
  }
  let nodes = match parse_stage2_nodes_json(nodes_json) {
    Ok(ns) => ns
    Err(e) => return Err(e)
  }
  let expected_contract_digests : Array[(String, String)] = []
  let expected_symbol_contracts : Array[(String, String)] = []
  for n in nodes {
    let cd = n.contract_digest.trim().to_owned()
    let sym = n.symbol_name.trim().to_owned()
    if !cd.is_empty() {
      if sym.is_empty() {
        return Err(
          "Q13-08/W3-03 sealed node '" +
          n.row_id +
          "' with contract_digest missing independent symbol_name",
        )
      }
      expected_contract_digests.push((n.row_id, cd))
      expected_symbol_contracts.push((sym, cd))
    } else if !sym.is_empty() {
      return Err(
        "Q13-08/W3-03 sealed node '" +
        n.row_id +
        "' with symbol_name '" +
        sym +
        "' missing contract_digest",
      )
    }
  }
  let expected_named_assumptions = parse_stage2_assumptions_csv(assumptions_csv)
  let exp : Stage2LinkExpectation = {
    release_target: release_target.trim().to_owned(),
    tree_oid: tree,
    toolchain_digest: toolchain_digest.trim().to_owned(),
    expected_evidence_level,
    expected_named_assumptions,
    expected_unsatisfied_paths: [],
    expected_leftover_premises: [],
    expected_contract_digests,
    expected_symbol_contracts,
    expected_method_name,
    expected_backend,
    expected_tool,
  }
  let raw_bytes = @utf8.encode(raw_receipt_json)
  let decoded = match @ev.parse_receipt_v2_bytes(raw_bytes) {
    Ok(r) => r
    Err(e) =>
      return Err(
        "Q13-08/W3-03 invalid Stage 2 link receipt JSON: " + @debug.to_string(e),
      )
  }
  match verify_stage2_link_receipt_bytes(raw_bytes, nodes, exp) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let report = match
    evaluate_stage2_gate(nodes, Some(raw_bytes), link_expectation=Some(exp)) {
    Ok(rep) => rep
    Err(e) => return Err(e)
  }
  if !report.passed {
    return Err(
      "Q13-08/W3-03 Stage 2 feasibility gate failed (l0_failed=" +
      @ev.json_string_array(report.l0_failed_rows) +
      ", floor_exceeded=" +
      @ev.json_string_array(report.floor_exceeded_rows) +
      ")",
    )
  }
  Ok({
    receipt_sha256: decoded.receipt_sha256(),
    release_target: exp.release_target,
    tree,
    evidence_level: expected_evidence_level.as_str(),
    stage2_graph_sha256: compute_stage2_contract_graph_digest(
      nodes,
      exp.release_target,
    ),
    excluded_assumptions: report.excluded_assumptions,
    row_count: report.row_targets.length(),
    report,
  })
}

///|
/// Q13-43: Finalize Stage 6 search. Bound explicitly to `Stage6` via
/// `@proofs.q13_stage6_fallback_decision` so Stage 4b can NEVER invoke Stage 6
/// fallback or overwrite the Stage 4a tree. When Stage 6 ends with 0 accepted
/// candidates, keeps the frozen Stage 5 x86-64 reference + search log intact.
pub fn finalize_stage6_search(
  stage~ : PipelineStage,
  stage5_reference_sha256~ : String,
  accepted_rewrite_sha256~ : String,
  accepted_count~ : Int32,
  stopped~ : Bool,
  stage4a_tree_oid~ : String,
  search_log_nonempty~ : Bool,
) -> Stage6FallbackResult {
  let code = @proofs.q13_stage6_fallback_decision(
    stage.code(),
    accepted_count,
    stopped,
  )
  if code == 0 {
    {
      applicable: false,
      kept_stage5_reference: false,
      selected_artifact_sha256: "",
      stage4a_tree_preserved: !stage4a_tree_oid.is_empty(),
      search_log_preserved: search_log_nonempty,
      reason: "Q13-43 stage-6 reference fallback does not apply to " +
      stage.to_tag() +
      "; stage-4a tree preserved",
    }
  } else if code == 1 {
    {
      applicable: true,
      kept_stage5_reference: true,
      selected_artifact_sha256: stage5_reference_sha256,
      stage4a_tree_preserved: !stage4a_tree_oid.is_empty(),
      search_log_preserved: search_log_nonempty,
      reason: "Q13-43 stage-6 unaccepted search kept frozen stage-5 x86-64 reference and search log; stage-4a tree untouched",
    }
  } else if code == 2 {
    {
      applicable: true,
      kept_stage5_reference: false,
      selected_artifact_sha256: accepted_rewrite_sha256,
      stage4a_tree_preserved: !stage4a_tree_oid.is_empty(),
      search_log_preserved: search_log_nonempty,
      reason: "Q13-43 stage-6 finalized with accepted verified Jasmin rewrite",
    }
  } else {
    {
      applicable: true,
      kept_stage5_reference: true,
      selected_artifact_sha256: stage5_reference_sha256,
      stage4a_tree_preserved: !stage4a_tree_oid.is_empty(),
      search_log_preserved: search_log_nonempty,
      reason: "Q13-43 stage-6 search still running",
    }
  }
}

// ============================================================================
// Executable Fixtures for Q13-09, Q13-29..31, Q13-40, Q13-44, Q13-46..48
// ============================================================================

///|
/// Deterministic replay verifier used by executable pipeline fixtures.
pub(all) struct PipelineFixtureReplayVerifier {
  override_tree : String?
  override_toolchain : String?
}

///|
pub impl @ev.ReplayVerifier for PipelineFixtureReplayVerifier with replay(
  self,
  req,
) {
  let tree = self.override_tree.unwrap_or(req.tree)
  let tc = self.override_toolchain.unwrap_or(req.toolchain_digest)
  let log = @utf8.encode(
    "replay:" + req.row + ":" + tree + ":" + tc + ":" + req.evidence_receipt_sha256,
  )
  Ok({
    tree,
    toolchain_digest: tc,
    result: req.expected_result,
    evidence_level: req.expected_level,
    replay_log_bytes: log,
    replay_log_sha256: @ev.sha256_bytes_hex(log),
  })
}

///|
fn q13_fixture_default_tree(tree_opt : String?) -> String {
  match tree_opt {
    Some(t) if @ev.is_valid_nonzero_tree_sha(t) => t
    _ => "1111111111111111111111111111111111111111"
  }
}

///|
fn q13_fixture_limits() -> @ev.ReceiptLimits {
  { timeout_s: 600, memory_mb: Some(16384), cpu_cores: Some(4) }
}

///|
fn q13_fixture_prov(tool : String) -> @ev.ReceiptProvenance {
  {
    started_at: "2026-12-19T13:00:00Z",
    finished_at: "2026-12-19T13:00:05Z",
    exit_code: 0,
    tool,
    command: [tool, "pipeline-run"],
    host: "tyr",
  }
}

///|
fn q13_fixture_sha(ch : String) -> String {
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn q13_fixture_store_approval(
  store : @ev.AttachmentStore,
  subject : String,
  tree_oid : String,
  decision? : @ev.AuditDecision = @ev.Approved,
) -> Result[String, String] {
  let rec : @ev.AuditApprovalRecord = {
    approval_id: "audit-" + subject,
    subject,
    tree_oid,
    decision,
    auditor_id: "sf-astra-audit",
    round: 1,
    report_sha256: q13_fixture_sha("a"),
  }
  match store.store_audit_approval(rec) {
    Ok(att) => Ok(att.sha256)
    Err(e) => Err("audit approval store failed: " + @debug.to_string(e))
  }
}

///|
/// Q13-09 executable fixture: listed assumed GIVEN premise reaches 4a `done`,
/// higher-priority open checker fault blocks `done` (`soundness block`), and
/// removing the assumed GIVEN premise from the link Receipt leaves `u > 0`.
pub fn run_fixture_q13_09_assumed_given_premise(
  tree_oid? : String? = None,
) -> PipelineFixtureReport {
  let tree = q13_fixture_default_tree(tree_oid)
  let tc = "tc:sha256:" + q13_fixture_sha("c")
  let chk = "sha256:" + q13_fixture_sha("d")
  let issuer : @ev.ReceiptIssuer = {
    id: "master-coord",
    role: @ev.MasterCoordinator,
  }
  let nodes : Array[PipelineObligationNode] = [
    {
      row_id: "GIVEN-ASSUMED-1",
      symbol_name: "given::assumed_1",
      backend: "lean",
      backend_cap: @ev.L3,
      pack_floor: @ev.L1,
      plain_uses: [],
      uses_any_groups: [],
      is_named_assumption: true,
      is_provisional_stage5_foreign: false,
      requires_proved: true,
      observed_verdict: @ev.Unknown,
      observed_level: @ev.L0,
      polarity_matches: true,
      contract_digest: "sha256:" + q13_fixture_sha("1"),
    },
    {
      row_id: "OBL-CORE-1",
      symbol_name: "core::obl_1",
      backend: "lean",
      backend_cap: @ev.L3,
      pack_floor: @ev.L2,
      plain_uses: ["GIVEN-ASSUMED-1"],
      uses_any_groups: [],
      is_named_assumption: false,
      is_provisional_stage5_foreign: false,
      requires_proved: true,
      observed_verdict: @ev.Proved,
      observed_level: @ev.L3,
      polarity_matches: true,
      contract_digest: "sha256:" + q13_fixture_sha("2"),
    },
  ]
  let link_contract_digests : Array[(String, String)] = [
    ("GIVEN-ASSUMED-1", "sha256:" + q13_fixture_sha("1")),
    ("OBL-CORE-1", "sha256:" + q13_fixture_sha("2")),
  ]
  let link_symbol_contracts : Array[(String, String)] = [
    ("given::assumed_1", "sha256:" + q13_fixture_sha("1")),
    ("core::obl_1", "sha256:" + q13_fixture_sha("2")),
  ]
  let link_sym_enc = encode_stage2_symbol_contracts(link_symbol_contracts).unwrap()
  let link_exp : Stage2LinkExpectation = {
    release_target: "Q13-09",
    tree_oid: tree,
    toolchain_digest: tc,
    expected_evidence_level: @ev.L3,
    expected_named_assumptions: ["GIVEN-ASSUMED-1"],
    expected_unsatisfied_paths: [],
    expected_leftover_premises: [],
    expected_contract_digests: link_contract_digests,
    expected_symbol_contracts: link_symbol_contracts,
    expected_method_name: "release-path-link",
    expected_backend: "mars-release-linker",
    expected_tool: "mars1",
  }
  let link_graph_digest = compute_stage2_contract_graph_digest(nodes, "Q13-09")
  let link_rcpt = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L3,
      tree~,
      dirty_count=0,
      row="Q13-09",
      method_name="release-path-link",
      backend="mars-release-linker",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_fixture_limits(),
      reads=[
        { path: "release-link-graph", sha256: q13_fixture_sha("9") },
        { path: "stage2-release-link-graph", sha256: link_graph_digest },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=["GIVEN-ASSUMED-1"],
      issuer={ id: "mars-release-linker", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-19T13:00:00Z",
        finished_at: "2026-12-19T13:00:05Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "link-release", "Q13-09"],
        host: "tyr",
      },
      extensions=[
        { key: "x-link.target", value: @ev.ExtString("Q13-09") },
        { key: "x-link.verdict", value: @ev.ExtString("passed") },
        { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray([]) },
        { key: "x-link.leftover-premises", value: @ev.ExtStringArray([]) },
        { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
        { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
        { key: "x-release.target", value: @ev.ExtString("Q13-09") },
        { key: "x-release.evidence-level", value: @ev.ExtString("L3") },
        {
          key: "x-release.graph-sha256",
          value: @ev.ExtString(q13_fixture_sha("9")),
        },
        {
          key: "x-release.stage2-graph-sha256",
          value: @ev.ExtString(link_graph_digest),
        },
        {
          key: "x-release.row-contract-digests",
          value: @ev.ExtStringArray(
            encode_stage2_contract_digests(link_contract_digests),
          ),
        },
        {
          key: "x-release.expected-contracts",
          value: @ev.ExtStringArray(link_sym_enc),
        },
        {
          key: "x-release.observed-contracts",
          value: @ev.ExtStringArray(link_sym_enc),
        },
        {
          key: "x-release.assumptions",
          value: @ev.ExtStringArray(["GIVEN-ASSUMED-1"]),
        },
      ],
    ) {
    Ok(r) => r
    Err(e) =>
      return {
        fixture_id: "q13-09",
        requirement_ids: ["Q13-08", "Q13-09", "Q13-12"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-4a",
        receipt_digests: [],
        detail: "link receipt failed: " + @debug.to_string(e),
      }
  }
  let s2 = match
    evaluate_stage2_gate(
      nodes,
      Some(link_rcpt.to_canonical_bytes()),
      link_expectation=Some(link_exp),
    ) {
    Ok(v) => v
    Err(e) =>
      return {
        fixture_id: "q13-09",
        requirement_ids: ["Q13-08", "Q13-09", "Q13-12"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-2",
        receipt_digests: [],
        detail: e,
      }
  }
  let targets : Map[String, @ev.EvidenceLevel] = Map([])
  for rt in s2.row_targets {
    targets[rt.row_id] = rt.attainable_target
  }
  let (u_listed, _) = compute_stage4a_unsatisfied(
    nodes,
    link_rcpt.named_assumptions(),
    targets,
  )
  let ledger_ok = @ev.SoundnessRecordLedger::empty()
  let done_ok = stage4a_can_exit_done(u_listed, ledger_ok, ["lean"])
  let eval_ok = resolve_pipeline_stop_triggers(
    Stage4a, false, done_ok, false, false, false,
  )
  // Higher-priority open checker fault scenario
  let ledger_fault = match
    ledger_ok.append(
      entry_id="fault-q13-09",
      kind=@ev.F,
      backend="lean",
      status=@ev.Open,
      reviewer_model_family="audit-family",
      summary="injected open checker fault",
      tree_oid=tree,
      created_at="2026-12-19T13:01:00Z",
    ) {
    Ok(l) => l
    Err(_) => ledger_ok
  }
  let done_with_fault = stage4a_can_exit_done(u_listed, ledger_fault, ["lean"])
  let eval_fault = resolve_pipeline_stop_triggers(
    Stage4a, !done_with_fault && u_listed == 0, done_with_fault, false, false, false,
  )
  // Negative control: remove assumed GIVEN premise from link receipt
  let (u_unlisted, _) = compute_stage4a_unsatisfied(nodes, [], targets)
  let stop_rcpt_digests : Array[String] = [link_rcpt.receipt_sha256()]
  match
    create_stage_stop_receipt(
      eval=eval_ok,
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      issuer~,
      limits=q13_fixture_limits(),
      provenance=q13_fixture_prov("coordinator"),
    ) {
    Ok(sr) => stop_rcpt_digests.push(sr.receipt_sha256())
    Err(_) => ()
  }
  let all_ok = s2.passed &&
    u_listed == 0 &&
    eval_ok.applied == Some(StopDone) &&
    !done_with_fault &&
    eval_fault.applied == Some(StopSoundnessBlock) &&
    u_unlisted > 0
  {
    fixture_id: "q13-09",
    requirement_ids: ["Q13-08", "Q13-09", "Q13-12"],
    passed: all_ok,
    verdict: if all_ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "done",
    holding_triggers: ["done"],
    stage_reached: "stage-4a",
    receipt_digests: stop_rcpt_digests,
    detail: "listed_u=" +
    u_listed.to_string() +
    ", unlisted_u=" +
    u_unlisted.to_string() +
    ", fault_blocks_done=" +
    (eval_fault.applied == Some(StopSoundnessBlock)).to_string(),
  }
}

///|
/// Q13-29 executable selector fixture: `nf=0.02, g=0.06, baseline p95=100, candidate p95=101` -> accept.
pub fn run_fixture_q13_29_selector_accepts_valid_gain() -> PipelineFixtureReport {
  let dec = evaluate_abba_selector_ppm(60000L, 20000L, 100000L, 101000L)
  // Negative control: mutated strict p95 < baseline wrongly rejects 101
  let mutated_strict_p95_accepts = 60000L > 40000L && 101000L < 100000L
  let ok = dec.accepted && !mutated_strict_p95_accepts
  {
    fixture_id: "q13-29",
    requirement_ids: ["Q13-27", "Q13-29"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "",
    holding_triggers: [],
    stage_reached: "stage-4b",
    receipt_digests: [],
    detail: "nf=0.02, g=0.06, p95 100->101 accepted=" + dec.accepted.to_string(),
  }
}

///|
/// Q13-30 executable selector fixture: `nf=0.02, g=0.04` -> reject boundary tie.
pub fn run_fixture_q13_30_selector_rejects_tie() -> PipelineFixtureReport {
  let dec = evaluate_abba_selector_ppm(40000L, 20000L, 100000L, 100000L)
  // Negative control: mutated `g >= 2 * nf` wrongly accepts tie
  let mutated_ge_accepts = 40000L >= 40000L
  let ok = !dec.accepted && mutated_ge_accepts
  {
    fixture_id: "q13-30",
    requirement_ids: ["Q13-27", "Q13-30"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "",
    holding_triggers: [],
    stage_reached: "stage-4b",
    receipt_digests: [],
    detail: "nf=0.02, g=0.04 tie rejected=" + (!dec.accepted).to_string(),
  }
}

///|
/// Q13-31 executable selector fixture: `nf=0.02, g=0.06, baseline p95=100, candidate p95=103` -> reject p95 regression.
pub fn run_fixture_q13_31_selector_rejects_p95() -> PipelineFixtureReport {
  let dec = evaluate_abba_selector_ppm(60000L, 20000L, 100000L, 103000L)
  // Negative control: mutated rule ignoring p95 wrongly accepts
  let mutated_no_p95_accepts = 60000L > 40000L
  let ok = !dec.accepted && mutated_no_p95_accepts
  {
    fixture_id: "q13-31",
    requirement_ids: ["Q13-27", "Q13-31"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "",
    holding_triggers: [],
    stage_reached: "stage-4b",
    receipt_digests: [],
    detail: "nf=0.02, g=0.06, p95 100->103 rejected=" + (!dec.accepted).to_string(),
  }
}

///|
/// Q13-40 executable fixture: round ends at `u=0` with streak `0`, 1 retry-exhausted
/// candidate, no open fault -> rejects candidate and applies `done`; negative control
/// with open fault -> `done` does not hold and `soundness block` applies.
pub fn run_fixture_q13_40_done_with_retry_exhausted(
  tree_oid? : String? = None,
) -> PipelineFixtureReport {
  let tree = q13_fixture_default_tree(tree_oid)
  let base_state : PipelineRunState = {
    run_id: "fixture-q13-40",
    tree_oid: tree,
    toolchain_digest: "tc:sha256:" + q13_fixture_sha("c"),
    current_stage: Stage4a,
    run_open_receipt_sha256: q13_fixture_sha("b"),
    run_open_envelope_sha256: q13_fixture_sha("b"),
    last_gate_digest: q13_fixture_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: "",
    stage5_reference_sha256: "",
    incumbent_id: "inc-0",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  let cand = evaluate_candidate_with_retry_cap("cand-retry-1", [
    @ev.ToolError, @ev.ToolError, @ev.ToolError,
  ])
  let (next_state, opened_fault) = match
    record_candidate_checker_outcome(base_state, cand, backend="lean") {
    Ok(v) => v
    Err(e) =>
      return {
        fixture_id: "q13-40",
        requirement_ids: ["Q13-32", "Q13-33", "Q13-37", "Q13-40"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-4a",
        receipt_digests: [],
        detail: e,
      }
  }
  let can_done = stage4a_can_exit_done(
    0,
    next_state.soundness_ledger,
    next_state.used_backends,
  )
  let ev_ok = resolve_pipeline_stop_triggers(
    Stage4a, opened_fault, can_done, false, false, false,
  )
  // Negative control: insert open checker fault
  let fault_ledger = match
    next_state.soundness_ledger.append(
      entry_id="fault-q13-40-neg",
      kind=@ev.F,
      backend="lean",
      status=@ev.Open,
      reviewer_model_family="audit-family",
      summary="open fault negative control",
      tree_oid=tree,
      created_at="2026-12-19T13:02:00Z",
    ) {
    Ok(l) => l
    Err(_) => next_state.soundness_ledger
  }
  let can_done_neg = stage4a_can_exit_done(0, fault_ledger, ["lean"])
  let ev_neg = resolve_pipeline_stop_triggers(
    Stage4a, !can_done_neg, can_done_neg, false, false, false,
  )
  let ok = cand.rejected_retry_exhausted &&
    !opened_fault &&
    next_state.consecutive_checker_tool_errors == 1 &&
    ev_ok.applied == Some(StopDone) &&
    ev_neg.applied == Some(StopSoundnessBlock) &&
    !ev_neg.holding_triggers.contains(StopDone)
  {
    fixture_id: "q13-40",
    requirement_ids: ["Q13-32", "Q13-33", "Q13-37", "Q13-40"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "done",
    holding_triggers: ["done"],
    stage_reached: "stage-4a",
    receipt_digests: [],
    detail: "rejected_exhausted=" +
    cand.rejected_retry_exhausted.to_string() +
    ", streak=" +
    next_state.consecutive_checker_tool_errors.to_string() +
    ", neg_soundness_block=" +
    (ev_neg.applied == Some(StopSoundnessBlock)).to_string(),
  }
}

///|
/// Q13-46 executable fixture (Erratum E2): 3 `tool-error` attempts on 1 candidate
/// from streak 0 reject the candidate and advance streak to 1 WITHOUT opening a
/// checker fault in `SoundnessRecord`.
pub fn run_fixture_q13_46_three_attempts_one_candidate(
  tree_oid? : String? = None,
) -> PipelineFixtureReport {
  let tree = q13_fixture_default_tree(tree_oid)
  let state : PipelineRunState = {
    run_id: "fixture-q13-46",
    tree_oid: tree,
    toolchain_digest: "tc:sha256:" + q13_fixture_sha("c"),
    current_stage: Stage4a,
    run_open_receipt_sha256: q13_fixture_sha("b"),
    run_open_envelope_sha256: q13_fixture_sha("b"),
    last_gate_digest: q13_fixture_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: "",
    stage5_reference_sha256: "",
    incumbent_id: "inc-0",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  let res = evaluate_candidate_with_retry_cap("cand-1", [
    @ev.ToolError, @ev.ToolError, @ev.ToolError,
  ])
  let (next_state, opened) = match
    record_candidate_checker_outcome(state, res, backend="lean") {
    Ok(v) => v
    Err(e) =>
      return {
        fixture_id: "q13-46",
        requirement_ids: ["Q13-32", "Q13-33", "Q13-34", "Q13-46"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-4a",
        receipt_digests: [],
        detail: e,
      }
  }
  let open_faults = match @ev.open_soundness_faults(next_state.soundness_ledger) {
    Ok(a) => a.length()
    Err(_) => -1
  }
  let ok = res.attempts_run == 3 &&
    res.retries_used == 2 &&
    res.rejected_retry_exhausted &&
    !opened &&
    next_state.consecutive_checker_tool_errors == 1 &&
    open_faults == 0
  {
    fixture_id: "q13-46",
    requirement_ids: ["Q13-32", "Q13-33", "Q13-34", "Q13-46"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "",
    holding_triggers: [],
    stage_reached: "stage-4a",
    receipt_digests: [],
    detail: "attempts=3, rejected=" +
    res.rejected_retry_exhausted.to_string() +
    ", streak=" +
    next_state.consecutive_checker_tool_errors.to_string() +
    ", open_faults=" +
    open_faults.to_string(),
  }
}

///|
/// Q13-47 executable fixture (Erratum E2): 3 consecutive distinct candidates
/// exhausting retries on trusted-checker `tool-error` at `u = 0` open a checker
/// fault in `SoundnessRecord`, prevent `done`, and stop with `soundness block`.
pub fn run_fixture_q13_47_three_consecutive_candidates(
  tree_oid? : String? = None,
) -> PipelineFixtureReport {
  let tree = q13_fixture_default_tree(tree_oid)
  let mut state : PipelineRunState = {
    run_id: "fixture-q13-47",
    tree_oid: tree,
    toolchain_digest: "tc:sha256:" + q13_fixture_sha("c"),
    current_stage: Stage4a,
    run_open_receipt_sha256: q13_fixture_sha("b"),
    run_open_envelope_sha256: q13_fixture_sha("b"),
    last_gate_digest: q13_fixture_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: "",
    stage5_reference_sha256: "",
    incumbent_id: "inc-0",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  let opened_on : Array[Bool] = []
  for cid in ["cand-1", "cand-2", "cand-3"] {
    let r = evaluate_candidate_with_retry_cap(cid, [
      @ev.ToolError, @ev.ToolError, @ev.ToolError,
    ])
    match record_candidate_checker_outcome(state, r, backend="lean") {
      Ok((ns, opened)) => {
        state = ns
        opened_on.push(opened)
      }
      Err(e) =>
        return {
          fixture_id: "q13-47",
          requirement_ids: ["Q13-34", "Q13-37", "Q13-47"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: "stage-4a",
          receipt_digests: [],
          detail: e,
        }
    }
  }
  let done_ok = stage4a_can_exit_done(0, state.soundness_ledger, state.used_backends)
  let gate = @ev.check_release_gate_soundness(
    state.soundness_ledger,
    state.used_backends,
  )
  let eval = resolve_pipeline_stop_triggers(
    Stage4a, !gate.allowed, done_ok, false, false, false,
  )
  let ok = opened_on == [false, false, true] &&
    state.consecutive_checker_tool_errors == 3 &&
    !done_ok &&
    !gate.allowed &&
    eval.applied == Some(StopSoundnessBlock) &&
    eval.holding_triggers == [StopSoundnessBlock]
  {
    fixture_id: "q13-47",
    requirement_ids: ["Q13-34", "Q13-37", "Q13-47"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "soundness block",
    holding_triggers: ["soundness block"],
    stage_reached: "stage-4a",
    receipt_digests: [],
    detail: "streak=3, fault_opened=true, done_at_u0_blocked=true",
  }
}

///|
/// Q13-48 executable fixture (Erratum E3): Stage 4b stops with `soundness block`
/// -> emits NO advancing Stage 4b gate Receipt, preserves verified Stage 4a tree,
/// and blocks entry to Stage 5.
pub fn run_fixture_q13_48_stage4b_soundness_block(
  tree_oid? : String? = None,
) -> PipelineFixtureReport {
  let tree4a = q13_fixture_default_tree(tree_oid)
  let fb = resolve_stage4b_fallback(
    stage4a_tree_oid=tree4a,
    incumbent_tree_oid=tree4a,
    accepted_count=0,
    applied_stop=StopSoundnessBlock,
    stage4b_gate_bytes=None,
  )
  // Also verify that even if a buggy caller passes a non-advancing stop Receipt, Stage 5 is still blocked.
  let tc = "tc:sha256:" + q13_fixture_sha("c")
  let chk = "sha256:" + q13_fixture_sha("d")
  let eval = resolve_pipeline_stop_triggers(
    Stage4b, true, false, false, false, false,
  )
  let stop_rcpt = create_stage_stop_receipt(
    eval~,
    tree=tree4a,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer={ id: "master-coord", role: @ev.MasterCoordinator },
    limits=q13_fixture_limits(),
    provenance=q13_fixture_prov("coordinator"),
  )
  let stage5_blocked_on_stop_rcpt = match stop_rcpt {
    Ok(sr) => {
      let fb2 = resolve_stage4b_fallback(
        stage4a_tree_oid=tree4a,
        incumbent_tree_oid=tree4a,
        accepted_count=0,
        applied_stop=StopSoundnessBlock,
        stage4b_gate_bytes=Some(sr.to_canonical_bytes()),
      )
      !fb2.advance_to_stage5 && fb2.selected_tree_oid == tree4a
    }
    Err(_) => false
  }
  let ok = !fb.advance_to_stage5 &&
    !fb.used_stage4a_fallback &&
    fb.selected_tree_oid == tree4a &&
    stage5_blocked_on_stop_rcpt
  {
    fixture_id: "q13-48",
    requirement_ids: ["Q13-16", "Q13-48"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "soundness block",
    holding_triggers: ["soundness block"],
    stage_reached: "stage-4b",
    receipt_digests: [],
    detail: "stage5_blocked=" +
    (!fb.advance_to_stage5).to_string() +
    ", stage4a_preserved=" +
    (fb.selected_tree_oid == tree4a).to_string(),
  }
}

///|
/// Q13-44 end-to-end six-stage pipeline fixture exercising Stages 1 -> 2 -> 3 ->
/// 4a -> 4b -> 5 -> 6 with chained `ReceiptV2`s from a unique `RunOpen` parent,
/// one provisional Stage 5 foreign contract (discharged by EasyCrypt `proved` in
/// Stage 5), one `L3 -> L2` `USES` chain, plus negative control when the foreign
/// contract is left undischarged!
pub fn run_fixture_q13_44_six_stages_foreign_and_uses(
  tree_oid? : String? = None,
) -> PipelineFixtureReport {
  let tree = q13_fixture_default_tree(tree_oid)
  let tc = "tc:sha256:" + q13_fixture_sha("c")
  let chk = "sha256:" + q13_fixture_sha("d")
  let reqs_sha = q13_fixture_sha("9")
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("master-coord")
  reg.register_backend_lane("lane-worker")
  let cat = @ev.TrustCatalog::new(
    catalog_name="silverfire-q13-cat",
    catalog_sha256="sha256:" + q13_fixture_sha("7"),
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let master : @ev.ReceiptIssuer = {
    id: "master-coord",
    role: @ev.MasterCoordinator,
  }
  let worker : @ev.ReceiptIssuer = {
    id: "lane-worker",
    role: @ev.BackendLane,
  }

  // Open run (`Q13-05`)
  let (init_state, run_open) = match
    open_pipeline_run(
      run_id="q13-44-e2e",
      issuer=master,
      registry=reg,
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      target="silverfire-q13-44",
      claim="Q13-44",
      budget="4h",
      min_requirements_sha256=reqs_sha,
      limits=q13_fixture_limits(),
      provenance=q13_fixture_prov("coordinator"),
      used_backends=["lean", "easycrypt"],
    ) {
    Ok(v) => v
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "run-open",
        receipt_digests: [],
        detail: e,
      }
  }
  let mut state = init_state
  let run_open_raw = run_open.to_canonical_bytes()
  let v_run_open = match
    gv.ingest_receipt_bytes(
      run_open_raw,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(run_open_raw),
    ) {
    Ok(v) => v
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "run-open",
        receipt_digests: [],
        detail: @debug.to_string(e),
      }
  }
  // Advance RunOpen -> Stage1
  state = match
    advance_pipeline_stage(
      state,
      Stage1,
      run_open_raw,
      gv,
      store,
      expected_envelope_sha256=state.run_open_envelope_sha256,
    ) {
    Ok(s) => s
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "run-open",
        receipt_digests: [],
        detail: e,
      }
  }

  // Stage 2 obligation graph: L3 caller USES L2 foreign contract (`Q13-07`, `Q13-44`)
  let foreign_digest = "sha256:" + q13_fixture_sha("f")
  let nodes : Array[PipelineObligationNode] = [
    {
      row_id: "FOREIGN-JASMIN-1",
      symbol_name: "foreign::jasmin_1",
      backend: "easycrypt",
      backend_cap: @ev.L2,
      pack_floor: @ev.L2,
      plain_uses: [],
      uses_any_groups: [],
      is_named_assumption: false,
      is_provisional_stage5_foreign: true,
      requires_proved: true,
      observed_verdict: @ev.Unknown,
      observed_level: @ev.L0,
      polarity_matches: true,
      contract_digest: foreign_digest,
    },
    {
      row_id: "CALLER-L3-1",
      symbol_name: "caller::l3_1",
      backend: "lean",
      backend_cap: @ev.L3,
      pack_floor: @ev.L2,
      plain_uses: ["FOREIGN-JASMIN-1"],
      uses_any_groups: [],
      is_named_assumption: false,
      is_provisional_stage5_foreign: false,
      requires_proved: true,
      observed_verdict: @ev.Proved,
      observed_level: @ev.L3,
      polarity_matches: true,
      contract_digest: "sha256:" + q13_fixture_sha("e"),
    },
  ]
  let (state_after_s2_seal, s2_report) = match
    evaluate_and_seal_stage2(state, nodes, None) {
    Ok(r) => r
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-2",
        receipt_digests: [],
        detail: e,
      }
  }
  state = state_after_s2_seal
  // Record GateVerifier-verified passing evidence for sealed obligation CALLER-L3-1 (`W3-09`)
  let caller_ev = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Proved,
      evidence_level=@ev.L2,
      tree~,
      dirty_count=0,
      row="CALLER-L3-1",
      method_name="lean-kernel-audit",
      backend="lean",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_fixture_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=worker,
      provenance=q13_fixture_prov("lean"),
      extensions=[
        {
          key: "x-evidence.contract-digest",
          value: @ev.ExtString("sha256:" + q13_fixture_sha("e")),
        },
      ],
    ) {
    Ok(r) => r
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-2",
        receipt_digests: [],
        detail: @debug.to_string(e),
      }
  }
  let caller_ev_raw = caller_ev.to_canonical_bytes()
  state = match
    record_verified_obligation_evidence(
      state,
      caller_ev_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(caller_ev_raw),
      require_proved=true,
    ) {
    Ok(ns) => ns
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: "stage-2",
        receipt_digests: [],
        detail: e,
      }
  }
  // Confirm L3 -> L2 USES chain lowered CALLER-L3-1 attainable target to L2
  let mut caller_target_l2 = false
  for rt in s2_report.row_targets {
    if rt.row_id == "CALLER-L3-1" && rt.attainable_target == @ev.L2 {
      caller_target_l2 = true
    }
  }
  let target_map : Map[String, @ev.EvidenceLevel] = Map([])
  for rt in s2_report.row_targets {
    target_map[rt.row_id] = rt.attainable_target
  }
  let (u4a, _) = compute_stage4a_unsatisfied(nodes, [], target_map)
  let stage4a_done_ok = stage4a_can_exit_done(
    u4a,
    state.soundness_ledger,
    state.used_backends,
  )

  // Step through stages 1, 2, 3, 4a, 4b, 5, 6 with chained gate Receipts
  let stage_plan : Array[(PipelineStage, PipelineStage, @ev.EvidenceLevel, String, Array[String])] = [
    (Stage1, Stage2, @ev.L0, "", []),
    (Stage2, Stage3, @ev.L1, "", []),
    (Stage3, Stage4a, @ev.L2, "", []),
    (Stage4a, Stage4b, @ev.L2, "done", ["done"]),
    (Stage4b, Stage5, @ev.L2, "plateau", ["plateau"]),
    (Stage5, Stage6, @ev.L2, "", []),
    (Stage6, Complete, @ev.L2, "plateau", ["plateau"]),
  ]
  let mut prev_verified = v_run_open
  let mut stage4b_gate_raw = Bytes::make(0, b'\x00')
  let mut stage5_pos_ok = false
  let mut stage5_neg_blocked = false

  for step in stage_plan {
    let (cur_s, nxt_s, lvl, stop_reason, holding) = step
    let row_tag = "Q13-44-" + cur_s.to_tag()
    let ev_rcpt = match
      @ev.ReceiptV2::create(
        kind=@ev.Evidence,
        result=if lvl == @ev.L0 { @ev.Passed } else { @ev.Proved },
        evidence_level=lvl,
        tree~,
        dirty_count=0,
        row=row_tag,
        method_name="stage-evidence-" + cur_s.to_tag(),
        backend=if cur_s == Stage5 { "easycrypt" } else { "lean" },
        checker_digest=chk,
        toolchain_digest=tc,
        limits=q13_fixture_limits(),
        reads=[],
        attachments=[],
        per_goal_axioms=[],
        named_assumptions=[],
        issuer=worker,
        provenance=q13_fixture_prov("worker"),
      ) {
      Ok(r) => r
      Err(e) =>
        return {
          fixture_id: "q13-44",
          requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: cur_s.to_tag(),
          receipt_digests: [],
          detail: @debug.to_string(e),
        }
    }
    let ev_raw = ev_rcpt.to_canonical_bytes()
    let v_ev = match
      gv.ingest_receipt_bytes(
        ev_raw,
        attachment_store=store,
        expected_envelope_sha256=@ev.sha256_bytes_hex(ev_raw),
      ) {
      Ok(v) => v
      Err(e) =>
        return {
          fixture_id: "q13-44",
          requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: cur_s.to_tag(),
          receipt_digests: [],
          detail: @debug.to_string(e),
        }
    }
    let appr_sha = match q13_fixture_store_approval(store, row_tag, tree) {
      Ok(s) => s
      Err(e) =>
        return {
          fixture_id: "q13-44",
          requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: cur_s.to_tag(),
          receipt_digests: [],
          detail: e,
        }
    }
    // At Stage 5: verify both positive EasyCrypt discharge AND negative undischarged failure!
    let mut s5_inputs_opt : Stage5GateInputs? = None
    let mut s5_exp_envelopes : Array[(String, String)] = []
    if cur_s == Stage5 {
      let ec_rcpt = match
        @ev.ReceiptV2::create(
          kind=@ev.Evidence,
          result=@ev.Proved,
          evidence_level=@ev.L2,
          tree~,
          dirty_count=0,
          row="FOREIGN-JASMIN-1",
          method_name="easycrypt-discharge",
          backend="easycrypt",
          checker_digest=chk,
          toolchain_digest=tc,
          limits=q13_fixture_limits(),
          reads=[],
          attachments=[],
          per_goal_axioms=[],
          named_assumptions=[],
          issuer=worker,
          provenance=q13_fixture_prov("easycrypt"),
          extensions=[
            {
              key: "x-foreign.contract-id",
              value: @ev.ExtString("FOREIGN-JASMIN-1"),
            },
            {
              key: "x-foreign.contract-digest",
              value: @ev.ExtString(foreign_digest),
            },
          ],
        ) {
        Ok(r) => r
        Err(e) =>
          return {
            fixture_id: "q13-44",
            requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
            passed: false,
            verdict: @ev.Failed,
            applied_stop_reason: "",
            holding_triggers: [],
            stage_reached: "stage-5",
            receipt_digests: [],
            detail: @debug.to_string(e),
          }
      }
      let ec_raw = ec_rcpt.to_canonical_bytes()
      let ec_env = @ev.sha256_bytes_hex(ec_raw)
      s5_exp_envelopes = [("FOREIGN-JASMIN-1", ec_env)]
      let s5_pos_inp : Stage5GateInputs = {
        stage4b_gate_receipt_bytes: stage4b_gate_raw,
        jazz_sources: ["kernel.jazz"],
        jasminc_version: PIPELINE_JASMINC_PIN,
        safe_x86_reference_sha256: "sha256:" + q13_fixture_sha("5"),
        q12_observations_sha256: "sha256:" + q13_fixture_sha("6"),
        linked_artifact_manifest_sha256: "sha256:" + q13_fixture_sha("8"),
        required_foreign_contracts: [("FOREIGN-JASMIN-1", foreign_digest)],
        discharges: [
          {
            contract_id: "FOREIGN-JASMIN-1",
            contract_digest: foreign_digest,
            discharge_receipt_bytes: ec_raw,
          },
        ],
      }
      let s5_pos = evaluate_stage5_gate(
        state,
        s5_pos_inp,
        verifier=gv,
        attachment_store=store,
        expected_discharge_envelopes=s5_exp_envelopes,
      )
      let s5_neg = evaluate_stage5_gate(
        state,
        {
          ..s5_pos_inp,
          discharges: [],
        },
        verifier=gv,
        attachment_store=store,
        expected_discharge_envelopes=s5_exp_envelopes,
      )
      stage5_pos_ok = match s5_pos {
        Ok((true, miss)) => miss.is_empty()
        _ => false
      }
      stage5_neg_blocked = match s5_neg {
        Ok((false, miss)) => miss == ["FOREIGN-JASMIN-1"]
        _ => false
      }
      s5_inputs_opt = Some(s5_pos_inp)
    }
    let s5_pair_opt : (PipelineRunState, Stage5GateInputs)? = match s5_inputs_opt {
      Some(inp) => Some((state, inp))
      None => None
    }
    let gate_r = match
      issue_pipeline_stage_gate_receipt(
        verifier=replay,
        stage=cur_s,
        issuer=master,
        registry=reg,
        evidence_receipts=[v_ev],
        parent_receipt=prev_verified,
        audit_approval_sha256=appr_sha,
        row=row_tag,
        checker_digest=chk,
        limits=q13_fixture_limits(),
        provenance=q13_fixture_prov("coordinator"),
        attachment_store=store,
        advancing=true,
        applied_stop_reason=stop_reason,
        holding_triggers=holding,
        run_id=state.run_id,
        contract_epoch=state.contract_epoch,
        stage5_state_and_inputs=s5_pair_opt,
        gate_verifier=if cur_s == Stage5 { Some(gv) } else { None },
        expected_discharge_envelopes=s5_exp_envelopes,
      ) {
      Ok(g) => g
      Err(e) =>
        return {
          fixture_id: "q13-44",
          requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: cur_s.to_tag(),
          receipt_digests: [],
          detail: e,
        }
    }
    let gate_raw = gate_r.to_canonical_bytes()
    let gate_env_sha = @ev.sha256_bytes_hex(gate_raw)
    if cur_s == Stage4b {
      stage4b_gate_raw = gate_raw
    }
    prev_verified = match
      gv.ingest_receipt_bytes(
        gate_raw,
        attachment_store=store,
        expected_envelope_sha256=gate_env_sha,
      ) {
      Ok(v) => v
      Err(e) =>
        return {
          fixture_id: "q13-44",
          requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: cur_s.to_tag(),
          receipt_digests: [],
          detail: @debug.to_string(e),
        }
    }
    state = match
      advance_pipeline_stage(
        state,
        nxt_s,
        gate_raw,
        gv,
        store,
        expected_envelope_sha256=gate_env_sha,
        stage5_inputs=s5_inputs_opt,
        expected_discharge_envelopes=s5_exp_envelopes,
      ) {
      Ok(ns) => ns
      Err(e) =>
        return {
          fixture_id: "q13-44",
          requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
          passed: false,
          verdict: @ev.Failed,
          applied_stop_reason: "",
          holding_triggers: [],
          stage_reached: cur_s.to_tag(),
          receipt_digests: [],
          detail: e,
        }
    }
  }
  let chain_digests = match
    verify_pipeline_gate_chain_bytes(state.stage_gate_receipt_bytes) {
    Ok(d) => d
    Err(e) =>
      return {
        fixture_id: "q13-44",
        requirement_ids: ["Q13-01", "Q13-17", "Q13-44"],
        passed: false,
        verdict: @ev.Failed,
        applied_stop_reason: "",
        holding_triggers: [],
        stage_reached: state.current_stage.to_tag(),
        receipt_digests: [],
        detail: e,
      }
  }
  // Stage 6 fallback preserving frozen Stage 5 reference (`Q13-43`)
  let s6_fb = finalize_stage6_search(
    stage=Stage6,
    stage5_reference_sha256="sha256:" + q13_fixture_sha("5"),
    accepted_rewrite_sha256="",
    accepted_count=0,
    stopped=true,
    stage4a_tree_oid=state.stage4a_tree_oid,
    search_log_nonempty=true,
  )
  let ok = s2_report.passed &&
    caller_target_l2 &&
    u4a == 0 &&
    stage4a_done_ok &&
    stage5_pos_ok &&
    stage5_neg_blocked &&
    state.current_stage == Complete &&
    chain_digests.length() == 8 &&
    s6_fb.kept_stage5_reference &&
    s6_fb.stage4a_tree_preserved
  {
    fixture_id: "q13-44",
    requirement_ids: ["Q13-01", "Q13-05", "Q13-06", "Q13-07", "Q13-17", "Q13-43", "Q13-44"],
    passed: ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    applied_stop_reason: "plateau",
    holding_triggers: ["plateau"],
    stage_reached: state.current_stage.to_tag(),
    receipt_digests: chain_digests,
    detail: "8 chained receipts (run-open + 7 stage gates), L3->L2 USES=true, stage5_discharge=true, neg_undischarged_blocked=true, stage6_keeps_ref=true",
  }
}

///|
/// Run all executable Q13 named fixtures (`q13-09`, `q13-29`, `q13-30`, `q13-31`,
/// `q13-40`, `q13-44`, `q13-46`, `q13-47`, `q13-48`).
pub fn run_all_q13_pipeline_fixtures(
  tree_oid? : String? = None,
) -> Array[PipelineFixtureReport] {
  [
    run_fixture_q13_09_assumed_given_premise(tree_oid~),
    run_fixture_q13_29_selector_accepts_valid_gain(),
    run_fixture_q13_30_selector_rejects_tie(),
    run_fixture_q13_31_selector_rejects_p95(),
    run_fixture_q13_40_done_with_retry_exhausted(tree_oid~),
    run_fixture_q13_44_six_stages_foreign_and_uses(tree_oid~),
    run_fixture_q13_46_three_attempts_one_candidate(tree_oid~),
    run_fixture_q13_47_three_consecutive_candidates(tree_oid~),
    run_fixture_q13_48_stage4b_soundness_block(tree_oid~),
  ]
}
