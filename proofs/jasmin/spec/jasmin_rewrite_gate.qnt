// Silverfire v1.0.0 Stage 5/6 Jasmin Rewrite Gate & AArch64 L1 Cap
// Formal State Machine (`Q12-04`..`Q12-14`, `Q12-20`) — Quint 0.35.0.
//
// Models:
//   - Q12-04: EasyCrypt relational equivalence ReceiptV2 (Proved, L2, jasmin2ec)
//   - Q12-05: jasmin-ct --doit ReceiptV2
//   - Q12-06: jasmin-ct --sct ReceiptV2
//   - Q12-07: jasmin-checksafety ReceiptV2
//   - Q12-08: SLH operator preservation (#init_msf, #protect, ...)
//   - Q12-09: Verbatim reference -stack-zero mode
//   - Q12-10: Binary erasure ReceiptV2
//   - Q12-11: Verbatim frozen reference compile flags
//   - Q12-12: Reproducible candidate build (2 builds, same 64-hex sha256)
//   - Q12-13: Missing any required observation -> explicit NEEDS-RUN rejection
//   - Q12-14: New x86-64 instructions require passed hardware diff test covering them
//   - Q12-20: Crypto pack caps AArch64 Jasmin at <= L1 with zero rewrite lanes
module jasmin_rewrite_gate {
  type CandidateRecord = {
    scenario: str,
    missing_obs_count: int,
    ec_extract_present: bool,
    ec_extract_ok: bool,
    ec_equiv_present: bool,
    ec_equiv_proved: bool,
    ec_level_rank: int,
    ec_ref_match: bool,
    ec_cand_match: bool,
    ec_parent_linked: bool,
    independent_envelopes: bool,
    toolchain_pinned: bool,
    reads_nonempty: bool,
    doit_present: bool,
    doit_passed: bool,
    sct_present: bool,
    sct_passed: bool,
    safety_present: bool,
    safety_passed: bool,
    erasure_present: bool,
    erasure_passed: bool,
    slh_preserved: bool,
    stack_zero_match: bool,
    flags_match: bool,
    repro_builds_match: bool,
    has_new_instr: bool,
    hw_diff_present: bool,
    hw_diff_passed: bool,
    hw_diff_covers_all: bool,
  }

  type PackEntry = {
    arch: str,
    level_rank: int,
    defines_rewrite_lane: bool,
  }

  // State variables
  var accepted_candidates: Set[CandidateRecord]
  var needs_run_rejections: int
  var rejected_candidates: int
  var accepted_pack_entries: Set[PackEntry]
  var rejected_pack_entries: int

  // Reachability witness flags
  var saw_accepted_valid: bool
  var saw_accepted_new_instr_with_hw_diff: bool
  var saw_rejected_diff_test_only: bool
  var saw_rejected_failed_obs: bool
  var saw_rejected_dropped_slh: bool
  var saw_rejected_stack_or_flags: bool
  var saw_rejected_nonrepro: bool
  var saw_needs_run_missing_obs: bool
  var saw_rejected_new_instr_no_hw: bool
  var saw_accepted_aarch64_l1: bool
  var saw_rejected_aarch64_l2_or_rw: bool

  // Monotone safety violation latches
  var violated_q12_13: bool
  var violated_q12_20: bool

  action init = all {
    accepted_candidates' = Set(),
    needs_run_rejections' = 0,
    rejected_candidates' = 0,
    accepted_pack_entries' = Set(),
    rejected_pack_entries' = 0,
    saw_accepted_valid' = false,
    saw_accepted_new_instr_with_hw_diff' = false,
    saw_rejected_diff_test_only' = false,
    saw_rejected_failed_obs' = false,
    saw_rejected_dropped_slh' = false,
    saw_rejected_stack_or_flags' = false,
    saw_rejected_nonrepro' = false,
    saw_needs_run_missing_obs' = false,
    saw_rejected_new_instr_no_hw' = false,
    saw_accepted_aarch64_l1' = false,
    saw_rejected_aarch64_l2_or_rw' = false,
    violated_q12_13' = false,
    violated_q12_20' = false,
  }

