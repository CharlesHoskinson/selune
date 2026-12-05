///|
/// Canonical v3 shipping inventory (`SC3-D-012`): every concrete asset, variant
/// (including `UmbraSlimeSmall`), and effect defined across `SC3-DA-002`..`SC3-DA-026`.
/// Aligned with the real Blender release inventory member names and card IDs.
pub fn v3_required_inventory() -> Array[(String, String)] {
  [
    // Existing & core creatures (SC3-DA-002..005) — UmbraSlime has both large and small variants
    ("SC3-DA-002", "MoonSheep"),
    ("SC3-DA-003", "moonwisp"),
    ("SC3-DA-004", "UmbraSlime"),
    ("SC3-DA-004", "UmbraSlimeSmall"),
    ("SC3-DA-005", "StarStalker"),
    // New v3 creatures (SC3-DA-006..011)
    ("SC3-DA-006", "SilverWolf"),
    ("SC3-DA-007", "pinehorn"),
    ("SC3-DA-008", "glintback_skink"),
    ("SC3-DA-009", "lanternfin"),
    ("SC3-DA-010", "nightvigil_owl"),
    ("SC3-DA-011", "astrolabe_custodian"),
    // Twin Moonglows (SC3-DA-012..013)
    ("SC3-DA-012", "CitrineSolarOrb"),
    ("SC3-DA-013", "BluishWhiteLunarOrb"),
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
    // Hero props (SC3-DA-022) — includes AstralForge and Silverfire Lantern variants
    ("SC3-DA-022", "AstralForge"),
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
/// Maps legacy snake_case aliases onto the canonical member IDs used in the
/// Blender release inventory so both schemas align on the exact same card IDs.
/// Keeps `Petalhare` and `SilverWolf` strictly distinct so both can coexist
/// under `SC3-DA-006` without triggering a false duplicate-entry collision.
pub fn canonical_release_member_id(raw : String) -> String {
  match raw {
    "glowsheep" | "moon_sheep" | "moonsheep" => "MoonSheep"
    "umbraslime_large" | "umbraslime" => "UmbraSlime"
    "umbraslime_small" | "umbraslimesmall" => "UmbraSlimeSmall"
    "shadowstalker" | "star_stalker" | "starstalker" => "StarStalker"
    "petalhare" | "petal_hare" => "Petalhare"
    "silver_wolf" | "silverwolf" => "SilverWolf"
    "citrine_solar_orb" | "citrinesolarorb" => "CitrineSolarOrb"
    "bluish_white_lunar_orb" | "bluishwhitelunarorb" => "BluishWhiteLunarOrb"
    "astral_forge" | "astralforge" => "AstralForge"
    _ => raw
  }
}

///|
/// Additional recognized companion members that share a design card ID with a
/// canonical shipping member (e.g. `Petalhare` coexisting alongside `SilverWolf`
/// on `SC3-DA-006`) without duplicating or replacing it.
pub fn v3_optional_companion_cards() -> Array[(String, String)] {
  [("SC3-DA-006", "Petalhare")]
}

///|
fn is_hex_lower_char(c : UInt16) -> Bool {
  (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
}

///|
fn strip_sha256_prefix(s : String) -> String {
  if s.has_prefix("sha256:") {
    let buf = StringBuilder()
    for i in 7..<s.length() {
      buf.write_char(Int::unsafe_to_char(s[i].to_int()))
    }
    buf.to_string()
  } else {
    s
  }
}

///|
fn is_valid_sha256_digest(s : String) -> Bool {
  let raw = strip_sha256_prefix(s)
  if raw.length() != 64 {
    return false
  }
  let mut all_zero = true
  for i in 0..<64 {
    let ch = raw[i]
    if !is_hex_lower_char(ch) {
      return false
    }
    if ch != 48 {
      all_zero = false
    }
  }
  !all_zero
}

///|
fn has_valid_original_provenance(j : Json) -> Bool {
  match j {
    String(s) =>
      s == "original" ||
      s == "original-asset" ||
      s == "original_asset" ||
      s == "selunecraft-original"
    Object(m) => {
      match m.get("derived_from_third_party") {
        Some(True) => return false
        _ => ()
      }
      match m.get("name_check_clean") {
        Some(False) => return false
        _ => ()
      }
      match m.get("original_asset") {
        Some(True) => true
        _ =>
          match m.get("origin") {
            Some(String(s)) =>
              s == "original" || s == "original-asset" || s == "original_asset"
            _ => false
          }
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
  let declared_tris : Double? = match obj.get("triangles") {
    Some(Number(t, ..)) => Some(t)
    _ => None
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
      let mut saw_pass_flag = false
      rm.each(fn(k, v) {
        match v {
          True => saw_pass_flag = true
          String(s) if s == "passed" || s == "proved" => saw_pass_flag = true
          Number(n, ..) =>
            if !is_finite_double(n) || n < 0.0 {
              all_ok = false
            } else if k == "glb_reimport_triangles" {
              match declared_tris {
                Some(dt) if dt != n => all_ok = false
                _ => ()
              }
            }
          _ => all_ok = false
        }
      })
      all_ok && saw_pass_flag
    }
    _ => false
  }
}

///|
fn has_package_or_effect(obj : Map[String, Json]) -> Bool {
  match obj.get("files") {
    Some(Array(a)) if !a.is_empty() => return true
    _ => ()
  }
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
fn extract_inventory_items(inventory : Json) -> Result[Array[Json], String] {
  match inventory {
    Object(m) =>
      match m.get("members") {
        Some(Array(arr)) => {
          match m.get("member_count") {
            Some(Number(n, ..)) if n.to_int() != arr.length() =>
              return Err(
                "inventory member_count mismatch: declared " +
                n.to_int().to_string() +
                ", actual " +
                arr.length().to_string(),
              )
            _ => ()
          }
          Ok(arr)
        }
        _ =>
          match m.get("entries") {
            Some(Array(arr)) => Ok(arr)
            _ => Err("inventory missing 'members' or 'entries' array")
          }
      }
    Array(arr) => Ok(arr)
    _ => Err("inventory must be a JSON object or array")
  }
}

///|
fn lookup_file_bytes(
  file_bytes_map : Map[String, Bytes],
  path : String,
) -> Bytes? {
  match file_bytes_map.get(path) {
    Some(b) => Some(b)
    None => None
  }
}

///|
fn validate_member_digests(
  member_id : String,
  entry_obj : Map[String, Json],
  file_bytes_map : Map[String, Bytes]?,
  errors : Array[String],
) -> Unit {
  match entry_obj.get("files") {
    Some(Array(files)) => {
      if files.is_empty() {
        errors.push("empty files array for member: " + member_id)
        return
      }
      for fidx in 0..<files.length() {
        let fobj = match files[fidx] {
          Object(fm) => fm
          _ => {
            errors.push("file[\{fidx}] for " + member_id + " is not an object")
            continue
          }
        }
        let path = match fobj.get("path") {
          Some(String(p)) if p.length() > 0 => p
          _ => {
            errors.push("missing file path for member: " + member_id)
            continue
          }
        }
        let declared_digest = match fobj.get("sha256") {
          Some(String(d)) =>
            if is_valid_sha256_digest(d) {
              Some(strip_sha256_prefix(d))
            } else {
              errors.push(
                "invalid or zero sha256 digest for " + member_id + ": " + path,
              )
              None
            }
          _ => {
            errors.push("missing sha256 digest for " + member_id + ": " + path)
            None
          }
        }
        match file_bytes_map {
          Some(fmap) =>
            match lookup_file_bytes(fmap, path) {
              None =>
                errors.push("missing file bytes for " + member_id + ": " + path)
              Some(raw_bytes) => {
                match fobj.get("size_bytes") {
                  Some(Number(sz, ..)) if sz.to_int() != raw_bytes.length() =>
                    errors.push(
                      "file size mismatch for " +
                      member_id +
                      " (" +
                      path +
                      "): expected " +
                      sz.to_int().to_string() +
                      ", got " +
                      raw_bytes.length().to_string(),
                    )
                  _ => ()
                }
                match declared_digest {
                  Some(expected_hex) => {
                    let computed = @world.sha256_hex(raw_bytes)
                    if computed != expected_hex {
                      errors.push(
                        "sha256 digest mismatch for " +
                        member_id +
                        " (" +
                        path +
                        "): expected " +
                        expected_hex +
                        ", computed " +
                        computed,
                      )
                    }
                  }
                  None => ()
                }
              }
            }
          None => ()
        }
      }
    }
    _ => {
      let declared_digest = match entry_obj.get("digest") {
        Some(String(d)) if is_valid_sha256_digest(d) =>
          Some(strip_sha256_prefix(d))
        _ => {
          errors.push("invalid recomputed digest: " + member_id)
          None
        }
      }
      match file_bytes_map {
        Some(fmap) => {
          let path_opt : String? = match entry_obj.get("package") {
            Some(String(p)) if p.length() > 0 => Some(p)
            _ =>
              match entry_obj.get("effect_def") {
                Some(String(p)) if p.length() > 0 => Some(p)
                _ => None
              }
          }
          match path_opt {
            None =>
              errors.push("missing file path for member: " + member_id)
            Some(path) =>
              match lookup_file_bytes(fmap, path) {
                None =>
                  errors.push(
                    "missing file bytes for " + member_id + ": " + path,
                  )
                Some(raw_bytes) =>
                  match declared_digest {
                    Some(expected_hex) => {
                      let computed = @world.sha256_hex(raw_bytes)
                      if computed != expected_hex {
                        errors.push(
                          "sha256 digest mismatch for " +
                          member_id +
                          " (" +
                          path +
                          "): expected " +
                          expected_hex +
                          ", computed " +
                          computed,
                        )
                      }
                    }
                    None => ()
                  }
              }
          }
        }
        None => ()
      }
    }
  }
}

///|
fn check_release_impl(
  inventory : Json,
  file_bytes_map : Map[String, Bytes]?,
  require_full_inventory : Bool,
) -> Result[Unit, Array[String]] {
  let entries = match extract_inventory_items(inventory) {
    Ok(arr) => arr
    Err(msg) => return Err([msg])
  }

  let required = v3_required_inventory()
  let expected_card : Map[String, String] = Map([])
  for pair in required {
    expected_card[pair.1] = pair.0
  }
  for pair in v3_optional_companion_cards() {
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
    let raw_member_id = match entry_obj.get("member_id") {
      Some(String(s)) if s.length() > 0 => s
      _ => {
        errors.push("entry[\{idx}] missing member_id")
        continue
      }
    }
    let member_id = canonical_release_member_id(raw_member_id)
    let card_id = match entry_obj.get("card_id") {
      Some(String(s)) if s.length() > 0 => s
      _ => {
        errors.push("missing card_id for member: " + raw_member_id)
        ""
      }
    }
    match expected_card.get(member_id) {
      None => errors.push("unexpected inventory member: " + raw_member_id)
      Some(req_card) =>
        if card_id.length() > 0 && card_id != req_card {
          errors.push(
            "card_id mismatch for " +
            raw_member_id +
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
      errors.push("duplicate shipping entry: " + raw_member_id)
    }

    if !has_package_or_effect(entry_obj) {
      errors.push("missing package or effect definition: " + raw_member_id)
    }
    validate_member_digests(raw_member_id, entry_obj, file_bytes_map, errors)
    match entry_obj.get("provenance") {
      Some(p) if has_valid_original_provenance(p) => ()
      _ => errors.push("missing original-asset provenance: " + raw_member_id)
    }
    if !has_passing_receipts(entry_obj) {
      errors.push("missing or failing receipts: " + raw_member_id)
    }
    let budget_val = match entry_obj.get("triangle_budget") {
      Some(b) => Some(b)
      None => entry_obj.get("budget")
    }
    match (entry_obj.get("triangles"), budget_val) {
      (Some(Number(t, ..)), Some(Number(b, ..))) =>
        if !is_finite_double(t) || !is_finite_double(b) || t <= 0.0 || t > b {
          errors.push("card triangle budget failed: " + raw_member_id)
        }
      _ => ()
    }
    match entry_obj.get("bounds_ok") {
      Some(False) => errors.push("card bounds check failed: " + raw_member_id)
      _ => ()
    }
  }

  if require_full_inventory {
    for pair in required {
      let req_card = pair.0
      let req_member = pair.1
      if !seen_count.contains(req_member) {
        errors.push("missing member: " + req_member + " (" + req_card + ")")
      }
    }
  }

  if errors.is_empty() {
    Ok(())
  } else {
    Err(errors)
  }
}

///|
/// Validate a v3 asset release inventory (`SC3-D-012`) supporting both the
/// `"entries"` schema and the Blender `"members"` release inventory schema.
/// Ensures exactly one shipping entry for every concrete asset, variant (including
/// small `UmbraSlime`), and effect in `v3_required_inventory()`, each carrying its
/// card and member id, package/files or effect definition, valid non-zero SHA-256
/// digest(s), original-asset provenance, passing receipts, and card constraints.
pub fn check_release(inventory : Json) -> Result[Unit, Array[String]] {
  check_release_impl(inventory, None, true)
}

///|
/// Validate a v3 asset release inventory (`SC3-D-012`) AND recompute real SHA-256
/// digests against the supplied `file_bytes_map`, rejecting any missing file,
/// zero hash, size mismatch, or byte mismatch. Set `require_full_inventory=false`
/// when validating a partial shipping asset pack (e.g. the 8-member Blender pack).
pub fn check_release_with_files(
  inventory : Json,
  file_bytes_map : Map[String, Bytes],
  require_full_inventory? : Bool = true,
) -> Result[Unit, Array[String]] {
  check_release_impl(inventory, Some(file_bytes_map), require_full_inventory)
}
