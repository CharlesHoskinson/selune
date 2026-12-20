///|
/// Pure dual-prelude `moon prove`-verified kernels for Silverfire v1.0.0 Stage 5/6
/// Jasmin Rewrite Gate, Search Feedback Classifier, Checker-Cell Boundary, and
/// AArch64 L1 Cap (`Q12-04`..`Q12-20`).
///
/// Imported and called directly by production `libs/crypto_jasmin/rewrite_gate/`
/// where EVERY return value directly governs the accept/NEEDS-RUN/reject decision
/// (ZERO ignored `@proofs.*` calls).

///|
/// Gate decision code: `0 = Accepted`, `1 = NeedsRun`, `2 = Rejected`.
pub const GATE_CODE_ACCEPTED : Int = 0

///|
pub const GATE_CODE_NEEDS_RUN : Int = 1

///|
pub const GATE_CODE_REJECTED : Int = 2

///|
/// Q12-04 (Stage 1 of chain): `jasmin2ec` extraction receipt admissibility.
/// Explicitly requires: GateVerifier verification, independent out-of-band envelope,
/// Evidence kind, passing verdict, level >= L1, clean live tree, pinned toolchain
/// (`tc:sha256:<64-hex>`), non-empty `reads` (`reads_count > 0`), exact canonical
/// method/backend identity (`jasmin2ec` / `jasmin2ec-extract`), `exit_code == 0`,
/// verified candidate `.jazz` + pinned `jasmin2ec` binary reads, and recorded
/// 64-hex `x-jasmin.extracted-ec-sha256`.
pub fn q12_jasmin2ec_extract_admissible(
  receipt_verified : Bool,
  independent_envelope : Bool,
  is_evidence_kind : Bool,
  is_passing : Bool,
  level_rank : Int,
  tree_ok : Bool,
  dirty_count : Int,
  toolchain_pinned : Bool,
  reads_count : Int,
  exact_method_match : Bool,
  exit_code : Int,
  cand_read_match : Bool,
  jasmin2ec_pin_read_match : Bool,
  extracted_ec_recorded : Bool,
  command_invocation_valid : Bool,
  execution_log_attested : Bool,
) -> Bool where {
  proof_ensure: res => (!(!receipt_verified ||
      !independent_envelope ||
      !is_evidence_kind ||
      !is_passing) ||
      !res) &&
    (!(level_rank < 1 || level_rank > 3) || !res) &&
    (!(!tree_ok ||
      !q12_clean_tree(dirty_count) ||
      !toolchain_pinned ||
      !q12_nonempty_reads(reads_count)) ||
      !res) &&
    (!(!exact_method_match ||
      !q12_exit_ok(exit_code) ||
      !cand_read_match ||
      !jasmin2ec_pin_read_match ||
      !extracted_ec_recorded ||
      !command_invocation_valid ||
      !execution_log_attested) ||
      !res) &&
    (!(receipt_verified &&
      independent_envelope &&
      is_evidence_kind &&
      is_passing &&
      level_rank >= 1 &&
      level_rank <= 3 &&
      tree_ok &&
      q12_clean_tree(dirty_count) &&
      toolchain_pinned &&
      q12_nonempty_reads(reads_count) &&
      exact_method_match &&
      q12_exit_ok(exit_code) &&
      cand_read_match &&
      jasmin2ec_pin_read_match &&
      extracted_ec_recorded &&
      command_invocation_valid &&
      execution_log_attested) ||
      res),
} {
  receipt_verified &&
  independent_envelope &&
  is_evidence_kind &&
  is_passing &&
  level_rank >= 1 &&
  level_rank <= 3 &&
  tree_ok &&
  dirty_count == 0 &&
  toolchain_pinned &&
  reads_count > 0 &&
  exact_method_match &&
  exit_code == 0 &&
  cand_read_match &&
  jasmin2ec_pin_read_match &&
  extracted_ec_recorded &&
  command_invocation_valid &&
  execution_log_attested
}

