///|
/// Deterministic `TestHarness`, eviction-baseline `ReplayLog[Model, Msg]` backed by
/// `@proofs.messagelog_ring_step`, and opt-in untrusted-input `McpDevtoolsBridge`
/// for Selûne Web (`SWB-017`, `SWB-027`).

///|
/// Typed errors returned by `ReplayLog` and `TestHarness` (`SWB-017`, `SWB-027`).
#derive(Eq, Debug)
pub(all) enum ReplayError {
  OutOfRange(String)
  HistoricalCursorReadOnly(cursor~ : Int, count~ : Int)
  SettleLimitExceeded(max_steps~ : Int)
  HostFailure(HostError)
}

///|
fn host_error_tag(he : HostError) -> String {
  match he {
    InvalidHandle => "InvalidHandle"
    ForeignHostHandle => "ForeignHostHandle"
    FreedHandle => "FreedHandle"
    CycleDetected => "CycleDetected"
    DuplicateSiblingKey(k) => "DuplicateSiblingKey(" + k + ")"
    InvalidEventOptions(msg) => "InvalidEventOptions(" + msg + ")"
    SiblingCountExceeded(count~, max~) =>
      "SiblingCountExceeded(" +
      count.to_string() +
      ">" +
      max.to_string() +
      ")"
    TagMismatch(expected~, actual~) =>
      "TagMismatch(expected=" + expected + ",actual=" + actual + ")"
    UnsafeMarkup(_) => "UnsafeMarkup"
    UnsupportedOnTarget => "UnsupportedOnTarget"
    NodeNotFound => "NodeNotFound"
    DomMutationFailed(op) => "DomMutationFailed(" + op + ")"
  }
}

///|
fn replay_error_to_string(err : ReplayError) -> String {
  match err {
    OutOfRange(msg) => "OutOfRange(" + msg + ")"
    HistoricalCursorReadOnly(cursor~, count~) =>
      "HistoricalCursorReadOnly(cursor=" +
      cursor.to_string() +
      ",count=" +
      count.to_string() +
      ")"
    SettleLimitExceeded(max_steps~) =>
      "SettleLimitExceeded(max_steps=" + max_steps.to_string() + ")"
    HostFailure(he) => "HostFailure(" + host_error_tag(he) + ")"
  }
}

///|
/// Bounded ring-buffer message log with eviction-boundary `base_model` snapshotting
/// (`SWB-017`, `SWB-027`).
///
/// Enforces `@proofs.messagelog_ring_step` domain (`1 <= capacity <= 1024`) with an
/// explicit `OutOfRange` error rather than silent truncation. Whenever an entry is
/// evicted (`evicted == 1`), `base_model` advances via `update_pure(base_model, evicted_msg)`
/// with all side-effect commands suppressed so `reconstruct_at(cursor, update_pure)`
/// deterministically reconstructs the exact model at any retained cursor `0 <= cursor <= count`.
pub struct ReplayLog[Model, Msg] {
  capacity : Int
  mut base_model : Model
  mut count : Int
  mut head : Int
  mut cursor : Int
  mut evicted_count : Int
  ring : Array[Msg?]
  priv mut on_seek : ((Int) -> Result[Unit, ReplayError])?
}

///|
/// Creates a bounded `ReplayLog` with explicit domain check `1 <= capacity <= 1024`.
pub fn[Model, Msg] ReplayLog::new(
  init_model : Model,
  capacity~ : Int = 64,
) -> Result[ReplayLog[Model, Msg], ReplayError] {
  if capacity < 1 || capacity > 1024 {
    return Err(
      OutOfRange(
        "capacity must be in 1..=1024, got " + capacity.to_string(),
      ),
    )
  }
  Ok({
    capacity,
    base_model: init_model,
    count: 0,
    head: 0,
    cursor: 0,
    evicted_count: 0,
    ring: Array::make(capacity, None),
    on_seek: None,
  })
}

///|
pub fn[Model, Msg] ReplayLog::capacity(self : ReplayLog[Model, Msg]) -> Int {
  self.capacity
}

///|
pub fn[Model, Msg] ReplayLog::count(self : ReplayLog[Model, Msg]) -> Int {
  self.count
}

///|
pub fn[Model, Msg] ReplayLog::head(self : ReplayLog[Model, Msg]) -> Int {
  self.head
}

///|
pub fn[Model, Msg] ReplayLog::cursor(self : ReplayLog[Model, Msg]) -> Int {
  self.cursor
}

///|
pub fn[Model, Msg] ReplayLog::evicted_count(
  self : ReplayLog[Model, Msg],
) -> Int {
  self.evicted_count
}

///|
pub fn[Model, Msg] ReplayLog::base_model(
  self : ReplayLog[Model, Msg],
) -> Model {
  self.base_model
}

