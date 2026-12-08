///|
/// Constrained Neo-Riemannian Tonnetz beam search guided by Chew's Spiral Array
/// tension arches (`@harmony.score_spiral_tension`), parsimonious voice-leading,
/// anti-backtracking taboo penalties, and final tonic cadential resolution.

///|
#derive(Debug, Eq)
pub(all) enum TonnetzMove {
  MoveStart
  MoveP
  MoveL
  MoveR
  MoveN
  MoveS
  MoveH
  MoveDom7
  MoveDiatonicStep(Int)
  MoveCadenceTonic
}

///|
#derive(Debug, Eq)
pub(all) struct TonnetzStep {
  triad : @harmony.Triad
  is_dom7 : Bool
  move_taken : TonnetzMove
  spiral_tension : Double
  vl_distance : Int
}

///|
/// Maps a chromatic pitch class `0..11` to its circle-of-fifths coordinate closest
/// to `anchor_k` (within `[anchor_k - 5, anchor_k + 6]`).
fn pc_to_nearest_fifths_k(pc : Int, anchor_k : Int) -> Int {
  let target_pc = @harmony.mod_pos(pc, 12)
  let mut best_k = anchor_k
  let mut best_dist = 100
  for delta = -5; delta <= 6; delta = delta + 1 {
    let k = anchor_k + delta
    let k_pc = @harmony.mod_pos(k * 7, 12)
    if k_pc == target_pc {
      let d = delta.abs()
      if d < best_dist {
        best_dist = d
        best_k = k
      }
    }
  }
  best_k
}

///|
fn triad_spiral_ks(
  triad : @harmony.Triad,
  is_dom7 : Bool,
  key_k : Int,
) -> Array[Int] {
  let rk = pc_to_nearest_fifths_k(triad.root, key_k)
  if is_dom7 {
    // Dominant 7th: root, major 3rd (+4), perfect 5th (+1), minor 7th (-2)
    [rk, rk + 4, rk + 1, rk - 2]
  } else if triad.is_minor {
    // Minor triad: root, minor 3rd (-3), perfect 5th (+1)
    [rk, rk - 3, rk + 1]
  } else {
    // Major triad: root, major 3rd (+4), perfect 5th (+1)
    [rk, rk + 4, rk + 1]
  }
}

///|
fn pc_semitone_dist(a : Int, b : Int) -> Int {
  let d = @harmony.mod_pos(a - b, 12)
  if d > 6 {
    12 - d
  } else {
    d
  }
}

///|
/// Minimum parsimonious voice-leading distance (sum of semitone displacements)
/// across all 6 permutations of two triads' pitch-class sets.
fn triad_vl_distance(a : @harmony.Triad, b : @harmony.Triad) -> Int {
  let pa = a.pitch_classes()
  let pb = b.pitch_classes()
  let perms : Array[(Int, Int, Int)] = [
    (0, 1, 2),
    (0, 2, 1),
    (1, 0, 2),
    (1, 2, 0),
    (2, 0, 1),
    (2, 1, 0),
  ]
  let mut best = 100
  for p in perms {
    let (i0, i1, i2) = p
    let cost = pc_semitone_dist(pa[0], pb[i0]) +
      pc_semitone_dist(pa[1], pb[i1]) +
      pc_semitone_dist(pa[2], pb[i2])
    if cost < best {
      best = cost
    }
  }
  best
}

///|
fn diatonic_step_triad(
  cur : @harmony.Triad,
  key_root : Int,
  key_is_major : Bool,
  delta_deg : Int,
) -> @harmony.Triad {
  let major_pcs : Array[Int] = [0, 2, 4, 5, 7, 9, 11]
  let major_is_min : Array[Bool] = [false, true, true, false, false, true, true]
  let minor_pcs : Array[Int] = [0, 2, 3, 5, 7, 8, 10]
  let minor_is_min : Array[Bool] = [true, true, false, true, false, false, false]
  let pcs = if key_is_major { major_pcs } else { minor_pcs }
  let mins = if key_is_major { major_is_min } else { minor_is_min }
  let rel = @harmony.mod_pos(cur.root - key_root, 12)
  let mut deg = 0
  let mut best_d = 12
  for i = 0; i < 7; i = i + 1 {
    let d = pc_semitone_dist(rel, pcs[i])
    if d < best_d {
      best_d = d
      deg = i
    }
  }
  let next_deg = @harmony.mod_pos(deg + delta_deg, 7)
  let next_root = @harmony.mod_pos(key_root + pcs[next_deg], 12)
  @harmony.Triad::new(next_root, mins[next_deg])
}

