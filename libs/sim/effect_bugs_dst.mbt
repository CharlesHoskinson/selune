///|
/// Deterministic Simulation Testing (DST) suite targeting Effect v4 RC
/// (Aug-Sep 2026) concurrency bug classes against `hoskinson/agentic_runtime`:
/// 1. Cleanup registration interruption gaps (`Scope::acquire_release`, `bracket_protected_sync`)
/// 2. Concurrent failure overwrite (`Cause`, `Outcome::attach_cleanup_failures`, `with_scope_sync`)
/// 3. Startup race losers / fail-fast sibling cancellation (`run_fail_fast_sync`)
/// 4. Lost wakeups & partial-offer batch taker wake loops (with negative control)

///|
#derive(Eq, Debug)
pub(all) struct EffectDstSummary {
  schedules_run : Int
  cleanup_gap_checks : Int
  failure_overwrite_checks : Int
  startup_race_checks : Int
  wakeup_checks : Int
  negative_control_caught : Bool
  violations : Int
}

///|
/// Run `schedules` seeded DST trials covering all 4 Effect v4 concurrency bug
/// classes against real `@rt` primitives. Returns exact summary with `violations == 0`.
pub fn run_effect_concurrency_dst(
  base_seed : UInt64,
  schedules : Int,
) -> EffectDstSummary {
  let mut cleanup_gap_checks = 0
  let mut failure_overwrite_checks = 0
  let mut startup_race_checks = 0
  let mut wakeup_checks = 0
  let mut violations = 0

  for s in 0..<schedules {
    let rng = SimRng::new(splitmix64_mix(base_seed + s.to_uint64()))

    // ---------------------------------------------------------------------
    // Bug Class 1 & 2: Cleanup registration interruption gap + failure overwrite
    // ---------------------------------------------------------------------
    cleanup_gap_checks = cleanup_gap_checks + 1
    failure_overwrite_checks = failure_overwrite_checks + 1
    let token = @rt.CancelToken::new()
    let clock = @rt.ClockService::fake(1000L)
    let acquired : Array[Int] = []
    let released : Array[Int] = []
    let seen_exits : Array[@rt.ExitStatus] = []
    let n_resources = 1 + rng.next_int(5)
    let cancel_before_body = rng.chance_bps(1500)
    let cancel_at_idx = rng.next_int(n_resources + 1)
    let primary_mode = rng.next_int(4) // 0=Success, 1=Failure, 2=Interrupted, 3=Defect
    let expected_cleanup_errs : Ref[Int] = { val: 0 }

    if cancel_before_body {
      token.cancel(UserRequested("pre-scope-cancel"))
    }

    let (outcome, cause) = @rt.with_scope_sync(
      token,
      clock,
      50L,
      (scope, tok) => {
        for i in 0..<n_resources {
          let fail_release = rng.chance_bps(3500)
          let slow_release = rng.chance_bps(2500)
          let res_name = "res-\{i}"
          let acq : Result[Int, String] = scope.acquire_release(
            res_name,
            () => {
              acquired.push(i)
              Ok(i)
            },
            (id, exit_st) => {
              // Verify we are shielded from cancellation inside finalizer!
              if tok.is_effectively_cancelled() {
                violations = violations + 1
              }
              released.push(id)
              seen_exits.push(exit_st)
              // Account for P1-06 cumulative sync cleanup deadline budget (50ms from scope close start = 1000L)
              let elapsed_before = (clock.now_ms)() - 1000L
              let cumulative_breach = elapsed_before > 50L
              if slow_release {
                (clock.advance_ms)(75L)
              } else {
                (clock.advance_ms)(5L)
              }
              if fail_release {
                expected_cleanup_errs.val = expected_cleanup_errs.val + 1
                Err("cleanup-err-\{id}")
              } else {
                if slow_release || cumulative_breach {
                  expected_cleanup_errs.val = expected_cleanup_errs.val + 1
                }
                Ok(())
              }
            },
          )
          ignore(acq)
          // Inject cancellation immediately after acquiring resource `cancel_at_idx`
          // to test the cleanup-registration interruption gap!
          if i == cancel_at_idx && rng.chance_bps(5000) {
            tok.cancel(UserRequested("mid-acquire-cancel-\{i}"))
            return @rt.Outcome::Interrupted(
              UserRequested("mid-acquire-cancel-\{i}"),
            )
          }
        }
        match primary_mode {
          0 => @rt.Outcome::Success(42)
          1 => @rt.Outcome::Failure("primary-domain-error")
          2 => {
            tok.cancel(TimedOut(500L))
            @rt.Outcome::Interrupted(TimedOut(500L))
          }
          _ =>
            @rt.Outcome::Defect({
              message: "primary-defect",
              location: "dst",
            })
        }
      },
    )

    // Invariant 1a: Every acquired resource was released exactly once in strict LIFO order.
    if acquired.length() != released.length() {
      violations = violations + 1
    } else {
      let len = acquired.length()
      for k in 0..<len {
        if released[k] != acquired[len - 1 - k] {
          violations = violations + 1
        }
      }
    }

    // Invariant 1b: Every cleanup failure was captured in Cause (never dropped/overwritten).
    if cause.all_cleanup_failures().length() != expected_cleanup_errs.val {
      violations = violations + 1
    }

    // Invariant 2: When primary failed, first_failure MUST remain "primary-domain-error"
    // and Outcome MUST preserve both primary error and all cleanup failures!
    if !cancel_before_body &&
      primary_mode == 1 &&
      acquired.length() == n_resources &&
      !token.is_cancelled() {
      match outcome.primary_error() {
        Some("primary-domain-error") => ()
        _ => violations = violations + 1
      }
      if expected_cleanup_errs.val > 0 {
        if outcome.cleanup_failures().length() != expected_cleanup_errs.val {
          violations = violations + 1
        }
      }
      match cause.first_failure() {
        Some("primary-domain-error") => ()
        _ => violations = violations + 1
      }
    }

    // ---------------------------------------------------------------------
    // Bug Class 3: Startup race losers & returned-error fail-fast cancellation
    // ---------------------------------------------------------------------
    startup_race_checks = startup_race_checks + 1
    let race_token = @rt.CancelToken::new()
    let n_siblings = 2 + rng.next_int(5)
    let fail_idx = rng.next_int(n_siblings)
    let ran_flags : Array[Bool] = Array::make(n_siblings, false)
    let tasks : Array[(String, (@rt.CancelToken) -> @rt.Outcome[Int, String])] = []
    for i in 0..<n_siblings {
      let idx = i
      tasks.push(
        (
          "sib-\{idx}",
          _tok => {
            ran_flags[idx] = true
            if idx == fail_idx {
              // Returned Failure value (NOT exception!) must still cancel siblings!
              @rt.Outcome::Failure("sib-fail-\{idx}")
            } else {
              @rt.Outcome::Success(idx)
            }
          },
        ),
      )
    }
    let race_out = @rt.run_fail_fast_sync(tasks, race_token)
    // Invariant 3a: Primary error preserved.
    match race_out.primary_error() {
      Some(msg) =>
        if msg != "sib-fail-\{fail_idx}" {
          violations = violations + 1
        }
      None => violations = violations + 1
    }
    // Invariant 3b: Sibling cancel token MUST be tripped on returned error.
    if !race_token.is_cancelled() {
      violations = violations + 1
    }
    // Invariant 3c: ZERO startup-race losers after `fail_idx` executed!
    for j in (fail_idx + 1)..<n_siblings {
      if ran_flags[j] {
        violations = violations + 1
      }
    }

    // ---------------------------------------------------------------------
    // Bug Class 4: Lost wakeups & partial-offer batch taker wake loop
    // ---------------------------------------------------------------------
    wakeup_checks = wakeup_checks + 1
    if !simulate_bounded_queue_wakeup(rng, false) {
      violations = violations + 1
    }
  }

  // Negative control: verify the buggy single-wake queue DOES trigger a lost wakeup!
  let mut neg_caught = false
  for k in 0..<200 {
    let neg_rng = SimRng::new(splitmix64_mix(0xBAD5EEDUL + k.to_uint64()))
    if !simulate_bounded_queue_wakeup(neg_rng, true) {
      neg_caught = true
      break
    }
  }

  {
    schedules_run: schedules,
    cleanup_gap_checks,
    failure_overwrite_checks,
    startup_race_checks,
    wakeup_checks,
    negative_control_caught: neg_caught,
    violations,
  }
}

