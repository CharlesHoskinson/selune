///|
/// M4 Acceptance Gate: Deterministic Simulation Testing (DST) harness driving
/// 1,000,000+ seeded schedules with injected faults directly against the REAL
/// `hoskinson/agentic_queue::CommitQueue` and `hoskinson/agentic_runtime::ValidationServices`.
///
/// Faults injected per schedule:
/// - Worker crashes (`ToolError` from compiler/test runner)
/// - Test timeouts (`Timeout` — never upgraded to pass)
/// - Deterministic message / commit / event reordering (`SimScheduler`)
/// - Mid-flight new callers ("Passes Alone, Fails Together" batch-head whole-program failure -> bisection)
/// - Stale evidence attacks (wrong closure digest or wrong candidate ID passed to validate -> rejected!)
/// - Hotspot lease expiration via simulated clock jumps
/// - Mid-flight candidate cancellations at Proposed, Validated, and Queued stages
/// - Reverts queued as ordinary candidates

///|
#derive(Eq, Debug)
pub(all) struct DstCampaignSummary {
  base_seed : UInt64
  schedules_run : Int
  total_steps : Int64
  total_invariant_checks : Int64
  total_commits_landed : Int64
  total_replays : Int64
  total_replay_conflicts : Int64
  total_bisections : Int64
  total_cancellations : Int64
  total_reverts_landed : Int64
  total_stale_attacks_rejected : Int64
  total_worker_crashes : Int64
  total_test_timeouts : Int64
  total_midflight_callers : Int64
  total_reorders : Int64
  total_lease_expiries : Int64
  invariant_violations : Int
  first_violation_seed : UInt64
  first_violation_detail : String
  campaign_checksum : UInt64
}

///|
priv enum SimOp {
  OpPropose(Int)
  OpLease(Int)
  OpValidate(Int)
  OpStaleAttack(Int)
  OpEnqueue(Int)
  OpReplay(Int)
  OpSpecEval(Int)
  OpPublish(Int)
  OpBisect(Int)
  OpCancel(Int)
  OpClockJump
  OpRevert(Int)
}

///|
fn mix_u64(acc : UInt64, v : UInt64) -> UInt64 {
  splitmix64_mix(acc ^ (v + 0x9E3779B97F4A7C15UL))
}

