///|
/// Exact-@time.Rat duration-conserving parametric stochastic L-system engine
/// with Prusinkiewicz bracketed polyphonic branches and cadential depth-0 guards.

///|
#derive(Debug, Eq)
pub(all) enum LSymbol {
  NoteStep(id~ : Int, dur~ : @time.Rat, degree_delta~ : Int, vel_scale~ : Double)
  Rest(dur~ : @time.Rat)
  Branch(children~ : Array[LSymbol])
}

///|
#derive(Debug, Eq)
pub(all) enum LChildKind {
  Step(id~ : Int, degree_delta~ : Int, vel_scale~ : Double)
  Silence
  SubBranch(children~ : Array[LChildSpec])
}

///|
#derive(Debug, Eq)
pub(all) struct LChildSpec {
  kind : LChildKind
  ratio : @time.Rat
}

///|
#derive(Debug, Eq)
pub(all) struct LRule {
  lhs_id : Int
  weight : Double
  cadence_only : Bool
  children : Array[LChildSpec]
}

///|
fn validate_children_conservation(
  lhs_id : Int,
  children : Array[LChildSpec],
  require_unit_sum : Bool,
) -> Unit raise ComposeError {
  if children.length() == 0 {
    raise InvalidLSystemRule(message="L-system rule must have at least one child")
  }
  let mut seq_sum = @time.Rat::zero()
  let mut seq_count = 0
  for child in children {
    match child.kind {
      SubBranch(children=sub) =>
        validate_children_conservation(lhs_id, sub, false)
      Step(..) | Silence => {
        if child.ratio <= @time.Rat::zero() {
          raise InvalidLSystemRule(
            message="L-system child duration ratio must be strictly positive",
          )
        }
        seq_sum = seq_sum + child.ratio
        seq_count = seq_count + 1
      }
    }
  }
  if seq_count == 0 {
    raise InvalidLSystemRule(
      message="L-system rule must contain at least one sequential child",
    )
  }
  if require_unit_sum && seq_sum != @time.Rat::one() {
    raise DurationConservationFailed(
      rule_lhs=lhs_id,
      sum_str=seq_sum.to_string(),
      message="sequential child duration ratios must sum to exact 1",
    )
  }
  if !require_unit_sum && (seq_sum <= @time.Rat::zero() || seq_sum > @time.Rat::one()) {
    raise DurationConservationFailed(
      rule_lhs=lhs_id,
      sum_str=seq_sum.to_string(),
      message="branch child duration ratios must sum within (0, 1]",
    )
  }
}

///|
/// Validates that a single `LRule` has positive finite weight and strictly conserves
/// exact rational parent duration (`sum(sequential child ratios) == 1`).
pub fn validate_lrule(rule : LRule) -> Unit raise ComposeError {
  if rule.weight.is_nan() || rule.weight.is_inf() || rule.weight <= 0.0 {
    raise InvalidLSystemRule(message="L-system rule weight must be finite > 0")
  }
  validate_children_conservation(rule.lhs_id, rule.children, true)
}

///|
/// Computes the exact total sequential rational duration of an `LSymbol` array.
/// Parallel `Branch` nodes do not advance the parent timeline.
pub fn lsystem_total_duration(syms : Array[LSymbol]) -> @time.Rat {
  let mut total = @time.Rat::zero()
  for sym in syms {
    match sym {
      NoteStep(dur~, ..) => total = total + dur
      Rest(dur~) => total = total + dur
      Branch(..) => ()
    }
  }
  total
}

///|
fn instantiate_specs(
  specs : Array[LChildSpec],
  parent_dur : @time.Rat,
  parent_vel : Double,
  fuel : Ref[Int],
  max_fuel : Int,
) -> Array[LSymbol] raise ComposeError {
  let out : Array[LSymbol] = Array(capacity=specs.length())
  for spec in specs {
    if fuel.val <= 0 {
      raise FuelExhausted(limit=max_fuel)
    }
    fuel.val = fuel.val - 1
    match spec.kind {
      Step(id~, degree_delta~, vel_scale~) =>
        out.push(
          NoteStep(
            id~,
            dur=parent_dur * spec.ratio,
            degree_delta~,
            vel_scale=clamp_double(parent_vel * vel_scale, 0.15, 1.5),
          ),
        )
      Silence => out.push(Rest(dur=parent_dur * spec.ratio))
      SubBranch(children=sub) => {
        let branch_dur = if spec.ratio > @time.Rat::zero() {
          parent_dur * spec.ratio
        } else {
          parent_dur
        }
        let branch_syms = instantiate_specs(
          sub,
          branch_dur,
          parent_vel,
          fuel,
          max_fuel,
        )
        out.push(Branch(children=branch_syms))
      }
    }
  }
  out
}

///|
fn pick_rule(
  rules : Array[LRule],
  lhs_id : Int,
  prefer_cadence : Bool,
  rng : @time.SplitMix64,
) -> LRule? {
  let matching : Array[LRule] = []
  if prefer_cadence {
    for r in rules {
      if r.lhs_id == lhs_id && r.cadence_only {
        matching.push(r)
      }
    }
  }
  if matching.length() == 0 {
    for r in rules {
      if r.lhs_id == lhs_id && !r.cadence_only {
        matching.push(r)
      }
    }
  }
  if matching.length() == 0 {
    return None
  }
  if matching.length() == 1 {
    return Some(matching[0])
  }
  let mut wsum = 0.0
  for r in matching {
    wsum = wsum + r.weight
  }
  let target = rng.next_unit() * wsum
  let mut acc = 0.0
  for r in matching {
    acc = acc + r.weight
    if target <= acc {
      return Some(r)
    }
  }
  Some(matching[matching.length() - 1])
}

