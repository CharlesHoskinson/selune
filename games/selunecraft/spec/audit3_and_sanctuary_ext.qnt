// SeluneCraft v2 Sol Audit #3 + Playtest Audit Seats 1-5 + Extended Sanctuary Model (Quint 0.35.0).
//
// Self-contained dual specification with TWO modules sharing identical state schema
// and invariant definitions:
//   1. `audit3_and_sanctuary_ext`       — FIXED specification (`inv_audit3_all` holds across
//                                         random simulation + Apalache BMC, `wit_audit3_exercised` observed).
//   2. `audit3_and_sanctuary_ext_buggy` — BUGGY baseline reproducing genuine counterexamples
//                                         for every one of the 5 invariants:
//        (1) `inv_sanctuary_ext_all_transitions`  — hostile movement, melee knockback, slime split,
//            and legacy save hostile restore (Audit3 P0-3 & P1-5).
//        (2) `inv_autostart_save_safe`            — passive `?autostart=1` + `pagehide` autosave
//            overwriting an existing saved seed (Audit3 P0-1).
//        (3) `inv_death_conserves_cursor_and_craft` — survival death at full capacity (256 world +
//            36 inv + cursor + craft_grid) conserving all 41 carried slots (Audit3 P0-4).
//        (4) `inv_ost_no_stale_skip_or_deadlock`  — stale `on_ended` skipping pending track,
//            `fade_out` leaving `active_playing_id` set (music deadlock), and `toggle_day_night`
//            raising legacy music beds while OST owns bus (Audit3 P1-1 & Playtest Seats 1-2).
//        (5) `inv_kernel_guard_exact_var`         — exact variable binding for
//            `@kernel.apply_damage(arg1, dmg)` rejecting unrelated clamps (Audit3 P1-6).

module audit3_and_sanctuary_ext {
  // ---- constants --------------------------------------------------------
  pure val SHRINE_X = 56
  pure val SHRINE_Z = 56
  pure val SANCTUARY_R2 = 324             // 18^2 Moonstone Shrine exclusion
  pure val EXPEL_OFFSET = 20              // 20^2 = 400 >= 324 perimeter expulsion
  pure val WORLD_MIN = 2
  pure val WORLD_MAX = 110

  pure val EXISTING_SEED = 429496733      // existing saved seed in localStorage (< 2^31)
  pure val FRESH_SEED = 42                // default fresh world seed on ?autostart=1
  pure val ALT_FRESH_SEED = 99            // alternate fresh world seed if saved == 42

  pure val WORLD_ITEM_CAP = 256
  pure val INV_SLOT_CAP = 36
  pure val CURSOR_CAP = 1
  pure val CRAFT_GRID_CAP = 4

  pure val EMPTY_HOSTILE = { active: false, x: 76, z: 56, can_split: false }
  pure val SLOT_IDS = Set(0, 1)

  pure val SPAWN_POINTS = Set(
    { x: 74, z: 56 },                     // exact sanctuary boundary: d2 = 324
    { x: 75, z: 56 },                     // 1 block outside boundary: d2 = 361
    { x: 56, z: 74 },                     // south boundary: d2 = 324
    { x: 38, z: 56 },                     // west boundary: d2 = 324
  )
  pure val LEGACY_SAVE_HOSTILES = Set(
    { x: 56, z: 56 },                     // shrine center: d2 = 0 < 324
    { x: 65, z: 56 },                     // inside shrine: d2 = 81 < 324
    { x: 73, z: 56 },                     // 1 block inside shrine: d2 = 289 < 324
    { x: 75, z: 56 },                     // already outside: d2 = 361 >= 324
  )
  pure val MOVE_DELTAS = Set(
    { x: -1, z: 0 },
    { x: 1, z: 0 },
    { x: 0, z: -1 },
    { x: 0, z: 1 },
  )
  pure val KNOCKBACK_DELTAS = Set(
    { x: -2, z: 0 },
    { x: 2, z: 0 },
    { x: 0, z: -2 },
    { x: 0, z: 2 },
  )
  pure val OST_TRACK_IDS = Set(1, 2, 3, 8)
  pure val CLAMP_VARS = Set("hp", "other_v")
  pure val DAMAGE_ARGS = Set("INLINE_CLAMP", "hp", "other_v", "raw_hp")

  // ---- types ------------------------------------------------------------
  type Pos = { x: int, z: int }

  type Hostile = {
    active: bool,
    x: int,
    z: int,
    can_split: bool,
  }

  type SanctuaryState = {
    h0: Hostile,
    h1: Hostile,
    legacy_save_attempted: bool,
    legacy_save_loaded: bool,
    moved_hostile: bool,
    knocked_hostile: bool,
    split_slime_done: bool,
  }

  type AutostartState = {
    has_existing_save: bool,
    saved_seed: int,
    baseline_saved_seed: int,
    active_seed: int,
    passive_autostart: bool,
    user_acted_or_loaded: bool,
    world_entered_or_loaded: bool,
    autostart_pagehide_tested: bool,
  }

  type DeathState = {
    world_items: int,
    inv_slots: int,
    cursor_items: int,
    craft_items: int,
    expected_total_items: int,
    death_at_cap_tested: bool,
  }

  type OstState = {
    ost_mode: str,
    ost_current: int,
    ost_pending_decode: int,
    active_playing_id: int,
    music_active: bool,
    ost_audible: bool,
    ost_owns_bus: bool,
    is_night: bool,
    legacy_day_gain: int,
    legacy_night_gain: int,
    stale_end_skipped_pending: bool,
    stale_end_tested: bool,
    fade_resume_tested: bool,
    day_night_ost_tested: bool,
  }

  type GuardState = {
    clamped_hp: bool,
    clamped_other: bool,
    window_has_any_clamp: bool,
    guard_accepted_site: bool,
    last_damage_arg: str,
    last_damage_arg_was_clamped: bool,
    guard_unrelated_rejected: bool,
  }

  // ---- state variables (one cohesive record per independent concern) ----
  var sanc_st: SanctuaryState
  var auto_st: AutostartState
  var death_st: DeathState
  var ost_st: OstState
  var guard_st: GuardState

  // Active hostile pool derived from bounded slots (keeps Apalache arena constant-size)
  val hostiles: Set[Hostile] = Set(sanc_st.h0, sanc_st.h1).filter(m => m.active)

  // ---- pure helpers -----------------------------------------------------
  pure def absInt(v: int): int = if (v < 0) -v else v

  pure def minInt(a: int, b: int): int = if (a < b) a else b

