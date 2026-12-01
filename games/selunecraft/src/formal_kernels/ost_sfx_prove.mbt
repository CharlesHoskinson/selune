///|
/// SelûneCraft Formal Z3-Proved Audio, OST Director & SFX Kernel.
///
/// Pure integer/boolean arithmetic (zero imports) matching
/// `CELL15-SHARED-CONTRACTS.md` (Section 1, contracts 7-20) and
/// `SOL-NAV-AUDIO-MODELING-SPEC.md` (Section 5).
/// Verified under both default `prelude_proof` and `prelude_proof_machine_int`
/// via `moon prove --frozen --deny-warn src/formal_kernels`.

///|
/// Reduces an asynchronous audio readiness event (`1`=ctx running,
/// `2`=ctx suspended, `3`=deck playing, `4`=deck stopped/blocked) into
/// `(next_ctx_running, next_deck_playing, applied)`.
///
/// Proves:
/// - stale attempt events (`event_attempt != current_attempt`) cannot mutate
///   either readiness flag and return `applied == false`,
/// - unknown event kinds cannot mutate state and return `applied == false`,
/// - context and deck readiness flags update strictly independently (at most
///   one flag changes per event).
pub fn audio_reduce_event(
  current_attempt : Int,
  event_attempt : Int,
  ctx_running : Bool,
  deck_playing : Bool,
  event_kind : Int,
) -> (Bool, Bool, Bool) where {
  proof_ensure: res => match res {
    (next_ctx, next_deck, applied) =>
      applied ==
      (event_attempt == current_attempt && 1 <= event_kind && event_kind <= 4) &&
      (if event_attempt != current_attempt {
        next_ctx == ctx_running && next_deck == deck_playing && !applied
      } else if event_kind == 1 {
        next_ctx && next_deck == deck_playing && applied
      } else if event_kind == 2 {
        !next_ctx && next_deck == deck_playing && applied
      } else if event_kind == 3 {
        next_ctx == ctx_running && next_deck && applied
      } else if event_kind == 4 {
        next_ctx == ctx_running && !next_deck && applied
      } else {
        next_ctx == ctx_running && next_deck == deck_playing && !applied
      }) &&
      (if !(next_ctx == ctx_running) { next_deck == deck_playing } else { true }) &&
      (if !(next_deck == deck_playing) { next_ctx == ctx_running } else { true })
  },
} {
  if event_attempt != current_attempt {
    (ctx_running, deck_playing, false)
  } else if event_kind == 1 {
    (true, deck_playing, true)
  } else if event_kind == 2 {
    (false, deck_playing, true)
  } else if event_kind == 3 {
    (ctx_running, true, true)
  } else if event_kind == 4 {
    (ctx_running, false, true)
  } else {
    (ctx_running, deck_playing, false)
  }
}

///|
/// Advances the audio silence-probe watchdog and returns
/// `(next_zero_windows, trigger_recovery)`.
///
/// Proves:
/// - inductive window count bounds `0 <= next_zero_windows <= 3`,
/// - stale/non-matching routes or pre-grace ticks preserve `zero_windows`
///   without triggering recovery or treating unrelated samples as signal proof,
/// - eligible positive OST RMS resets `next_zero_windows` to `0`,
/// - three consecutive eligible zero windows arm bounded recovery at most once
///   (`recovery_tried => !trigger_recovery`).
pub fn audio_probe_step(
  zero_windows : Int,
  current_route_match : Bool,
  elapsed_after_grace : Bool,
  ost_rms_positive : Bool,
  recovery_tried : Bool,
) -> (Int, Bool) where {
  proof_require: 0 <= zero_windows && zero_windows <= 3,
  proof_ensure: res => match res {
    (next_zeros, trigger_recovery) =>
      0 <= next_zeros &&
      next_zeros <= 3 &&
      (if !current_route_match || !elapsed_after_grace {
        next_zeros == zero_windows && !trigger_recovery
      } else if ost_rms_positive {
        next_zeros == 0 && !trigger_recovery
      } else {
        (if zero_windows < 3 {
          next_zeros == zero_windows + 1
        } else {
          next_zeros == 3
        }) &&
        trigger_recovery == (next_zeros == 3 && !recovery_tried)
      }) &&
      (if recovery_tried { !trigger_recovery } else { true }) &&
      (if trigger_recovery {
        current_route_match &&
        elapsed_after_grace &&
        !ost_rms_positive &&
        !recovery_tried &&
        next_zeros == 3 &&
        zero_windows >= 2
      } else {
        true
      })
  },
} {
  if !current_route_match || !elapsed_after_grace {
    (zero_windows, false)
  } else if ost_rms_positive {
    (0, false)
  } else {
    let next = if zero_windows < 0 {
      1
    } else if zero_windows < 3 {
      zero_windows + 1
    } else {
      3
    }
    (next, next >= 3 && !recovery_tried)
  }
}

