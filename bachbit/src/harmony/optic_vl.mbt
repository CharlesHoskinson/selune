///|
#derive(Debug, Eq)
pub(all) struct OpticMask {
  o : Bool
  p : Bool
  t : Bool
  i : Bool
  c : Bool
}

///|
#derive(Debug, Eq)
pub(all) enum VoicingIdiom {
  SatbChorale
  JazzRootlessA
  JazzRootlessB
  QuartalSoWhat
  Drop2Open
  UpperStructure
}

///|
#derive(Debug, Eq)
pub(all) struct SeamVoiceAudit {
  passed : Bool
  verdict : String
  max_seam_leap : Int32
  parallel_perfect_count : Int32
  crossing_count : Int32
  tendency_resolutions : Int32
  tendency_violations : Int32
  is_periodic_orbit : Bool
  soprano_arc_mae : Double
}

///|
pub fn norm_o(chord : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  for x in chord {
    out.push(mod_pos(x, 12))
  }
  out
}

///|
pub fn norm_p(chord : Array[Int32]) -> Array[Int32] {
  let out = chord.copy()
  out.sort_by((a, b) => a - b)
  out
}

///|
pub fn norm_t(chord : Array[Int32]) -> Array[Int32] {
  if chord.length() == 0 {
    return []
  }
  let base = chord[0]
  let out : Array[Int32] = []
  for x in chord {
    out.push(x - base)
  }
  out
}

///|
pub fn norm_c(chord : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  for x in chord {
    if out.length() == 0 || out[out.length() - 1] != x {
      out.push(x)
    }
  }
  out
}

///|
pub fn norm_op(chord : Array[Int32]) -> Array[Int32] {
  norm_p(norm_o(chord))
}

///|
pub fn norm_opc(chord : Array[Int32]) -> Array[Int32] {
  norm_c(norm_op(chord))
}

///|
fn cmp_i32_arr(a : Array[Int32], b : Array[Int32]) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < n; i = i + 1 {
    if a[i] != b[i] {
      return a[i] - b[i]
    }
  }
  a.length() - b.length()
}

///|
fn best_circular_opt(op_sorted : Array[Int32]) -> Array[Int32] {
  let n = op_sorted.length()
  if n == 0 {
    return []
  }
  let mut best : Array[Int32] = []
  for rot = 0; rot < n; rot = rot + 1 {
    let base = op_sorted[rot]
    let candidate : Array[Int32] = []
    for k = 0; k < n; k = k + 1 {
      let idx = (rot + k) % n
      let raw = op_sorted[idx] - base
      candidate.push(if raw < 0 { raw + 12 } else { raw })
    }
    if best.length() == 0 || cmp_i32_arr(candidate, best) < 0 {
      best = candidate
    }
  }
  best
}

///|
/// OPT normal form (Callender, Quinn & Tymoczko 2008): chord type modulo Octave, Permutation, Transposition.
pub fn norm_opt(chord : Array[Int32]) -> Array[Int32] {
  best_circular_opt(norm_op(chord))
}

///|
/// OPTIC normal form (Forte/Tymoczko set class): modulo Octave, Permutation, Transposition, Inversion, Cardinality.
pub fn norm_optic(chord : Array[Int32]) -> Array[Int32] {
  let opc = norm_opc(chord)
  if opc.length() == 0 {
    return []
  }
  let forward = best_circular_opt(opc)
  let inv_raw : Array[Int32] = []
  for x in opc {
    inv_raw.push(mod_pos(-x, 12))
  }
  let backward = best_circular_opt(norm_p(inv_raw))
  if cmp_i32_arr(backward, forward) < 0 {
    backward
  } else {
    forward
  }
}

///|
pub fn optic_normalize(chord : Array[Int32], mask : OpticMask) -> Array[Int32] {
  let mut cur = chord.copy()
  if mask.o {
    cur = norm_o(cur)
  }
  if mask.p {
    cur = norm_p(cur)
  }
  if mask.c {
    cur = norm_c(cur)
  }
  if mask.t {
    cur = if mask.o && mask.p { best_circular_opt(cur) } else { norm_t(cur) }
  }
  if mask.i {
    let inv_raw : Array[Int32] = []
    for x in cur {
      inv_raw.push(if mask.o { mod_pos(-x, 12) } else { -x })
    }
    let inv_norm = if mask.o && mask.p && mask.t {
      best_circular_opt(norm_p(inv_raw))
    } else if mask.p {
      let sorted_inv = norm_p(inv_raw)
      if mask.t {
        norm_t(sorted_inv)
      } else {
        sorted_inv
      }
    } else if mask.t {
      norm_t(inv_raw)
    } else {
      inv_raw
    }
    if cmp_i32_arr(inv_norm, cur) < 0 {
      cur = inv_norm
    }
  }
  cur
}

