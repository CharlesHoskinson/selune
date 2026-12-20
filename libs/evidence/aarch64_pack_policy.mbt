///|
/// Q12-20 (`W4-07`): Single shared AArch64 domain-pack policy and strict
/// boolean lane-flag decoder used by BOTH `libs/mars` (`mars1 validate-pack`)
/// and `libs/crypto_jasmin/rewrite_gate` (`rewrite_gate_cli check-pack`).
///
/// Pure JSON/Bool/String, zero crypto imports, portable across native/wasm/js.

///|
pub(all) struct AArch64PackEntryDecision {
  section : String
  label : String
  is_aarch64 : Bool
  max_level_rank : Int
  contradictory_flags : Bool
  defines_rewrite_lane : Bool
  malformed_flag : Bool
  ok : Bool
}

///|
pub(all) struct AArch64PackPolicyReport {
  ok : Bool
  verdict : EvidenceStatus
  pack_name : String
  entries_inspected : Int
  aarch64_entries_checked : Int
  entries : Array[AArch64PackEntryDecision]
  diagnostics : Array[String]
}

///|
pub fn str_mentions_aarch64(s : String) -> Bool {
  let low = s.trim().to_owned().to_lower()
  low.contains("aarch64") ||
  low.contains("arm64") ||
  low.contains("armv8a") ||
  low.contains("armv8")
}

///|
pub fn str_mentions_rewrite_lane(s : String) -> Bool {
  s.trim().to_owned().to_lower().contains("rewrite")
}