///|
/// Computes the next audio lifecycle phase (`0`=Off/Muted, `1`=NeedsGesture,
/// `2`=Loading, `3`=Probing, `4`=DirectUnverified, `5`=Verified, `6`=Retry).
///
/// Proves:
/// - output remains in the closed phase domain `[0, 6]`,
/// - explicit mute always yields `0`,
/// - pre-deadline ticks preserve `phase`,
/// - checked deadlines offer `Retry (6)` strictly while `retries_used < max_retries`
///   and fall back to `NeedsGesture (1)` once the retry budget is exhausted.
pub fn audio_next_action(
  phase : Int,
  elapsed_ms : Int,
  deadline_ms : Int,
  muted : Bool,
  retries_used : Int,
  max_retries : Int,
) -> Int where {
  proof_require: 0 <= phase &&
    phase <= 6 &&
    0 <= elapsed_ms &&
    0 <= deadline_ms &&
    0 <= retries_used &&
    0 <= max_retries,
  proof_ensure: res => 0 <= res &&
    res <= 6 &&
    (if muted {
      res == 0
    } else if elapsed_ms < deadline_ms {
      res == phase
    } else if retries_used < max_retries {
      res == 6
    } else {
      res == 1
    }) &&
    (if !muted && elapsed_ms >= deadline_ms && retries_used >= max_retries {
      res == 1
    } else {
      true
    }) &&
    (if res == 6 && phase != 6 {
      !muted && elapsed_ms >= deadline_ms && retries_used < max_retries
    } else {
      true
    }),
} {
  if muted {
    0
  } else if elapsed_ms < deadline_ms {
    phase
  } else if retries_used < max_retries {
    6
  } else {
    1
  }
}

///|
/// Decides whether the always-reachable Enable/Retry Music prompt stays
/// visible in HUD/Pause/Settings.
///
/// Proves:
/// - disabled music or explicit mute hides the prompt,
/// - `DirectUnverified (4)` never hides the prompt while `wants_music && !muted`,
/// - `Verified (5)` hides the prompt only with an eligible current-route
///   observation (`has_qualified_signal == true`).
pub fn audio_prompt_visible(
  wants_music : Bool,
  muted : Bool,
  status : Int,
  has_qualified_signal : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (wants_music && !muted && !(status == 5 && has_qualified_signal)) &&
    (if !wants_music || muted { !res } else { true }) &&
    (if wants_music && !muted && status == 4 { res } else { true }) &&
    (if wants_music && !muted && !has_qualified_signal { res } else { true }) &&
    (if wants_music && !muted && !res {
      status == 5 && has_qualified_signal
    } else {
      true
    }),
} {
  if !wants_music || muted {
    false
  } else if status == 5 && has_qualified_signal {
    false
  } else {
    true
  }
}

///|
/// Admits an adaptive OST track replacement iff no crossfade is active,
/// candidate confirmation reached `>= 6000` ms, post-commit dwell meets
/// `>= 20000` ms (standard) or `>= 8000` ms (urgent)—both strictly exceeding
/// the `4000` ms crossfade—and rolling 60 s caps have capacity.
pub fn ost_switch_allowed(
  elapsed_since_commit_ms : Int,
  confirm_ms : Int,
  urgent : Bool,
  fade_active : Bool,
  adaptive_in_60s : Int,
  biome_in_60s : Int,
  is_biome_switch : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (!fade_active &&
    confirm_ms >= 6000 &&
    (if urgent {
      elapsed_since_commit_ms >= 8000
    } else {
      elapsed_since_commit_ms >= 20000
    }) &&
    adaptive_in_60s < 3 &&
    (if is_biome_switch && !urgent { biome_in_60s < 2 } else { true })) &&
    (if fade_active { !res } else { true }) &&
    (if confirm_ms < 6000 { !res } else { true }) &&
    (if elapsed_since_commit_ms <= 4000 { !res } else { true }) &&
    (if !urgent && elapsed_since_commit_ms < 20000 { !res } else { true }) &&
    (if urgent && elapsed_since_commit_ms < 8000 { !res } else { true }) &&
    (if adaptive_in_60s >= 3 { !res } else { true }) &&
    (if is_biome_switch && !urgent && biome_in_60s >= 2 { !res } else { true }) &&
    (if res { elapsed_since_commit_ms > 4000 } else { true }),
} {
  let min_dwell = if urgent { 8000 } else { 20000 }
  !fade_active &&
  confirm_ms >= 6000 &&
  elapsed_since_commit_ms >= min_dwell &&
  adaptive_in_60s < 3 &&
  (!is_biome_switch || urgent || biome_in_60s < 2)
}

