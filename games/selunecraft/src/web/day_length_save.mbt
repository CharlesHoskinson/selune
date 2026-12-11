///|
/// Day-length persistence loader, live-edit validator, and lunar-phase midnight
/// save/reload round-trip (`SC3-C-007`, `SC3-C-015`, `SC3-C-016`).

///|
pub const DEFAULT_DAY_LENGTH_S : Int32 = 1200

///|
pub const MIN_DAY_LENGTH_S : Int32 = 120

///|
pub const MAX_DAY_LENGTH_S : Int32 = 7200

///|
fn validate_day_length_json(value : Json) -> Result[Int32, String] {
  match value {
    Number(n, ..) => {
      if n.is_nan() || n.is_inf() {
        return Err("invalid day_length_s: non-finite number")
      }
      if n != @math.floor(n) {
        return Err("invalid day_length_s: must be a whole number of seconds")
      }
      if n <= 0.0 {
        return Err("invalid day_length_s: must be positive")
      }
      let v = n.to_int()
      if v < MIN_DAY_LENGTH_S || v > MAX_DAY_LENGTH_S {
        return Err(
          "invalid day_length_s: " +
          v.to_string() +
          " outside allowed range [" +
          MIN_DAY_LENGTH_S.to_string() +
          ", " +
          MAX_DAY_LENGTH_S.to_string() +
          "]",
        )
      }
      Ok(v)
    }
    _ => Err("invalid day_length_s: expected integer seconds")
  }
}

///|
/// Loads `day_length_s` from a parsed save JSON root (`SC3-C-015`, `SC3-C-016`).
/// - Missing key -> `(DEFAULT_DAY_LENGTH_S, None)`
/// - Valid integer in `[120, 7200]` -> `(v, None)`
/// - Invalid (`<= 0`, out of range, non-integer, wrong type) -> `(DEFAULT_DAY_LENGTH_S, Some(err))`
pub fn load_day_length(root : Json) -> (Int32, String?) {
  match root {
    Object(obj) => {
      let entry = match obj.get("day_length_s") {
        Some(v) => Some(v)
        None => obj.get("day_length")
      }
      match entry {
        None => (DEFAULT_DAY_LENGTH_S, None)
        Some(raw) =>
          match validate_day_length_json(raw) {
            Ok(v) => (v, None)
            Err(err) => (DEFAULT_DAY_LENGTH_S, Some(err))
          }
      }
    }
    _ => (DEFAULT_DAY_LENGTH_S, Some("invalid save root: expected JSON object"))
  }
}

///|
/// Validates a live day-length edit (`SC3-C-016`).
/// Valid candidates replace `prev` and return `(v, None)`.
/// Invalid candidates (`<= 0`, out of range, wrong type) keep `prev` unchanged
/// and return `(prev, Some(err))`.
pub fn apply_live_day_length_edit(
  prev : Int32,
  candidate : Json,
) -> (Int32, String?) {
  let safe_prev = if prev >= MIN_DAY_LENGTH_S && prev <= MAX_DAY_LENGTH_S {
    prev
  } else {
    DEFAULT_DAY_LENGTH_S
  }
  match validate_day_length_json(candidate) {
    Ok(v) => (v, None)
    Err(err) => (safe_prev, Some(err))
  }
}

///|
fn normalize_lunar_phase(phase : Int32) -> Int32 {
  (phase % @survival.LUNAR_PHASES + @survival.LUNAR_PHASES) %
  @survival.LUNAR_PHASES
}

///|
fn normalize_day_ticks(ticks : Int32) -> Int32 {
  (ticks % @survival.DAY_TICKS + @survival.DAY_TICKS) % @survival.DAY_TICKS
}

///|
/// Serializes and reloads `(phase, time_ticks)` through JSON without re-applying
/// any midnight transition during load (`SC3-C-007`).
pub fn save_load_lunar_phase_roundtrip(
  phase : Int32,
  time_ticks : Int32,
) -> Result[(Int32, Int32), String] {
  let norm_phase = normalize_lunar_phase(phase)
  let norm_ticks = normalize_day_ticks(time_ticks)
  let tod = norm_ticks.to_double() / @survival.DAY_TICKS.to_double()
  let buf = StringBuilder(capacity=160)
  buf.write_string("{\"schema\":\"")
  buf.write_string(SAVE_SCHEMA)
  buf.write_string("\",\"lunar_phase\":")
  buf.write_string(norm_phase.to_string())
  buf.write_string(",\"time_ticks\":")
  buf.write_string(norm_ticks.to_string())
  buf.write_string(",\"tod\":")
  buf.write_string(tod.to_string())
  buf.write_string(",\"day_length_s\":")
  buf.write_string(DEFAULT_DAY_LENGTH_S.to_string())
  buf.write_char('}')
  let raw = buf.to_string()
  let parsed : Result[Json, String] = Result::Ok(@json.parse(raw)) catch {
    e => Result::Err("json parse error: " + e.to_string())
  }
  let root = match parsed {
    Result::Ok(j) => j
    Result::Err(err) => return Err(err)
  }
  match root {
    Object(obj) => {
      let loaded_phase = match obj.get("lunar_phase") {
        Some(Number(n, ..)) => normalize_lunar_phase(n.to_int())
        _ => return Err("missing or invalid lunar_phase")
      }
      let loaded_ticks = match obj.get("time_ticks") {
        Some(Number(n, ..)) => normalize_day_ticks(n.to_int())
        _ => return Err("missing or invalid time_ticks")
      }
      // Restore SkyState directly without advancing phase across midnight
      let sky = @survival.SkyState::new(
        tod=loaded_ticks.to_double() / @survival.DAY_TICKS.to_double(),
        lunar_phase=loaded_phase,
        day_length_s=DEFAULT_DAY_LENGTH_S,
      )
      Ok((sky.lunar_phase, loaded_ticks))
    }
    _ => Err("save root is not a JSON object")
  }
}

///|
/// Exercises the live `mc_save()` / `mc_load()` round-trip for lunar phase and
/// `tod` on both sides of midnight (`SC3-C-007`).
pub fn save_load_lunar_phase_via_engine(
  phase : Int32,
  tod : Double,
) -> Result[(Int32, Double), String] {
  ignore(mc_new_world(0, 20261128, 0, 0))
  let st = get_or_init_state()
  st.sky.lunar_phase = normalize_lunar_phase(phase)
  st.sky.tod = tod
  let saved = mc_save()
  // Perturb live state before reload to ensure mc_load restores from JSON
  st.sky.lunar_phase = (st.sky.lunar_phase + 3) % @survival.LUNAR_PHASES
  st.sky.tod = 0.1
  if mc_load(saved) == 0 {
    return Err("mc_load failed during lunar phase round-trip")
  }
  let reloaded = get_or_init_state()
  Ok((reloaded.sky.lunar_phase, reloaded.sky.tod))
}
