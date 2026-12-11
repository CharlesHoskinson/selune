///|
/// Whitebox tests for SeluneCraft v3 Mastered SFX Catalog:
/// - Complete 206-cue / 554-variant taxonomy across 13 categories & 12 species
/// - Non-repeating round-robin variant selection
/// - Per-cue and per-category cooldown & polyphony budget enforcement
/// - Moonglow, Forge, Conduit, Environment, UI, and Creature cue routing

///|
test "SC3-SFX-001: v3 catalog registers exact 206 cues, 554 variants, 13 categories, and 23 v2 replacements" {
  let cat = SfxV3Catalog::new()
  assert_eq(cat.cue_count(), SFX_V3_TOTAL_CUES)
  assert_eq(cat.total_variant_count(), SFX_V3_TOTAL_VARIANTS)

  // Verify exact per-category distribution summing to 206
  assert_eq(cat.category_cue_count(Ui), 13)
  assert_eq(cat.category_cue_count(Stinger), 8)
  assert_eq(cat.category_cue_count(Footstep), 12)
  assert_eq(cat.category_cue_count(Mining), 11)
  assert_eq(cat.category_cue_count(Building), 6)
  assert_eq(cat.category_cue_count(Crafting), 12)
  assert_eq(cat.category_cue_count(Item), 7)
  assert_eq(cat.category_cue_count(Survival), 4)
  assert_eq(cat.category_cue_count(Combat), 11)
  assert_eq(cat.category_cue_count(World), 12)
  assert_eq(cat.category_cue_count(Ambience), 23)
  assert_eq(cat.category_cue_count(Vfx), 11)
  assert_eq(cat.category_cue_count(Creature), 76)

  // Verify category round-trip naming & budgets
  let all_cats : Array[SfxV3Category] = [
    Ui,
    Stinger,
    Footstep,
    Mining,
    Building,
    Crafting,
    Item,
    Survival,
    Combat,
    World,
    Ambience,
    Vfx,
    Creature,
  ]
  assert_eq(all_cats.length(), SFX_V3_TOTAL_CATEGORIES.to_int())
  for c in all_cats {
    let name = sfx_v3_category_name(c)
    assert_eq(sfx_v3_category_from_name(name), Some(c))
    let b = sfx_v3_category_budget(c)
    assert_eq(b.category, c)
    assert_true(b.max_voices >= 1)
    assert_true(b.default_priority >= 1)
  }
  assert_eq(sfx_v3_category_from_name("unknown_cat"), None)

  // Verify representative v2 -> v3 replacement mappings
  assert_eq(cat.resolve_v2_replacement("ui_click"), Some("dir.ui.click"))
  assert_eq(cat.resolve_v2_replacement("step_grass"), Some("act.step.grass"))
  assert_eq(
    cat.resolve_v2_replacement("mine_crystal"),
    Some("act.mine.crystal_hit"),
  )
  assert_eq(
    cat.resolve_v2_replacement("craft_anvil"),
    Some("act.craft.complete"),
  )
  assert_eq(
    cat.resolve_v2_replacement("combat_swing"),
    Some("fx.combat.weapon_swing"),
  )
  assert_eq(
    cat.resolve_v2_replacement("stalker_telegraph"),
    Some("mob.shadowstalker.telegraph"),
  )
}

///|
test "SC3-SFX-002: non-repeating round-robin variant selector never repeats consecutive takes" {
  // Pure selector invariants for N=1,2,3,4,5
  let (s1, c1) = sfx_v3_next_non_repeating_variant(1, 0, 0)
  assert_eq(s1, 0)
  assert_eq(c1, 0)

  // Multi-variant cues must never emit the same index twice in a row
  for n in [2, 3, 4, 5] {
    let mut cursor : Int32 = 0
    let mut last : Int32 = -1
    let mut i = 0
    while i < 12 {
      let (chosen, next_c) = sfx_v3_next_non_repeating_variant(n, cursor, last)
      assert_true(chosen >= 0 && chosen < n)
      if last >= 0 {
        assert_true(chosen != last)
      }
      last = chosen
      cursor = next_c
      i = i + 1
    }
  }

  // Stateful catalog round-robin on 5-variant cue `act.step.grass`
  let cat = SfxV3Catalog::new()
  let picks : Array[Int32] = []
  let mut t = 1000.0
  let mut step = 0
  while step < 7 {
    match cat.request_play("act.step.grass", t) {
      Admit(idx) => {
        picks.push(idx)
        cat.release_voice("act.step.grass")
      }
      _ => assert_true(false)
    }
    t = t + 100.0
    step = step + 1
  }
  assert_eq(picks, [0, 1, 2, 3, 4, 0, 1])
}

