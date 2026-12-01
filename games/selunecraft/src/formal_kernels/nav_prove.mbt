///|
/// SelûneCraft Formal Z3-Proved Navigation, Input, Physics & Frame-Budget Kernel.
///
/// Pure integer/boolean arithmetic (zero imports) verified live via `moon prove`
/// (Why3 + Z3 SMT) under both default and `prelude_proof_machine_int` preludes.
/// Implements all 6 navigation/input/physics/budget contracts from
/// `CELL15-SHARED-CONTRACTS.md` Section 1 and `SOL-NAV-AUDIO-MODELING-SPEC.md` Section 5.

///|
/// Evaluates pointer-lock request authorization policy (`SC2-NAV-011`).
///
/// Returns:
/// - `0`: deny (spent activation, pending request, invalid/exhausted 2 s call cap,
///   or active Escape cooldown),
/// - `1`: allow standard `requestPointerLock()`,
/// - `2`: allow raw `requestPointerLock({ unadjustedMovement: true })` only when
///   `want_raw && !raw_unsupported`.
pub fn nav_lock_policy(
  has_activation : Bool,
  want_raw : Bool,
  raw_unsupported : Bool,
  pending : Bool,
  calls_in_2s : Int,
  escape_cooldown_remaining_ms : Int,
) -> Int where {
  proof_ensure: res => 0 <= res &&
    res <= 2 &&
    (if !has_activation ||
      pending ||
      calls_in_2s < 0 ||
      calls_in_2s >= 9 ||
      escape_cooldown_remaining_ms > 0 {
      res == 0
    } else if want_raw && !raw_unsupported {
      res == 2
    } else {
      res == 1
    }) &&
    (if !has_activation { res == 0 } else { true }) &&
    (if pending { res == 0 } else { true }) &&
    (if calls_in_2s < 0 || calls_in_2s >= 9 { res == 0 } else { true }) &&
    (if escape_cooldown_remaining_ms > 0 { res == 0 } else { true }) &&
    (if raw_unsupported { res != 2 } else { true }) &&
    (if !want_raw { res != 2 } else { true }) &&
    (if res == 2 {
      has_activation &&
      !pending &&
      0 <= calls_in_2s &&
      calls_in_2s < 9 &&
      escape_cooldown_remaining_ms <= 0 &&
      want_raw &&
      !raw_unsupported
    } else {
      true
    }) &&
    (if res > 0 {
      has_activation &&
      !pending &&
      0 <= calls_in_2s &&
      calls_in_2s < 9 &&
      escape_cooldown_remaining_ms <= 0
    } else {
      true
    }),
} {
  if !has_activation ||
    pending ||
    calls_in_2s < 0 ||
    calls_in_2s >= 9 ||
    escape_cooldown_remaining_ms > 0 {
    0
  } else if want_raw && !raw_unsupported {
    2
  } else {
    1
  }
}