///|
/// Execute one single-threaded deterministic schedule for `seed` directly
/// against the REAL `CommitQueue` + `SimEnv` (`ValidationServices`).
fn run_one_dst_schedule(
  seed : UInt64,
  faults : FaultConfig,
  summary : DstCampaignSummary,
) -> (Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int, String, UInt64) {
  ignore(summary)
  let tc = "tc:sha256:dst-m4"
  let init_digests : Map[String, String] = {
    "def:1": "if:sha256:def1:v1",
    "def:2": "if:sha256:def2:v1",
  }
  let env = SimEnv::new(seed, "rev:0", init_digests, tc, faults)
  let cache = @q.InMemoryEvidenceCache::new()
  let queue = @q.CommitQueue::new_quint_domain(
    env.services,
    toolchain_digest=tc,
    cache=cache.as_adapter(),
  )
  let rng = env.rng
  let sched : SimScheduler[SimOp] = SimScheduler::new()

  // Mix three adversarial schedule families so EVERY protocol mechanism
  // (speculative A/A+B/A+B+C batching, bisection on "Passes Alone, Fails Together",
  // read-set conflict replay, revert-as-ordinary-candidate, hotspot lease contention,
  // stale-evidence attacks, worker crashes, test timeouts, and mid-flight cancels)
  // is exercised tens of thousands to hundreds of thousands of times across 1M schedules.
  let family = rng.next_int(4)
  if family == 0 {
    // Family 0 (25%): Revert-focused schedule — land cand 1, then propose cand 3 as revert!
    sched.enqueue(OpPropose(1))
    sched.enqueue(OpPropose(2))
    sched.enqueue(OpValidate(1))
    sched.enqueue(OpEnqueue(1))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
    sched.enqueue(OpRevert(3))
    sched.enqueue(OpValidate(3))
    sched.enqueue(OpEnqueue(3))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
    sched.enqueue(OpValidate(2))
    sched.enqueue(OpReplay(2))
    sched.enqueue(OpValidate(2))
    sched.enqueue(OpEnqueue(2))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
  } else if family == 1 {
    // Family 1 (25%): Speculative batch A+B+C + "Passes Alone, Fails Together" bisection!
    for cid in 1..<=3 {
      sched.enqueue(OpPropose(cid))
      sched.enqueue(OpValidate(cid))
      sched.enqueue(OpEnqueue(cid))
    }
    sched.enqueue(OpSpecEval(3))
    sched.enqueue(OpSpecEval(2))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpBisect(3))
    sched.enqueue(OpBisect(2))
    sched.enqueue(OpPublish(3))
    sched.enqueue(OpPublish(2))
    sched.enqueue(OpPublish(1))
    sched.enqueue(OpReplay(2))
    sched.enqueue(OpReplay(3))
    sched.enqueue(OpValidate(2))
    sched.enqueue(OpEnqueue(2))
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpPublish(1))
  } else {
    // Family 2 & 3 (50%): Free-form adversarial fault storm across all 3 candidates!
    for cid in 1..<=3 {
      sched.enqueue(OpPropose(cid))
    }
    let extra_ops = 10 + rng.next_int(8)
    for _ in 0..<extra_ops {
      let cid = 1 + rng.next_int(3)
      let roll = rng.next_int(100)
      if roll < 13 {
        sched.enqueue(OpLease(cid))
      } else if roll < 28 {
        sched.enqueue(OpValidate(cid))
      } else if roll < 36 {
        sched.enqueue(OpStaleAttack(cid))
      } else if roll < 50 {
        sched.enqueue(OpEnqueue(cid))
      } else if roll < 61 {
        sched.enqueue(OpReplay(cid))
      } else if roll < 74 {
        sched.enqueue(OpSpecEval(1 + rng.next_int(3)))
      } else if roll < 83 {
        sched.enqueue(OpPublish(1 + rng.next_int(3)))
      } else if roll < 90 {
        sched.enqueue(OpBisect(1 + rng.next_int(3)))
      } else if roll < 95 {
        sched.enqueue(OpCancel(cid))
      } else if roll < 98 {
        sched.enqueue(OpClockJump)
      } else {
        sched.enqueue(OpRevert(cid))
      }
    }
    for cid in 1..<=3 {
      sched.enqueue(OpValidate(cid))
      sched.enqueue(OpEnqueue(cid))
    }
    sched.enqueue(OpSpecEval(1))
    sched.enqueue(OpSpecEval(2))
    sched.enqueue(OpBisect(2))
    sched.enqueue(OpPublish(2))
    sched.enqueue(OpPublish(1))
  }
  // Always inject 1-2 adversarial faults (stale evidence / cancel / clock jump) into every family
  sched.enqueue(OpStaleAttack(1 + rng.next_int(3)))
  if rng.chance_bps(3000) {
    sched.enqueue(OpCancel(1 + rng.next_int(3)))
  }
  if rng.chance_bps(2500) {
    sched.enqueue(OpClockJump)
  }

  let mut steps : Int64 = 0L
  let mut inv_checks : Int64 = 0L
  let mut stale_rejected : Int64 = 0L
  let mut violations = 0
  let mut first_detail = ""

  while !sched.is_empty() {
    let op = match sched.next_event(rng, faults.reorder_bps, env.stats) {
      Some(o) => o
      None => break
    }
    steps = steps + 1L
    match op {
      OpPropose(cid) => {
        let shape = 1 + rng.next_int(4)
        let req_hs = rng.chance_bps(3000)
        let alone_ok = !rng.chance_bps(1200)
        ignore(queue.step_quint(StepPropose(cid, shape, req_hs, alone_ok)))
        if req_hs {
          ignore(
            queue.acquire_lease(
              @q.quint_cand_key(cid),
              @q.quint_hotspot_key(1),
              ttl_ms=500L,
            ),
          )
        }
      }
      OpLease(cid) =>
        if rng.chance_bps(7000) {
          ignore(
            queue.acquire_lease(
              @q.quint_cand_key(cid),
              @q.quint_hotspot_key(1),
              ttl_ms=500L,
            ),
          )
        } else {
          ignore(
            queue.release_lease(
              @q.quint_cand_key(cid),
              @q.quint_hotspot_key(1),
            ),
          )
        }
      OpValidate(cid) => {
        // Real validation goes through SimEnv.services.tests (injects crashes, timeouts, stale attacks!)
        let key = @q.quint_cand_key(cid)
        match queue.candidates.get(key) {
          Some(c) if c.status == Proposed => {
            // Attach a real obligation so SimEnv.services.tests executes under fault injection!
            if c.obligations.is_empty() {
              c.obligations.push({
                id: "ob:unit:\{cid}:g\{c.generation}",
                kind: UnitTest,
                subject_candidate: key,
                closure_digest: c.closure_digest,
                target_pkg: "pkg_\{cid}",
              })
            }
            ignore(queue.validate_candidate(key))
          }
          _ => ()
        }
      }
      OpStaleAttack(cid) => {
        // Explicit adversarial attack: supply forged evidence for WRONG closure or WRONG candidate!
        let key = @q.quint_cand_key(cid)
        match queue.candidates.get(key) {
          Some(c) if c.status == Proposed => {
            let wrong_cand = rng.chance_bps(5000)
            let forged : @rt.EvidenceVerdict = {
              evidence_id: "ev:forged:\{cid}",
              subject_candidate: if wrong_cand { "cand:999" } else { key },
              closure_digest: if wrong_cand {
                c.closure_digest
              } else {
                "cl:sha256:WRONG_CLOSURE"
              },
              obligation_id: "ob:forged",
              status: Passed,
              verification_method: "moon-test",
              toolchain_digest: tc,
              receipt_digest: "rcpt:forged",
              duration_ms: 1L,
              superseded: false,
            }
            match queue.validate_candidate(key, external_verdicts=[forged]) {
              Err(_) => {
                stale_rejected = stale_rejected + 1L
                env.stats.stale_evidence_attacks = env.stats.stale_evidence_attacks +
                  1
              }
              Ok(_) => {
                // CRITICAL BUG if forged evidence was ever accepted!
                violations = violations + 1
                if first_detail.is_empty() {
                  first_detail = "forged stale/wrong-candidate evidence was accepted!"
                }
              }
            }
          }
          _ => ()
        }
      }
      OpEnqueue(cid) => ignore(queue.step_quint(StepEnqueue(cid)))
      OpReplay(cid) => {
        let replay_ok = !rng.chance_bps(2000)
        ignore(queue.step_quint(StepReplay(cid, replay_ok)))
      }
      OpSpecEval(k) => {
        // Real whole-program check goes through SimEnv.services.compiler (injects "Passes Alone, Fails Together" & crashes!)
        if k >= 1 && k <= queue.queue.length() {
          ignore(queue.eval_spec_batch(k))
        }
      }
      OpPublish(k) => {
        if k >= 1 && k <= queue.queue.length() {
          ignore(queue.publish_batch(k))
        }
      }
      OpBisect(k) => {
        if k >= 1 && k <= queue.queue.length() {
          ignore(queue.bisect_batch(k))
        }
      }
      OpCancel(cid) => {
        if rng.chance_bps(faults.cancel_bps * 5) {
          match
            queue.cancel_candidate(
              @q.quint_cand_key(cid),
              UserRequested("dst-cancel"),
            ) {
            Ok(_) => env.stats.cancellations = env.stats.cancellations + 1
            Err(_) => ()
          }
        }
      }
      OpClockJump => {
        if rng.chance_bps(faults.lease_expire_bps * 5) {
          (env.clock.advance_ms)(600L)
          let reaped = queue.leases.reap_expired((env.clock.now_ms)())
          if !reaped.is_empty() {
            env.stats.lease_expiries = env.stats.lease_expiries +
              reaped.length()
          }
        }
      }
      OpRevert(cid) => {
        if queue.head_rev_seq >= 1 {
          let shape = 1 + rng.next_int(4)
          let target = 1 + rng.next_int(queue.head_rev_seq)
          ignore(queue.step_quint(StepProposeRevert(cid, shape, target)))
        }
      }
    }

    // Check ALL 5 global commit invariants after EVERY step!
    inv_checks = inv_checks + 1L
    let invs = queue.check_invariants()
    if !invs.is_empty() {
      violations = violations + invs.length()
      if first_detail.is_empty() {
        first_detail = @debug.to_string(invs[0])
      }
      break
    }
  }

  // Final end-of-schedule invariant check
  inv_checks = inv_checks + 1L
  let final_invs = queue.check_invariants()
  if !final_invs.is_empty() {
    violations = violations + final_invs.length()
    if first_detail.is_empty() {
      first_detail = @debug.to_string(final_invs[0])
    }
  }

  let m = queue.metrics
  let mut h = seed
  h = mix_u64(h, queue.head_rev_seq.to_uint64())
  h = mix_u64(h, m.commits.to_uint64())
  h = mix_u64(h, m.replays.to_uint64())
  h = mix_u64(h, m.bisections.to_uint64())
  h = mix_u64(h, m.cancellations.to_uint64())
  h = mix_u64(h, m.reverts_landed.to_uint64())
  h = mix_u64(h, stale_rejected.reinterpret_as_uint64())
  h = mix_u64(h, (env.clock.now_ms)().reinterpret_as_uint64())

  (
    steps,
    inv_checks,
    m.commits.to_int64(),
    m.replays.to_int64(),
    m.replay_conflicts.to_int64(),
    m.bisections.to_int64(),
    m.cancellations.to_int64(),
    m.reverts_landed.to_int64(),
    stale_rejected,
    env.stats.worker_crashes.to_int64(),
    env.stats.test_timeouts.to_int64(),
    env.stats.midflight_callers.to_int64(),
    env.stats.reorders.to_int64(),
    env.stats.lease_expiries.to_int64(),
    violations,
    first_detail,
    h,
  )
}

