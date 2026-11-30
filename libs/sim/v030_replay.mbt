///|
/// Selune v0.3.0 Deterministic Typed-Effect Simulator & Versioned Replay Engine
/// (`SCR-014`, `SCR-015`).
///
/// Design invariants:
/// - Clock, timers, entropy, network, disk, and commit queues are injected through
///   explicit typed interfaces with zero ambient system I/O or randomness.
/// - Distinct PRNG streams separate scheduler ordering decisions from actor-local
///   entropy (`DualStreamRng`), preventing cross-stream perturbation.
/// - Versioned replay files (`V030_REPLAY_FORMAT_VERSION`, `V030_SCHEDULER_FORMAT_VERSION`,
///   `V030_TRACE_FORMAT_VERSION`) serialize canonically and preserve `minimized_schedule`
///   beside `master_seed`.
/// - Schedule minimization (ddmin + single-step fixpoint) preserves exact `FailureIdentity`.
/// - Exact first-divergent-event detection compares normalized canonical trace lines
///   and SHA-256 prefix/full digests bit-for-bit.

///|
pub const V030_REPLAY_FORMAT_VERSION : Int = 1

///|
pub const V030_SCHEDULER_FORMAT_VERSION : Int = 1

///|
pub const V030_TRACE_FORMAT_VERSION : Int = 1

///|
/// Separate deterministic PRNG streams for scheduler decisions vs per-actor entropy (`SCR-014`).
pub struct DualStreamRng {
  master_seed : UInt64
  scheduler : SimRng
  priv actors : Map[Int, SimRng]
}

///|
pub fn DualStreamRng::new(master_seed : UInt64) -> DualStreamRng {
  let sched_seed = splitmix64_mix(master_seed ^ 0x5343484544554C45UL)
  { master_seed, scheduler: SimRng::new(sched_seed), actors: Map([]) }
}

///|
/// Return the dedicated scheduler PRNG stream (isolated from all actor draws).
pub fn DualStreamRng::scheduler_rng(self : DualStreamRng) -> SimRng {
  self.scheduler
}

///|
/// Return or lazily initialize the isolated PRNG stream for `actor_id`.
/// Never perturbs `self.scheduler` or any other actor's stream.
pub fn DualStreamRng::actor_rng(self : DualStreamRng, actor_id : Int) -> SimRng {
  match self.actors.get(actor_id) {
    Some(r) => r
    None => {
      let actor_seed = splitmix64_mix(
        self.master_seed ^
        0x4143544F525F524EUL ^
        splitmix64_mix(actor_id.to_uint64()),
      )
      let r = SimRng::new(actor_seed)
      self.actors[actor_id] = r
      r
    }
  }
}

///|
pub fn DualStreamRng::scheduler_draws(self : DualStreamRng) -> UInt64 {
  self.scheduler.draw_count()
}

///|
pub fn DualStreamRng::actor_draws(self : DualStreamRng, actor_id : Int) -> UInt64 {
  match self.actors.get(actor_id) {
    Some(r) => r.draw_count()
    None => 0UL
  }
}

///|
/// Configured bounds for every simulated queue (`SCR-015`).
#derive(Eq, Debug)
pub(all) struct QueueBoundsConfig {
  max_net_inflight : Int
  max_disk_pending : Int
  max_timers : Int
  max_commit_queue : Int
}

///|
pub fn QueueBoundsConfig::default_v030() -> QueueBoundsConfig {
  {
    max_net_inflight: 64,
    max_disk_pending: 32,
    max_timers: 32,
    max_commit_queue: 16,
  }
}

///|
/// Explicit liveness assumptions: eventual progress is asserted ONLY when all
/// required environmental assumptions hold (`SCR-015`).
#derive(Eq, Debug)
pub(all) struct LivenessAssumptions {
  assume_partitions_heal : Bool
  assume_stalls_clear : Bool
  max_quiescence_steps : Int
}

///|
pub fn LivenessAssumptions::default_safety_only() -> LivenessAssumptions {
  {
    assume_partitions_heal: false,
    assume_stalls_clear: false,
    max_quiescence_steps: 32,
  }
}

///|
pub fn LivenessAssumptions::eventual_progress() -> LivenessAssumptions {
  {
    assume_partitions_heal: true,
    assume_stalls_clear: true,
    max_quiescence_steps: 32,
  }
}

///|
/// Crash / fault injection points along the journal -> sync -> publish -> ack pipeline (`SCR-015`).
#derive(Eq, Debug)
pub(all) enum ReplayCrashStage {
  NoCrash
  BeforeJournal
  AfterJournalBeforeSync
  TornJournal
  SyncFailure
  AfterSyncBeforePublish
  AfterPublishBeforeAck
  AfterAck
}

///|
/// Executable deterministic schedule step (fully serializable inside a versioned `ReplayFile`).
#derive(Eq, Debug)
pub(all) enum ScheduledStep {
  AdvanceClock(Int64)
  ScheduleTimer(Int, Int, Int64, String)
  CancelTimer(Int, Int)
  ActorDrawEntropy(Int, String)
  SendNet(Int, Int, String, Int64)
  InjectPartition(Int, Int, Bool)
  InjectDuplicateNet(Int)
  InjectByzantineNet(Int, String)
  InjectQueueStall(Bool)
  SubmitCommit(Int, Int, String)
  CancelCommit(Int, Int)
  FlushCommit(Int, ReplayCrashStage)
  StageDelayedDiskWrite(Int, Int, String, Int64)
  RecoverNode(Int)
  DeliverDueStep
  CheckLiveness
}

///|
/// Typed effect operations recorded in the normalized canonical trace (`SCR-014`).
#derive(Eq, Debug)
pub(all) enum TypedEffectOp {
  ClockAdvance(Int64)
  TimerSchedule(Int, Int64, String)
  TimerFire(Int, String)
  TimerCancel(Int, Bool)
  EntropyDraw(String, UInt64)
  NetSend(Int, Int, Int, String, Int64)
  NetDeliver(Int, Int, Int, String)
  NetDrop(Int, String)
  NetDuplicate(Int, Int)
  NetPartition(Int, Int, Bool)
  DiskWrite(Int, String, Bool)
  DiskSync(Int)
  DiskTornWrite(Int)
  QueueSubmit(Int, Int)
  QueueBackpressure(String, Int, Int)
  QueueCancel(Int, Bool)
  CommitPublish(Int, String, Int)
  CommitIdempotentRetry(Int, String)
  NodeCrash(String)
  NodeRecover(String)
  LivenessCheck(Bool, String)
  InvariantCheck(String, Bool, String)
}

///|
#derive(Eq, Debug)
pub(all) struct TypedEffectEvent {
  seq : Int
  time_ms : Int64
  actor_id : Int
  op : TypedEffectOp
}

///|
/// Stable failure identity preserved across schedule minimization (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct FailureIdentity {
  invariant_id : String
  error_class : String
  actor_id : Int
}

///|
#derive(Eq, Debug)
pub(all) enum ReplayInvariantVerdict {
  Passed
  Failed(FailureIdentity)
}

///|
/// Controlled fault/bug mutants for verifying invariant detection, minimization,
/// and exact first-divergent-event reporting.
#derive(Eq, Debug)
pub(all) enum ReplayMutant {
  Clean
  BypassQueueBound
  DoubleApplyOnRetry
  LeakSlotOnCancel
  CorruptRootOnTornWrite
  DivergeAtEvent(Int)
}

///|
/// Canonical normalized replay trace and cryptographic digest (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct NormalizedTrace {
  trace_version : Int
  events : Array[TypedEffectEvent]
  canonical_lines : Array[String]
  trace_digest : String
  verdict : ReplayInvariantVerdict
  first_failing_event : Int?
}