///|
/// Filters a pointer-motion sample through finite validation, extreme-warp
/// rejection (`> 600 px` per axis), first-nonzero-in-grace guard, and
/// grace (`[-120, 120]`) / steady (`[-450, 450]`) delta clamping (`SC2-NAV-012`).
///
/// Returns `(clamped_dx, clamped_dy, next_drop_first_nonzero, accepted)`.
pub fn nav_zero_sample_step(
  raw_dx : Int,
  raw_dy : Int,
  is_finite : Bool,
  in_grace : Bool,
  drop_first_nonzero : Bool,
) -> (Int, Int, Bool, Bool) where {
  proof_ensure: res => match res {
    (cx, cy, next_drop, accepted) =>
      -450 <= cx &&
      cx <= 450 &&
      -450 <= cy &&
      cy <= 450 &&
      (if in_grace {
        -120 <= cx && cx <= 120 && -120 <= cy && cy <= 120
      } else {
        true
      }) &&
      (if !drop_first_nonzero { !next_drop } else { true }) &&
      (if !accepted { cx == 0 && cy == 0 } else { true }) &&
      (if !is_finite || (raw_dx == 0 && raw_dy == 0) {
        !accepted && cx == 0 && cy == 0 && next_drop == drop_first_nonzero
      } else {
        true
      }) &&
      (if raw_dx < -600 || raw_dx > 600 || raw_dy < -600 || raw_dy > 600 {
        !accepted && cx == 0 && cy == 0 && next_drop == drop_first_nonzero
      } else {
        true
      }) &&
      (if is_finite &&
        !(raw_dx == 0 && raw_dy == 0) &&
        -600 <= raw_dx &&
        raw_dx <= 600 &&
        -600 <= raw_dy &&
        raw_dy <= 600 &&
        in_grace &&
        drop_first_nonzero {
        !accepted && cx == 0 && cy == 0 && !next_drop
      } else {
        true
      }) &&
      (if is_finite &&
        !(raw_dx == 0 && raw_dy == 0) &&
        -600 <= raw_dx &&
        raw_dx <= 600 &&
        -600 <= raw_dy &&
        raw_dy <= 600 &&
        in_grace &&
        !drop_first_nonzero {
        accepted &&
        !next_drop &&
        (if -120 <= raw_dx && raw_dx <= 120 {
          cx == raw_dx
        } else if raw_dx < -120 {
          cx == -120
        } else {
          cx == 120
        }) &&
        (if -120 <= raw_dy && raw_dy <= 120 {
          cy == raw_dy
        } else if raw_dy < -120 {
          cy == -120
        } else {
          cy == 120
        })
      } else {
        true
      }) &&
      (if is_finite &&
        !(raw_dx == 0 && raw_dy == 0) &&
        -600 <= raw_dx &&
        raw_dx <= 600 &&
        -600 <= raw_dy &&
        raw_dy <= 600 &&
        !in_grace {
        accepted &&
        !next_drop &&
        (if -450 <= raw_dx && raw_dx <= 450 {
          cx == raw_dx
        } else if raw_dx < -450 {
          cx == -450
        } else {
          cx == 450
        }) &&
        (if -450 <= raw_dy && raw_dy <= 450 {
          cy == raw_dy
        } else if raw_dy < -450 {
          cy == -450
        } else {
          cy == 450
        })
      } else {
        true
      }) &&
      (if accepted {
        is_finite &&
        -600 <= raw_dx &&
        raw_dx <= 600 &&
        -600 <= raw_dy &&
        raw_dy <= 600 &&
        !(in_grace && drop_first_nonzero) &&
        !next_drop &&
        !(cx == 0 && cy == 0)
      } else {
        true
      })
  },
} {
  if !is_finite || (raw_dx == 0 && raw_dy == 0) {
    (0, 0, drop_first_nonzero, false)
  } else if raw_dx < -600 || raw_dx > 600 || raw_dy < -600 || raw_dy > 600 {
    (0, 0, drop_first_nonzero, false)
  } else if in_grace && drop_first_nonzero {
    (0, 0, false, false)
  } else if in_grace {
    let cx = if raw_dx < -120 {
      -120
    } else if raw_dx > 120 {
      120
    } else {
      raw_dx
    }
    let cy = if raw_dy < -120 {
      -120
    } else if raw_dy > 120 {
      120
    } else {
      raw_dy
    }
    (cx, cy, false, true)
  } else {
    (clamp_delta(raw_dx), clamp_delta(raw_dy), false, true)
  }
}

///|
/// Internal proved yaw-wrapping helper isolating `% 6283` modular arithmetic
/// from caller branching and sensitivity multiplication (`SC2-NAV-001`).
fn wrap_yaw_mrad(raw_yaw : Int) -> Int where {
  proof_require: -2000000 <= raw_yaw && raw_yaw <= 2000000,
  proof_ensure: res => -3141 <= res &&
    res <= 3141 &&
    (raw_yaw - res) % 6283 == 0 &&
    (if -3141 <= raw_yaw && raw_yaw <= 3141 { res == raw_yaw } else { true }),
} {
  let rem = raw_yaw % 6283
  if rem > 3141 {
    rem - 6283
  } else if rem < -3141 {
    rem + 6283
  } else {
    rem
  }
}

