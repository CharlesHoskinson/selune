///|
/// SelûneCraft v2 Verified Pure-Integer Survival Kernel (`SC2-002`, `SC2-005`,
/// `SC2-006`, `SC2-008`, `SC2-009`, `SC2-016`).
///
/// Zero imports (prelude only) so `moon prove` sees pure integer arithmetic
/// and discharges every Level 3 obligation live via Z3 without axioms.

///|
/// Clamps a vital value (health or hunger) into the closed range `[0, 20]`.
pub fn clamp_vital(v : Int) -> Int where {
  proof_ensure: res => 0 <= res &&
    res <= 20 &&
    (if 0 <= v && v <= 20 { res == v } else { true }),
} {
  if v < 0 {
    0
  } else if v > 20 {
    20
  } else {
    v
  }
}

///|
/// Applies nonnegative damage `dmg` to `health` in `[0, 20]`, clamping at 0
/// without underflow and never increasing health.
pub fn apply_damage(health : Int, dmg : Int) -> Int where {
  proof_require: 0 <= health && health <= 20 && dmg >= 0,
  proof_ensure: res => 0 <= res &&
    res <= 20 &&
    res <= health &&
    (if dmg >= health { res == 0 } else { res == health - dmg }),
} {
  if dmg >= health {
    0
  } else {
    clamp_vital(health - dmg)
  }
}

///|
/// Applies nonnegative food value `food` to `hunger` in `[0, 20]`, clamping at
/// 20 without overflow and never decreasing hunger.
pub fn apply_food(hunger : Int, food : Int) -> Int where {
  proof_require: 0 <= hunger && hunger <= 20 && food >= 0,
  proof_ensure: res => 0 <= res &&
    res <= 20 &&
    res >= hunger &&
    (if food >= 20 - hunger { res == 20 } else { res == hunger + food }),
} {
  if food >= 20 - hunger {
    20
  } else {
    clamp_vital(hunger + food)
  }
}

///|
/// Merges two nonnegative stacks `a` and `b` up to `max` (`1` or `64`),
/// returning `(merged, remainder)` while conserving total item count.
pub fn merge_stacks(a : Int, b : Int, max : Int) -> (Int, Int) where {
  proof_require: 0 <= a &&
    a <= 64 &&
    0 <= b &&
    b <= 64 &&
    (if max == 1 { true } else { max == 64 }),
  proof_ensure: res => match res {
    (first, rem) =>
      0 <= first && 0 <= rem && first <= max && first + rem == a + b
  },
} {
  let total = a + b
  if total <= max {
    (total, 0)
  } else {
    (max, total - max)
  }
}

///|
/// Splits a stack of `count` in `[1, 64]` into `(taken, remaining)` where
/// `taken = ceil(count / 2)`, conserving total item count.
pub fn split_stack(count : Int) -> (Int, Int) where {
  proof_require: 1 <= count && count <= 64,
  proof_ensure: res => match res {
    (take, rest) =>
      0 <= take && 0 <= rest && take + rest == count && take >= rest
  },
} {
  let take = (count + 1) / 2
  (take, count - take)
}

///|
/// Transfers up to `amount` items from `src` to `dst` subject to `max_stack`
/// (`1..64`), conserving `src + dst` and respecting slot limits.
pub fn transfer(
  src : Int,
  dst : Int,
  amount : Int,
  max_stack : Int,
) -> (Int, Int) where {
  proof_require: 1 <= max_stack &&
    max_stack <= 64 &&
    0 <= src &&
    src <= max_stack &&
    0 <= dst &&
    dst <= max_stack &&
    0 <= amount &&
    amount <= 64,
  proof_ensure: res => match res {
    (next_src, next_dst) =>
      0 <= next_src &&
      next_src <= max_stack &&
      0 <= next_dst &&
      next_dst <= max_stack &&
      next_src + next_dst == src + dst &&
      next_src <= src &&
      next_dst >= dst
  },
} {
  let room = max_stack - dst
  let avail = if amount < src { amount } else { src }
  let moved = if avail < room { avail } else { room }
  (src - moved, dst + moved)
}

///|
/// Wears a tool with positive durability by exactly 1, guaranteeing
/// monotonicity and nonnegativity.
pub fn wear_tool(durability : Int) -> Int where {
  proof_require: durability >= 1,
  proof_ensure: res => res == durability - 1 && 0 <= res && res < durability,
} {
  durability - 1
}

///|
/// Advances one Silverfire Furnace step by `dt_ms` (at most 10,000 ms).
///
/// Returns `(new_in, new_fuel, new_out, new_burn_left_ms, new_progress_ms, smelted)`
/// where `smelted` is `0` or `1`, all counts remain bounded in `[0, 64]`,
/// timers remain bounded (`0 <= burn_left_ms <= 80000`, `0 <= progress_ms < 10000`),
/// fuel drops by at most 1, and `new_in + new_out == f_in + f_out` with
/// `new_in == f_in - smelted` and `new_out == f_out + smelted`.
pub fn furnace_tick(
  f_in : Int,
  f_fuel : Int,
  f_out : Int,
  burn_left_ms : Int,
  progress_ms : Int,
  dt_ms : Int,
  fuel_burn_ms : Int,
) -> (Int, Int, Int, Int, Int, Int) where {
  proof_require: 0 <= f_in &&
    f_in <= 64 &&
    0 <= f_fuel &&
    f_fuel <= 64 &&
    0 <= f_out &&
    f_out <= 64 &&
    0 <= burn_left_ms &&
    burn_left_ms <= 80000 &&
    0 <= progress_ms &&
    progress_ms < 10000 &&
    0 <= dt_ms &&
    dt_ms <= 10000 &&
    0 <= fuel_burn_ms &&
    fuel_burn_ms <= 80000,
  proof_ensure: res => match res {
    (ni, nf, no, nb, np, sm) =>
      0 <= ni &&
      ni <= 64 &&
      0 <= nf &&
      nf <= 64 &&
      0 <= no &&
      no <= 64 &&
      0 <= nb &&
      nb <= 80000 &&
      0 <= np &&
      np < 10000 &&
      0 <= sm &&
      sm <= 1 &&
      ni == f_in - sm &&
      no == f_out + sm &&
      ni + no == f_in + f_out &&
      nf <= f_fuel &&
      f_fuel - nf <= 1
  },
} {
  let (fuel, burn) = if burn_left_ms == 0 {
    if f_fuel > 0 && fuel_burn_ms > 0 && f_in > 0 && f_out < 64 {
      (f_fuel - 1, fuel_burn_ms)
    } else {
      (f_fuel, 0)
    }
  } else {
    (f_fuel, burn_left_ms)
  }
  if burn == 0 {
    (f_in, fuel, f_out, 0, 0, 0)
  } else {
    let step = if dt_ms < burn { dt_ms } else { burn }
    let rem_burn = burn - step
    if f_in > 0 && f_out < 64 {
      let next_p = progress_ms + step
      if next_p >= 10000 {
        let new_in = f_in - 1
        let new_out = f_out + 1
        let rem_p = if new_in > 0 && new_out < 64 { next_p - 10000 } else { 0 }
        (new_in, fuel, new_out, rem_burn, rem_p, 1)
      } else {
        (f_in, fuel, f_out, rem_burn, next_p, 0)
      }
    } else {
      (f_in, fuel, f_out, rem_burn, 0, 0)
    }
  }
}