///|
/// Exact pinpointing of the first event where two normalized traces diverge (`SCR-014`, `SCR-033`).
#derive(Eq, Debug)
pub(all) struct TraceDivergence {
  event_index : Int
  expected_event : String
  actual_event : String
  common_prefix_digest : String
  expected_trace_digest : String
  actual_trace_digest : String
  verdict_mismatch : Bool
}

///|
/// Versioned deterministic replay file (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct ReplayFile {
  format_version : Int
  scheduler_version : Int
  trace_version : Int
  scenario : String
  master_seed : UInt64
  bounds : QueueBoundsConfig
  liveness : LivenessAssumptions
  schedule : Array[ScheduledStep]
  minimized_schedule : Array[ScheduledStep]?
  expected_verdict : ReplayInvariantVerdict?
  expected_trace_digest : String?
}

///|
/// Full result of executing a versioned `ReplayFile`.
#derive(Eq, Debug)
pub(all) struct ReplayRunResult {
  trace : NormalizedTrace
  final_time_ms : Int64
  committed_blocks : Int
  committed_root_hex : String
  max_net_observed : Int
  max_disk_observed : Int
  max_timers_observed : Int
  max_commit_queue_observed : Int
  scheduler_draws : UInt64
  divergence_vs_expected : TraceDivergence?
}

///|
/// Result of minimizing a failing schedule while preserving exact `FailureIdentity` (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct MinimizationResult {
  original_len : Int
  minimized_len : Int
  preserved_failure : FailureIdentity
  attempts : Int
  minimized_file : ReplayFile
  minimized_trace : NormalizedTrace
}

///|
fn v030_utf8_encode(text : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in text {
    let cp = ch.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn v030_sha256_hex(text : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(v030_utf8_encode(text)))
}

///|
fn v030_hash_lines(lines : Array[String], count : Int) -> String {
  let sb = StringBuilder(capacity=count * 64 + 32)
  sb.write_string("selune.v030.trace.v")
  sb.write_string(V030_TRACE_FORMAT_VERSION.to_string())
  sb.write_char('\n')
  let lim = if count < lines.length() { count } else { lines.length() }
  for i = 0; i < lim; i = i + 1 {
    sb.write_string(lines[i])
    sb.write_char('\n')
  }
  "sha256:" + v030_sha256_hex(sb.to_string())
}

///|
fn v030_u64_to_hex(v : UInt64) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=16)
  for i = 0; i < 16; i = i + 1 {
    let shift = (15 - i) * 4
    let nib = ((v >> shift) & 0xFUL).to_int()
    sb.write_char(lut.get_char(nib).unwrap())
  }
  sb.to_string()
}

///|
fn v030_hex_to_u64(s : String) -> UInt64? {
  if s.length() == 0 || s.length() > 16 {
    return None
  }
  let mut acc = 0UL
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let d = if c >= 48 && c <= 57 {
      c - 48
    } else if c >= 97 && c <= 102 {
      c - 97 + 10
    } else if c >= 65 && c <= 70 {
      c - 65 + 10
    } else {
      return None
    }
    acc = (acc << 4) | d.to_uint64()
  }
  Some(acc)
}

///|
fn crash_stage_to_str(stage : ReplayCrashStage) -> String {
  match stage {
    NoCrash => "none"
    BeforeJournal => "before_journal"
    AfterJournalBeforeSync => "after_journal_before_sync"
    TornJournal => "torn_journal"
    SyncFailure => "sync_failure"
    AfterSyncBeforePublish => "after_sync_before_publish"
    AfterPublishBeforeAck => "after_publish_before_ack"
    AfterAck => "after_ack"
  }
}

///|
fn crash_stage_from_str(s : String) -> ReplayCrashStage? {
  match s {
    "none" => Some(NoCrash)
    "before_journal" => Some(BeforeJournal)
    "after_journal_before_sync" => Some(AfterJournalBeforeSync)
    "torn_journal" => Some(TornJournal)
    "sync_failure" => Some(SyncFailure)
    "after_sync_before_publish" => Some(AfterSyncBeforePublish)
    "after_publish_before_ack" => Some(AfterPublishBeforeAck)
    "after_ack" => Some(AfterAck)
    _ => None
  }
}

