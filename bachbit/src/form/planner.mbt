///|
pub const GOLDEN_RATIO : Double = 0.6180339887498949

///|
pub const WUNDT_OPTIMUM : Double = 0.3819660112501051

///|
#derive(Debug, Eq)
pub(all) enum FormTemplate {
  Sonata
  Rondo(Int)
  ThemeVariations(Int)
  Passacaglia(Int)
  ThroughComposed(Int)
}

///|
#derive(Debug, Eq)
pub(all) enum CadenceKind {
  None
  HalfCadence
  ImperfectAuth
  PerfectAuth
  Deceptive
  Plagal
}

///|
#derive(Debug, Eq)
pub(all) suberror FormError {
  InvalidTotalBars(bars~ : Int)
  InvalidBaseBpm(bpm~ : Double)
  ClimaxOutOfGoldenBand(ratio~ : Double)
  MissingPreClimaxBreath(beats~ : Double)
  OutroTooLoud(outro_lufs~ : Double, climax_lufs~ : Double)
  NoveltyOutOfWundtBand(index~ : Int, novelty~ : Double)
  MissingClimaxSection
}

///|
#derive(Debug, Eq)
pub(all) struct ProlongNode {
  section_id : String
  start_bar : Int
  bars : Int
  key_offset_semis : Int
  mode_shift : Int
  target_tension : Double
  target_novelty : Double
  target_lufs : Double
  cadence : CadenceKind
  pre_arrival_breath_beats : Double
  rubato_end_ratio : Double
  is_climax : Bool
  children : Array[ProlongNode]
}

///|
#derive(Debug, Eq)
pub(all) struct NarrativePlan {
  template : FormTemplate
  total_bars : Int
  base_bpm : Double
  nodes : Array[ProlongNode]
  section_arcs : Array[@score.SectionArc]
  tempo_map : @score.TempoMap
  macro_curves : Array[@score.AutoCurve]
  climax_bar : Int
  climax_pos_ratio : Double
  wundt_novelty_trace : Array[Double]
}

///|
#derive(Debug, Eq)
pub(all) struct NarrativeFormPlanner {}

///|
pub fn NarrativeFormPlanner::new() -> NarrativeFormPlanner {
  NarrativeFormPlanner::{}
}