///|
/// Applies one current-epoch look delta to `(yaw_mrad, pitch_mrad)` and publishes
/// bounded angles (`SC2-NAV-001`, `SC2-NAV-009`).
///
/// Stale-epoch samples (`sample_epoch != current_epoch`) are rejected without
/// mutating bounded published angles. Current-epoch samples wrap yaw into the
/// exact `6283`-mrad period `[-3141, 3141]` (subset of `[-3142, 3142]`) and
/// clamp pitch via `apply_pitch_step_mrad` into `[-1540, 1540]`.
pub fn nav_frame_heading(
  yaw_mrad : Int,
  pitch_mrad : Int,
  dx : Int,
  dy : Int,
  sens_mrad_per_px : Int,
  invert_y : Bool,
  sample_epoch : Int,
  current_epoch : Int,
) -> (Int, Int, Bool) where {
  proof_require: -1000000 <= yaw_mrad && yaw_mrad <= 1000000,
  proof_ensure: res => match res {
    (next_yaw, next_pitch, applied) =>
      -3141 <= next_yaw &&
      next_yaw <= 3141 &&
      -1540 <= next_pitch &&
      next_pitch <= 1540 &&
      applied == (sample_epoch == current_epoch) &&
      (if sample_epoch != current_epoch {
        !applied &&
        (yaw_mrad - next_yaw) % 6283 == 0 &&
        (if -3141 <= yaw_mrad && yaw_mrad <= 3141 {
          next_yaw == yaw_mrad
        } else {
          true
        }) &&
        (if -1540 <= pitch_mrad && pitch_mrad <= 1540 {
          next_pitch == pitch_mrad
        } else if pitch_mrad < -1540 {
          next_pitch == -1540
        } else {
          next_pitch == 1540
        })
      } else {
        applied &&
        (if dx == 0 && -3141 <= yaw_mrad && yaw_mrad <= 3141 {
          next_yaw == yaw_mrad
        } else {
          true
        }) &&
        (if sens_mrad_per_px <= 0 && -3141 <= yaw_mrad && yaw_mrad <= 3141 {
          next_yaw == yaw_mrad
        } else {
          true
        }) &&
        (if dy == 0 && -1540 <= pitch_mrad && pitch_mrad <= 1540 {
          next_pitch == pitch_mrad
        } else {
          true
        }) &&
        (if sens_mrad_per_px <= 0 && -1540 <= pitch_mrad && pitch_mrad <= 1540 {
          next_pitch == pitch_mrad
        } else {
          true
        }) &&
        (if -450 <= dx &&
          dx <= 450 &&
          0 <= sens_mrad_per_px &&
          sens_mrad_per_px <= 10 {
          (yaw_mrad - dx * sens_mrad_per_px - next_yaw) % 6283 == 0 &&
          (if -3141 <= yaw_mrad - dx * sens_mrad_per_px &&
            yaw_mrad - dx * sens_mrad_per_px <= 3141 {
            next_yaw == yaw_mrad - dx * sens_mrad_per_px
          } else {
            true
          })
        } else {
          true
        }) &&
        (if dx > 450 && 0 <= sens_mrad_per_px && sens_mrad_per_px <= 10 {
          (yaw_mrad - 450 * sens_mrad_per_px - next_yaw) % 6283 == 0
        } else {
          true
        }) &&
        (if dx < -450 && 0 <= sens_mrad_per_px && sens_mrad_per_px <= 10 {
          (yaw_mrad + 450 * sens_mrad_per_px - next_yaw) % 6283 == 0
        } else {
          true
        })
      })
  },
} {
  let cpitch = clamp_pitch_mrad(pitch_mrad)
  if sample_epoch != current_epoch {
    (wrap_yaw_mrad(yaw_mrad), cpitch, false)
  } else {
    let cdx = clamp_delta(dx)
    let csens = if sens_mrad_per_px < 0 {
      0
    } else if sens_mrad_per_px > 10 {
      10
    } else {
      sens_mrad_per_px
    }
    proof_assert -4500 <= cdx * csens && cdx * csens <= 4500
    let raw_yaw = yaw_mrad - cdx * csens
    let wrapped = wrap_yaw_mrad(raw_yaw)
    let next_pitch = apply_pitch_step_mrad(cpitch, dy, csens, invert_y)
    (wrapped, next_pitch, true)
  }
}

///|
/// Advances input ownership epoch monotonically on ownership loss while clearing
/// held controls and press/drag/mining state without erasing bounded published
/// angles (`SC2-NAV-003`, `SC2-NAV-007`).
///
/// Returns `(next_epoch, kept_yaw_mrad, kept_pitch_mrad, held_cleared, press_cleared)`.
pub fn nav_reset_epoch(
  current_epoch : Int,
  yaw_mrad : Int,
  pitch_mrad : Int,
) -> (Int, Int, Int, Bool, Bool) where {
  proof_require: current_epoch <= 1000000000 &&
    -1000000 <= yaw_mrad &&
    yaw_mrad <= 1000000,
  proof_ensure: res => match res {
    (next_epoch, kept_yaw, kept_pitch, held_cleared, press_cleared) =>
      next_epoch >= 1 &&
      next_epoch > current_epoch &&
      (if current_epoch < 0 {
        next_epoch == 1
      } else {
        next_epoch == current_epoch + 1
      }) &&
      -3141 <= kept_yaw &&
      kept_yaw <= 3141 &&
      (yaw_mrad - kept_yaw) % 6283 == 0 &&
      (if -3141 <= yaw_mrad && yaw_mrad <= 3141 {
        kept_yaw == yaw_mrad
      } else {
        true
      }) &&
      -1540 <= kept_pitch &&
      kept_pitch <= 1540 &&
      (if -1540 <= pitch_mrad && pitch_mrad <= 1540 {
        kept_pitch == pitch_mrad
      } else if pitch_mrad < -1540 {
        kept_pitch == -1540
      } else {
        kept_pitch == 1540
      }) &&
      held_cleared &&
      press_cleared
  },
} {
  let next_epoch = if current_epoch < 0 { 1 } else { current_epoch + 1 }
  let kept_yaw = wrap_yaw_mrad(yaw_mrad)
  (next_epoch, kept_yaw, clamp_pitch_mrad(pitch_mrad), true, true)
}

