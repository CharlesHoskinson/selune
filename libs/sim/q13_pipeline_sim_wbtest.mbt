///|
test "Q13 deterministic simulation reproduces across seeds and catches planted E2, E3, and tie mutants" {
  let (repro_ok, runs) = verify_q13_pipeline_sim_reproducibility(0x513UL, 16)
  assert_true(repro_ok)
  assert_eq(runs.length(), 16)
  for r in runs {
    assert_true(r.passed)
    assert_eq(r.abba_samples_n, 21)
    assert_true(r.aa_nf_ppm >= 0L)
  }
  // Negative controls: all 3 planted mutants caught deterministically
  let m_e2 = run_q13_pipeline_sim_one(
    0x513UL,
    mutant=SimBugCountAttemptsNotCandidates,
  )
  assert_false(m_e2.passed)
  assert_false(m_e2.e2_one_cand_no_fault)
  let m_e3 = run_q13_pipeline_sim_one(
    0x513UL,
    mutant=SimBugAdvance4bOnSoundnessBlock,
  )
  assert_false(m_e3.passed)
  assert_false(m_e3.e3_stage4b_soundness_blocks_stage5)
  let m_tie = run_q13_pipeline_sim_one(0x513UL, mutant=SimBugAcceptGainTie)
  assert_false(m_tie.passed)
  assert_false(m_tie.rejected_tie)
}