///|
fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn clamp_int(x : Int, lo : Int, hi : Int) -> Int {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn spiral_key_tension(key_offset_semis : Int, mode_shift : Int) -> Double {
  let root_pc = @harmony.mod_pos(key_offset_semis, 12)
  let third = if mode_shift == 0 {
    @harmony.mod_pos(root_pc + 4, 12)
  } else {
    @harmony.mod_pos(root_pc + 3, 12)
  }
  let fifth = @harmony.mod_pos(root_pc + 7, 12)
  let key_center = @harmony.spiral_key_major(0)
  let ts = @harmony.score_spiral_tension(
    [root_pc, third, fifth],
    None,
    key_center,
  )
  clamp_double(ts.tensile_strain / 3.0, 0.0, 1.0)
}

///|
fn make_node(
  section_id : String,
  start_bar : Int,
  bars : Int,
  key_offset_semis : Int,
  mode_shift : Int,
  base_tension : Double,
  target_novelty : Double,
  target_lufs : Double,
  cadence : CadenceKind,
  pre_arrival_breath_beats : Double,
  rubato_end_ratio : Double,
  is_climax : Bool,
) -> ProlongNode {
  let key_t = spiral_key_tension(key_offset_semis, mode_shift)
  let blended_tension = if is_climax {
    clamp_double(base_tension, 0.90, 0.98)
  } else {
    clamp_double(base_tension * 0.85 + key_t * 0.15, 0.12, 0.88)
  }
  {
    section_id,
    start_bar,
    bars,
    key_offset_semis,
    mode_shift,
    target_tension: blended_tension,
    target_novelty: clamp_double(target_novelty, 0.27, 0.48),
    target_lufs,
    cadence,
    pre_arrival_breath_beats,
    rubato_end_ratio,
    is_climax,
    children: [],
  }
}

///|
fn compute_golden_climax_bar(total_bars : Int) -> Int {
  let raw = (total_bars.to_double() * GOLDEN_RATIO).round().to_int()
  let min_bar = (total_bars.to_double() * 0.56).ceil().to_int()
  let max_bar = (total_bars.to_double() * 0.70).floor().to_int()
  let safe_max = if max_bar < min_bar { min_bar } else { max_bar }
  clamp_int(raw, min_bar, safe_max)
}

///|
fn build_sonata_nodes(total_bars : Int, climax_bar : Int) -> Array[ProlongNode] {
  let b1 = clamp_int((total_bars.to_double() * 0.18).round().to_int(), 2, climax_bar - 4)
  let b2 = clamp_int((total_bars.to_double() * 0.38).round().to_int(), b1 + 2, climax_bar - 2)
  let b4 = clamp_int(
    (total_bars.to_double() * 0.84).round().to_int(),
    climax_bar + 2,
    total_bars - 2,
  )
  let dev_bars = climax_bar - b2
  let dev_half = if dev_bars >= 4 { dev_bars / 2 } else { dev_bars }
  let dev_children : Array[ProlongNode] = if dev_bars >= 4 {
    [
      make_node(
        "dev_fragmentation",
        b2,
        dev_half,
        9,
        1,
        0.74,
        0.44,
        -12.5,
        HalfCadence,
        0.0,
        1.0,
        false,
      ),
      make_node(
        "dev_retransition",
        b2 + dev_half,
        dev_bars - dev_half,
        7,
        0,
        0.84,
        0.47,
        -11.8,
        Deceptive,
        0.0,
        0.97,
        false,
      ),
    ]
  } else {
    []
  }
  let dev_node : ProlongNode = {
    ..make_node(
      "development",
      b2,
      dev_bars,
      9,
      1,
      0.80,
      0.46,
      -12.0,
      Deceptive,
      0.0,
      0.97,
      false,
    ),
    children: dev_children,
  }
  [
    make_node(
      "exposition_primary",
      0,
      b1,
      0,
      0,
      0.38,
      0.33,
      -15.0,
      HalfCadence,
      0.0,
      1.0,
      false,
    ),
    make_node(
      "exposition_secondary",
      b1,
      b2 - b1,
      7,
      0,
      0.56,
      0.40,
      -13.5,
      PerfectAuth,
      0.0,
      0.99,
      false,
    ),
    dev_node,
    make_node(
      "recapitulation_climax",
      climax_bar,
      b4 - climax_bar,
      0,
      0,
      0.95,
      0.36,
      -10.0,
      PerfectAuth,
      1.0,
      0.98,
      true,
    ),
    make_node(
      "coda",
      b4,
      total_bars - b4,
      0,
      0,
      0.24,
      0.30,
      -15.5,
      Plagal,
      0.5,
      0.84,
      false,
    ),
  ]
}

///|
fn build_rondo_nodes(
  episodes : Int,
  total_bars : Int,
  climax_bar : Int,
) -> Array[ProlongNode] {
  let eps = clamp_int(episodes, 2, 4)
  // Partition [0, climax_bar) into alternating A, B, A, (C...) and [climax_bar, total_bars) into climax + final refrain/coda
  let pre_slots = eps * 2 - 1 // e.g., eps=2 => 3 pre-climax slots (A1, B, A2) before C_climax + A_coda
  let out : Array[ProlongNode] = []
  let mut cursor = 0
  let ep_keys = [7, 9, 5, 3]
  for i in 0..<pre_slots {
    let remaining_slots = pre_slots - i
    let remaining_bars = climax_bar - cursor
    let len = if remaining_slots == 1 {
      remaining_bars
    } else {
      let raw = remaining_bars / remaining_slots
      if raw < 2 { 2 } else { raw }
    }
    let is_refrain = i % 2 == 0
    if is_refrain {
      out.push(
        make_node(
          "refrain_a_\{i / 2 + 1}",
          cursor,
          len,
          0,
          0,
          0.38 + i.to_double() * 0.06,
          0.31,
          -14.5 + i.to_double() * 0.4,
          if i == 0 { HalfCadence } else { ImperfectAuth },
          0.0,
          1.0,
          false,
        ),
      )
    } else {
      let ep_idx = i / 2
      let key = ep_keys[ep_idx % ep_keys.length()]
      out.push(
        make_node(
          "episode_\{ep_idx + 1}",
          cursor,
          len,
          key,
          ep_idx % 2,
          0.62 + ep_idx.to_double() * 0.08,
          0.44,
          -12.5,
          Deceptive,
          0.0,
          0.98,
          false,
        ),
      )
    }
    cursor = cursor + len
  }
  let post_total = total_bars - climax_bar
  let climax_len = clamp_int((post_total * 55) / 100, 2, post_total - 2)
  out.push(
    make_node(
      "rondo_climax_episode",
      climax_bar,
      climax_len,
      9,
      1,
      0.94,
      0.43,
      -10.2,
      PerfectAuth,
      1.0,
      0.97,
      true,
    ),
  )
  out.push(
    make_node(
      "refrain_finale_coda",
      climax_bar + climax_len,
      total_bars - (climax_bar + climax_len),
      0,
      0,
      0.26,
      0.30,
      -15.2,
      Plagal,
      0.5,
      0.85,
      false,
    ),
  )
  out
}

///|
fn build_variation_or_passacaglia_nodes(
  prefix : String,
  count : Int,
  total_bars : Int,
  climax_bar : Int,
  is_passacaglia : Bool,
) -> Array[ProlongNode] {
  let n_sec = clamp_int(count, 4, 12)
  // Place climax at the section starting at climax_bar, with >= 2 sections before and >= 1 outro after
  let pre_count = clamp_int((n_sec * 62) / 100, 2, n_sec - 2)
  let post_count = n_sec - pre_count // includes climax + trailing denouement/coda
  let out : Array[ProlongNode] = []
  let mut cursor = 0
  for i in 0..<pre_count {
    let rem_s = pre_count - i
    let rem_b = climax_bar - cursor
    let len = if rem_s == 1 {
      rem_b
    } else {
      let raw = rem_b / rem_s
      if raw < 2 { 2 } else { raw }
    }
    let progress = i.to_double() / pre_count.to_double()
    let mode_s = if !is_passacaglia && i == pre_count - 1 { 1 } else { 0 }
    let key_s = if is_passacaglia { 0 } else if i % 2 == 1 { 5 } else { 0 }
    out.push(
      make_node(
        if i == 0 { "\{prefix}_theme" } else { "\{prefix}_\{i}" },
        cursor,
        len,
        key_s,
        mode_s,
        0.32 + progress * 0.48,
        0.33 + progress * 0.12,
        -15.5 + progress * 3.5,
        if i % 2 == 0 { HalfCadence } else { ImperfectAuth },
        0.0,
        1.0,
        false,
      ),
    )
    cursor = cursor + len
  }
  cursor = climax_bar
  for j in 0..<post_count {
    let rem_s = post_count - j
    let rem_b = total_bars - cursor
    let len = if rem_s == 1 {
      rem_b
    } else {
      let raw = rem_b / rem_s
      if raw < 2 { 2 } else { raw }
    }
    if j == 0 {
      out.push(
        make_node(
          "\{prefix}_climax",
          cursor,
          len,
          0,
          0,
          0.95,
          0.42,
          -10.2,
          PerfectAuth,
          1.0,
          0.97,
          true,
        ),
      )
    } else if j == post_count - 1 {
      out.push(
        make_node(
          "\{prefix}_coda",
          cursor,
          len,
          0,
          0,
          0.22,
          0.29,
          -15.8,
          Plagal,
          0.5,
          0.83,
          false,
        ),
      )
    } else {
      out.push(
        make_node(
          "\{prefix}_denouement_\{j}",
          cursor,
          len,
          0,
          0,
          0.52,
          0.35,
          -13.2,
          ImperfectAuth,
          0.0,
          0.95,
          false,
        ),
      )
    }
    cursor = cursor + len
  }
  out
}

///|
fn build_through_composed_nodes(
  total_bars : Int,
  climax_bar : Int,
) -> Array[ProlongNode] {
  let b1 = clamp_int((total_bars.to_double() * 0.20).round().to_int(), 2, climax_bar - 4)
  let b2 = clamp_int((total_bars.to_double() * 0.42).round().to_int(), b1 + 2, climax_bar - 2)
  let b4 = clamp_int(
    (total_bars.to_double() * 0.82).round().to_int(),
    climax_bar + 2,
    total_bars - 2,
  )
  [
    make_node("genesis", 0, b1, 0, 0, 0.28, 0.34, -16.0, HalfCadence, 0.0, 1.0, false),
    make_node("ascent", b1, b2 - b1, 5, 0, 0.54, 0.40, -13.8, ImperfectAuth, 0.0, 1.0, false),
    make_node(
      "turbulence",
      b2,
      climax_bar - b2,
      8,
      1,
      0.82,
      0.46,
      -11.8,
      Deceptive,
      0.0,
      0.97,
      false,
    ),
    make_node(
      "apotheosis",
      climax_bar,
      b4 - climax_bar,
      0,
      0,
      0.96,
      0.40,
      -10.0,
      PerfectAuth,
      1.5,
      0.98,
      true,
    ),
    make_node(
      "denouement",
      b4,
      total_bars - b4,
      0,
      0,
      0.20,
      0.30,
      -16.0,
      Plagal,
      0.5,
      0.82,
      false,
    ),
  ]
}

///|
fn build_section_arcs(nodes : Array[ProlongNode]) -> Array[@score.SectionArc] {
  let arcs : Array[@score.SectionArc] = []
  for i in 0..<nodes.length() {
    let nd = nodes[i]
    let w_start = clamp_double(0.70 + nd.target_tension * 0.45, 0.60, 1.25)
    let w_end = if nd.is_climax {
      1.32
    } else if i == nodes.length() - 1 {
      0.72
    } else {
      clamp_double(w_start + 0.10, 0.65, 1.25)
    }
    arcs.push({
      name: nd.section_id,
      start_bar: nd.start_bar,
      end_bar: nd.start_bar + nd.bars,
      target_lufs: nd.target_lufs,
      target_tension: nd.target_tension,
      target_novelty: nd.target_novelty,
      width_start: w_start,
      width_end: w_end,
      pre_breath_beats: nd.pre_arrival_breath_beats,
      is_climax: nd.is_climax,
    })
  }
  arcs
}

///|
fn build_narrative_tempo_map(
  nodes : Array[ProlongNode],
  base_bpm : Double,
) -> @score.TempoMap {
  let segs : Array[@score.TempoSegment] = []
  let mut cur_bpm = base_bpm
  for i in 0..<nodes.length() {
    let nd = nodes[i]
    let start_b = (nd.start_bar * 4).to_double()
    let end_b = ((nd.start_bar + nd.bars) * 4).to_double()
    let is_last = i == nodes.length() - 1
    if is_last {
      let rit_beats = if end_b - start_b >= 16.0 { 12.0 } else { (end_b - start_b) * 0.5 }
      let rit_start = end_b - rit_beats
      if rit_start > start_b {
        segs.push({
          start_beat: start_b,
          end_beat: rit_start,
          start_bpm: cur_bpm,
          end_bpm: base_bpm,
          kind: @score.Smooth,
        })
      }
      let end_bpm = clamp_double(base_bpm * nd.rubato_end_ratio, 30.0, 240.0)
      segs.push({
        start_beat: rit_start,
        end_beat: end_b,
        start_bpm: base_bpm,
        end_bpm,
        kind: @score.Exp,
      })
      cur_bpm = end_bpm
    } else if nd.is_climax {
      let peak_bpm = clamp_double(base_bpm * 1.03, 30.0, 240.0)
      segs.push({
        start_beat: start_b,
        end_beat: end_b,
        start_bpm: cur_bpm,
        end_bpm: peak_bpm,
        kind: @score.Smooth,
      })
      cur_bpm = peak_bpm
    } else {
      let target_bpm = clamp_double(
        base_bpm * (0.985 + nd.target_tension * 0.03) * nd.rubato_end_ratio,
        30.0,
        240.0,
      )
      segs.push({
        start_beat: start_b,
        end_beat: end_b,
        start_bpm: cur_bpm,
        end_bpm: target_bpm,
        kind: @score.Linear,
      })
      cur_bpm = target_bpm
    }
  }
  { segments: segs, default_bpm: base_bpm }
}

///|
fn build_macro_curves(
  nodes : Array[ProlongNode],
  total_bars : Int,
) -> Array[@score.AutoCurve] {
  let tension_pts : Array[(Double, Double, @score.CurveKind)] = []
  let cutoff_pts : Array[(Double, Double, @score.CurveKind)] = []
  let reverb_pts : Array[(Double, Double, @score.CurveKind)] = []
  for i in 0..<nodes.length() {
    let nd = nodes[i]
    let t = nd.start_bar.to_double()
    let kind : @score.CurveKind = if nd.is_climax {
      @score.Smoothstep
    } else {
      @score.Linear
    }
    tension_pts.push((t, nd.target_tension, kind))
    let lpf = 800.0 + nd.target_tension * 9200.0
    cutoff_pts.push((t, lpf, kind))
    let rev = 0.45 - nd.target_tension * 0.22
    reverb_pts.push((t, clamp_double(rev, 0.15, 0.65), kind))
  }
  if nodes.length() > 0 {
    let last = nodes[nodes.length() - 1]
    let end_t = total_bars.to_double()
    tension_pts.push((end_t, clamp_double(last.target_tension * 0.7, 0.05, 1.0), @score.Hold))
    cutoff_pts.push((end_t, 1200.0, @score.Hold))
    reverb_pts.push((end_t, 0.55, @score.Hold))
  }
  [
    @score.make_auto_curve_typed("tension", tension_pts),
    @score.make_auto_curve_typed("cutoff_hz", cutoff_pts),
    @score.make_auto_curve_typed("reverb_mix", reverb_pts),
  ]
}

///|
fn build_wundt_trace(
  nodes : Array[ProlongNode],
  total_bars : Int,
  seed : UInt64,
) -> Array[Double] {
  let rng = @time.SplitMix64::new(seed ^ 0x57554E44545F5632UL)
  let windows = if total_bars / 4 < 1 { 1 } else { total_bars / 4 }
  let trace : Array[Double] = []
  for w in 0..<windows {
    let bar = w * 4
    let mut base_n = WUNDT_OPTIMUM
    for i in 0..<nodes.length() {
      let nd = nodes[i]
      if bar >= nd.start_bar && bar < nd.start_bar + nd.bars {
        base_n = nd.target_novelty
        break
      }
    }
    let jitter = rng.next_signed() * 0.03
    let val = clamp_double(base_n + jitter, 0.26, 0.49)
    trace.push(val)
  }
  trace
}

///|
pub fn NarrativeFormPlanner::plan(
  template : FormTemplate,
  total_bars : Int,
  base_bpm : Double,
  seed : UInt64,
) -> NarrativePlan raise FormError {
  if !@score.is_finite(base_bpm) || base_bpm < 20.0 || base_bpm > 300.0 {
    raise InvalidBaseBpm(bpm=base_bpm)
  }
  let eff_bars = match template {
    ThroughComposed(tb) => if total_bars >= 16 { total_bars } else { tb }
    _ => total_bars
  }
  if eff_bars < 16 {
    raise InvalidTotalBars(bars=eff_bars)
  }
  let climax_bar = compute_golden_climax_bar(eff_bars)
  let climax_pos_ratio = climax_bar.to_double() / eff_bars.to_double()
  let nodes = match template {
    Sonata => build_sonata_nodes(eff_bars, climax_bar)
    Rondo(eps) => build_rondo_nodes(eps, eff_bars, climax_bar)
    ThemeVariations(cnt) =>
      build_variation_or_passacaglia_nodes(
        "var",
        cnt,
        eff_bars,
        climax_bar,
        false,
      )
    Passacaglia(passes) =>
      build_variation_or_passacaglia_nodes(
        "passacaglia",
        passes,
        eff_bars,
        climax_bar,
        true,
      )
    ThroughComposed(_) => build_through_composed_nodes(eff_bars, climax_bar)
  }
  let section_arcs = build_section_arcs(nodes)
  let tempo_map = build_narrative_tempo_map(nodes, base_bpm)
  let macro_curves = build_macro_curves(nodes, eff_bars)
  let wundt_novelty_trace = build_wundt_trace(nodes, eff_bars, seed)
  let plan : NarrativePlan = {
    template,
    total_bars: eff_bars,
    base_bpm,
    nodes,
    section_arcs,
    tempo_map,
    macro_curves,
    climax_bar,
    climax_pos_ratio,
    wundt_novelty_trace,
  }
  audit_narrative_plan(plan)
  plan
}

///|
/// Validates BB2-007 golden-ratio climax placement, pre-climax breath, outro dynamic drop,
/// and Berlyne Wundt novelty band `[0.25, 0.50]`.
pub fn audit_narrative_plan(plan : NarrativePlan) -> Unit raise FormError {
  if plan.total_bars < 16 {
    raise InvalidTotalBars(bars=plan.total_bars)
  }
  if plan.climax_pos_ratio < 0.55 || plan.climax_pos_ratio > 0.72 {
    raise ClimaxOutOfGoldenBand(ratio=plan.climax_pos_ratio)
  }
  let mut found_climax = false
  let mut climax_lufs = -60.0
  let mut climax_breath = 0.0
  for i in 0..<plan.nodes.length() {
    let nd = plan.nodes[i]
    if nd.is_climax {
      found_climax = true
      climax_lufs = nd.target_lufs
      climax_breath = nd.pre_arrival_breath_beats
    }
  }
  if !found_climax {
    raise MissingClimaxSection
  }
  if climax_breath < 0.5 {
    raise MissingPreClimaxBreath(beats=climax_breath)
  }
  let last = plan.nodes[plan.nodes.length() - 1]
  if last.target_lufs > climax_lufs - 3.0 {
    raise OutroTooLoud(outro_lufs=last.target_lufs, climax_lufs~)
  }
  for i in 0..<plan.wundt_novelty_trace.length() {
    let nv = plan.wundt_novelty_trace[i]
    if nv < 0.25 || nv > 0.50 {
      raise NoveltyOutOfWundtBand(index=i, novelty=nv)
    }
  }
}

///|
/// Computes 1 - Jaccard similarity between two bar pitch-class sets (0.0 = identical clone, 1.0 = disjoint).
pub fn compute_jaccard_novelty(bar_a : Array[Int], bar_b : Array[Int]) -> Double {
  let set_a : Array[Int] = []
  let set_b : Array[Int] = []
  for i in 0..<bar_a.length() {
    let v = bar_a[i]
    if !set_a.contains(v) {
      set_a.push(v)
    }
  }
  for i in 0..<bar_b.length() {
    let v = bar_b[i]
    if !set_b.contains(v) {
      set_b.push(v)
    }
  }
  if set_a.length() == 0 && set_b.length() == 0 {
    return 0.0
  }
  let mut inter = 0
  for i in 0..<set_a.length() {
    if set_b.contains(set_a[i]) {
      inter = inter + 1
    }
  }
  let union_n = set_a.length() + set_b.length() - inter
  if union_n == 0 {
    0.0
  } else {
    1.0 - inter.to_double() / union_n.to_double()
  }
}