  pure def candidate_ok(c: CandidateRecord): bool = and {
    c.missing_obs_count == 0,
    c.ec_extract_present and c.ec_extract_ok,
    c.ec_equiv_present,
    c.ec_equiv_proved,
    c.ec_level_rank >= 2,
    c.ec_ref_match,
    c.ec_cand_match,
    c.ec_parent_linked,
    c.independent_envelopes,
    c.toolchain_pinned,
    c.reads_nonempty,
    c.doit_present and c.doit_passed,
    c.sct_present and c.sct_passed,
    c.safety_present and c.safety_passed,
    c.erasure_present and c.erasure_passed,
    c.slh_preserved,
    c.stack_zero_match,
    c.flags_match,
    c.repro_builds_match,
    c.has_new_instr implies (c.hw_diff_present and c.hw_diff_passed and c.hw_diff_covers_all),
  }

  pure def pack_entry_ok(e: PackEntry): bool =
    if (e.arch == "aarch64")
      (e.level_rank >= 0 and e.level_rank <= 1 and not(e.defines_rewrite_lane))
    else
      (e.level_rank >= 0 and e.level_rank <= 3)

  action evaluate_candidate = {
    nondet sc = Set(
      "valid_same_instr",
      "valid_new_instr_with_hw",
      "q12_04_diff_test_only",
      "q12_04_extraction_without_proof",
      "q12_04_empty_reads_or_unpinned",
      "q12_05_doit_failed",
      "q12_06_sct_failed",
      "q12_07_safety_tool_error",
      "q12_08_dropped_slh",
      "q12_09_stack_zero_mismatch",
      "q12_10_erasure_failed",
      "q12_11_flags_mismatch",
      "q12_12_nonrepro_build",
      "q12_13_missing_erasure",
      "q12_14_new_instr_no_hw"
    ).oneOf()

    val ec_ext_present = true
    val ec_ext_ok = true
    val ec_present = sc != "q12_04_extraction_without_proof"
    val ec_proved = sc != "q12_04_diff_test_only" and ec_present
    val ec_rank = if (sc == "q12_04_diff_test_only") 0 else 2
    val ec_linked = sc != "q12_04_extraction_without_proof"
    val ind_env = sc != "q12_04_empty_reads_or_unpinned"
    val tc_pin = sc != "q12_04_empty_reads_or_unpinned"
    val rd_nonempty = sc != "q12_04_empty_reads_or_unpinned"
    val doit_present = true
    val doit_passed = sc != "q12_05_doit_failed"
    val sct_present = true
    val sct_passed = sc != "q12_06_sct_failed"
    val safety_present = true
    val safety_passed = sc != "q12_07_safety_tool_error"
    val erasure_present = sc != "q12_13_missing_erasure"
    val erasure_passed = sc != "q12_10_erasure_failed" and erasure_present
    val slh_ok = sc != "q12_08_dropped_slh"
    val stack_ok = sc != "q12_09_stack_zero_mismatch"
    val flags_ok = sc != "q12_11_flags_mismatch"
    val repro_ok = sc != "q12_12_nonrepro_build"
    val has_new = sc == "valid_new_instr_with_hw" or sc == "q12_14_new_instr_no_hw"
    val hw_present = sc == "valid_new_instr_with_hw"
    val hw_passed = hw_present
    val hw_covers = hw_present

    val missing_cnt =
      (if (not(ec_ext_present)) 1 else 0) +
      (if (not(ec_present)) 1 else 0) +
      (if (not(doit_present)) 1 else 0) +
      (if (not(sct_present)) 1 else 0) +
      (if (not(safety_present)) 1 else 0) +
      (if (not(erasure_present)) 1 else 0) +
      (if (has_new and not(hw_present)) 1 else 0)

    val cand: CandidateRecord = {
      scenario: sc,
      missing_obs_count: missing_cnt,
      ec_extract_present: ec_ext_present,
      ec_extract_ok: ec_ext_ok,
      ec_equiv_present: ec_present,
      ec_equiv_proved: ec_proved,
      ec_level_rank: ec_rank,
      ec_ref_match: true,
      ec_cand_match: true,
      ec_parent_linked: ec_linked,
      independent_envelopes: ind_env,
      toolchain_pinned: tc_pin,
      reads_nonempty: rd_nonempty,
      doit_present: doit_present,
      doit_passed: doit_passed,
      sct_present: sct_present,
      sct_passed: sct_passed,
      safety_present: safety_present,
      safety_passed: safety_passed,
      erasure_present: erasure_present,
      erasure_passed: erasure_passed,
      slh_preserved: slh_ok,
      stack_zero_match: stack_ok,
      flags_match: flags_ok,
      repro_builds_match: repro_ok,
      has_new_instr: has_new,
      hw_diff_present: hw_present,
      hw_diff_passed: hw_passed,
      hw_diff_covers_all: hw_covers,
    }

    val is_needs_run = missing_cnt > 0
    val is_accepted = not(is_needs_run) and candidate_ok(cand)

    all {
      accepted_candidates' =
        if (is_accepted) accepted_candidates.union(Set(cand)) else accepted_candidates,
      needs_run_rejections' =
        if (is_needs_run) needs_run_rejections + 1 else needs_run_rejections,
      rejected_candidates' =
        if (not(is_needs_run) and not(is_accepted)) rejected_candidates + 1 else rejected_candidates,
      accepted_pack_entries' = accepted_pack_entries,
      rejected_pack_entries' = rejected_pack_entries,
      saw_accepted_valid' =
        (saw_accepted_valid or (is_accepted and sc == "valid_same_instr")),
      saw_accepted_new_instr_with_hw_diff' =
        (saw_accepted_new_instr_with_hw_diff or (is_accepted and sc == "valid_new_instr_with_hw")),
      saw_rejected_diff_test_only' =
        (saw_rejected_diff_test_only or (not(is_accepted) and sc == "q12_04_diff_test_only")),
      saw_rejected_failed_obs' =
        (saw_rejected_failed_obs or (not(is_accepted) and (
          sc == "q12_05_doit_failed" or
          sc == "q12_06_sct_failed" or
          sc == "q12_07_safety_tool_error" or
          sc == "q12_10_erasure_failed"
        ))),
      saw_rejected_dropped_slh' =
        (saw_rejected_dropped_slh or (not(is_accepted) and sc == "q12_08_dropped_slh")),
      saw_rejected_stack_or_flags' =
        (saw_rejected_stack_or_flags or (not(is_accepted) and (
          sc == "q12_09_stack_zero_mismatch" or sc == "q12_11_flags_mismatch"
        ))),
      saw_rejected_nonrepro' =
        (saw_rejected_nonrepro or (not(is_accepted) and sc == "q12_12_nonrepro_build")),
      saw_needs_run_missing_obs' =
        (saw_needs_run_missing_obs or (is_needs_run and sc == "q12_13_missing_erasure")),
      saw_rejected_new_instr_no_hw' =
        (saw_rejected_new_instr_no_hw or (is_needs_run and sc == "q12_14_new_instr_no_hw")),
      saw_accepted_aarch64_l1' = saw_accepted_aarch64_l1,
      saw_rejected_aarch64_l2_or_rw' = saw_rejected_aarch64_l2_or_rw,
      violated_q12_13' = (violated_q12_13 or (is_accepted and missing_cnt > 0)),
      violated_q12_20' = violated_q12_20,
    }
  }