///|
/// Classifies the effective OST biome (`0`=Moonmeadow,
/// `1`=SilverpineHighlands, `2`=StarlightCanyon) with inclusive `±45`
/// milli-unit deadbands around terrain climate thresholds (`360`, `640`, `540`).
///
/// Proves:
/// - output always stays in the valid biome domain `{0, 1, 2}`,
/// - inclusive deadband stability across `[315, 405]` (Silverpine seam),
///   `[595, 685]` (Starlight temperature seam with `moist <= 585`), and
///   `[495, 585]` (Starlight moisture seam with `temp >= 595`),
/// - unconditional entry past outer deadband edges (`temp < 315` -> `1`,
///   `temp > 685 && moist < 495` -> `2`, interior Moonmeadow -> `0`).
pub fn biome_hysteresis_step(
  temp_milli : Int,
  moist_milli : Int,
  prev_biome : Int,
) -> Int where {
  proof_ensure: res => 0 <= res &&
    res <= 2 &&
    (if temp_milli < 315 { res == 1 } else { true }) &&
    (if temp_milli > 685 && moist_milli < 495 { res == 2 } else { true }) &&
    (if 405 < temp_milli && temp_milli < 595 { res == 0 } else { true }) &&
    (if temp_milli > 405 && moist_milli > 585 { res == 0 } else { true }) &&
    (if prev_biome == 1 && temp_milli <= 405 { res == 1 } else { true }) &&
    (if prev_biome == 1 && temp_milli > 405 { res != 1 } else { true }) &&
    (if prev_biome == 2 && temp_milli >= 595 && moist_milli <= 585 {
      res == 2
    } else {
      true
    }) &&
    (if prev_biome == 2 && temp_milli < 595 { res != 2 } else { true }) &&
    (if prev_biome == 2 && moist_milli > 585 { res != 2 } else { true }) &&
    (if 315 <= temp_milli && temp_milli <= 405 && prev_biome == 0 {
      res == 0
    } else {
      true
    }) &&
    (if 595 <= temp_milli && temp_milli <= 685 && prev_biome == 0 {
      res == 0
    } else {
      true
    }) &&
    (if temp_milli >= 595 &&
      495 <= moist_milli &&
      moist_milli <= 585 &&
      prev_biome == 0 {
      res == 0
    } else {
      true
    }),
} {
  if prev_biome == 1 {
    if temp_milli <= 405 {
      1
    } else if temp_milli > 685 && moist_milli < 495 {
      2
    } else {
      0
    }
  } else if prev_biome == 2 {
    if temp_milli >= 595 && moist_milli <= 585 {
      2
    } else if temp_milli < 315 {
      1
    } else {
      0
    }
  } else if temp_milli < 315 {
    1
  } else if temp_milli > 685 && moist_milli < 495 {
    2
  } else {
    0
  }
}