///|
/// Returns the retained message at chronological offset `0 <= offset < count`.
pub fn[Model, Msg] ReplayLog::at(
  self : ReplayLog[Model, Msg],
  offset : Int,
) -> Msg? {
  if offset < 0 || offset >= self.count {
    return None
  }
  let mut slot = self.head + offset
  if slot >= self.capacity {
    slot -= self.capacity
  }
  self.ring[slot]
}

///|
/// Returns all currently retained messages in chronological order.
pub fn[Model, Msg] ReplayLog::retained_messages(
  self : ReplayLog[Model, Msg],
) -> Array[Msg] {
  let out : Array[Msg] = []
  let cap = self.capacity
  let mut slot = self.head
  for _i = 0; _i < self.count; _i = _i + 1 {
    match self.ring[slot] {
      Some(m) => out.push(m)
      None => ()
    }
    slot += 1
    if slot == cap {
      slot = 0
    }
  }
  out
}

///|
pub fn[Model, Msg] ReplayLog::is_at_historical_cursor(
  self : ReplayLog[Model, Msg],
) -> Bool {
  self.cursor < self.count
}

///|
/// Explicitly truncates retained future entries past the current `cursor` so
/// subsequent dispatches branch cleanly from the rewound model (`SWB-027`).
/// Returns the number of dropped future entries.
pub fn[Model, Msg] ReplayLog::truncate_to_cursor(
  self : ReplayLog[Model, Msg],
) -> Int {
  if self.cursor >= self.count {
    return 0
  }
  let dropped = self.count - self.cursor
  for i = self.cursor; i < self.count; i = i + 1 {
    let slot = (self.head + i) % self.capacity
    self.ring[slot] = None
  }
  self.count = self.cursor
  dropped
}

///|
/// Records `msg` only when the cursor is at the live tail (`cursor == count`);
/// rejects recording from a rewound historical cursor with `Err(HistoricalCursorReadOnly)`.
pub fn[Model, Msg] ReplayLog::try_record(
  self : ReplayLog[Model, Msg],
  msg : Msg,
  update_pure : (Model, Msg) -> Model,
) -> Result[Bool, ReplayError] {
  if self.cursor < self.count {
    return Err(HistoricalCursorReadOnly(cursor=self.cursor, count=self.count))
  }
  Ok(self.record(msg, update_pure))
}

///|
/// Appends `msg` to the bounded ring buffer via `@proofs.messagelog_ring_step`.
/// Enforces the historical-cursor branching rule at the common append boundary:
/// if the cursor is currently rewound (`cursor < count`), truncates future entries
/// past `cursor` BEFORE appending so direct `record`, `Runtime::dispatch`, and
/// effect completions can never diverge from the branched model (`A13`).
/// If the buffer is already full (`evicted == 1`), advances `base_model` by applying
/// `update_pure(base_model, evicted_msg)` with effects strictly suppressed.
pub fn[Model, Msg] ReplayLog::record(
  self : ReplayLog[Model, Msg],
  msg : Msg,
  update_pure : (Model, Msg) -> Model,
) -> Bool {
  if self.cursor < self.count {
    ignore(self.truncate_to_cursor())
  }
  let req = if self.count < self.capacity {
    self.count + 1
  } else {
    self.capacity
  }
  let prev_head = self.head
  let prev_count = self.count
  let evicted_msg = if prev_count == self.capacity {
    self.ring[prev_head]
  } else {
    None
  }
  let (next_count, next_head, next_cursor, evicted) = @proofs.messagelog_ring_step(
    prev_count,
    prev_head,
    self.capacity,
    1,
    req,
  )
  if evicted == 1 {
    match evicted_msg {
      Some(em) => self.base_model = update_pure(self.base_model, em)
      None => ()
    }
    self.ring[prev_head] = Some(msg)
    self.evicted_count += 1
  } else {
    let mut write_slot = prev_head + prev_count
    if write_slot >= self.capacity {
      write_slot -= self.capacity
    }
    self.ring[write_slot] = Some(msg)
  }
  self.count = next_count
  self.head = next_head
  self.cursor = next_cursor
  evicted == 1
}

///|
fn[Model, Msg] ReplayLog::seek_cursor_only(
  self : ReplayLog[Model, Msg],
  req_cursor : Int,
) -> Result[Int, ReplayError] {
  if req_cursor < 0 || req_cursor > self.count {
    return Err(
      OutOfRange(
        "cursor " +
        req_cursor.to_string() +
        " out of bounds 0..=" +
        self.count.to_string(),
      ),
    )
  }
  let (next_count, next_head, next_cursor, _) = @proofs.messagelog_ring_step(
    self.count,
    self.head,
    self.capacity,
    0,
    req_cursor,
  )
  self.count = next_count
  self.head = next_head
  self.cursor = next_cursor
  Ok(next_cursor)
}

