///|
/// Canonical v3 shipping inventory (`SC3-D-012`): every concrete asset, variant
/// (including `umbraslime_small`), and effect defined across `SC3-DA-002`..`SC3-DA-026`.
pub fn v3_required_inventory() -> Array[(String, String)] {
  [
    // Existing creatures (SC3-DA-002..005) — UmbraSlime has both large and small variants
    ("SC3-DA-002", "glowsheep"),
    ("SC3-DA-003", "moonwisp"),
    ("SC3-DA-004", "umbraslime_large"),
    ("SC3-DA-004", "umbraslime_small"),
    ("SC3-DA-005", "shadowstalker"),
    // New v3 creatures (SC3-DA-006..011)
    ("SC3-DA-006", "petalhare"),
    ("SC3-DA-007", "pinehorn"),
    ("SC3-DA-008", "glintback_skink"),
    ("SC3-DA-009", "lanternfin"),
    ("SC3-DA-010", "nightvigil_owl"),
    ("SC3-DA-011", "astrolabe_custodian"),
    // Twin Moonglows (SC3-DA-012..013)
    ("SC3-DA-012", "citrine_solar_orb"),
    ("SC3-DA-013", "bluish_white_lunar_orb"),
    // VFX families and concrete effects (SC3-DA-014..020)
    ("SC3-DA-014", "moonglow_vfx"),
    ("SC3-DA-015", "shrine_beacon"),
    ("SC3-DA-016", "crystal_resonance"),
    ("SC3-DA-017", "lunar_spell_vfx"),
    ("SC3-DA-018", "solar_spell_vfx"),
    ("SC3-DA-019", "ambient_motes"),
    ("SC3-DA-019", "water_splash"),
    ("SC3-DA-019", "weather_rain"),
    ("SC3-DA-019", "weather_snow"),
    ("SC3-DA-020", "mining_hit_feedback"),
    // Hero props (SC3-DA-022) — Silverfire Lantern has hanging and post variants
    ("SC3-DA-022", "shrine_moonstone"),
    ("SC3-DA-022", "astral_orrery"),
    ("SC3-DA-022", "silverfire_lantern_hanging"),
    ("SC3-DA-022", "silverfire_lantern_post"),
    ("SC3-DA-022", "waystone_obelisk"),
    ("SC3-DA-022", "moonwell_basin"),
    // Tools and existing gear (SC3-DA-023)
    ("SC3-DA-023", "wood_pickaxe"),
    ("SC3-DA-023", "wood_axe"),
    ("SC3-DA-023", "wood_shovel"),
    ("SC3-DA-023", "wood_sword"),
    ("SC3-DA-023", "stone_pickaxe"),
    ("SC3-DA-023", "stone_axe"),
    ("SC3-DA-023", "stone_shovel"),
    ("SC3-DA-023", "stone_sword"),
    ("SC3-DA-023", "moonsteel_pickaxe"),
    ("SC3-DA-023", "moonsteel_axe"),
    ("SC3-DA-023", "moonsteel_shovel"),
    ("SC3-DA-023", "moonsteel_sword"),
    ("SC3-DA-023", "silverfire_pickaxe"),
    ("SC3-DA-023", "silverfire_axe"),
    ("SC3-DA-023", "silverfire_shovel"),
    ("SC3-DA-023", "silverfire_sword"),
    ("SC3-DA-023", "torch"),
    ("SC3-DA-023", "moonberry"),
    // New v3 gear (SC3-DA-024)
    ("SC3-DA-024", "astral_focus"),
    ("SC3-DA-024", "crescent_ward"),
    ("SC3-DA-024", "hand_lantern"),
    ("SC3-DA-024", "moonsteel_wool_comb"),
    // First-person viewmodels (SC3-DA-025)
    ("SC3-DA-025", "viewmodel_hand"),
    // Architectural accents (SC3-DA-026)
    ("SC3-DA-026", "crescent_finial"),
    ("SC3-DA-026", "astrolabe_arch_ring"),
    ("SC3-DA-026", "moonstone_capital"),
    ("SC3-DA-026", "silverpine_bracket"),
    ("SC3-DA-026", "canyon_glyph_tile"),
    ("SC3-DA-026", "lunar_phase_disc"),
  ]
}

///|
fn is_hex_lower_char(c : UInt16) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn is_valid_sha256_digest(s : String) -> Bool {
  let raw = if s.has_prefix("sha256:") {
    let buf = StringBuilder()
    for i in 7..<s.length() {
      buf.write_char(Int::unsafe_to_char(s[i].to_int()))
    }
    buf.to_string()
  } else {
    s
  }
  if raw.length() != 64 {
    return false
  }
  for i in 0..<64 {
    if !is_hex_lower_char(raw[i]) {
      return false
    }
  }
  true
}

///|
fn has_valid_original_provenance(j : Json) -> Bool {
  match j {
    String(s) =>
      s == "original" ||
      s == "original-asset" ||
      s == "original_asset" ||
      s == "selunecraft-original"
    Object(m) =>
      match m.get("original_asset") {
        Some(True) => true
        _ =>
          match m.get("origin") {
            Some(String(s)) =>
              s == "original" || s == "original-asset" || s == "original_asset"
            _ => false
          }
      }
    _ => false
  }
}