///|
fn expand_tonnetz_neighbors(
  cur : @harmony.Triad,
  start_triad : @harmony.Triad,
  key_root : Int,
  key_is_major : Bool,
  is_final_bar : Bool,
) -> Array[(TonnetzMove, @harmony.Triad, Bool)] {
  let out : Array[(TonnetzMove, @harmony.Triad, Bool)] = [
    (MoveP, @harmony.apply_p(cur), false),
    (MoveL, @harmony.apply_l(cur), false),
    (MoveR, @harmony.apply_r(cur), false),
    (MoveN, @harmony.apply_n(cur), false),
    (MoveS, @harmony.apply_s(cur), false),
    (MoveH, @harmony.apply_h(cur), false),
    // Dominant 7th of the home key (or secondary dominant V of cur)
    (
      MoveDom7,
      @harmony.Triad::new(@harmony.mod_pos(key_root + 7, 12), false),
      true,
    ),
    (
      MoveDiatonicStep(1),
      diatonic_step_triad(cur, key_root, key_is_major, 1),
      false,
    ),
    (
      MoveDiatonicStep(-1),
      diatonic_step_triad(cur, key_root, key_is_major, -1),
      false,
    ),
  ]
  if is_final_bar {
    out.push((MoveCadenceTonic, start_triad, false))
  }
  out
}

///|
fn normalized_spiral_tension(
  triad : @harmony.Triad,
  is_dom7 : Bool,
  prev_ce : @harmony.Vec3?,
  key_k : Int,
  key_ce : @harmony.Vec3,
) -> (Double, @harmony.Vec3) {
  let ks = triad_spiral_ks(triad, is_dom7, key_k)
  let score = @harmony.score_spiral_tension(ks, prev_ce, key_ce)
  let ce = @harmony.spiral_center_of_effect(ks)
  let dom_boost = if is_dom7 { 0.18 } else { 0.0 }
  let raw = (score.tensile_strain * 0.78 + score.cloud_momentum * 0.22) / 2.25 +
    dom_boost
  (clamp_double(raw, 0.0, 1.0), ce)
}

///|
priv struct BeamNode {
  steps : Array[TonnetzStep]
  last_ce : @harmony.Vec3
  cost : Double
}