///|
/// Validates and moves the `ReplayLog` cursor to `req_cursor` (`0 <= req_cursor <= count`),
/// returning `Err(OutOfRange)` if outside retained bounds (`SWB-017`, `SWB-027`).
///
/// Standalone `ReplayLog` scope: moves the log cursor alone. When owned by a `TestHarness`,
/// synchronizes the attached runtime model/view via its internal hook and surfaces any
/// reconstruction or render/host `Err(...)` while rolling back the cursor so log cursor,
/// runtime model, and view never silently diverge (`F-04`). For `TestHarness` time-travel
/// debugging, `TestHarness::seek_time_travel(cursor)` also returns the reconstructed `Model`.
pub fn[Model, Msg] ReplayLog::seek(
  self : ReplayLog[Model, Msg],
  req_cursor : Int,
) -> Result[Int, ReplayError] {
  let prev_count = self.count
  let prev_head = self.head
  let prev_cursor = self.cursor
  match self.seek_cursor_only(req_cursor) {
    Ok(next_cursor) =>
      match self.on_seek {
        Some(sync_fn) =>
          match sync_fn(next_cursor) {
            Ok(_) => Ok(next_cursor)
            Err(e) => {
              self.count = prev_count
              self.head = prev_head
              self.cursor = prev_cursor
              Err(e)
            }
          }
        None => Ok(next_cursor)
      }
    Err(e) => Err(e)
  }
}

///|
/// Reconstructs the exact model at any retained `cursor` (`0 <= cursor <= count`) by
/// starting from `base_model` and folding retained messages `0..<cursor` with `update_pure`
/// (effects strictly suppressed) (`SWB-017`, `SWB-027`).
pub fn[Model, Msg] ReplayLog::reconstruct_at(
  self : ReplayLog[Model, Msg],
  cursor : Int,
  update_pure : (Model, Msg) -> Model,
) -> Result[Model, ReplayError] {
  if cursor < 0 || cursor > self.count {
    return Err(
      OutOfRange(
        "cursor " +
        cursor.to_string() +
        " out of bounds 0..=" +
        self.count.to_string(),
      ),
    )
  }
  let (_, _, verified_cursor, _) = @proofs.messagelog_ring_step(
    self.count,
    self.head,
    self.capacity,
    0,
    cursor,
  )
  let mut model = self.base_model
  let cap = self.capacity
  let mut slot = self.head
  for _i = 0; _i < verified_cursor; _i = _i + 1 {
    match self.ring[slot] {
      Some(msg) => model = update_pure(model, msg)
      None => ()
    }
    slot += 1
    if slot == cap {
      slot = 0
    }
  }
  Ok(model)
}

///|
/// Deterministic all-in-one TEA testing harness combining `Runtime[Model, Msg, TestHost]`,
/// eviction-baseline `ReplayLog[Model, Msg]`, `MockClock`, `MockRaf`, `MockStorage`, and
/// `MockAudioPort` (`SWB-017`, `SWB-027`).
pub struct TestHarness[Model, Msg] {
  host : TestHost
  root_node : NodeId
  runtime : Runtime[Model, Msg, TestHost]
  replay_log : ReplayLog[Model, Msg]
  clock : MockClock
  raf : MockRaf
  storage : MockStorage
  audio : MockAudioPort
  priv update_fn : (Model, Msg) -> (Model, Array[Command[Msg]])
}

///|
/// Mounts a TEA application inside a deterministic `TestHarness` (`SWB-017`, `SWB-027`).
pub fn[Model, Msg] TestHarness::mount(
  init_model : Model,
  update : (Model, Msg) -> (Model, Array[Command[Msg]]),
  view : (Model) -> VNode[Msg],
  init_cmds~ : Array[Command[Msg]] = [],
  subscriptions~ : (Model) -> Array[SubSpec[Msg]] = fn(_) { [] },
  log_capacity~ : Int = 64,
  root_tag~ : String = "div",
) -> Result[TestHarness[Model, Msg], ReplayError] {
  let replay_log = match ReplayLog::new(init_model, capacity=log_capacity) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  let host = TestHost::new()
  let root_node = match Host::create_element(host, root_tag) {
    Ok(n) => n
    Err(e) => return Err(HostFailure(e))
  }
  let update_pure = fn(m : Model, msg : Msg) -> Model { (update(m, msg)).0 }
  let recording_update = fn(
    m : Model,
    msg : Msg,
  ) -> (Model, Array[Command[Msg]]) {
    let (next_m, cmds) = update(m, msg)
    ignore(replay_log.record(msg, update_pure))
    (next_m, cmds)
  }
  let runtime = match
    Runtime::mount(
      host,
      root_node,
      init_model,
      recording_update,
      view,
      init_cmds~,
      subscriptions~,
      auto_flush=false,
    ) {
    Ok(rt) => rt
    Err(e) => return Err(HostFailure(e))
  }
  // Keep `runtime` synchronized even if a caller invokes `harness.replay_log().seek(...)`
  // directly instead of the canonical `TestHarness::seek_time_travel(cursor)`, surfacing
  // reconstruction or render/host failures cleanly (`F-04`).
  replay_log.on_seek = Some(fn(verified_cursor) {
    match replay_log.reconstruct_at(verified_cursor, update_pure) {
      Ok(reconstructed) =>
        match runtime.apply_time_travel_model(reconstructed) {
          Ok(_) => Ok(())
          Err(e) => Err(HostFailure(e))
        }
      Err(e) => Err(e)
    }
  })
  Ok({
    host,
    root_node,
    runtime,
    replay_log,
    clock: MockClock::new(),
    raf: MockRaf::new(),
    storage: MockStorage::new(),
    audio: MockAudioPort::new(),
    update_fn: update,
  })
}

