///|
/// Schema of a step-by-step record of one DST schedule.
pub const DST_TRACE_SCHEMA : String = "selune-dst-trace/1"

///|
const MAX_TRACE_STEPS : Int32 = 4096

///|
#derive(Eq, Debug)
pub(all) struct DstCandidateTrace {
  id : String
  status : String
  evidence_ids : Array[String]
}

///|
/// One step. `pending` is the ordered list before the choice, duplicates
/// included. The quiescence phase has no pending list and no index (-1).
/// `outcome` lists the queue results, or why the simulator called nothing.
/// `services` lists cache lookups and calls to the simulated services.
#derive(Eq, Debug)
pub(all) struct DstTraceStep {
  step : Int32
  phase : String
  pending : Array[String]
  chosen_index : Int32
  operation : String
  outcome : Array[String]
  services : Array[String]
  time_ms : Int64
  candidates : Array[DstCandidateTrace]
  evidence_ledger_size : Int32
  accepted_commits : Int32
}

///|
/// A recorded schedule: the settings that reproduce it, its steps and its
/// summary. `truncated` says that the run had more steps than the record.
#derive(Eq, Debug)
pub(all) struct DstTrace {
  revision : String
  schedule_seed : UInt64
  mutant : DstMutant
  faults : FaultConfig
  check_liveness : Bool
  max_quiescence_steps : Int32
  truncated : Bool
  steps : Array[DstTraceStep]
  result : DstScheduleResult
}

///|
/// Runs one schedule and records each step. Recording changes no scheduling
/// decision, result or checksum.
pub fn record_dst_schedule(
  schedule_seed : UInt64,
  faults : FaultConfig,
  mutant~ : DstMutant = Clean,
  check_liveness~ : Bool = true,
  max_quiescence_steps~ : Int32 = 64,
  revision~ : String = "unknown",
  max_steps~ : Int32 = MAX_TRACE_STEPS,
) -> DstTrace {
  let rec = StepRecorder::new(true, max_steps)
  let result = run_dst_schedule(
    schedule_seed, faults, mutant, check_liveness, max_quiescence_steps, rec,
  )
  {
    revision,
    schedule_seed,
    mutant,
    faults,
    check_liveness,
    max_quiescence_steps,
    truncated: rec.truncated,
    steps: rec.steps,
    result,
  }
}

///|
/// Collects the steps of one run. An inactive recorder builds no text.
priv struct StepRecorder {
  active : Bool
  max_steps : Int32
  steps : Array[DstTraceStep]
  mut truncated : Bool
  mut phase : String
  mut pending : Array[String]
  mut chosen_index : Int32
  mut operation : String
  mut outcome : Array[String]
  mut services : Array[String]
}

///|
fn StepRecorder::new(active : Bool, max_steps : Int32) -> StepRecorder {
  {
    active,
    max_steps,
    steps: [],
    truncated: false,
    phase: "",
    pending: [],
    chosen_index: -1,
    operation: "",
    outcome: [],
    services: [],
  }
}

///|
fn StepRecorder::begin(
  self : StepRecorder,
  phase : String,
  pending : Array[SimOp],
  chosen_index : Int32,
  operation : () -> String,
) -> Unit {
  if self.active {
    self.phase = phase
    self.pending = pending.map(fn(op) { @debug.to_string(op) })
    self.chosen_index = chosen_index
    self.operation = operation()
    self.outcome = []
    self.services = []
  }
}

///|
fn StepRecorder::note(self : StepRecorder, text : () -> String) -> Unit {
  if self.active {
    self.outcome.push(text())
  }
}

///|
fn StepRecorder::service(self : StepRecorder, text : () -> String) -> Unit {
  if self.active {
    self.services.push(text())
  }
}

///|
fn StepRecorder::finish(
  self : StepRecorder,
  queue : @q.CommitQueue,
  cand_keys : Array[String],
  time_ms : Int64,
) -> Unit {
  if !self.active {
    return
  }
  if self.steps.length() >= self.max_steps {
    self.truncated = true
    return
  }
  let candidates : Array[DstCandidateTrace] = []
  for id in cand_keys {
    if queue.candidates.get(id) is Some(c) {
      candidates.push({
        id,
        status: @debug.to_string(c.status),
        evidence_ids: c.evidence_ids.copy(),
      })
    }
  }
  self.steps.push({
    step: self.steps.length() + 1,
    phase: self.phase,
    pending: self.pending,
    chosen_index: self.chosen_index,
    operation: self.operation,
    outcome: if self.outcome.is_empty() {
      ["no queue call"]
    } else {
      self.outcome
    },
    services: self.services,
    time_ms,
    candidates,
    evidence_ledger_size: queue.evidence_ledger.length(),
    accepted_commits: queue.accepted_commits.length(),
  })
}

