///|
#derive(Debug, Eq)
pub(all) enum OrbitDiffKind {
  PreserveTail
  UpdateParams(OrbitConfig)
  CrossfadeReverb(OrbitConfig)
  Added(OrbitConfig)
  Removed
}

///|
#derive(Debug, Eq)
pub(all) struct OrbitDiffEntry {
  orbit_index : Int
  kind : OrbitDiffKind
}

///|
pub fn compute_orbit_diff(
  old_orbits : Array[OrbitConfig],
  new_orbits : Array[OrbitConfig],
) -> Array[OrbitDiffEntry] {
  let old_n = old_orbits.length()
  let new_n = new_orbits.length()
  let total = if old_n > new_n { old_n } else { new_n }
  let out : Array[OrbitDiffEntry] = []
  for i in 0..<total {
    if i < old_n && i < new_n {
      let a = old_orbits[i]
      let b = new_orbits[i]
      if a == b {
        out.push({ orbit_index: i, kind: PreserveTail })
      } else if a.rt60 != b.rt60 || a.room_damp != b.room_damp {
        out.push({ orbit_index: i, kind: CrossfadeReverb(b) })
      } else {
        out.push({ orbit_index: i, kind: UpdateParams(b) })
      }
    } else if i < new_n {
      out.push({ orbit_index: i, kind: Added(new_orbits[i]) })
    } else {
      out.push({ orbit_index: i, kind: Removed })
    }
  }
  out
}

///|
#derive(Debug, Eq)
pub(all) struct DispatchedEvent {
  generation : Int
  frame : Int64
  pass : Int64
  event_index : Int
  event : EventV3
}

///|
#derive(Debug, Eq)
pub(all) enum PartitionAuditResult {
  Valid
  DuplicateBoundary(frame~ : Int64, gen_a~ : Int, gen_b~ : Int)
  WrongGenerationBefore(frame~ : Int64, expected_gen~ : Int, got_gen~ : Int)
  WrongGenerationAtOrAfter(frame~ : Int64, expected_gen~ : Int, got_gen~ : Int)
}

///|
pub fn audit_boundary_partition(
  dispatched : Array[DispatchedEvent],
  old_gen : Int,
  new_gen : Int,
  boundary_frame : Int64,
) -> PartitionAuditResult {
  let mut saw_boundary_old = false
  let mut saw_boundary_new = false
  for i in 0..<dispatched.length() {
    let d = dispatched[i]
    if d.frame == boundary_frame {
      if d.generation == old_gen {
        saw_boundary_old = true
      }
      if d.generation == new_gen {
        saw_boundary_new = true
      }
      if saw_boundary_old && saw_boundary_new {
        return DuplicateBoundary(
          frame=boundary_frame,
          gen_a=old_gen,
          gen_b=new_gen,
        )
      }
    }
  }
  for i in 0..<dispatched.length() {
    let d = dispatched[i]
    if d.frame < boundary_frame {
      if d.generation != old_gen {
        return WrongGenerationBefore(
          frame=d.frame,
          expected_gen=old_gen,
          got_gen=d.generation,
        )
      }
    } else if d.generation != new_gen {
      return WrongGenerationAtOrAfter(
        frame=d.frame,
        expected_gen=new_gen,
        got_gen=d.generation,
      )
    }
  }
  Valid
}

///|
fn pass_start_frame(pass : Int64, loop_frames : Double) -> Int64 {
  (pass.to_double() * loop_frames).round().to_int64()
}