///|
/// Q12-04 (Stage 2 of chain): EasyCrypt relational equivalence proof admissibility.
/// Explicitly requires chained verified `jasmin2ec` extraction (`extract_ok`),
/// independent out-of-band envelope, `Proved` at `L2+`, clean live tree, pinned
/// toolchain, non-empty `reads` (`reads_count > 0`), exact canonical method/backend
/// (`easycrypt` / `easycrypt-equiv-proof`), `exit_code == 0`, reference subject +
/// measured reference `.ec` + extracted `.ec` + pinned `easycrypt` binary reads,
/// candidate digest, exact discharged equivalence goal contract match, AND
/// `parent_digests` linking the extraction receipt envelope.
pub fn q12_easycrypt_equiv_admissible(
  extract_ok : Bool,
  receipt_verified : Bool,
  independent_envelope : Bool,
  is_evidence_kind : Bool,
  is_proved : Bool,
  level_rank : Int,
  tree_ok : Bool,
  dirty_count : Int,
  toolchain_pinned : Bool,
  reads_count : Int,
  exact_method_match : Bool,
  exit_code : Int,
  ref_subject_match : Bool,
  ref_ec_read_match : Bool,
  extracted_ec_read_match : Bool,
  easycrypt_pin_read_match : Bool,
  cand_digest_match : Bool,
  goal_contract_match : Bool,
  parent_links_extract : Bool,
  command_invocation_valid : Bool,
  execution_log_attested : Bool,
) -> Bool where {
  proof_ensure: res => (!(!extract_ok ||
      !receipt_verified ||
      !independent_envelope ||
      !is_evidence_kind ||
      !is_proved) ||
      !res) &&
    (!(level_rank < 2 || level_rank > 3) || !res) &&
    (!(!tree_ok ||
      !q12_clean_tree(dirty_count) ||
      !toolchain_pinned ||
      !q12_nonempty_reads(reads_count)) ||
      !res) &&
    (!(!exact_method_match ||
      !q12_exit_ok(exit_code) ||
      !ref_subject_match ||
      !ref_ec_read_match ||
      !extracted_ec_read_match ||
      !easycrypt_pin_read_match ||
      !cand_digest_match ||
      !goal_contract_match ||
      !parent_links_extract ||
      !command_invocation_valid ||
      !execution_log_attested) ||
      !res) &&
    (!(extract_ok &&
      receipt_verified &&
      independent_envelope &&
      is_evidence_kind &&
      is_proved &&
      level_rank >= 2 &&
      level_rank <= 3 &&
      tree_ok &&
      q12_clean_tree(dirty_count) &&
      toolchain_pinned &&
      q12_nonempty_reads(reads_count) &&
      exact_method_match &&
      q12_exit_ok(exit_code) &&
      ref_subject_match &&
      ref_ec_read_match &&
      extracted_ec_read_match &&
      easycrypt_pin_read_match &&
      cand_digest_match &&
      goal_contract_match &&
      parent_links_extract &&
      command_invocation_valid &&
      execution_log_attested) ||
      res),
} {
  extract_ok &&
  receipt_verified &&
  independent_envelope &&
  is_evidence_kind &&
  is_proved &&
  level_rank >= 2 &&
  level_rank <= 3 &&
  tree_ok &&
  dirty_count == 0 &&
  toolchain_pinned &&
  reads_count > 0 &&
  exact_method_match &&
  exit_code == 0 &&
  ref_subject_match &&
  ref_ec_read_match &&
  extracted_ec_read_match &&
  easycrypt_pin_read_match &&
  cand_digest_match &&
  goal_contract_match &&
  parent_links_extract &&
  command_invocation_valid &&
  execution_log_attested
}