///|
/// Enforces single-flight OST deck start/commit/cancel discipline
/// (`event_kind`: `0`=tick/prepare, `1`=commit started, `2`=failed/cancelled)
/// returning `(next_pending_attempt, keep_old_deck, issue_start)`.
///
/// Proves:
/// - at most one start is issued per positive attempt (subsequent ticks for
///   the same `current_attempt == pending_attempt` never re-issue),
/// - stale completion or cancellation (`pending_attempt == 0` or
///   `event_attempt != pending_attempt`) cannot mutate `pending_attempt` or
///   discard an active old deck,
/// - failure/cancellation (`event_kind == 2`) always preserves `old_deck_active`,
/// - only a matching commit (`event_kind == 1`) for a live pending attempt can
///   retire an active old deck.
pub fn ost_single_flight(
  current_attempt : Int,
  pending_attempt : Int,
  event_attempt : Int,
  old_deck_active : Bool,
  event_kind : Int,
) -> (Int, Bool, Bool) where {
  proof_require: pending_attempt >= 0,
  proof_ensure: res => match res {
    (next_pending, keep_old_deck, issue_start) =>
      next_pending >= 0 &&
      issue_start ==
      (event_kind == 0 &&
      current_attempt > 0 &&
      pending_attempt != current_attempt) &&
      (if issue_start {
        next_pending == current_attempt &&
        next_pending > 0 &&
        keep_old_deck == old_deck_active
      } else {
        true
      }) &&
      (if event_kind == 0 && current_attempt <= 0 {
        !issue_start &&
        next_pending == pending_attempt &&
        keep_old_deck == old_deck_active
      } else {
        true
      }) &&
      (if event_kind == 0 && pending_attempt == current_attempt {
        !issue_start &&
        next_pending == pending_attempt &&
        keep_old_deck == old_deck_active
      } else {
        true
      }) &&
      (if event_kind != 0 && pending_attempt == 0 {
        !issue_start &&
        next_pending == pending_attempt &&
        keep_old_deck == old_deck_active
      } else {
        true
      }) &&
      (if event_kind != 0 && event_attempt != pending_attempt {
        !issue_start &&
        next_pending == pending_attempt &&
        keep_old_deck == old_deck_active
      } else {
        true
      }) &&
      (if event_kind == 2 {
        !issue_start && keep_old_deck == old_deck_active
      } else {
        true
      }) &&
      (if event_kind == 1 &&
        pending_attempt > 0 &&
        event_attempt == pending_attempt {
        next_pending == 0 && !keep_old_deck && !issue_start
      } else {
        true
      }) &&
      (if old_deck_active && !keep_old_deck {
        event_kind == 1 &&
        pending_attempt > 0 &&
        event_attempt == pending_attempt &&
        next_pending == 0 &&
        !issue_start
      } else {
        true
      })
  },
} {
  if event_kind == 0 {
    if current_attempt <= 0 || pending_attempt == current_attempt {
      (pending_attempt, old_deck_active, false)
    } else {
      (current_attempt, old_deck_active, true)
    }
  } else if pending_attempt <= 0 || event_attempt != pending_attempt {
    (pending_attempt, old_deck_active, false)
  } else if event_kind == 1 {
    (0, false, false)
  } else if event_kind == 2 {
    (0, old_deck_active, false)
  } else {
    (pending_attempt, old_deck_active, false)
  }
}

///|
/// Internal proved helpers for each of the 8 piecewise-linear segments of
/// `equal_power_mix_envelope`, keeping each SMT verification condition small
/// and deterministic under `prelude_proof_machine_int`.
fn equal_power_seg_0(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414 &&
      (if u == 0 { out_g == 1000 && in_g == 0 } else { true })
  },
} {
  let out_g = 1000 - 19 * u / 125
  let in_g = 195 * u / 125
  proof_assert 981 <= out_g && out_g <= 1000 && 0 <= in_g && in_g <= 195
  (out_g, in_g)
}

///|
fn equal_power_seg_1(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414
  },
} {
  let out_g = 981 - 57 * u / 125
  let in_g = 195 + 188 * u / 125
  proof_assert 924 <= out_g && out_g <= 981 && 195 <= in_g && in_g <= 383
  (out_g, in_g)
}

///|
fn equal_power_seg_2(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414
  },
} {
  let out_g = 924 - 93 * u / 125
  let in_g = 383 + 173 * u / 125
  proof_assert 831 <= out_g && out_g <= 924 && 383 <= in_g && in_g <= 556
  (out_g, in_g)
}

///|
fn equal_power_seg_3(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414 &&
      (if u == 125 { out_g == 707 && in_g == 707 } else { true })
  },
} {
  let out_g = 831 - 124 * u / 125
  let in_g = 556 + 151 * u / 125
  proof_assert 707 <= out_g && out_g <= 831 && 556 <= in_g && in_g <= 707
  (out_g, in_g)
}

///|
fn equal_power_seg_4(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414
  },
} {
  let out_g = 707 - 151 * u / 125
  let in_g = 707 + 124 * u / 125
  proof_assert 556 <= out_g && out_g <= 707 && 707 <= in_g && in_g <= 831
  (out_g, in_g)
}

///|
fn equal_power_seg_5(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414
  },
} {
  let out_g = 556 - 173 * u / 125
  let in_g = 831 + 93 * u / 125
  proof_assert 383 <= out_g && out_g <= 556 && 831 <= in_g && in_g <= 924
  (out_g, in_g)
}

///|
fn equal_power_seg_6(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414
  },
} {
  let out_g = 383 - 188 * u / 125
  let in_g = 924 + 57 * u / 125
  proof_assert 195 <= out_g && out_g <= 383 && 924 <= in_g && in_g <= 981
  (out_g, in_g)
}

