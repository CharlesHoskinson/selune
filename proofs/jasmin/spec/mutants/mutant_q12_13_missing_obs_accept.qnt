// Deliberate Single-Fault Mutant (`Q12-13`):
// Accepts a candidate with a missing `binary-erasure` observation receipt instead
// of rejecting it with status NEEDS-RUN.
// Expected outcome under `quint run --invariant=inv_all`: [violation] (exit 1).
module mutant_q12_13_missing_obs_accept {
  type CandidateRecord = {
    scenario: str,
    missing_obs_count: int,
    ec_equiv_present: bool,
    ec_equiv_proved: bool,
    ec_level_rank: int,
    ec_ref_match: bool,
    ec_cand_match: bool,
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

  var accepted_candidates: Set[CandidateRecord]
  var needs_run_rejections: int
  var rejected_candidates: int
  var accepted_pack_entries: Set[PackEntry]
  var rejected_pack_entries: int
  var violated_q12_13: bool
  var violated_q12_20: bool

  action init = all {
    accepted_candidates' = Set(),
    needs_run_rejections' = 0,
    rejected_candidates' = 0,
    accepted_pack_entries' = Set(),
    rejected_pack_entries' = 0,
    violated_q12_13' = false,
    violated_q12_20' = false,
  }

  // FAULT: omits `missing_obs_count == 0` and `erasure_present` check!
  pure def buggy_candidate_ok(c: CandidateRecord): bool = and {
    c.ec_equiv_present,
    c.ec_equiv_proved,
    c.ec_level_rank >= 2,
    c.ec_ref_match,
    c.ec_cand_match,
    c.doit_present and c.doit_passed,
    c.sct_present and c.sct_passed,
    c.safety_present and c.safety_passed,
    c.slh_preserved,
    c.stack_zero_match,
    c.flags_match,
    c.repro_builds_match,
    c.has_new_instr implies (c.hw_diff_present and c.hw_diff_passed and c.hw_diff_covers_all),
  }

  action evaluate_candidate = {
    nondet sc = Set("valid_same_instr", "q12_13_missing_erasure").oneOf()
    val erasure_present = sc != "q12_13_missing_erasure"
    val missing_cnt = if (erasure_present) 0 else 1
    val cand: CandidateRecord = {
      scenario: sc,
      missing_obs_count: missing_cnt,
      ec_equiv_present: true,
      ec_equiv_proved: true,
      ec_level_rank: 2,
      ec_ref_match: true,
      ec_cand_match: true,
      doit_present: true,
      doit_passed: true,
      sct_present: true,
      sct_passed: true,
      safety_present: true,
      safety_passed: true,
      erasure_present: erasure_present,
      erasure_passed: erasure_present,
      slh_preserved: true,
      stack_zero_match: true,
      flags_match: true,
      repro_builds_match: true,
      has_new_instr: false,
      hw_diff_present: false,
      hw_diff_passed: false,
      hw_diff_covers_all: false,
    }
    // BUG: accepts even when missing_cnt > 0
    val is_accepted = buggy_candidate_ok(cand)
    all {
      accepted_candidates' =
        if (is_accepted) accepted_candidates.union(Set(cand)) else accepted_candidates,
      needs_run_rejections' = needs_run_rejections,
      rejected_candidates' =
        if (not(is_accepted)) rejected_candidates + 1 else rejected_candidates,
      accepted_pack_entries' = accepted_pack_entries,
      rejected_pack_entries' = rejected_pack_entries,
      violated_q12_13' = (violated_q12_13 or (is_accepted and missing_cnt > 0)),
      violated_q12_20' = violated_q12_20,
    }
  }

  action step = evaluate_candidate

  val inv_q12_13_missing_obs_needs_run: bool =
    not(violated_q12_13) and
    accepted_candidates.forall(c => c.missing_obs_count == 0 and c.erasure_present)

  val inv_q12_20_aarch64_l1_cap: bool =
    not(violated_q12_20) and
    accepted_pack_entries.forall(e =>
      (e.arch == "aarch64") implies (e.level_rank <= 1 and not(e.defines_rewrite_lane))
    )

  val inv_all: bool =
    inv_q12_13_missing_obs_needs_run and inv_q12_20_aarch64_l1_cap
}