///|
/// Q12-05, Q12-06, Q12-07, Q12-10, Q12-14: Required observation receipt admissibility
/// (`jasmin-ct-doit`, `jasmin-ct-sct`, `jasmin-checksafety`, `binary-erasure-check`,
/// `hardware-diff-test`). Explicitly requires independent envelope, pinned toolchain,
/// non-empty `reads` (`reads_count > 0`), exact canonical method/backend, `exit_code == 0`,
/// and verified artifact read binding.
pub fn q12_observation_admissible(
  receipt_verified : Bool,
  independent_envelope : Bool,
  is_evidence_kind : Bool,
  is_passing : Bool,
  level_rank : Int,
  min_level_rank : Int,
  tree_ok : Bool,
  dirty_count : Int,
  toolchain_pinned : Bool,
  reads_count : Int,
  exact_method_match : Bool,
  exit_code : Int,
  cand_digest_match : Bool,
  command_invocation_valid : Bool,
  execution_log_attested : Bool,
) -> Bool where {
  proof_ensure: res => (!(!receipt_verified ||
      !independent_envelope ||
      !is_evidence_kind ||
      !is_passing) ||
      !res) &&
    (!(!q12_valid_level_rank(level_rank) || level_rank < min_level_rank) || !res) &&
    (!(!tree_ok ||
      !q12_clean_tree(dirty_count) ||
      !toolchain_pinned ||
      !q12_nonempty_reads(reads_count)) ||
      !res) &&
    (!(!exact_method_match ||
      !q12_exit_ok(exit_code) ||
      !cand_digest_match ||
      !command_invocation_valid ||
      !execution_log_attested) ||
      !res) &&
    (!(receipt_verified &&
      independent_envelope &&
      is_evidence_kind &&
      is_passing &&
      q12_valid_level_rank(level_rank) &&
      level_rank >= min_level_rank &&
      tree_ok &&
      q12_clean_tree(dirty_count) &&
      toolchain_pinned &&
      q12_nonempty_reads(reads_count) &&
      exact_method_match &&
      q12_exit_ok(exit_code) &&
      cand_digest_match &&
      command_invocation_valid &&
      execution_log_attested) ||
      res),
} {
  receipt_verified &&
  independent_envelope &&
  is_evidence_kind &&
  is_passing &&
  level_rank >= 0 &&
  level_rank <= 3 &&
  level_rank >= min_level_rank &&
  tree_ok &&
  dirty_count == 0 &&
  toolchain_pinned &&
  reads_count > 0 &&
  exact_method_match &&
  exit_code == 0 &&
  cand_digest_match &&
  command_invocation_valid &&
  execution_log_attested
}

///|
/// Q12-08: SLH operator preservation check (`#init_msf`, `#update_msf`, `#protect*`, etc.)
/// paired with mandatory measured candidate assembly `.s` verification (`W4-06`).
pub fn q12_slh_preserved(
  missing_slh_ops : Int,
  count_shortfalls : Int,
  cand_asm_measured_ok : Bool,
) -> Bool where {
  proof_ensure: res => (q12_zero_count(missing_slh_ops) || !res) &&
    (q12_zero_count(count_shortfalls) || !res) &&
    (cand_asm_measured_ok || !res) &&
    (!(q12_zero_count(missing_slh_ops) &&
      q12_zero_count(count_shortfalls) &&
      cand_asm_measured_ok) ||
      res),
} {
  missing_slh_ops == 0 && count_shortfalls == 0 && cand_asm_measured_ok
}

///|
/// Q12-09 & Q12-11: Verbatim reference `-stack-zero` mode and compile flag vector equality
/// bound to observed build receipts and mandatory measured candidate assembly `.s`.
pub fn q12_flags_and_stack_zero_admissible(
  stack_zero_nonempty : Bool,
  stack_zero_match : Bool,
  flags_nonempty : Bool,
  flags_match : Bool,
  cand_asm_measured_ok : Bool,
  build_flags_verified : Bool,
) -> Bool where {
  proof_ensure: res => (!(!stack_zero_nonempty || !stack_zero_match) || !res) &&
    (!(!flags_nonempty || !flags_match) || !res) &&
    (!(!cand_asm_measured_ok || !build_flags_verified) || !res) &&
    (!(stack_zero_nonempty &&
      stack_zero_match &&
      flags_nonempty &&
      flags_match &&
      cand_asm_measured_ok &&
      build_flags_verified) ||
      res),
} {
  stack_zero_nonempty &&
  stack_zero_match &&
  flags_nonempty &&
  flags_match &&
  cand_asm_measured_ok &&
  build_flags_verified
}