///|
test "SC3-SFX-003: category and per-cue cooldown and polyphony budgets are enforced" {
  let cat = SfxV3Catalog::new()

  // `dir.ui.click` has cooldown_ms=45, max_voices=2, category Ui max_voices=2
  assert_eq(cat.request_play("dir.ui.click", 1000.0), Admit(0))
  assert_eq(cat.active_voices_for_cue("dir.ui.click"), 1)
  assert_eq(cat.active_voices_for_category(Ui), 1)

  // Inside 45ms cooldown -> SkipCooldown
  assert_eq(cat.request_play("dir.ui.click", 1020.0), SkipCooldown)

  // After 45ms cooldown -> Admit second voice with distinct variant (1 != 0)
  assert_eq(cat.request_play("dir.ui.click", 1050.0), Admit(1))
  assert_eq(cat.active_voices_for_cue("dir.ui.click"), 2)
  assert_eq(cat.active_voices_for_category(Ui), 2)

  // Category Ui budget (2) & cue max_voices (2) saturated -> SkipPolyphony
  assert_eq(cat.request_play("dir.ui.click", 1120.0), SkipPolyphony)
  // Another Ui cue (`dir.ui.toggle`) also respects shared Ui category budget of 2
  assert_eq(cat.request_play("dir.ui.toggle", 1120.0), SkipPolyphony)

  // Releasing one voice unblocks the category budget
  cat.release_voice("dir.ui.click")
  assert_eq(cat.active_voices_for_cue("dir.ui.click"), 1)
  assert_eq(cat.active_voices_for_category(Ui), 1)
  assert_eq(cat.request_play("dir.ui.toggle", 1130.0), Admit(0))
  assert_eq(cat.active_voices_for_category(Ui), 2)

  // Unknown cue always returns UnknownCue
  assert_eq(cat.request_play("nonexistent.cue", 2000.0), UnknownCue)
}