///|
fn equal_power_seg_7(u : Int) -> (Int, Int) where {
  proof_require: 0 <= u && u <= 125,
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414 &&
      (if u == 125 { out_g == 0 && in_g == 1000 } else { true })
  },
} {
  let out_g = 195 - 195 * u / 125
  let in_g = 981 + 19 * u / 125
  proof_assert 0 <= out_g && out_g <= 195 && 981 <= in_g && in_g <= 1000
  (out_g, in_g)
}

///|
/// Computes quantized equal-power crossfade gains `(out_gain_milli, in_gain_milli)`
/// for `progress_milli` clamped to `[0, 1000]` using an exact-knot 8-segment
/// piecewise-linear cosine/sine table (`[1000, 981, 924, 831, 707, 556, 383, 195, 0]`).
///
/// Proves:
/// - both gains stay strictly in `[0, 1000]`,
/// - sum of squared gains stays within `[950000, 1050000]` (within 5% of unity
///   equal power; table holds within 1.2%),
/// - correlated overlap peak sum satisfies `out_gain + in_gain <= 1414`,
/// - exact boundary values at `<= 0`, `500`, and `>= 1000`.
pub fn equal_power_mix_envelope(progress_milli : Int) -> (Int, Int) where {
  proof_ensure: res => match res {
    (out_g, in_g) =>
      0 <= out_g &&
      out_g <= 1000 &&
      0 <= in_g &&
      in_g <= 1000 &&
      950000 <= out_g * out_g + in_g * in_g &&
      out_g * out_g + in_g * in_g <= 1050000 &&
      out_g + in_g <= 1414 &&
      (if progress_milli <= 0 { out_g == 1000 && in_g == 0 } else { true }) &&
      (if progress_milli == 500 { out_g == 707 && in_g == 707 } else { true }) &&
      (if progress_milli >= 1000 { out_g == 0 && in_g == 1000 } else { true })
  },
} {
  let t = if progress_milli < 0 {
    0
  } else if progress_milli > 1000 {
    1000
  } else {
    progress_milli
  }
  if t <= 125 {
    equal_power_seg_0(t)
  } else if t <= 250 {
    equal_power_seg_1(t - 125)
  } else if t <= 375 {
    equal_power_seg_2(t - 250)
  } else if t <= 500 {
    equal_power_seg_3(t - 375)
  } else if t <= 625 {
    equal_power_seg_4(t - 500)
  } else if t <= 750 {
    equal_power_seg_5(t - 625)
  } else if t <= 875 {
    equal_power_seg_6(t - 750)
  } else {
    equal_power_seg_7(t - 875)
  }
}

///|
/// Computes clamped LUFS loudness trim `clamp(ref_lufs_milli - measured_lufs_milli, -15000, 6000)`.
///
/// Proves:
/// - output strictly lies in `[-15000, 6000]`,
/// - exact clamped `ref_lufs_milli - measured_lufs_milli` formula (hence
///   monotonically non-increasing in `measured_lufs_milli` and strictly
///   decreasing across the unclamped band),
/// - sign-correctness: quieter measured (`measured < ref`) yields positive trim,
///   matched (`measured == ref`) yields `0`, louder (`measured > ref`) yields
///   negative trim.
pub fn lufs_trim_delta(
  ref_lufs_milli : Int,
  measured_lufs_milli : Int,
) -> Int where {
  proof_require: -1000000 <= ref_lufs_milli &&
    ref_lufs_milli <= 1000000 &&
    -1000000 <= measured_lufs_milli &&
    measured_lufs_milli <= 1000000,
  proof_ensure: res => -15000 <= res &&
    res <= 6000 &&
    (if ref_lufs_milli - measured_lufs_milli < -15000 {
      res == -15000
    } else if ref_lufs_milli - measured_lufs_milli > 6000 {
      res == 6000
    } else {
      res == ref_lufs_milli - measured_lufs_milli
    }) &&
    (if ref_lufs_milli - measured_lufs_milli > -15000 {
      res > -15000
    } else {
      res == -15000
    }) &&
    (if ref_lufs_milli - measured_lufs_milli < 6000 {
      res < 6000
    } else {
      res == 6000
    }) &&
    (if measured_lufs_milli < ref_lufs_milli { res > 0 } else { true }) &&
    (if measured_lufs_milli == ref_lufs_milli { res == 0 } else { true }) &&
    (if measured_lufs_milli > ref_lufs_milli { res < 0 } else { true }),
} {
  let d = ref_lufs_milli - measured_lufs_milli
  if d < -15000 {
    -15000
  } else if d > 6000 {
    6000
  } else {
    d
  }
}

