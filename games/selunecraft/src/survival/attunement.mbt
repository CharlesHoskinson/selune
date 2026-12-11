///|
/// SelûneCraft v3 Moonwell phase-bound tool attunement (`SC3-C-003`).

///|
#derive(Eq, Debug)
pub(all) struct Attunement {
  id : String
  name : String
  phase : Int32
  tier_bonus : Int32
}

///|
fn normalize_phase(phase : Int32) -> Int32 {
  (phase % LUNAR_PHASES + LUNAR_PHASES) % LUNAR_PHASES
}

///|
/// Returns the exclusive attunement table for lunar phase `0..7`.
/// Each phase owns a disjoint set of attunements (`SC3-C-003`).
pub fn attunement_table_for_phase(phase : Int32) -> Array[Attunement] {
  match normalize_phase(phase) {
    0 =>
      [
        { id: "shadow_veil", name: "Shadow Veil", phase: 0, tier_bonus: 1 },
        { id: "umbra_edge", name: "Umbra Edge", phase: 0, tier_bonus: 1 },
        { id: "silent_delve", name: "Silent Delve", phase: 0, tier_bonus: 1 },
      ]
    1 =>
      [
        { id: "dawn_spark", name: "Dawn Spark", phase: 1, tier_bonus: 1 },
        {
          id: "crescent_reach",
          name: "Crescent Reach",
          phase: 1,
          tier_bonus: 1,
        },
      ]
    2 =>
      [
        { id: "tide_balance", name: "Tide Balance", phase: 2, tier_bonus: 1 },
        { id: "quarter_guard", name: "Quarter Guard", phase: 2, tier_bonus: 1 },
      ]
    3 =>
      [
        { id: "rising_surge", name: "Rising Surge", phase: 3, tier_bonus: 2 },
        { id: "star_tempo", name: "Star Tempo", phase: 3, tier_bonus: 2 },
      ]
    4 =>
      [
        {
          id: "silverfire_radiance",
          name: "Silverfire Radiance",
          phase: 4,
          tier_bonus: 3,
        },
        {
          id: "lunar_sovereign",
          name: "Lunar Sovereign",
          phase: 4,
          tier_bonus: 3,
        },
        {
          id: "full_moon_ward",
          name: "Full Moon Ward",
          phase: 4,
          tier_bonus: 3,
        },
      ]
    5 =>
      [
        { id: "twilight_echo", name: "Twilight Echo", phase: 5, tier_bonus: 2 },
        { id: "ember_reap", name: "Ember Reap", phase: 5, tier_bonus: 2 },
      ]
    6 =>
      [
        { id: "dusk_anchor", name: "Dusk Anchor", phase: 6, tier_bonus: 1 },
        { id: "pale_focus", name: "Pale Focus", phase: 6, tier_bonus: 1 },
      ]
    _ =>
      [
        { id: "mist_step", name: "Mist Step", phase: 7, tier_bonus: 1 },
        { id: "quiet_mend", name: "Quiet Mend", phase: 7, tier_bonus: 1 },
      ]
  }
}

///|
/// Attunes `tool` at a Moonwell strictly from the attunement table of `phase` (`SC3-C-003`).
/// Returns `None` if `tool` is not a valid tool slot.
pub fn attune(
  tool : Slot,
  phase : Int32,
  rng : @world.Xorshift64,
) -> Attunement? {
  match tool {
    Stack(it, c, _) if c > 0 && it.is_tool() => {
      let table = attunement_table_for_phase(phase)
      if table.is_empty() {
        return None
      }
      let idx = rng.next_int(table.length())
      Some(table[idx])
    }
    _ => None
  }
}
