///|
/// Pure-integer formally verified contracts for SelûneCraft Survival Depth
/// (`SCG-001`, `SCG-002`, `SCG-003`, `SCG-011`, `SCG-012`, `SCG-014`, `SCG-016`, `SCG-017`).
/// Discharged via `moon prove` (Why3 + Z3) and called directly by production code.
/// Note: Uses linear bounds `0 <= flag && flag <= 1` rather than trailing `&& (flag == 0 || flag == 1)`
/// to avoid the MoonBit 1.0 RC1 WhyML printer precedence bug that omits RHS parens around `\/`.

///|
/// `SCG-017`: Door placement validity predicate.
/// Returns `1` iff the floor below is solid support, both lower and upper cells
/// are open (`Air`/`Water`), and `1 <= y < world_h - 1`.
pub fn door_placement_valid(
  floor_solid : Int32,
  lower_open : Int32,
  upper_open : Int32,
  y : Int32,
  world_h : Int32,
) -> Int32 where {
  proof_require: 0 <= floor_solid &&
  floor_solid <= 1 &&
  0 <= lower_open &&
  lower_open <= 1 &&
  0 <= upper_open &&
  upper_open <= 1 &&
  4 <= world_h &&
  world_h <= 1024,
  proof_ensure: res => {
    0 <= res &&
    res <= 1 &&
    (if floor_solid == 0 { res == 0 } else { true }) &&
    (if lower_open == 0 { res == 0 } else { true }) &&
    (if upper_open == 0 { res == 0 } else { true }) &&
    (if y < 1 { res == 0 } else { true }) &&
    (if y >= world_h - 1 { res == 0 } else { true }) &&
    (if floor_solid == 1 &&
      lower_open == 1 &&
      upper_open == 1 &&
      y >= 1 &&
      y < world_h - 1 {
      res == 1
    } else {
      res == 0
    })
  },
} {
  if floor_solid == 1 &&
    lower_open == 1 &&
    upper_open == 1 &&
    y >= 1 &&
    y < world_h - 1 {
    1
  } else {
    0
  }
}

///|
/// `SCG-017`: Door drop count when the floor beneath a door is mined.
/// Guarantees at most 1 door item is recovered (`0 <= res <= 1`).
pub fn door_floor_removed_drops(
  has_lower_door_above : Int32,
  drops_blocks : Int32,
) -> Int32 where {
  proof_require: 0 <= has_lower_door_above &&
  has_lower_door_above <= 1 &&
  0 <= drops_blocks &&
  drops_blocks <= 1,
  proof_ensure: res => {
    0 <= res &&
    res <= 1 &&
    (if has_lower_door_above == 1 && drops_blocks == 1 {
      res == 1
    } else {
      res == 0
    })
  },
} {
  if has_lower_door_above == 1 && drops_blocks == 1 {
    1
  } else {
    0
  }
}

///|
/// `SCG-003`: Conservation of mob loot across immediate pool delivery and pending queue.
/// Returns `(delivered, next_pending)` where `delivered + next_pending == produced + pending`,
/// `0 <= delivered <= pool_free`, and `next_pending >= 0`.
pub fn loot_pool_queue_step(
  produced : Int32,
  pool_free : Int32,
  pending : Int32,
) -> (Int32, Int32) where {
  proof_require: 0 <= produced &&
  produced <= 64 &&
  0 <= pool_free &&
  pool_free <= 256 &&
  0 <= pending &&
  pending <= 1024,
  proof_ensure: res => {
    match res {
      (delivered, next_pending) =>
        0 <= delivered &&
        delivered <= pool_free &&
        delivered <= produced &&
        0 <= next_pending &&
        delivered + next_pending == produced + pending &&
        (if pool_free == 0 {
          delivered == 0 && next_pending == produced + pending
        } else {
          true
        })
    }
  },
} {
  let delivered = if produced <= pool_free { produced } else { pool_free }
  let overflow = produced - delivered
  (delivered, pending + overflow)
}