///|
fn build_sorted_schedule(
  score : ScoreV3,
) -> (FixedArray[Int64], FixedArray[Int], Double) {
  let n = score.events.length()
  let loop_frames = score.loop_cycles / score.cps * score.sample_rate
  let raw_offsets : FixedArray[Int64] = FixedArray::make(n, 0L)
  let order : FixedArray[Int] = FixedArray::make(n, 0)
  let sec_per_cycle = 1.0 / score.cps
  for i in 0..<n {
    let ev = score.events[i]
    let f = (ev.onset_cycles * sec_per_cycle * score.sample_rate)
      .round()
      .to_int64()
    raw_offsets[i] = if f < 0L { 0L } else { f }
    order[i] = i
  }
  // Stable bottom-up merge sort by (offset, original index)
  if n > 1 {
    let tmp : FixedArray[Int] = FixedArray::make(n, 0)
    let mut width = 1
    while width < n {
      let mut left = 0
      while left < n {
        let mid = if left + width < n { left + width } else { n }
        let right = if left + 2 * width < n { left + 2 * width } else { n }
        let mut i = left
        let mut j = mid
        let mut k = left
        while i < mid && j < right {
          let oi = raw_offsets[order[i]]
          let oj = raw_offsets[order[j]]
          if oi < oj || (oi == oj && order[i] <= order[j]) {
            tmp[k] = order[i]
            i = i + 1
          } else {
            tmp[k] = order[j]
            j = j + 1
          }
          k = k + 1
        }
        while i < mid {
          tmp[k] = order[i]
          i = i + 1
          k = k + 1
        }
        while j < right {
          tmp[k] = order[j]
          j = j + 1
          k = k + 1
        }
        for idx in left..<right {
          order[idx] = tmp[idx]
        }
        left = left + 2 * width
      }
      width = width * 2
    }
  }
  let sorted_offsets : FixedArray[Int64] = FixedArray::make(n, 0L)
  for i in 0..<n {
    sorted_offsets[i] = raw_offsets[order[i]]
  }
  (sorted_offsets, order, loop_frames)
}

///|
fn dispatch_half_open(
  score : ScoreV3,
  offsets : FixedArray[Int64],
  order : FixedArray[Int],
  loop_frames : Double,
  generation : Int,
  lo_frame : Int64,
  hi_frame : Int64,
  out : Array[DispatchedEvent],
) -> Unit {
  let n = offsets.length()
  if n == 0 || lo_frame >= hi_frame || loop_frames <= 0.0 {
    return
  }
  let clamped_lo = if lo_frame < 0L { 0L } else { lo_frame }
  if clamped_lo >= hi_frame {
    return
  }
  let mut pass = (clamped_lo.to_double() / loop_frames).floor().to_int64()
  if pass < 0L {
    pass = 0L
  }
  while pass > 0L && pass_start_frame(pass, loop_frames) > clamped_lo {
    pass = pass - 1L
  }
  while pass_start_frame(pass + 1L, loop_frames) <= clamped_lo {
    pass = pass + 1L
  }
  while pass_start_frame(pass, loop_frames) < hi_frame {
    let base = pass_start_frame(pass, loop_frames)
    let target_rel = clamped_lo - base
    // Binary search first index with offsets[idx] >= target_rel
    let mut left = 0
    let mut right = n
    while left < right {
      let mid = left + (right - left) / 2
      if offsets[mid] < target_rel {
        left = mid + 1
      } else {
        right = mid
      }
    }
    let mut i = left
    while i < n {
      let f = base + offsets[i]
      if f >= hi_frame {
        break
      }
      if f >= clamped_lo {
        let ev_idx = order[i]
        out.push({
          generation,
          frame: f,
          pass,
          event_index: ev_idx,
          event: score.events[ev_idx],
        })
      }
      i = i + 1
    }
    pass = pass + 1L
  }
}

///|
pub struct HotSwapScheduler {
  priv mut active_gen : Int
  priv mut active_score : ScoreV3
  priv mut active_offsets : FixedArray[Int64]
  priv mut active_order : FixedArray[Int]
  priv mut active_loop_frames : Double
  priv mut pending_gen : Int
  priv mut pending_score : ScoreV3?
  priv mut pending_offsets : FixedArray[Int64]
  priv mut pending_order : FixedArray[Int]
  priv mut pending_loop_frames : Double
  priv mut boundary_frame : Int64
  priv mut last_orbit_diff : Array[OrbitDiffEntry]
  priv mut swaps_committed : Int
}

///|
pub fn HotSwapScheduler::new(
  initial_score : ScoreV3,
) -> HotSwapScheduler raise ScoreValidationError {
  validate_score(initial_score)
  let (offsets, order, loop_frames) = build_sorted_schedule(initial_score)
  {
    active_gen: 1,
    active_score: initial_score,
    active_offsets: offsets,
    active_order: order,
    active_loop_frames: loop_frames,
    pending_gen: 0,
    pending_score: None,
    pending_offsets: FixedArray::make(0, 0L),
    pending_order: FixedArray::make(0, 0),
    pending_loop_frames: 0.0,
    boundary_frame: 0L,
    last_orbit_diff: [],
    swaps_committed: 0,
  }
}