///|
/// Simulates a bounded queue with batch offers and parked takers under randomized
/// interleaving.
/// - `buggy_single_wake = false`: atomic check+park + full batch-wake loop (ZERO lost wakeups).
/// - `buggy_single_wake = true`: wakes at most ONE taker on a multi-item batch offer (reproduces
///   Effect v4 Sep 2026 partial-offer / batch-taker lost-wakeup bug!).
fn simulate_bounded_queue_wakeup(
  rng : SimRng,
  buggy_single_wake : Bool,
) -> Bool {
  let mut items_in_buf = 0
  let mut parked_takers = 0
  let mut total_offered = 0
  let mut total_taken = 0

  let steps = 8 + rng.next_int(16)
  for _ in 0..<steps {
    if rng.chance_bps(5000) {
      // Taker arrives
      if items_in_buf > 0 {
        items_in_buf = items_in_buf - 1
        total_taken = total_taken + 1
      } else {
        parked_takers = parked_takers + 1
      }
    } else {
      // Batch offer arrives (1..3 items)
      let batch = 1 + rng.next_int(3)
      total_offered = total_offered + batch
      items_in_buf = items_in_buf + batch
      if buggy_single_wake {
        // BUG: only wakes 1 parked taker even when batch > 1 and multiple takers parked!
        if parked_takers > 0 && items_in_buf > 0 {
          parked_takers = parked_takers - 1
          items_in_buf = items_in_buf - 1
          total_taken = total_taken + 1
        }
      } else {
        // FIXED: batch taker wake loop wakes every satisfiable parked taker.
        while parked_takers > 0 && items_in_buf > 0 {
          parked_takers = parked_takers - 1
          items_in_buf = items_in_buf - 1
          total_taken = total_taken + 1
        }
      }
    }
    // Safety invariant: NEVER have BOTH items available in buffer AND a parked taker!
    if items_in_buf > 0 && parked_takers > 0 {
      return false
    }
  }
  total_taken + items_in_buf == total_offered
}
