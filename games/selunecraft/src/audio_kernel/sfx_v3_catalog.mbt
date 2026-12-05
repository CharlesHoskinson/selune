///|
/// SeluneCraft v3 Mastered SFX Catalog & Deterministic Playback Scheduler.
/// Registers all 206 mastered v3 SFX cues (554 audio variants) across 13
/// categories with complete per-cue mix metadata (LUFS target, jitter,
/// cooldown, per-cue/category polyphony, priority, spatial ref/max distance,
/// duck eligibility, and audition-flag take bitmasks), unflagged-preferred
/// non-repeating round-robin variant selection, 4-voice priority budget with
/// 30 ms choke-fade policy, zero x1.45 boost on ui_click, and typed routing
/// for Moonglow, Forge, Conduit, Environment, and Creature audio cues.

///|
pub const SFX_V3_TOTAL_CUES : Int32 = 206

///|
pub const SFX_V3_TOTAL_VARIANTS : Int32 = 554

///|
pub const SFX_V3_TOTAL_CATEGORIES : Int32 = 13

///|
pub const SFX_V3_TOTAL_SPECIES : Int32 = 12

///|
pub const SFX_V3_GLOBAL_VOICE_BUDGET : Int32 = 4

///|
pub const SFX_V3_CHOKE_FADE_MS : Int32 = 30

///|
pub const SFX_V3_UI_CLICK_GAIN_SCALE : Double = 1.0

///|
pub const SFX_V3_MAX_RUNTIME_TRIM : Double = 0.95

///|
#derive(Eq, Debug)
pub(all) enum SfxV3Category {
  Ui
  Stinger
  Footstep
  Mining
  Building
  Crafting
  Item
  Survival
  Combat
  World
  Ambience
  Vfx
  Creature
}

