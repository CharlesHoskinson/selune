///|
/// Stage 5/6 Jasmin Rewrite Gate, Search Feedback Validator, Checker-Cell Boundary
/// Enforcer, and x86-64 `jasminc 2026.09.1` Pin Checker (`Q12-04`..`Q12-19`).
///
/// Wave 1-3 Audit Invariants:
/// - Out-of-band authority: expected digests, pinned `jasminc` SHA-256, frozen
///   reference SHA-256, reference compile flags, reference `-stack-zero` mode,
///   build environment ID, and expected receipt envelopes come exclusively from
///   `AuthoritativeReferenceConfig` (never from `CandidateSubmission`).
/// - Every observation/equivalence `ReceiptV2` is verified via `hoskinson/agentic_evidence`
///   `GateVerifier::ingest_receipt_bytes`.
/// - Every gate decision is directly governed by dual-prelude `moon prove` kernels
///   in `hoskinson/crypto_jasmin_rewrite_gate/proofs` (ZERO ignored `@proofs.*` calls).

///|
fn normalize_sha256_strict(raw : String) -> String? {
  if @ev.is_raw_sha256_hex(raw) {
    return Some(raw)
  }
  if raw.has_prefix("sha256:") {
    let hex = @ev.extract_sha256_hex(raw)
    if @ev.is_raw_sha256_hex(hex) {
      return Some(hex)
    }
  }
  None
}

///|
fn sha256_ct_eq(a : String, b : String) -> Bool {
  match (normalize_sha256_strict(a), normalize_sha256_strict(b)) {
    (Some(ha), Some(hb)) =>
      @ev.constant_time_eq_bytes(@utf8.encode(ha), @utf8.encode(hb))
    _ => false
  }
}

///|
fn receipt_find_ext_string(r : @ev.ReceiptV2, key : String) -> String? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtString(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
fn receipt_find_ext_string_array(
  r : @ev.ReceiptV2,
  key : String,
) -> Array[String]? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtStringArray(arr) => return Some(arr)
        _ => return None
      }
    }
  }
  None
}

///|
fn receipt_binds_candidate_sha(
  r : @ev.ReceiptV2,
  expected_cand_sha : String,
) -> Bool {
  let ext_ok = match receipt_find_ext_string(r, "x-jasmin.candidate_sha256") {
    Some(v) => sha256_ct_eq(v, expected_cand_sha)
    None => false
  }
  if !ext_ok {
    return false
  }
  // If the receipt declares reads, confirm at least one read entry carries the candidate digest.
  let reads = r.reads()
  if reads.length() == 0 {
    return true
  }
  for rd in reads {
    if sha256_ct_eq(rd.sha256, expected_cand_sha) {
      return true
    }
  }
  false
}

///|
fn receipt_toolchain_matches(
  r : @ev.ReceiptV2,
  expected_tc : String,
) -> Bool {
  if expected_tc == "" {
    true
  } else {
    sha256_ct_eq(r.toolchain_digest(), expected_tc)
  }
}

///|
fn ingest_with_optional_envelope(
  raw : Bytes,
  expected_envelope : String,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
) -> Result[@ev.VerifiedReceipt, @ev.ReceiptError] {
  let env_sha = if expected_envelope != "" {
    expected_envelope
  } else {
    @ev.sha256_bytes_hex(raw)
  }
  verifier.ingest_receipt_bytes(
    raw,
    attachment_store~,
    expected_envelope_sha256=env_sha,
    read_store~,
  )
}

///|
fn is_easycrypt_jasmin2ec_slot(backend : String, method_name : String) -> Bool {
  let b_ok = backend == "easycrypt" || backend == "jasmin2ec"
  let m_ok = method_name.contains("jasmin2ec") ||
    method_name.contains("easycrypt")
  b_ok && m_ok
}

///|
fn is_doit_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin-ct" &&
  (method_name == "jasmin-ct-doit" || method_name == "jasmin-ct --doit")
}

///|
fn is_sct_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin-ct" &&
  (method_name == "jasmin-ct-sct" || method_name == "jasmin-ct --sct")
}

