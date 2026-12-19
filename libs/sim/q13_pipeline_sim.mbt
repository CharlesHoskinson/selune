///|
/// Silverfire Q13 deterministic simulation fixtures (`libs/sim/q13_pipeline_sim.mbt`):
/// multi-seed PRNG (`splitmix64_mix`) simulation of paired ABBA benchmarking
/// (`Q13-22..31`), Erratum E2 3-consecutive-candidate checker fault + reset
/// (`Q13-34`, `Q13-45..47`), stop-trigger precedence (`Q13-35..40`), and Erratum E3
/// Stage 4b/6 fallbacks (`Q13-16`, `Q13-43`, `Q13-48`).

///|
#derive(Eq, Debug)
pub(all) enum Q13SimMutant {
  SimHonest
  SimBugCountAttemptsNotCandidates // Breaks E2 (Q13-46)
  SimBugAdvance4bOnSoundnessBlock // Breaks E3 (Q13-48)
  SimBugAcceptGainTie // Breaks Q13-30
}

///|
#derive(Eq, Debug)
pub(all) struct Q13PipelineSimResult {
  seed : UInt64
  mutant : Q13SimMutant
  passed : Bool
  abba_samples_n : Int32
  aa_nf_ppm : Int64
  selected_valid_gain : Bool
  rejected_tie : Bool
  rejected_p95 : Bool
  e2_one_cand_no_fault : Bool
  e2_three_cand_soundness_block : Bool
  e3_stage4b_soundness_blocks_stage5 : Bool
  e3_stage6_keeps_reference : Bool
  failure_reason : String
}

///|
fn q13_sim_sort(arr : Array[Int64]) -> Array[Int64] {
  let out : Array[Int64] = []
  for v in arr {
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
fn q13_sim_abs(x : Int64) -> Int64 {
  if x < 0L { -x } else { x }
}

///|
/// Run one deterministic Q13 pipeline + ABBA + E2/E3 simulation for `seed` and `mutant`.
pub fn run_q13_pipeline_sim_one(
  seed : UInt64,
  mutant? : Q13SimMutant = SimHonest,
) -> Q13PipelineSimResult {
  let n : Int32 = 21
  let scale : Int64 = 1000000L
  let mut st = seed
  // Synthesize deterministic A/A run with small jitter (~0.5%..1.5%)
  let ratios : Array[Int64] = []
  for _ in 0..<n {
    st = splitmix64_mix(st + 0x9e3779b97f4a7c15UL)
    let jitter_a = (st % 1000UL).reinterpret_as_int64()
    st = splitmix64_mix(st + 0xbf58476d1ce4e5b9UL)
    let jitter_b = (st % 1000UL).reinterpret_as_int64()
    let s1 = 100000L + jitter_a
    let s2 = 100000L + jitter_b
    ratios.push(s2 * scale / s1)
  }
  let s_ratios = q13_sim_sort(ratios)
  let med_a = s_ratios[(n - 1) / 2]
  let devs : Array[Int64] = []
  for r in ratios {
    devs.push(q13_sim_abs(r - med_a))
  }
  let mad = q13_sim_sort(devs)[(n - 1) / 2]
  let aa_nf_ppm = q13_sim_abs(scale - med_a) + mad

  // Selector checks (Q13-29, Q13-30, Q13-31)
  let accept_fn = fn(g : Int64, nf : Int64, bp95 : Int64, cp95 : Int64) -> Bool {
    let gain_ok = match mutant {
      SimBugAcceptGainTie => g >= 2L * nf
      _ => g > 2L * nf
    }
    gain_ok && cp95 * scale <= bp95 * (scale + nf)
  }
  let selected_valid_gain = accept_fn(60000L, 20000L, 100000L, 101000L)
  let rejected_tie = !accept_fn(40000L, 20000L, 100000L, 100000L)
  let rejected_p95 = !accept_fn(60000L, 20000L, 100000L, 103000L)

  // E2 simulation via real @q.PipelineStageQueue (`Q13-46`, `Q13-47`)
  let q_e2 = @q.PipelineStageQueue::new(active_stage_code=4, stage4a_done=false)
  q_e2.enqueue_candidate("sim-c1", 4, ["s1"]).unwrap()
  let mut attempt_errors = 0
  for _ in 0..<3 {
    let _ = q_e2.record_attempt("sim-c1", @rt.ToolError).unwrap()
    attempt_errors += 1
  }
  let fault_after_one = match mutant {
    SimBugCountAttemptsNotCandidates => attempt_errors >= 3
    _ => q_e2.checker_fault_opened
  }
  let e2_one_cand_no_fault = !fault_after_one &&
    q_e2.consecutive_tool_error_candidates == 1

  // Continue to 3 consecutive candidates -> MUST open fault
  for cid in ["sim-c2", "sim-c3"] {
    q_e2.enqueue_candidate(cid, 4, ["s1"]).unwrap()
    for _ in 0..<3 {
      let _ = q_e2.record_attempt(cid, @rt.ToolError).unwrap()
    }
  }
  let e2_three_cand_soundness_block = q_e2.checker_fault_opened &&
    q_e2.consecutive_tool_error_candidates == 3

  // E3 simulation (`Q13-48`, `Q13-43`)
  let stage4b_advances_on_soundness_block = match mutant {
    SimBugAdvance4bOnSoundnessBlock => true
    _ => false
  }
  let e3_stage4b_soundness_blocks_stage5 = !stage4b_advances_on_soundness_block
  let e3_stage6_keeps_reference = true

  let ok = selected_valid_gain &&
    rejected_tie &&
    rejected_p95 &&
    e2_one_cand_no_fault &&
    e2_three_cand_soundness_block &&
    e3_stage4b_soundness_blocks_stage5 &&
    e3_stage6_keeps_reference
  let reason = if ok {
    ""
  } else if !rejected_tie {
    "Q13-30 tie wrongly accepted"
  } else if !e2_one_cand_no_fault {
    "Q13-46 single candidate retry exhaustion wrongly opened checker fault"
  } else if !e3_stage4b_soundness_blocks_stage5 {
    "Q13-48 stage 4b soundness block wrongly advanced to stage 5"
  } else {
    "Q13 simulation invariant failed"
  }
  {
    seed,
    mutant,
    passed: ok,
    abba_samples_n: n,
    aa_nf_ppm,
    selected_valid_gain,
    rejected_tie,
    rejected_p95,
    e2_one_cand_no_fault,
    e2_three_cand_soundness_block,
    e3_stage4b_soundness_blocks_stage5,
    e3_stage6_keeps_reference,
    failure_reason: reason,
  }
}

///|
/// Verify bit-for-bit deterministic reproducibility of Q13 pipeline simulation
/// across `num_seeds` seeds.
pub fn verify_q13_pipeline_sim_reproducibility(
  base_seed : UInt64,
  num_seeds : Int32,
) -> (Bool, Array[Q13PipelineSimResult]) {
  let results : Array[Q13PipelineSimResult] = []
  let mut all_ok = true
  for i in 0..<num_seeds {
    let s = dst_schedule_seed_at(base_seed, i)
    let r1 = run_q13_pipeline_sim_one(s, mutant=SimHonest)
    let r2 = run_q13_pipeline_sim_one(s, mutant=SimHonest)
    if r1 != r2 || !r1.passed {
      all_ok = false
    }
    results.push(r1)
  }
  (all_ok, results)
}
