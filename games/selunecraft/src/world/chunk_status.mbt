///|
/// Ordered chunk status pipeline with residency tracking and 3x3 neighbour readiness
/// (`SC3-A-008`, `SC3-A-009`).

///|
#derive(Eq, Compare, Hash, Debug)
pub(all) enum ChunkStatus {
  Empty
  StructureStarts
  Biomes
  Noise
  Surface
  Carvers
  Features
  Light
  Full
}

///|
pub fn ChunkStatus::ordinal(self : ChunkStatus) -> Int32 {
  match self {
    Empty => 0
    StructureStarts => 1
    Biomes => 2
    Noise => 3
    Surface => 4
    Carvers => 5
    Features => 6
    Light => 7
    Full => 8
  }
}

///|
pub fn ChunkStatus::next(self : ChunkStatus) -> ChunkStatus? {
  match self {
    Empty => Some(StructureStarts)
    StructureStarts => Some(Biomes)
    Biomes => Some(Noise)
    Noise => Some(Surface)
    Surface => Some(Carvers)
    Carvers => Some(Features)
    Features => Some(Light)
    Light => Some(Full)
    Full => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PipelineError {
  AlreadyFull(ChunkKey)
  NeighboursNotReady(ChunkKey, Array[ChunkKey])
  OutOfDomain(ChunkKey)
  InvalidTransition(ChunkKey, ChunkStatus, ChunkStatus)
}

///|
#derive(Eq, Debug)
pub(all) struct StatusTransition {
  key : ChunkKey
  residency : Int64
  from : ChunkStatus
  to : ChunkStatus
}

///|
/// Manages chunk lifecycle status transitions across a signed 32-bit chunk domain.
pub struct ChunkPipeline {
  min_cx : Int32
  max_cx : Int32
  min_cz : Int32
  max_cz : Int32
  active : Map[ChunkKey, ChunkStatus]
  residencies : Map[ChunkKey, Int64]
  transitions : Array[StatusTransition]
}

///|
/// Create a `ChunkPipeline` spanning the full signed 32-bit chunk coordinate domain.
pub fn ChunkPipeline::new() -> ChunkPipeline {
  {
    min_cx: CHUNK_COORD_MIN,
    max_cx: CHUNK_COORD_MAX,
    min_cz: CHUNK_COORD_MIN,
    max_cz: CHUNK_COORD_MAX,
    active: Map([]),
    residencies: Map([]),
    transitions: [],
  }
}

///|
/// Create a `ChunkPipeline` constrained to an explicit `[min_cx..=max_cx] x [min_cz..=max_cz]` domain.
pub fn ChunkPipeline::with_bounds(
  min_cx : Int32,
  max_cx : Int32,
  min_cz : Int32,
  max_cz : Int32,
) -> ChunkPipeline {
  {
    min_cx,
    max_cx,
    min_cz,
    max_cz,
    active: Map([]),
    residencies: Map([]),
    transitions: [],
  }
}

///|
pub fn ChunkPipeline::in_domain(self : ChunkPipeline, key : ChunkKey) -> Bool {
  key.cx >= self.min_cx &&
  key.cx <= self.max_cx &&
  key.cz >= self.min_cz &&
  key.cz <= self.max_cz
}

///|
/// Load `key` at `ChunkStatus::Empty` if not currently resident.
/// Each fresh load after eviction increments the chunk's residency generation.
pub fn ChunkPipeline::load(self : ChunkPipeline, key : ChunkKey) -> Int64 {
  if self.active.contains(key) {
    self.residencies.get(key).unwrap_or(1L)
  } else {
    let prev = self.residencies.get(key).unwrap_or(0L)
    let next_res = prev + 1L
    self.residencies[key] = next_res
    self.active[key] = Empty
    next_res
  }
}

///|
/// Evict `key` from the active table. Subsequent loads begin a new residency generation.
pub fn ChunkPipeline::evict(self : ChunkPipeline, key : ChunkKey) -> Bool {
  if self.active.contains(key) {
    self.active.remove(key)
    true
  } else {
    false
  }
}

///|
pub fn ChunkPipeline::status(
  self : ChunkPipeline,
  key : ChunkKey,
) -> ChunkStatus? {
  self.active.get(key)
}

///|
/// Return the current (or most recent) residency generation for `key` (`0L` if never loaded).
pub fn ChunkPipeline::residency(self : ChunkPipeline, key : ChunkKey) -> Int64 {
  self.residencies.get(key).unwrap_or(0L)
}

///|
/// Return all in-domain neighbours in the 3x3 ring around `key` (excluding `key` itself).
/// Uses 64-bit arithmetic so signed 32-bit boundary coordinates never wrap around.
pub fn ChunkPipeline::in_domain_neighbours(
  self : ChunkPipeline,
  key : ChunkKey,
) -> Array[ChunkKey] {
  let out : Array[ChunkKey] = []
  let min_x = self.min_cx.to_int64()
  let max_x = self.max_cx.to_int64()
  let min_z = self.min_cz.to_int64()
  let max_z = self.max_cz.to_int64()
  let cx64 = key.cx.to_int64()
  let cz64 = key.cz.to_int64()
  for dz in -1L..<=1L {
    let nz = cz64 + dz
    if nz < min_z || nz > max_z {
      continue
    }
    for dx in -1L..<=1L {
      if dx == 0L && dz == 0L {
        continue
      }
      let nx = cx64 + dx
      if nx < min_x || nx > max_x {
        continue
      }
      out.push({ cx: nx.to_int(), cz: nz.to_int() })
    }
  }
  out
}

///|
/// Check whether every in-domain 3x3 neighbour of `key` is loaded at `Carvers` or later (`SC3-A-009`).
pub fn ChunkPipeline::neighbours_ready(
  self : ChunkPipeline,
  key : ChunkKey,
) -> Bool {
  if !self.in_domain(key) {
    return false
  }
  let neighbours = self.in_domain_neighbours(key)
  for nb in neighbours {
    match self.active.get(nb) {
      Some(st) =>
        if st.ordinal() < Carvers.ordinal() {
          return false
        }
      None => return false
    }
  }
  true
}

///|
/// Advance `key` by strictly one pipeline stage within its current residency generation.
/// Enforces `neighbours_ready(key)` before transitioning from `Carvers` to `Features`.
pub fn ChunkPipeline::advance(
  self : ChunkPipeline,
  key : ChunkKey,
) -> Result[ChunkStatus, PipelineError] {
  if !self.in_domain(key) {
    return Err(OutOfDomain(key))
  }
  let cur = match self.active.get(key) {
    Some(st) => st
    None => {
      let _ = self.load(key)
      Empty
    }
  }
  let next_status = match cur.next() {
    Some(ns) => ns
    None => return Err(AlreadyFull(key))
  }
  if next_status == Features && !self.neighbours_ready(key) {
    let missing : Array[ChunkKey] = []
    for nb in self.in_domain_neighbours(key) {
      let ok = match self.active.get(nb) {
        Some(st) => st.ordinal() >= Carvers.ordinal()
        None => false
      }
      if !ok {
        missing.push(nb)
      }
    }
    return Err(NeighboursNotReady(key, missing))
  }
  let res = self.residencies.get(key).unwrap_or(1L)
  self.active[key] = next_status
  self.transitions.push({
    key,
    residency: res,
    from: cur,
    to: next_status,
  })
  Ok(next_status)
}

///|
pub fn ChunkPipeline::trace(self : ChunkPipeline) -> Array[StatusTransition] {
  let out : Array[StatusTransition] = []
  for tr in self.transitions {
    out.push(tr)
  }
  out
}

///|
/// Verify the `SC3-A-008` monotonic single-stage invariant over a transition trace:
/// within every `(key, residency)` generation, each transition must advance `ordinal` by +1
/// and chain contiguously from `Empty` without resets or stage skips.
pub fn verify_pipeline_trace(
  transitions : Array[StatusTransition],
) -> Result[Unit, String] {
  let last_status : Map[(ChunkKey, Int64), ChunkStatus] = Map([])
  for i in 0..<transitions.length() {
    let tr = transitions[i]
    if tr.to.ordinal() != tr.from.ordinal() + 1 {
      return Err(
        "non-adjacent transition at step " +
        i.to_string() +
        ": ordinal " +
        tr.from.ordinal().to_string() +
        " -> " +
        tr.to.ordinal().to_string(),
      )
    }
    let rk = (tr.key, tr.residency)
    match last_status.get(rk) {
      Some(prev) =>
        if tr.from != prev {
          return Err(
            "discontinuous or reset transition within residency " +
            tr.residency.to_string() +
            " at step " +
            i.to_string(),
          )
        }
      None =>
        if tr.from != Empty {
          return Err(
            "first transition in residency " +
            tr.residency.to_string() +
            " did not start from Empty at step " +
            i.to_string(),
          )
        }
    }
    last_status[rk] = tr.to
  }
  Ok(())
}