///|
/// Q12-12 (single build observation): Verified `jasminc-repro-build` observation receipt.
pub fn q12_build_obs_admissible(
  receipt_verified : Bool,
  independent_envelope : Bool,
  is_evidence_kind : Bool,
  is_passing : Bool,
  tree_ok : Bool,
  dirty_count : Int,
  toolchain_pinned : Bool,
  reads_count : Int,
  exact_method_match : Bool,
  exit_code : Int,
  cand_jazz_read_match : Bool,
  jasminc_bin_read_match : Bool,
  env_match : Bool,
  flags_match : Bool,
  stack_zero_match : Bool,
  emitted_asm_sha_valid : Bool,
  emitted_bin_sha_valid : Bool,
  command_invocation_valid : Bool,
  execution_log_attested : Bool,
) -> Bool where {
  proof_ensure: res => (!(!receipt_verified ||
      !independent_envelope ||
      !is_evidence_kind ||
      !is_passing) ||
      !res) &&
    (!(!tree_ok ||
      !q12_clean_tree(dirty_count) ||
      !toolchain_pinned ||
      !q12_nonempty_reads(reads_count)) ||
      !res) &&
    (!(!exact_method_match ||
      !q12_exit_ok(exit_code) ||
      !cand_jazz_read_match ||
      !jasminc_bin_read_match) ||
      !res) &&
    (!(!env_match ||
      !flags_match ||
      !stack_zero_match ||
      !emitted_asm_sha_valid ||
      !emitted_bin_sha_valid ||
      !command_invocation_valid ||
      !execution_log_attested) ||
      !res) &&
    (!(receipt_verified &&
      independent_envelope &&
      is_evidence_kind &&
      is_passing &&
      tree_ok &&
      q12_clean_tree(dirty_count) &&
      toolchain_pinned &&
      q12_nonempty_reads(reads_count) &&
      exact_method_match &&
      q12_exit_ok(exit_code) &&
      cand_jazz_read_match &&
      jasminc_bin_read_match &&
      env_match &&
      flags_match &&
      stack_zero_match &&
      emitted_asm_sha_valid &&
      emitted_bin_sha_valid &&
      command_invocation_valid &&
      execution_log_attested) ||
      res),
} {
  receipt_verified &&
  independent_envelope &&
  is_evidence_kind &&
  is_passing &&
  tree_ok &&
  dirty_count == 0 &&
  toolchain_pinned &&
  reads_count > 0 &&
  exact_method_match &&
  exit_code == 0 &&
  cand_jazz_read_match &&
  jasminc_bin_read_match &&
  env_match &&
  flags_match &&
  stack_zero_match &&
  emitted_asm_sha_valid &&
  emitted_bin_sha_valid &&
  command_invocation_valid &&
  execution_log_attested
}

