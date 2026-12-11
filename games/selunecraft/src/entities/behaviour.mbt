///|
/// SelûneCraft v3 creature stimulus behaviour controller (`SC3-C-014`).
/// Selects the highest-priority state matching detected stimuli and rejects
/// ambiguous equal-priority ties targeting distinct states.

///|
#derive(Eq, Debug)
pub(all) enum Stimulus {
  PlayerWithWheat
  NearbyUmbraSlime
  NearbyPlayer
  LowHealth
  TakingDamage
  NightFall
  Custom(Int32)
}

///|
#derive(Eq, Debug)
pub(all) struct BehaviourRule {
  stimulus : Stimulus
  priority : Int32
  target_state : AiState
}

///|
#derive(Eq, Debug)
pub(all) enum BehaviourError {
  AmbiguousPriority(Int32, AiState, AiState)
}

///|
#derive(Eq, Debug)
pub(all) struct BehaviourDef {
  default_state : AiState
  rules : Array[BehaviourRule]
}

///|
/// Validates that a `BehaviourDef` contains no ambiguous equal-priority rules
/// targeting different states (`SC3-C-014`).
pub fn validate_behaviour(def : BehaviourDef) -> Result[Unit, BehaviourError] {
  let n = def.rules.length()
  for i in 0..<n {
    let a = def.rules[i]
    for j in (i + 1)..<n {
      let b = def.rules[j]
      if a.priority == b.priority && a.target_state != b.target_state {
        return Err(AmbiguousPriority(a.priority, a.target_state, b.target_state))
      }
    }
  }
  Ok(())
}

///|
fn has_stimulus(stimuli : Array[Stimulus], target : Stimulus) -> Bool {
  for s in stimuli {
    if s == target {
      return true
    }
  }
  false
}

///|
/// Selects the next `AiState` from `def` given the active `stimuli` on this tick (`SC3-C-014`).
/// Rejects ambiguous equal-priority definitions with `Err(AmbiguousPriority(...))`.
pub fn select_state(
  def : BehaviourDef,
  stimuli : Array[Stimulus],
) -> Result[AiState, BehaviourError] {
  match validate_behaviour(def) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut best_priority : Int32 = -2147483648
  let mut best_state : AiState? = None
  for rule in def.rules {
    if has_stimulus(stimuli, rule.stimulus) {
      match best_state {
        None => {
          best_priority = rule.priority
          best_state = Some(rule.target_state)
        }
        Some(prev_state) =>
          if rule.priority > best_priority {
            best_priority = rule.priority
            best_state = Some(rule.target_state)
          } else if rule.priority == best_priority &&
            rule.target_state != prev_state {
            return Err(
              AmbiguousPriority(rule.priority, prev_state, rule.target_state),
            )
          }
      }
    }
  }
  match best_state {
    Some(st) => Ok(st)
    None => Ok(def.default_state)
  }
}

///|
/// Canonical GlowSheep behaviour: nearby player with wheat (`Follow`, priority 20)
/// outranks a passing UmbraSlime (`Flee`, priority 10).
pub fn glow_sheep_behaviour() -> BehaviourDef {
  {
    default_state: Idle,
    rules: [
      { stimulus: PlayerWithWheat, priority: 20, target_state: Follow },
      { stimulus: NearbyUmbraSlime, priority: 10, target_state: Flee },
      { stimulus: TakingDamage, priority: 30, target_state: Flee },
    ],
  }
}