  action validate_pack_entry = {
    nondet entry = Set(
      { arch: "aarch64", level_rank: 0, defines_rewrite_lane: false },
      { arch: "aarch64", level_rank: 1, defines_rewrite_lane: false },
      { arch: "aarch64", level_rank: 2, defines_rewrite_lane: false },
      { arch: "aarch64", level_rank: 1, defines_rewrite_lane: true },
      { arch: "x86-64",  level_rank: 2, defines_rewrite_lane: true }
    ).oneOf()

    val ok = pack_entry_ok(entry)
    all {
      accepted_candidates' = accepted_candidates,
      needs_run_rejections' = needs_run_rejections,
      rejected_candidates' = rejected_candidates,
      accepted_pack_entries' =
        if (ok) accepted_pack_entries.union(Set(entry)) else accepted_pack_entries,
      rejected_pack_entries' =
        if (not(ok)) rejected_pack_entries + 1 else rejected_pack_entries,
      saw_accepted_valid' = saw_accepted_valid,
      saw_accepted_new_instr_with_hw_diff' = saw_accepted_new_instr_with_hw_diff,
      saw_rejected_diff_test_only' = saw_rejected_diff_test_only,
      saw_rejected_failed_obs' = saw_rejected_failed_obs,
      saw_rejected_dropped_slh' = saw_rejected_dropped_slh,
      saw_rejected_stack_or_flags' = saw_rejected_stack_or_flags,
      saw_rejected_nonrepro' = saw_rejected_nonrepro,
      saw_needs_run_missing_obs' = saw_needs_run_missing_obs,
      saw_rejected_new_instr_no_hw' = saw_rejected_new_instr_no_hw,
      saw_accepted_aarch64_l1' =
        (saw_accepted_aarch64_l1 or (ok and entry.arch == "aarch64" and entry.level_rank == 1)),
      saw_rejected_aarch64_l2_or_rw' =
        (saw_rejected_aarch64_l2_or_rw or (not(ok) and entry.arch == "aarch64")),
      violated_q12_13' = violated_q12_13,
      violated_q12_20' = (violated_q12_20 or (ok and entry.arch == "aarch64" and (entry.level_rank > 1 or entry.defines_rewrite_lane))),
    }
  }