///|
fn v030_json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  sb.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 {
      sb.write_string("\\\"")
    } else if cu == 92 {
      sb.write_string("\\\\")
    } else if cu == 10 {
      sb.write_string("\\n")
    } else if cu == 13 {
      sb.write_string("\\r")
    } else if cu == 9 {
      sb.write_string("\\t")
    } else {
      sb.write_char(cu.unsafe_to_char())
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
/// Format one `TypedEffectEvent` into a platform-independent canonical ASCII trace line.
pub fn TypedEffectEvent::canonical_line(self : TypedEffectEvent) -> String {
  let op_str = match self.op {
    ClockAdvance(dt) => "clock.advance(dt=" + dt.to_string() + ")"
    TimerSchedule(tid, fire_at, tag) =>
      "timer.schedule(id=" +
      tid.to_string() +
      ",fire_at=" +
      fire_at.to_string() +
      ",tag=" +
      tag +
      ")"
    TimerFire(tid, tag) =>
      "timer.fire(id=" + tid.to_string() + ",tag=" + tag + ")"
    TimerCancel(tid, ok) =>
      "timer.cancel(id=" + tid.to_string() + ",ok=" + ok.to_string() + ")"
    EntropyDraw(purpose, val) =>
      "entropy.draw(purpose=" + purpose + ",val=" + v030_u64_to_hex(val) + ")"
    NetSend(mid, from_a, to_a, payload, deliver_at) =>
      "net.send(id=" +
      mid.to_string() +
      ",from=" +
      from_a.to_string() +
      ",to=" +
      to_a.to_string() +
      ",payload=" +
      payload +
      ",deliver_at=" +
      deliver_at.to_string() +
      ")"
    NetDeliver(mid, from_a, to_a, payload) =>
      "net.deliver(id=" +
      mid.to_string() +
      ",from=" +
      from_a.to_string() +
      ",to=" +
      to_a.to_string() +
      ",payload=" +
      payload +
      ")"
    NetDrop(mid, reason) =>
      "net.drop(id=" + mid.to_string() + ",reason=" + reason + ")"
    NetDuplicate(orig_id, copy_id) =>
      "net.dup(orig=" +
      orig_id.to_string() +
      ",copy=" +
      copy_id.to_string() +
      ")"
    NetPartition(a, b, on) =>
      "net.partition(a=" +
      a.to_string() +
      ",b=" +
      b.to_string() +
      ",on=" +
      on.to_string() +
      ")"
    DiskWrite(seq, root_hex, synced) =>
      "disk.write(seq=" +
      seq.to_string() +
      ",root=" +
      root_hex +
      ",synced=" +
      synced.to_string() +
      ")"
    DiskSync(seq) => "disk.sync(seq=" + seq.to_string() + ")"
    DiskTornWrite(seq) => "disk.torn(seq=" + seq.to_string() + ")"
    QueueSubmit(seq, depth) =>
      "queue.submit(seq=" +
      seq.to_string() +
      ",depth=" +
      depth.to_string() +
      ")"
    QueueBackpressure(queue_name, cur, max_bound) =>
      "queue.backpressure(queue=" +
      queue_name +
      ",cur=" +
      cur.to_string() +
      ",max=" +
      max_bound.to_string() +
      ")"
    QueueCancel(seq, released) =>
      "queue.cancel(seq=" +
      seq.to_string() +
      ",released=" +
      released.to_string() +
      ")"
    CommitPublish(seq, root_hex, apply_count) =>
      "commit.publish(seq=" +
      seq.to_string() +
      ",root=" +
      root_hex +
      ",applied=" +
      apply_count.to_string() +
      ")"
    CommitIdempotentRetry(seq, root_hex) =>
      "commit.idempotent(seq=" + seq.to_string() + ",root=" + root_hex + ")"
    NodeCrash(phase) => "node.crash(phase=" + phase + ")"
    NodeRecover(outcome) => "node.recover(outcome=" + outcome + ")"
    LivenessCheck(ok, detail) =>
      "liveness.check(ok=" + ok.to_string() + ",detail=" + detail + ")"
    InvariantCheck(inv_id, ok, detail) =>
      "inv.check(id=" +
      inv_id +
      ",ok=" +
      ok.to_string() +
      ",detail=" +
      detail +
      ")"
  }
  "#" +
  self.seq.to_string() +
  "@t=" +
  self.time_ms.to_string() +
  ":a=" +
  self.actor_id.to_string() +
  ":" +
  op_str
}

///|
fn encode_step_json(step : ScheduledStep) -> String {
  match step {
    AdvanceClock(dt) =>
      "{\"op\":\"advance_clock\",\"dt\":" + dt.to_string() + "}"
    ScheduleTimer(actor_id, tid, delay_ms, tag) =>
      "{\"op\":\"schedule_timer\",\"actor\":" +
      actor_id.to_string() +
      ",\"tid\":" +
      tid.to_string() +
      ",\"delay\":" +
      delay_ms.to_string() +
      ",\"tag\":" +
      v030_json_escape(tag) +
      "}"
    CancelTimer(actor_id, tid) =>
      "{\"op\":\"cancel_timer\",\"actor\":" +
      actor_id.to_string() +
      ",\"tid\":" +
      tid.to_string() +
      "}"
    ActorDrawEntropy(actor_id, purpose) =>
      "{\"op\":\"draw_entropy\",\"actor\":" +
      actor_id.to_string() +
      ",\"purpose\":" +
      v030_json_escape(purpose) +
      "}"
    SendNet(from_a, to_a, payload, delay_ms) =>
      "{\"op\":\"send_net\",\"from\":" +
      from_a.to_string() +
      ",\"to\":" +
      to_a.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      ",\"delay\":" +
      delay_ms.to_string() +
      "}"
    InjectPartition(a, b, on) =>
      "{\"op\":\"partition\",\"a\":" +
      a.to_string() +
      ",\"b\":" +
      b.to_string() +
      ",\"on\":" +
      on.to_string() +
      "}"
    InjectDuplicateNet(mid) =>
      "{\"op\":\"duplicate_net\",\"mid\":" + mid.to_string() + "}"
    InjectByzantineNet(mid, forged) =>
      "{\"op\":\"byzantine_net\",\"mid\":" +
      mid.to_string() +
      ",\"forged\":" +
      v030_json_escape(forged) +
      "}"
    InjectQueueStall(stalled) =>
      "{\"op\":\"queue_stall\",\"stalled\":" + stalled.to_string() + "}"
    SubmitCommit(actor_id, block_seq, payload) =>
      "{\"op\":\"submit_commit\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      "}"
    CancelCommit(actor_id, block_seq) =>
      "{\"op\":\"cancel_commit\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      "}"
    FlushCommit(actor_id, stage) =>
      "{\"op\":\"flush_commit\",\"actor\":" +
      actor_id.to_string() +
      ",\"stage\":" +
      v030_json_escape(crash_stage_to_str(stage)) +
      "}"
    StageDelayedDiskWrite(actor_id, block_seq, payload, delay_ms) =>
      "{\"op\":\"delayed_disk_write\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      ",\"delay\":" +
      delay_ms.to_string() +
      "}"
    RecoverNode(actor_id) =>
      "{\"op\":\"recover_node\",\"actor\":" + actor_id.to_string() + "}"
    DeliverDueStep => "{\"op\":\"deliver_due\"}"
    CheckLiveness => "{\"op\":\"check_liveness\"}"
  }
}

///|
fn encode_steps_array(steps : Array[ScheduledStep]) -> String {
  let sb = StringBuilder(capacity=steps.length() * 48 + 4)
  sb.write_char('[')
  for i = 0; i < steps.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(encode_step_json(steps[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn encode_verdict_json(v : ReplayInvariantVerdict) -> String {
  match v {
    Passed => "{\"status\":\"passed\"}"
    Failed(fid) =>
      "{\"status\":\"failed\",\"invariant_id\":" +
      v030_json_escape(fid.invariant_id) +
      ",\"error_class\":" +
      v030_json_escape(fid.error_class) +
      ",\"actor_id\":" +
      fid.actor_id.to_string() +
      "}"
  }
}

///|
/// Serialize a versioned `ReplayFile` into deterministic canonical JSON (`SCR-014`).
pub fn ReplayFile::to_canonical_json(self : ReplayFile) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"format_version\":")
  sb.write_string(self.format_version.to_string())
  sb.write_string(",\"scheduler_version\":")
  sb.write_string(self.scheduler_version.to_string())
  sb.write_string(",\"trace_version\":")
  sb.write_string(self.trace_version.to_string())
  sb.write_string(",\"scenario\":")
  sb.write_string(v030_json_escape(self.scenario))
  sb.write_string(",\"master_seed_hex\":")
  sb.write_string(v030_json_escape(v030_u64_to_hex(self.master_seed)))
  sb.write_string(",\"bounds\":{\"max_net_inflight\":")
  sb.write_string(self.bounds.max_net_inflight.to_string())
  sb.write_string(",\"max_disk_pending\":")
  sb.write_string(self.bounds.max_disk_pending.to_string())
  sb.write_string(",\"max_timers\":")
  sb.write_string(self.bounds.max_timers.to_string())
  sb.write_string(",\"max_commit_queue\":")
  sb.write_string(self.bounds.max_commit_queue.to_string())
  sb.write_string("},\"liveness\":{\"assume_partitions_heal\":")
  sb.write_string(self.liveness.assume_partitions_heal.to_string())
  sb.write_string(",\"assume_stalls_clear\":")
  sb.write_string(self.liveness.assume_stalls_clear.to_string())
  sb.write_string(",\"max_quiescence_steps\":")
  sb.write_string(self.liveness.max_quiescence_steps.to_string())
  sb.write_string("},\"schedule\":")
  sb.write_string(encode_steps_array(self.schedule))
  sb.write_string(",\"minimized_schedule\":")
  match self.minimized_schedule {
    Some(ms) => sb.write_string(encode_steps_array(ms))
    None => sb.write_string("null")
  }
  sb.write_string(",\"expected_verdict\":")
  match self.expected_verdict {
    Some(ev) => sb.write_string(encode_verdict_json(ev))
    None => sb.write_string("null")
  }
  sb.write_string(",\"expected_trace_digest\":")
  match self.expected_trace_digest {
    Some(ed) => sb.write_string(v030_json_escape(ed))
    None => sb.write_string("null")
  }
  sb.write_char('}')
  sb.to_string()
}

///|
fn json_req_int(obj : Map[String, Json], key : String) -> Result[Int, String] {
  match obj.get(key) {
    Some(Number(n, ..)) => Ok(n.to_int())
    _ => Err("missing or non-integer field: " + key)
  }
}

///|
fn json_req_i64(obj : Map[String, Json], key : String) -> Result[Int64, String] {
  match obj.get(key) {
    Some(Number(n, ..)) => Ok(n.to_int64())
    _ => Err("missing or non-int64 field: " + key)
  }
}

///|
fn json_req_str(obj : Map[String, Json], key : String) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    _ => Err("missing or non-string field: " + key)
  }
}