///|
/// Admits a declared work slice (`cost_us`) against remaining foreground frame
/// budget (`budget_us - used_us`) without overflow (`SC2-NAV-013`).
///
/// Returns `(next_used_us, admitted)`, preserving `used_us` on refusal.
pub fn budgeted_slice_admit(
  used_us : Int,
  cost_us : Int,
  budget_us : Int,
) -> (Int, Bool) where {
  proof_ensure: res => match res {
    (next_used, admitted) =>
      next_used >= used_us &&
      (if !admitted { next_used == used_us } else { true }) &&
      (if used_us < 0 || cost_us < 0 || budget_us < 0 || used_us > budget_us {
        !admitted && next_used == used_us
      } else {
        admitted == (cost_us <= budget_us - used_us) &&
        0 <= next_used &&
        next_used <= budget_us &&
        (if admitted {
          next_used == used_us + cost_us && cost_us <= budget_us - used_us
        } else {
          next_used == used_us && cost_us > budget_us - used_us
        })
      }) &&
      (if admitted {
        0 <= used_us &&
        0 <= cost_us &&
        0 <= budget_us &&
        used_us <= budget_us &&
        cost_us <= budget_us - used_us &&
        next_used == used_us + cost_us &&
        next_used <= budget_us
      } else {
        true
      })
  },
} {
  if used_us < 0 || cost_us < 0 || budget_us < 0 || used_us > budget_us {
    (used_us, false)
  } else if cost_us <= budget_us - used_us {
    (used_us + cost_us, true)
  } else {
    (used_us, false)
  }
}

///|
/// Evaluates upward water-exit bank-clearance assist (`SC2-NAV-013`).
///
/// Offers upward velocity (`5200` mm/s) ONLY when `in_water && jump_held &&
/// headroom_clear && !wall_blocked` and the bank ledge is in `[0, 1600]` mm
/// above the player's feet (`bank_top_mm - player_y_mm`). Preserves blocked-bank
/// collision (`(0, false)`) whenever `!headroom_clear || wall_blocked`.
pub fn water_exit_clearance(
  in_water : Bool,
  jump_held : Bool,
  player_y_mm : Int,
  bank_top_mm : Int,
  headroom_clear : Bool,
  wall_blocked : Bool,
) -> (Int, Bool) where {
  proof_require: -10000000 <= player_y_mm &&
    player_y_mm <= 10000000 &&
    -10000000 <= bank_top_mm &&
    bank_top_mm <= 10000000,
  proof_ensure: res => match res {
    (boost_vy, assist_applied) =>
      0 <= boost_vy &&
      boost_vy <= 5200 &&
      (if assist_applied { boost_vy == 5200 } else { boost_vy == 0 }) &&
      (if !headroom_clear || wall_blocked {
        !assist_applied && boost_vy == 0
      } else {
        true
      }) &&
      (if !in_water || !jump_held {
        !assist_applied && boost_vy == 0
      } else {
        true
      }) &&
      (if bank_top_mm < player_y_mm || bank_top_mm - player_y_mm > 1600 {
        !assist_applied && boost_vy == 0
      } else {
        true
      }) &&
      assist_applied == (
        in_water &&
        jump_held &&
        headroom_clear &&
        !wall_blocked &&
        bank_top_mm - player_y_mm >= 0 &&
        bank_top_mm - player_y_mm <= 1600
      )
  },
} {
  let diff = bank_top_mm - player_y_mm
  if in_water &&
    jump_held &&
    headroom_clear &&
    !wall_blocked &&
    diff >= 0 &&
    diff <= 1600 {
    (5200, true)
  } else {
    (0, false)
  }
}