///|
/// Q12-12: Reproducible candidate build gate requiring TWO distinct verified
/// observed build receipts in the identified build environment whose emitted `.s`
/// assembly digest matches the measured candidate `.s` bytes and whose emitted
/// binary artifact digest is identical across both builds and matches the candidate.
pub fn q12_reproducible_build_admissible(
  build1_ok : Bool,
  build2_ok : Bool,
  builds_distinct : Bool,
  env_nonempty : Bool,
  env1_match : Bool,
  env2_match : Bool,
  asm_builds_equal : Bool,
  cand_asm_measured_match : Bool,
  bin_builds_equal : Bool,
  matches_cand : Bool,
) -> Bool where {
  proof_ensure: res => (!(!build1_ok || !build2_ok || !builds_distinct) || !res) &&
    (!(!env_nonempty || !env1_match || !env2_match) || !res) &&
    (!(!asm_builds_equal ||
      !cand_asm_measured_match ||
      !bin_builds_equal ||
      !matches_cand) ||
      !res) &&
    (!(build1_ok &&
      build2_ok &&
      builds_distinct &&
      env_nonempty &&
      env1_match &&
      env2_match &&
      asm_builds_equal &&
      cand_asm_measured_match &&
      bin_builds_equal &&
      matches_cand) ||
      res),
} {
  build1_ok &&
  build2_ok &&
  builds_distinct &&
  env_nonempty &&
  env1_match &&
  env2_match &&
  asm_builds_equal &&
  cand_asm_measured_match &&
  bin_builds_equal &&
  matches_cand
}

///|
/// Q12-14: New-instruction hardware differential test gate with mandatory measured
/// candidate assembly `.s`. Never passes when `cand_asm_measured_ok` is false.
pub fn q12_new_instructions_admissible(
  cand_asm_measured_ok : Bool,
  new_instr_count : Int,
  hw_diff_present : Bool,
  hw_diff_admissible : Bool,
  uncovered_instr_count : Int,
) -> Bool where {
  proof_ensure: res => (cand_asm_measured_ok || !res) &&
    (!(new_instr_count < 0) || !res) &&
    (!(new_instr_count > 0 &&
      (!hw_diff_present ||
      !hw_diff_admissible ||
      !q12_zero_count(uncovered_instr_count))) ||
      !res) &&
    (!(cand_asm_measured_ok && q12_zero_count(new_instr_count)) || res) &&
    (!(cand_asm_measured_ok &&
      new_instr_count > 0 &&
      hw_diff_present &&
      hw_diff_admissible &&
      q12_zero_count(uncovered_instr_count)) ||
      res),
} {
  if !cand_asm_measured_ok {
    false
  } else if new_instr_count == 0 {
    true
  } else if new_instr_count > 0 {
    hw_diff_present && hw_diff_admissible && uncovered_instr_count == 0
  } else {
    false
  }
}

///|
/// Q12-04..Q12-14 + Q12-18 + Q12-19: Total rewrite gate decision kernel.
/// Returns:
///   - `1` (`GATE_CODE_NEEDS_RUN`) whenever ANY required observation receipt is missing (`missing_obs_count != 0`);
///   - `0` (`GATE_CODE_ACCEPTED`) iff zero observations are missing AND all 11 gate predicates hold;
///   - `2` (`GATE_CODE_REJECTED`) when zero observations are missing AND any predicate fails.
pub fn q12_rewrite_gate_decision(
  missing_obs_count : Int,
  ec_equiv_ok : Bool,
  doit_ok : Bool,
  sct_ok : Bool,
  safety_ok : Bool,
  slh_ok : Bool,
  flags_stack_ok : Bool,
  erasure_ok : Bool,
  repro_ok : Bool,
  new_instr_ok : Bool,
  ref_digests_ok : Bool,
  lane_pin_ok : Bool,
) -> Int where {
  proof_ensure: res => q12_valid_gate_code(res) &&
    (!(missing_obs_count != 0) || res == 1) &&
    (!(res == 0) ||
      (q12_zero_count(missing_obs_count) &&
      ec_equiv_ok &&
      doit_ok &&
      sct_ok &&
      safety_ok &&
      slh_ok &&
      flags_stack_ok &&
      erasure_ok &&
      repro_ok &&
      new_instr_ok &&
      ref_digests_ok &&
      lane_pin_ok)) &&
    (!(q12_zero_count(missing_obs_count) &&
      ec_equiv_ok &&
      doit_ok &&
      sct_ok &&
      safety_ok &&
      slh_ok &&
      flags_stack_ok &&
      erasure_ok &&
      repro_ok &&
      new_instr_ok &&
      ref_digests_ok &&
      lane_pin_ok) ||
      res == 0),
} {
  if missing_obs_count != 0 {
    GATE_CODE_NEEDS_RUN
  } else if ec_equiv_ok &&
    doit_ok &&
    sct_ok &&
    safety_ok &&
    slh_ok &&
    flags_stack_ok &&
    erasure_ok &&
    repro_ok &&
    new_instr_ok &&
    ref_digests_ok &&
    lane_pin_ok {
    GATE_CODE_ACCEPTED
  } else {
    GATE_CODE_REJECTED
  }
}