///|
/// Validates and clamps the master headroom & final limiter plan, returning
/// `(clamped_master_milli, clamped_downstream_milli, valid)`.
///
/// Proves:
/// - pre-limiter master stays in `[0, 1000]` (`<= 1.0`),
/// - post-compressor downstream gain is forced to `1000` (no downstream boost),
/// - aggregate product satisfies `clamped_master * clamped_downstream <= 1000000`,
/// - `valid` holds iff `downstream_boost_milli <= 1000`,
///   `limiter_thresh_milli_db <= -1500`, and `limiter_ratio >= 12`.
pub fn headroom_plan(
  master_milli : Int,
  downstream_boost_milli : Int,
  limiter_thresh_milli_db : Int,
  limiter_ratio : Int,
) -> (Int, Int, Bool) where {
  proof_ensure: res => match res {
    (clamped_master, clamped_downstream, valid) =>
      0 <= clamped_master &&
      clamped_master <= 1000 &&
      clamped_downstream == 1000 &&
      clamped_master * clamped_downstream <= 1000000 &&
      (if master_milli < 0 {
        clamped_master == 0
      } else if master_milli > 1000 {
        clamped_master == 1000
      } else {
        clamped_master == master_milli
      }) &&
      valid ==
      (downstream_boost_milli <= 1000 &&
      limiter_thresh_milli_db <= -1500 &&
      limiter_ratio >= 12) &&
      (if downstream_boost_milli > 1000 ||
        limiter_thresh_milli_db > -1500 ||
        limiter_ratio < 12 {
        !valid
      } else {
        valid
      })
  },
} {
  let m = if master_milli < 0 {
    0
  } else if master_milli > 1000 {
    1000
  } else {
    master_milli
  }
  let ok = downstream_boost_milli <= 1000 &&
    limiter_thresh_milli_db <= -1500 &&
    limiter_ratio >= 12
  (m, 1000, ok)
}

///|
/// Advances footstep stride with a 4-frame short airborne grace window,
/// returning `(next_accum_mm, next_air_frames, fired)`.
///
/// Proves:
/// - inductive bounds `0 <= next_accum_mm < 1650` and `0 <= next_air_frames <= 4`,
/// - inactive or flying state resets `(0, 0, false)`,
/// - grounded or swimming contact clears `next_air_frames == 0` and delegates
///   to `step_footstep_stride` (emitting iff `walk_accum_mm + horiz_dist_mm >= 1650`,
///   with post-fire carry `<= 825`),
/// - short airborne frames (`air_frames < 4`) retain `walk_accum_mm`, increment
///   `air_frames`, and do not fire,
/// - sustained airborne (`air_frames >= 4`) resets accumulator to `0` at cap `4`.
pub fn step_footstep_with_grace(
  walk_accum_mm : Int,
  horiz_dist_mm : Int,
  air_frames : Int,
  active : Bool,
  on_ground : Bool,
  in_water : Bool,
  flying : Bool,
) -> (Int, Int, Bool) where {
  proof_require: 0 <= walk_accum_mm &&
    walk_accum_mm < 1650 &&
    -100000 <= horiz_dist_mm &&
    horiz_dist_mm <= 100000 &&
    0 <= air_frames &&
    air_frames <= 4,
  proof_ensure: res => match res {
    (next_accum, next_air, fired) =>
      0 <= next_accum &&
      next_accum < 1650 &&
      0 <= next_air &&
      next_air <= 4 &&
      (if !active || flying {
        next_accum == 0 && next_air == 0 && !fired
      } else if on_ground || in_water {
        next_air == 0 &&
        (if horiz_dist_mm <= 0 {
          !fired && next_accum == walk_accum_mm
        } else {
          fired == (walk_accum_mm + horiz_dist_mm >= 1650) &&
          (if fired {
            next_accum <= 825
          } else {
            next_accum == walk_accum_mm + horiz_dist_mm
          })
        })
      } else if air_frames < 4 {
        next_accum == walk_accum_mm && next_air == air_frames + 1 && !fired
      } else {
        next_accum == 0 && next_air == 4 && !fired
      }) &&
      (if fired {
        active &&
        !flying &&
        !(!on_ground && !in_water) &&
        horiz_dist_mm > 0 &&
        walk_accum_mm + horiz_dist_mm >= 1650 &&
        next_air == 0 &&
        next_accum <= 825
      } else {
        true
      })
  },
} {
  if !active || flying {
    (0, 0, false)
  } else if on_ground || in_water {
    let (na, fired) = step_footstep_stride(
      walk_accum_mm,
      horiz_dist_mm,
      true,
      on_ground,
      in_water,
      false,
    )
    (na, 0, fired)
  } else if air_frames < 4 {
    let next_air = if air_frames < 0 { 1 } else { air_frames + 1 }
    (walk_accum_mm, next_air, false)
  } else {
    (0, 4, false)
  }
}