///|
fn json_req_bool(obj : Map[String, Json], key : String) -> Result[Bool, String] {
  match obj.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("missing or non-bool field: " + key)
  }
}

///|
fn decode_step_json(j : Json) -> Result[ScheduledStep, String] {
  guard j is Object(obj) else { return Err("schedule step must be an object") }
  let op = match json_req_str(obj, "op") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match op {
    "advance_clock" =>
      match json_req_i64(obj, "dt") {
        Ok(dt) => Ok(AdvanceClock(dt))
        Err(e) => Err(e)
      }
    "schedule_timer" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "tid"),
          json_req_i64(obj, "delay"),
          json_req_str(obj, "tag"),
        ) {
        (Ok(a), Ok(tid), Ok(d), Ok(tag)) => Ok(ScheduleTimer(a, tid, d, tag))
        _ => Err("invalid schedule_timer step")
      }
    "cancel_timer" =>
      match (json_req_int(obj, "actor"), json_req_int(obj, "tid")) {
        (Ok(a), Ok(tid)) => Ok(CancelTimer(a, tid))
        _ => Err("invalid cancel_timer step")
      }
    "draw_entropy" =>
      match (json_req_int(obj, "actor"), json_req_str(obj, "purpose")) {
        (Ok(a), Ok(p)) => Ok(ActorDrawEntropy(a, p))
        _ => Err("invalid draw_entropy step")
      }
    "send_net" =>
      match
        (
          json_req_int(obj, "from"),
          json_req_int(obj, "to"),
          json_req_str(obj, "payload"),
          json_req_i64(obj, "delay"),
        ) {
        (Ok(f), Ok(t), Ok(p), Ok(d)) => Ok(SendNet(f, t, p, d))
        _ => Err("invalid send_net step")
      }
    "partition" =>
      match
        (
          json_req_int(obj, "a"),
          json_req_int(obj, "b"),
          json_req_bool(obj, "on"),
        ) {
        (Ok(a), Ok(b), Ok(on)) => Ok(InjectPartition(a, b, on))
        _ => Err("invalid partition step")
      }
    "duplicate_net" =>
      match json_req_int(obj, "mid") {
        Ok(mid) => Ok(InjectDuplicateNet(mid))
        Err(e) => Err(e)
      }
    "byzantine_net" =>
      match (json_req_int(obj, "mid"), json_req_str(obj, "forged")) {
        (Ok(mid), Ok(f)) => Ok(InjectByzantineNet(mid, f))
        _ => Err("invalid byzantine_net step")
      }
    "queue_stall" =>
      match json_req_bool(obj, "stalled") {
        Ok(s) => Ok(InjectQueueStall(s))
        Err(e) => Err(e)
      }
    "submit_commit" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "seq"),
          json_req_str(obj, "payload"),
        ) {
        (Ok(a), Ok(seq), Ok(p)) => Ok(SubmitCommit(a, seq, p))
        _ => Err("invalid submit_commit step")
      }
    "cancel_commit" =>
      match (json_req_int(obj, "actor"), json_req_int(obj, "seq")) {
        (Ok(a), Ok(seq)) => Ok(CancelCommit(a, seq))
        _ => Err("invalid cancel_commit step")
      }
    "flush_commit" =>
      match (json_req_int(obj, "actor"), json_req_str(obj, "stage")) {
        (Ok(a), Ok(st)) =>
          match crash_stage_from_str(st) {
            Some(cs) => Ok(FlushCommit(a, cs))
            None => Err("unknown crash stage: " + st)
          }
        _ => Err("invalid flush_commit step")
      }
    "delayed_disk_write" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "seq"),
          json_req_str(obj, "payload"),
          json_req_i64(obj, "delay"),
        ) {
        (Ok(a), Ok(seq), Ok(p), Ok(d)) =>
          Ok(StageDelayedDiskWrite(a, seq, p, d))
        _ => Err("invalid delayed_disk_write step")
      }
    "recover_node" =>
      match json_req_int(obj, "actor") {
        Ok(a) => Ok(RecoverNode(a))
        Err(e) => Err(e)
      }
    "deliver_due" => Ok(DeliverDueStep)
    "check_liveness" => Ok(CheckLiveness)
    _ => Err("unknown schedule step op: " + op)
  }
}