///|
fn has_passing_receipts(obj : Map[String, Json]) -> Bool {
  match obj.get("receipts_passed") {
    Some(True) => return true
    Some(False) => return false
    _ => ()
  }
  match obj.get("receipts") {
    Some(Array(arr)) => {
      if arr.is_empty() {
        return false
      }
      for item in arr {
        match item {
          String(s) if s == "passed" || s == "proved" => ()
          Object(rm) =>
            match rm.get("status") {
              Some(String(s)) if s == "passed" || s == "proved" => ()
              _ => return false
            }
          _ => return false
        }
      }
      true
    }
    Some(Object(rm)) => {
      if rm.is_empty() {
        return false
      }
      let mut all_ok = true
      rm.each(fn(_k, v) {
        match v {
          True => ()
          String(s) if s == "passed" || s == "proved" => ()
          _ => all_ok = false
        }
      })
      all_ok
    }
    _ => false
  }
}

///|
fn has_package_or_effect(obj : Map[String, Json]) -> Bool {
  match obj.get("package") {
    Some(String(s)) if s.length() > 0 => return true
    Some(Object(m)) if !m.is_empty() => return true
    Some(Array(a)) if !a.is_empty() => return true
    _ => ()
  }
  match obj.get("effect_def") {
    Some(String(s)) if s.length() > 0 => return true
    Some(Object(m)) if !m.is_empty() => return true
    Some(Array(a)) if !a.is_empty() => return true
    _ => ()
  }
  false
}

///|
/// Validate a v3 asset release inventory (`SC3-D-012`).
/// Ensures exactly one shipping entry for every concrete asset, variant (including
/// small `UmbraSlime`), and effect in `v3_required_inventory()`, each carrying its
/// card and member id, package or effect definition, recomputed SHA-256 digest,
/// original-asset provenance, passing receipts, and card constraints.
pub fn check_release(inventory : Json) -> Result[Unit, Array[String]] {
  let entries = match inventory {
    Object(m) =>
      match m.get("entries") {
        Some(Array(arr)) => arr
        _ => return Err(["inventory missing 'entries' array"])
      }
    Array(arr) => arr
    _ => return Err(["inventory must be a JSON object or array"])
  }

  let required = v3_required_inventory()
  let expected_card : Map[String, String] = Map([])
  for pair in required {
    expected_card[pair.1] = pair.0
  }

  let seen_count : Map[String, Int32] = Map([])
  let errors : Array[String] = []

  for idx in 0..<entries.length() {
    let entry_obj = match entries[idx] {
      Object(m) => m
      _ => {
        errors.push("entry[\{idx}] is not a JSON object")
        continue
      }
    }
    let member_id = match entry_obj.get("member_id") {
      Some(String(s)) if s.length() > 0 => s
      _ => {
        errors.push("entry[\{idx}] missing member_id")
        continue
      }
    }
    let card_id = match entry_obj.get("card_id") {
      Some(String(s)) if s.length() > 0 => s
      _ => {
        errors.push("missing card_id for member: " + member_id)
        ""
      }
    }
    match expected_card.get(member_id) {
      None => errors.push("unexpected inventory member: " + member_id)
      Some(req_card) =>
        if card_id.length() > 0 && card_id != req_card {
          errors.push(
            "card_id mismatch for " +
            member_id +
            ": expected " +
            req_card +
            ", got " +
            card_id,
          )
        }
    }
    let prev = match seen_count.get(member_id) {
      Some(n) => n
      None => 0
    }
    seen_count[member_id] = prev + 1
    if prev >= 1 {
      errors.push("duplicate shipping entry: " + member_id)
    }

    if !has_package_or_effect(entry_obj) {
      errors.push("missing package or effect definition: " + member_id)
    }
    match entry_obj.get("digest") {
      Some(String(d)) if is_valid_sha256_digest(d) => ()
      _ => errors.push("invalid recomputed digest: " + member_id)
    }
    match entry_obj.get("provenance") {
      Some(p) if has_valid_original_provenance(p) => ()
      _ => errors.push("missing original-asset provenance: " + member_id)
    }
    if !has_passing_receipts(entry_obj) {
      errors.push("missing or failing receipts: " + member_id)
    }
    match (entry_obj.get("triangles"), entry_obj.get("budget")) {
      (Some(Number(t, ..)), Some(Number(b, ..))) =>
        if !is_finite_double(t) || !is_finite_double(b) || t > b {
          errors.push("card triangle budget failed: " + member_id)
        }
      _ => ()
    }
    match entry_obj.get("bounds_ok") {
      Some(False) => errors.push("card bounds check failed: " + member_id)
      _ => ()
    }
  }

  for pair in required {
    let req_card = pair.0
    let req_member = pair.1
    if !seen_count.contains(req_member) {
      errors.push("missing member: " + req_member + " (" + req_card + ")")
    }
  }

  if errors.is_empty() {
    Ok(())
  } else {
    Err(errors)
  }
}
