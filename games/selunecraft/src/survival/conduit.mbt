///|
/// SelûneCraft v3 lunar conduit power network (`SC3-C-004`, `SC3-C-005`, `SC3-C-013`).
/// Maximum source strength is 8, decaying by 1 per block, settled deterministically
/// from active sources in canonical position order.

///|
pub const CONDUIT_MAX_STRENGTH : Int32 = 8

///|
#derive(Eq, Hash, Debug)
pub(all) struct ConduitPos {
  x : Int64
  y : Int32
  z : Int64
}

///|
pub fn ConduitPos::compare(self : ConduitPos, other : ConduitPos) -> Int32 {
  if self.x < other.x {
    -1
  } else if self.x > other.x {
    1
  } else if self.y < other.y {
    -1
  } else if self.y > other.y {
    1
  } else if self.z < other.z {
    -1
  } else if self.z > other.z {
    1
  } else {
    0
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ActuatorKind {
  MoonlitDoor
  Lamp
  Custom(Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum ConduitNodeKind {
  Wire
  Source(Int32)
  Switch(Bool)
  Actuator(ActuatorKind)
}

///|
#derive(Eq, Debug)
pub(all) struct ConduitChange {
  pos : ConduitPos
  kind : ConduitNodeKind?
}

///|
#derive(Eq, Debug)
pub(all) struct ActuatorEvent {
  pos : ConduitPos
  kind : ActuatorKind
  powered : Bool
  strength : Int32
}

///|
pub struct ConduitNetwork {
  nodes : Map[ConduitPos, ConduitNodeKind]
  strengths : Map[ConduitPos, Int32]
  actuator_states : Map[ConduitPos, Bool]
  mut settled : Bool
}

///|
pub fn ConduitNetwork::new() -> ConduitNetwork {
  {
    nodes: Map([]),
    strengths: Map([]),
    actuator_states: Map([]),
    settled: true,
  }
}

///|
pub fn ConduitNetwork::is_settled(self : ConduitNetwork) -> Bool {
  self.settled
}

///|
/// Returns the settled conduit strength at `(x, y, z)` in `0..=CONDUIT_MAX_STRENGTH`.
pub fn ConduitNetwork::strength_at(
  self : ConduitNetwork,
  x : Int64,
  y : Int32,
  z : Int64,
) -> Int32 {
  match self.strengths.get({ x, y, z }) {
    Some(s) => s
    None => 0
  }
}

///|
/// Returns whether the actuator at `(x, y, z)` is currently powered.
pub fn ConduitNetwork::actuator_powered(
  self : ConduitNetwork,
  x : Int64,
  y : Int32,
  z : Int64,
) -> Bool {
  match self.actuator_states.get({ x, y, z }) {
    Some(p) => p
    None => false
  }
}

///|
fn clamp_strength(s : Int32) -> Int32 {
  if s < 0 {
    0
  } else if s > CONDUIT_MAX_STRENGTH {
    CONDUIT_MAX_STRENGTH
  } else {
    s
  }
}

///|
fn node_kind_rank(k : ConduitNodeKind?) -> (Int32, Int32) {
  match k {
    None => (0, 0)
    Some(Wire) => (1, 0)
    Some(Switch(false)) => (2, 0)
    Some(Switch(true)) => (3, 0)
    Some(Source(s)) => (4, s)
    Some(Actuator(MoonlitDoor)) => (5, 0)
    Some(Actuator(Lamp)) => (6, 0)
    Some(Actuator(Custom(c))) => (7, c)
  }
}

///|
fn compare_changes(a : ConduitChange, b : ConduitChange) -> Int32 {
  let c = a.pos.compare(b.pos)
  if c != 0 {
    c
  } else {
    let (ta, pa) = node_kind_rank(a.kind)
    let (tb, pb) = node_kind_rank(b.kind)
    if ta < tb {
      -1
    } else if ta > tb {
      1
    } else if pa < pb {
      -1
    } else if pa > pb {
      1
    } else {
      0
    }
  }
}

///|
fn sort_positions(arr : Array[ConduitPos]) -> Unit {
  let n = arr.length()
  for i in 1..<n {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j].compare(key) > 0 {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = key
  }
}

///|
fn sort_changes(arr : Array[ConduitChange]) -> Unit {
  let n = arr.length()
  for i in 1..<n {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && compare_changes(arr[j], key) > 0 {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = key
  }
}

///|
fn neighbors_6(p : ConduitPos) -> Array[ConduitPos] {
  [
    { x: p.x - 1L, y: p.y, z: p.z },
    { x: p.x + 1L, y: p.y, z: p.z },
    { x: p.x, y: p.y - 1, z: p.z },
    { x: p.x, y: p.y + 1, z: p.z },
    { x: p.x, y: p.y, z: p.z - 1L },
    { x: p.x, y: p.y, z: p.z + 1L },
  ]
}

///|
/// Recomputes exact max-path strengths from scratch over active sources (`SC3-C-004`).
/// Cut branches drop to 0 and cycles never retain stale strength.
fn ConduitNetwork::settle(self : ConduitNetwork) -> Unit {
  self.settled = false
  self.strengths.clear()
  let buckets : FixedArray[Array[ConduitPos]] = FixedArray::makei(
    CONDUIT_MAX_STRENGTH + 1,
    fn(_) { [] },
  )
  let all_pos : Array[ConduitPos] = []
  self.nodes.each(fn(pos, _kind) { all_pos.push(pos) })
  sort_positions(all_pos)

  for pos in all_pos {
    self.strengths[pos] = 0
    match self.nodes.get(pos) {
      Some(Source(raw)) => {
        let s = clamp_strength(raw)
        if s > 0 {
          self.strengths[pos] = s
          buckets[s].push(pos)
        }
      }
      Some(Switch(true)) => {
        self.strengths[pos] = CONDUIT_MAX_STRENGTH
        buckets[CONDUIT_MAX_STRENGTH].push(pos)
      }
      _ => ()
    }
  }

  let mut level = CONDUIT_MAX_STRENGTH
  while level >= 1 {
    let cur = buckets[level]
    let next_s = level - 1
    for pos in cur {
      let cur_s = match self.strengths.get(pos) {
        Some(v) => v
        None => 0
      }
      if cur_s != level {
        continue
      }
      // Actuators receive strength without re-broadcasting.
      match self.nodes.get(pos) {
        Some(Actuator(_)) => continue
        _ => ()
      }
      if next_s <= 0 {
        continue
      }
      for nb in neighbors_6(pos) {
        match self.nodes.get(nb) {
          Some(_) => {
            let old = match self.strengths.get(nb) {
              Some(v) => v
              None => 0
            }
            if next_s > old {
              self.strengths[nb] = next_s
              buckets[next_s].push(nb)
            }
          }
          None => ()
        }
      }
    }
    level = level - 1
  }
  self.settled = true
}

///|
/// Collects actuator transition events AFTER the network has settled (`SC3-C-013`).
fn ConduitNetwork::sync_actuators(self : ConduitNetwork) -> Array[ActuatorEvent] {
  let events : Array[ActuatorEvent] = []
  if !self.settled {
    return events
  }
  let act_pos : Array[ConduitPos] = []
  self.nodes.each(fn(pos, kind) {
    match kind {
      Actuator(_) => act_pos.push(pos)
      _ => ()
    }
  })
  sort_positions(act_pos)
  for pos in act_pos {
    match self.nodes.get(pos) {
      Some(Actuator(kind)) => {
        let strength = match self.strengths.get(pos) {
          Some(s) => s
          None => 0
        }
        let now_powered = strength > 0
        let prev_powered = match self.actuator_states.get(pos) {
          Some(p) => p
          None => false
        }
        if now_powered != prev_powered {
          self.actuator_states[pos] = now_powered
          events.push({ pos, kind, powered: now_powered, strength })
        }
      }
      _ => ()
    }
  }
  events
}

///|
/// Applies queued conduit changes in deterministic position-sorted order (`SC3-C-005`)
/// and settles the network.
pub fn ConduitNetwork::apply_tick(
  self : ConduitNetwork,
  changes : Array[ConduitChange],
) -> Unit {
  let ordered : Array[ConduitChange] = []
  for ch in changes {
    ordered.push(ch)
  }
  sort_changes(ordered)
  self.settled = false
  for ch in ordered {
    match ch.kind {
      Some(k) => {
        self.nodes[ch.pos] = k
        match k {
          Actuator(_) =>
            if !self.actuator_states.contains(ch.pos) {
              self.actuator_states[ch.pos] = false
            }
          _ => self.actuator_states.remove(ch.pos)
        }
      }
      None => {
        self.nodes.remove(ch.pos)
        self.actuator_states.remove(ch.pos)
      }
    }
  }
  self.settle()
  let _ = self.sync_actuators()
}

///|
/// Convenience single-node mutation via deterministic `apply_tick`.
pub fn ConduitNetwork::set_node(
  self : ConduitNetwork,
  x : Int64,
  y : Int32,
  z : Int64,
  kind : ConduitNodeKind?,
) -> Unit {
  self.apply_tick([{ pos: { x, y, z }, kind }])
}

///|
/// Toggles a lunar switch at `(x, y, z)`, settles the entire conduit network first,
/// and then emits exactly one `ActuatorEvent` per changed connected actuator (`SC3-C-013`).
pub fn ConduitNetwork::toggle_switch(
  self : ConduitNetwork,
  x : Int64,
  y : Int32,
  z : Int64,
) -> Array[ActuatorEvent] {
  let pos : ConduitPos = { x, y, z }
  match self.nodes.get(pos) {
    Some(Switch(on)) => {
      self.settled = false
      self.nodes[pos] = Switch(!on)
      self.settle()
      self.sync_actuators()
    }
    _ => []
  }
}
