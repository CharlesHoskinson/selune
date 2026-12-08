///|
/// Wait-free single-producer single-consumer (SPSC) fixed-capacity ring buffer.
/// Uses explicit `head` / `tail` circular indices in `[0, capacity)` with zero heap allocations
/// on `try_push` / `try_pop` and no 32-bit wraparound distortion for any `capacity >= 1`.
pub struct CommandRing[T] {
  priv capacity : Int32
  priv buf : FixedArray[T?]
  priv mut head : Int32
  priv mut tail : Int32
  priv mut count : Int32
}

///|
pub fn[T] CommandRing::new(capacity : Int32) -> CommandRing[T] raise GraphError {
  guard capacity >= 1 else { raise GraphError::InvalidBuffer }
  {
    capacity,
    buf: FixedArray::make(capacity, None),
    head: 0,
    tail: 0,
    count: 0,
  }
}

///|
pub fn[T] CommandRing::capacity(self : CommandRing[T]) -> Int32 {
  self.capacity
}

///|
pub fn[T] CommandRing::len(self : CommandRing[T]) -> Int32 {
  self.count
}

///|
pub fn[T] CommandRing::available_write(self : CommandRing[T]) -> Int32 {
  self.capacity - self.count
}

///|
pub fn[T] CommandRing::is_empty(self : CommandRing[T]) -> Bool {
  self.count == 0
}

///|
pub fn[T] CommandRing::is_full(self : CommandRing[T]) -> Bool {
  self.count >= self.capacity
}

///|
/// Push one element without blocking or allocating; returns `false` if full.
pub fn[T] CommandRing::try_push(self : CommandRing[T], item : T) -> Bool {
  if self.count >= self.capacity {
    return false
  }
  self.buf[self.tail] = Some(item)
  let next_tail = self.tail + 1
  self.tail = if next_tail == self.capacity { 0 } else { next_tail }
  self.count = self.count + 1
  true
}

///|
/// Pop one element without blocking or allocating; returns `None` if empty.
pub fn[T] CommandRing::try_pop(self : CommandRing[T]) -> T? {
  if self.count == 0 {
    return None
  }
  let item = self.buf[self.head]
  self.buf[self.head] = None
  let next_head = self.head + 1
  self.head = if next_head == self.capacity { 0 } else { next_head }
  self.count = self.count - 1
  item
}

///|
/// Drain up to `max_items` commands in FIFO order without allocating.
pub fn[T] CommandRing::drain(
  self : CommandRing[T],
  max_items : Int32,
  f : (T) -> Unit,
) -> Int32 {
  let mut drained = 0
  while drained < max_items {
    match self.try_pop() {
      Some(item) => {
        f(item)
        drained = drained + 1
      }
      None => break
    }
  }
  drained
}

///|
/// Stateful DSP node state preserved across in-place live graph swaps via `NodeKey`.
#derive(Debug, Eq)
pub(all) struct NodeStateSnapshot {
  key : NodeKey
  state_tag : Int32
  mut gain : Double
  mut delay_cursor : Int32
  mut preserved_energy : Double
}

///|
/// Diagnostic record emitted on RT->Control ring whenever a live schedule swap completes.
#derive(Debug, Eq)
pub(all) struct MigrationReport {
  old_version : Int64
  new_version : Int64
  migrated_keys : Array[NodeKey]
  dropped_keys : Array[NodeKey]
  added_keys : Array[NodeKey]
}

///|
/// Control-to-RT commands transmitted over wait-free `CommandRing[RtCommand]`.
pub(all) enum RtCommand {
  SwapSchedule(CompiledSchedule)
  SetNodeGain(key~ : NodeKey, gain~ : Double)
  NoteEvent(TimedEvent)
}

///|
/// RT-to-Control reclamation messages returning retired schedules and migration receipts.
#derive(Debug, Eq)
pub(all) enum RtReclaim {
  RetiredSchedule(version~ : Int64, num_buffers~ : Int32)
  SwapApplied(MigrationReport)
}

///|
/// Real-time audio graph host supporting wait-free SPSC live swaps with `NodeKey` state migration.
pub struct LiveGraphEngine {
  priv mut active_schedule : CompiledSchedule
  priv mut node_states : Map[NodeKey, NodeStateSnapshot]
  priv cmd_ring : CommandRing[RtCommand]
  priv reclaim_ring : CommandRing[RtReclaim]
  priv crossfade_frames : Int32
  priv mut crossfade_remaining : Int32
  priv mut next_version : Int64
  priv mut swap_count : Int64
  priv mut rejected_submissions : Int64
}

///|
pub fn LiveGraphEngine::new(
  initial : CompiledSchedule,
  ring_capacity? : Int32 = 64,
  crossfade_frames? : Int32 = 480,
) -> LiveGraphEngine raise GraphError {
  guard crossfade_frames >= 0 else { raise GraphError::InvalidBuffer }
  let cmd_ring : CommandRing[RtCommand] = CommandRing::new(ring_capacity)
  let reclaim_ring : CommandRing[RtReclaim] = CommandRing::new(
    ring_capacity * 2,
  )
  let states : Map[NodeKey, NodeStateSnapshot] = Map([])
  for step in initial.steps() {
    states[step.key] = {
      key: step.key,
      state_tag: step.node_id.0,
      gain: 1.0,
      delay_cursor: 0,
      preserved_energy: 0.0,
    }
  }
  {
    active_schedule: initial,
    node_states: states,
    cmd_ring,
    reclaim_ring,
    crossfade_frames,
    crossfade_remaining: 0,
    next_version: initial.version() + 1L,
    swap_count: 0L,
    rejected_submissions: 0L,
  }
}