///|
pub fn[Model, Msg] TestHarness::host(
  self : TestHarness[Model, Msg],
) -> TestHost {
  self.host
}

///|
pub fn[Model, Msg] TestHarness::root_node(
  self : TestHarness[Model, Msg],
) -> NodeId {
  self.root_node
}

///|
pub fn[Model, Msg] TestHarness::runtime(
  self : TestHarness[Model, Msg],
) -> Runtime[Model, Msg, TestHost] {
  self.runtime
}

///|
/// Returns the harness's `ReplayLog` for inspection (`count`, `cursor`, `retained_messages`).
/// Use `TestHarness::seek_time_travel(cursor)` as the canonical time-travel rewind API.
pub fn[Model, Msg] TestHarness::replay_log(
  self : TestHarness[Model, Msg],
) -> ReplayLog[Model, Msg] {
  self.replay_log
}

///|
pub fn[Model, Msg] TestHarness::clock(
  self : TestHarness[Model, Msg],
) -> MockClock {
  self.clock
}

///|
pub fn[Model, Msg] TestHarness::raf(
  self : TestHarness[Model, Msg],
) -> MockRaf {
  self.raf
}

///|
pub fn[Model, Msg] TestHarness::storage(
  self : TestHarness[Model, Msg],
) -> MockStorage {
  self.storage
}

///|
pub fn[Model, Msg] TestHarness::audio(
  self : TestHarness[Model, Msg],
) -> MockAudioPort {
  self.audio
}

///|
pub fn[Model, Msg] TestHarness::model(
  self : TestHarness[Model, Msg],
) -> Model {
  self.runtime.model()
}

///|
/// Settles queued messages and dirty renders with a strict `max_steps` termination guard.
/// Returns `Err(SettleLimitExceeded(max_steps~))` when a runaway command loop fails to
/// quiesce within `max_steps` flush cycles (`SWB-017`, `SWB-027`).
pub fn[Model, Msg] TestHarness::settle(
  self : TestHarness[Model, Msg],
  max_steps~ : Int = 64,
) -> Result[Int, ReplayError] {
  if max_steps < 1 {
    return Err(OutOfRange("max_steps must be >= 1"))
  }
  let mut total_processed = 0
  let mut steps = 0
  while self.runtime.is_mounted() && self.runtime.has_pending_work() {
    if steps >= max_steps {
      return Err(SettleLimitExceeded(max_steps~))
    }
    match self.runtime.flush() {
      Ok(n) => {
        total_processed += n
        steps += 1
      }
      Err(e) => return Err(HostFailure(e))
    }
  }
  Ok(total_processed)
}

///|
/// Explicitly truncates future replay history past the current rewound cursor so
/// branching dispatches can proceed consistently (`SWB-027`).
pub fn[Model, Msg] TestHarness::truncate_to_cursor(
  self : TestHarness[Model, Msg],
) -> Int {
  self.replay_log.truncate_to_cursor()
}

///|
/// Enqueues `msg` and deterministically settles up to `max_steps` flush steps,
/// rejecting dispatch while rewound at a historical cursor (`cursor < count`) unless
/// `truncate_to_cursor()` is called first, and returning an explicit error string if a
/// runaway loop exceeds `max_steps` (`SWB-017`, `SWB-027`).
pub fn[Model, Msg] TestHarness::dispatch_and_settle(
  self : TestHarness[Model, Msg],
  msg : Msg,
  max_steps~ : Int = 64,
) -> Result[Int, String] {
  if self.replay_log.is_at_historical_cursor() {
    return Err(
      replay_error_to_string(
        HistoricalCursorReadOnly(
          cursor=self.replay_log.cursor(),
          count=self.replay_log.count(),
        ),
      ),
    )
  }
  self.runtime.dispatch(msg)
  match self.settle(max_steps~) {
    Ok(n) => Ok(n)
    Err(e) => Err(replay_error_to_string(e))
  }
}