  pure def clampCoord(v: int): int =
    if (v < WORLD_MIN) WORLD_MIN
    else if (v > WORLD_MAX) WORLD_MAX
    else v

  pure def dist2ToShrine(x: int, z: int): int =
    (x - SHRINE_X) * (x - SHRINE_X) + (z - SHRINE_Z) * (z - SHRINE_Z)

  // Exact 6-clause QF_LIA characterization of `dist2ToShrine(x, z) >= 324` over Z^2
  // (machine-proved IFF in `audit3-formal-proof/kernel.mbt::shrine_dist2_lia_equiv`):
  //   let dx = |x - 56|, dz = |z - 56|, lo = min(dx, dz), hi = max(dx, dz).
  //   lo^2 + hi^2 >= 324  <==>  hi >= 18 or (17,>=6) or (16,>=9) or (15,>=10) or (14,>=12) or (13,>=13).
  pure def outsideShrine(x: int, z: int): bool = {
    val dx = absInt(x - SHRINE_X)
    val dz = absInt(z - SHRINE_Z)
    val lo = if (dx <= dz) dx else dz
    val hi = if (dx <= dz) dz else dx
    hi >= 18 or
    (hi == 17 and lo >= 6) or
    (hi == 16 and lo >= 9) or
    (hi == 15 and lo >= 10) or
    (hi == 14 and lo >= 12) or
    (hi == 13 and lo >= 13)
  }

  pure def inShrine(x: int, z: int): bool =
    not(outsideShrine(x, z))

  // Expels any inside-shrine coordinate to the outer sanctuary perimeter (dist2 >= 400 >= 324).
  pure def expelFromShrine(x: int, z: int): Pos = {
    val cx = clampCoord(x)
    val cz = clampCoord(z)
    if (not(inShrine(cx, cz))) {
      { x: cx, z: cz }
    } else {
      val dx = cx - SHRINE_X
      val dz = cz - SHRINE_Z
      if (absInt(dx) >= absInt(dz)) {
        if (dx < 0) { x: SHRINE_X - EXPEL_OFFSET, z: cz }
        else { x: SHRINE_X + EXPEL_OFFSET, z: cz }
      } else {
        if (dz < 0) { x: cx, z: SHRINE_Z - EXPEL_OFFSET }
        else { x: cx, z: SHRINE_Z + EXPEL_OFFSET }
      }
    }
  }

  pure def nextAlbumTrack(tid: int): int =
    if (tid == 1) 2
    else if (tid == 2) 3
    else if (tid == 3) 8
    else 1

  pure def isVarClamped(g: GuardState, arg1: str): bool =
    if (arg1 == "INLINE_CLAMP") true
    else if (arg1 == "hp") g.clamped_hp
    else if (arg1 == "other_v") g.clamped_other
    else false