///|
pub fn optic_equivalent(
  a : Array[Int32],
  b : Array[Int32],
  mask : OpticMask,
) -> Bool {
  cmp_i32_arr(optic_normalize(a, mask), optic_normalize(b, mask)) == 0
}

///|
fn chord_third_pc(chord : ChordSymbol) -> Int32 {
  for iv_st in chord.intervals {
    let m = mod_pos(iv_st, 12)
    if m == 3 || m == 4 || m == 2 || m == 5 {
      return mod_pos(chord.root_pc + m, 12)
    }
  }
  mod_pos(chord.root_pc + 4, 12)
}

///|
fn chord_fifth_pc(chord : ChordSymbol) -> Int32 {
  for iv_st in chord.intervals {
    let m = mod_pos(iv_st, 12)
    if m == 7 || m == 6 || m == 8 {
      return mod_pos(chord.root_pc + m, 12)
    }
  }
  mod_pos(chord.root_pc + 7, 12)
}

///|
fn chord_seventh_pc(chord : ChordSymbol) -> Int32? {
  for iv_st in chord.intervals {
    let m = mod_pos(iv_st, 12)
    if m == 10 || m == 11 || m == 9 {
      return Some(mod_pos(chord.root_pc + m, 12))
    }
  }
  None
}

///|
fn stack_pcs_ascending(pcs : Array[Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  for pc in pcs {
    let p = mod_pos(pc, 12)
    if out.length() == 0 {
      out.push(p)
    } else {
      let prev = out[out.length() - 1]
      out.push(prev + 1 + mod_pos(p - prev - 1, 12))
    }
  }
  out
}

///|
fn push_candidate_if_valid(
  out : Array[Array[Int32]],
  v : Array[Int32],
  min_midi : Int32,
  max_midi : Int32,
  satb_bounds : Bool,
) -> Unit {
  if v.length() != 4 {
    return
  }
  if v[0] < min_midi || v[3] > max_midi {
    return
  }
  for i = 1; i < 4; i = i + 1 {
    if v[i] <= v[i - 1] {
      return
    }
  }
  if satb_bounds {
    // Kulitta SATB spacing discipline: upper adjacent voices <= 12 semitones apart
    if v[2] - v[1] > 12 || v[3] - v[2] > 12 || v[1] - v[0] > 19 {
      return
    }
  }
  for existing in out {
    if cmp_i32_arr(existing, v) == 0 {
      return
    }
  }
  out.push(v)
}

///|
fn emit_octave_placements(
  out : Array[Array[Int32]],
  shape : Array[Int32],
  min_midi : Int32,
  max_midi : Int32,
  satb_bounds : Bool,
) -> Unit {
  if shape.length() != 4 {
    return
  }
  let mut shift = floor_div(min_midi - shape[0] + 11, 12) * 12
  while shape[3] + shift <= max_midi {
    let placed : Array[Int32] = [
      shape[0] + shift,
      shape[1] + shift,
      shape[2] + shift,
      shape[3] + shift,
    ]
    push_candidate_if_valid(out, placed, min_midi, max_midi, satb_bounds)
    shift = shift + 12
  }
}

///|
/// Generates idiom-authentic 4-voice strictly ascending candidate voicings for a HarmonicSpan.
pub fn idiom_candidate_voicings(
  span : HarmonicSpan,
  idiom : VoicingIdiom,
  min_midi~ : Int32 = 40,
  max_midi~ : Int32 = 84,
) -> Array[Array[Int32]] {
  let chord = span.chord
  let r = chord.root_pc
  let t3 = chord_third_pc(chord)
  let t5 = chord_fifth_pc(chord)
  let t7 = match chord_seventh_pc(chord) {
    Some(s) => s
    None => mod_pos(r + 9, 12)
  }
  let t9 = mod_pos(r + 2, 12)
  let t11_sharp = mod_pos(r + 6, 12)
  let t13 = mod_pos(r + 9, 12)
  let out : Array[Array[Int32]] = []
  match idiom {
    SatbChorale => {
      // SATB chorale: close & open (drop-2 / spread) placements of root-doubled triads or 7th chords
      let base_pcs : Array[Int32] = match chord_seventh_pc(chord) {
        Some(s) => [r, t3, t5, s]
        None => [r, t3, t5, r]
      }
      // Build all 4-voice rotations with bass prioritized on root/third/fifth + open spreads
      let rot_shapes : Array[Array[Int32]] = [
        [base_pcs[0], base_pcs[1], base_pcs[2], base_pcs[3]],
        [base_pcs[0], base_pcs[2], base_pcs[3], base_pcs[1]],
        [base_pcs[0], base_pcs[3], base_pcs[1], base_pcs[2]],
        [base_pcs[1], base_pcs[2], base_pcs[3], base_pcs[0]],
        [base_pcs[1], base_pcs[0], base_pcs[2], base_pcs[3]],
        [base_pcs[2], base_pcs[0], base_pcs[1], base_pcs[3]],
        [base_pcs[3], base_pcs[0], base_pcs[1], base_pcs[2]],
        [base_pcs[0], base_pcs[2], base_pcs[1], base_pcs[3]],
      ]
      for pcs in rot_shapes {
        let close = stack_pcs_ascending(pcs)
        emit_octave_placements(out, close, min_midi, max_midi, true)
        // Also add wide bass-down-an-octave chorale spacing
        let wide : Array[Int32] = [close[0] - 12, close[1], close[2], close[3]]
        emit_octave_placements(out, wide, min_midi, max_midi, true)
      }
    }
    JazzRootlessA => {
      // Bill Evans rootless A-form (3-5-7-9) and B-form inversions for smooth voice leading
      let forms : Array[Array[Int32]] = [
        [t3, t5, t7, t9],
        [t3, t13, t7, t9],
        [t7, t9, t3, t5],
        [t7, t9, t3, t13],
        [t5, t7, t9, t3],
        [t9, t3, t5, t7],
      ]
      for pcs in forms {
        let st = stack_pcs_ascending(pcs)
        emit_octave_placements(out, st, min_midi, max_midi, false)
      }
    }
    JazzRootlessB => {
      let forms : Array[Array[Int32]] = [
        [t7, t9, t3, t5],
        [t7, t9, t3, t13],
        [t3, t5, t7, t9],
        [t3, t13, t7, t9],
        [t9, t3, t5, t7],
        [t5, t7, t9, t3],
      ]
      for pcs in forms {
        let st = stack_pcs_ascending(pcs)
        emit_octave_placements(out, st, min_midi, max_midi, false)
      }
    }
    QuartalSoWhat => {
      // Modal quartal stacks (4th-4th-4th and 4th-4th-3rd So What voicings anchored to chord tones)
      let anchors : Array[Int32] = [r, t3, t5, t7, t9]
      for anc in anchors {
        let q1 : Array[Int32] = [anc, anc + 5, anc + 10, anc + 14]
        let q2 : Array[Int32] = [anc, anc + 5, anc + 10, anc + 15]
        let q3 : Array[Int32] = [anc, anc + 5, anc + 9, anc + 14]
        emit_octave_placements(out, q1, min_midi, max_midi, false)
        emit_octave_placements(out, q2, min_midi, max_midi, false)
        emit_octave_placements(out, q3, min_midi, max_midi, false)
      }
    }
    Drop2Open => {
      let cfg = VoiceLeadConfig::default(min_midi~, max_midi~, voices=4)
      let gen = generate_candidate_voicings(chord, cfg)
      for v in gen {
        push_candidate_if_valid(out, v, min_midi, max_midi, false)
      }
    }
    UpperStructure => {
      // 3rd + 7th shell in lower voices, bright upper-structure tensions (9, #11, 13) on top
      let forms : Array[Array[Int32]] = [
        [t3, t7, t9, t13],
        [t7, t3, t9, t13],
        [t3, t7, t11_sharp, t13],
        [t7, t3, t9, t11_sharp],
        [r, t7, t3, t9],
      ]
      for pcs in forms {
        let st = stack_pcs_ascending(pcs)
        emit_octave_placements(out, st, min_midi, max_midi, false)
      }
    }
  }
  // Safe fallback if idiom constraints were too tight for a narrow range
  if out.length() == 0 {
    let cfg = VoiceLeadConfig::default(min_midi~, max_midi~, voices=4)
    return generate_candidate_voicings(chord, cfg)
  }
  // Keep deterministic bounded top candidates (<= 24) for blazing fast O(L * K^3) circular DP
  out.sort_by(cmp_i32_arr)
  if out.length() > 24 {
    let trimmed : Array[Array[Int32]] = []
    let stride = out.length() / 24
    let step = if stride < 1 { 1 } else { stride }
    let mut i = 0
    while i < out.length() && trimmed.length() < 24 {
      trimmed.push(out[i])
      i = i + step
    }
    trimmed
  } else {
    out
  }
}

///|
fn count_parallel_perfects(prev : Array[Int32], next : Array[Int32]) -> Int32 {
  let n = if prev.length() < next.length() {
    prev.length()
  } else {
    next.length()
  }
  let mut count : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      let iv_p = mod_pos(prev[j] - prev[i], 12)
      let iv_n = mod_pos(next[j] - next[i], 12)
      if (iv_p == 0 && iv_n == 0) || (iv_p == 7 && iv_n == 7) {
        let di = next[i] - prev[i]
        let dj = next[j] - prev[j]
        if (di > 0 && dj > 0) || (di < 0 && dj < 0) {
          count = count + 1
        }
      }
    }
  }
  count
}