///|
fn find_first_by_attr(
  host : TestHost,
  node : NodeId,
  attr_name : String,
  attr_value : String,
) -> NodeId? {
  match host.attr(node, attr_name) {
    Some(v) => if v == attr_value { return Some(node) }
    None => ()
  }
  match Host::children_of(host, node) {
    Ok(kids) =>
      for c in kids {
        match find_first_by_attr(host, c, attr_name, attr_value) {
          Some(found) => return Some(found)
          None => ()
        }
      }
    Err(_) => ()
  }
  None
}

///|
fn collect_by_attr(
  host : TestHost,
  node : NodeId,
  attr_name : String,
  attr_value : String,
  out : Array[NodeId],
) -> Unit {
  match host.attr(node, attr_name) {
    Some(v) => if v == attr_value { out.push(node) }
    None => ()
  }
  match Host::children_of(host, node) {
    Ok(kids) =>
      for c in kids {
        collect_by_attr(host, c, attr_name, attr_value, out)
      }
    Err(_) => ()
  }
}

///|
/// Finds the first element under `root_node` whose `id` attribute matches `id`.
pub fn[Model, Msg] TestHarness::query_by_id(
  self : TestHarness[Model, Msg],
  id : String,
) -> NodeId? {
  find_first_by_attr(self.host, self.root_node, "id", id)
}

///|
/// Collects all elements under `root_node` with `attr_name == attr_value` in document order.
pub fn[Model, Msg] TestHarness::query_by_attr(
  self : TestHarness[Model, Msg],
  attr_name : String,
  attr_value : String,
) -> Array[NodeId] {
  let out : Array[NodeId] = []
  collect_by_attr(self.host, self.root_node, attr_name, attr_value, out)
  out
}

///|
/// Simulates a pointer click on `target` and settles up to `max_steps`.
pub fn[Model, Msg] TestHarness::click(
  self : TestHarness[Model, Msg],
  target : NodeId,
  button~ : Int = 0,
  max_steps~ : Int = 64,
) -> Result[DispatchOutcome, String] {
  if self.replay_log.is_at_historical_cursor() {
    return Err(
      replay_error_to_string(
        HistoricalCursorReadOnly(
          cursor=self.replay_log.cursor(),
          count=self.replay_log.count(),
        ),
      ),
    )
  }
  let ev = Pointer({
    client_x: 0.0,
    client_y: 0.0,
    button,
    buttons: 1,
    pointer_id: 1,
  })
  let outcome = match self.host.dispatch_event(target, "click", ev) {
    Ok(o) => o
    Err(e) => return Err(replay_error_to_string(HostFailure(e)))
  }
  match self.settle(max_steps~) {
    Ok(_) => Ok(outcome)
    Err(e) => Err(replay_error_to_string(e))
  }
}

///|
/// Simulates user text input on `target` (updating the live DOM value/caret first,
/// firing `"input"`, and settling up to `max_steps`).
pub fn[Model, Msg] TestHarness::input(
  self : TestHarness[Model, Msg],
  target : NodeId,
  value : String,
  sel_start~ : Int = -1,
  sel_end~ : Int = -1,
  composing~ : Bool = false,
  max_steps~ : Int = 64,
) -> Result[DispatchOutcome, String] {
  if self.replay_log.is_at_historical_cursor() {
    return Err(
      replay_error_to_string(
        HistoricalCursorReadOnly(
          cursor=self.replay_log.cursor(),
          count=self.replay_log.count(),
        ),
      ),
    )
  }
  let ss = if sel_start < 0 { value.length() } else { sel_start }
  let se = if sel_end < 0 { value.length() } else { sel_end }
  match
    self.host.simulate_user_value(
      target,
      value,
      sel_start=ss,
      sel_end=se,
    ) {
    Ok(_) => ()
    Err(e) => return Err(replay_error_to_string(HostFailure(e)))
  }
  let ev = Input({
    value,
    selection_start: ss,
    selection_end: se,
    composing,
  })
  let outcome = match self.host.dispatch_event(target, "input", ev) {
    Ok(o) => o
    Err(e) => return Err(replay_error_to_string(HostFailure(e)))
  }
  match self.settle(max_steps~) {
    Ok(_) => Ok(outcome)
    Err(e) => Err(replay_error_to_string(e))
  }
}

