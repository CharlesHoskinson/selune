///|
/// Q06-08 Packaging boundary verification: ensures the in-tree DBOS adapter
/// module resides under `libs/` outside the Silverfire core libraries
/// (`libs/mars`, `libs/evidence`, `libs/coordinator`, `libs/runtime`) and that
/// zero core modules import DBOS or embed DBOS runtime types.

///|
pub const CANONICAL_DBOS_ADAPTER_REL_PATH : String = "libs/adapter/dbos"

///|
#derive(Eq, Debug)
pub(all) struct DbosBoundaryReport {
  ok : Bool
  adapter_path : String
  violations : Array[String]
}

///|
fn is_core_module_path(path : String) -> Bool {
  path == "libs/mars" ||
  path.has_prefix("libs/mars/") ||
  path == "libs/evidence" ||
  path.has_prefix("libs/evidence/") ||
  path == "libs/coordinator" ||
  path.has_prefix("libs/coordinator/") ||
  path == "libs/runtime" ||
  path.has_prefix("libs/runtime/")
}

///|
fn contains_dbos_coupling_token(content : String) -> String? {
  let forbidden : Array[String] = [
    "hoskinson/silverfire_dbos_adapter",
    "silverfire_dbos_adapter",
    "DbosReplayAdapter",
    "DbosAgendaEntry",
    "DbosReplayStore",
    "libs/adapter/dbos",
  ]
  for tok in forbidden {
    if content.contains(tok) {
      return Some(tok)
    }
  }
  None
}

///|
/// Q06-08: Validate that the DBOS adapter resides in-tree under `libs/` outside
/// core, carries Apache-2.0 license metadata, and that no core module manifest
/// or source embeds DBOS imports or DBOS runtime types.
pub fn verify_dbos_packaging_boundary(
  adapter_rel_path : String,
  adapter_moon_mod : String,
  core_files : Array[(String, String)],
) -> DbosBoundaryReport {
  let violations : Array[String] = []
  let norm = if adapter_rel_path.has_prefix("./") {
    adapter_rel_path[2:].to_owned()
  } else {
    adapter_rel_path
  }

  if norm == "" || norm.has_prefix("/") || norm.contains("..") || norm.contains("://") {
    violations.push(
      "Q06-08 violation: DBOS adapter path '" +
      adapter_rel_path +
      "' is outside the Selune repository or non-canonical",
    )
  } else if !norm.has_prefix("libs/") {
    violations.push(
      "Q06-08 violation: DBOS adapter path '" +
      norm +
      "' must reside under libs/ inside the Selune repository",
    )
  } else if is_core_module_path(norm) {
    violations.push(
      "Q06-08 violation: DBOS adapter path '" +
      norm +
      "' must reside outside Silverfire core modules",
    )
  }

  if adapter_moon_mod == "" {
    violations.push(
      "Q06-08 violation: DBOS adapter moon.mod missing at " +
      norm +
      "/moon.mod",
    )
  } else {
    if !adapter_moon_mod.contains("Apache-2.0") {
      violations.push(
        "Q06-08 violation: DBOS adapter moon.mod must declare Apache-2.0 license",
      )
    }
    if !adapter_moon_mod.contains("silverfire_dbos_adapter") {
      violations.push(
        "Q06-08 violation: DBOS adapter moon.mod must name hoskinson/silverfire_dbos_adapter",
      )
    }
  }

  for entry in core_files {
    let (file_path, content) = entry
    let fp = if file_path.has_prefix("./") {
      file_path[2:].to_owned()
    } else {
      file_path
    }
    if is_core_module_path(fp) {
      match contains_dbos_coupling_token(content) {
        Some(tok) =>
          violations.push(
            "Q06-08 violation: core file '" +
            fp +
            "' embeds forbidden DBOS coupling '" +
            tok +
            "'",
          )
        None => ()
      }
    }
  }

  { ok: violations.length() == 0, adapter_path: norm, violations }
}