///|
/// Records what the simulated services answer.
fn StepRecorder::watch_services(
  self : StepRecorder,
  services : @rt.ValidationServices,
) -> @rt.ValidationServices {
  if !self.active {
    return services
  }
  let verdict = fn(kind : String, v : @rt.EvidenceVerdict) {
    self.service(() => {
      "fresh \{kind} \{v.obligation_id}: \{@debug.to_string(v.status)}, evidence \{v.evidence_id}, closure \{v.closure_digest}, \{v.duration_ms} ms"
    })
  }
  let check = fn(kind : String, r : @rt.CheckResult) {
    self.service(() => {
      "\{kind} \{r.subject_candidate}: \{@debug.to_string(r.status)}, \{r.duration_ms} ms"
    })
  }
  {
    ..services,
    store: {
      ..services.store,
      publish_atomic: (expected, next, ids, digests) => {
        let r = (services.store.publish_atomic)(expected, next, ids, digests)
        self.service(() => {
          match r {
            Ok(rev) => "store published \{rev}"
            Err(e) => "store refused publish: \{e.code}: \{e.message}"
          }
        })
        r
      },
    },
    compiler: {
      check_package: (wt, cand, pkg, closure) => {
        let r = (services.compiler.check_package)(wt, cand, pkg, closure)
        check("package check", r)
        r
      },
      check_whole_program: (wt, cands, closure) => {
        let r = (services.compiler.check_whole_program)(wt, cands, closure)
        check("whole-program check", r)
        r
      },
    },
    tests: {
      run_obligation: (wt, spec) => {
        let v = (services.tests.run_obligation)(wt, spec)
        verdict("test", v)
        v
      },
    },
    proofs: {
      run_proof: (wt, spec) => {
        let v = (services.proofs.run_proof)(wt, spec)
        verdict("proof", v)
        v
      },
    },
  }
}

///|
/// Records cache lookups, so a cached verdict differs from a fresh call.
fn StepRecorder::watch_cache(
  self : StepRecorder,
  cache : @q.EvidenceCacheAdapter,
) -> @q.EvidenceCacheAdapter {
  if !self.active {
    return cache
  }
  {
    ..cache,
    lookup: key => {
      let r = (cache.lookup)(key)
      self.service(() => {
        match r {
          Ok(Some(v)) =>
            "cache hit \{key.obligation_id}: \{@debug.to_string(v.status)}, evidence \{v.evidence_id}"
          Ok(None) => "cache miss \{key.obligation_id}"
          Err(e) => "cache unavailable: \{e}"
        }
      })
      r
    },
  }
}

///|
/// The queue as the simulator calls it. Each method calls the real queue and
/// records the result. Use `raw` to read queue state.
priv struct TracedQueue {
  raw : @q.CommitQueue
  candidates : Map[String, @q.CandidateState]
  rec : StepRecorder
}

///|
fn TracedQueue::new(raw : @q.CommitQueue, rec : StepRecorder) -> TracedQueue {
  { raw, candidates: raw.candidates, rec, }
}

///|
fn[T] TracedQueue::returned(
  self : TracedQueue,
  call : () -> String,
  result : Result[T, @q.QueueError],
  detail : (T) -> String,
) -> Result[T, @q.QueueError] {
  self.rec.note(() => {
    match result {
      Ok(value) => "\{call()} returned \{detail(value)}"
      Err(e) => "\{call()} returned \{@debug.to_string(e)}"
    }
  })
  result
}

///|
fn TracedQueue::step_quint(
  self : TracedQueue,
  action : @q.QueueAction,
) -> Result[Unit, @q.QueueError] {
  self.returned(() => @debug.to_string(action), self.raw.step_quint(action), _ => {
    "Ok"
  })
}

///|
fn TracedQueue::acquire_lease(
  self : TracedQueue,
  cand_id : String,
  resource : String,
  ttl_ms~ : Int64,
) -> Result[@q.Lease, @q.QueueError] {
  self.returned(
    () => "acquire_lease(\{cand_id}, \{resource})",
    self.raw.acquire_lease(cand_id, resource, ttl_ms~),
    lease => "Ok, expires at \{lease.expires_at_ms} ms",
  )
}

///|
fn TracedQueue::release_lease(
  self : TracedQueue,
  cand_id : String,
  resource : String,
) -> Result[Unit, @q.QueueError] {
  self.returned(
    () => "release_lease(\{cand_id}, \{resource})",
    self.raw.release_lease(cand_id, resource),
    _ => "Ok",
  )
}

///|
fn TracedQueue::validate_candidate(
  self : TracedQueue,
  cand_id : String,
  external_verdicts~ : Array[@rt.EvidenceVerdict] = [],
) -> Result[@q.CandidateState, @q.QueueError] {
  self.returned(
    () => {
      if external_verdicts.is_empty() {
        "validate_candidate(\{cand_id})"
      } else {
        "validate_candidate(\{cand_id}, \{external_verdicts.length()} external verdicts)"
      }
    },
    self.raw.validate_candidate(cand_id, external_verdicts~),
    c => @debug.to_string(c.status),
  )
}