///|
test "SC3-SFX-004: Moonglow, Forge, Conduit, Environment, and Creature cue routing & aliases" {
  let cat = SfxV3Catalog::new()

  // All 5 Moonglow cues exist and resolve via `moonglow.*` alias
  let moonglow_kinds : Array[MoonglowCueKind] = [
    Spawn,
    Catchup,
    OrbitPass,
    SolarShimmer,
    LunarShimmer,
  ]
  for k in moonglow_kinds {
    let id = sfx_v3_route_moonglow(k)
    assert_true(cat.lookup(id) is Some(_))
  }
  assert_eq(sfx_v3_resolve_alias("moonglow.spawn"), "amb.moonglow.spawn")
  assert_eq(
    sfx_v3_resolve_alias("moonglow.orbit_pass"),
    "amb.moonglow.orbit_pass",
  )
  assert_true(cat.lookup("moonglow.solar_shimmer") is Some(_))

  // All 5 Forge cues exist and resolve via `forge.*` alias
  let forge_kinds : Array[ForgeCueKind] = [
    Idle,
    Open,
    Ignite,
    Success,
    Blocked,
  ]
  for k in forge_kinds {
    let id = sfx_v3_route_forge(k)
    assert_true(cat.lookup(id) is Some(_))
  }
  assert_eq(sfx_v3_resolve_alias("forge.ignite"), "act.forge.ignite")
  assert_true(cat.lookup("forge.success") is Some(_))

  // All 6 Conduit cues exist and resolve via `conduit.*` alias
  let conduit_kinds : Array[ConduitCueKind] = [
    Place,
    SwitchOn,
    SwitchOff,
    PowerOn,
    PowerOff,
    WireHum,
  ]
  for k in conduit_kinds {
    let id = sfx_v3_route_conduit(k)
    assert_true(cat.lookup(id) is Some(_))
  }
  assert_eq(sfx_v3_resolve_alias("conduit.power_on"), "act.conduit.power_on")
  assert_true(cat.lookup("conduit.wire_hum") is Some(_))

  // Environment & UI shorthand aliases
  assert_eq(sfx_v3_resolve_alias("env.wind"), "amb.bed.moonmeadow")
  assert_eq(sfx_v3_resolve_alias("env.rain"), "amb.weather.rain")
  assert_eq(sfx_v3_resolve_alias("ui.click"), "dir.ui.click")
  assert_eq(sfx_v3_resolve_alias("stinger.full_moon"), "dir.stinger.full_moon")
  assert_true(cat.lookup("env.cave") is Some(_))
  assert_true(cat.lookup("env.shrine") is Some(_))

  // All 12 creature species route cleanly to mastered cues
  let all_species : Array[CreatureSpecies] = [
    AstrolabeCustodian,
    GlintbackSkink,
    Glowsheep,
    Lanternfin,
    Moonwisp,
    NightvigilOwl,
    Petalhare,
    Pinehorn,
    Shadowstalker,
    Silverwolf,
    UmbraslimeLarge,
    UmbraslimeSmall,
  ]
  assert_eq(all_species.length(), SFX_V3_TOTAL_SPECIES.to_int())
  for sp in all_species {
    assert_true(cat.route_creature(sp, Idle) is Some(_))
    assert_true(cat.route_creature(sp, Hurt) is Some(_))
    assert_true(cat.route_creature(sp, Death) is Some(_))
  }

  // Species-specific special actions
  assert_true(
    cat.route_creature(AstrolabeCustodian, WardTelegraph) is Some(_),
  )
  assert_true(cat.route_creature(UmbraslimeLarge, Split) is Some(_))
  assert_true(cat.route_creature(Shadowstalker, Telegraph) is Some(_))
  assert_true(cat.route_creature(Glowsheep, Split) is None)
}

///|
test "SC3-SFX-005: RC2 mix metadata, audition_flag unflagged preference, stalker_telegraph ducking, and zero ui_click boost" {
  let cat = SfxV3Catalog::new()

  // Exact post-RC11 re-master audition-flag count across all 554 takes (down from 65 -> 21)
  assert_eq(cat.flagged_take_count(), 21)

  // UI click has zero x1.45 boost and runtime trim cap <= 0.95
  assert_eq(sfx_v3_ui_click_gain_scale(), 1.0)
  assert_eq(sfx_v3_clamp_runtime_trim(1.45), 0.95)
  assert_eq(sfx_v3_clamp_runtime_trim(0.80), 0.80)
  assert_eq(sfx_v3_clamp_runtime_trim(0.0), 0.02)
  let ui_spec = cat.lookup("dir.ui.click").unwrap()
  assert_eq(ui_spec.target_lufs, -26.0)
  assert_eq(ui_spec.cooldown_ms, 45)
  assert_eq(ui_spec.max_voices, 2)
  assert_eq(ui_spec.priority, 3)
  assert_false(ui_spec.spatial)
  assert_false(ui_spec.duck_eligible)

  // Stalker telegraph is explicitly duck-eligible (both v3 and legacy ID) with exact spatial bounds
  assert_true(sfx_v3_is_duck_eligible(cat, "stalker_telegraph"))
  assert_true(sfx_v3_is_duck_eligible(cat, "mob.shadowstalker.telegraph"))
  let st_spec = cat.lookup("mob.shadowstalker.telegraph").unwrap()
  assert_true(st_spec.duck_eligible)
  assert_true(st_spec.spatial)
  assert_eq(st_spec.ref_distance, 2.0)
  assert_eq(st_spec.max_distance, 26.0)
  assert_eq(st_spec.priority, 10)
  assert_false(sfx_v3_is_duck_eligible(cat, "dir.ui.click"))

  // Partially flagged cue `act.item.pickup` (0:F, 1:OK, 2:F, 3:OK) MUST prefer unflagged takes 1 and 3 only
  let pickup_picks : Array[Int32] = []
  let mut t = 1000.0
  let mut i = 0
  while i < 4 {
    match cat.request_play("act.item.pickup", t) {
      Admit(idx) => {
        pickup_picks.push(idx)
        cat.release_voice("act.item.pickup")
      }
      _ => assert_true(false)
    }
    t = t + 200.0
    i = i + 1
  }
  assert_eq(pickup_picks, [1, 3, 1, 3])

  // Re-mastered `act.mine.stone_break` now has 2 clean unflagged takes (0:OK, 1:F, 2:OK)
  let break_picks : Array[Int32] = []
  let mut j = 0
  while j < 4 {
    match cat.request_play("act.mine.stone_break", t) {
      Admit(idx) => {
        break_picks.push(idx)
        cat.release_voice("act.mine.stone_break")
      }
      _ => assert_true(false)
    }
    t = t + 200.0
    j = j + 1
  }
  assert_eq(break_picks, [0, 2, 0, 2])

  // All-flagged faint-source cue `act.step.wood` (4 takes, all flagged) falls back cleanly without repeating
  let wood_picks : Array[Int32] = []
  let mut k = 0
  while k < 5 {
    match cat.request_play("act.step.wood", t) {
      Admit(idx) => {
        wood_picks.push(idx)
        cat.release_voice("act.step.wood")
      }
      _ => assert_true(false)
    }
    t = t + 200.0
    k = k + 1
  }
  assert_eq(wood_picks, [0, 1, 2, 3, 0])
}