///|
pub fn HotSwapScheduler::active_generation(self : HotSwapScheduler) -> Int {
  self.active_gen
}

///|
pub fn HotSwapScheduler::pending_generation(self : HotSwapScheduler) -> Int {
  self.pending_gen
}

///|
pub fn HotSwapScheduler::swaps_committed(self : HotSwapScheduler) -> Int {
  self.swaps_committed
}

///|
pub fn HotSwapScheduler::boundary_frame(self : HotSwapScheduler) -> Int64 {
  self.boundary_frame
}

///|
pub fn HotSwapScheduler::is_swap_pending(self : HotSwapScheduler) -> Bool {
  self.pending_gen != 0
}

///|
pub fn HotSwapScheduler::active_score(self : HotSwapScheduler) -> ScoreV3 {
  self.active_score
}

///|
pub fn HotSwapScheduler::last_orbit_diff(
  self : HotSwapScheduler,
) -> Array[OrbitDiffEntry] {
  self.last_orbit_diff
}

///|
pub fn HotSwapScheduler::stage_generation(
  self : HotSwapScheduler,
  score : ScoreV3,
  boundary_frame : Int64,
) -> Array[OrbitDiffEntry] raise ScoreValidationError {
  validate_score(score)
  let safe_boundary = if boundary_frame < 0L { 0L } else { boundary_frame }
  let diff = compute_orbit_diff(self.active_score.orbits, score.orbits)
  let (offsets, order, loop_frames) = build_sorted_schedule(score)
  self.pending_gen = self.active_gen + 1
  self.pending_score = Some(score)
  self.pending_offsets = offsets
  self.pending_order = order
  self.pending_loop_frames = loop_frames
  self.boundary_frame = safe_boundary
  self.last_orbit_diff = diff
  diff
}

///|
fn HotSwapScheduler::commit_pending(self : HotSwapScheduler) -> Unit {
  match self.pending_score {
    Some(next_score) => {
      self.active_gen = self.pending_gen
      self.active_score = next_score
      self.active_offsets = self.pending_offsets
      self.active_order = self.pending_order
      self.active_loop_frames = self.pending_loop_frames
      self.pending_gen = 0
      self.pending_score = None
      self.pending_offsets = FixedArray::make(0, 0L)
      self.pending_order = FixedArray::make(0, 0)
      self.pending_loop_frames = 0.0
      self.swaps_committed = self.swaps_committed + 1
    }
    None => ()
  }
}

///|
pub fn HotSwapScheduler::dispatch_block(
  self : HotSwapScheduler,
  start_frame : Int64,
  frames : Int,
) -> Array[DispatchedEvent] {
  let out : Array[DispatchedEvent] = []
  if frames <= 0 {
    return out
  }
  let end_frame = start_frame + frames.to_int64()
  if self.pending_gen == 0 {
    dispatch_half_open(
      self.active_score,
      self.active_offsets,
      self.active_order,
      self.active_loop_frames,
      self.active_gen,
      start_frame,
      end_frame,
      out,
    )
    return out
  }
  let boundary = self.boundary_frame
  if end_frame <= boundary {
    dispatch_half_open(
      self.active_score,
      self.active_offsets,
      self.active_order,
      self.active_loop_frames,
      self.active_gen,
      start_frame,
      end_frame,
      out,
    )
  } else if start_frame < boundary {
    // Block straddles boundary: strictly < boundary from active_gen, >= boundary from pending_gen
    dispatch_half_open(
      self.active_score,
      self.active_offsets,
      self.active_order,
      self.active_loop_frames,
      self.active_gen,
      start_frame,
      boundary,
      out,
    )
    self.commit_pending()
    dispatch_half_open(
      self.active_score,
      self.active_offsets,
      self.active_order,
      self.active_loop_frames,
      self.active_gen,
      boundary,
      end_frame,
      out,
    )
  } else {
    // Block begins at or after boundary: commit first so onset >= boundary comes exclusively from new gen
    self.commit_pending()
    dispatch_half_open(
      self.active_score,
      self.active_offsets,
      self.active_order,
      self.active_loop_frames,
      self.active_gen,
      start_frame,
      end_frame,
      out,
    )
  }
  out
}