///|
/// Q12-15 & Q12-16: Search feedback classifier and schema validator kernel.
/// Rejects:
///   - Any EasyCrypt proof goal tagged as a counterexample (`Q12-16`), and
///   - Any counterexample lacking differential-test origin, reproduction,
///     strictly parseable hex input, strictly parseable diverging hex outputs,
///     or verified bound replay (`Q12-15`).
pub fn q12_feedback_admissible(
  is_proof_goal : Bool,
  is_diff_test : Bool,
  tagged_counterexample : Bool,
  reproduced : Bool,
  input_hex_valid : Bool,
  outputs_hex_valid : Bool,
  outputs_diverge : Bool,
  replay_bound : Bool,
) -> Bool where {
  proof_ensure: res => (!(is_proof_goal && tagged_counterexample) || !res) &&
    (!(tagged_counterexample &&
      (!is_diff_test ||
      !reproduced ||
      !input_hex_valid ||
      !outputs_hex_valid ||
      !outputs_diverge ||
      !replay_bound)) ||
      !res) &&
    (!(!tagged_counterexample) || res) &&
    (!(!is_proof_goal &&
      is_diff_test &&
      tagged_counterexample &&
      reproduced &&
      input_hex_valid &&
      outputs_hex_valid &&
      outputs_diverge &&
      replay_bound) ||
      res),
} {
  if tagged_counterexample {
    !is_proof_goal &&
    is_diff_test &&
    reproduced &&
    input_hex_valid &&
    outputs_hex_valid &&
    outputs_diverge &&
    replay_bound
  } else {
    true
  }
}

///|
/// Q12-17: OS read-only checker-cell boundary kernel.
/// Requires a real non-symlink directory, zero write permission bits (`mode & 0o222 == 0`)
/// on both directory and contained checker files, and a real OS write probe denied (`EACCES`/`EROFS`).
pub fn q12_checker_cell_ro_ok(
  is_dir : Bool,
  is_symlink : Bool,
  dir_write_bits : Int,
  file_write_bits : Int,
  write_probe_denied : Bool,
) -> Bool where {
  proof_ensure: res => (!(!is_dir || is_symlink) || !res) &&
    (q12_zero_count(dir_write_bits) || !res) &&
    (q12_zero_count(file_write_bits) || !res) &&
    (!(!write_probe_denied) || !res) &&
    (!(is_dir &&
      !is_symlink &&
      q12_zero_count(dir_write_bits) &&
      q12_zero_count(file_write_bits) &&
      write_probe_denied) ||
      res),
} {
  is_dir &&
  !is_symlink &&
  dir_write_bits == 0 &&
  file_write_bits == 0 &&
  write_probe_denied
}

///|
/// Q12-18: Checker-cell frozen reference `.jazz` and `.ec` digest verification kernel.
pub fn q12_reference_digests_ok(
  jazz_present : Bool,
  jazz_pin_valid : Bool,
  jazz_match : Bool,
  ec_present : Bool,
  ec_pin_valid : Bool,
  ec_match : Bool,
) -> Bool where {
  proof_ensure: res => (!(!jazz_present || !jazz_pin_valid || !jazz_match) ||
      !res) &&
    (!(!ec_present || !ec_pin_valid || !ec_match) || !res) &&
    (!(jazz_present &&
      jazz_pin_valid &&
      jazz_match &&
      ec_present &&
      ec_pin_valid &&
      ec_match) ||
      res),
} {
  jazz_present &&
  jazz_pin_valid &&
  jazz_match &&
  ec_present &&
  ec_pin_valid &&
  ec_match
}