///|
/// Validates quantized spatial panner coordinates and attenuation parameters.
///
/// Proves exact equivalence with:
/// - `x_mm`, `y_mm`, `z_mm` all in `[-1000000, 1000000]`,
/// - `0 < ref_dist_mm < max_dist_mm`,
/// - `rolloff_milli >= 0`.
pub fn validate_panner_coords_mm(
  x_mm : Int,
  y_mm : Int,
  z_mm : Int,
  ref_dist_mm : Int,
  max_dist_mm : Int,
  rolloff_milli : Int,
) -> Bool where {
  proof_ensure: res => res ==
    (-1000000 <= x_mm &&
    x_mm <= 1000000 &&
    -1000000 <= y_mm &&
    y_mm <= 1000000 &&
    -1000000 <= z_mm &&
    z_mm <= 1000000 &&
    0 < ref_dist_mm &&
    ref_dist_mm < max_dist_mm &&
    rolloff_milli >= 0) &&
    (if res {
      0 < ref_dist_mm &&
      ref_dist_mm < max_dist_mm &&
      max_dist_mm > 1 &&
      rolloff_milli >= 0
    } else {
      true
    }) &&
    (if x_mm < -1000000 ||
      x_mm > 1000000 ||
      y_mm < -1000000 ||
      y_mm > 1000000 ||
      z_mm < -1000000 ||
      z_mm > 1000000 {
      !res
    } else {
      true
    }) &&
    (if ref_dist_mm <= 0 || max_dist_mm <= ref_dist_mm || rolloff_milli < 0 {
      !res
    } else {
      true
    }),
} {
  -1000000 <= x_mm &&
  x_mm <= 1000000 &&
  -1000000 <= y_mm &&
  y_mm <= 1000000 &&
  -1000000 <= z_mm &&
  z_mm <= 1000000 &&
  ref_dist_mm > 0 &&
  ref_dist_mm < max_dist_mm &&
  rolloff_milli >= 0
}

///|
/// Checks listener synchronization and spatial routing eligibility, returning
/// `(use_spatial, valid_order)`.
///
/// Proves:
/// - `player_origin` cues ALWAYS route non-spatially `(false, true)`,
/// - remote spatial routing requires exact listener frame and epoch equality
///   plus finite listener and source poses,
/// - invalid or stale listener poses degrade to non-spatial `(false, false)`.
pub fn listener_sync_valid(
  listener_frame : Int,
  current_frame : Int,
  listener_epoch : Int,
  current_epoch : Int,
  listener_finite : Bool,
  source_finite : Bool,
  player_origin : Bool,
) -> (Bool, Bool) where {
  proof_ensure: res => match res {
    (use_spatial, valid_order) =>
      use_spatial ==
      (!player_origin &&
      listener_frame == current_frame &&
      listener_epoch == current_epoch &&
      listener_finite &&
      source_finite) &&
      (if player_origin {
        !use_spatial && valid_order
      } else if listener_frame == current_frame &&
        listener_epoch == current_epoch &&
        listener_finite &&
        source_finite {
        use_spatial && valid_order
      } else {
        !use_spatial && !valid_order
      }) &&
      (if !valid_order { !use_spatial && !player_origin } else { true }) &&
      (if !listener_finite ||
        !source_finite ||
        listener_frame != current_frame ||
        listener_epoch != current_epoch {
        !use_spatial
      } else {
        true
      })
  },
} {
  if player_origin {
    (false, true)
  } else if listener_frame == current_frame &&
    listener_epoch == current_epoch &&
    listener_finite &&
    source_finite {
    (true, true)
  } else {
    (false, false)
  }
}