///|
/// Simulates a `"keydown"` event on `target` and settles up to `max_steps`.
pub fn[Model, Msg] TestHarness::keydown(
  self : TestHarness[Model, Msg],
  target : NodeId,
  key : String,
  code~ : String = "",
  ctrl~ : Bool = false,
  alt~ : Bool = false,
  shift~ : Bool = false,
  meta~ : Bool = false,
  repeat~ : Bool = false,
  composing~ : Bool = false,
  max_steps~ : Int = 64,
) -> Result[DispatchOutcome, String] {
  if self.replay_log.is_at_historical_cursor() {
    return Err(
      replay_error_to_string(
        HistoricalCursorReadOnly(
          cursor=self.replay_log.cursor(),
          count=self.replay_log.count(),
        ),
      ),
    )
  }
  let kp : KeyPayload = {
    key,
    code: if code.is_empty() { key } else { code },
    ctrl,
    alt,
    shift,
    meta,
    repeat,
    composing,
  }
  let outcome = match self.host.dispatch_event(target, "keydown", Key(kp)) {
    Ok(o) => o
    Err(e) => return Err(replay_error_to_string(HostFailure(e)))
  }
  match self.settle(max_steps~) {
    Ok(_) => Ok(outcome)
    Err(e) => Err(replay_error_to_string(e))
  }
}

///|
/// Renders the current `TestHost` DOM tree under `root_node` as safe escaped HTML.
pub fn[Model, Msg] TestHarness::render_html(
  self : TestHarness[Model, Msg],
) -> String {
  self.host.render_html(self.root_node)
}

///|
/// Returns the `id` attribute (or matched `ref_id`) of the currently focused node, if any.
pub fn[Model, Msg] TestHarness::focused_id(
  self : TestHarness[Model, Msg],
) -> String? {
  match self.host.focused() {
    None => None
    Some(nid) =>
      match self.host.attr(nid, "id") {
        Some(id) => Some(id)
        None => {
          for k, v in self.runtime.refs() {
            if v == nid {
              return Some(k)
            }
          }
          None
        }
      }
  }
}

///|
/// Canonical time-travel rewind API for `TestHarness` (`SWB-017`, `SWB-027`).
/// Seeks the `ReplayLog` to `cursor`, reconstructs the exact model from the eviction
/// boundary with all side-effect commands strictly suppressed, re-renders the view,
/// and surfaces any `ReplayError` / `HostFailure`.
pub fn[Model, Msg] TestHarness::seek_time_travel(
  self : TestHarness[Model, Msg],
  cursor : Int,
) -> Result[Model, ReplayError] {
  let prev_count = self.replay_log.count
  let prev_head = self.replay_log.head
  let prev_cursor = self.replay_log.cursor
  let verified = match self.replay_log.seek_cursor_only(cursor) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let update_pure = fn(m : Model, msg : Msg) -> Model {
    (self.update_fn)(m, msg).0
  }
  let reconstructed = match self.replay_log.reconstruct_at(verified, update_pure) {
    Ok(m) => m
    Err(e) => {
      self.replay_log.count = prev_count
      self.replay_log.head = prev_head
      self.replay_log.cursor = prev_cursor
      return Err(e)
    }
  }
  match self.runtime.apply_time_travel_model(reconstructed) {
    Ok(_) => Ok(reconstructed)
    Err(e) => {
      self.replay_log.count = prev_count
      self.replay_log.head = prev_head
      self.replay_log.cursor = prev_cursor
      Err(HostFailure(e))
    }
  }
}

///|
/// Typed security and validation error returned by `McpDevtoolsBridge` (`SWB-017`, `SWB-027`).
#derive(Eq, Debug)
pub(all) enum McpError {
  Disabled
  InvalidConfig(String)
  PayloadTooLarge(size~ : Int, max_bytes~ : Int)
  MalformedJson(String)
  InvalidSchema(String)
  UnknownAction(String)
  Unauthorized(String)
  InvalidMessage(String)
  InvalidCursor(String)
  SettleFailed(String)
}

///|
/// Opt-in untrusted-input `libs/mcp` DevTools inspection & dispatch bridge (`SWB-017`, `SWB-027`).
///
/// Strictly **disabled by default** (`enabled = false`). When enabled, validates every inbound
/// JSON payload for size, syntax, schema, authorization, and typed message decoding without
/// panicking or mutating application state on invalid inputs.
pub struct McpDevtoolsBridge {
  mut enabled : Bool
  max_payload_bytes : Int
  allow_dispatch : Bool
  auth_token : String?
}