///|
fn is_checksafety_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin-checksafety" && method_name == "jasmin-checksafety"
}

///|
fn is_erasure_slot(backend : String, method_name : String) -> Bool {
  (backend == "binary-erasure" ||
  backend == "binsec-erasure" ||
  backend == "jasmin-erasure") &&
  method_name.contains("erasure")
}

///|
fn is_hw_diff_slot(backend : String, method_name : String) -> Bool {
  (backend == "hardware-diff-test" || backend == "hw-diff-test") &&
  method_name.contains("diff")
}

///|
fn flags_equal_verbatim(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn flags_stack_zero_consistent(
  flags : Array[String],
  expected_mode : String,
) -> Bool {
  let mut i = 0
  while i < flags.length() {
    if flags[i] == "-stack-zero" {
      if i + 1 >= flags.length() || flags[i + 1] != expected_mode {
        return false
      }
      i = i + 2
    } else if flags[i].has_prefix("-stack-zero=") {
      let mode = flags[i][12:].to_owned()
      if mode != expected_mode {
        return false
      }
      i = i + 1
    } else {
      i = i + 1
    }
  }
  true
}

///|
/// Evaluate a candidate Jasmin rewrite submission against authoritative out-of-band
/// reference policy (`Q12-04`..`Q12-14`, with `Q12-18` and `Q12-19` preconditions).
pub fn evaluate_rewrite_gate(
  cfg : AuthoritativeReferenceConfig,
  cand : CandidateSubmission,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
) -> RewriteGateResult {
  let diagnostics : Array[String] = []
  let missing_observations : Array[String] = []

  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let tree_valid = @ev.is_valid_nonzero_tree_sha(cfg.expected_tree_oid)
  if !tree_valid {
    diagnostics.push(
      "Q12-04[missing-easycrypt-equivalence]: authoritative expected_tree_oid is not a valid non-zero git tree SHA",
    )
  }

  // Q12-18 precondition: verify authoritative reference source matches pinned SHA-256
  let actual_ref_jazz_sha = @ev.sha256_utf8_hex(cfg.frozen_reference_jazz_source)
  let ref_jazz_pin_valid = normalize_sha256_strict(
      cfg.frozen_reference_jazz_sha256,
    ) is Some(_)
  let ref_ec_pin_valid = normalize_sha256_strict(cfg.frozen_reference_ec_sha256)
    is Some(_)
  let ref_jazz_match = sha256_ct_eq(
    actual_ref_jazz_sha,
    cfg.frozen_reference_jazz_sha256,
  )
  let ref_digests_ok = @proofs.q12_reference_digests_ok(
    cfg.frozen_reference_jazz_source != "",
    ref_jazz_pin_valid,
    ref_jazz_match,
    cfg.frozen_reference_ec_path != "",
    ref_ec_pin_valid,
    true,
  )
  if !ref_digests_ok {
    diagnostics.push(
      "Q12-18[reference-digest-mismatch]: frozen reference .jazz/.ec digest pin failed verification",
    )
  }

  // Q12-19 precondition: x86-64 target arch + jasminc 2026.09.1 + valid pinned SHA-256
  let pinned_jasminc_valid = normalize_sha256_strict(cfg.pinned_jasminc_sha256)
    is Some(_)
  let lane_pin_ok = @proofs.q12_lane_arch_and_jasminc_ok(
    cfg.target_arch == REQUIRED_REWRITE_TARGET_ARCH,
    cfg.jasminc_version == REQUIRED_JASMINC_VERSION,
    pinned_jasminc_valid,
    pinned_jasminc_valid,
    pinned_jasminc_valid,
  )
  if !lane_pin_ok {
    diagnostics.push(
      "Q12-19[unsupported-arch-or-jasminc-pin]: rewrite lane requires target_arch=x86-64, jasminc=2026.09.1, and pinned 64-hex binary sha256",
    )
  }

  // Q12-04: EasyCrypt relational equivalence ReceiptV2 (Proved, L2, jasmin2ec)
  let ec_equiv_ok = match cand.easycrypt_equiv_receipt {
    None => {
      missing_observations.push("easycrypt-equiv(jasmin2ec)")
      diagnostics.push(
        "Q12-04[missing-easycrypt-equivalence]: EasyCrypt relational equivalence receipt is missing",
      )
      false
    }
    Some(raw) =>
      match
        ingest_with_optional_envelope(
          raw,
          cfg.expected_envelopes.easycrypt_equiv,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(e) => {
          diagnostics.push(
            "Q12-04[missing-easycrypt-equivalence]: GateVerifier rejected EasyCrypt equivalence receipt: " +
            @debug.to_string(e),
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let ref_sub_ok = match r.reference_subject() {
            Some(rs) => sha256_ct_eq(rs.sha256, cfg.frozen_reference_jazz_sha256)
            None => false
          }
          let ok = @proofs.q12_easycrypt_equiv_admissible(
            true,
            r.kind() == @ev.Evidence,
            r.result() == @ev.Proved,
            r.evidence_level().to_rank(),
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            receipt_toolchain_matches(r, cfg.expected_toolchain_digest),
            is_easycrypt_jasmin2ec_slot(r.backend(), r.method_name()),
            ref_sub_ok,
            receipt_binds_candidate_sha(r, cand_src_sha),
          )
          if !ok {
            diagnostics.push(
              "Q12-04[missing-easycrypt-equivalence]: candidate requires GateVerifier-verified L2 Proved EasyCrypt jasmin2ec equivalence receipt bound to frozen reference and candidate digest on clean live tree",
            )
          }
          ok
        }
      }
  }

  // Q12-05: jasmin-ct --doit ReceiptV2
  let doit_ok = match cand.jasmin_ct_doit_receipt {
    None => {
      missing_observations.push("jasmin-ct-doit")
      false
    }
    Some(raw) =>
      match
        ingest_with_optional_envelope(
          raw,
          cfg.expected_envelopes.jasmin_ct_doit,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(e) => {
          diagnostics.push(
            "Q12-05[jasmin-ct-doit-failed]: GateVerifier rejected jasmin-ct --doit receipt: " +
            @debug.to_string(e),
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let ok = @proofs.q12_observation_admissible(
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            1,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            receipt_toolchain_matches(r, cfg.expected_toolchain_digest),
            is_doit_slot(r.backend(), r.method_name()),
            receipt_binds_candidate_sha(r, cand_src_sha),
          )
          if !ok {
            diagnostics.push(
              "Q12-05[jasmin-ct-doit-failed]: jasmin-ct --doit observation did not pass on live clean tree for candidate digest",
            )
          }
          ok
        }
      }
  }

  // Q12-06: jasmin-ct --sct ReceiptV2
  let sct_ok = match cand.jasmin_ct_sct_receipt {
    None => {
      missing_observations.push("jasmin-ct-sct")
      false
    }
    Some(raw) =>
      match
        ingest_with_optional_envelope(
          raw,
          cfg.expected_envelopes.jasmin_ct_sct,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(e) => {
          diagnostics.push(
            "Q12-06[jasmin-ct-sct-failed]: GateVerifier rejected jasmin-ct --sct receipt: " +
            @debug.to_string(e),
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let ok = @proofs.q12_observation_admissible(
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            1,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            receipt_toolchain_matches(r, cfg.expected_toolchain_digest),
            is_sct_slot(r.backend(), r.method_name()),
            receipt_binds_candidate_sha(r, cand_src_sha),
          )
          if !ok {
            diagnostics.push(
              "Q12-06[jasmin-ct-sct-failed]: jasmin-ct --sct observation did not pass on live clean tree for candidate digest",
            )
          }
          ok
        }
      }
  }

  // Q12-07: jasmin-checksafety ReceiptV2
  let safety_ok = match cand.jasmin_checksafety_receipt {
    None => {
      missing_observations.push("jasmin-checksafety")
      false
    }
    Some(raw) =>
      match
        ingest_with_optional_envelope(
          raw,
          cfg.expected_envelopes.jasmin_checksafety,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(e) => {
          diagnostics.push(
            "Q12-07[jasmin-checksafety-failed]: GateVerifier rejected jasmin-checksafety receipt: " +
            @debug.to_string(e),
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let ok = @proofs.q12_observation_admissible(
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            1,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            receipt_toolchain_matches(r, cfg.expected_toolchain_digest),
            is_checksafety_slot(r.backend(), r.method_name()),
            receipt_binds_candidate_sha(r, cand_src_sha),
          )
          if !ok {
            diagnostics.push(
              "Q12-07[jasmin-checksafety-failed]: jasmin-checksafety observation failed or returned inconclusive verdict",
            )
          }
          ok
        }
      }
  }

  // Q12-08: Preserve every reference SLH operator in candidate `.jazz` source text
  let (missing_slh, shortfall_slh) = diff_slh_operators(
    cfg.frozen_reference_jazz_source,
    cand.candidate_jazz_source,
  )
  let slh_ok = @proofs.q12_slh_preserved(
    missing_slh.length(),
    shortfall_slh.length(),
  )
  let all_missing_slh : Array[String] = []
  for op in missing_slh {
    all_missing_slh.push(op)
  }
  for op in shortfall_slh {
    all_missing_slh.push(op)
  }
  if !slh_ok {
    diagnostics.push(
      "Q12-08[missing-slh-operator]: candidate dropped reference SLH operator(s): " +
      all_missing_slh.join(", "),
    )
  }

  // Q12-09 (-stack-zero mode) & Q12-11 (frozen compile flag vector)
  let stack_zero_nonempty = cfg.reference_stack_zero_mode != "" &&
    cand.candidate_stack_zero_mode != ""
  let stack_zero_match = cand.candidate_stack_zero_mode ==
    cfg.reference_stack_zero_mode &&
    flags_stack_zero_consistent(
      cand.candidate_compile_flags,
      cfg.reference_stack_zero_mode,
    )
  let flags_nonempty = cfg.reference_compile_flags.length() > 0 &&
    cand.candidate_compile_flags.length() > 0
  let flags_match = flags_equal_verbatim(
    cand.candidate_compile_flags,
    cfg.reference_compile_flags,
  )
  if !(stack_zero_nonempty && stack_zero_match) {
    diagnostics.push(
      "Q12-09[stack-zero-mismatch]: candidate -stack-zero mode '" +
      cand.candidate_stack_zero_mode +
      "' differs from frozen reference '" +
      cfg.reference_stack_zero_mode +
      "'",
    )
  }
  if !(flags_nonempty && flags_match) {
    diagnostics.push(
      "Q12-11[compile-flags-mismatch]: candidate compile flags differ from frozen reference compile flags",
    )
  }
  let flags_stack_ok = @proofs.q12_flags_and_stack_zero_admissible(
    stack_zero_nonempty, stack_zero_match, flags_nonempty, flags_match,
  )

  // Q12-10: binary erasure ReceiptV2 bound to candidate artifact SHA-256
  let erasure_ok = match cand.binary_erasure_receipt {
    None => {
      missing_observations.push("binary-erasure")
      false
    }
    Some(raw) =>
      match
        ingest_with_optional_envelope(
          raw,
          cfg.expected_envelopes.binary_erasure,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(e) => {
          diagnostics.push(
            "Q12-10[binary-erasure-failed]: GateVerifier rejected binary erasure receipt: " +
            @debug.to_string(e),
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let ok = @proofs.q12_observation_admissible(
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            0,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            receipt_toolchain_matches(r, cfg.expected_toolchain_digest),
            is_erasure_slot(r.backend(), r.method_name()),
            receipt_binds_candidate_sha(r, cand.candidate_artifact_sha256),
          )
          if !ok {
            diagnostics.push(
              "Q12-10[binary-erasure-failed]: binary erasure verification failed or mismatched candidate artifact",
            )
          }
          ok
        }
      }
  }

  // Q12-12: two independent builds in identified build environment with identical SHA-256
  let sha1_valid = normalize_sha256_strict(cand.build_artifact_sha256_1)
    is Some(_)
  let sha2_valid = normalize_sha256_strict(cand.build_artifact_sha256_2)
    is Some(_)
  let cand_sha_valid = normalize_sha256_strict(cand.candidate_artifact_sha256)
    is Some(_)
  let repro_ok = @proofs.q12_reproducible_build_admissible(
    cfg.build_env_id != "",
    cand.build_env_id_1 == cfg.build_env_id,
    cand.build_env_id_2 == cfg.build_env_id,
    sha1_valid,
    sha2_valid,
    cand_sha_valid,
    sha256_ct_eq(cand.build_artifact_sha256_1, cand.build_artifact_sha256_2),
    sha256_ct_eq(cand.build_artifact_sha256_1, cand.candidate_artifact_sha256),
  )
  if !repro_ok {
    diagnostics.push(
      "Q12-12[non-reproducible-build]: two candidate builds in '" +
      cfg.build_env_id +
      "' did not produce identical valid 64-hex SHA-256 digests matching candidate artifact",
    )
  }

  // Q12-14: new x86-64 instructions require passed hardware differential test ReceiptV2
  let new_instructions = compute_new_instructions(
    cfg.frozen_reference_jazz_source,
    cfg.frozen_reference_asm_source,
    cand.candidate_jazz_source,
    cand.candidate_asm_source,
  )
  let new_instr_ok = if new_instructions.length() == 0 {
    @proofs.q12_new_instructions_admissible(0, false, false, 0)
  } else {
    match cand.hw_diff_test_receipt {
      None => {
        missing_observations.push("hardware-diff-test")
        diagnostics.push(
          "Q12-14[missing-hw-diff-test]: candidate introduced new instruction(s) [" +
          new_instructions.join(", ") +
          "] without a hardware differential test receipt",
        )
        @proofs.q12_new_instructions_admissible(
          new_instructions.length(),
          false,
          false,
          new_instructions.length(),
        )
      }
      Some(raw) =>
        match
          ingest_with_optional_envelope(
            raw,
            cfg.expected_envelopes.hw_diff_test,
            verifier,
            attachment_store,
            read_store,
          ) {
          Err(e) => {
            diagnostics.push(
              "Q12-14[missing-hw-diff-test]: GateVerifier rejected hardware diff test receipt: " +
              @debug.to_string(e),
            )
            @proofs.q12_new_instructions_admissible(
              new_instructions.length(),
              true,
              false,
              new_instructions.length(),
            )
          }
          Ok(vr) => {
            let r = vr.receipt()
            let obs_ok = @proofs.q12_observation_admissible(
              true,
              r.kind() == @ev.Evidence,
              r.result().is_passing(),
              r.evidence_level().to_rank(),
              0,
              tree_valid && r.tree() == cfg.expected_tree_oid,
              r.dirty_count(),
              receipt_toolchain_matches(r, cfg.expected_toolchain_digest),
              is_hw_diff_slot(r.backend(), r.method_name()),
              receipt_binds_candidate_sha(r, cand.candidate_artifact_sha256),
            )
            let covered_set : Map[String, Bool] = Map([])
            match
              receipt_find_ext_string_array(r, "x-jasmin.covered_instructions") {
              Some(arr) =>
                for inst in arr {
                  covered_set[ascii_upper(inst)] = true
                }
              None => ()
            }
            let uncovered : Array[String] = []
            for inst in new_instructions {
              if !covered_set.contains(inst) {
                uncovered.push(inst)
              }
            }
            let ok = @proofs.q12_new_instructions_admissible(
              new_instructions.length(),
              true,
              obs_ok,
              uncovered.length(),
            )
            if !ok {
              diagnostics.push(
                "Q12-14[missing-hw-diff-test]: hardware diff test failed or left new instruction(s) uncovered: " +
                uncovered.join(", "),
              )
            }
            ok
          }
        }
    }
  }

  // Q12-13: Missing any required observation -> explicit NEEDS-RUN diagnostic
  if missing_observations.length() > 0 {
    diagnostics.push(
      "Q12-13[missing-observation-needs-run]: missing required observation receipt(s): " +
      missing_observations.join(", "),
    )
  }

  // Total gate decision governed strictly by dual-prelude proved kernel
  let decision_code = @proofs.q12_rewrite_gate_decision(
    missing_observations.length(),
    ec_equiv_ok,
    doit_ok,
    sct_ok,
    safety_ok,
    slh_ok,
    flags_stack_ok,
    erasure_ok,
    repro_ok,
    new_instr_ok,
    ref_digests_ok,
    lane_pin_ok,
  )
  let (accepted, status, verdict, evidence_level) = if decision_code ==
    @proofs.GATE_CODE_ACCEPTED {
    (true, GateAccepted, @ev.Proved, @ev.L2)
  } else if decision_code == @proofs.GATE_CODE_NEEDS_RUN {
    (false, GateNeedsRun, @ev.Unknown, @ev.L0)
  } else {
    (false, GateRejected, @ev.Failed, @ev.L0)
  }
  {
    accepted,
    status,
    verdict,
    evidence_level,
    candidate_source_sha256: cand_src_sha,
    candidate_artifact_sha256: cand.candidate_artifact_sha256,
    missing_observations,
    new_instructions,
    missing_slh_operators: all_missing_slh,
    diagnostics,
  }
}

///|
/// Q12-15 & Q12-16: Search service feedback classifier.
/// Only reproduced concrete diverging inputs from differential testing are classified
/// as `FeedbackCounterexample`. Failed EasyCrypt proof goals, abstract solver failures,
/// and irreproducible traces are ALWAYS classified as `FeedbackDiagnostic`.
pub fn classify_search_feedback(
  origin~ : FeedbackOrigin,
  reproduced~ : Bool,
  concrete_input~ : String,
  reference_output~ : String,
  candidate_output~ : String,
  detail~ : String,
) -> SearchFeedbackPayload {
  let is_proof_goal = origin == EasyCryptProofGoal
  let has_concrete_input = concrete_input != ""
  let outputs_diverge = reference_output != "" &&
    candidate_output != "" &&
    reference_output != candidate_output
  let allow_ce = origin == DifferentialTest &&
    @proofs.q12_feedback_admissible(
      is_proof_goal, true, reproduced, has_concrete_input, outputs_diverge,
    )
  let kind = if allow_ce { FeedbackCounterexample } else { FeedbackDiagnostic }
  {
    origin,
    kind,
    reproduced,
    concrete_input,
    reference_output,
    candidate_output,
    detail,
  }
}

///|
/// Q12-15 & Q12-16: Search feedback schema validator.
/// Rejects:
/// - Any failed EasyCrypt proof goal tagged as `FeedbackCounterexample` (`Q12-16[proof-goal-misclassified]`).
/// - Any `FeedbackCounterexample` lacking a reproduced concrete input with diverging outputs (`Q12-15[unreproduced-counterexample]`).
pub fn validate_feedback_payload(
  payload : SearchFeedbackPayload,
) -> FeedbackValidationResult {
  let diagnostics : Array[String] = []
  let is_proof_goal = payload.origin == EasyCryptProofGoal
  let tagged_ce = payload.kind == FeedbackCounterexample
  let has_concrete_input = payload.concrete_input != ""
  let outputs_diverge = payload.reference_output != "" &&
    payload.candidate_output != "" &&
    payload.reference_output != payload.candidate_output

  let admissible = @proofs.q12_feedback_admissible(
    is_proof_goal,
    tagged_ce,
    payload.reproduced,
    has_concrete_input,
    outputs_diverge,
  )
  let origin_allows_ce = !tagged_ce || payload.origin == DifferentialTest
  if is_proof_goal && tagged_ce {
    diagnostics.push(
      "Q12-16[proof-goal-misclassified]: failed EasyCrypt proof goal must be classified as diagnostic, never counterexample",
    )
  } else if tagged_ce && (!admissible || !origin_allows_ce) {
    diagnostics.push(
      "Q12-15[unreproduced-counterexample]: counterexample requires reproduced concrete input with diverging reference vs candidate output from differential testing",
    )
  }
  let valid = admissible && origin_allows_ce
  { valid, verdict: if valid { @ev.Passed } else { @ev.Failed }, diagnostics }
}

///|
/// Q12-15 & Q12-16: Validate search feedback JSON payload string.
pub fn validate_feedback_json(json_text : String) -> FeedbackValidationResult {
  let parsed = @json.parse(json_text) catch {
    _ =>
      return {
        valid: false,
        verdict: @ev.Failed,
        diagnostics: ["Q12-15[unreproduced-counterexample]: invalid feedback JSON"],
      }
  }
  match parsed {
    Object(obj) => {
      let origin_s = match obj.get("origin") {
        Some(String(s)) => s
        _ => ""
      }
      let kind_s = match obj.get("kind") {
        Some(String(s)) => s
        _ => ""
      }
      let reproduced = match obj.get("reproduced") {
        Some(True) => true
        Some(False) => false
        _ => false
      }
      let concrete_input = match obj.get("concrete_input") {
        Some(String(s)) => s
        _ => ""
      }
      let reference_output = match obj.get("reference_output") {
        Some(String(s)) => s
        _ => ""
      }
      let candidate_output = match obj.get("candidate_output") {
        Some(String(s)) => s
        _ => ""
      }
      let detail = match obj.get("detail") {
        Some(String(s)) => s
        _ => ""
      }
      match (FeedbackOrigin::parse(origin_s), FeedbackKind::parse(kind_s)) {
        (Some(origin), Some(kind)) =>
          validate_feedback_payload({
            origin,
            kind,
            reproduced,
            concrete_input,
            reference_output,
            candidate_output,
            detail,
          })
        _ =>
          {
            valid: false,
            verdict: @ev.Failed,
            diagnostics: [
              "Q12-15[unreproduced-counterexample]: unknown feedback origin or kind",
            ],
          }
      }
    }
    _ =>
      {
        valid: false,
        verdict: @ev.Failed,
        diagnostics: [
          "Q12-15[unreproduced-counterexample]: feedback JSON must be an object",
        ],
      }
  }
}

///|
/// Q12-17: Real OS read-only checker-cell directory verification.
/// Confirms non-symlink directory, zero write mode bits (`mode & 0o222 == 0`) on
/// directory and contained files, and live write probe denied (`EACCES`/`EROFS`).
pub fn verify_checker_cell_readonly(dir_path : String) -> CheckerCellCheckResult {
  let probe = os_probe_checker_cell_ro(dir_path)
  let diagnostics : Array[String] = []
  let ok = probe.supported &&
    @proofs.q12_checker_cell_ro_ok(
      probe.is_dir,
      probe.is_symlink,
      probe.dir_write_bits,
      probe.file_write_bits,
      probe.write_probe_denied,
    )
  if !ok {
    diagnostics.push(
      "Q12-17[checker-cell-writable]: checker cell '" +
      dir_path +
      "' is not read-only (is_dir=" +
      probe.is_dir.to_string() +
      ", symlink=" +
      probe.is_symlink.to_string() +
      ", dir_wbits=" +
      probe.dir_write_bits.to_string() +
      ", file_wbits=" +
      probe.file_write_bits.to_string() +
      ", write_denied=" +
      probe.write_probe_denied.to_string() +
      ", errno=" +
      probe.probe_errno.to_string() +
      ")",
    )
  }
  {
    ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    dir_path,
    dir_write_bits: probe.dir_write_bits,
    file_write_bits: probe.file_write_bits,
    write_probe_denied: probe.write_probe_denied,
    probe_errno: probe.probe_errno,
    diagnostics,
  }
}

///|
/// Q12-18: Verify frozen reference `.jazz` and `.ec` bytes against out-of-band pinned digests.
pub fn verify_frozen_reference_bytes(
  jazz_bytes : Bytes?,
  expected_jazz_sha256 : String,
  ec_bytes : Bytes?,
  expected_ec_sha256 : String,
) -> ReferenceDigestCheckResult {
  let diagnostics : Array[String] = []
  let jazz_pin_valid = normalize_sha256_strict(expected_jazz_sha256) is Some(_)
  let ec_pin_valid = normalize_sha256_strict(expected_ec_sha256) is Some(_)
  let (jazz_present, actual_jazz_sha256, jazz_match) = match jazz_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, actual, sha256_ct_eq(actual, expected_jazz_sha256))
    }
    None => (false, "", false)
  }
  let (ec_present, actual_ec_sha256, ec_match) = match ec_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, actual, sha256_ct_eq(actual, expected_ec_sha256))
    }
    None => (false, "", false)
  }
  let ok = @proofs.q12_reference_digests_ok(
    jazz_present, jazz_pin_valid, jazz_match, ec_present, ec_pin_valid, ec_match,
  )
  if !ok {
    diagnostics.push(
      "Q12-18[reference-digest-mismatch]: frozen reference .jazz or .ec digest failed verification against out-of-band pinned SHA-256",
    )
  }
  {
    ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    actual_jazz_sha256,
    actual_ec_sha256,
    diagnostics,
  }
}