///|
/// Admits a sequenced SFX event into a bounded queue, returning
/// `(next_queue_len, disposition)` where `0`=Rejected(duplicate terminal),
/// `1`=Played, `2`=Queued, `3`=Expired, `4`=OverflowDropped.
///
/// Proves:
/// - inductive bounded queue invariant `0 <= next_queue_len <= queue_cap`,
/// - valid disposition domain `0 <= disposition <= 4`,
/// - single terminal disposition (`already_terminal` always yields `0` and
///   never mutates queue length or plays/queues/expires/drops),
/// - stale/expired events (`event_expired`) can never execute (`disp != 1`),
/// - queue grows by `+1` iff `disposition == 2` and `queue_len < queue_cap`.
pub fn sfx_queue_step(
  queue_len : Int,
  queue_cap : Int,
  ctx_running : Bool,
  event_expired : Bool,
  already_terminal : Bool,
) -> (Int, Int) where {
  proof_require: 0 <= queue_len && queue_len <= queue_cap,
  proof_ensure: res => match res {
    (next_len, disp) =>
      0 <= next_len &&
      next_len <= queue_cap &&
      0 <= disp &&
      disp <= 4 &&
      (if already_terminal {
        disp == 0 && next_len == queue_len
      } else if event_expired {
        disp == 3 && next_len == queue_len
      } else if ctx_running {
        disp == 1 && next_len == queue_len
      } else if queue_len < queue_cap {
        disp == 2 && next_len == queue_len + 1
      } else {
        disp == 4 && next_len == queue_len
      }) &&
      (if disp == 2 {
        !already_terminal &&
        !event_expired &&
        !ctx_running &&
        queue_len < queue_cap &&
        next_len == queue_len + 1
      } else {
        next_len == queue_len
      }) &&
      (if disp == 1 {
        !already_terminal && !event_expired && ctx_running
      } else {
        true
      })
  },
} {
  if already_terminal {
    (queue_len, 0)
  } else if event_expired {
    (queue_len, 3)
  } else if ctx_running {
    (queue_len, 1)
  } else if queue_len < queue_cap {
    (queue_len + 1, 2)
  } else {
    (queue_len, 4)
  }
}

///|
/// Validates the combined linear peak budget across the unrouted direct OST deck
/// (`direct_ost_peak_milli`, in `[0, 1000]`) and the Web Audio SFX/ambience bus
/// (`webaudio_peak_milli`, in `[0, 1000]`) against a strict anti-clipping ceiling
/// (`ceiling_milli <= 900`, i.e. `<= -0.92 dBFS`), returning
/// `(combined_milli, within_budget)`.
///
/// Proves:
/// - `combined_milli == clamped_ost + clamped_wa` with `0 <= combined_milli <= 2000`,
/// - `within_budget` holds iff `ceiling_milli` is in `[1, 900]` and
///   `direct_ost_peak_milli >= 0`, `webaudio_peak_milli >= 0`, and
///   `direct_ost_peak_milli + webaudio_peak_milli <= ceiling_milli`,
/// - whenever `within_budget` is true, aggregate linear peak is strictly `< 1000`
///   (`<= 900`, leaving >= 0.92 dB linear headroom against full-scale s16le clipping).
pub fn combined_mix_headroom_ok(
  direct_ost_peak_milli : Int,
  webaudio_peak_milli : Int,
  ceiling_milli : Int,
) -> (Int, Bool) where {
  proof_require: -100000 <= direct_ost_peak_milli &&
    direct_ost_peak_milli <= 100000 &&
    -100000 <= webaudio_peak_milli &&
    webaudio_peak_milli <= 100000 &&
    -100000 <= ceiling_milli &&
    ceiling_milli <= 100000,
  proof_ensure: res => match res {
    (combined, ok) =>
      0 <= combined &&
      combined <= 2000 &&
      ok == (
        0 <= direct_ost_peak_milli &&
        direct_ost_peak_milli <= 1000 &&
        0 <= webaudio_peak_milli &&
        webaudio_peak_milli <= 1000 &&
        1 <= ceiling_milli &&
        ceiling_milli <= 900 &&
        direct_ost_peak_milli + webaudio_peak_milli <= ceiling_milli
      ) &&
      (if ok { combined <= ceiling_milli && combined <= 900 } else { true })
  },
} {
  let c_ost = if direct_ost_peak_milli < 0 {
    0
  } else if direct_ost_peak_milli > 1000 {
    1000
  } else {
    direct_ost_peak_milli
  }
  let c_wa = if webaudio_peak_milli < 0 {
    0
  } else if webaudio_peak_milli > 1000 {
    1000
  } else {
    webaudio_peak_milli
  }
  let sum = c_ost + c_wa
  let ok = 0 <= direct_ost_peak_milli &&
    direct_ost_peak_milli <= 1000 &&
    0 <= webaudio_peak_milli &&
    webaudio_peak_milli <= 1000 &&
    1 <= ceiling_milli &&
    ceiling_milli <= 900 &&
    direct_ost_peak_milli + webaudio_peak_milli <= ceiling_milli
  (sum, ok)
}