///|
/// Constructs an `McpDevtoolsBridge` disabled by default (`enabled = false`).
/// Honors the caller's exact `max_payload_bytes` cap without silently raising limits `< 64`
/// (`F-15`). Negative limits are rejected explicitly with `Err(InvalidConfig(_))` on use
/// (or upfront via `McpDevtoolsBridge::try_new`).
pub fn McpDevtoolsBridge::new(
  enabled~ : Bool = false,
  max_payload_bytes~ : Int = 16384,
  allow_dispatch~ : Bool = true,
  auth_token~ : String? = None,
) -> McpDevtoolsBridge {
  { enabled, max_payload_bytes, allow_dispatch, auth_token }
}

///|
/// Checked constructor rejecting invalid negative `max_payload_bytes` upfront with
/// `Err(InvalidConfig(_))` while honoring any non-negative caller cap (including `< 64`).
pub fn McpDevtoolsBridge::try_new(
  enabled~ : Bool = false,
  max_payload_bytes~ : Int = 16384,
  allow_dispatch~ : Bool = true,
  auth_token~ : String? = None,
) -> Result[McpDevtoolsBridge, McpError] {
  if max_payload_bytes < 0 {
    return Err(
      InvalidConfig(
        "max_payload_bytes must be >= 0, got " + max_payload_bytes.to_string(),
      ),
    )
  }
  Ok({ enabled, max_payload_bytes, allow_dispatch, auth_token })
}

///|
pub fn McpDevtoolsBridge::max_payload_bytes(self : McpDevtoolsBridge) -> Int {
  self.max_payload_bytes
}

///|
pub fn McpDevtoolsBridge::is_enabled(self : McpDevtoolsBridge) -> Bool {
  self.enabled
}

///|
pub fn McpDevtoolsBridge::enable(self : McpDevtoolsBridge) -> Unit {
  self.enabled = true
}

///|
pub fn McpDevtoolsBridge::disable(self : McpDevtoolsBridge) -> Unit {
  self.enabled = false
}