///|
/// Constrained beam search over Neo-Riemannian Tonnetz + functional dominant &
/// diatonic moves (`{P, L, R, N, S, H, Dom7, DiatonicStep}`) optimizing a target
/// phrase tension arch via `@harmony.score_spiral_tension`, parsimonious
/// voice-leading cost, anti-backtracking taboo, and final tonic resolution.
pub fn beam_search_tonnetz(
  start_root : Int,
  start_is_major : Bool,
  target_tension_arc : Array[Double],
  beam_width : Int,
  seed : UInt64,
) -> Array[TonnetzStep] raise ComposeError {
  if target_tension_arc.length() == 0 {
    raise InvalidBeamInput(message="target_tension_arc must be non-empty")
  }
  if beam_width <= 0 {
    raise InvalidBeamInput(message="beam_width must be positive")
  }
  for t in target_tension_arc {
    if t.is_nan() || t.is_inf() {
      raise InvalidBeamInput(message="target_tension_arc values must be finite")
    }
  }
  let root_pc = @harmony.mod_pos(start_root, 12)
  let start_triad = @harmony.Triad::new(root_pc, !start_is_major)
  let key_k = pc_to_nearest_fifths_k(root_pc, 0)
  let key_ce = if start_is_major {
    @harmony.spiral_key_major(key_k)
  } else {
    @harmony.spiral_key_minor(key_k)
  }
  let (t0, ce0) = normalized_spiral_tension(
    start_triad,
    false,
    None,
    key_k,
    key_ce,
  )
  let init_step : TonnetzStep = {
    triad: start_triad,
    is_dom7: false,
    move_taken: MoveStart,
    spiral_tension: t0,
    vl_distance: 0,
  }
  let mut beam : Array[BeamNode] = [
    { steps: [init_step], last_ce: ce0, cost: (t0 - target_tension_arc[0]).abs() },
  ]
  let rng = @time.SplitMix64::new(seed)
  let n_bars = target_tension_arc.length()
  let dom_root = @harmony.mod_pos(root_pc + 7, 12)
  for b = 1; b < n_bars; b = b + 1 {
    let is_final = b == n_bars - 1
    let target_t = clamp_double(target_tension_arc[b], 0.0, 1.0)
    let next_candidates : Array[BeamNode] = []
    for node in beam {
      let prev_step = node.steps[node.steps.length() - 1]
      let prev_triad = prev_step.triad
      let neighbors = expand_tonnetz_neighbors(
        prev_triad,
        start_triad,
        root_pc,
        start_is_major,
        is_final,
      )
      for cand in neighbors {
        let (mv, next_triad, next_dom7) = cand
        let (tens, next_ce) = normalized_spiral_tension(
          next_triad,
          next_dom7,
          Some(node.last_ce),
          key_k,
          key_ce,
        )
        let vl = triad_vl_distance(prev_triad, next_triad)
        // Tension arch tracking error
        let tension_err = (tens - target_t).abs() * 5.0
        // Parsimonious voice-leading cost
        let vl_cost = vl.to_double() * 0.22
        // Anti-backtracking & short-loop taboo penalty (relaxed on final tonic landing)
        let mut taboo_pen = 0.0
        if next_triad == prev_triad && next_dom7 == prev_step.is_dom7 {
          taboo_pen = taboo_pen + 3.5
        }
        if !is_final && node.steps.length() >= 2 {
          let prev2 = node.steps[node.steps.length() - 2].triad
          if next_triad == prev2 {
            taboo_pen = taboo_pen + 1.8
          }
        }
        // Final bar enforces tonic cadence landing & rewards V->I / dominant approach
        let mut cadence_pen = 0.0
        if is_final {
          if next_triad != start_triad || next_dom7 {
            cadence_pen = cadence_pen + 50.0
          } else if prev_triad.root == dom_root || prev_step.is_dom7 {
            cadence_pen = cadence_pen - 0.8
          }
        }
        let tie = rng.next_unit() * 1.0e-5
        let step_cost = tension_err + vl_cost + taboo_pen + cadence_pen + tie
        let new_steps : Array[TonnetzStep] = Array(
          capacity=node.steps.length() + 1,
        )
        for s in node.steps {
          new_steps.push(s)
        }
        new_steps.push({
          triad: next_triad,
          is_dom7: next_dom7,
          move_taken: mv,
          spiral_tension: tens,
          vl_distance: vl,
        })
        next_candidates.push({
          steps: new_steps,
          last_ce: next_ce,
          cost: node.cost + step_cost,
        })
      }
    }
    next_candidates.sort_by((a, b) => a.cost.compare(b.cost))
    let keep = if next_candidates.length() < beam_width {
      next_candidates.length()
    } else {
      beam_width
    }
    let pruned : Array[BeamNode] = Array(capacity=keep)
    for i = 0; i < keep; i = i + 1 {
      pruned.push(next_candidates[i])
    }
    beam = pruned
  }
  beam[0].steps
}

///|
/// Computes Pearson linear correlation `r in [-1.0, 1.0]` between two equal-length series.
pub fn pearson_correlation(xs : Array[Double], ys : Array[Double]) -> Double {
  let n = xs.length()
  if n < 2 || n != ys.length() {
    return 0.0
  }
  let mut mx = 0.0
  let mut my = 0.0
  for i = 0; i < n; i = i + 1 {
    mx = mx + xs[i]
    my = my + ys[i]
  }
  mx = mx / n.to_double()
  my = my / n.to_double()
  let mut num = 0.0
  let mut dx2 = 0.0
  let mut dy2 = 0.0
  for i = 0; i < n; i = i + 1 {
    let dx = xs[i] - mx
    let dy = ys[i] - my
    num = num + dx * dy
    dx2 = dx2 + dx * dx
    dy2 = dy2 + dy * dy
  }
  let denom = (dx2 * dy2).sqrt()
  if denom < 1.0e-12 {
    0.0
  } else {
    num / denom
  }
}