///|
test "SC3-SFX-006: 4-voice priority budget and 30ms choke-fade policy helper" {
  // Under 4-voice ceiling -> NoSteal
  let low_voices : Array[SfxV3ActiveVoice] = [
    { voice_id: 1, cue_id: "dir.ui.click", category: Ui, priority: 3, started_at_ms: 100.0 },
    { voice_id: 2, cue_id: "act.step.grass", category: Footstep, priority: 3, started_at_ms: 150.0 },
  ]
  assert_eq(
    sfx_v3_plan_voice_budget(low_voices, "fx.combat.weapon_swing", 9, 2),
    NoSteal,
  )

  // Same-cue max_voices reached -> choke oldest same-cue voice with 30 ms fade
  assert_eq(
    sfx_v3_plan_voice_budget(low_voices, "dir.ui.click", 3, 1),
    ChokeWithFade(1, SFX_V3_CHOKE_FADE_MS),
  )

  // Full 4-voice pool: high-priority telegraph (p10) preempts lowest-priority voice (voice 12, p2) with 30 ms fade
  let full_pool : Array[SfxV3ActiveVoice] = [
    { voice_id: 10, cue_id: "fx.combat.weapon_swing", category: Combat, priority: 9, started_at_ms: 100.0 },
    { voice_id: 11, cue_id: "act.player.hurt", category: Combat, priority: 8, started_at_ms: 120.0 },
    { voice_id: 12, cue_id: "amb.emitter.cave_drip", category: Ambience, priority: 2, started_at_ms: 200.0 },
    { voice_id: 13, cue_id: "act.step.stone", category: Footstep, priority: 3, started_at_ms: 110.0 },
  ]
  assert_eq(
    sfx_v3_plan_voice_budget(full_pool, "mob.shadowstalker.telegraph", 10, 2),
    ChokeWithFade(12, 30),
  )

  // Tie-break on equal lowest priority: steals oldest started_at_ms
  let tied_pool : Array[SfxV3ActiveVoice] = [
    { voice_id: 20, cue_id: "fx.combat.contact", category: Combat, priority: 9, started_at_ms: 100.0 },
    { voice_id: 21, cue_id: "act.step.grass", category: Footstep, priority: 3, started_at_ms: 250.0 },
    { voice_id: 22, cue_id: "dir.ui.click", category: Ui, priority: 3, started_at_ms: 150.0 },
    { voice_id: 23, cue_id: "act.mine.stone_hit", category: Mining, priority: 5, started_at_ms: 180.0 },
  ]
  assert_eq(
    sfx_v3_plan_voice_budget(tied_pool, "fx.combat.weapon_swing", 9, 2),
    ChokeWithFade(22, 30),
  )

  // Lower-priority UI hover (p1) rejected when all 4 slots hold higher-priority combat/telegraph voices
  let high_pool : Array[SfxV3ActiveVoice] = [
    { voice_id: 30, cue_id: "fx.combat.weapon_swing", category: Combat, priority: 9, started_at_ms: 100.0 },
    { voice_id: 31, cue_id: "mob.shadowstalker.telegraph", category: Creature, priority: 10, started_at_ms: 110.0 },
    { voice_id: 32, cue_id: "act.player.hurt", category: Combat, priority: 8, started_at_ms: 120.0 },
    { voice_id: 33, cue_id: "fx.combat.critical", category: Combat, priority: 10, started_at_ms: 130.0 },
  ]
  assert_eq(
    sfx_v3_plan_voice_budget(high_pool, "dir.ui.hover", 1, 1),
    RejectLowerPriority,
  )
}