///|
fn decode_steps_array(arr : Array[Json]) -> Result[Array[ScheduledStep], String] {
  let out : Array[ScheduledStep] = []
  for item in arr {
    match decode_step_json(item) {
      Ok(st) => out.push(st)
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
fn decode_verdict_json(j : Json) -> Result[ReplayInvariantVerdict, String] {
  guard j is Object(obj) else { return Err("verdict must be an object") }
  let st = match json_req_str(obj, "status") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if st == "passed" {
    Ok(Passed)
  } else if st == "failed" {
    match
      (
        json_req_str(obj, "invariant_id"),
        json_req_str(obj, "error_class"),
        json_req_int(obj, "actor_id"),
      ) {
      (Ok(inv), Ok(ec), Ok(aid)) =>
        Ok(Failed({ invariant_id: inv, error_class: ec, actor_id: aid }))
      _ => Err("invalid failed verdict object")
    }
  } else {
    Err("unknown verdict status: " + st)
  }
}

///|
/// Parse and strictly version-check a serialized `ReplayFile` (`SCR-014`).
pub fn ReplayFile::from_json_str(raw : String) -> Result[ReplayFile, String] {
  let doc = @json.parse(raw) catch {
    err => return Err("invalid replay JSON: \{err}")
  }
  guard doc is Object(root) else {
    return Err("replay file root must be a JSON object")
  }
  let format_version = match json_req_int(root, "format_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let scheduler_version = match json_req_int(root, "scheduler_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let trace_version = match json_req_int(root, "trace_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if format_version != V030_REPLAY_FORMAT_VERSION {
    return Err(
      "unsupported replay format_version: " + format_version.to_string(),
    )
  }
  if scheduler_version != V030_SCHEDULER_FORMAT_VERSION {
    return Err(
      "unsupported scheduler_version: " + scheduler_version.to_string(),
    )
  }
  if trace_version != V030_TRACE_FORMAT_VERSION {
    return Err("unsupported trace_version: " + trace_version.to_string())
  }
  let scenario = match json_req_str(root, "scenario") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let seed_hex = match json_req_str(root, "master_seed_hex") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let master_seed = match v030_hex_to_u64(seed_hex) {
    Some(s) => s
    None => return Err("invalid master_seed_hex: " + seed_hex)
  }
  guard root.get("bounds") is Some(Object(bobj)) else {
    return Err("missing bounds object")
  }
  let bounds : QueueBoundsConfig = match
    (
      json_req_int(bobj, "max_net_inflight"),
      json_req_int(bobj, "max_disk_pending"),
      json_req_int(bobj, "max_timers"),
      json_req_int(bobj, "max_commit_queue"),
    ) {
    (Ok(mn), Ok(md), Ok(mt), Ok(mc)) =>
      {
        max_net_inflight: mn,
        max_disk_pending: md,
        max_timers: mt,
        max_commit_queue: mc,
      }
    _ => return Err("invalid bounds object")
  }
  guard root.get("liveness") is Some(Object(lobj)) else {
    return Err("missing liveness object")
  }
  let liveness : LivenessAssumptions = match
    (
      json_req_bool(lobj, "assume_partitions_heal"),
      json_req_bool(lobj, "assume_stalls_clear"),
      json_req_int(lobj, "max_quiescence_steps"),
    ) {
    (Ok(ph), Ok(sc), Ok(mq)) =>
      {
        assume_partitions_heal: ph,
        assume_stalls_clear: sc,
        max_quiescence_steps: mq,
      }
    _ => return Err("invalid liveness object")
  }
  guard root.get("schedule") is Some(Array(s_arr)) else {
    return Err("missing schedule array")
  }
  let schedule = match decode_steps_array(s_arr) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let minimized_schedule : Array[ScheduledStep]? = match
    root.get("minimized_schedule") {
    None | Some(Null) => None
    Some(Array(m_arr)) =>
      match decode_steps_array(m_arr) {
        Ok(ms) => Some(ms)
        Err(e) => return Err(e)
      }
    _ => return Err("invalid minimized_schedule field")
  }
  let expected_verdict : ReplayInvariantVerdict? = match
    root.get("expected_verdict") {
    None | Some(Null) => None
    Some(vj) =>
      match decode_verdict_json(vj) {
        Ok(v) => Some(v)
        Err(e) => return Err(e)
      }
  }
  let expected_trace_digest : String? = match
    root.get("expected_trace_digest") {
    None | Some(Null) => None
    Some(String(d)) => Some(d)
    _ => return Err("invalid expected_trace_digest field")
  }
  Ok({
    format_version,
    scheduler_version,
    trace_version,
    scenario,
    master_seed,
    bounds,
    liveness,
    schedule,
    minimized_schedule,
    expected_verdict,
    expected_trace_digest,
  })
}

///|
/// Compare two normalized traces and return the exact first divergent event, if any (`SCR-014`, `SCR-033`).
/// Returns `None` iff every canonical event line, length, verdict, and full trace digest match bit-for-bit.
pub fn find_first_divergent_event(
  expected : NormalizedTrace,
  actual : NormalizedTrace,
) -> TraceDivergence? {
  let n_exp = expected.canonical_lines.length()
  let n_act = actual.canonical_lines.length()
  let min_len = if n_exp < n_act { n_exp } else { n_act }
  let verdict_mismatch = expected.verdict != actual.verdict
  for i = 0; i < min_len; i = i + 1 {
    if expected.canonical_lines[i] != actual.canonical_lines[i] {
      return Some({
        event_index: i,
        expected_event: expected.canonical_lines[i],
        actual_event: actual.canonical_lines[i],
        common_prefix_digest: v030_hash_lines(expected.canonical_lines, i),
        expected_trace_digest: expected.trace_digest,
        actual_trace_digest: actual.trace_digest,
        verdict_mismatch,
      })
    }
  }
  if n_exp != n_act {
    let exp_ev = if min_len < n_exp {
      expected.canonical_lines[min_len]
    } else {
      "<end-of-trace>"
    }
    let act_ev = if min_len < n_act {
      actual.canonical_lines[min_len]
    } else {
      "<end-of-trace>"
    }
    return Some({
      event_index: min_len,
      expected_event: exp_ev,
      actual_event: act_ev,
      common_prefix_digest: v030_hash_lines(expected.canonical_lines, min_len),
      expected_trace_digest: expected.trace_digest,
      actual_trace_digest: actual.trace_digest,
      verdict_mismatch,
    })
  }
  if verdict_mismatch || expected.trace_digest != actual.trace_digest {
    return Some({
      event_index: min_len,
      expected_event: "<verdict/digest-mismatch>",
      actual_event: "<verdict/digest-mismatch>",
      common_prefix_digest: v030_hash_lines(expected.canonical_lines, min_len),
      expected_trace_digest: expected.trace_digest,
      actual_trace_digest: actual.trace_digest,
      verdict_mismatch,
    })
  }
  None
}

///|
priv struct SimTimerItem {
  timer_id : Int
  actor_id : Int
  fire_at_ms : Int64
  tag : String
}

///|
priv struct SimNetPacket {
  msg_id : Int
  from_actor : Int
  to_actor : Int
  payload : String
  deliver_at_ms : Int64
  byzantine : Bool
}

///|
priv struct SimDiskPending {
  block_seq : Int
  actor_id : Int
  candidate_root : String
  payload : String
  ready_at_ms : Int64
  delayed_commit : Bool
  synced : Bool
  published : Bool
  torn : Bool
}

///|
priv struct SimCommitTicket {
  actor_id : Int
  block_seq : Int
  payload : String
}

///|
fn partition_key(a : Int, b : Int) -> String {
  if a <= b {
    a.to_string() + ":" + b.to_string()
  } else {
    b.to_string() + ":" + a.to_string()
  }
}

///|
fn compute_next_root(prev_root : String, block_seq : Int, payload : String) -> String {
  v030_sha256_hex(
    "selune.v030.sim.root|" +
    prev_root +
    "|" +
    block_seq.to_string() +
    "|" +
    payload,
  )
}

///|
/// Execute a versioned `ReplayFile` through the deterministic typed-effect simulator (`SCR-014`, `SCR-015`).
pub fn run_v030_replay(
  file : ReplayFile,
  mutant? : ReplayMutant = Clean,
) -> ReplayRunResult {
  let rng = DualStreamRng::new(file.master_seed)
  let mut now_ms = 0L
  let timers : Array[SimTimerItem] = []
  let net_inflight : Array[SimNetPacket] = []
  let partitions : Map[String, Bool] = Map([])
  let mut next_msg_id = 1
  let disk_pending : Array[SimDiskPending] = []
  let commit_queue : Array[SimCommitTicket] = []
  let mut commit_slots_in_use = 0
  let mut queue_stalled = false
  let mut committed_root = v030_sha256_hex("selune.v030.sim.genesis")
  let committed_by_seq : Map[Int, (String, String)] = Map([])
  let applied_counts : Map[Int, Int] = Map([])
  let valid_roots : Map[String, Bool] = Map([])
  valid_roots[committed_root] = true

  let events : Array[TypedEffectEvent] = []
  let canonical_lines : Array[String] = []
  let mut verdict : ReplayInvariantVerdict = Passed
  let mut first_failing_event : Int? = None
  let mut max_net_observed = 0
  let mut max_disk_observed = 0
  let mut max_timers_observed = 0
  let mut max_commit_queue_observed = 0

  let record_event = (actor_id : Int, op : TypedEffectOp) => {
    let seq = events.length()
    let eff_op = match mutant {
      DivergeAtEvent(target_seq) if target_seq == seq =>
        match op {
          ClockAdvance(dt) => ClockAdvance(dt + 1L)
          _ => InvariantCheck("MUTANT-DIVERGE", true, "perturbed-event")
        }
      _ => op
    }
    let ev : TypedEffectEvent = { seq, time_ms: now_ms, actor_id, op: eff_op }
    events.push(ev)
    canonical_lines.push(ev.canonical_line())
  }

  let fail_invariant = (
    actor_id : Int,
    invariant_id : String,
    error_class : String,
    detail : String,
  ) => {
    let idx = events.length()
    record_event(actor_id, InvariantCheck(invariant_id, false, detail))
    if verdict == Passed {
      verdict = Failed({ invariant_id, error_class, actor_id })
      first_failing_event = Some(idx)
    }
  }

  let update_watermarks = () => {
    if net_inflight.length() > max_net_observed {
      max_net_observed = net_inflight.length()
    }
    if disk_pending.length() > max_disk_observed {
      max_disk_observed = disk_pending.length()
    }
    if timers.length() > max_timers_observed {
      max_timers_observed = timers.length()
    }
    if commit_slots_in_use > max_commit_queue_observed {
      max_commit_queue_observed = commit_slots_in_use
    }
  }

  let check_safety_invariants = (actor_id : Int) => {
    update_watermarks()
    if commit_slots_in_use > file.bounds.max_commit_queue ||
      commit_queue.length() > file.bounds.max_commit_queue {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "commit_queue_overflow",
        "commit queue exceeded max_commit_queue=" +
        file.bounds.max_commit_queue.to_string(),
      )
    }
    if net_inflight.length() > file.bounds.max_net_inflight {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "net_queue_overflow",
        "network queue exceeded max_net_inflight",
      )
    }
    if disk_pending.length() > file.bounds.max_disk_pending {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "disk_queue_overflow",
        "disk pending queue exceeded max_disk_pending",
      )
    }
    if timers.length() > file.bounds.max_timers {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "timer_queue_overflow",
        "timer queue exceeded max_timers",
      )
    }
    if commit_slots_in_use != commit_queue.length() {
      fail_invariant(
        actor_id,
        "INV-CANCEL-RELEASE",
        "slot_resource_leak",
        "commit_slots_in_use diverged from live commit_queue length",
      )
    }
    match valid_roots.get(committed_root) {
      Some(true) => ()
      _ =>
        fail_invariant(
          actor_id,
          "INV-COMMIT-ROOT",
          "invalid_committed_root",
          "committed root not certified by valid atomic publication",
        )
    }
  }

  for step in file.schedule {
    match step {
      AdvanceClock(dt) => {
        let delta = if dt < 0L { 0L } else { dt }
        now_ms = now_ms + delta
        record_event(-1, ClockAdvance(delta))
      }
      ScheduleTimer(actor_id, tid, delay_ms, tag) =>
        if timers.length() >= file.bounds.max_timers {
          record_event(
            actor_id,
            QueueBackpressure("timers", timers.length(), file.bounds.max_timers),
          )
        } else {
          let fire_at = now_ms + (if delay_ms < 0L { 0L } else { delay_ms })
          timers.push({ timer_id: tid, actor_id, fire_at_ms: fire_at, tag })
          record_event(actor_id, TimerSchedule(tid, fire_at, tag))
        }
      CancelTimer(actor_id, tid) => {
        let mut found = false
        for i = 0; i < timers.length(); i = i + 1 {
          if timers[i].timer_id == tid && timers[i].actor_id == actor_id {
            let _ = timers.remove(i)
            found = true
            break
          }
        }
        record_event(actor_id, TimerCancel(tid, found))
      }
      ActorDrawEntropy(actor_id, purpose) => {
        // Strictly uses per-actor PRNG stream; never touches scheduler stream!
        let v = rng.actor_rng(actor_id).next_u64()
        record_event(actor_id, EntropyDraw(purpose, v))
      }
      SendNet(from_a, to_a, payload, delay_ms) =>
        if net_inflight.length() >= file.bounds.max_net_inflight {
          record_event(
            from_a,
            QueueBackpressure(
              "network",
              net_inflight.length(),
              file.bounds.max_net_inflight,
            ),
          )
        } else {
          let mid = next_msg_id
          next_msg_id = next_msg_id + 1
          let deliver_at = now_ms + (if delay_ms < 0L { 0L } else { delay_ms })
          net_inflight.push({
            msg_id: mid,
            from_actor: from_a,
            to_actor: to_a,
            payload,
            deliver_at_ms: deliver_at,
            byzantine: false,
          })
          record_event(
            from_a,
            NetSend(mid, from_a, to_a, payload, deliver_at),
          )
        }
      InjectPartition(a, b, on) => {
        partitions[partition_key(a, b)] = on
        record_event(-1, NetPartition(a, b, on))
      }
      InjectDuplicateNet(mid) => {
        let mut found : SimNetPacket? = None
        for pkt in net_inflight {
          if pkt.msg_id == mid {
            found = Some(pkt)
            break
          }
        }
        match found {
          Some(pkt) =>
            if net_inflight.length() >= file.bounds.max_net_inflight {
              record_event(
                -1,
                QueueBackpressure(
                  "network",
                  net_inflight.length(),
                  file.bounds.max_net_inflight,
                ),
              )
            } else {
              let copy_id = next_msg_id
              next_msg_id = next_msg_id + 1
              net_inflight.push({ ..pkt, msg_id: copy_id })
              record_event(-1, NetDuplicate(mid, copy_id))
            }
          None => ()
        }
      }
      InjectByzantineNet(mid, forged) =>
        for i = 0; i < net_inflight.length(); i = i + 1 {
          if net_inflight[i].msg_id == mid {
            let p = net_inflight[i]
            net_inflight[i] = { ..p, payload: forged, byzantine: true }
            record_event(-1, NetDrop(mid, "byzantine_tamper_injected"))
            break
          }
        }
      InjectQueueStall(stalled) => {
        queue_stalled = stalled
        record_event(
          -1,
          QueueBackpressure(
            if stalled { "stall_on" } else { "stall_off" },
            commit_queue.length(),
            file.bounds.max_commit_queue,
          ),
        )
      }
      SubmitCommit(actor_id, block_seq, payload) => {
        let bypass = mutant == BypassQueueBound
        if !bypass && commit_slots_in_use >= file.bounds.max_commit_queue {
          record_event(
            actor_id,
            QueueBackpressure(
              "commit_queue",
              commit_slots_in_use,
              file.bounds.max_commit_queue,
            ),
          )
        } else {
          commit_queue.push({ actor_id, block_seq, payload })
          commit_slots_in_use = commit_slots_in_use + 1
          record_event(actor_id, QueueSubmit(block_seq, commit_slots_in_use))
        }
        check_safety_invariants(actor_id)
      }
      CancelCommit(actor_id, block_seq) => {
        let mut released = false
        for i = 0; i < commit_queue.length(); i = i + 1 {
          if commit_queue[i].actor_id == actor_id &&
            commit_queue[i].block_seq == block_seq {
            let _ = commit_queue.remove(i)
            if mutant != LeakSlotOnCancel {
              commit_slots_in_use = commit_slots_in_use - 1
            }
            released = true
            break
          }
        }
        record_event(actor_id, QueueCancel(block_seq, released))
        check_safety_invariants(actor_id)
      }
      FlushCommit(actor_id, stage) =>
        if queue_stalled {
          record_event(
            actor_id,
            QueueBackpressure(
              "commit_stalled",
              commit_queue.length(),
              file.bounds.max_commit_queue,
            ),
          )
        } else if !commit_queue.is_empty() {
          // Scheduler PRNG selects among ready commit tickets when multiple exist
          let idx = if commit_queue.length() > 1 {
            rng.scheduler_rng().next_int(commit_queue.length())
          } else {
            0
          }
          let ticket = commit_queue.remove(idx)
          commit_slots_in_use = commit_slots_in_use - 1
          // Check idempotency against durable committed ledger first!
          match committed_by_seq.get(ticket.block_seq) {
            Some((existing_root, existing_payload)) =>
              if mutant == DoubleApplyOnRetry {
                let prev_cnt = match applied_counts.get(ticket.block_seq) {
                  Some(c) => c
                  None => 1
                }
                let next_cnt = prev_cnt + 1
                applied_counts[ticket.block_seq] = next_cnt
                let double_root = compute_next_root(
                  committed_root,
                  ticket.block_seq,
                  ticket.payload,
                )
                committed_root = double_root
                valid_roots[double_root] = true
                record_event(
                  actor_id,
                  CommitPublish(ticket.block_seq, double_root, next_cnt),
                )
                fail_invariant(
                  actor_id,
                  "INV-NO-DOUBLE-APPLY",
                  "duplicate_commit_applied_twice",
                  "block_seq=" +
                  ticket.block_seq.to_string() +
                  " applied " +
                  next_cnt.to_string() +
                  " times",
                )
              } else if existing_payload == ticket.payload {
                record_event(
                  actor_id,
                  CommitIdempotentRetry(ticket.block_seq, existing_root),
                )
              } else {
                record_event(
                  actor_id,
                  InvariantCheck(
                    "INV-IDEMPOTENT-CONFLICT",
                    true,
                    "conflicting payload rejected for seq=" +
                    ticket.block_seq.to_string(),
                  ),
                )
              }
            None => {
              let cand_root = compute_next_root(
                committed_root,
                ticket.block_seq,
                ticket.payload,
              )
              if disk_pending.length() >= file.bounds.max_disk_pending {
                record_event(
                  actor_id,
                  QueueBackpressure(
                    "disk",
                    disk_pending.length(),
                    file.bounds.max_disk_pending,
                  ),
                )
              } else {
                match stage {
                  BeforeJournal =>
                    record_event(actor_id, NodeCrash("before_journal"))
                  AfterJournalBeforeSync => {
                    disk_pending.push({
                      block_seq: ticket.block_seq,
                      actor_id,
                      candidate_root: cand_root,
                      payload: ticket.payload,
                      ready_at_ms: now_ms,
                      delayed_commit: false,
                      synced: false,
                      published: false,
                      torn: false,
                    })
                    record_event(
                      actor_id,
                      DiskWrite(ticket.block_seq, cand_root, false),
                    )
                    record_event(
                      actor_id,
                      NodeCrash("after_journal_before_sync"),
                    )
                  }
                  TornJournal => {
                    disk_pending.push({
                      block_seq: ticket.block_seq,
                      actor_id,
                      candidate_root: "TORN:" + cand_root,
                      payload: ticket.payload,
                      ready_at_ms: now_ms,
                      delayed_commit: false,
                      synced: false,
                      published: false,
                      torn: true,
                    })
                    record_event(actor_id, DiskTornWrite(ticket.block_seq))
                    record_event(actor_id, NodeCrash("torn_journal"))
                  }
                  SyncFailure => {
                    disk_pending.push({
                      block_seq: ticket.block_seq,
                      actor_id,
                      candidate_root: cand_root,
                      payload: ticket.payload,
                      ready_at_ms: now_ms,
                      delayed_commit: false,
                      synced: false,
                      published: false,
                      torn: false,
                    })
                    record_event(
                      actor_id,
                      DiskWrite(ticket.block_seq, cand_root, false),
                    )
                    record_event(actor_id, NodeCrash("sync_failure"))
                  }
                  AfterSyncBeforePublish => {
                    disk_pending.push({
                      block_seq: ticket.block_seq,
                      actor_id,
                      candidate_root: cand_root,
                      payload: ticket.payload,
                      ready_at_ms: now_ms,
                      delayed_commit: false,
                      synced: true,
                      published: false,
                      torn: false,
                    })
                    record_event(
                      actor_id,
                      DiskWrite(ticket.block_seq, cand_root, true),
                    )
                    record_event(actor_id, DiskSync(ticket.block_seq))
                    record_event(
                      actor_id,
                      NodeCrash("after_sync_before_publish"),
                    )
                  }
                  AfterPublishBeforeAck => {
                    record_event(
                      actor_id,
                      DiskWrite(ticket.block_seq, cand_root, true),
                    )
                    record_event(actor_id, DiskSync(ticket.block_seq))
                    committed_root = cand_root
                    valid_roots[cand_root] = true
                    committed_by_seq[ticket.block_seq] = (
                      cand_root,
                      ticket.payload,
                    )
                    applied_counts[ticket.block_seq] = 1
                    disk_pending.push({
                      block_seq: ticket.block_seq,
                      actor_id,
                      candidate_root: cand_root,
                      payload: ticket.payload,
                      ready_at_ms: now_ms,
                      delayed_commit: false,
                      synced: true,
                      published: true,
                      torn: false,
                    })
                    record_event(
                      actor_id,
                      CommitPublish(ticket.block_seq, cand_root, 1),
                    )
                    record_event(
                      actor_id,
                      NodeCrash("after_publish_before_ack"),
                    )
                  }
                  NoCrash | AfterAck => {
                    record_event(
                      actor_id,
                      DiskWrite(ticket.block_seq, cand_root, true),
                    )
                    record_event(actor_id, DiskSync(ticket.block_seq))
                    committed_root = cand_root
                    valid_roots[cand_root] = true
                    committed_by_seq[ticket.block_seq] = (
                      cand_root,
                      ticket.payload,
                    )
                    applied_counts[ticket.block_seq] = 1
                    record_event(
                      actor_id,
                      CommitPublish(ticket.block_seq, cand_root, 1),
                    )
                    if stage == AfterAck {
                      record_event(actor_id, NodeCrash("after_ack"))
                    }
                  }
                }
              }
            }
          }
          check_safety_invariants(actor_id)
        }
      StageDelayedDiskWrite(actor_id, block_seq, payload, delay_ms) =>
        if disk_pending.length() >= file.bounds.max_disk_pending {
          record_event(
            actor_id,
            QueueBackpressure(
              "disk",
              disk_pending.length(),
              file.bounds.max_disk_pending,
            ),
          )
        } else {
          let cand_root = compute_next_root(committed_root, block_seq, payload)
          let ready_at = now_ms + (if delay_ms < 0L { 0L } else { delay_ms })
          disk_pending.push({
            block_seq,
            actor_id,
            candidate_root: cand_root,
            payload,
            ready_at_ms: ready_at,
            delayed_commit: true,
            synced: false,
            published: false,
            torn: false,
          })
          record_event(actor_id, DiskWrite(block_seq, cand_root, false))
          check_safety_invariants(actor_id)
        }
      RecoverNode(actor_id) => {
        let mut recovered_new = false
        let mut discarded_torn = false
        for item in disk_pending {
          if item.torn && mutant == CorruptRootOnTornWrite {
            committed_root = item.candidate_root
            discarded_torn = false
          } else if item.synced && item.published && !item.torn {
            recovered_new = true
          } else {
            discarded_torn = true
          }
        }
        disk_pending.clear()
        let outcome_str = if recovered_new {
          "recovered_new_root"
        } else if discarded_torn {
          "recovered_old_root_discarded_journal"
        } else {
          "clean_restart"
        }
        record_event(actor_id, NodeRecover(outcome_str))
        check_safety_invariants(actor_id)
      }
      DeliverDueStep => {
        // 1. Fire one due timer (chosen deterministically by scheduler PRNG if multiple due)
        let due_timers : Array[Int] = []
        for i = 0; i < timers.length(); i = i + 1 {
          if timers[i].fire_at_ms <= now_ms {
            due_timers.push(i)
          }
        }
        if !due_timers.is_empty() {
          let pick = if due_timers.length() > 1 {
            rng.scheduler_rng().next_int(due_timers.length())
          } else {
            0
          }
          let t = timers.remove(due_timers[pick])
          record_event(t.actor_id, TimerFire(t.timer_id, t.tag))
        }
        // 2. Deliver or drop one due network packet (using scheduler PRNG for reordering)
        let due_pkts : Array[Int] = []
        for i = 0; i < net_inflight.length(); i = i + 1 {
          if net_inflight[i].deliver_at_ms <= now_ms {
            due_pkts.push(i)
          }
        }
        if !due_pkts.is_empty() {
          let pick = if due_pkts.length() > 1 {
            rng.scheduler_rng().next_int(due_pkts.length())
          } else {
            0
          }
          let pkt = net_inflight.remove(due_pkts[pick])
          let is_part = match
            partitions.get(partition_key(pkt.from_actor, pkt.to_actor)) {
            Some(true) => true
            _ => false
          }
          if is_part {
            record_event(pkt.to_actor, NetDrop(pkt.msg_id, "partitioned"))
          } else if pkt.byzantine {
            record_event(
              pkt.to_actor,
              NetDrop(pkt.msg_id, "byzantine_authenticated_reject"),
            )
          } else {
            record_event(
              pkt.to_actor,
              NetDeliver(pkt.msg_id, pkt.from_actor, pkt.to_actor, pkt.payload),
            )
          }
        }
        // 3. Complete one due delayed disk write (sync + idempotent publish)
        let due_disk : Array[Int] = []
        for i = 0; i < disk_pending.length(); i = i + 1 {
          if disk_pending[i].delayed_commit &&
            !disk_pending[i].torn &&
            disk_pending[i].ready_at_ms <= now_ms {
            due_disk.push(i)
          }
        }
        if !due_disk.is_empty() {
          let pick = if due_disk.length() > 1 {
            rng.scheduler_rng().next_int(due_disk.length())
          } else {
            0
          }
          let d_item = disk_pending.remove(due_disk[pick])
          record_event(d_item.actor_id, DiskSync(d_item.block_seq))
          match committed_by_seq.get(d_item.block_seq) {
            Some((existing_root, _)) =>
              record_event(
                d_item.actor_id,
                CommitIdempotentRetry(d_item.block_seq, existing_root),
              )
            None => {
              let fresh_root = compute_next_root(
                committed_root,
                d_item.block_seq,
                d_item.payload,
              )
              committed_root = fresh_root
              valid_roots[fresh_root] = true
              committed_by_seq[d_item.block_seq] = (fresh_root, d_item.payload)
              applied_counts[d_item.block_seq] = 1
              record_event(
                d_item.actor_id,
                CommitPublish(d_item.block_seq, fresh_root, 1),
              )
            }
          }
        }
        check_safety_invariants(-1)
      }
      CheckLiveness =>
        // SCR-015: State liveness assumptions and assert eventual progress ONLY when satisfied!
        if file.liveness.assume_partitions_heal &&
          file.liveness.assume_stalls_clear {
          let ok = !queue_stalled && commit_queue.is_empty()
          record_event(
            -1,
            LivenessCheck(
              ok,
              if ok {
                "quiescent_progress_verified"
              } else {
                "pending_commit_stalled_under_liveness_assumptions"
              },
            ),
          )
          if !ok {
            fail_invariant(
              -1,
              "INV-LIVENESS-PROGRESS",
              "liveness_stall",
              "commit queue failed to drain under eventual-progress assumptions",
            )
          }
        } else {
          record_event(
            -1,
            LivenessCheck(true, "skipped_safety_only_schedule"),
          )
        }
    }
  }

  let trace_digest = v030_hash_lines(canonical_lines, canonical_lines.length())
  let trace : NormalizedTrace = {
    trace_version: V030_TRACE_FORMAT_VERSION,
    events,
    canonical_lines,
    trace_digest,
    verdict,
    first_failing_event,
  }

  let divergence_vs_expected : TraceDivergence? = match
    (file.expected_trace_digest, file.expected_verdict) {
    (Some(exp_dig), exp_v_opt) => {
      let v_mis = match exp_v_opt {
        Some(ev) => ev != trace.verdict
        None => false
      }
      if exp_dig != trace.trace_digest || v_mis {
        Some({
          event_index: 0,
          expected_event: "expected_digest=" + exp_dig,
          actual_event: "actual_digest=" + trace.trace_digest,
          common_prefix_digest: v030_hash_lines(canonical_lines, 0),
          expected_trace_digest: exp_dig,
          actual_trace_digest: trace.trace_digest,
          verdict_mismatch: v_mis,
        })
      } else {
        None
      }
    }
    _ => None
  }

  {
    trace,
    final_time_ms: now_ms,
    committed_blocks: committed_by_seq.length(),
    committed_root_hex: committed_root,
    max_net_observed,
    max_disk_observed,
    max_timers_observed,
    max_commit_queue_observed,
    scheduler_draws: rng.scheduler_draws(),
    divergence_vs_expected,
  }
}