///|
/// Execute `num_schedules` deterministic seeded DST schedules (e.g. 1,000,000 for M4)
/// against the REAL `hoskinson/agentic_queue::CommitQueue`.
pub fn run_dst_campaign(
  base_seed : UInt64,
  num_schedules : Int,
  faults : FaultConfig,
) -> DstCampaignSummary {
  let empty_summary : DstCampaignSummary = {
    base_seed,
    schedules_run: 0,
    total_steps: 0L,
    total_invariant_checks: 0L,
    total_commits_landed: 0L,
    total_replays: 0L,
    total_replay_conflicts: 0L,
    total_bisections: 0L,
    total_cancellations: 0L,
    total_reverts_landed: 0L,
    total_stale_attacks_rejected: 0L,
    total_worker_crashes: 0L,
    total_test_timeouts: 0L,
    total_midflight_callers: 0L,
    total_reorders: 0L,
    total_lease_expiries: 0L,
    invariant_violations: 0,
    first_violation_seed: 0UL,
    first_violation_detail: "",
    campaign_checksum: 0UL,
  }

  let mut total_steps : Int64 = 0L
  let mut total_invariant_checks : Int64 = 0L
  let mut total_commits_landed : Int64 = 0L
  let mut total_replays : Int64 = 0L
  let mut total_replay_conflicts : Int64 = 0L
  let mut total_bisections : Int64 = 0L
  let mut total_cancellations : Int64 = 0L
  let mut total_reverts_landed : Int64 = 0L
  let mut total_stale_attacks_rejected : Int64 = 0L
  let mut total_worker_crashes : Int64 = 0L
  let mut total_test_timeouts : Int64 = 0L
  let mut total_midflight_callers : Int64 = 0L
  let mut total_reorders : Int64 = 0L
  let mut total_lease_expiries : Int64 = 0L
  let mut invariant_violations = 0
  let mut first_violation_seed = 0UL
  let mut first_violation_detail = ""
  let mut checksum = splitmix64_mix(base_seed)

  for i in 0..<num_schedules {
    let sched_seed = splitmix64_mix(base_seed + i.to_uint64())
    let (
      steps,
      inv_checks,
      commits,
      replays,
      replay_conflicts,
      bisections,
      cancels,
      reverts,
      stale_rej,
      crashes,
      timeouts,
      midflight,
      reorders,
      lease_exp,
      viol,
      detail,
      h,
    ) = run_one_dst_schedule(sched_seed, faults, empty_summary)
    total_steps = total_steps + steps
    total_invariant_checks = total_invariant_checks + inv_checks
    total_commits_landed = total_commits_landed + commits
    total_replays = total_replays + replays
    total_replay_conflicts = total_replay_conflicts + replay_conflicts
    total_bisections = total_bisections + bisections
    total_cancellations = total_cancellations + cancels
    total_reverts_landed = total_reverts_landed + reverts
    total_stale_attacks_rejected = total_stale_attacks_rejected + stale_rej
    total_worker_crashes = total_worker_crashes + crashes
    total_test_timeouts = total_test_timeouts + timeouts
    total_midflight_callers = total_midflight_callers + midflight
    total_reorders = total_reorders + reorders
    total_lease_expiries = total_lease_expiries + lease_exp
    checksum = mix_u64(checksum, h)
    if viol > 0 {
      if invariant_violations == 0 {
        first_violation_seed = sched_seed
        first_violation_detail = detail
      }
      invariant_violations = invariant_violations + viol
    }
  }

  {
    base_seed,
    schedules_run: num_schedules,
    total_steps,
    total_invariant_checks,
    total_commits_landed,
    total_replays,
    total_replay_conflicts,
    total_bisections,
    total_cancellations,
    total_reverts_landed,
    total_stale_attacks_rejected,
    total_worker_crashes,
    total_test_timeouts,
    total_midflight_callers,
    total_reorders,
    total_lease_expiries,
    invariant_violations,
    first_violation_seed,
    first_violation_detail,
    campaign_checksum: checksum,
  }
}