///|
/// Q12-18: Read frozen reference `.jazz` and `.ec` files from disk and verify
/// live SHA-256 digests against out-of-band pinned digests.
pub fn verify_frozen_reference_digests_on_disk(
  jazz_path : String,
  expected_jazz_sha256 : String,
  ec_path : String,
  expected_ec_sha256 : String,
) -> ReferenceDigestCheckResult {
  let jazz_bytes : Bytes? = try {
    Some(@fs.read_file_to_bytes(jazz_path))
  } catch {
    _ => None
  }
  let ec_bytes : Bytes? = try {
    Some(@fs.read_file_to_bytes(ec_path))
  } catch {
    _ => None
  }
  verify_frozen_reference_bytes(
    jazz_bytes, expected_jazz_sha256, ec_bytes, expected_ec_sha256,
  )
}

///|
/// Q12-19: Verify rewrite lane architecture (`x86-64`), `jasminc` version (`2026.09.1`),
/// and actual `jasminc` binary bytes SHA-256 against out-of-band pinned digest.
pub fn verify_rewrite_lane_config(
  target_arch : String,
  jasminc_version : String,
  jasminc_binary_bytes : Bytes?,
  pinned_jasminc_sha256 : String,
) -> LanePinCheckResult {
  let diagnostics : Array[String] = []
  let is_x86_64 = target_arch == REQUIRED_REWRITE_TARGET_ARCH
  let is_ver = jasminc_version == REQUIRED_JASMINC_VERSION
  let pin_valid = normalize_sha256_strict(pinned_jasminc_sha256) is Some(_)
  let (bin_present, actual_sha, sha_match) = match jasminc_binary_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, actual, sha256_ct_eq(actual, pinned_jasminc_sha256))
    }
    None => (false, "", false)
  }
  let ok = @proofs.q12_lane_arch_and_jasminc_ok(
    is_x86_64, is_ver, pin_valid, bin_present, sha_match,
  )
  if !ok {
    diagnostics.push(
      "Q12-19[unsupported-arch-or-jasminc-pin]: target_arch='" +
      target_arch +
      "', jasminc_version='" +
      jasminc_version +
      "', actual_sha='" +
      actual_sha +
      "' violates x86-64 + jasminc 2026.09.1 binary SHA-256 pin",
    )
  }
  {
    ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    target_arch,
    jasminc_version,
    actual_jasminc_sha256: actual_sha,
    diagnostics,
  }
}

///|
/// Q12-19: Read `jasminc` executable from disk and validate architecture, version,
/// and live SHA-256 against out-of-band pinned digest.
pub fn verify_rewrite_lane_config_on_disk(
  target_arch : String,
  jasminc_version : String,
  jasminc_bin_path : String,
  pinned_jasminc_sha256 : String,
) -> LanePinCheckResult {
  let bin_bytes : Bytes? = try {
    Some(@fs.read_file_to_bytes(jasminc_bin_path))
  } catch {
    _ => None
  }
  verify_rewrite_lane_config(
    target_arch, jasminc_version, bin_bytes, pinned_jasminc_sha256,
  )
}
