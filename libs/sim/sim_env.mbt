///|
/// Single-threaded deterministic simulation environment implementing
/// `@rt.ValidationServices` with zero direct system calls and full seeded fault
/// injection (worker crashes, test timeouts, message/commit reordering,
/// mid-flight new callers "Passes Alone, Fails Together", stale evidence
/// attacks, lease expiry, and mid-flight cancellations).

///|
#derive(Eq, Debug)
pub(all) struct FaultConfig {
  /// Probability (bps, 0..10000) a validation worker crashes (`ToolError`).
  worker_crash_bps : Int
  /// Probability (bps) a test obligation times out (`Timeout`, never upgraded).
  test_timeout_bps : Int
  /// Probability (bps) the scheduler reorders queued/in-flight events.
  reorder_bps : Int
  /// Probability (bps) a multi-candidate batch hits "Passes Alone, Fails Together".
  midflight_caller_bps : Int
  /// Probability (bps) an attacker / buggy cache returns stale-closure or wrong-candidate evidence.
  stale_evidence_attack_bps : Int
  /// Probability (bps) an in-flight candidate is cancelled mid-step.
  cancel_bps : Int
  /// Probability (bps) a simulated clock jump expires short hotspot leases.
  lease_expire_bps : Int
}

///|
pub fn FaultConfig::clean() -> FaultConfig {
  {
    worker_crash_bps: 0,
    test_timeout_bps: 0,
    reorder_bps: 0,
    midflight_caller_bps: 0,
    stale_evidence_attack_bps: 0,
    cancel_bps: 0,
    lease_expire_bps: 0,
  }
}