///|
fn max_voice_step(prev : Array[Int32], next : Array[Int32]) -> Int32 {
  let n = if prev.length() < next.length() {
    prev.length()
  } else {
    next.length()
  }
  let mut best : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    let d = i32_abs(next[i] - prev[i])
    if d > best {
      best = d
    }
  }
  best
}

///|
fn tendency_score_delta(
  prev_span : HarmonicSpan,
  next_span : HarmonicSpan,
  prev : Array[Int32],
  next : Array[Int32],
) -> (Int32, Int32, Int32) {
  // Returns (cost_delta, resolutions, violations)
  let n = if prev.length() < next.length() {
    prev.length()
  } else {
    next.length()
  }
  let mut cost : Int32 = 0
  let mut res : Int32 = 0
  let mut viol : Int32 = 0
  let lt_pc = mod_pos(prev_span.key_pc + 11, 12)
  let sec_lt_pc = if prev_span.is_secondary_dom || prev_span.func == Tonicize {
    mod_pos(prev_span.root_pc + 4, 12)
  } else {
    lt_pc
  }
  let seventh_pc = chord_seventh_pc(prev_span.chord)
  let next_has_tonic = next_span.pitch_classes.contains(prev_span.key_pc)
  for i = 0; i < n; i = i + 1 {
    let pc = mod_pos(prev[i], 12)
    let diff = next[i] - prev[i]
    // Leading-tone resolution 7 -> 1 (half-step up)
    if (pc == lt_pc || pc == sec_lt_pc) &&
      (prev_span.func == Dominant || prev_span.func == Tonicize) &&
      next_has_tonic {
      if diff == 1 {
        cost = cost - 14
        res = res + 1
      } else if diff == 0 {
        cost = cost + 2
      } else {
        cost = cost + 22
        viol = viol + 1
      }
    }
    // Chordal 7th downward stepwise resolution (-1 or -2 semitones)
    match seventh_pc {
      Some(s7) =>
        if pc == s7 {
          if diff == -1 || diff == -2 {
            cost = cost - 12
            res = res + 1
          } else if diff == 0 {
            cost = cost - 2
          } else if diff > 2 {
            cost = cost + 18
            viol = viol + 1
          }
        }
      None => ()
    }
  }
  (cost, res, viol)
}