///|
fn TracedQueue::enqueue_candidate(
  self : TracedQueue,
  cand_id : String,
) -> Result[Unit, @q.QueueError] {
  self.returned(
    () => "enqueue_candidate(\{cand_id})",
    self.raw.enqueue_candidate(cand_id),
    _ => "Ok",
  )
}

///|
fn TracedQueue::replay_candidate(
  self : TracedQueue,
  cand_id : String,
) -> Result[@q.CandidateState, @q.QueueError] {
  self.returned(
    () => "replay_candidate(\{cand_id})",
    self.raw.replay_candidate(cand_id),
    c => @debug.to_string(c.status),
  )
}

///|
fn TracedQueue::cancel_candidate(
  self : TracedQueue,
  cand_id : String,
  reason : @rt.CancelReason,
) -> Result[Unit, @q.QueueError] {
  self.returned(
    () => "cancel_candidate(\{cand_id})",
    self.raw.cancel_candidate(cand_id, reason),
    _ => "Ok",
  )
}

///|
fn TracedQueue::eval_spec_batch(
  self : TracedQueue,
  k : Int32,
) -> Result[@q.SpecOutcome, @q.QueueError] {
  self.returned(() => "eval_spec_batch(\{k})", self.raw.eval_spec_batch(k), outcome => {
    @debug.to_string(outcome)
  })
}

///|
fn TracedQueue::publish_batch(
  self : TracedQueue,
  k : Int32,
) -> Result[Array[@q.CommitAuditRecord], @q.QueueError] {
  self.returned(() => "publish_batch(\{k})", self.raw.publish_batch(k), records => {
    "commits " + records.map(fn(r) { "\{r.cand_id} at \{r.rev}" }).join(", ")
  })
}

///|
fn TracedQueue::bisect_batch(
  self : TracedQueue,
  k : Int32,
) -> Result[Array[String], @q.QueueError] {
  self.returned(() => "bisect_batch(\{k})", self.raw.bisect_batch(k), ids => {
    "[" + ids.join(", ") + "]"
  })
}

///|
fn strings_json(items : Array[String]) -> Json {
  Json::array(items.map(fn(item) { Json::string(item) }))
}

///|
fn int_json(value : Int32) -> Json {
  Json::number(value.to_double())
}

///|
/// Field order is the order in which a comparison reports differences.
fn DstTraceStep::to_json_value(self : DstTraceStep) -> Json {
  Json::object({
    "step": int_json(self.step),
    "phase": Json::string(self.phase),
    "pending": strings_json(self.pending),
    "chosen_index": int_json(self.chosen_index),
    "operation": Json::string(self.operation),
    "outcome": strings_json(self.outcome),
    "services": strings_json(self.services),
    "time_ms": Json::number(self.time_ms.to_double()),
    "candidates": Json::array(
      self.candidates.map(fn(c) {
        Json::object({
          "id": Json::string(c.id),
          "status": Json::string(c.status),
          "evidence_ids": strings_json(c.evidence_ids),
        })
      }),
    ),
    "evidence_ledger_size": int_json(self.evidence_ledger_size),
    "accepted_commits": int_json(self.accepted_commits),
  })
}

///|
fn fault_fields(f : FaultConfig) -> Array[(String, Int32)] {
  [
    ("worker_crash_bps", f.worker_crash_bps),
    ("test_timeout_bps", f.test_timeout_bps),
    ("reorder_bps", f.reorder_bps),
    ("midflight_caller_bps", f.midflight_caller_bps),
    ("stale_evidence_attack_bps", f.stale_evidence_attack_bps),
    ("cancel_bps", f.cancel_bps),
    ("lease_expire_bps", f.lease_expire_bps),
  ]
}

///|
pub fn dst_trace_to_json(t : DstTrace) -> Json {
  let faults : Map[String, Json] = Map([])
  for field in fault_fields(t.faults) {
    faults[field.0] = int_json(field.1)
  }
  Json::object({
    "schema": Json::string(DST_TRACE_SCHEMA),
    "revision": Json::string(t.revision),
    "schedule_seed": Json::string(t.schedule_seed.to_string()),
    "mutant": Json::string(dst_mutant_name(t.mutant)),
    "faults": Json::object(faults),
    "check_liveness": Json::boolean(t.check_liveness),
    "max_quiescence_steps": int_json(t.max_quiescence_steps),
    "truncated": Json::boolean(t.truncated),
    "steps": Json::array(t.steps.map(fn(s) { s.to_json_value() })),
    "schedule": dst_schedule_result_to_json(t.result),
  })
}