///|
pub fn LiveGraphEngine::active_schedule(
  self : LiveGraphEngine,
) -> CompiledSchedule {
  self.active_schedule
}

///|
pub fn LiveGraphEngine::active_version(self : LiveGraphEngine) -> Int64 {
  self.active_schedule.version()
}

///|
pub fn LiveGraphEngine::swap_count(self : LiveGraphEngine) -> Int64 {
  self.swap_count
}

///|
pub fn LiveGraphEngine::rejected_submissions(self : LiveGraphEngine) -> Int64 {
  self.rejected_submissions
}

///|
pub fn LiveGraphEngine::is_crossfading(self : LiveGraphEngine) -> Bool {
  self.crossfade_remaining > 0
}

///|
pub fn LiveGraphEngine::crossfade_remaining(self : LiveGraphEngine) -> Int32 {
  self.crossfade_remaining
}

///|
pub fn LiveGraphEngine::advance_crossfade(
  self : LiveGraphEngine,
  frames : Int32,
) -> Unit {
  if frames <= 0 {
    return
  }
  if frames >= self.crossfade_remaining {
    self.crossfade_remaining = 0
  } else {
    self.crossfade_remaining = self.crossfade_remaining - frames
  }
}

///|
pub fn LiveGraphEngine::node_state(
  self : LiveGraphEngine,
  key : NodeKey,
) -> NodeStateSnapshot? {
  self.node_states.get(key)
}

///|
pub fn LiveGraphEngine::set_node_state(
  self : LiveGraphEngine,
  snapshot : NodeStateSnapshot,
) -> Unit {
  self.node_states[snapshot.key] = snapshot
}

///|
/// Control-thread API: compile a candidate graph and enqueue an in-place swap via SPSC ring.
/// If validation/compilation fails (e.g., `ZeroDelayCycle`), the previous active schedule stays untouched.
pub fn LiveGraphEngine::submit_graph(
  self : LiveGraphEngine,
  builder : AudioGraphBuilder,
  block_frames? : Int32 = self.active_schedule.block_frames(),
) -> Int64 raise GraphError {
  let ver = self.next_version
  errdefer {
    self.rejected_submissions = self.rejected_submissions + 1L
  }
  let compiled = builder.compile(block_frames~, version=ver)
  guard self.cmd_ring.try_push(RtCommand::SwapSchedule(compiled)) else {
    raise GraphError::InvalidBuffer
  }
  self.next_version = ver + 1L
  ver
}

///|
/// Control-thread API: enqueue a parameter gain update over the SPSC ring.
pub fn LiveGraphEngine::submit_gain(
  self : LiveGraphEngine,
  key~ : NodeKey,
  gain~ : Double,
) -> Bool {
  self.cmd_ring.try_push(RtCommand::SetNodeGain(key~, gain~))
}

///|
/// RT-thread block-boundary API: drain pending commands, migrate stateful nodes by `NodeKey`,
/// swap the active schedule in-place, and enqueue retired schedules for control-thread cleanup.
pub fn LiveGraphEngine::apply_pending_commands(
  self : LiveGraphEngine,
  max_cmds? : Int32 = 64,
) -> Int32 {
  self.cmd_ring.drain(max_cmds, cmd => match cmd {
    RtCommand::SwapSchedule(next_sched) => {
      let old_sched = self.active_schedule
      let next_states : Map[NodeKey, NodeStateSnapshot] = Map([])
      let migrated_keys : Array[NodeKey] = []
      let added_keys : Array[NodeKey] = []
      let dropped_keys : Array[NodeKey] = []
      let seen_in_next : Map[NodeKey, Bool] = Map([])
      for step in next_sched.steps() {
        seen_in_next[step.key] = true
        match self.node_states.get(step.key) {
          Some(existing) => {
            next_states[step.key] = existing
            migrated_keys.push(step.key)
          }
          None => {
            next_states[step.key] = {
              key: step.key,
              state_tag: step.node_id.0,
              gain: 1.0,
              delay_cursor: 0,
              preserved_energy: 0.0,
            }
            added_keys.push(step.key)
          }
        }
      }
      for old_step in old_sched.steps() {
        if !seen_in_next.contains(old_step.key) {
          dropped_keys.push(old_step.key)
        }
      }
      self.active_schedule = next_sched
      self.node_states = next_states
      self.crossfade_remaining = self.crossfade_frames
      self.swap_count = self.swap_count + 1L
      let _ = self.reclaim_ring.try_push(
        RtReclaim::RetiredSchedule(
          version=old_sched.version(),
          num_buffers=old_sched.num_buffers(),
        ),
      )
      let _ = self.reclaim_ring.try_push(
        RtReclaim::SwapApplied({
          old_version: old_sched.version(),
          new_version: next_sched.version(),
          migrated_keys,
          dropped_keys,
          added_keys,
        }),
      )
    }
    RtCommand::SetNodeGain(key~, gain~) =>
      match self.node_states.get(key) {
        Some(st) => st.gain = gain
        None => ()
      }
    RtCommand::NoteEvent(_) => ()
  })
}

///|
/// Control-thread API: reclaim retired schedules and swap reports from the RT->Control ring.
pub fn LiveGraphEngine::reclaim_retired(
  self : LiveGraphEngine,
  max_items? : Int32 = 64,
) -> Array[RtReclaim] {
  let out : Array[RtReclaim] = []
  let _ = self.reclaim_ring.drain(max_items, item => out.push(item))
  out
}