///|
fn low_interval_cost(v : Array[Int32]) -> Int32 {
  let mut pen : Int32 = 0
  for i = 0; i + 1 < v.length(); i = i + 1 {
    if v[i] < 52 && v[i + 1] - v[i] < 5 {
      pen = pen + 24
    } else if v[i] < 45 && v[i + 1] - v[i] < 7 {
      pen = pen + 14
    }
  }
  pen
}

///|
/// Contrapuntal transition cost combining Tymoczko L1, soprano arc tracking, max-leap guard,
/// parallel/hidden perfect 5th/8ve prohibition, tendency-tone resolution, and low-interval limits.
pub fn contrapuntal_vl_cost(
  prev_span : HarmonicSpan,
  next_span : HarmonicSpan,
  prev : Array[Int32],
  next : Array[Int32],
  target_soprano : Int32,
  max_voice_leap : Int32,
) -> Int32 {
  let n = if prev.length() < next.length() {
    prev.length()
  } else {
    next.length()
  }
  let mut cost : Int32 = 0
  // 1. Tymoczko L1 voice motion + strict max-voice-leap penalty
  for i = 0; i < n; i = i + 1 {
    let d = i32_abs(next[i] - prev[i])
    cost = cost + d * 2
    if d > max_voice_leap {
      cost = cost + 600 + (d - max_voice_leap) * 50
    }
  }
  // 2. Soprano melodic contour arc tracking (breaks fixed-point loop limit cycle!)
  if n > 0 {
    let sop_err = i32_abs(next[n - 1] - target_soprano)
    cost = cost + sop_err * 4
  }
  // 3. Zero-tolerance parallel perfect fifths and octaves
  let par = count_parallel_perfects(prev, next)
  if par > 0 {
    cost = cost + par * 500
  }
  // 4. Hidden (direct) perfect 5th/8ve in outer voices on soprano leap
  if n >= 2 {
    let d_bass = next[0] - prev[0]
    let d_top = next[n - 1] - prev[n - 1]
    let outer_iv = mod_pos(next[n - 1] - next[0], 12)
    if (outer_iv == 0 || outer_iv == 7) &&
      ((d_bass > 0 && d_top > 2) || (d_bass < 0 && d_top < -2)) {
      cost = cost + 40
    }
  }
  // 5. Tendency-tone resolution (leading tone 7->1, chordal 7th down by step)
  let (tend_cost, _, _) = tendency_score_delta(prev_span, next_span, prev, next)
  cost = cost + tend_cost
  // 6. Low-interval limit compliance
  cost = cost + low_interval_cost(next)
  cost
}