///|
/// Prove exact seed reproducibility by running the same seeded schedule campaign
/// twice from scratch and confirming bit-identical outcomes and checksum.
pub fn verify_dst_reproducibility(
  seed : UInt64,
  schedules : Int,
  faults : FaultConfig,
) -> (Bool, DstCampaignSummary) {
  let run1 = run_dst_campaign(seed, schedules, faults)
  let run2 = run_dst_campaign(seed, schedules, faults)
  (run1 == run2, run1)
}

///|
pub fn dst_summary_to_json(s : DstCampaignSummary) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["base_seed"] = Json::string(s.base_seed.to_string())
  obj["schedules_run"] = Json::number(s.schedules_run.to_double())
  obj["total_steps"] = Json::number(s.total_steps.to_double())
  obj["total_invariant_checks"] = Json::number(
    s.total_invariant_checks.to_double(),
  )
  obj["total_commits_landed"] = Json::number(s.total_commits_landed.to_double())
  obj["total_replays"] = Json::number(s.total_replays.to_double())
  obj["total_replay_conflicts"] = Json::number(
    s.total_replay_conflicts.to_double(),
  )
  obj["total_bisections"] = Json::number(s.total_bisections.to_double())
  obj["total_cancellations"] = Json::number(s.total_cancellations.to_double())
  obj["total_reverts_landed"] = Json::number(s.total_reverts_landed.to_double())
  obj["total_stale_attacks_rejected"] = Json::number(
    s.total_stale_attacks_rejected.to_double(),
  )
  obj["total_worker_crashes"] = Json::number(s.total_worker_crashes.to_double())
  obj["total_test_timeouts"] = Json::number(s.total_test_timeouts.to_double())
  obj["total_midflight_callers"] = Json::number(
    s.total_midflight_callers.to_double(),
  )
  obj["total_reorders"] = Json::number(s.total_reorders.to_double())
  obj["total_lease_expiries"] = Json::number(s.total_lease_expiries.to_double())
  obj["invariant_violations"] = Json::number(s.invariant_violations.to_double())
  obj["first_violation_seed"] = Json::string(s.first_violation_seed.to_string())
  obj["first_violation_detail"] = Json::string(s.first_violation_detail)
  obj["campaign_checksum"] = Json::string(s.campaign_checksum.to_string())
  Json::object(obj)
}