///|
test "SC3-SFX-007: fx.combat.contact melee hit alias and unified v3 gameplay event routing" {
  let cat = SfxV3Catalog::new()

  // Distinct melee hit impact (`fx.combat.contact`) and aliases
  assert_eq(sfx_v3_route_combat_contact(), "fx.combat.contact")
  assert_eq(sfx_v3_route_combat(Contact), "fx.combat.contact")
  assert_eq(sfx_v3_route_combat(Critical), "fx.combat.critical")
  assert_eq(sfx_v3_resolve_alias("combat_contact"), "fx.combat.contact")
  assert_eq(sfx_v3_resolve_alias("combat_hit"), "fx.combat.contact")
  assert_eq(sfx_v3_resolve_alias("melee_hit"), "fx.combat.contact")
  assert_eq(sfx_v3_resolve_alias("melee_contact"), "fx.combat.contact")
  assert_eq(sfx_v3_resolve_alias("combat_crit"), "fx.combat.critical")
  assert_true(cat.lookup("melee_hit") is Some(_))
  assert_true(cat.route_event(Combat(Contact)) is Some(_))
  assert_true(cat.route_event(Combat(Critical)) is Some(_))

  // Stinger routing
  assert_eq(sfx_v3_route_stinger(FullMoon), "dir.stinger.full_moon")
  assert_eq(sfx_v3_route_stinger(Achievement), "dir.ui.achievement")
  assert_true(cat.route_event(Stinger(Dawn)) is Some(_))
  assert_true(cat.route_event(Stinger(Dusk)) is Some(_))
  assert_true(cat.route_event(Stinger(FullMoon)) is Some(_))
  assert_true(cat.route_event(Stinger(Respawn)) is Some(_))

  // Moonglow, Forge, Conduit via unified event router
  assert_true(cat.route_event(Moonglow(Spawn)) is Some(_))
  assert_true(cat.route_event(Forge(Ignite)) is Some(_))
  assert_true(cat.route_event(Conduit(PowerOn)) is Some(_))

  // Creature lifecycle helpers (idle, notice, hurt, death, move)
  assert_eq(sfx_v3_route_creature_idle(Glowsheep), "mob.glowsheep.idle")
  assert_eq(sfx_v3_route_creature_notice(Silverwolf), "mob.silverwolf.notice")
  assert_eq(sfx_v3_route_creature_hurt(Shadowstalker), "mob.shadowstalker.hurt")
  assert_eq(sfx_v3_route_creature_death(Pinehorn), "mob.pinehorn.death")
  assert_eq(sfx_v3_route_creature_move(Petalhare), "mob.petalhare.move")
  assert_true(cat.lookup(sfx_v3_route_creature_idle(Glowsheep)) is Some(_))
  assert_true(cat.lookup(sfx_v3_route_creature_notice(Silverwolf)) is Some(_))
  assert_true(cat.lookup(sfx_v3_route_creature_hurt(Shadowstalker)) is Some(_))
  assert_true(cat.lookup(sfx_v3_route_creature_death(Pinehorn)) is Some(_))
  assert_true(cat.lookup(sfx_v3_route_creature_move(Petalhare)) is Some(_))
  assert_true(cat.route_event(Creature(AstrolabeCustodian, WardTelegraph)) is Some(_))
}