///|
/// `SCG-003`: Draining queued pending mob loot once pool capacity returns.
/// Delivers `min(pending, pool_free)` items exactly once and conserves `delivered + rem == pending`.
pub fn loot_pool_drain_step(
  pending : Int32,
  pool_free : Int32,
) -> (Int32, Int32) where {
  proof_require: 0 <= pending &&
  pending <= 1024 &&
  0 <= pool_free &&
  pool_free <= 256,
  proof_ensure: res => {
    match res {
      (delivered, rem) =>
        0 <= delivered &&
        0 <= rem &&
        delivered <= pool_free &&
        delivered <= pending &&
        delivered + rem == pending &&
        (if pending <= pool_free {
          rem == 0 && delivered == pending
        } else {
          true
        })
    }
  },
} {
  let delivered = if pending <= pool_free { pending } else { pool_free }
  (delivered, pending - delivered)
}

///|
/// `SCG-001`: Atomic double-buffered A/B save slot commit step.
/// Returns `(committed, next_buf, next_rev)`. If staging fails, index write fails,
/// or a racing write is detected (`raced == 1`), the prior buffer and revision stay untouched.
pub fn slot_ab_commit_step(
  active_buf : Int32,
  active_rev : Int32,
  stage_ok : Int32,
  index_ok : Int32,
  raced : Int32,
) -> (Int32, Int32, Int32) where {
  proof_require: 0 <= active_buf &&
  active_buf <= 1 &&
  0 <= active_rev &&
  active_rev <= 1000000 &&
  0 <= stage_ok &&
  stage_ok <= 1 &&
  0 <= index_ok &&
  index_ok <= 1 &&
  0 <= raced &&
  raced <= 1,
  proof_ensure: res => {
    match res {
      (committed, next_buf, next_rev) =>
        0 <= committed &&
        committed <= 1 &&
        0 <= next_buf &&
        next_buf <= 1 &&
        next_rev >= active_rev &&
        (if stage_ok == 1 && index_ok == 1 && raced == 0 {
          committed == 1 &&
          next_buf == 1 - active_buf &&
          next_rev == active_rev + 1
        } else {
          committed == 0 && next_buf == active_buf && next_rev == active_rev
        })
    }
  },
} {
  if stage_ok == 1 && index_ok == 1 && raced == 0 {
    (1, 1 - active_buf, active_rev + 1)
  } else {
    (0, active_buf, active_rev)
  }
}

///|
/// `SCG-016`: Bounded shrine workshop tool repair.
/// Restores up to `restore_amount` durability capped at `max_dur`, consuming exactly
/// `material_cost` units iff `workshop_restored == 1 && material_avail >= material_cost && cur_dur < max_dur`.
pub fn shrine_repair_step(
  workshop_restored : Int32,
  cur_dur : Int32,
  max_dur : Int32,
  restore_amount : Int32,
  material_avail : Int32,
  material_cost : Int32,
) -> (Int32, Int32, Int32) where {
  proof_require: 0 <= workshop_restored &&
  workshop_restored <= 1 &&
  1 <= max_dur &&
  max_dur <= 10000 &&
  1 <= cur_dur &&
  cur_dur <= max_dur &&
  1 <= restore_amount &&
  restore_amount <= 10000 &&
  0 <= material_avail &&
  material_avail <= 2304 &&
  1 <= material_cost &&
  material_cost <= 64,
  proof_ensure: res => {
    match res {
      (ok, next_dur, next_mat) =>
        0 <= ok &&
        ok <= 1 &&
        cur_dur <= next_dur &&
        next_dur <= max_dur &&
        0 <= next_mat &&
        next_mat <= material_avail &&
        (if workshop_restored == 1 &&
          cur_dur < max_dur &&
          material_avail >= material_cost {
          ok == 1 && next_mat == material_avail - material_cost
        } else {
          ok == 0 && next_dur == cur_dur && next_mat == material_avail
        })
    }
  },
} {
  if workshop_restored == 1 &&
    cur_dur < max_dur &&
    material_avail >= material_cost {
    let added = cur_dur + restore_amount
    let next_dur = if added > max_dur { max_dur } else { added }
    (1, next_dur, material_avail - material_cost)
  } else {
    (0, cur_dur, material_avail)
  }
}