  // ---- init -------------------------------------------------------------
  action init: bool = all {
    sanc_st' = {
      h0: { active: true, x: 74, z: 56, can_split: true },
      h1: EMPTY_HOSTILE,
      legacy_save_attempted: false,
      legacy_save_loaded: false,
      moved_hostile: false,
      knocked_hostile: false,
      split_slime_done: false,
    },
    auto_st' = {
      has_existing_save: true,
      saved_seed: EXISTING_SEED,
      baseline_saved_seed: EXISTING_SEED,
      active_seed: FRESH_SEED,
      passive_autostart: false,
      user_acted_or_loaded: false,
      world_entered_or_loaded: false,
      autostart_pagehide_tested: false,
    },
    death_st' = {
      world_items: 256,
      inv_slots: 36,
      cursor_items: 1,
      craft_items: 2,
      expected_total_items: 295,
      death_at_cap_tested: false,
    },
    ost_st' = {
      ost_mode: "album",
      ost_current: 1,
      ost_pending_decode: 0,
      active_playing_id: 1,
      music_active: true,
      ost_audible: true,
      ost_owns_bus: true,
      is_night: false,
      legacy_day_gain: 0,
      legacy_night_gain: 0,
      stale_end_skipped_pending: false,
      stale_end_tested: false,
      fade_resume_tested: false,
      day_night_ost_tested: false,
    },
    guard_st' = {
      clamped_hp: false,
      clamped_other: false,
      window_has_any_clamp: false,
      guard_accepted_site: false,
      last_damage_arg: "",
      last_damage_arg_was_clamped: true,
      guard_unrelated_rejected: false,
    },
  }

  // ---- (1) Extended sanctuary transitions (FIXED) -----------------------
  action spawn_hostile(p: Pos): bool = all {
    not(inShrine(p.x, p.z)),
    sanc_st' = { ...sanc_st,
      h0: { active: true, x: p.x, z: p.z, can_split: true },
      h1: EMPTY_HOSTILE,
    },
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = guard_st,
  }

  action move_hostile(slot: int, d: Pos): bool = {
    val m = if (slot == 0) sanc_st.h0 else sanc_st.h1
    val nx = clampCoord(m.x + d.x)
    val nz = clampCoord(m.z + d.z)
    val nextMob =
      if (inShrine(nx, nz)) m
      else { ...m, x: nx, z: nz }
    all {
      slot.in(SLOT_IDS),
      m.active,
      sanc_st' = { ...sanc_st,
        h0: if (slot == 0) nextMob else sanc_st.h0,
        h1: if (slot == 1) nextMob else sanc_st.h1,
        moved_hostile: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action knockback_hostile(slot: int, kd: Pos): bool = {
    val m = if (slot == 0) sanc_st.h0 else sanc_st.h1
    val kx = clampCoord(m.x + kd.x)
    val kz = clampCoord(m.z + kd.z)
    // Fixed (`entities.mbt:819`): melee knockback never pushes a hostile into the sanctuary
    val nextMob =
      if (inShrine(kx, kz)) m
      else { ...m, x: kx, z: kz }
    all {
      slot.in(SLOT_IDS),
      m.active,
      sanc_st' = { ...sanc_st,
        h0: if (slot == 0) nextMob else sanc_st.h0,
        h1: if (slot == 1) nextMob else sanc_st.h1,
        knocked_hostile: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action split_slime(slot: int): bool = {
    val m = if (slot == 0) sanc_st.h0 else sanc_st.h1
    val c1x = clampCoord(m.x - 1)
    val c2x = clampCoord(m.x + 1)
    // Fixed (`entities.mbt:848`): omit any split child that would land inside shrine
    val child1 =
      if (not(inShrine(c1x, m.z))) { active: true, x: c1x, z: m.z, can_split: false }
      else EMPTY_HOSTILE
    val child2 =
      if (not(inShrine(c2x, m.z))) { active: true, x: c2x, z: m.z, can_split: false }
      else EMPTY_HOSTILE
    all {
      slot.in(SLOT_IDS),
      m.active,
      m.can_split,
      sanc_st' = { ...sanc_st,
        h0: child1,
        h1: child2,
        split_slime_done: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action restore_legacy_save_hostile(lp: Pos): bool = {
    // Fixed (`save.mbt:887`): load valid legacy save AND expel inside-shrine hostile to perimeter
    val safePos = expelFromShrine(lp.x, lp.z)
    all {
      sanc_st' = { ...sanc_st,
        h0: { active: true, x: safePos.x, z: safePos.z, can_split: true },
        h1: EMPTY_HOSTILE,
        legacy_save_attempted: true,
        legacy_save_loaded: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  // ---- (2) Passive ?autostart=1 + pagehide transitions (FIXED) ----------
  action autostart_passive: bool = {
    val fresh = if (auto_st.saved_seed == FRESH_SEED) ALT_FRESH_SEED else FRESH_SEED
    // Fixed (`main.js:473`): passiveAutostart leaves world_entered_or_loaded = false
    all {
      sanc_st' = sanc_st,
      auto_st' = { ...auto_st,
        baseline_saved_seed: auto_st.saved_seed,
        active_seed: fresh,
        passive_autostart: true,
        user_acted_or_loaded: false,
        world_entered_or_loaded: false,
      },
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action pagehide_autosave: bool = {
    val nextSaved = if (auto_st.world_entered_or_loaded) auto_st.active_seed else auto_st.saved_seed
    val tested = auto_st.autostart_pagehide_tested or (auto_st.passive_autostart and not(auto_st.user_acted_or_loaded))
    all {
      sanc_st' = sanc_st,
      auto_st' = { ...auto_st,
        saved_seed: nextSaved,
        autostart_pagehide_tested: tested,
      },
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action explicit_user_enter_or_act: bool = all {
    sanc_st' = sanc_st,
    auto_st' = { ...auto_st,
      passive_autostart: false,
      user_acted_or_loaded: true,
      world_entered_or_loaded: true,
    },
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = guard_st,
  }

  // ---- (3) Survival death item conservation transitions (FIXED) ---------
  action survival_death: bool = {
    val carried = death_st.inv_slots + death_st.cursor_items + death_st.craft_items
    val worldFree = WORLD_ITEM_CAP - death_st.world_items
    val toWorld = minInt(carried, worldFree)
    val unplaced = carried - toWorld
    val toInv = minInt(unplaced, INV_SLOT_CAP)
    val remAfterInv = unplaced - toInv
    // Fixed (`inventory.mbt:460` restore_overflow_stack): spill remainder into cursor + craft_grid
    val toCursor = minInt(remAfterInv, CURSOR_CAP)
    val remAfterCursor = remAfterInv - toCursor
    val toCraft = minInt(remAfterCursor, CRAFT_GRID_CAP)
    val atCap =
      death_st.world_items == WORLD_ITEM_CAP and death_st.inv_slots == INV_SLOT_CAP and
      (death_st.cursor_items + death_st.craft_items > 0)
    all {
      carried > 0,
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = { ...death_st,
        world_items: death_st.world_items + toWorld,
        inv_slots: toInv,
        cursor_items: toCursor,
        craft_items: toCraft,
        death_at_cap_tested: death_st.death_at_cap_tested or atCap,
      },
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action restock_full_capacity: bool = all {
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = { ...death_st,
      world_items: 256,
      inv_slots: 36,
      cursor_items: 1,
      craft_items: 4,
      expected_total_items: 297,
    },
    ost_st' = ost_st,
    guard_st' = guard_st,
  }

  // ---- (4) OST stale on_ended / fade_out / day-night transitions (FIXED)
  action ost_select_track(tr: int): bool = all {
    tr.in(OST_TRACK_IDS),
    tr != ost_st.ost_current,
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = { ...ost_st,
      ost_mode: "album",
      ost_current: tr,
      ost_pending_decode: tr,
    },
    guard_st' = guard_st,
  }

  action ost_finish_decode: bool = all {
    ost_st.ost_pending_decode != 0,
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = { ...ost_st,
      active_playing_id: if (ost_st.music_active) ost_st.ost_pending_decode else 0,
      ost_audible: ost_st.music_active,
      ost_pending_decode: 0,
    },
    guard_st' = guard_st,
  }

  action ost_on_ended: bool = {
    val endedId = ost_st.active_playing_id
    val isStale = endedId != ost_st.ost_current
    // Fixed (`ost_state.mbt:759`): stale endedId clears active_playing_id and preserves ost_current
    val nextCur =
      if (isStale) ost_st.ost_current
      else if (ost_st.ost_mode == "album" and ost_st.music_active) nextAlbumTrack(endedId)
      else ost_st.ost_current
    val nextPending =
      if (isStale) ost_st.ost_pending_decode
      else if (ost_st.ost_mode == "album" and ost_st.music_active) nextCur
      else ost_st.ost_pending_decode
    all {
      endedId != 0,
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = { ...ost_st,
        active_playing_id: 0,
        ost_audible: false,
        ost_current: nextCur,
        ost_pending_decode: nextPending,
        stale_end_skipped_pending: false,
        stale_end_tested: ost_st.stale_end_tested or isStale,
      },
      guard_st' = guard_st,
    }
  }

  action ost_fade_out: bool = all {
    ost_st.music_active,
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    // Fixed (Seat 2 §1): fade_out detaches node and clears active_playing_id -> 0
    ost_st' = { ...ost_st,
      music_active: false,
      ost_audible: false,
      active_playing_id: 0,
    },
    guard_st' = guard_st,
  }

  action ost_resume_active: bool = {
    val needsRestart = ost_st.ost_pending_decode == 0 and ost_st.active_playing_id != ost_st.ost_current
    all {
      not(ost_st.music_active),
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = { ...ost_st,
        music_active: true,
        active_playing_id: if (needsRestart) ost_st.ost_current else ost_st.active_playing_id,
        ost_audible: if (needsRestart) true else ost_st.ost_audible,
        fade_resume_tested: ost_st.fade_resume_tested or needsRestart,
      },
      guard_st' = guard_st,
    }
  }

  action toggle_day_night: bool = {
    val nextNight = not(ost_st.is_night)
    // Fixed (Seat 2 §4): while OST owns bus, Day/Night toggle NEVER raises legacy beds
    val nextDayGain = if (ost_st.ost_owns_bus) 0 else (if (nextNight) 0 else 100)
    val nextNightGain = if (ost_st.ost_owns_bus) 0 else (if (nextNight) 100 else 0)
    all {
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = { ...ost_st,
        is_night: nextNight,
        legacy_day_gain: nextDayGain,
        legacy_night_gain: nextNightGain,
        day_night_ost_tested: ost_st.day_night_ost_tested or ost_st.ost_owns_bus,
      },
      guard_st' = guard_st,
    }
  }

  // ---- (5) Kernel guard exact variable binding transitions (FIXED) ------
  action emit_clamp_line(v: str): bool = all {
    v.in(CLAMP_VARS),
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = { ...guard_st,
      clamped_hp: guard_st.clamped_hp or (v == "hp"),
      clamped_other: guard_st.clamped_other or (v == "other_v"),
      window_has_any_clamp: true,
      guard_accepted_site: false,
      last_damage_arg: "",
      last_damage_arg_was_clamped: true,
    },
  }

  action flush_guard_window: bool = all {
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = { ...guard_st,
      clamped_hp: false,
      clamped_other: false,
      window_has_any_clamp: false,
      guard_accepted_site: false,
      last_damage_arg: "",
      last_damage_arg_was_clamped: true,
    },
  }

  action check_apply_damage_site(arg1: str): bool = {
    // Fixed (`check_kernel_guard.sh:83`): accept ONLY inline clamp or exact variable binding
    val exactOk = isVarClamped(guard_st, arg1)
    val accepted = exactOk
    all {
      arg1.in(DAMAGE_ARGS),
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = { ...guard_st,
        guard_accepted_site: accepted,
        last_damage_arg: arg1,
        last_damage_arg_was_clamped: exactOk,
        guard_unrelated_rejected: guard_st.guard_unrelated_rejected or (guard_st.window_has_any_clamp and not(exactOk) and not(accepted)),
      },
    }
  }

  // ---- step (nondet scoped per action branch for Apalache speed) --------
  action spawn_hostile_step: bool = {
    nondet sp = SPAWN_POINTS.oneOf()
    spawn_hostile(sp)
  }

  action move_hostile_step: bool = {
    nondet slot = SLOT_IDS.oneOf()
    nondet d = MOVE_DELTAS.oneOf()
    move_hostile(slot, d)
  }

  action knockback_hostile_step: bool = {
    nondet slot = SLOT_IDS.oneOf()
    nondet kd = KNOCKBACK_DELTAS.oneOf()
    knockback_hostile(slot, kd)
  }

  action split_slime_step: bool = {
    nondet slot = SLOT_IDS.oneOf()
    split_slime(slot)
  }

  action restore_legacy_save_step: bool = {
    nondet lp = LEGACY_SAVE_HOSTILES.oneOf()
    restore_legacy_save_hostile(lp)
  }

  action ost_select_track_step: bool = {
    nondet tr = OST_TRACK_IDS.oneOf()
    ost_select_track(tr)
  }

  action emit_clamp_line_step: bool = {
    nondet cv = CLAMP_VARS.oneOf()
    emit_clamp_line(cv)
  }

  action check_apply_damage_site_step: bool = {
    nondet da = DAMAGE_ARGS.oneOf()
    check_apply_damage_site(da)
  }

  action step: bool = any {
    spawn_hostile_step,
    move_hostile_step,
    knockback_hostile_step,
    split_slime_step,
    restore_legacy_save_step,
    autostart_passive,
    pagehide_autosave,
    explicit_user_enter_or_act,
    survival_death,
    restock_full_capacity,
    ost_select_track_step,
    ost_finish_decode,
    ost_on_ended,
    ost_fade_out,
    ost_resume_active,
    toggle_day_night,
    emit_clamp_line_step,
    flush_guard_window,
    check_apply_damage_site_step,
  }

  // ---- invariants -------------------------------------------------------
  // (1) Extended sanctuary: all hostiles stay strictly outside 18-block shrine (dist2 >= 324)
  // across move, knockback, slime split, and legacy save restore; valid legacy saves load cleanly.
  val inv_sanctuary_ext_all_transitions: bool = and {
    hostiles.forall(m => outsideShrine(m.x, m.z)),
    sanc_st.legacy_save_attempted implies sanc_st.legacy_save_loaded,
  }

  // (2) Passive ?autostart=1 followed by pagehide never overwrites an existing saved seed.
  val inv_autostart_save_safe: bool =
    (auto_st.has_existing_save and not(auto_st.user_acted_or_loaded)) implies
      (auto_st.saved_seed == auto_st.baseline_saved_seed)

  // (3) Survival death at full 256 world + 36 inv + 1 cursor + 4 craft capacity conserves every item.
  val inv_death_conserves_cursor_and_craft: bool = and {
    0 <= death_st.world_items and death_st.world_items <= WORLD_ITEM_CAP,
    0 <= death_st.inv_slots and death_st.inv_slots <= INV_SLOT_CAP,
    0 <= death_st.cursor_items and death_st.cursor_items <= CURSOR_CAP,
    0 <= death_st.craft_items and death_st.craft_items <= CRAFT_GRID_CAP,
    death_st.world_items + death_st.inv_slots + death_st.cursor_items + death_st.craft_items == death_st.expected_total_items,
  }

  // (4) OST stale on_ended never skips pending track; fade_out clears active_playing_id so
  // returning to active restarts OST cleanly; Day/Night toggle never raises legacy beds under OST.
  val inv_ost_no_stale_skip_or_deadlock: bool = and {
    not(ost_st.stale_end_skipped_pending),
    (not(ost_st.music_active) and not(ost_st.ost_audible)) implies (ost_st.active_playing_id == 0),
    (ost_st.music_active and ost_st.ost_owns_bus and ost_st.ost_pending_decode == 0) implies
      (ost_st.ost_audible and ost_st.active_playing_id == ost_st.ost_current),
    ost_st.ost_owns_bus implies (ost_st.legacy_day_gain == 0 and ost_st.legacy_night_gain == 0),
  }

  // (5) Kernel guard accepts @kernel.apply_damage(arg1, dmg) iff arg1 itself was clamped.
  val inv_kernel_guard_exact_var: bool =
    guard_st.guard_accepted_site implies guard_st.last_damage_arg_was_clamped

  val inv_audit3_all: bool = and {
    inv_sanctuary_ext_all_transitions,
    inv_autostart_save_safe,
    inv_death_conserves_cursor_and_craft,
    inv_ost_no_stale_skip_or_deadlock,
    inv_kernel_guard_exact_var,
  }

  // ---- reachability witness ---------------------------------------------
  val wit_audit3_exercised: bool = and {
    sanc_st.moved_hostile or sanc_st.knocked_hostile,
    sanc_st.split_slime_done,
    sanc_st.legacy_save_attempted and sanc_st.legacy_save_loaded,
    auto_st.autostart_pagehide_tested,
    death_st.death_at_cap_tested,
    ost_st.stale_end_tested,
    ost_st.fade_resume_tested,
    ost_st.day_night_ost_tested,
    guard_st.guard_unrelated_rejected,
  }

  // ---- deterministic runs -----------------------------------------------
  run allFiveFixedScenariosTest =
    init
      // (1) Move, knockback, split at boundary (74,56), then restore legacy save inside shrine (56,56)
      .then(move_hostile(0, { x: -1, z: 0 }))
      .expect(inv_audit3_all and sanc_st.h0.x == 74 and sanc_st.h0.z == 56)
      .then(knockback_hostile(0, { x: -2, z: 0 }))
      .expect(inv_audit3_all and sanc_st.h0.x == 74 and sanc_st.h0.z == 56)
      .then(split_slime(0))
      .expect(inv_audit3_all and not(sanc_st.h0.active) and sanc_st.h1.active and sanc_st.h1.x == 75)
      .then(restore_legacy_save_hostile({ x: 56, z: 56 }))
      .expect(inv_audit3_all and sanc_st.legacy_save_loaded and sanc_st.h0.x == 76 and sanc_st.h0.z == 56)
      // (2) Passive ?autostart=1 followed by pagehide preserves EXISTING_SEED
      .then(autostart_passive)
      .expect(inv_audit3_all and not(auto_st.world_entered_or_loaded))
      .then(pagehide_autosave)
      .expect(inv_audit3_all and auto_st.saved_seed == EXISTING_SEED)
      // (3) Survival death at full capacity (256 world + 36 inv + 1 cursor + 4 craft = 297)
      .then(restock_full_capacity)
      .then(survival_death)
      .expect(inv_audit3_all and death_st.world_items == 256 and death_st.inv_slots == 36 and death_st.cursor_items == 1 and death_st.craft_items == 4)
      // (4) Stale on_ended(1) while track 2 pending, fade_out + resume, Day/Night toggle under OST
      .then(ost_select_track(2))
      .then(ost_on_ended)
      .expect(inv_audit3_all and ost_st.ost_current == 2 and ost_st.ost_pending_decode == 2)
      .then(ost_finish_decode)
      .expect(inv_audit3_all and ost_st.active_playing_id == 2 and ost_st.ost_audible)
      .then(ost_fade_out)
      .expect(inv_audit3_all and ost_st.active_playing_id == 0 and not(ost_st.ost_audible))
      .then(ost_resume_active)
      .expect(inv_audit3_all and ost_st.active_playing_id == 2 and ost_st.ost_audible)
      .then(toggle_day_night)
      .expect(inv_audit3_all and ost_st.is_night and ost_st.legacy_day_gain == 0 and ost_st.legacy_night_gain == 0)
      // (5) Unrelated clamp in 6-line window does NOT satisfy guard for raw_hp
      .then(emit_clamp_line("other_v"))
      .then(check_apply_damage_site("raw_hp"))
      .expect(inv_audit3_all and not(guard_st.guard_accepted_site) and wit_audit3_exercised)
}

// =========================================================================
// Buggy baseline module: identical state schema and invariants, reproducing
// genuine counterexamples for all 5 Sol Audit #3 + Playtest Seats 1-5 bugs.
// =========================================================================
module audit3_and_sanctuary_ext_buggy {
  pure val SHRINE_X = 56
  pure val SHRINE_Z = 56
  pure val SANCTUARY_R2 = 324
  pure val EXPEL_OFFSET = 20
  pure val WORLD_MIN = 2
  pure val WORLD_MAX = 110

  pure val EXISTING_SEED = 429496733
  pure val FRESH_SEED = 42
  pure val ALT_FRESH_SEED = 99

  pure val WORLD_ITEM_CAP = 256
  pure val INV_SLOT_CAP = 36
  pure val CURSOR_CAP = 1
  pure val CRAFT_GRID_CAP = 4

  pure val EMPTY_HOSTILE = { active: false, x: 76, z: 56, can_split: false }
  pure val SLOT_IDS = Set(0, 1)

  pure val SPAWN_POINTS = Set(
    { x: 74, z: 56 },
    { x: 75, z: 56 },
    { x: 56, z: 74 },
    { x: 38, z: 56 },
  )
  pure val LEGACY_SAVE_HOSTILES = Set(
    { x: 56, z: 56 },
    { x: 65, z: 56 },
    { x: 73, z: 56 },
    { x: 75, z: 56 },
  )
  pure val MOVE_DELTAS = Set(
    { x: -1, z: 0 },
    { x: 1, z: 0 },
    { x: 0, z: -1 },
    { x: 0, z: 1 },
  )
  pure val KNOCKBACK_DELTAS = Set(
    { x: -2, z: 0 },
    { x: 2, z: 0 },
    { x: 0, z: -2 },
    { x: 0, z: 2 },
  )
  pure val OST_TRACK_IDS = Set(1, 2, 3, 8)
  pure val CLAMP_VARS = Set("hp", "other_v")
  pure val DAMAGE_ARGS = Set("INLINE_CLAMP", "hp", "other_v", "raw_hp")

  type Pos = { x: int, z: int }

  type Hostile = {
    active: bool,
    x: int,
    z: int,
    can_split: bool,
  }

  type SanctuaryState = {
    h0: Hostile,
    h1: Hostile,
    legacy_save_attempted: bool,
    legacy_save_loaded: bool,
    moved_hostile: bool,
    knocked_hostile: bool,
    split_slime_done: bool,
  }

  type AutostartState = {
    has_existing_save: bool,
    saved_seed: int,
    baseline_saved_seed: int,
    active_seed: int,
    passive_autostart: bool,
    user_acted_or_loaded: bool,
    world_entered_or_loaded: bool,
    autostart_pagehide_tested: bool,
  }

  type DeathState = {
    world_items: int,
    inv_slots: int,
    cursor_items: int,
    craft_items: int,
    expected_total_items: int,
    death_at_cap_tested: bool,
  }

  type OstState = {
    ost_mode: str,
    ost_current: int,
    ost_pending_decode: int,
    active_playing_id: int,
    music_active: bool,
    ost_audible: bool,
    ost_owns_bus: bool,
    is_night: bool,
    legacy_day_gain: int,
    legacy_night_gain: int,
    stale_end_skipped_pending: bool,
    stale_end_tested: bool,
    fade_resume_tested: bool,
    day_night_ost_tested: bool,
  }

  type GuardState = {
    clamped_hp: bool,
    clamped_other: bool,
    window_has_any_clamp: bool,
    guard_accepted_site: bool,
    last_damage_arg: str,
    last_damage_arg_was_clamped: bool,
    guard_unrelated_rejected: bool,
  }

  var sanc_st: SanctuaryState
  var auto_st: AutostartState
  var death_st: DeathState
  var ost_st: OstState
  var guard_st: GuardState

  val hostiles: Set[Hostile] = Set(sanc_st.h0, sanc_st.h1).filter(m => m.active)

  pure def absInt(v: int): int = if (v < 0) -v else v

  pure def minInt(a: int, b: int): int = if (a < b) a else b

  pure def clampCoord(v: int): int =
    if (v < WORLD_MIN) WORLD_MIN
    else if (v > WORLD_MAX) WORLD_MAX
    else v

  pure def dist2ToShrine(x: int, z: int): int =
    (x - SHRINE_X) * (x - SHRINE_X) + (z - SHRINE_Z) * (z - SHRINE_Z)

  // Exact 6-clause QF_LIA characterization of `dist2ToShrine(x, z) >= 324` over Z^2
  // (machine-proved IFF in `audit3-formal-proof/kernel.mbt::shrine_dist2_lia_equiv`):
  //   let dx = |x - 56|, dz = |z - 56|, lo = min(dx, dz), hi = max(dx, dz).
  //   lo^2 + hi^2 >= 324  <==>  hi >= 18 or (17,>=6) or (16,>=9) or (15,>=10) or (14,>=12) or (13,>=13).
  pure def outsideShrine(x: int, z: int): bool = {
    val dx = absInt(x - SHRINE_X)
    val dz = absInt(z - SHRINE_Z)
    val lo = if (dx <= dz) dx else dz
    val hi = if (dx <= dz) dz else dx
    hi >= 18 or
    (hi == 17 and lo >= 6) or
    (hi == 16 and lo >= 9) or
    (hi == 15 and lo >= 10) or
    (hi == 14 and lo >= 12) or
    (hi == 13 and lo >= 13)
  }

  pure def inShrine(x: int, z: int): bool =
    not(outsideShrine(x, z))

  pure def nextAlbumTrack(tid: int): int =
    if (tid == 1) 2
    else if (tid == 2) 3
    else if (tid == 3) 8
    else 1

  pure def isVarClamped(g: GuardState, arg1: str): bool =
    if (arg1 == "INLINE_CLAMP") true
    else if (arg1 == "hp") g.clamped_hp
    else if (arg1 == "other_v") g.clamped_other
    else false

  action init: bool = all {
    sanc_st' = {
      h0: { active: true, x: 74, z: 56, can_split: true },
      h1: EMPTY_HOSTILE,
      legacy_save_attempted: false,
      legacy_save_loaded: false,
      moved_hostile: false,
      knocked_hostile: false,
      split_slime_done: false,
    },
    auto_st' = {
      has_existing_save: true,
      saved_seed: EXISTING_SEED,
      baseline_saved_seed: EXISTING_SEED,
      active_seed: FRESH_SEED,
      passive_autostart: false,
      user_acted_or_loaded: false,
      world_entered_or_loaded: false,
      autostart_pagehide_tested: false,
    },
    death_st' = {
      world_items: 256,
      inv_slots: 36,
      cursor_items: 1,
      craft_items: 2,
      expected_total_items: 295,
      death_at_cap_tested: false,
    },
    ost_st' = {
      ost_mode: "album",
      ost_current: 1,
      ost_pending_decode: 0,
      active_playing_id: 1,
      music_active: true,
      ost_audible: true,
      ost_owns_bus: true,
      is_night: false,
      legacy_day_gain: 0,
      legacy_night_gain: 0,
      stale_end_skipped_pending: false,
      stale_end_tested: false,
      fade_resume_tested: false,
      day_night_ost_tested: false,
    },
    guard_st' = {
      clamped_hp: false,
      clamped_other: false,
      window_has_any_clamp: false,
      guard_accepted_site: false,
      last_damage_arg: "",
      last_damage_arg_was_clamped: true,
      guard_unrelated_rejected: false,
    },
  }

  // ---- (1) BUGGY sanctuary transitions ----------------------------------
  action spawn_hostile(p: Pos): bool = all {
    not(inShrine(p.x, p.z)),
    sanc_st' = { ...sanc_st,
      h0: { active: true, x: p.x, z: p.z, can_split: true },
      h1: EMPTY_HOSTILE,
    },
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = guard_st,
  }

  action move_hostile(slot: int, d: Pos): bool = {
    val m = if (slot == 0) sanc_st.h0 else sanc_st.h1
    // BUG: hostile moves into shrine without sanctuary guard
    val nextMob = { ...m, x: clampCoord(m.x + d.x), z: clampCoord(m.z + d.z) }
    all {
      slot.in(SLOT_IDS),
      m.active,
      sanc_st' = { ...sanc_st,
        h0: if (slot == 0) nextMob else sanc_st.h0,
        h1: if (slot == 1) nextMob else sanc_st.h1,
        moved_hostile: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action knockback_hostile(slot: int, kd: Pos): bool = {
    val m = if (slot == 0) sanc_st.h0 else sanc_st.h1
    // BUG: knockback pushes hostile across sanctuary boundary into shrine
    val nextMob = { ...m, x: clampCoord(m.x + kd.x), z: clampCoord(m.z + kd.z) }
    all {
      slot.in(SLOT_IDS),
      m.active,
      sanc_st' = { ...sanc_st,
        h0: if (slot == 0) nextMob else sanc_st.h0,
        h1: if (slot == 1) nextMob else sanc_st.h1,
        knocked_hostile: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action split_slime(slot: int): bool = {
    val m = if (slot == 0) sanc_st.h0 else sanc_st.h1
    // BUG: spawns both children without filtering out inside-shrine positions
    val child1 = { active: true, x: clampCoord(m.x - 1), z: m.z, can_split: false }
    val child2 = { active: true, x: clampCoord(m.x + 1), z: m.z, can_split: false }
    all {
      slot.in(SLOT_IDS),
      m.active,
      m.can_split,
      sanc_st' = { ...sanc_st,
        h0: child1,
        h1: child2,
        split_slime_done: true,
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action restore_legacy_save_hostile(lp: Pos): bool = {
    // BUG (Audit3 P0-3): rejects entire valid legacy save if a hostile lies inside shrine
    val rejected = inShrine(lp.x, lp.z)
    all {
      sanc_st' = { ...sanc_st,
        h0: if (rejected) sanc_st.h0 else { active: true, x: lp.x, z: lp.z, can_split: true },
        h1: if (rejected) sanc_st.h1 else EMPTY_HOSTILE,
        legacy_save_attempted: true,
        legacy_save_loaded: not(rejected),
      },
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  // ---- (2) BUGGY autostart + pagehide transitions -----------------------
  action autostart_passive: bool = {
    val fresh = if (auto_st.saved_seed == FRESH_SEED) ALT_FRESH_SEED else FRESH_SEED
    // BUG (Audit3 P0-1): sets world_entered_or_loaded = true on passive ?autostart=1!
    all {
      sanc_st' = sanc_st,
      auto_st' = { ...auto_st,
        baseline_saved_seed: auto_st.saved_seed,
        active_seed: fresh,
        passive_autostart: true,
        user_acted_or_loaded: false,
        world_entered_or_loaded: true,
      },
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action pagehide_autosave: bool = {
    val nextSaved = if (auto_st.world_entered_or_loaded) auto_st.active_seed else auto_st.saved_seed
    val tested = auto_st.autostart_pagehide_tested or (auto_st.passive_autostart and not(auto_st.user_acted_or_loaded))
    all {
      sanc_st' = sanc_st,
      auto_st' = { ...auto_st,
        saved_seed: nextSaved,
        autostart_pagehide_tested: tested,
      },
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action explicit_user_enter_or_act: bool = all {
    sanc_st' = sanc_st,
    auto_st' = { ...auto_st,
      passive_autostart: false,
      user_acted_or_loaded: true,
      world_entered_or_loaded: true,
    },
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = guard_st,
  }

  // ---- (3) BUGGY survival death transition ------------------------------
  action survival_death: bool = {
    val carried = death_st.inv_slots + death_st.cursor_items + death_st.craft_items
    val worldFree = WORLD_ITEM_CAP - death_st.world_items
    val toWorld = minInt(carried, worldFree)
    val unplaced = carried - toWorld
    val toInv = minInt(unplaced, INV_SLOT_CAP)
    // BUG (Audit3 P0-4): discards remainder beyond 36 main inv slots (destroys cursor + craft_grid)!
    val atCap =
      death_st.world_items == WORLD_ITEM_CAP and death_st.inv_slots == INV_SLOT_CAP and
      (death_st.cursor_items + death_st.craft_items > 0)
    all {
      carried > 0,
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = { ...death_st,
        world_items: death_st.world_items + toWorld,
        inv_slots: toInv,
        cursor_items: 0,
        craft_items: 0,
        death_at_cap_tested: death_st.death_at_cap_tested or atCap,
      },
      ost_st' = ost_st,
      guard_st' = guard_st,
    }
  }

  action restock_full_capacity: bool = all {
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = { ...death_st,
      world_items: 256,
      inv_slots: 36,
      cursor_items: 1,
      craft_items: 4,
      expected_total_items: 297,
    },
    ost_st' = ost_st,
    guard_st' = guard_st,
  }

  // ---- (4) BUGGY OST stale on_ended / fade_out / day-night transitions --
  action ost_select_track(tr: int): bool = all {
    tr.in(OST_TRACK_IDS),
    tr != ost_st.ost_current,
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = { ...ost_st,
      ost_mode: "album",
      ost_current: tr,
      ost_pending_decode: tr,
    },
    guard_st' = guard_st,
  }

  action ost_finish_decode: bool = all {
    ost_st.ost_pending_decode != 0,
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = { ...ost_st,
      active_playing_id: if (ost_st.music_active) ost_st.ost_pending_decode else ost_st.active_playing_id,
      ost_audible: ost_st.music_active,
      ost_pending_decode: 0,
    },
    guard_st' = guard_st,
  }

  action ost_on_ended: bool = {
    val endedId = ost_st.active_playing_id
    val isStale = endedId != ost_st.ost_current
    // BUG (Audit3 P1-1): ignores endedId != ost_current and advances from ost_current (skips pending!)
    val nextCur =
      if (ost_st.ost_mode == "album" and ost_st.music_active) nextAlbumTrack(ost_st.ost_current)
      else ost_st.ost_current
    val nextPending =
      if (ost_st.ost_mode == "album" and ost_st.music_active) nextCur
      else ost_st.ost_pending_decode
    all {
      endedId != 0,
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = { ...ost_st,
        active_playing_id: 0,
        ost_audible: false,
        ost_current: nextCur,
        ost_pending_decode: nextPending,
        stale_end_skipped_pending: ost_st.stale_end_skipped_pending or (isStale and nextCur != ost_st.ost_current),
        stale_end_tested: ost_st.stale_end_tested or isStale,
      },
      guard_st' = guard_st,
    }
  }

  action ost_fade_out: bool = all {
    ost_st.music_active,
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    // BUG (Seat 2 §1): zeros gain but leaves active_playing_id intact -> deadlocks on resume!
    ost_st' = { ...ost_st,
      music_active: false,
      ost_audible: false,
      active_playing_id: ost_st.active_playing_id,
    },
    guard_st' = guard_st,
  }

  action ost_resume_active: bool = {
    val needsRestart = ost_st.ost_pending_decode == 0 and ost_st.active_playing_id != ost_st.ost_current
    all {
      not(ost_st.music_active),
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = { ...ost_st,
        music_active: true,
        active_playing_id: if (needsRestart) ost_st.ost_current else ost_st.active_playing_id,
        ost_audible: if (needsRestart) true else ost_st.ost_audible,
        fade_resume_tested: ost_st.fade_resume_tested or needsRestart,
      },
      guard_st' = guard_st,
    }
  }

  action toggle_day_night: bool = {
    val nextNight = not(ost_st.is_night)
    // BUG (Seat 2 §4): raises legacy music beds even while OST owns the music bus!
    all {
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = { ...ost_st,
        is_night: nextNight,
        legacy_day_gain: if (nextNight) 0 else 100,
        legacy_night_gain: if (nextNight) 100 else 0,
        day_night_ost_tested: ost_st.day_night_ost_tested or ost_st.ost_owns_bus,
      },
      guard_st' = guard_st,
    }
  }

  // ---- (5) BUGGY kernel guard transitions -------------------------------
  action emit_clamp_line(v: str): bool = all {
    v.in(CLAMP_VARS),
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = { ...guard_st,
      clamped_hp: guard_st.clamped_hp or (v == "hp"),
      clamped_other: guard_st.clamped_other or (v == "other_v"),
      window_has_any_clamp: true,
      guard_accepted_site: false,
      last_damage_arg: "",
      last_damage_arg_was_clamped: true,
    },
  }

  action flush_guard_window: bool = all {
    sanc_st' = sanc_st,
    auto_st' = auto_st,
    death_st' = death_st,
    ost_st' = ost_st,
    guard_st' = { ...guard_st,
      clamped_hp: false,
      clamped_other: false,
      window_has_any_clamp: false,
      guard_accepted_site: false,
      last_damage_arg: "",
      last_damage_arg_was_clamped: true,
    },
  }

  action check_apply_damage_site(arg1: str): bool = {
    val exactOk = isVarClamped(guard_st, arg1)
    // BUG (Audit3 P1-6): accepts ANY clamp in the 6-line window even for an unrelated arg1!
    val accepted = (arg1 == "INLINE_CLAMP") or guard_st.window_has_any_clamp
    all {
      arg1.in(DAMAGE_ARGS),
      sanc_st' = sanc_st,
      auto_st' = auto_st,
      death_st' = death_st,
      ost_st' = ost_st,
      guard_st' = { ...guard_st,
        guard_accepted_site: accepted,
        last_damage_arg: arg1,
        last_damage_arg_was_clamped: exactOk,
        guard_unrelated_rejected: guard_st.guard_unrelated_rejected or (guard_st.window_has_any_clamp and not(exactOk) and not(accepted)),
      },
    }
  }

  // ---- step -------------------------------------------------------------
  action spawn_hostile_step: bool = {
    nondet sp = SPAWN_POINTS.oneOf()
    spawn_hostile(sp)
  }

  action move_hostile_step: bool = {
    nondet slot = SLOT_IDS.oneOf()
    nondet d = MOVE_DELTAS.oneOf()
    move_hostile(slot, d)
  }

  action knockback_hostile_step: bool = {
    nondet slot = SLOT_IDS.oneOf()
    nondet kd = KNOCKBACK_DELTAS.oneOf()
    knockback_hostile(slot, kd)
  }

  action split_slime_step: bool = {
    nondet slot = SLOT_IDS.oneOf()
    split_slime(slot)
  }

  action restore_legacy_save_step: bool = {
    nondet lp = LEGACY_SAVE_HOSTILES.oneOf()
    restore_legacy_save_hostile(lp)
  }

  action ost_select_track_step: bool = {
    nondet tr = OST_TRACK_IDS.oneOf()
    ost_select_track(tr)
  }

  action emit_clamp_line_step: bool = {
    nondet cv = CLAMP_VARS.oneOf()
    emit_clamp_line(cv)
  }

  action check_apply_damage_site_step: bool = {
    nondet da = DAMAGE_ARGS.oneOf()
    check_apply_damage_site(da)
  }

  action step: bool = any {
    spawn_hostile_step,
    move_hostile_step,
    knockback_hostile_step,
    split_slime_step,
    restore_legacy_save_step,
    autostart_passive,
    pagehide_autosave,
    explicit_user_enter_or_act,
    survival_death,
    restock_full_capacity,
    ost_select_track_step,
    ost_finish_decode,
    ost_on_ended,
    ost_fade_out,
    ost_resume_active,
    toggle_day_night,
    emit_clamp_line_step,
    flush_guard_window,
    check_apply_damage_site_step,
  }

  // ---- invariants (identical to fixed module) ---------------------------
  val inv_sanctuary_ext_all_transitions: bool = and {
    hostiles.forall(m => outsideShrine(m.x, m.z)),
    sanc_st.legacy_save_attempted implies sanc_st.legacy_save_loaded,
  }

  val inv_autostart_save_safe: bool =
    (auto_st.has_existing_save and not(auto_st.user_acted_or_loaded)) implies
      (auto_st.saved_seed == auto_st.baseline_saved_seed)

  val inv_death_conserves_cursor_and_craft: bool = and {
    0 <= death_st.world_items and death_st.world_items <= WORLD_ITEM_CAP,
    0 <= death_st.inv_slots and death_st.inv_slots <= INV_SLOT_CAP,
    0 <= death_st.cursor_items and death_st.cursor_items <= CURSOR_CAP,
    0 <= death_st.craft_items and death_st.craft_items <= CRAFT_GRID_CAP,
    death_st.world_items + death_st.inv_slots + death_st.cursor_items + death_st.craft_items == death_st.expected_total_items,
  }

  val inv_ost_no_stale_skip_or_deadlock: bool = and {
    not(ost_st.stale_end_skipped_pending),
    (not(ost_st.music_active) and not(ost_st.ost_audible)) implies (ost_st.active_playing_id == 0),
    (ost_st.music_active and ost_st.ost_owns_bus and ost_st.ost_pending_decode == 0) implies
      (ost_st.ost_audible and ost_st.active_playing_id == ost_st.ost_current),
    ost_st.ost_owns_bus implies (ost_st.legacy_day_gain == 0 and ost_st.legacy_night_gain == 0),
  }

  val inv_kernel_guard_exact_var: bool =
    guard_st.guard_accepted_site implies guard_st.last_damage_arg_was_clamped

  val inv_audit3_all: bool = and {
    inv_sanctuary_ext_all_transitions,
    inv_autostart_save_safe,
    inv_death_conserves_cursor_and_craft,
    inv_ost_no_stale_skip_or_deadlock,
    inv_kernel_guard_exact_var,
  }

  val wit_audit3_exercised: bool = and {
    sanc_st.moved_hostile or sanc_st.knocked_hostile,
    sanc_st.split_slime_done,
    sanc_st.legacy_save_attempted and sanc_st.legacy_save_loaded,
    auto_st.autostart_pagehide_tested,
    death_st.death_at_cap_tested,
    ost_st.stale_end_tested,
    ost_st.fade_resume_tested,
    ost_st.day_night_ost_tested,
    guard_st.guard_unrelated_rejected,
  }
}