///|
fn aarch64_json_str(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn aarch64_json_str_array(obj : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(xs)) =>
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// Strict optional boolean flag decoder (`W4-07`):
/// - Missing key -> `Ok(None)`
/// - JSON `true` / `false` -> `Ok(Some(true))` / `Ok(Some(false))`
/// - ANY non-boolean value (`"true"`, `"false"`, `1`, `0`, `null`, `[]`, `{}`)
///   -> `Err("non-boolean flag '<key>'")`.
pub fn decode_strict_opt_bool(
  obj : Map[String, Json],
  key : String,
) -> Result[Bool?, String] {
  match obj.get(key) {
    None => Ok(None)
    Some(True) => Ok(Some(true))
    Some(False) => Ok(Some(false))
    Some(_) => Err("non-boolean flag '" + key + "'")
  }
}

///|
fn aarch64_entry_is_aarch64(obj : Map[String, Json]) -> Bool {
  let fields = [
    "arch", "target_arch", "target", "architecture", "name", "gate_id",
    "stage_id", "lane_id", "id", "kind", "lane_type", "description", "backend",
  ]
  for f in fields {
    if str_mentions_aarch64(aarch64_json_str(obj, f)) {
      return true
    }
  }
  for arr_key in ["compatible_lanes", "architectures", "targets", "arches"] {
    for item in aarch64_json_str_array(obj, arr_key) {
      if str_mentions_aarch64(item) {
        return true
      }
    }
  }
  false
}

///|
fn aarch64_entry_names_rewrite_lane(obj : Map[String, Json]) -> Bool {
  let rw_fields = [
    "lane_id", "id", "kind", "lane_type", "backend", "lane_kind", "name",
    "gate_id", "stage_id",
  ]
  for f in rw_fields {
    if str_mentions_rewrite_lane(aarch64_json_str(obj, f)) {
      return true
    }
  }
  for lane in aarch64_json_str_array(obj, "compatible_lanes") {
    if str_mentions_rewrite_lane(lane) {
      return true
    }
  }
  false
}

///|
fn aarch64_decode_rewrite_lane_field(
  obj : Map[String, Json],
) -> Result[(Bool, Bool), String] {
  // Returns (truthy, falsy)
  match obj.get("rewrite_lane") {
    None => Ok((false, false))
    Some(True) => Ok((true, false))
    Some(False) => Ok((false, true))
    Some(Object(_)) => Ok((true, false))
    Some(String(s)) => {
      let low = s.trim().to_owned().to_lower()
      if low == "true" || low == "false" {
        Err("non-boolean flag 'rewrite_lane'")
      } else if low == "" || low == "none" {
        Ok((false, true))
      } else {
        Ok((true, false))
      }
    }
    Some(_) => Err("non-boolean flag 'rewrite_lane'")
  }
}

///|
/// Shared Q12-20 rewrite-lane flag checker across all pack sections (`W4-07`).
/// Returns `Ok((contradictory_flags, defines_rewrite_lane))` or
/// `Err("non-boolean flag '<key>'")` on any malformed flag type.
pub fn check_aarch64_rewrite_flags(
  section : String,
  obj : Map[String, Json],
) -> Result[(Bool, Bool), String] {
  let enabled_val = match decode_strict_opt_bool(obj, "enabled") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rw_lane_en = match decode_strict_opt_bool(obj, "rewrite_lane_enabled") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rw_en = match decode_strict_opt_bool(obj, "rewrite_enabled") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (rw_lane_true, rw_lane_false) = match
    aarch64_decode_rewrite_lane_field(obj) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let any_rw_true = rw_lane_en == Some(true) ||
    rw_en == Some(true) ||
    rw_lane_true
  let any_rw_false = rw_lane_en == Some(false) ||
    rw_en == Some(false) ||
    rw_lane_false
  let contradictory = (enabled_val == Some(false) && any_rw_true) ||
    (section == "rewrite_lanes" && enabled_val == Some(true) && any_rw_false) ||
    (any_rw_true && any_rw_false)
  let names_rw = aarch64_entry_names_rewrite_lane(obj)
  let defines_rw = contradictory ||
    any_rw_true ||
    names_rw ||
    (section == "rewrite_lanes" && enabled_val != Some(false))
  Ok((contradictory, defines_rw))
}

///|
fn aarch64_parse_level_rank_strict(raw : String) -> Int {
  match raw.trim().to_owned() {
    "L0" => 0
    "L1" => 1
    "L2" => 2
    "L3" => 3
    _ => -1
  }
}

///|
fn aarch64_entry_max_level_rank(obj : Map[String, Json]) -> Result[Int, String] {
  let level_fields = [
    "level", "lattice_floor", "max_level", "evidence_ceiling",
    "assurance_level", "max_assurance_level", "ceiling", "level_cap", "cap",
    "min_level",
  ]
  let mut found = false
  let mut max_rank = 0
  for f in level_fields {
    match obj.get(f) {
      Some(String(s)) => {
        let rank = aarch64_parse_level_rank_strict(s)
        if rank < 0 {
          return Err("invalid assurance level '" + s + "' in field '" + f + "'")
        }
        if !found || rank > max_rank {
          max_rank = rank
        }
        found = true
      }
      Some(_) => return Err("non-string assurance level in field '" + f + "'")
      None => ()
    }
  }
  Ok(if found { max_rank } else { 0 })
}

///|
fn aarch64_entry_label(
  section : String,
  idx : Int,
  obj : Map[String, Json],
) -> String {
  let id_fields = ["lane_id", "gate_id", "name", "stage_id", "id", "arch"]
  for f in id_fields {
    let v = aarch64_json_str(obj, f)
    if v != "" {
      return section + "[" + v + "]"
    }
  }
  section + "[" + idx.to_string() + "]"
}

///|
/// Unified Q12-20 (`W4-07`) AArch64 pack admission validator covering all 10
/// pack sections, all 10 assurance-level fields, strict boolean flags
/// (`enabled`, `rewrite_lane_enabled`, `rewrite_enabled`), contradictory flags,
/// AArch64 `<= L1` cap, and AArch64 rewrite-lane ban.
pub fn validate_aarch64_pack_json(raw : String) -> AArch64PackPolicyReport {
  let diagnostics : Array[String] = []
  let entries : Array[AArch64PackEntryDecision] = []
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    _ =>
      return {
        ok: false,
        verdict: Failed,
        pack_name: "",
        entries_inspected: 0,
        aarch64_entries_checked: 0,
        entries: [],
        diagnostics: [
          "Q12-20[invalid-pack-schema]: invalid JSON in crypto domain pack",
        ],
      }
  }
  let root = match parsed {
    Object(m) => m
    _ =>
      return {
        ok: false,
        verdict: Failed,
        pack_name: "",
        entries_inspected: 0,
        aarch64_entries_checked: 0,
        entries: [],
        diagnostics: [
          "Q12-20[invalid-pack-schema]: crypto domain pack root must be a JSON object",
        ],
      }
  }
  let schema = aarch64_json_str(root, "schema")
  let pack_name = aarch64_json_str(root, "pack_name")
  if schema != "silverfire-domain-pack/1" {
    return {
      ok: false,
      verdict: Failed,
      pack_name,
      entries_inspected: 0,
      aarch64_entries_checked: 0,
      entries: [],
      diagnostics: [
        "Q12-20[invalid-pack-schema]: expected schema 'silverfire-domain-pack/1', got '" +
        schema +
        "'",
      ],
    }
  }
  let sections = [
    "jasmin_lanes", "rewrite_lanes", "evidence_kinds", "targets", "lanes",
    "backends", "stages", "gates", "pipeline_stages", "architectures",
  ]
  let mut entries_inspected = 0
  let mut aarch64_entries_checked = 0
  let mut all_ok = true

  for section in sections {
    match root.get(section) {
      None => ()
      Some(Array(items)) =>
        for i = 0; i < items.length(); i = i + 1 {
          match items[i] {
            Object(obj) => {
              entries_inspected = entries_inspected + 1
              let is_arm64 = aarch64_entry_is_aarch64(obj)
              if is_arm64 {
                aarch64_entries_checked = aarch64_entries_checked + 1
              }
              let lbl = aarch64_entry_label(section, i, obj)
              let mut entry_ok = true
              let mut malformed_flag = false
              let mut contradictory = false
              let mut defines_rw = false
              match check_aarch64_rewrite_flags(section, obj) {
                Err(fe) => {
                  malformed_flag = true
                  entry_ok = false
                  all_ok = false
                  diagnostics.push(
                    "Q12-20[malformed-lane-flag]: entry " + lbl + ": " + fe,
                  )
                }
                Ok((c, d)) => {
                  contradictory = c
                  defines_rw = d
                }
              }
              let (rank, level_err) = match aarch64_entry_max_level_rank(obj) {
                Ok(r) => (r, "")
                Err(le) => (-1, le)
              }
              if !malformed_flag {
                if is_arm64 && (defines_rw || contradictory) {
                  entry_ok = false
                  all_ok = false
                  diagnostics.push(
                    "Q12-20[aarch64-rewrite-lane-forbidden]: entry " +
                    lbl +
                    " enables or defines a forbidden AArch64 rewrite lane",
                  )
                }
                if !is_arm64 && contradictory {
                  entry_ok = false
                  all_ok = false
                  diagnostics.push(
                    "Q12-20[contradictory-lane-flags]: entry " +
                    lbl +
                    " declares contradictory enabled/rewrite_lane_enabled flags",
                  )
                }
              }
              if is_arm64 && (rank < 0 || rank > 1) {
                entry_ok = false
                all_ok = false
                let suffix = if level_err != "" {
                  ": " + level_err
                } else {
                  " exceeds AArch64 <= L1 assurance ceiling (level_rank=" +
                  rank.to_string() +
                  ")"
                }
                diagnostics.push(
                  "Q12-20[aarch64-level-cap-exceeded]: entry " + lbl + suffix,
                )
              }
              if !is_arm64 && (rank < 0 || rank > 3) {
                entry_ok = false
                all_ok = false
                let suffix = if level_err != "" {
                  ": " + level_err
                } else {
                  " declares invalid assurance level rank " + rank.to_string()
                }
                diagnostics.push(
                  "Q12-20[invalid-level-rank]: entry " + lbl + suffix,
                )
              }
              entries.push({
                section,
                label: lbl,
                is_aarch64: is_arm64,
                max_level_rank: rank,
                contradictory_flags: contradictory,
                defines_rewrite_lane: defines_rw,
                malformed_flag,
                ok: entry_ok,
              })
            }
            _ => {
              all_ok = false
              diagnostics.push(
                "Q12-20[invalid-pack-schema]: non-object entry in section '" +
                section +
                "'",
              )
            }
          }
        }
      Some(_) => {
        all_ok = false
        diagnostics.push(
          "Q12-20[invalid-pack-schema]: section '" +
          section +
          "' must be a JSON array",
        )
      }
    }
  }

  {
    ok: all_ok,
    verdict: if all_ok { Passed } else { Failed },
    pack_name,
    entries_inspected,
    aarch64_entries_checked,
    entries,
    diagnostics,
  }
}