///|
/// Q12-19: Verified rewrite lane target architecture (`x86-64`) and pinned
/// `jasminc 2026.09.1` binary SHA-256 verification kernel.
pub fn q12_lane_arch_and_jasminc_ok(
  is_x86_64 : Bool,
  is_version_2026_09_1 : Bool,
  pinned_sha_valid : Bool,
  bin_present : Bool,
  actual_sha_match : Bool,
) -> Bool where {
  proof_ensure: res => (!(!is_x86_64 || !is_version_2026_09_1) || !res) &&
    (!(!pinned_sha_valid || !bin_present || !actual_sha_match) || !res) &&
    (!(is_x86_64 &&
      is_version_2026_09_1 &&
      pinned_sha_valid &&
      bin_present &&
      actual_sha_match) ||
      res),
} {
  is_x86_64 &&
  is_version_2026_09_1 &&
  pinned_sha_valid &&
  bin_present &&
  actual_sha_match
}

///|
/// Q12-20: Crypto domain pack AArch64 Jasmin assurance ceiling kernel.
/// Every AArch64 entry MUST have assurance level rank `<= 1` (`L0` or `L1`)
/// and MUST NOT define or enable any rewrite lane.
pub fn q12_aarch64_entry_admissible(
  is_aarch64 : Bool,
  level_rank : Int,
  defines_rewrite_lane : Bool,
) -> Bool where {
  proof_ensure: res => (q12_valid_level_rank(level_rank) || !res) &&
    (!(is_aarch64 && !q12_aarch64_capped_at_l1(level_rank)) || !res) &&
    (!(is_aarch64 && defines_rewrite_lane) || !res) &&
    (!(is_aarch64 && q12_aarch64_capped_at_l1(level_rank) && !defines_rewrite_lane) ||
      res) &&
    (!(!is_aarch64 && q12_valid_level_rank(level_rank)) || res),
} {
  if level_rank < 0 || level_rank > 3 {
    false
  } else if is_aarch64 {
    level_rank <= 1 && !defines_rewrite_lane
  } else {
    true
  }
}

///|
/// Q12-04..07, Q12-10..12: Checker-owned closed allow-list log outcome admissibility.
/// Fail-closed: requires verified matching log attachment (`has_log`), EXACTLY ONE
/// canonical terminal success record (`terminal_success_count == 1`), ZERO
/// unrecognized lines (`unrecognized_line_count == 0`), that the single terminal
/// success record is the final non-empty line (`terminal_is_final_line`), exact
/// verified target path match (`target_referenced`), and exact goal/step match
/// (`goal_matched`).
pub fn q12_log_outcome_admissible(
  has_log : Bool,
  terminal_success_count : Int,
  unrecognized_line_count : Int,
  terminal_is_final_line : Bool,
  target_referenced : Bool,
  goal_matched : Bool,
) -> Bool where {
  proof_ensure: res => (!(!has_log ||
      terminal_success_count != 1 ||
      !q12_zero_count(unrecognized_line_count) ||
      !terminal_is_final_line ||
      !target_referenced ||
      !goal_matched) ||
      !res) &&
    (!(has_log &&
      terminal_success_count == 1 &&
      q12_zero_count(unrecognized_line_count) &&
      terminal_is_final_line &&
      target_referenced &&
      goal_matched) ||
      res),
} {
  has_log &&
  terminal_success_count == 1 &&
  unrecognized_line_count == 0 &&
  terminal_is_final_line &&
  target_referenced &&
  goal_matched
}