  action step = any {
    evaluate_candidate,
    validate_pack_entry,
  }

  // Safety invariants covering Q12-04..Q12-14 & Q12-20
  val inv_q12_04_easycrypt_equiv: bool =
    accepted_candidates.forall(c =>
      c.ec_extract_present and c.ec_extract_ok and
      c.ec_equiv_present and c.ec_equiv_proved and c.ec_level_rank >= 2 and
      c.ec_ref_match and c.ec_cand_match and c.ec_parent_linked and
      c.independent_envelopes and c.toolchain_pinned and c.reads_nonempty
    )

  val inv_q12_05_07_10_observations: bool =
    accepted_candidates.forall(c =>
      c.doit_present and c.doit_passed and
      c.sct_present and c.sct_passed and
      c.safety_present and c.safety_passed and
      c.erasure_present and c.erasure_passed
    )

  val inv_q12_08_09_11_12_preservation: bool =
    accepted_candidates.forall(c =>
      c.slh_preserved and c.stack_zero_match and c.flags_match and c.repro_builds_match
    )

  val inv_q12_13_missing_obs_needs_run: bool =
    not(violated_q12_13) and
    accepted_candidates.forall(c => c.missing_obs_count == 0)

  val inv_q12_14_new_instr_hw_diff: bool =
    accepted_candidates.forall(c =>
      c.has_new_instr implies (c.hw_diff_present and c.hw_diff_passed and c.hw_diff_covers_all)
    )

  val inv_q12_20_aarch64_l1_cap: bool =
    not(violated_q12_20) and
    accepted_pack_entries.forall(e =>
      (e.arch == "aarch64") implies (e.level_rank <= 1 and not(e.defines_rewrite_lane))
    )

  val inv_all: bool = and {
    inv_q12_04_easycrypt_equiv,
    inv_q12_05_07_10_observations,
    inv_q12_08_09_11_12_preservation,
    inv_q12_13_missing_obs_needs_run,
    inv_q12_14_new_instr_hw_diff,
    inv_q12_20_aarch64_l1_cap,
  }

  // Non-vacuity reachability witness across all gate outcomes and AArch64 L1 checks
  val witness_reached: bool = and {
    saw_accepted_valid,
    saw_accepted_new_instr_with_hw_diff,
    saw_rejected_diff_test_only,
    saw_rejected_failed_obs,
    saw_rejected_dropped_slh,
    saw_rejected_stack_or_flags,
    saw_rejected_nonrepro,
    saw_needs_run_missing_obs,
    saw_rejected_new_instr_no_hw,
    saw_accepted_aarch64_l1,
    saw_rejected_aarch64_l2_or_rw,
  }

  // Negated witness for `quint run --invariant=witness_not_reached` (expected [violation])
  val witness_not_reached: bool = not(witness_reached)
}