///|
/// Deterministic RFC 8259 JSON string encoder identical across `native`, `js`, and `wasm-gc`.
fn json_quote(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for ch in s {
    let cu = ch.to_int()
    if cu == 34 {
      buf.write_string("\\\"")
    } else if cu == 92 {
      buf.write_string("\\\\")
    } else if cu == 8 {
      buf.write_string("\\b")
    } else if cu == 12 {
      buf.write_string("\\f")
    } else if cu == 10 {
      buf.write_string("\\n")
    } else if cu == 13 {
      buf.write_string("\\r")
    } else if cu == 9 {
      buf.write_string("\\t")
    } else if cu < 0x20 {
      buf.write_string("\\u00")
      buf.write_char(hex_nibble(cu >> 4))
      buf.write_char(hex_nibble(cu))
    } else {
      buf.write_char(ch)
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
/// Emits a deterministic inspector snapshot JSON conforming to `"selune-web-devtools/1"`
/// (`SWB-017`, `SWB-027`). Returns `Err(Disabled)` unless the bridge is explicitly enabled.
pub fn[Model, Msg] McpDevtoolsBridge::snapshot_json(
  self : McpDevtoolsBridge,
  harness : TestHarness[Model, Msg],
  encode_model : (Model) -> String,
) -> Result[String, McpError] {
  if !self.enabled {
    return Err(Disabled)
  }
  let log = harness.replay_log()
  let model_json = encode_model(harness.model())
  let html = harness.render_html()
  let focused_json = match harness.focused_id() {
    Some(id) => json_quote(id)
    None => "null"
  }
  let modal_depth = harness.runtime().modals().depth()
  let buf = StringBuilder()
  buf.write_string("{\"schema\":\"selune-web-devtools/1\",\"cursor\":")
  buf.write_string(log.cursor().to_string())
  buf.write_string(",\"count\":")
  buf.write_string(log.count().to_string())
  buf.write_string(",\"head\":")
  buf.write_string(log.head().to_string())
  buf.write_string(",\"evicted_count\":")
  buf.write_string(log.evicted_count().to_string())
  buf.write_string(",\"model_json\":")
  buf.write_string(json_quote(model_json))
  buf.write_string(",\"html\":")
  buf.write_string(json_quote(html))
  buf.write_string(",\"focused_id\":")
  buf.write_string(focused_json)
  buf.write_string(",\"modal_depth\":")
  buf.write_string(modal_depth.to_string())
  buf.write_char('}')
  Ok(buf.to_string())
}

///|
/// Computes the exact UTF-8 encoded byte length of a MoonBit UTF-16 `String` (`SWB-027`).
pub fn utf8_byte_len(s : String) -> Int {
  let n = s.length()
  let mut bytes = 0
  let mut i = 0
  while i < n {
    let cu = s.code_unit_at(i).to_int()
    if cu <= 0x7F {
      bytes += 1
      i += 1
    } else if cu <= 0x7FF {
      bytes += 2
      i += 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < n {
      let next_cu = s.code_unit_at(i + 1).to_int()
      if next_cu >= 0xDC00 && next_cu <= 0xDFFF {
        bytes += 4
        i += 2
      } else {
        bytes += 3
        i += 1
      }
    } else {
      bytes += 3
      i += 1
    }
  }
  bytes
}

///|
/// Constant-time string comparison via XOR accumulation across all code units (`SWB-027`).
fn constant_time_str_eq(a : String, b : String) -> Bool {
  let na = a.length()
  let nb = b.length()
  let max_n = if na > nb { na } else { nb }
  let mut diff = na ^ nb
  for i = 0; i < max_n; i = i + 1 {
    let ca = if i < na { a.code_unit_at(i).to_int() } else { 0 }
    let cb = if i < nb { b.code_unit_at(i).to_int() } else { 0 }
    diff = diff | (ca ^ cb)
  }
  diff == 0
}

///|
/// Safely parses and executes an untrusted inbound `libs/mcp` JSON request (`SWB-017`, `SWB-027`).
///
/// Supported actions when enabled:
/// - `{"action":"snapshot"}`
/// - `{"action":"dispatch","payload":<json>}`
/// - `{"action":"seek","cursor":<int>}`
///
/// Refuses requests when disabled (`Err(Disabled)`), oversized by exact UTF-8 byte length
/// (`Err(PayloadTooLarge)`), malformed (`Err(MalformedJson)`), wrong schema (`Err(InvalidSchema)`),
/// unauthorized via constant-time token comparison (`Err(Unauthorized)`), unknown action
/// (`Err(UnknownAction)`), or undecodable payload (`Err(InvalidMessage)`) without panicking
/// or mutating application state.
pub fn[Model, Msg] McpDevtoolsBridge::handle_mcp_request(
  self : McpDevtoolsBridge,
  harness : TestHarness[Model, Msg],
  json_str : String,
  decode_msg : (Json) -> Result[Msg, String],
  encode_model : (Model) -> String,
  max_steps~ : Int = 64,
) -> Result[String, McpError] {
  if !self.enabled {
    return Err(Disabled)
  }
  if self.max_payload_bytes < 0 {
    return Err(
      InvalidConfig(
        "max_payload_bytes must be >= 0, got " +
        self.max_payload_bytes.to_string(),
      ),
    )
  }
  let byte_len = utf8_byte_len(json_str)
  if byte_len > self.max_payload_bytes {
    return Err(
      PayloadTooLarge(size=byte_len, max_bytes=self.max_payload_bytes),
    )
  }
  let parsed : Json = try @json.parse(json_str) catch {
    e => return Err(MalformedJson(e.to_string()))
  }
  let obj : Map[String, Json] = match parsed {
    Object(m) => m
    _ => return Err(InvalidSchema("request must be a JSON object"))
  }
  match self.auth_token {
    Some(expected_tok) =>
      match obj.get("token") {
        Some(String(tok)) =>
          if !constant_time_str_eq(tok, expected_tok) {
            return Err(Unauthorized("invalid token"))
          }
        _ => return Err(Unauthorized("missing token"))
      }
    None => ()
  }
  match obj.get("schema") {
    None => ()
    Some(String(s)) =>
      if s != "selune-web-devtools/1" {
        return Err(InvalidSchema("unsupported schema: " + s))
      }
    Some(_) => return Err(InvalidSchema("schema must be a string"))
  }
  let action = match obj.get("action") {
    Some(String(a)) => a
    _ => return Err(InvalidSchema("missing or non-string action"))
  }
  if action == "snapshot" {
    self.snapshot_json(harness, encode_model)
  } else if action == "dispatch" {
    if !self.allow_dispatch {
      return Err(Unauthorized("dispatch is disabled on this bridge"))
    }
    let payload = match obj.get("payload") {
      Some(p) => p
      None => return Err(InvalidSchema("dispatch action requires payload"))
    }
    let msg = match decode_msg(payload) {
      Ok(m) => m
      Err(reason) => return Err(InvalidMessage(reason))
    }
    match harness.dispatch_and_settle(msg, max_steps~) {
      Ok(_) => self.snapshot_json(harness, encode_model)
      Err(e) => Err(SettleFailed(e))
    }
  } else if action == "seek" {
    let cursor_num = match obj.get("cursor") {
      Some(Number(n, ..)) => {
        let i = n.to_int()
        if i.to_double() != n {
          return Err(InvalidCursor("cursor must be an integer"))
        }
        i
      }
      _ => return Err(InvalidCursor("seek action requires integer cursor"))
    }
    match harness.seek_time_travel(cursor_num) {
      Ok(_) => self.snapshot_json(harness, encode_model)
      Err(e) => Err(InvalidCursor(replay_error_to_string(e)))
    }
  } else {
    Err(UnknownAction(action))
  }
}