///|
fn remove_range(
  steps : Array[ScheduledStep],
  start : Int,
  end_excl : Int,
) -> Array[ScheduledStep] {
  let out : Array[ScheduledStep] = []
  for i = 0; i < steps.length(); i = i + 1 {
    if i < start || i >= end_excl {
      out.push(steps[i])
    }
  }
  out
}

///|
/// Deterministically minimize a failing schedule using ddmin chunk reduction followed
/// by a 1-minimal backward pruning pass, STRICTLY preserving exact `FailureIdentity` (`SCR-014`).
/// Saves the minimized schedule directly inside `minimized_file.minimized_schedule` beside `master_seed`.
pub fn minimize_failing_schedule(
  file : ReplayFile,
  mutant? : ReplayMutant = Clean,
) -> Result[MinimizationResult, String] {
  let initial = run_v030_replay(file, mutant~)
  let target_failure = match initial.trace.verdict {
    Failed(fid) => fid
    Passed => return Err("cannot minimize a schedule whose verdict is Passed")
  }
  let mut best = file.schedule.copy()
  let mut best_trace = initial.trace
  let mut attempts = 1

  // Phase 1: ddmin chunk elimination
  let mut granularity = 2
  while best.length() >= 2 && granularity <= best.length() {
    let chunk_size = (best.length() + granularity - 1) / granularity
    let mut reduced = false
    let mut start = 0
    while start < best.length() {
      let end_excl = if start + chunk_size < best.length() {
        start + chunk_size
      } else {
        best.length()
      }
      let cand = remove_range(best, start, end_excl)
      if !cand.is_empty() {
        attempts = attempts + 1
        let res = run_v030_replay({ ..file, schedule: cand }, mutant~)
        if res.trace.verdict == Failed(target_failure) {
          best = cand
          best_trace = res.trace
          reduced = true
          if granularity > 2 {
            granularity = granularity - 1
          }
          break
        }
      }
      start = end_excl
    }
    if !reduced {
      if granularity >= best.length() {
        break
      }
      let next_g = granularity * 2
      granularity = if next_g > best.length() { best.length() } else { next_g }
    }
  }

  // Phase 2: 1-minimal backward pass to guarantee every remaining step is necessary
  let mut changed = true
  while changed && best.length() > 1 {
    changed = false
    let mut i = best.length() - 1
    while i >= 0 {
      let cand = remove_range(best, i, i + 1)
      attempts = attempts + 1
      let res = run_v030_replay({ ..file, schedule: cand }, mutant~)
      if res.trace.verdict == Failed(target_failure) {
        best = cand
        best_trace = res.trace
        changed = true
        break
      }
      i = i - 1
    }
  }

  let minimized_file : ReplayFile = {
    ..file,
    minimized_schedule: Some(best),
    expected_verdict: Some(Failed(target_failure)),
    expected_trace_digest: Some(initial.trace.trace_digest),
  }
  Ok({
    original_len: file.schedule.length(),
    minimized_len: best.length(),
    preserved_failure: target_failure,
    attempts,
    minimized_file,
    minimized_trace: best_trace,
  })
}

///|
/// Verify that running a versioned `ReplayFile` twice (including JSON round-trip)
/// yields bit-identical trace digests, verdicts, and zero divergent events (`SCR-014`).
pub fn verify_v030_replay_determinism(
  file : ReplayFile,
  mutant? : ReplayMutant = Clean,
) -> Result[ReplayRunResult, String] {
  let run1 = run_v030_replay(file, mutant~)
  let encoded = file.to_canonical_json()
  let decoded = match ReplayFile::from_json_str(encoded) {
    Ok(f) => f
    Err(e) => return Err("replay JSON round-trip decode failed: " + e)
  }
  let run2 = run_v030_replay(decoded, mutant~)
  match find_first_divergent_event(run1.trace, run2.trace) {
    Some(div) =>
      Err(
        "nondeterministic replay diverged at event #" +
        div.event_index.to_string() +
        ": " +
        div.expected_event +
        " != " +
        div.actual_event,
      )
    None => Ok(run1)
  }
}