///|
fn target_soprano_at(soprano_arc : Array[Int32], t : Int32) -> Int32 {
  if soprano_arc.length() == 0 {
    return 72
  }
  if t < soprano_arc.length() {
    soprano_arc[t]
  } else {
    soprano_arc[soprano_arc.length() - 1]
  }
}

///|
/// Exact O(|x| * K^3) circular boundary Viterbi DP for a repeating Let block.
/// Fixes every start candidate k0 in 0..<K and jointly minimizes internal voice leading
/// plus the circular wrap-around seam transition v_{L-1} -> v_{k0}, solving Kulitta's greedyLet bug.
pub fn solve_circular_let_block(
  block_spans : Array[HarmonicSpan],
  soprano_arc : Array[Int32],
  idiom~ : VoicingIdiom = SatbChorale,
  max_voice_leap~ : Int32 = 7,
  min_midi~ : Int32 = 40,
  max_midi~ : Int32 = 84,
) -> Array[Array[Int32]] {
  let l_len = block_spans.length()
  if l_len == 0 {
    return []
  }
  let cands : Array[Array[Array[Int32]]] = []
  for sp in block_spans {
    cands.push(idiom_candidate_voicings(sp, idiom, min_midi~, max_midi~))
  }
  if l_len == 1 {
    let target0 = target_soprano_at(soprano_arc, 0)
    let mut best_k = 0
    let mut best_c = 1000000000
    for k = 0; k < cands[0].length(); k = k + 1 {
      let c = i32_abs(cands[0][k][3] - target0) * 4 +
        low_interval_cost(cands[0][k])
      if c < best_c {
        best_c = c
        best_k = k
      }
    }
    return [cands[0][best_k]]
  }
  let inf : Int32 = 1000000000
  let k0_len = cands[0].length()
  let mut global_best_cost = inf
  let mut global_best_path : Array[Int32] = []
  // Outer loop over start state k0 (gives exact O(L * K^3) circular seam optimality!)
  for k0 = 0; k0 < k0_len; k0 = k0 + 1 {
    let dp_cost : Array[FixedArray[Int32]] = []
    let dp_prev : Array[FixedArray[Int32]] = []
    let c0 = FixedArray::make(k0_len, inf)
    c0[k0] = i32_abs(cands[0][k0][3] - target_soprano_at(soprano_arc, 0)) * 4 +
      low_interval_cost(cands[0][k0])
    dp_cost.push(c0)
    dp_prev.push(FixedArray::make(k0_len, -1))
    for t = 1; t < l_len; t = t + 1 {
      let kt = cands[t].length()
      let kp = cands[t - 1].length()
      let ct = FixedArray::make(kt, inf)
      let pt = FixedArray::make(kt, 0)
      let sop_t = target_soprano_at(soprano_arc, t)
      for j = 0; j < kt; j = j + 1 {
        let mut best_c = inf
        let mut best_i : Int32 = 0
        for i = 0; i < kp; i = i + 1 {
          if dp_cost[t - 1][i] >= inf {
            continue
          }
          let tr = contrapuntal_vl_cost(
            block_spans[t - 1],
            block_spans[t],
            cands[t - 1][i],
            cands[t][j],
            sop_t,
            max_voice_leap,
          )
          let tot = dp_cost[t - 1][i] + tr
          if tot < best_c {
            best_c = tot
            best_i = i
          }
        }
        ct[j] = best_c
        pt[j] = best_i
      }
      dp_cost.push(ct)
      dp_prev.push(pt)
    }
    // Close the circular seam v_{L-1} -> v_{k0}
    let last_t = l_len - 1
    let k_last_len = cands[last_t].length()
    for kl = 0; kl < k_last_len; kl = kl + 1 {
      if dp_cost[last_t][kl] >= inf {
        continue
      }
      let seam = contrapuntal_vl_cost(
        block_spans[last_t],
        block_spans[0],
        cands[last_t][kl],
        cands[0][k0],
        target_soprano_at(soprano_arc, 0),
        max_voice_leap,
      )
      let closed_total = dp_cost[last_t][kl] + seam
      if closed_total < global_best_cost {
        global_best_cost = closed_total
        let chosen = FixedArray::make(l_len, 0)
        chosen[last_t] = kl
        for t = last_t; t > 0; t = t - 1 {
          chosen[t - 1] = dp_prev[t][chosen[t]]
        }
        let path_arr : Array[Int32] = []
        for t = 0; t < l_len; t = t + 1 {
          path_arr.push(chosen[t])
        }
        global_best_path = path_arr
      }
    }
  }
  let out : Array[Array[Int32]] = []
  for t = 0; t < l_len; t = t + 1 {
    let idx = if t < global_best_path.length() {
      global_best_path[t]
    } else {
      0
    }
    out.push(cands[t][idx])
  }
  out
}

