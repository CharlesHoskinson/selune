///|
/// Q12-20: Crypto domain pack AArch64 Jasmin L1 assurance ceiling validator.
///
/// Validates `libs/silverfire_mt/crypto-domain-pack.json` and arbitrary
/// `silverfire-domain-pack/1` JSON manifests ensuring EVERY AArch64 Jasmin entry:
///   1. Declares maximum assurance level `<= L1` (`L0` or `L1`; rejects `L2`/`L3`), AND
///   2. Defines or enables NO rewrite lane.
/// Every entry check is governed directly by `@proofs.q12_aarch64_entry_admissible`.

///|
fn str_mentions_aarch64(s : String) -> Bool {
  let low = ascii_lower(s)
  low.contains("aarch64") ||
  low.contains("arm64") ||
  low.contains("armv8a") ||
  low.contains("armv8")
}

///|
fn str_mentions_rewrite_lane(s : String) -> Bool {
  let low = ascii_lower(s)
  low.contains("rewrite")
}

///|
fn parse_level_rank_strict(s : String) -> Int {
  match s {
    "L0" => 0
    "L1" => 1
    "L2" => 2
    "L3" => 3
    _ => -1
  }
}

///|
fn json_obj_string(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn json_obj_string_array(obj : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(items)) =>
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn entry_is_aarch64(obj : Map[String, Json]) -> Bool {
  let fields = [
    "arch", "target_arch", "target", "architecture", "name", "gate_id",
    "stage_id", "lane_id", "description", "backend",
  ]
  for f in fields {
    if str_mentions_aarch64(json_obj_string(obj, f)) {
      return true
    }
  }
  for lane in json_obj_string_array(obj, "compatible_lanes") {
    if str_mentions_aarch64(lane) {
      return true
    }
  }
  for arch in json_obj_string_array(obj, "architectures") {
    if str_mentions_aarch64(arch) {
      return true
    }
  }
  false
}

///|
fn entry_defines_rewrite_lane(
  section : String,
  obj : Map[String, Json],
) -> Bool {
  if section == "rewrite_lanes" {
    match obj.get("enabled") {
      Some(False) => return false
      _ => return true
    }
  }
  match obj.get("rewrite_lane_enabled") {
    Some(True) => return true
    _ => ()
  }
  match obj.get("rewrite_lane") {
    Some(True) => return true
    Some(String(s)) => if s != "" && ascii_lower(s) != "none" { return true }
    Some(Object(_)) => return true
    _ => ()
  }
  let check_fields = ["backend", "lane_kind", "name", "gate_id", "stage_id"]
  for f in check_fields {
    if str_mentions_rewrite_lane(json_obj_string(obj, f)) {
      return true
    }
  }
  for lane in json_obj_string_array(obj, "compatible_lanes") {
    if str_mentions_rewrite_lane(lane) {
      return true
    }
  }
  false
}

///|
fn entry_max_level_rank(obj : Map[String, Json]) -> Int {
  let level_fields = [
    "level", "lattice_floor", "max_level", "evidence_ceiling", "assurance_level",
  ]
  let mut found = false
  let mut max_rank = 0
  for f in level_fields {
    match obj.get(f) {
      Some(String(s)) => {
        let rank = parse_level_rank_strict(s)
        if rank < 0 {
          return -1
        }
        if !found || rank > max_rank {
          max_rank = rank
        }
        found = true
      }
      Some(_) => return -1
      None => ()
    }
  }
  if found {
    max_rank
  } else {
    // Entries without an explicit level field default to L0 unless they define a rewrite lane.
    0
  }
}

///|
fn entry_label(section : String, idx : Int, obj : Map[String, Json]) -> String {
  let id_fields = ["gate_id", "name", "stage_id", "lane_id", "arch"]
  for f in id_fields {
    let v = json_obj_string(obj, f)
    if v != "" {
      return section + "[" + v + "]"
    }
  }
  section + "[" + idx.to_string() + "]"
}

///|
/// Q12-20: Validate a `silverfire-domain-pack/1` JSON string ensuring every
/// AArch64 Jasmin entry carries max assurance level `<= L1` and defines NO rewrite lane.
pub fn validate_crypto_pack_aarch64_cap(
  json_text : String,
) -> Aarch64PackCheckResult {
  let diagnostics : Array[String] = []
  let parsed = @json.parse(json_text) catch {
    _ =>
      return {
        ok: false,
        verdict: @ev.Failed,
        pack_name: "",
        entries_inspected: 0,
        aarch64_entries_checked: 0,
        diagnostics: ["Q12-20[aarch64-exceeds-l1]: invalid JSON in crypto domain pack"],
      }
  }
  let root = match parsed {
    Object(m) => m
    _ =>
      return {
        ok: false,
        verdict: @ev.Failed,
        pack_name: "",
        entries_inspected: 0,
        aarch64_entries_checked: 0,
        diagnostics: [
          "Q12-20[aarch64-exceeds-l1]: crypto domain pack root must be a JSON object",
        ],
      }
  }
  let schema = json_obj_string(root, "schema")
  if schema != "silverfire-domain-pack/1" {
    return {
      ok: false,
      verdict: @ev.Failed,
      pack_name: json_obj_string(root, "pack_name"),
      entries_inspected: 0,
      aarch64_entries_checked: 0,
      diagnostics: [
        "Q12-20[aarch64-exceeds-l1]: expected schema 'silverfire-domain-pack/1', got '" +
        schema +
        "'",
      ],
    }
  }
  let pack_name = json_obj_string(root, "pack_name")
  let sections = [
    "evidence_kinds", "gates", "pipeline_stages", "jasmin_lanes",
    "rewrite_lanes", "architectures", "targets",
  ]
  let mut entries_inspected = 0
  let mut aarch64_entries_checked = 0
  let mut all_ok = true

  for section in sections {
    match root.get(section) {
      Some(Array(items)) =>
        for i = 0; i < items.length(); i = i + 1 {
          match items[i] {
            Object(obj) => {
              entries_inspected = entries_inspected + 1
              let is_arm64 = entry_is_aarch64(obj)
              let rank = entry_max_level_rank(obj)
              let defines_rw = entry_defines_rewrite_lane(section, obj)
              if is_arm64 {
                aarch64_entries_checked = aarch64_entries_checked + 1
              }
              let entry_ok = @proofs.q12_aarch64_entry_admissible(
                is_arm64, rank, defines_rw,
              )
              if !entry_ok {
                all_ok = false
                let lbl = entry_label(section, i, obj)
                diagnostics.push(
                  "Q12-20[aarch64-exceeds-l1]: entry " +
                  lbl +
                  " violates AArch64 <= L1 / no-rewrite-lane cap (level_rank=" +
                  rank.to_string() +
                  ", rewrite_lane=" +
                  defines_rw.to_string() +
                  ")",
                )
              }
            }
            _ => {
              all_ok = false
              diagnostics.push(
                "Q12-20[aarch64-exceeds-l1]: non-object entry in section '" +
                section +
                "'",
              )
            }
          }
        }
      Some(_) => {
        all_ok = false
        diagnostics.push(
          "Q12-20[aarch64-exceeds-l1]: section '" +
          section +
          "' must be a JSON array",
        )
      }
      None => ()
    }
  }

  {
    ok: all_ok,
    verdict: if all_ok { @ev.Passed } else { @ev.Failed },
    pack_name,
    entries_inspected,
    aarch64_entries_checked,
    diagnostics,
  }
}

///|
/// Q12-20: Read a crypto domain pack JSON file from disk and validate the AArch64 L1 cap.
pub fn validate_crypto_pack_aarch64_cap_file(
  path : String,
) -> Aarch64PackCheckResult {
  let text = @fs.read_file_to_string(path) catch {
    _ =>
      return {
        ok: false,
        verdict: @ev.Failed,
        pack_name: "",
        entries_inspected: 0,
        aarch64_entries_checked: 0,
        diagnostics: [
          "Q12-20[aarch64-exceeds-l1]: unable to read crypto domain pack file '" +
          path +
          "'",
        ],
      }
  }
  validate_crypto_pack_aarch64_cap(text)
}
