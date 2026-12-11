///|
/// SelûneCraft v3 data-defined creature spawning (`SC3-C-006`) and lunar-phase
/// spawn weights (`SC3-C-008`).

///|
pub const BIOME_MOONMEADOW : Int32 = 0

///|
pub const BIOME_SILVERPINE : Int32 = 1

///|
pub const BIOME_STARLIGHT_CANYON : Int32 = 2

///|
pub const FULL_MOON_PHASE : Int32 = 4

///|
#derive(Eq, Debug)
pub(all) struct SpawnRule {
  kind : MobKind
  biomes : Array[Int32]
  min_light : Int32
  max_light : Int32
  phases : Array[Int32]
  weight : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum SpawnDefError {
  EmptyPhases(MobKind)
  InvalidPhase(MobKind, Int32)
  EmptyBiomes(MobKind)
  InvalidLightRange(MobKind)
  NonPositiveWeight(MobKind)
}

///|
#derive(Eq, Debug)
pub(all) struct SpawnDefs {
  rules : Array[SpawnRule]
}

///|
/// Validates a table of creature spawn rules (`SC3-C-006`).
/// Rejects any definition missing a lunar phase list, out-of-range phases (`0..7`),
/// empty biomes, invalid light bounds, or non-positive weight.
pub fn SpawnDefs::validated(
  rules : Array[SpawnRule],
) -> Result[SpawnDefs, SpawnDefError] {
  for rule in rules {
    if rule.phases.is_empty() {
      return Err(EmptyPhases(rule.kind))
    }
    for ph in rule.phases {
      if ph < 0 || ph >= @survival.LUNAR_PHASES {
        return Err(InvalidPhase(rule.kind, ph))
      }
    }
    if rule.biomes.is_empty() {
      return Err(EmptyBiomes(rule.kind))
    }
    if rule.min_light < 0 || rule.max_light > 15 || rule.min_light > rule.max_light {
      return Err(InvalidLightRange(rule.kind))
    }
    if rule.weight <= 0 {
      return Err(NonPositiveWeight(rule.kind))
    }
  }
  Ok({ rules, })
}

///|
/// Default SelûneCraft v3 creature ecology table.
pub fn default_spawn_defs() -> SpawnDefs {
  let all_phases : Array[Int32] = [0, 1, 2, 3, 4, 5, 6, 7]
  {
    rules: [
      {
        kind: GlowSheep,
        biomes: [BIOME_MOONMEADOW, BIOME_SILVERPINE],
        min_light: 8,
        max_light: 15,
        phases: all_phases,
        weight: 40,
      },
      {
        kind: MoonWisp,
        biomes: [BIOME_MOONMEADOW, BIOME_SILVERPINE, BIOME_STARLIGHT_CANYON],
        min_light: 0,
        max_light: 15,
        phases: all_phases,
        weight: 20,
      },
      {
        kind: UmbraSlime,
        biomes: [BIOME_MOONMEADOW, BIOME_STARLIGHT_CANYON],
        min_light: 0,
        max_light: 7,
        phases: all_phases,
        weight: 25,
      },
      {
        kind: ShadowStalker,
        biomes: [BIOME_SILVERPINE],
        min_light: 0,
        max_light: 5,
        phases: [0, 1, 2, 3, 4, 5, 6, 7],
        weight: 30,
      },
    ],
  }
}

///|
fn array_contains_i32(xs : Array[Int32], v : Int32) -> Bool {
  for x in xs {
    if x == v {
      return true
    }
  }
  false
}

///|
/// Attempts a data-defined creature spawn matching `(biome, light, phase)` (`SC3-C-006`).
/// Returns `None` if no rule matches or `phase`/`light` is outside valid bounds.
pub fn spawn_attempt(
  defs : SpawnDefs,
  biome : Int32,
  light : Int32,
  phase : Int32,
  rng : @world.Xorshift64,
) -> MobKind? {
  if phase < 0 || phase >= @survival.LUNAR_PHASES || light < 0 || light > 15 {
    return None
  }
  let eligible : Array[SpawnRule] = []
  let mut total_w : Int32 = 0
  for rule in defs.rules {
    if rule.weight <= 0 || rule.phases.is_empty() || rule.biomes.is_empty() {
      continue
    }
    if light < rule.min_light || light > rule.max_light {
      continue
    }
    if !array_contains_i32(rule.biomes, biome) {
      continue
    }
    if !array_contains_i32(rule.phases, phase) {
      continue
    }
    eligible.push(rule)
    total_w = total_w + rule.weight
  }
  if eligible.is_empty() || total_w <= 0 {
    return None
  }
  let roll = rng.next_int(total_w)
  let mut acc : Int32 = 0
  for rule in eligible {
    acc = acc + rule.weight
    if roll < acc {
      return Some(rule.kind)
    }
  }
  Some(eligible[eligible.length() - 1].kind)
}

///|
#derive(Eq, Debug)
pub(all) struct SpawnWeights {
  phase : Int32
  moon_wisp : Int32
  glow_sheep : Int32
  umbra_slime : Int32
  shadow_stalker : Int32
}

///|
/// Returns the lunar-phase spawn weight table (`SC3-C-008`).
/// Full moon (`phase == 4`) boosts lunar/hostile encounter weights distinctly from
/// other lunar phases.
pub fn spawn_weights(phase : Int32) -> SpawnWeights {
  let p = (phase % @survival.LUNAR_PHASES + @survival.LUNAR_PHASES) %
    @survival.LUNAR_PHASES
  match p {
    4 =>
      // Full Selûne: distinct boosted lunar (MoonWisp) & ShadowStalker weights
      {
        phase: 4,
        moon_wisp: 35,
        glow_sheep: 15,
        umbra_slime: 20,
        shadow_stalker: 30,
      }
    0 =>
      // New Moon: shadow-heavy UmbraSlime & ShadowStalker
      {
        phase: 0,
        moon_wisp: 10,
        glow_sheep: 35,
        umbra_slime: 35,
        shadow_stalker: 20,
      }
    5 =>
      // Waning Gibbous: standard calm distribution
      {
        phase: 5,
        moon_wisp: 15,
        glow_sheep: 45,
        umbra_slime: 28,
        shadow_stalker: 12,
      }
    _ =>
      {
        phase: p,
        moon_wisp: 18,
        glow_sheep: 42,
        umbra_slime: 26,
        shadow_stalker: 14,
      }
  }
}

///|
pub fn SpawnWeights::total(self : SpawnWeights) -> Int32 {
  self.moon_wisp + self.glow_sheep + self.umbra_slime + self.shadow_stalker
}

///|
pub fn SpawnWeights::weight_for(self : SpawnWeights, kind : MobKind) -> Int32 {
  match kind {
    MoonWisp => self.moon_wisp
    GlowSheep => self.glow_sheep
    UmbraSlime => self.umbra_slime
    ShadowStalker => self.shadow_stalker
  }
}

///|
/// Samples a `MobKind` strictly according to `spawn_weights(phase)` (`SC3-C-008`).
pub fn sample_weighted_mob(phase : Int32, rng : @world.Xorshift64) -> MobKind {
  let w = spawn_weights(phase)
  let total = w.total()
  if total <= 0 {
    return GlowSheep
  }
  let roll = rng.next_int(total)
  if roll < w.moon_wisp {
    MoonWisp
  } else if roll < w.moon_wisp + w.glow_sheep {
    GlowSheep
  } else if roll < w.moon_wisp + w.glow_sheep + w.umbra_slime {
    UmbraSlime
  } else {
    ShadowStalker
  }
}