///|
fn soprano_arc_is_flat_on_block(
  soprano_arc : Array[Int32],
  start1 : Int32,
  start2 : Int32,
  block_len : Int32,
) -> Bool {
  for k = 0; k < block_len; k = k + 1 {
    if i32_abs(
        target_soprano_at(soprano_arc, start1 + k) -
        target_soprano_at(soprano_arc, start2 + k),
      ) >
      1 {
      return false
    }
  }
  true
}

///|
/// Seam-aware progression voice-leading solver combining OPTIC idiom candidate spaces,
/// O(T * K^2) contrapuntal Viterbi DP with rising soprano_arc tracking, and O(|x| * K^3)
/// circular boundary DP for repeating Let-bound blocks.
pub fn voice_spans_with_lets(
  spans : Array[HarmonicSpan],
  soprano_arc : Array[Int32],
  idiom~ : VoicingIdiom = SatbChorale,
  max_voice_leap~ : Int32 = 7,
  min_midi~ : Int32 = 40,
  max_midi~ : Int32 = 84,
) -> Array[Array[Int32]] {
  let t_len = spans.length()
  if t_len == 0 {
    return []
  }
  // Detect pure repeating Let block with flat soprano arc -> exact circular O(|x|*K^3) DP
  let first_let = spans[0].let_group
  if first_let is Some(gid) {
    // Check if the entire sequence is an exact tiled repetition of one Let block
    let mut first_end : Int32 = 0
    while first_end + 1 < t_len && spans[first_end + 1].let_group == Some(gid) {
      first_end = first_end + 1
    }
    let blen = first_end + 1
    if blen < t_len &&
      t_len % blen == 0 &&
      soprano_arc_is_flat_on_block(soprano_arc, 0, blen, blen) {
      let mut all_same = true
      for i = blen; i < t_len; i = i + 1 {
        if spans[i].let_group != Some(gid) ||
          spans[i].symbol != spans[i % blen].symbol {
          all_same = false
          break
        }
      }
      if all_same {
        let block_spans : Array[HarmonicSpan] = []
        let block_arc : Array[Int32] = []
        for k = 0; k < blen; k = k + 1 {
          block_spans.push(spans[k])
          block_arc.push(target_soprano_at(soprano_arc, k))
        }
        let solved = solve_circular_let_block(
          block_spans,
          block_arc,
          idiom~,
          max_voice_leap~,
          min_midi~,
          max_midi~,
        )
        let tiled : Array[Array[Int32]] = []
        for i = 0; i < t_len; i = i + 1 {
          tiled.push(solved[i % blen])
        }
        return tiled
      }
    }
  }
  // General progression with rising soprano_arc + Let seams:
  // 1) Precompute OPTIC idiom candidates per span
  let cands : Array[Array[Array[Int32]]] = []
  for sp in spans {
    cands.push(idiom_candidate_voicings(sp, idiom, min_midi~, max_midi~))
  }
  // 2) Precompute circular seam readiness bonus for Let-block entry spans via O(K^2) boundary lookahead
  let seam_bonus : Array[FixedArray[Int32]] = []
  for t = 0; t < t_len; t = t + 1 {
    seam_bonus.push(FixedArray::make(cands[t].length(), 0))
  }
  for t = 1; t < t_len; t = t + 1 {
    if spans[t].let_group is Some(_) &&
      (
        spans[t - 1].let_group != spans[t].let_group ||
        (t >= 2 && spans[t].symbol == spans[0].symbol)
      ) {
      // Reward candidates at Let-entry seams that minimize worst-case leap from previous chord
      for j = 0; j < cands[t].length(); j = j + 1 {
        let mut best_in = 1000000
        for i = 0; i < cands[t - 1].length(); i = i + 1 {
          let ml = max_voice_step(cands[t - 1][i], cands[t][j])
          if ml < best_in {
            best_in = ml
          }
        }
        if best_in > max_voice_leap {
          seam_bonus[t][j] = 400
        }
      }
    }
  }
  // 3) Global O(T * K^2) Viterbi DP tracking soprano_arc + contrapuntal + Let-seam constraints
  let inf : Int32 = 1000000000
  let dp_cost : Array[FixedArray[Int32]] = []
  let dp_prev : Array[FixedArray[Int32]] = []
  let k0 = cands[0].length()
  let sop0 = target_soprano_at(soprano_arc, 0)
  let c0 = FixedArray::makei(k0, i => {
    i32_abs(cands[0][i][3] - sop0) * 4 +
    low_interval_cost(cands[0][i]) +
    (if mod_pos(cands[0][i][0], 12) == spans[0].root_pc { 0 } else { 4 })
  })
  dp_cost.push(c0)
  dp_prev.push(FixedArray::make(k0, -1))
  for t = 1; t < t_len; t = t + 1 {
    let kt = cands[t].length()
    let kp = cands[t - 1].length()
    let ct = FixedArray::make(kt, inf)
    let pt = FixedArray::make(kt, 0)
    let sop_t = target_soprano_at(soprano_arc, t)
    for j = 0; j < kt; j = j + 1 {
      let mut best_c = inf
      let mut best_i : Int32 = 0
      for i = 0; i < kp; i = i + 1 {
        let tr = contrapuntal_vl_cost(
          spans[t - 1],
          spans[t],
          cands[t - 1][i],
          cands[t][j],
          sop_t,
          max_voice_leap,
        )
        let tot = dp_cost[t - 1][i] + tr + seam_bonus[t][j]
        if tot < best_c {
          best_c = tot
          best_i = i
        }
      }
      ct[j] = best_c
      pt[j] = best_i
    }
    dp_cost.push(ct)
    dp_prev.push(pt)
  }
  let last_t = t_len - 1
  let mut best_last : Int32 = 0
  let mut best_last_cost = dp_cost[last_t][0]
  for j = 1; j < dp_cost[last_t].length(); j = j + 1 {
    if dp_cost[last_t][j] < best_last_cost {
      best_last_cost = dp_cost[last_t][j]
      best_last = j
    }
  }
  let chosen = FixedArray::make(t_len, 0)
  chosen[last_t] = best_last
  for t = last_t; t > 0; t = t - 1 {
    chosen[t - 1] = dp_prev[t][chosen[t]]
  }
  let result : Array[Array[Int32]] = []
  for t = 0; t < t_len; t = t + 1 {
    result.push(cands[t][chosen[t]])
  }
  result
}