///|
#derive(Eq, Debug)
pub(all) struct SfxV3CategoryBudget {
  category : SfxV3Category
  default_cooldown_ms : Int32
  max_voices : Int32
  default_priority : Int32
  duck_eligible : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SfxV3CueSpec {
  cue_id : String
  category : SfxV3Category
  variant_count : Int32
  flagged_variant_mask : Int32
  target_lufs : Double
  gain_jitter_db : Double
  pitch_jitter_cents : Double
  cooldown_ms : Int32
  max_voices : Int32
  priority : Int32
  spatial : Bool
  ref_distance : Double
  max_distance : Double
  looping : Bool
  duck_eligible : Bool
  replaces_v2 : String?
}

///|
#derive(Eq, Debug)
pub(all) enum SfxV3PlayDecision {
  Admit(Int32)
  SkipCooldown
  SkipPolyphony
  UnknownCue
}

///|
#derive(Eq, Debug)
pub(all) struct SfxV3ActiveVoice {
  voice_id : Int32
  cue_id : String
  category : SfxV3Category
  priority : Int32
  started_at_ms : Double
}

///|
#derive(Eq, Debug)
pub(all) enum SfxV3VoiceStealAction {
  NoSteal
  ChokeWithFade(Int32, Int32)
  RejectLowerPriority
}

///|
#derive(Eq, Debug)
pub(all) enum MoonglowCueKind {
  Spawn
  Catchup
  OrbitPass
  SolarShimmer
  LunarShimmer
}

///|
#derive(Eq, Debug)
pub(all) enum ForgeCueKind {
  Idle
  Open
  Ignite
  Success
  Blocked
}

///|
#derive(Eq, Debug)
pub(all) enum ConduitCueKind {
  Place
  SwitchOn
  SwitchOff
  PowerOn
  PowerOff
  WireHum
}

///|
#derive(Eq, Debug)
pub(all) enum CreatureSpecies {
  AstrolabeCustodian
  GlintbackSkink
  Glowsheep
  Lanternfin
  Moonwisp
  NightvigilOwl
  Petalhare
  Pinehorn
  Shadowstalker
  Silverwolf
  UmbraslimeLarge
  UmbraslimeSmall
}

///|
#derive(Eq, Debug)
pub(all) enum CreatureAction {
  Idle
  Move
  Notice
  Alarm
  Telegraph
  WardTelegraph
  FleeTelegraph
  Attack
  Hurt
  Death
  Land
  Rest
  Split
}

///|
pub fn sfx_v3_category_name(cat : SfxV3Category) -> String {
  match cat {
    Ui => "ui"
    Stinger => "stinger"
    Footstep => "footstep"
    Mining => "mining"
    Building => "building"
    Crafting => "crafting"
    Item => "item"
    Survival => "survival"
    Combat => "combat"
    World => "world"
    Ambience => "ambience"
    Vfx => "vfx"
    Creature => "creature"
  }
}

///|
pub fn sfx_v3_category_from_name(name : String) -> SfxV3Category? {
  match name {
    "ui" => Some(Ui)
    "stinger" => Some(Stinger)
    "footstep" => Some(Footstep)
    "mining" => Some(Mining)
    "building" => Some(Building)
    "crafting" => Some(Crafting)
    "item" => Some(Item)
    "survival" => Some(Survival)
    "combat" => Some(Combat)
    "world" => Some(World)
    "ambience" => Some(Ambience)
    "vfx" => Some(Vfx)
    "creature" => Some(Creature)
    _ => None
  }
}

///|
pub fn sfx_v3_category_budget(cat : SfxV3Category) -> SfxV3CategoryBudget {
  match cat {
    Ui => { category: Ui, default_cooldown_ms: 45, max_voices: 2, default_priority: 3, duck_eligible: false }
    Stinger => { category: Stinger, default_cooldown_ms: 3000, max_voices: 1, default_priority: 8, duck_eligible: true }
    Footstep => { category: Footstep, default_cooldown_ms: 60, max_voices: 2, default_priority: 3, duck_eligible: true }
    Mining => { category: Mining, default_cooldown_ms: 50, max_voices: 2, default_priority: 5, duck_eligible: true }
    Building => { category: Building, default_cooldown_ms: 60, max_voices: 2, default_priority: 4, duck_eligible: false }
    Crafting => { category: Crafting, default_cooldown_ms: 250, max_voices: 2, default_priority: 5, duck_eligible: false }
    Item => { category: Item, default_cooldown_ms: 80, max_voices: 2, default_priority: 4, duck_eligible: false }
    Survival => { category: Survival, default_cooldown_ms: 300, max_voices: 2, default_priority: 6, duck_eligible: false }
    Combat => { category: Combat, default_cooldown_ms: 40, max_voices: 3, default_priority: 9, duck_eligible: true }
    World => { category: World, default_cooldown_ms: 150, max_voices: 3, default_priority: 4, duck_eligible: false }
    Ambience => { category: Ambience, default_cooldown_ms: 0, max_voices: 4, default_priority: 2, duck_eligible: false }
    Vfx => { category: Vfx, default_cooldown_ms: 250, max_voices: 3, default_priority: 5, duck_eligible: false }
    Creature => { category: Creature, default_cooldown_ms: 200, max_voices: 4, default_priority: 5, duck_eligible: false }
  }
}

///|
/// Returns the authoritative v3 runtime gain scale for UI click cues.
/// Leveling happens exclusively in mastering (zero x1.45 boost; runtime trim <= 0.95).
pub fn sfx_v3_ui_click_gain_scale() -> Double {
  SFX_V3_UI_CLICK_GAIN_SCALE
}

///|
/// Clamps a runtime SFX trim factor to the mastered RC2 ceiling (<= 0.95).
pub fn sfx_v3_clamp_runtime_trim(raw_trim : Double) -> Double {
  if raw_trim < 0.02 {
    0.02
  } else if raw_trim > SFX_V3_MAX_RUNTIME_TRIM {
    SFX_V3_MAX_RUNTIME_TRIM
  } else {
    raw_trim
  }
}

///|
/// Returns true if the cue (v3 canonical ID, alias, or legacy ID) is duck-eligible.
/// Explicitly includes `stalker_telegraph` and `mob.shadowstalker.telegraph`.
pub fn sfx_v3_is_duck_eligible(catalog : SfxV3Catalog, id : String) -> Bool {
  if id == "stalker_telegraph" ||
    id == "mob.shadowstalker.telegraph" ||
    id == "hurt_impact" ||
    id.has_prefix("step_") ||
    id.has_prefix("mine_") ||
    id.has_prefix("combat_") {
    return true
  }
  match catalog.lookup(id) {
    Some(spec) => spec.duck_eligible
    None => false
  }
}

///|
pub fn sfx_v3_route_moonglow(kind : MoonglowCueKind) -> String {
  match kind {
    Spawn => "amb.moonglow.spawn"
    Catchup => "amb.moonglow.catchup"
    OrbitPass => "amb.moonglow.orbit_pass"
    SolarShimmer => "amb.moonglow.solar_shimmer"
    LunarShimmer => "amb.moonglow.lunar_shimmer"
  }
}

///|
pub fn sfx_v3_route_forge(kind : ForgeCueKind) -> String {
  match kind {
    Idle => "act.forge.idle"
    Open => "act.forge.open"
    Ignite => "act.forge.ignite"
    Success => "act.forge.success"
    Blocked => "act.forge.blocked"
  }
}

///|
pub fn sfx_v3_route_conduit(kind : ConduitCueKind) -> String {
  match kind {
    Place => "act.conduit.place"
    SwitchOn => "act.conduit.switch_on"
    SwitchOff => "act.conduit.switch_off"
    PowerOn => "act.conduit.power_on"
    PowerOff => "act.conduit.power_off"
    WireHum => "act.conduit.wire_hum"
  }
}

///|
pub fn sfx_v3_species_name(species : CreatureSpecies) -> String {
  match species {
    AstrolabeCustodian => "astrolabe_custodian"
    GlintbackSkink => "glintback_skink"
    Glowsheep => "glowsheep"
    Lanternfin => "lanternfin"
    Moonwisp => "moonwisp"
    NightvigilOwl => "nightvigil_owl"
    Petalhare => "petalhare"
    Pinehorn => "pinehorn"
    Shadowstalker => "shadowstalker"
    Silverwolf => "silverwolf"
    UmbraslimeLarge => "umbraslime_large"
    UmbraslimeSmall => "umbraslime_small"
  }
}

///|
pub fn sfx_v3_creature_action_name(action : CreatureAction) -> String {
  match action {
    Idle => "idle"
    Move => "move"
    Notice => "notice"
    Alarm => "alarm"
    Telegraph => "telegraph"
    WardTelegraph => "ward_telegraph"
    FleeTelegraph => "flee_telegraph"
    Attack => "attack"
    Hurt => "hurt"
    Death => "death"
    Land => "land"
    Rest => "rest"
    Split => "split"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CombatCueKind {
  Contact
  Critical
  Glance
  HandSwing
  ToolSwing
  WeaponSwing
}

///|
#derive(Eq, Debug)
pub(all) enum StingerCueKind {
  Dawn
  Dusk
  FullMoon
  NewMoon
  PhaseChange
  Death
  Respawn
  Achievement
}

///|
#derive(Eq, Debug)
pub(all) enum SfxV3GameplayEvent {
  Combat(CombatCueKind)
  Moonglow(MoonglowCueKind)
  Forge(ForgeCueKind)
  Conduit(ConduitCueKind)
  Stinger(StingerCueKind)
  Creature(CreatureSpecies, CreatureAction)
  Direct(String)
}

///|
pub fn sfx_v3_route_combat(kind : CombatCueKind) -> String {
  match kind {
    Contact => "fx.combat.contact"
    Critical => "fx.combat.critical"
    Glance => "fx.combat.glance"
    HandSwing => "fx.combat.hand_swing"
    ToolSwing => "fx.combat.tool_swing"
    WeaponSwing => "fx.combat.weapon_swing"
  }
}

///|
/// Convenience helper for distinct melee hit impact (`fx.combat.contact`).
pub fn sfx_v3_route_combat_contact() -> String {
  "fx.combat.contact"
}

///|
pub fn sfx_v3_route_stinger(kind : StingerCueKind) -> String {
  match kind {
    Dawn => "dir.stinger.dawn"
    Dusk => "dir.stinger.dusk"
    FullMoon => "dir.stinger.full_moon"
    NewMoon => "dir.stinger.new_moon"
    PhaseChange => "dir.stinger.phase_change"
    Death => "dir.stinger.death"
    Respawn => "dir.stinger.respawn"
    Achievement => "dir.ui.achievement"
  }
}

///|
pub fn sfx_v3_route_creature_idle(species : CreatureSpecies) -> String {
  sfx_v3_creature_cue_id(species, Idle)
}

///|
pub fn sfx_v3_route_creature_notice(species : CreatureSpecies) -> String {
  sfx_v3_creature_cue_id(species, Notice)
}

///|
pub fn sfx_v3_route_creature_hurt(species : CreatureSpecies) -> String {
  sfx_v3_creature_cue_id(species, Hurt)
}

///|
pub fn sfx_v3_route_creature_death(species : CreatureSpecies) -> String {
  sfx_v3_creature_cue_id(species, Death)
}

///|
pub fn sfx_v3_route_creature_move(species : CreatureSpecies) -> String {
  sfx_v3_creature_cue_id(species, Move)
}

///|
/// Unified v3 gameplay event router mapping typed combat, Moonglow, forge,
/// conduit, stinger, and creature lifecycle events to canonical v3 cue IDs.
pub fn sfx_v3_route_event(event : SfxV3GameplayEvent) -> String {
  match event {
    Combat(k) => sfx_v3_route_combat(k)
    Moonglow(k) => sfx_v3_route_moonglow(k)
    Forge(k) => sfx_v3_route_forge(k)
    Conduit(k) => sfx_v3_route_conduit(k)
    Stinger(k) => sfx_v3_route_stinger(k)
    Creature(sp, act) => sfx_v3_creature_cue_id(sp, act)
    Direct(raw) => sfx_v3_resolve_alias(raw)
  }
}

///|
pub fn sfx_v3_creature_cue_id(
  species : CreatureSpecies,
  action : CreatureAction,
) -> String {
  "mob." + sfx_v3_species_name(species) + "." + sfx_v3_creature_action_name(action)
}

///|
fn sfx_v3_strip_prefix(s : String, prefix : String) -> String? {
  if s.has_prefix(prefix) {
    Some(s.unsafe_substring(start=prefix.length(), end=s.length()))
  } else {
    None
  }
}

///|
/// Resolves shorthand domain aliases (`moonglow.*`, `forge.*`, `conduit.*`,
/// `env.*`, `ui.*`, `stinger.*`, `combat.*`) to canonical v3 cue IDs.
pub fn sfx_v3_resolve_alias(raw_id : String) -> String {
  match raw_id {
    "combat_contact" | "combat_hit" | "melee_hit" | "melee_contact" =>
      "fx.combat.contact"
    "combat_critical" | "combat_crit" => "fx.combat.critical"
    "combat_hand_swing" => "fx.combat.hand_swing"
    "combat_tool_swing" => "fx.combat.tool_swing"
    "stinger_dawn" => "dir.stinger.dawn"
    "stinger_dusk" => "dir.stinger.dusk"
    "stinger_full_moon" => "dir.stinger.full_moon"
    "stinger_new_moon" => "dir.stinger.new_moon"
    "stinger_phase_change" => "dir.stinger.phase_change"
    "stinger_death" => "dir.stinger.death"
    "stinger_respawn" => "dir.stinger.respawn"
    "env.wind" => "amb.bed.moonmeadow"
    "env.wind_gust" => "amb.emitter.wind_gust"
    "env.cave" => "amb.bed.cave_depths"
    "env.cave_drip" => "amb.emitter.cave_drip"
    "env.forest" => "amb.bed.silverpine"
    "env.canyon" => "amb.bed.starlight_canyon"
    "env.rain" => "amb.weather.rain"
    "env.river" | "env.water" => "amb.water.river"
    "env.shrine" => "amb.shrine.hum"
    "env.day" => "amb.layer.day"
    "env.crickets" => "amb.emitter.crickets"
    "env.leaves" => "amb.emitter.leaves_rustle"
    "env.owl" => "amb.emitter.owl_far"
    "env.chimes" => "amb.emitter.wind_chimes"
    "env.horizon" => "amb.horizon.far_air"
    _ =>
      match sfx_v3_strip_prefix(raw_id, "moonglow.") {
        Some(rest) => "amb.moonglow." + rest
        None =>
          match sfx_v3_strip_prefix(raw_id, "forge.") {
            Some(rest) => "act.forge." + rest
            None =>
              match sfx_v3_strip_prefix(raw_id, "conduit.") {
                Some(rest) => "act.conduit." + rest
                None =>
                  match sfx_v3_strip_prefix(raw_id, "env.") {
                    Some(rest) => "amb." + rest
                    None =>
                      match sfx_v3_strip_prefix(raw_id, "ui.") {
                        Some(rest) => "dir.ui." + rest
                        None =>
                          match sfx_v3_strip_prefix(raw_id, "stinger.") {
                            Some(rest) => "dir.stinger." + rest
                            None =>
                              match sfx_v3_strip_prefix(raw_id, "combat.") {
                                Some(rest) => "fx.combat." + rest
                                None => raw_id
                              }
                          }
                      }
                  }
              }
          }
      }
  }
}

///|
/// Returns true if variant `idx` carries an `audition_flag` in `flagged_mask`.
pub fn sfx_v3_variant_is_flagged(flagged_mask : Int32, idx : Int32) -> Bool {
  if idx < 0 || idx >= 31 {
    return false
  }
  ((flagged_mask >> idx.to_int()) & 1) != 0
}

///|
/// Counts unflagged takes in `0..<variant_count`.
pub fn sfx_v3_unflagged_count(
  variant_count : Int32,
  flagged_mask : Int32,
) -> Int32 {
  let mut n : Int32 = 0
  let mut i : Int32 = 0
  while i < variant_count {
    if !sfx_v3_variant_is_flagged(flagged_mask, i) {
      n = n + 1
    }
    i = i + 1
  }
  n
}

///|
/// Audition-flag-aware non-repeating round-robin variant selector.
/// Prefers unflagged takes whenever at least one unflagged take exists;
/// avoids immediate repeats whenever >= 2 eligible takes exist.
pub fn sfx_v3_next_preferred_variant(
  variant_count : Int32,
  flagged_mask : Int32,
  cursor : Int32,
  last_idx : Int32,
) -> (Int32, Int32) {
  if variant_count <= 1 {
    return (0, 0)
  }
  let mut start = cursor % variant_count
  if start < 0 {
    start = start + variant_count
  }
  let unflagged = sfx_v3_unflagged_count(variant_count, flagged_mask)
  if unflagged > 0 {
    // Pass 1: unflagged take distinct from last_idx
    let mut step : Int32 = 0
    while step < variant_count {
      let idx = (start + step) % variant_count
      if !sfx_v3_variant_is_flagged(flagged_mask, idx) && idx != last_idx {
        return (idx, (idx + 1) % variant_count)
      }
      step = step + 1
    }
    // Pass 2: single unflagged take (repeat allowed rather than choosing a flagged take)
    let mut step2 : Int32 = 0
    while step2 < variant_count {
      let idx = (start + step2) % variant_count
      if !sfx_v3_variant_is_flagged(flagged_mask, idx) {
        return (idx, (idx + 1) % variant_count)
      }
      step2 = step2 + 1
    }
  }
  // All takes are flagged: round-robin without immediate repeat
  let mut idx = start
  if idx == last_idx {
    idx = (idx + 1) % variant_count
  }
  (idx, (idx + 1) % variant_count)
}

///|
/// Pure non-repeating round-robin variant index selector (unflagged pool).
pub fn sfx_v3_next_non_repeating_variant(
  variant_count : Int32,
  cursor : Int32,
  last_idx : Int32,
) -> (Int32, Int32) {
  sfx_v3_next_preferred_variant(variant_count, 0, cursor, last_idx)
}

///|
/// Evaluates the 4-voice priority budget and 30 ms choke-fade policy for an
/// incoming SFX voice.
/// 1. Enforces per-cue `cue_max_voices`, choking the oldest same-cue voice with
///    a 30 ms fade instead of a hard cut.
/// 2. Enforces global `global_budget` (default 4 voices): preempts the
///    lowest-priority active voice (oldest on tie) with a 30 ms fade when
///    `incoming_priority >= lowest.priority`, or rejects lower-priority
///    incoming voices when all slots hold higher-priority combat/telegraph cues.
pub fn sfx_v3_plan_voice_budget(
  active : Array[SfxV3ActiveVoice],
  incoming_cue_id : String,
  incoming_priority : Int32,
  cue_max_voices : Int32,
  global_budget~ : Int32 = SFX_V3_GLOBAL_VOICE_BUDGET,
) -> SfxV3VoiceStealAction {
  let limit_cue = if cue_max_voices > 0 { cue_max_voices } else { 1 }
  let limit_global = if global_budget > 0 { global_budget } else { 1 }

  // 1. Check per-cue cap first (choke oldest same-cue tail with 30 ms fade)
  let mut same_count : Int32 = 0
  let mut oldest_same : SfxV3ActiveVoice? = None
  for v in active {
    if v.cue_id == incoming_cue_id {
      same_count = same_count + 1
      match oldest_same {
        None => oldest_same = Some(v)
        Some(prev) =>
          if v.started_at_ms < prev.started_at_ms {
            oldest_same = Some(v)
          }
      }
    }
  }
  if same_count >= limit_cue {
    match oldest_same {
      Some(victim) =>
        return ChokeWithFade(victim.voice_id, SFX_V3_CHOKE_FADE_MS)
      None => ()
    }
  }

  // 2. Check global 4-voice priority budget
  if active.length().to_int() >= limit_global {
    let mut victim : SfxV3ActiveVoice? = None
    for v in active {
      match victim {
        None => victim = Some(v)
        Some(cur) =>
          if v.priority < cur.priority ||
            (v.priority == cur.priority && v.started_at_ms < cur.started_at_ms) {
            victim = Some(v)
          }
      }
    }
    match victim {
      Some(v) =>
        if incoming_priority >= v.priority {
          return ChokeWithFade(v.voice_id, SFX_V3_CHOKE_FADE_MS)
        } else {
          return RejectLowerPriority
        }
      None => ()
    }
  }

  NoSteal
}

///|
pub struct SfxV3Catalog {
  priv specs : Map[String, SfxV3CueSpec]
  priv replaces_v2 : Map[String, String]
  priv last_variant : Map[String, Int32]
  priv rr_cursor : Map[String, Int32]
  priv last_played_ms : Map[String, Double]
  priv active_by_cue : Map[String, Int32]
  priv active_by_cat : Map[String, Int32]
}

///|
pub fn SfxV3Catalog::new_empty() -> SfxV3Catalog {
  {
    specs: {},
    replaces_v2: {},
    last_variant: {},
    rr_cursor: {},
    last_played_ms: {},
    active_by_cue: {},
    active_by_cat: {},
  }
}

///|
pub fn SfxV3Catalog::register(
  self : SfxV3Catalog,
  spec : SfxV3CueSpec,
) -> Unit {
  self.specs[spec.cue_id] = spec
  match spec.replaces_v2 {
    Some(legacy) => self.replaces_v2[legacy] = spec.cue_id
    None => ()
  }
}

///|
/// Builds the complete 206-cue, 554-variant SeluneCraft v3 SFX taxonomy catalog
/// with exact RC2 mix metadata, spatial bounds, and audition-flag bitmasks.
pub fn SfxV3Catalog::new() -> SfxV3Catalog {
  let cat = SfxV3Catalog::new_empty()
  let rows : Array[
    (
      String,
      SfxV3Category,
      Int32,
      Int32,
      Double,
      Double,
      Double,
      Int32,
      Int32,
      Int32,
      Bool,
      Double,
      Double,
      Bool,
      Bool,
      String?,
    ),
  ] = [
  ("act.attune.fail", Crafting, 1, 0, -23.0, 1.0, 60.0, 1000, 1, 5, false, 2.0, 24.0, false, false, None),
  ("act.attune.success", Crafting, 2, 0, -18.0, 0.5, 0.0, 2500, 1, 7, false, 2.0, 24.0, false, false, None),
  ("act.chest.close", Item, 3, 0, -21.0, 1.5, 50.0, 200, 1, 3, false, 2.0, 24.0, false, false, None),
  ("act.chest.open", Item, 3, 0, -19.0, 1.5, 50.0, 200, 1, 4, false, 2.0, 24.0, false, false, Some("chest_open")),
  ("act.conduit.place", Building, 2, 0, -22.0, 1.5, 140.0, 60, 2, 4, false, 2.0, 24.0, false, false, None),
  ("act.conduit.power_off", World, 2, 0, -23.0, 1.0, 40.0, 600, 2, 4, true, 3.0, 20.0, false, false, None),
  ("act.conduit.power_on", World, 2, 0, -21.0, 1.0, 40.0, 600, 2, 4, true, 3.0, 20.0, false, false, None),
  ("act.conduit.switch_off", World, 2, 2, -20.0, 1.0, 40.0, 150, 2, 4, false, 2.5, 20.0, false, false, None),
  ("act.conduit.switch_on", World, 2, 0, -20.0, 1.0, 40.0, 150, 2, 4, false, 2.5, 20.0, false, false, None),
  ("act.conduit.wire_hum", Ambience, 1, 0, -36.0, 0.0, 0.0, 0, 1, 1, true, 1.0, 7.0, true, false, None),
  ("act.craft.complete", Crafting, 3, 3, -18.0, 1.0, 40.0, 250, 1, 5, false, 2.0, 24.0, false, false, Some("craft_anvil")),
  ("act.craft.table_open", Crafting, 1, 0, -22.0, 1.5, 80.0, 250, 1, 5, false, 2.0, 24.0, false, false, None),
  ("act.door.wood_close", World, 2, 1, -20.0, 1.0, 40.0, 200, 2, 4, true, 2.5, 20.0, false, false, None),
  ("act.door.wood_open", World, 2, 0, -20.0, 1.0, 40.0, 200, 2, 4, true, 2.5, 20.0, false, false, None),
  ("act.drink.sip", Survival, 3, 2, -21.0, 1.5, 60.0, 400, 1, 6, false, 2.0, 24.0, false, false, None),
  ("act.eat.bite", Survival, 4, 0, -20.0, 1.5, 60.0, 300, 1, 6, false, 2.0, 24.0, false, false, Some("eat_food")),
  ("act.forge.blocked", Crafting, 1, 1, -23.0, 1.0, 40.0, 1500, 1, 5, false, 2.0, 24.0, false, false, None),
  ("act.forge.idle", Ambience, 1, 1, -32.0, 0.0, 0.0, 0, 1, 1, true, 1.5, 10.0, true, false, None),
  ("act.forge.ignite", Crafting, 1, 0, -18.0, 1.0, 40.0, 2000, 1, 5, true, 2.5, 16.0, false, false, None),
  ("act.forge.open", Crafting, 2, 0, -21.0, 1.0, 50.0, 250, 1, 5, false, 2.0, 24.0, false, false, None),
  ("act.forge.success", Crafting, 2, 0, -19.0, 1.0, 30.0, 1500, 1, 5, true, 2.5, 18.0, false, false, None),
  ("act.item.drop", Item, 3, 0, -23.0, 1.5, 70.0, 80, 2, 3, false, 2.0, 24.0, false, false, None),
  ("act.item.pickup", Item, 4, 5, -22.0, 1.5, 100.0, 80, 2, 3, false, 2.0, 24.0, false, false, None),
  ("act.lamp.off", World, 2, 0, -24.0, 1.0, 150.0, 40, 3, 4, true, 2.5, 18.0, false, false, None),
  ("act.lamp.on", World, 2, 0, -22.0, 1.0, 150.0, 40, 3, 4, true, 2.5, 18.0, false, false, None),
  ("act.land.hard", Footstep, 3, 2, -18.0, 2.0, 50.0, 400, 1, 6, false, 2.0, 24.0, false, true, None),
  ("act.land.soft", Footstep, 3, 0, -21.0, 2.0, 90.0, 250, 1, 4, false, 2.0, 24.0, false, true, None),
  ("act.mine.crystal_break", Mining, 3, 5, -19.0, 1.5, 120.0, 0, 2, 6, false, 2.0, 24.0, false, true, None),
  ("act.mine.crystal_hit", Mining, 5, 1, -20.0, 1.5, 150.0, 0, 2, 5, false, 2.0, 24.0, false, true, Some("mine_crystal")),
  ("act.mine.earth_break", Mining, 3, 2, -19.0, 1.5, 60.0, 0, 2, 6, false, 2.0, 24.0, false, true, None),
  ("act.mine.earth_hit", Mining, 4, 0, -20.0, 1.5, 70.0, 0, 2, 5, false, 2.0, 24.0, false, true, None),
  ("act.mine.leaves_break", Mining, 3, 0, -21.0, 1.5, 60.0, 0, 2, 6, false, 2.0, 24.0, false, true, None),
  ("act.mine.leaves_hit", Mining, 3, 0, -22.0, 1.5, 70.0, 0, 2, 5, false, 2.0, 24.0, false, true, None),
  ("act.mine.ore_hit", Mining, 2, 3, -19.0, 1.5, 90.0, 0, 2, 5, false, 2.0, 24.0, false, true, None),
  ("act.mine.stone_break", Mining, 3, 7, -18.0, 1.5, 60.0, 0, 2, 6, false, 2.0, 24.0, false, true, None),
  ("act.mine.stone_hit", Mining, 5, 31, -19.0, 1.5, 70.0, 0, 2, 5, false, 2.0, 24.0, false, true, Some("mine_stone")),
  ("act.mine.wood_break", Mining, 3, 6, -18.0, 1.5, 60.0, 0, 2, 6, false, 2.0, 24.0, false, true, None),
  ("act.mine.wood_hit", Mining, 5, 6, -19.0, 1.5, 70.0, 0, 2, 5, false, 2.0, 24.0, false, true, Some("mine_wood")),
  ("act.moonlit_door.close", World, 1, 0, -20.0, 1.0, 60.0, 400, 2, 4, true, 3.0, 22.0, false, false, None),
  ("act.moonlit_door.open", World, 2, 0, -20.0, 1.0, 40.0, 400, 2, 4, true, 3.0, 22.0, false, false, None),
  ("act.place.crystal", Building, 3, 0, -21.0, 1.5, 120.0, 60, 2, 4, false, 2.0, 24.0, false, false, None),
  ("act.place.earth", Building, 3, 1, -21.0, 1.5, 60.0, 60, 2, 4, false, 2.0, 24.0, false, false, None),
  ("act.place.soft", Building, 3, 0, -23.0, 1.5, 60.0, 60, 2, 4, false, 2.0, 24.0, false, false, None),
  ("act.place.stone", Building, 3, 4, -20.0, 1.5, 60.0, 60, 2, 4, false, 2.0, 24.0, false, false, Some("place_block")),
  ("act.place.wood", Building, 3, 7, -20.0, 1.5, 60.0, 60, 2, 4, false, 2.0, 24.0, false, false, None),
  ("act.player.death_fall", Survival, 1, 0, -20.0, 0.5, 30.0, 3000, 1, 9, false, 2.0, 24.0, false, false, None),
  ("act.player.hurt", Combat, 4, 2, -17.0, 1.5, 60.0, 0, 1, 8, false, 2.0, 24.0, false, true, Some("hurt_impact")),
  ("act.player.low_health", Survival, 1, 0, -27.0, 1.0, 30.0, 2400, 1, 4, false, 2.0, 24.0, false, false, None),
  ("act.smelt.done", Crafting, 1, 0, -22.0, 1.0, 80.0, 4000, 1, 5, true, 2.5, 14.0, false, false, None),
  ("act.smelt.furnace_open", Crafting, 1, 0, -22.0, 1.5, 80.0, 250, 1, 5, false, 2.0, 24.0, false, false, None),
  ("act.smelt.ignite", Crafting, 2, 3, -18.0, 1.0, 40.0, 1500, 1, 5, false, 2.5, 16.0, false, false, Some("smelt_fire")),
  ("act.step.crystal", Footstep, 4, 0, -23.0, 2.0, 120.0, 0, 2, 3, false, 2.0, 24.0, false, true, None),
  ("act.step.dirt", Footstep, 4, 4, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, None),
  ("act.step.grass", Footstep, 5, 0, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, Some("step_grass")),
  ("act.step.leaves", Footstep, 4, 4, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, None),
  ("act.step.moonsteel", Footstep, 2, 1, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, None),
  ("act.step.sand", Footstep, 4, 0, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, Some("step_sand")),
  ("act.step.snow", Footstep, 4, 0, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, None),
  ("act.step.stone", Footstep, 5, 6, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, Some("step_stone")),
  ("act.step.water_wade", Footstep, 4, 0, -22.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, Some("step_water")),
  ("act.step.wood", Footstep, 4, 15, -23.0, 2.0, 90.0, 0, 2, 3, false, 2.0, 24.0, false, true, None),
  ("act.tool.break", Item, 2, 2, -18.0, 1.5, 50.0, 500, 1, 7, false, 2.0, 24.0, false, false, None),
  ("act.tool.swing_moonsteel", Combat, 2, 0, -21.0, 1.5, 80.0, 0, 1, 6, false, 2.0, 24.0, false, true, None),
  ("act.tool.swing_silverfire", Combat, 2, 0, -21.0, 1.5, 80.0, 0, 1, 6, false, 2.0, 24.0, false, true, None),
  ("act.tool.swing_stone", Combat, 2, 0, -21.0, 1.5, 80.0, 0, 1, 6, false, 2.0, 24.0, false, true, None),
  ("act.tool.swing_wood", Combat, 2, 0, -22.0, 1.5, 80.0, 0, 1, 6, false, 2.0, 24.0, false, true, None),
  ("amb.bed.cave_depths", Ambience, 1, 0, -28.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, Some("amb_cave_depths")),
  ("amb.bed.moonmeadow", Ambience, 1, 0, -27.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, Some("amb_wind_meadow")),
  ("amb.bed.silverpine", Ambience, 1, 0, -27.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, None),
  ("amb.bed.starlight_canyon", Ambience, 1, 0, -28.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, None),
  ("amb.crystal.ping", Ambience, 2, 0, -28.0, 2.5, 250.0, 35000, 1, 2, true, 2.0, 14.0, false, false, None),
  ("amb.crystal.resonance_bed", Ambience, 1, 0, -33.0, 0.0, 20.0, 0, 1, 2, true, 1.5, 10.0, true, false, None),
  ("amb.emitter.cave_drip", Ambience, 3, 0, -27.0, 2.5, 200.0, 15000, 1, 2, true, 3.0, 20.0, false, false, None),
  ("amb.emitter.crickets", Ambience, 2, 0, -28.0, 2.5, 100.0, 45000, 1, 2, true, 4.0, 24.0, false, false, None),
  ("amb.emitter.leaves_rustle", Ambience, 2, 0, -27.0, 2.5, 150.0, 30000, 1, 2, true, 3.0, 16.0, false, false, None),
  ("amb.emitter.owl_far", Ambience, 2, 0, -26.0, 2.5, 60.0, 90000, 1, 2, true, 8.0, 64.0, false, false, None),
  ("amb.emitter.wind_chimes", Ambience, 2, 0, -27.0, 2.5, 80.0, 120000, 1, 2, true, 6.0, 40.0, false, false, None),
  ("amb.emitter.wind_gust", Ambience, 2, 0, -25.0, 3.0, 150.0, 40000, 1, 2, false, 6.0, 48.0, false, false, None),
  ("amb.horizon.far_air", Ambience, 1, 0, -28.0, 2.5, 100.0, 180000, 1, 2, false, 6.0, 48.0, false, false, None),
  ("amb.layer.day", Ambience, 1, 0, -30.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, None),
  ("amb.moonglow.catchup", World, 2, 0, -23.0, 1.5, 100.0, 4000, 1, 4, true, 2.0, 16.0, false, false, None),
  ("amb.moonglow.lunar_shimmer", Ambience, 1, 0, -34.0, 0.0, 15.0, 0, 1, 1, true, 1.5, 10.0, true, false, None),
  ("amb.moonglow.orbit_pass", Vfx, 3, 0, -28.0, 2.5, 150.0, 20000, 1, 1, true, 1.0, 6.0, false, false, None),
  ("amb.moonglow.solar_shimmer", Ambience, 1, 0, -34.0, 0.0, 15.0, 0, 1, 1, true, 1.5, 10.0, true, false, None),
  ("amb.moonglow.spawn", World, 2, 0, -22.0, 1.0, 40.0, 0, 1, 5, true, 2.0, 16.0, false, false, None),
  ("amb.motes.twinkle", Vfx, 2, 0, -30.0, 2.5, 200.0, 25000, 1, 1, true, 2.0, 8.0, false, false, None),
  ("amb.phase.bright_moon", Ambience, 1, 0, -32.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, None),
  ("amb.phase.dark_moon", Ambience, 1, 0, -32.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, None),
  ("amb.shrine.hum", Ambience, 1, 0, -29.0, 0.0, 10.0, 0, 1, 2, true, 3.5, 28.0, true, false, Some("amb_shrine_hum")),
  ("amb.water.river", Ambience, 1, 0, -26.0, 0.0, 0.0, 0, 1, 2, true, 3.0, 16.0, true, false, None),
  ("amb.weather.rain", Ambience, 1, 0, -26.0, 0.0, 0.0, 0, 1, 2, false, 2.0, 24.0, true, false, None),
  ("dir.stinger.dawn", Stinger, 1, 0, -24.0, 0.0, 0.0, 30000, 1, 8, false, 2.0, 24.0, false, false, None),
  ("dir.stinger.death", Stinger, 1, 0, -19.0, 0.0, 0.0, 3000, 1, 9, false, 2.0, 24.0, false, false, None),
  ("dir.stinger.dusk", Stinger, 1, 0, -23.0, 0.0, 0.0, 30000, 1, 8, false, 2.0, 24.0, false, false, None),
  ("dir.stinger.full_moon", Stinger, 1, 0, -21.0, 0.0, 0.0, 60000, 1, 8, false, 2.0, 24.0, false, false, None),
  ("dir.stinger.new_moon", Stinger, 1, 0, -23.0, 0.0, 0.0, 60000, 1, 8, false, 2.0, 24.0, false, false, None),
  ("dir.stinger.phase_change", Stinger, 1, 0, -23.0, 0.0, 0.0, 30000, 1, 7, false, 2.0, 24.0, false, false, None),
  ("dir.stinger.respawn", Stinger, 1, 0, -22.0, 0.0, 0.0, 3000, 1, 8, false, 2.0, 24.0, false, false, None),
  ("dir.ui.achievement", Stinger, 1, 0, -20.0, 0.0, 0.0, 8000, 1, 8, false, 2.0, 24.0, false, false, None),
  ("dir.ui.click", Ui, 4, 0, -26.0, 0.5, 20.0, 45, 2, 3, false, 2.0, 24.0, false, false, Some("ui_click")),
  ("dir.ui.craft_success", Crafting, 3, 0, -22.0, 0.5, 25.0, 180, 1, 4, false, 2.0, 24.0, false, false, None),
  ("dir.ui.error", Ui, 2, 0, -24.0, 0.5, 15.0, 600, 1, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.hover", Ui, 2, 0, -32.0, 0.0, 15.0, 90, 1, 1, false, 2.0, 24.0, false, false, None),
  ("dir.ui.inventory_close", Ui, 2, 0, -26.0, 0.5, 20.0, 150, 1, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.inventory_open", Ui, 2, 0, -25.0, 0.5, 20.0, 150, 1, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.item_pick", Ui, 3, 0, -27.0, 1.0, 40.0, 35, 2, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.item_place", Ui, 3, 0, -27.0, 1.0, 40.0, 35, 2, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.menu_close", Ui, 1, 0, -26.0, 0.0, 0.0, 300, 1, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.menu_open", Ui, 1, 1, -25.0, 0.0, 0.0, 300, 1, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.slot_select", Ui, 3, 0, -27.0, 0.5, 30.0, 70, 1, 2, false, 2.0, 24.0, false, false, None),
  ("dir.ui.toast", Ui, 2, 0, -27.0, 0.5, 30.0, 1500, 1, 2, false, 2.0, 24.0, false, false, None),
  ("dir.ui.toggle", Ui, 2, 0, -27.0, 0.5, 20.0, 80, 1, 3, false, 2.0, 24.0, false, false, None),
  ("dir.ui.unlock", Ui, 2, 0, -21.0, 0.0, 0.0, 2500, 1, 6, false, 2.0, 24.0, false, false, None),
  ("fx.combat.contact", Combat, 5, 22, -17.0, 0.8, 65.0, 0, 2, 9, false, 2.0, 18.0, false, true, None),
  ("fx.combat.critical", Combat, 4, 2, -17.0, 0.6, 45.0, 0, 2, 10, false, 2.0, 18.0, false, true, None),
  ("fx.combat.glance", Combat, 5, 0, -20.0, 1.0, 80.0, 0, 2, 9, false, 2.0, 18.0, false, true, Some("combat_glance")),
  ("fx.combat.hand_swing", Combat, 4, 6, -21.0, 0.9, 75.0, 0, 2, 9, false, 2.0, 18.0, false, true, None),
  ("fx.combat.tool_swing", Combat, 4, 0, -21.0, 0.8, 55.0, 0, 2, 9, false, 2.0, 18.0, false, true, None),
  ("fx.combat.weapon_swing", Combat, 5, 0, -20.0, 0.9, 65.0, 0, 2, 9, false, 2.0, 18.0, false, true, Some("combat_swing")),
  ("fx.crystal.pulse", Vfx, 4, 0, -25.0, 1.0, 52.0, 2400, 1, 4, true, 2.0, 19.0, false, false, None),
  ("fx.debris.settle", Vfx, 5, 0, -28.0, 1.3, 95.0, 650, 1, 2, true, 1.5, 12.0, false, false, None),
  ("fx.item.pickup_sparkle", Item, 4, 0, -24.0, 1.0, 85.0, 320, 1, 4, false, 2.0, 12.0, false, false, None),
  ("fx.item.tier_bloom", Item, 3, 0, -21.0, 0.6, 35.0, 1200, 1, 6, false, 2.0, 12.0, false, false, None),
  ("fx.lunar.cast", Vfx, 4, 0, -21.0, 0.8, 48.0, 0, 2, 7, false, 2.0, 22.0, false, false, None),
  ("fx.lunar.impact", Vfx, 4, 0, -19.0, 0.9, 58.0, 0, 2, 7, true, 2.0, 24.0, false, false, None),
  ("fx.shrine.beacon", Vfx, 3, 4, -23.0, 0.7, 32.0, 10000, 1, 4, true, 3.0, 28.0, false, false, None),
  ("fx.solar.cast", Vfx, 4, 0, -21.0, 0.85, 60.0, 0, 2, 7, false, 2.0, 22.0, false, false, None),
  ("fx.solar.impact", Vfx, 4, 13, -19.0, 0.9, 65.0, 0, 2, 7, true, 2.0, 24.0, false, false, None),
  ("fx.water.entry", Vfx, 5, 20, -20.0, 1.1, 85.0, 280, 1, 6, false, 2.0, 16.0, false, false, Some("splash_water")),
  ("fx.water.remote_splash", Vfx, 4, 0, -24.0, 1.3, 85.0, 450, 2, 3, true, 2.0, 17.0, false, false, None),
  ("mob.astrolabe_custodian.death", Creature, 2, 0, -24.0, 1.2, 42.0, 0, 2, 6, true, 2.0, 19.0, false, false, None),
  ("mob.astrolabe_custodian.hurt", Creature, 3, 0, -23.0, 1.2, 42.0, 650, 2, 5, true, 2.0, 19.0, false, false, None),
  ("mob.astrolabe_custodian.idle", Creature, 3, 0, -27.0, 1.2, 42.0, 23500, 1, 1, true, 2.0, 19.0, false, false, None),
  ("mob.astrolabe_custodian.move", Creature, 4, 0, -28.0, 1.2, 65.0, 550, 1, 2, true, 2.0, 19.0, false, false, None),
  ("mob.astrolabe_custodian.notice", Creature, 3, 0, -25.0, 1.2, 42.0, 5300, 2, 3, true, 2.0, 19.0, false, false, None),
  ("mob.astrolabe_custodian.rest", Creature, 2, 0, -27.0, 1.2, 42.0, 1900, 2, 1, true, 2.0, 19.0, false, false, None),
  ("mob.astrolabe_custodian.ward_telegraph", Creature, 3, 3, -21.0, 0.65, 25.0, 700, 2, 7, true, 2.0, 19.0, false, false, None),
  ("mob.glintback_skink.attack", Creature, 4, 0, -26.0, 0.65, 25.0, 700, 2, 7, true, 1.0, 9.0, false, false, None),
  ("mob.glintback_skink.death", Creature, 2, 0, -29.0, 1.2, 42.0, 0, 2, 6, true, 1.0, 9.0, false, false, None),
  ("mob.glintback_skink.hurt", Creature, 3, 0, -28.0, 1.2, 42.0, 650, 2, 5, true, 1.0, 9.0, false, false, None),
  ("mob.glintback_skink.idle", Creature, 3, 0, -32.0, 1.2, 42.0, 24500, 1, 1, true, 1.0, 9.0, false, false, None),
  ("mob.glintback_skink.move", Creature, 4, 0, -33.0, 1.2, 65.0, 550, 1, 2, true, 1.0, 9.0, false, false, None),
  ("mob.glintback_skink.notice", Creature, 3, 0, -30.0, 1.2, 42.0, 5300, 2, 3, true, 1.0, 9.0, false, false, None),
  ("mob.glowsheep.death", Creature, 2, 0, -25.0, 1.2, 42.0, 0, 2, 6, true, 1.3, 16.0, false, false, None),
  ("mob.glowsheep.flee_telegraph", Creature, 3, 0, -26.0, 1.2, 42.0, 700, 2, 5, true, 1.3, 16.0, false, false, None),
  ("mob.glowsheep.hurt", Creature, 3, 0, -24.0, 1.2, 42.0, 650, 2, 5, true, 1.3, 16.0, false, false, None),
  ("mob.glowsheep.idle", Creature, 3, 0, -28.0, 1.2, 42.0, 20500, 1, 1, true, 1.3, 16.0, false, false, None),
  ("mob.glowsheep.move", Creature, 4, 0, -29.0, 1.2, 65.0, 550, 1, 2, true, 1.3, 16.0, false, false, None),
  ("mob.glowsheep.notice", Creature, 3, 0, -26.0, 1.2, 42.0, 5300, 2, 3, true, 1.3, 16.0, false, false, None),
  ("mob.lanternfin.death", Creature, 2, 0, -30.0, 1.2, 42.0, 0, 1, 6, true, 1.0, 8.0, false, false, None),
  ("mob.lanternfin.flee_telegraph", Creature, 3, 0, -31.0, 1.2, 42.0, 700, 1, 5, true, 1.0, 8.0, false, false, None),
  ("mob.lanternfin.hurt", Creature, 3, 0, -29.0, 1.2, 42.0, 650, 1, 5, true, 1.0, 8.0, false, false, None),
  ("mob.lanternfin.idle", Creature, 3, 0, -33.0, 1.2, 42.0, 30000, 1, 1, true, 1.0, 8.0, false, false, None),
  ("mob.lanternfin.move", Creature, 4, 0, -34.0, 1.2, 65.0, 1800, 1, 2, true, 1.0, 8.0, false, false, None),
  ("mob.lanternfin.notice", Creature, 3, 2, -31.0, 1.2, 42.0, 5300, 1, 3, true, 1.0, 8.0, false, false, None),
  ("mob.moonwisp.death", Creature, 2, 0, -28.0, 1.2, 42.0, 0, 2, 6, true, 1.1, 12.0, false, false, None),
  ("mob.moonwisp.flee_telegraph", Creature, 3, 0, -29.0, 1.2, 42.0, 700, 2, 5, true, 1.1, 12.0, false, false, None),
  ("mob.moonwisp.hurt", Creature, 3, 0, -27.0, 1.2, 42.0, 650, 2, 5, true, 1.1, 12.0, false, false, None),
  ("mob.moonwisp.idle", Creature, 3, 0, -31.0, 1.2, 42.0, 24000, 1, 1, true, 1.1, 12.0, false, false, None),
  ("mob.moonwisp.move", Creature, 3, 0, -32.0, 1.2, 65.0, 2200, 1, 2, true, 1.1, 12.0, false, false, None),
  ("mob.moonwisp.notice", Creature, 3, 0, -29.0, 1.2, 42.0, 5300, 2, 3, true, 1.1, 12.0, false, false, None),
  ("mob.nightvigil_owl.alarm", Creature, 3, 0, -22.0, 0.65, 25.0, 4800, 2, 8, true, 1.6, 25.0, false, false, None),
  ("mob.nightvigil_owl.death", Creature, 2, 0, -25.0, 1.2, 42.0, 0, 2, 6, true, 1.6, 19.0, false, false, None),
  ("mob.nightvigil_owl.hurt", Creature, 3, 0, -24.0, 1.2, 42.0, 650, 2, 5, true, 1.6, 19.0, false, false, None),
  ("mob.nightvigil_owl.idle", Creature, 3, 0, -28.0, 1.2, 42.0, 32000, 1, 1, true, 1.6, 19.0, false, false, None),
  ("mob.nightvigil_owl.land", Creature, 3, 0, -28.0, 1.2, 42.0, 1900, 2, 1, true, 1.6, 19.0, false, false, None),
  ("mob.nightvigil_owl.move", Creature, 4, 0, -29.0, 1.2, 65.0, 1100, 1, 2, true, 1.6, 19.0, false, false, None),
  ("mob.nightvigil_owl.notice", Creature, 3, 0, -26.0, 1.2, 42.0, 5300, 2, 3, true, 1.6, 19.0, false, false, None),
  ("mob.petalhare.death", Creature, 2, 0, -29.0, 1.2, 42.0, 0, 2, 6, true, 1.0, 9.0, false, false, None),
  ("mob.petalhare.flee_telegraph", Creature, 3, 0, -30.0, 1.2, 42.0, 700, 2, 5, true, 1.0, 9.0, false, false, None),
  ("mob.petalhare.hurt", Creature, 3, 0, -28.0, 1.2, 42.0, 650, 2, 5, true, 1.0, 9.0, false, false, None),
  ("mob.petalhare.idle", Creature, 3, 0, -32.0, 1.2, 42.0, 25000, 1, 1, true, 1.0, 9.0, false, false, None),
  ("mob.petalhare.move", Creature, 4, 0, -33.0, 1.2, 65.0, 550, 1, 2, true, 1.0, 9.0, false, false, None),
  ("mob.petalhare.notice", Creature, 3, 0, -30.0, 1.2, 42.0, 5300, 2, 3, true, 1.0, 9.0, false, false, None),
  ("mob.pinehorn.death", Creature, 2, 0, -24.0, 1.2, 42.0, 0, 2, 6, true, 1.8, 17.0, false, false, None),
  ("mob.pinehorn.flee_telegraph", Creature, 3, 0, -25.0, 1.2, 42.0, 700, 2, 5, true, 1.8, 17.0, false, false, None),
  ("mob.pinehorn.hurt", Creature, 3, 0, -23.0, 1.2, 42.0, 650, 2, 5, true, 1.8, 17.0, false, false, None),
  ("mob.pinehorn.idle", Creature, 3, 0, -27.0, 1.2, 42.0, 22000, 1, 1, true, 1.8, 17.0, false, false, None),
  ("mob.pinehorn.move", Creature, 4, 0, -28.0, 1.2, 65.0, 550, 1, 2, true, 1.8, 17.0, false, false, None),
  ("mob.pinehorn.notice", Creature, 3, 0, -25.0, 1.2, 42.0, 5300, 2, 3, true, 1.8, 17.0, false, false, None),
  ("mob.shadowstalker.attack", Creature, 3, 3, -21.0, 0.65, 25.0, 700, 2, 7, true, 2.0, 19.0, false, false, Some("mob_stalker")),
  ("mob.shadowstalker.death", Creature, 2, 0, -24.0, 1.2, 42.0, 0, 2, 6, true, 2.0, 19.0, false, false, None),
  ("mob.shadowstalker.hurt", Creature, 3, 0, -23.0, 1.2, 42.0, 650, 2, 5, true, 2.0, 19.0, false, false, None),
  ("mob.shadowstalker.idle", Creature, 3, 0, -27.0, 1.2, 42.0, 26000, 1, 1, true, 2.0, 19.0, false, false, None),
  ("mob.shadowstalker.move", Creature, 4, 0, -28.0, 1.2, 65.0, 550, 1, 2, true, 2.0, 19.0, false, false, None),
  ("mob.shadowstalker.notice", Creature, 3, 0, -25.0, 1.2, 42.0, 5300, 2, 3, true, 2.0, 19.0, false, false, None),
  ("mob.shadowstalker.telegraph", Creature, 3, 0, -18.0, 0.35, 10.0, 0, 2, 10, true, 2.0, 26.0, false, true, Some("stalker_telegraph")),
  ("mob.silverwolf.death", Creature, 2, 0, -25.0, 1.2, 42.0, 0, 2, 6, true, 1.6, 16.0, false, false, None),
  ("mob.silverwolf.hurt", Creature, 3, 0, -24.0, 1.2, 42.0, 650, 2, 5, true, 1.6, 16.0, false, false, None),
  ("mob.silverwolf.idle", Creature, 3, 0, -28.0, 1.2, 42.0, 23000, 1, 1, true, 1.6, 16.0, false, false, None),
  ("mob.silverwolf.move", Creature, 4, 0, -29.0, 1.2, 65.0, 550, 1, 2, true, 1.6, 16.0, false, false, None),
  ("mob.silverwolf.notice", Creature, 3, 0, -26.0, 1.2, 42.0, 5300, 2, 3, true, 1.6, 16.0, false, false, None),
  ("mob.silverwolf.telegraph", Creature, 3, 0, -26.0, 1.2, 42.0, 700, 2, 5, true, 1.6, 16.0, false, false, None),
  ("mob.umbraslime_large.attack", Creature, 4, 0, -21.0, 0.65, 25.0, 700, 2, 7, true, 1.8, 17.0, false, false, Some("mob_slime")),
  ("mob.umbraslime_large.death", Creature, 2, 0, -24.0, 1.2, 42.0, 0, 2, 6, true, 1.8, 17.0, false, false, None),
  ("mob.umbraslime_large.hurt", Creature, 3, 2, -23.0, 1.2, 42.0, 650, 2, 5, true, 1.8, 17.0, false, false, None),
  ("mob.umbraslime_large.idle", Creature, 3, 0, -27.0, 1.2, 42.0, 18500, 1, 1, true, 1.8, 17.0, false, false, None),
  ("mob.umbraslime_large.move", Creature, 4, 0, -28.0, 1.2, 65.0, 800, 1, 2, true, 1.8, 17.0, false, false, None),
  ("mob.umbraslime_large.notice", Creature, 3, 0, -25.0, 1.2, 42.0, 5300, 2, 3, true, 1.8, 17.0, false, false, None),
  ("mob.umbraslime_large.split", Creature, 3, 0, -24.0, 1.2, 42.0, 0, 2, 6, true, 1.8, 17.0, false, false, None),
  ("mob.umbraslime_small.attack", Creature, 4, 0, -24.0, 0.65, 25.0, 700, 2, 7, true, 1.2, 12.0, false, false, None),
  ("mob.umbraslime_small.death", Creature, 2, 0, -27.0, 1.2, 42.0, 0, 2, 6, true, 1.2, 12.0, false, false, None),
  ("mob.umbraslime_small.hurt", Creature, 3, 0, -26.0, 1.2, 42.0, 650, 2, 5, true, 1.2, 12.0, false, false, None),
  ("mob.umbraslime_small.idle", Creature, 3, 0, -30.0, 1.2, 42.0, 21000, 1, 1, true, 1.2, 12.0, false, false, None),
  ("mob.umbraslime_small.move", Creature, 4, 0, -31.0, 1.2, 65.0, 800, 1, 2, true, 1.2, 12.0, false, false, None),
  ("mob.umbraslime_small.notice", Creature, 3, 0, -28.0, 1.2, 42.0, 5300, 2, 3, true, 1.2, 12.0, false, false, None),
  ]
  for row in rows {
    let (
      cue_id,
      category,
      variant_count,
      flagged_variant_mask,
      target_lufs,
      gain_jitter_db,
      pitch_jitter_cents,
      cooldown_ms,
      max_voices,
      priority,
      spatial,
      ref_distance,
      max_distance,
      looping,
      duck_eligible,
      replaces_v2,
    ) = row
    cat.register({
      cue_id,
      category,
      variant_count,
      flagged_variant_mask,
      target_lufs,
      gain_jitter_db,
      pitch_jitter_cents,
      cooldown_ms,
      max_voices,
      priority,
      spatial,
      ref_distance,
      max_distance,
      looping,
      duck_eligible,
      replaces_v2,
    })
  }
  cat
}

///|
pub fn SfxV3Catalog::cue_count(self : SfxV3Catalog) -> Int32 {
  self.specs.length().to_int()
}

///|
pub fn SfxV3Catalog::total_variant_count(self : SfxV3Catalog) -> Int32 {
  let mut total : Int32 = 0
  for _, spec in self.specs {
    total = total + spec.variant_count
  }
  total
}

///|
pub fn SfxV3Catalog::flagged_take_count(self : SfxV3Catalog) -> Int32 {
  let mut total : Int32 = 0
  for _, spec in self.specs {
    let mut i : Int32 = 0
    while i < spec.variant_count {
      if sfx_v3_variant_is_flagged(spec.flagged_variant_mask, i) {
        total = total + 1
      }
      i = i + 1
    }
  }
  total
}

///|
pub fn SfxV3Catalog::category_cue_count(
  self : SfxV3Catalog,
  category : SfxV3Category,
) -> Int32 {
  let mut count : Int32 = 0
  for _, spec in self.specs {
    if spec.category == category {
      count = count + 1
    }
  }
  count
}

///|
pub fn SfxV3Catalog::lookup(self : SfxV3Catalog, id : String) -> SfxV3CueSpec? {
  let canonical = sfx_v3_resolve_alias(id)
  self.specs.get(canonical)
}

///|
pub fn SfxV3Catalog::route_creature(
  self : SfxV3Catalog,
  species : CreatureSpecies,
  action : CreatureAction,
) -> SfxV3CueSpec? {
  self.specs.get(sfx_v3_creature_cue_id(species, action))
}

///|
pub fn SfxV3Catalog::route_event(
  self : SfxV3Catalog,
  event : SfxV3GameplayEvent,
) -> SfxV3CueSpec? {
  self.specs.get(sfx_v3_route_event(event))
}

///|
pub fn SfxV3Catalog::resolve_v2_replacement(
  self : SfxV3Catalog,
  legacy_v2_id : String,
) -> String? {
  self.replaces_v2.get(legacy_v2_id)
}

///|
pub fn SfxV3Catalog::active_voices_for_cue(
  self : SfxV3Catalog,
  id : String,
) -> Int32 {
  let canonical = sfx_v3_resolve_alias(id)
  self.active_by_cue.get(canonical).unwrap_or(0)
}

///|
pub fn SfxV3Catalog::active_voices_for_category(
  self : SfxV3Catalog,
  category : SfxV3Category,
) -> Int32 {
  self.active_by_cat.get(sfx_v3_category_name(category)).unwrap_or(0)
}

///|
/// Evaluates cooldown, per-cue/category polyphony budget, and selects the next
/// unflagged-preferred non-repeating variant index for the resolved cue.
pub fn SfxV3Catalog::request_play(
  self : SfxV3Catalog,
  id : String,
  now_ms : Double,
) -> SfxV3PlayDecision {
  let canonical = sfx_v3_resolve_alias(id)
  let spec = match self.specs.get(canonical) {
    Some(s) => s
    None => return UnknownCue
  }
  if spec.cooldown_ms > 0 {
    match self.last_played_ms.get(canonical) {
      Some(prev_ms) =>
        if now_ms - prev_ms < spec.cooldown_ms.to_double() {
          return SkipCooldown
        }
      None => ()
    }
  }
  let cue_active = self.active_by_cue.get(canonical).unwrap_or(0)
  let cat_key = sfx_v3_category_name(spec.category)
  let cat_active = self.active_by_cat.get(cat_key).unwrap_or(0)
  let cat_budget = sfx_v3_category_budget(spec.category)
  let cue_limit = if spec.max_voices > 0 { spec.max_voices } else { 1 }
  if cue_active >= cue_limit || cat_active >= cat_budget.max_voices {
    return SkipPolyphony
  }
  let last_idx = self.last_variant.get(canonical).unwrap_or(-1)
  let cursor = self.rr_cursor.get(canonical).unwrap_or(0)
  let (chosen, next_cursor) = sfx_v3_next_preferred_variant(
    spec.variant_count,
    spec.flagged_variant_mask,
    cursor,
    last_idx,
  )
  self.last_variant[canonical] = chosen
  self.rr_cursor[canonical] = next_cursor
  self.last_played_ms[canonical] = now_ms
  self.active_by_cue[canonical] = cue_active + 1
  self.active_by_cat[cat_key] = cat_active + 1
  Admit(chosen)
}

///|
pub fn SfxV3Catalog::release_voice(self : SfxV3Catalog, id : String) -> Unit {
  let canonical = sfx_v3_resolve_alias(id)
  let spec = match self.specs.get(canonical) {
    Some(s) => s
    None => return
  }
  let cue_active = self.active_by_cue.get(canonical).unwrap_or(0)
  if cue_active > 0 {
    self.active_by_cue[canonical] = cue_active - 1
  }
  let cat_key = sfx_v3_category_name(spec.category)
  let cat_active = self.active_by_cat.get(cat_key).unwrap_or(0)
  if cat_active > 0 {
    self.active_by_cat[cat_key] = cat_active - 1
  }
}