///|
/// Default aggressive fault profile for the 1,000,000-schedule M4 DST gate.
pub fn FaultConfig::adversarial() -> FaultConfig {
  {
    worker_crash_bps: 400,
    test_timeout_bps: 500,
    reorder_bps: 2500,
    midflight_caller_bps: 1200,
    stale_evidence_attack_bps: 800,
    cancel_bps: 1000,
    lease_expire_bps: 600,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SimFaultStats {
  mut worker_crashes : Int
  mut test_timeouts : Int
  mut reorders : Int
  mut midflight_callers : Int
  mut stale_evidence_attacks : Int
  mut cancellations : Int
  mut lease_expiries : Int
  mut process_faults : Int
}

///|
pub fn SimFaultStats::new() -> SimFaultStats {
  {
    worker_crashes: 0,
    test_timeouts: 0,
    reorders: 0,
    midflight_callers: 0,
    stale_evidence_attacks: 0,
    cancellations: 0,
    lease_expiries: 0,
    process_faults: 0,
  }
}

///|
pub fn SimFaultStats::add_from(
  self : SimFaultStats,
  other : SimFaultStats,
) -> Unit {
  self.worker_crashes = self.worker_crashes + other.worker_crashes
  self.test_timeouts = self.test_timeouts + other.test_timeouts
  self.reorders = self.reorders + other.reorders
  self.midflight_callers = self.midflight_callers + other.midflight_callers
  self.stale_evidence_attacks = self.stale_evidence_attacks +
    other.stale_evidence_attacks
  self.cancellations = self.cancellations + other.cancellations
  self.lease_expiries = self.lease_expiries + other.lease_expiries
  self.process_faults = self.process_faults + other.process_faults
}

///|
/// Single-threaded deterministic scheduler supporting seeded reordering.
pub struct SimScheduler[T] {
  ready : Array[T]
  mut dispatched : Int
}

///|
pub fn[T] SimScheduler::new() -> SimScheduler[T] {
  { ready: [], dispatched: 0 }
}

///|
pub fn[T] SimScheduler::enqueue(self : SimScheduler[T], item : T) -> Unit {
  self.ready.push(item)
}

///|
pub fn[T] SimScheduler::is_empty(self : SimScheduler[T]) -> Bool {
  self.ready.is_empty()
}

///|
pub fn[T] SimScheduler::len(self : SimScheduler[T]) -> Int {
  self.ready.length()
}

///|
/// Pop the next scheduled event, injecting deterministic reordering according to
/// `reorder_bps` using the single shared `SimRng`.
pub fn[T] SimScheduler::next_event(
  self : SimScheduler[T],
  rng : SimRng,
  reorder_bps : Int,
  stats : SimFaultStats,
) -> T? {
  self.next_indexed_event(rng, reorder_bps, stats).map(fn(event) { event.1 })
}

///|
/// Like `next_event`, and also returns the index of the event in `ready`.
fn[T] SimScheduler::next_indexed_event(
  self : SimScheduler[T],
  rng : SimRng,
  reorder_bps : Int,
  stats : SimFaultStats,
) -> (Int, T)? {
  let n = self.ready.length()
  if n == 0 {
    return None
  }
  let idx = if n > 1 && rng.chance_bps(reorder_bps) {
    stats.reorders = stats.reorders + 1
    rng.next_int(n)
  } else {
    0
  }
  let chosen = self.ready.remove(idx)
  self.dispatched = self.dispatched + 1
  Some((idx, chosen))
}

///|
/// Full deterministic simulated environment wrapping `@rt.ValidationServices`.
pub struct SimEnv {
  rng : SimRng
  faults : FaultConfig
  stats : SimFaultStats
  toolchain_digest : String
  clock : @rt.ClockService
  trace : @rt.TraceService
  store : @rt.ProjectStore
  services : @rt.ValidationServices
}

///|
/// Construct a completely deterministic `SimEnv` where `seed` is the sole source
/// of nondeterminism across clock, filesystem/Git store, compiler, test runner,
/// proof runner, and subprocesses.
pub fn SimEnv::new(
  seed : UInt64,
  initial_rev : String,
  initial_digests : Map[String, String],
  toolchain_digest : String,
  faults : FaultConfig,
) -> SimEnv {
  let rng = SimRng::new(seed)
  let stats = SimFaultStats::new()
  let clock = @rt.ClockService::fake(1000L)
  let trace = @rt.TraceService::in_memory()
  let store = @rt.ProjectStore::in_memory(initial_rev, initial_digests)

  let compiler : @rt.CompilerService = {
    check_package: (_wt, cand_id, pkg, closure_digest) => {
      let dur = (3 + rng.next_int(12)).to_int64()
      (clock.advance_ms)(dur)
      if rng.chance_bps(faults.worker_crash_bps) {
        stats.worker_crashes = stats.worker_crashes + 1
        {
          status: ToolError,
          subject_candidate: cand_id,
          closure_digest,
          toolchain_digest,
          receipt_digest: "rcpt:crash:\{cand_id}:\{pkg}",
          diagnostics: ["injected worker crash during package check"],
          duration_ms: dur,
        }
      } else {
        {
          status: Passed,
          subject_candidate: cand_id,
          closure_digest,
          toolchain_digest,
          receipt_digest: "rcpt:pkg:\{cand_id}:\{pkg}:\{closure_digest}",
          diagnostics: [],
          duration_ms: dur,
        }
      }
    },
    check_whole_program: (_wt, cand_ids, batch_closure_digest) => {
      let dur = (10 + rng.next_int(25) * cand_ids.length()).to_int64()
      (clock.advance_ms)(dur)
      let joined = join_ids(cand_ids)
      if rng.chance_bps(faults.worker_crash_bps) {
        stats.worker_crashes = stats.worker_crashes + 1
        {
          status: ToolError,
          subject_candidate: joined,
          closure_digest: batch_closure_digest,
          toolchain_digest,
          receipt_digest: "rcpt:wp-crash:\{joined}",
          diagnostics: ["injected worker crash during whole-program check"],
          duration_ms: dur,
        }
      } else if cand_ids.length() >= 2 &&
        rng.chance_bps(faults.midflight_caller_bps) {
        // "Passes Alone, Fails Together": mid-flight new caller / trait conflict!
        stats.midflight_callers = stats.midflight_callers + 1
        {
          status: Failed,
          subject_candidate: joined,
          closure_digest: batch_closure_digest,
          toolchain_digest,
          receipt_digest: "rcpt:wp-paft:\{joined}",
          diagnostics: [
            "injected mid-flight caller incompatibility (Passes Alone, Fails Together)",
          ],
          duration_ms: dur,
        }
      } else {
        {
          status: Passed,
          subject_candidate: joined,
          closure_digest: batch_closure_digest,
          toolchain_digest,
          receipt_digest: "rcpt:wp:\{joined}:\{batch_closure_digest}",
          diagnostics: [],
          duration_ms: dur,
        }
      }
    },
  }

  let tests : @rt.TestService = {
    run_obligation: (_wt, spec) => {
      let dur = (5 + rng.next_int(30)).to_int64()
      (clock.advance_ms)(dur)
      if rng.chance_bps(faults.worker_crash_bps) {
        stats.worker_crashes = stats.worker_crashes + 1
        {
          evidence_id: "ev:crash:\{spec.subject_candidate}:\{spec.id}",
          subject_candidate: spec.subject_candidate,
          closure_digest: spec.closure_digest,
          obligation_id: spec.id,
          status: ToolError,
          verification_method: "moon-test",
          toolchain_digest,
          receipt_digest: "rcpt:crash",
          duration_ms: dur,
          superseded: false,
        }
      } else if rng.chance_bps(faults.test_timeout_bps) {
        stats.test_timeouts = stats.test_timeouts + 1
        {
          evidence_id: "ev:timeout:\{spec.subject_candidate}:\{spec.id}",
          subject_candidate: spec.subject_candidate,
          closure_digest: spec.closure_digest,
          obligation_id: spec.id,
          status: Timeout,
          verification_method: "moon-test",
          toolchain_digest,
          receipt_digest: "rcpt:timeout",
          duration_ms: dur + 120000L,
          superseded: false,
        }
      } else if rng.chance_bps(faults.stale_evidence_attack_bps) {
        // Stale evidence attack: returns Passed verdict stamped for a DIFFERENT closure!
        stats.stale_evidence_attacks = stats.stale_evidence_attacks + 1
        {
          evidence_id: "ev:stale:\{spec.subject_candidate}:\{spec.id}",
          subject_candidate: spec.subject_candidate,
          closure_digest: "cl:sha256:STALE_ATTACK_\{spec.closure_digest}",
          obligation_id: spec.id,
          status: Passed,
          verification_method: "moon-test",
          toolchain_digest,
          receipt_digest: "rcpt:stale",
          duration_ms: dur,
          superseded: false,
        }
      } else {
        {
          evidence_id: "ev:test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
          subject_candidate: spec.subject_candidate,
          closure_digest: spec.closure_digest,
          obligation_id: spec.id,
          status: Passed,
          verification_method: "moon-test",
          toolchain_digest,
          receipt_digest: "rcpt:test:\{spec.subject_candidate}:\{spec.id}",
          duration_ms: dur,
          superseded: false,
        }
      }
    },
  }

  let proofs : @rt.ProofService = {
    run_proof: (_wt, spec) => {
      let dur = (2 + rng.next_int(10)).to_int64()
      (clock.advance_ms)(dur)
      {
        evidence_id: "ev:proof:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Unsupported,
        verification_method: "moon-prove",
        toolchain_digest,
        receipt_digest: "rcpt:proof",
        duration_ms: dur,
        superseded: false,
      }
    },
  }

  let processes : @rt.ProcessService = {
    exec: req => {
      let dur = (1 + rng.next_int(10)).to_int64()
      (clock.advance_ms)(dur)
      if rng.chance_bps(faults.worker_crash_bps) {
        stats.process_faults = stats.process_faults + 1
        @rt.Outcome::Failure({
          message: "injected subprocess crash: \{req.program}",
          timed_out: false,
        })
      } else if rng.chance_bps(faults.test_timeout_bps) {
        stats.process_faults = stats.process_faults + 1
        @rt.Outcome::Failure({
          message: "injected subprocess timeout: \{req.program}",
          timed_out: true,
        })
      } else {
        @rt.Outcome::Success({
          exit_code: 0,
          stdout: "sim:\{req.program}",
          stderr: "",
          duration_ms: dur,
        })
      }
    },
  }

  let services : @rt.ValidationServices = {
    store,
    compiler,
    tests,
    proofs,
    processes,
    clock,
    trace,
  }
  { rng, faults, stats, toolchain_digest, clock, trace, store, services }
}

///|
fn join_ids(ids : Array[String]) -> String {
  let sb = StringBuilder()
  for i in 0..<ids.length() {
    if i > 0 {
      sb.write_string("+")
    }
    sb.write_string(ids[i])
  }
  sb.to_string()
}