///|
/// `SCG-012`: Combat vs. mining exclusivity on an attack press.
/// When an attack targets any mob (including temporarily invulnerable), combat owns
/// the press (`combat_locked == 1`, `mining_allowed == 0`) until press release.
pub fn combat_mining_dispatch(
  press_active : Int32,
  prev_combat_lock : Int32,
  mob_in_arc : Int32,
  mob_invuln : Int32,
) -> (Int32, Int32, Int32) where {
  proof_require: 0 <= press_active &&
  press_active <= 1 &&
  0 <= prev_combat_lock &&
  prev_combat_lock <= 1 &&
  0 <= mob_in_arc &&
  mob_in_arc <= 1 &&
  0 <= mob_invuln &&
  mob_invuln <= 1,
  proof_ensure: res => {
    match res {
      (next_lock, mining_ok, glance) =>
        0 <= next_lock &&
        next_lock <= 1 &&
        0 <= mining_ok &&
        mining_ok <= 1 &&
        0 <= glance &&
        glance <= 1 &&
        (if press_active == 0 {
          next_lock == 0 && mining_ok == 0 && glance == 0
        } else {
          next_lock + mining_ok == 1 &&
          (if prev_combat_lock == 1 {
            next_lock == 1 && mining_ok == 0 && glance == 0
          } else if mob_in_arc == 1 && mob_invuln == 1 {
            next_lock == 1 && mining_ok == 0 && glance == 1
          } else if mob_in_arc == 1 && mob_invuln == 0 {
            next_lock == 1 && mining_ok == 0 && glance == 0
          } else {
            next_lock == 0 && mining_ok == 1 && glance == 0
          })
        })
    }
  },
} {
  if press_active == 0 {
    (0, 0, 0)
  } else if prev_combat_lock == 1 {
    (1, 0, 0)
  } else if mob_in_arc == 1 {
    if mob_invuln == 1 {
      (1, 0, 1)
    } else {
      (1, 0, 0)
    }
  } else {
    (0, 1, 0)
  }
}

///|
/// `SCG-014`: One-time discovery reward claim transition.
/// Guarantees a claimed reward cannot be granted twice and total claims grow by at most 1.
pub fn discovery_claim_step(
  already_claimed : Int32,
  total_claimed : Int32,
) -> (Int32, Int32, Int32) where {
  proof_require: 0 <= already_claimed &&
  already_claimed <= 1 &&
  0 <= total_claimed &&
  total_claimed <= 64,
  proof_ensure: res => {
    match res {
      (granted, next_claimed, next_total) =>
        0 <= granted &&
        granted <= 1 &&
        0 <= next_claimed &&
        next_claimed <= 1 &&
        next_claimed >= already_claimed &&
        next_total == total_claimed + granted &&
        (if already_claimed == 1 {
          granted == 0 && next_claimed == 1 && next_total == total_claimed
        } else {
          granted == 1 && next_claimed == 1 && next_total == total_claimed + 1
        })
    }
  },
} {
  if already_claimed == 1 {
    (0, 1, total_claimed)
  } else {
    (1, 1, total_claimed + 1)
  }
}

///|
/// `SCG-011`: Starroot growth stage step on moonrise (`0..=3`, where 3 is mature).
/// Advances by exactly 1 stage iff planted (`stage < 3`), watered (`watered == 1`),
/// and a moonrise edge occurs (`moonrise == 1`).
pub fn starroot_moonrise_step(
  stage : Int32,
  watered : Int32,
  moonrise : Int32,
) -> Int32 where {
  proof_require: 0 <= stage &&
  stage <= 3 &&
  0 <= watered &&
  watered <= 1 &&
  0 <= moonrise &&
  moonrise <= 1,
  proof_ensure: res => {
    0 <= res &&
    res <= 3 &&
    res >= stage &&
    res - stage <= 1 &&
    (if watered == 1 && moonrise == 1 && stage < 3 {
      res == stage + 1
    } else {
      res == stage
    })
  },
} {
  if watered == 1 && moonrise == 1 && stage < 3 {
    stage + 1
  } else {
    stage
  }
}