///|
/// Naive greedy per-block / static-center baseline (reproducing Kulitta greedyLet + v1 limit-cycle
/// defects) for BB2-005 negative-control comparison against circular seam-aware Viterbi.
pub fn voice_spans_greedy_baseline(
  spans : Array[HarmonicSpan],
  idiom~ : VoicingIdiom = SatbChorale,
  min_midi~ : Int32 = 40,
  max_midi~ : Int32 = 84,
) -> Array[Array[Int32]] {
  let out : Array[Array[Int32]] = []
  let fixed_center : Int32 = (min_midi + max_midi) / 2
  for i = 0; i < spans.length(); i = i + 1 {
    let sp = spans[i]
    let cands = idiom_candidate_voicings(sp, idiom, min_midi~, max_midi~)
    if i == 0 ||
      (sp.let_group is Some(_) && i > 0 && sp.symbol == spans[0].symbol) {
      // Static center pick ignoring repeat seam & rising soprano arc (causes seam jumps or periodic orbit!)
      let mut best_k = 0
      let mut best_c = 1000000000
      for k = 0; k < cands.length(); k = k + 1 {
        let v = cands[k]
        let mean = (v[0] + v[1] + v[2] + v[3]) / 4
        let c = i32_abs(mean - fixed_center)
        if c < best_c {
          best_c = c
          best_k = k
        }
      }
      out.push(cands[best_k])
    } else {
      // Greedy nearest-neighbor without parallel-5th guard or seam lookahead
      let prev = out[i - 1]
      let mut best_k = 0
      let mut best_c = 1000000000
      for k = 0; k < cands.length(); k = k + 1 {
        let v = cands[k]
        let mut l1 : Int32 = 0
        for voice = 0; voice < 4; voice = voice + 1 {
          l1 = l1 + i32_abs(v[voice] - prev[voice])
        }
        if l1 < best_c {
          best_c = l1
          best_k = k
        }
      }
      out.push(cands[best_k])
    }
  }
  out
}

