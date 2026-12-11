///| Native Coordinator Gameplan Warden integration (`WD-COORD-001`..`008`,
/// `WD-COORD-RAM`, `WD-COORD-DISK`):
/// Delegates typed Gameplan validation, DAG/write-ownership enforcement,
/// Tick-0 Warden arming, backfill saturation, hang/heartbeat freshness,
/// installed formal-tool scheduling, and non-upgradable `L0..L3` / 10-value
/// `EvidenceVerdict` enforcement to `hoskinson/selune_coordinator` (`@coord`).

///|
pub const COORD_DEFAULT_JSON_PATH : String = "gameplan.json"

///|
pub const COORD_DEFAULT_MD_PATH : String = "COORDINATOR-GAMEPLAN.md"

///|
#derive(Eq, Debug)
pub(all) struct CoordinatorWatchSnapshot {
  enabled : Bool
  plan_path : String
  plan_exists : Bool
  plan_content : String
  md_exists : Bool
  md_content : String
  now_s : Int64
}

///| Map `@coord.FindingSeverity` directly into Warden `Severity` (`Info` -> `Improvement`).
fn map_coord_severity(sev : @coord.FindingSeverity) -> Severity {
  match sev {
    @coord.FindingSeverity::Critical => Severity::Critical
    @coord.FindingSeverity::High => Severity::High
    @coord.FindingSeverity::Medium => Severity::Medium
    @coord.FindingSeverity::Info => Severity::Improvement
  }
}

///| Concise finding title for each `WD-COORD-*` rule code.
fn coord_finding_title(code : String) -> String {
  match code {
    "WD-COORD-001" => "Coordinator idle-cell saturation violation"
    "WD-COORD-002" => "Coordinator solo-implementor drift detected"
    "WD-COORD-003" => "Coordinator Tick-0 Warden or gameplan contract violation"
    "WD-COORD-004" => "Coordinator disjoint write-ownership violation"
    "WD-COORD-005" => "Coordinator task dependency DAG violation"
    "WD-COORD-006" => "Coordinator installed formal-tool scheduling violation"
    "WD-COORD-007" => "Coordinator non-upgradable evidence lattice violation"
    "WD-COORD-008" => "Coordinator worker hang or heartbeat staleness violation"
    "WD-COORD-RAM" => "Coordinator host RAM budget violation"
    "WD-COORD-DISK" => "Coordinator host disk safety violation"
    _ => "Coordinator contract violation"
  }
}

///| Actionable remediation guidance for each `WD-COORD-*` rule code.
fn coord_finding_remediation(code : String) -> String {
  match code {
    "WD-COORD-001" =>
      "Run `./bin/selune coordinator backfill --json <PLAN> --now <SEC>` and dispatch unblocked tasks until idle_workers <= 2."
    "WD-COORD-002" =>
      "Stop direct coordinator product edits and delegate all implementation work to active worker cells."
    "WD-COORD-003" =>
      "Arm a healthy Tick-0 Warden with a valid 64-hex tick0_receipt_sha256 and typed gameplan.json before Wave 1 dispatch."
    "WD-COORD-004" =>
      "Eliminate overlapping write_paths, frozen-path writes, or Warden write grants, then re-run `./bin/selune coordinator lint`."
    "WD-COORD-005" =>
      "Resolve duplicate IDs, dependency cycles, dangling dependencies, or wave inversions in gameplan.json."
    "WD-COORD-006" =>
      "Schedule dedicated formal-QA tasks covering every installed formal tool declared in installed_formal_tools."
    "WD-COORD-007" =>
      "Never upgrade L0..L3 evidence tiers or non-positive verdicts; attach verified positive controls for every positive claim."
    "WD-COORD-008" =>
      "Reclaim or restart cells hung >= 1800s and record a fresh 5-minute coordinator heartbeat (< 300s)."
    "WD-COORD-RAM" =>
      "Reduce active cell concurrency or per-cell MemoryMax so cells * cap_mb * 4 <= free_ram_mb * 3."
    "WD-COORD-DISK" =>
      "Clear disk-governor STOP and free disk space above the admission floor before dispatching cells."
    _ => "Run `./bin/selune coordinator audit --json <PLAN> --now <SEC>` and resolve every finding."
  }
}

///| Evaluate an active coordinator run snapshot via `@coord.parse_gameplan_json`
/// and `@coord.evaluate_coordinator_warden(plan, now_s)`.
/// Emits zero findings when `snap.enabled` is false so standard non-coordinator
/// repository ticks incur zero false positives.
pub fn check_coordinator_gameplan(
  snap : CoordinatorWatchSnapshot,
) -> Array[Finding] {
  if !snap.enabled {
    return []
  }
  let findings : Array[Finding] = []
  let label = if trim_ascii(snap.plan_path) != "" {
    snap.plan_path
  } else {
    COORD_DEFAULT_JSON_PATH
  }
  if !snap.plan_exists || trim_ascii(snap.plan_content) == "" {
    let ev = if snap.md_exists {
      COORD_DEFAULT_MD_PATH +
      " is present without a paired non-empty typed " +
      label
    } else {
      label + " is absent or empty for an enabled coordinator run"
    }
    findings.push({
      id: "WD-COORD-003",
      category: "coordinator",
      severity: Severity::High,
      title: coord_finding_title("WD-COORD-003"),
      evidence: ev,
      remediation: coord_finding_remediation("WD-COORD-003"),
    })
    return findings
  }
  if snap.now_s < 0L || snap.now_s > 2147483647L {
    findings.push({
      id: "WD-COORD-008",
      category: "coordinator",
      severity: Severity::High,
      title: coord_finding_title("WD-COORD-008"),
      evidence: "now_s=" + snap.now_s.to_string() + " is outside valid Int32 epoch range [0, 2147483647]",
      remediation: coord_finding_remediation("WD-COORD-008"),
    })
    return findings
  }
  match @coord.parse_gameplan_json(snap.plan_content) {
    Err(err) => {
      findings.push({
        id: "WD-COORD-003",
        category: "coordinator",
        severity: Severity::High,
        title: coord_finding_title("WD-COORD-003"),
        evidence: label + ": " + err,
        remediation: coord_finding_remediation("WD-COORD-003"),
      })
      findings
    }
    Ok(plan) => {
      let report = @coord.evaluate_coordinator_warden(plan, snap.now_s.to_int())
      for cf in report.findings {
        findings.push({
          id: cf.code,
          category: "coordinator",
          severity: map_coord_severity(cf.severity),
          title: coord_finding_title(cf.code),
          evidence: label + " (" + plan.run_id + "): " + cf.message,
          remediation: coord_finding_remediation(cf.code),
        })
      }
      findings
    }
  }
}