///|
fn expand_seq_once(
  syms : Array[LSymbol],
  rules : Array[LRule],
  is_final_gen : Bool,
  rng : @time.SplitMix64,
  fuel : Ref[Int],
  max_fuel : Int,
) -> Array[LSymbol] raise ComposeError {
  // Locate last sequential NoteStep for cadential resolution guard on final generation.
  let mut last_note_idx = -1
  for i = 0; i < syms.length(); i = i + 1 {
    match syms[i] {
      NoteStep(..) => last_note_idx = i
      _ => ()
    }
  }
  let out : Array[LSymbol] = Array(capacity=syms.length() * 2)
  for i = 0; i < syms.length(); i = i + 1 {
    if fuel.val <= 0 {
      raise FuelExhausted(limit=max_fuel)
    }
    fuel.val = fuel.val - 1
    match syms[i] {
      Rest(dur~) => out.push(Rest(dur~))
      Branch(children~) => {
        let expanded_branch = expand_seq_once(
          children,
          rules,
          is_final_gen,
          rng,
          fuel,
          max_fuel,
        )
        out.push(Branch(children=expanded_branch))
      }
      NoteStep(id~, dur~, degree_delta~, vel_scale~) => {
        let prefer_cadence = is_final_gen && i == last_note_idx
        match pick_rule(rules, id, prefer_cadence, rng) {
          None =>
            out.push(NoteStep(id~, dur~, degree_delta~, vel_scale~))
          Some(rule) => {
            let kids = instantiate_specs(
              rule.children,
              dur,
              vel_scale,
              fuel,
              max_fuel,
            )
            for k in kids {
              out.push(k)
            }
          }
        }
      }
    }
  }
  out
}

///|
/// Expands a parametric stochastic L-system for `depth` parallel generations under
/// strict exact-rational duration conservation (`sum child_ratios == 1`) and a hard
/// `max_fuel` budget. On the final generation, the terminal phrase symbol selects
/// `cadence_only` rules when available.
pub fn expand_lsystem(
  axiom : Array[LSymbol],
  rules : Array[LRule],
  depth : Int,
  seed : UInt64,
  max_fuel : Int,
) -> Array[LSymbol] raise ComposeError {
  if depth < 0 {
    raise InvalidConfig(message="L-system depth must be non-negative")
  }
  if max_fuel <= 0 {
    raise InvalidConfig(message="L-system max_fuel must be positive")
  }
  for r in rules {
    validate_lrule(r)
  }
  for sym in axiom {
    match sym {
      NoteStep(dur~, ..) | Rest(dur~) =>
        if dur <= @time.Rat::zero() {
          raise InvalidConfig(message="axiom durations must be positive")
        }
      Branch(..) => ()
    }
  }
  let rng = @time.SplitMix64::new(seed)
  let fuel : Ref[Int] = Ref::{ val: max_fuel }
  let mut cur = axiom
  for g = 0; g < depth; g = g + 1 {
    let is_final = g == depth - 1
    cur = expand_seq_once(cur, rules, is_final, rng, fuel, max_fuel)
  }
  cur
}

///|
fn degree_to_midi(root_midi : Int, scale_pcs : Array[Int], degree : Int) -> Int {
  let n = scale_pcs.length()
  if n == 0 {
    return root_midi + degree
  }
  let oct = @harmony.floor_div(degree, n)
  let idx = @harmony.mod_pos(degree, n)
  let root_pc = @harmony.mod_pos(root_midi, 12)
  let step_pc = @harmony.mod_pos(scale_pcs[idx] - root_pc, 12)
  let raw = root_midi + oct * 12 + step_pc
  if raw < 24 {
    24
  } else if raw > 108 {
    108
  } else {
    raw
  }
}

///|
fn interpret_lsys_rec(
  syms : Array[LSymbol],
  start_onset : @time.Rat,
  start_degree : Int,
  voice : Int,
  next_voice : Ref[Int],
  root_midi : Int,
  scale_pcs : Array[Int],
  base_vel : Double,
  out : Array[ComposedNote],
) -> Unit {
  let mut cursor = start_onset
  let mut cur_deg = start_degree
  for sym in syms {
    match sym {
      Rest(dur~) => cursor = cursor + dur
      NoteStep(dur~, degree_delta~, vel_scale~, ..) => {
        cur_deg = cur_deg + degree_delta
        let midi = degree_to_midi(root_midi, scale_pcs, cur_deg)
        let vel = clamp_double(base_vel * vel_scale, 0.2, 0.98)
        let is_strong = cursor.cycle_pos().is_zero()
        out.push({
          onset: cursor,
          dur,
          midi,
          velocity: vel,
          voice,
          is_strong_beat: is_strong,
        })
        cursor = cursor + dur
      }
      Branch(children~) => {
        let bv = next_voice.val
        next_voice.val = next_voice.val + 1
        interpret_lsys_rec(
          children,
          cursor,
          cur_deg,
          bv,
          next_voice,
          root_midi,
          scale_pcs,
          base_vel * 0.85,
          out,
        )
      }
    }
  }
}

///|
/// Realizes expanded `LSymbol` trees (including polyphonic `Branch` voices) into
/// `ComposedNote` events mapped onto `scale_pcs` relative to `root_midi`.
pub fn interpret_lsystem_notes(
  syms : Array[LSymbol],
  root_midi : Int,
  scale_pcs : Array[Int],
  base_vel? : Double = 0.78,
) -> Array[ComposedNote] {
  let out : Array[ComposedNote] = []
  let next_voice : Ref[Int] = Ref::{ val: 1 }
  interpret_lsys_rec(
    syms,
    @time.Rat::zero(),
    0,
    0,
    next_voice,
    root_midi,
    scale_pcs,
    base_vel,
    out,
  )
  out
}