///|
/// Audits voiced HarmonicSpans for BB2-005 acceptance: seam continuity, zero parallel P5/P8,
/// zero voice crossings, tendency-tone resolutions, non-periodic orbit, and soprano arc MAE.
pub fn audit_voice_leading(
  spans : Array[HarmonicSpan],
  voicings : Array[Array[Int32]],
  soprano_arc : Array[Int32],
  max_voice_leap~ : Int32 = 7,
) -> SeamVoiceAudit {
  let n = if spans.length() < voicings.length() {
    spans.length()
  } else {
    voicings.length()
  }
  let mut max_seam : Int32 = 0
  let mut par_cnt : Int32 = 0
  let mut cross_cnt : Int32 = 0
  let mut tend_res : Int32 = 0
  let mut tend_viol : Int32 = 0
  let mut sop_err_sum = 0.0
  for t = 0; t < n; t = t + 1 {
    let v = voicings[t]
    for i = 1; i < v.length(); i = i + 1 {
      if v[i] <= v[i - 1] {
        cross_cnt = cross_cnt + 1
      }
    }
    if v.length() > 0 {
      let target = target_soprano_at(soprano_arc, t)
      sop_err_sum = sop_err_sum +
        i32_abs(v[v.length() - 1] - target).to_double()
    }
    if t > 0 {
      let step = max_voice_step(voicings[t - 1], v)
      if step > max_seam {
        max_seam = step
      }
      par_cnt = par_cnt + count_parallel_perfects(voicings[t - 1], v)
      let (_, r, vl) = tendency_score_delta(
        spans[t - 1],
        spans[t],
        voicings[t - 1],
        v,
      )
      tend_res = tend_res + r
      tend_viol = tend_viol + vl
    }
  }
  // Check periodic identical 4-chord MIDI orbit
  let is_periodic_orbit = if n >= 8 {
    let mut same = true
    for t = 4; t < n; t = t + 1 {
      if cmp_i32_arr(voicings[t], voicings[t % 4]) != 0 {
        same = false
        break
      }
    }
    same
  } else {
    false
  }
  let mae = if n > 0 { sop_err_sum / n.to_double() } else { 0.0 }
  let passed = max_seam <= max_voice_leap && par_cnt == 0 && cross_cnt == 0
  {
    passed,
    verdict: if passed {
      "passed"
    } else {
      "failed"
    },
    max_seam_leap: max_seam,
    parallel_perfect_count: par_cnt,
    crossing_count: cross_cnt,
    tendency_resolutions: tend_res,
    tendency_violations: tend_viol,
    is_periodic_orbit,
    soprano_arc_mae: mae,
  }
}
