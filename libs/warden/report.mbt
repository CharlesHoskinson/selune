///| Deterministic reporting, JSON/Markdown serialization, log status parsing,
/// and session-start brief rendering for Selune Warden.

///|
fn sort_findings(findings : Array[Finding]) -> Array[Finding] {
  let out : Array[Finding] = []
  for f in findings {
    out.push(f)
  }
  // Simple deterministic insertion sort by (severity.rank(), id, evidence)
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 {
      let cur = out[j]
      let swap = if cur.severity.rank() != key.severity.rank() {
        cur.severity.rank() > key.severity.rank()
      } else if cur.id != key.id {
        cur.id > key.id
      } else {
        cur.evidence > key.evidence
      }
      if swap {
        out[j + 1] = out[j]
        j = j - 1
      } else {
        break
      }
    }
    out[j + 1] = key
  }
  out
}

///| Construct a canonical TickReport with sorted findings, exact severity counts,
/// honest verification metrics, and Q09-07/Q09-08 pack/check/skip inventory.
pub fn build_tick_report_with_inventory(
  timestamp_utc : String,
  tick_number : Int,
  repo_root : String,
  host : HostSnapshot,
  findings : Array[Finding],
  metrics : AuditMetrics,
  inventory : TickCheckInventory,
) -> TickReport {
  let sorted = sort_findings(findings)
  let mut c = 0
  let mut h = 0
  let mut m = 0
  let mut imp = 0
  for f in sorted {
    match f.severity {
      Critical => c = c + 1
      High => h = h + 1
      Medium => m = m + 1
      Improvement => imp = imp + 1
    }
  }
  {
    timestamp_utc,
    tick_number,
    repo_root,
    host,
    findings: sorted,
    critical_count: c,
    high_count: h,
    medium_count: m,
    improvement_count: imp,
    metrics,
    inventory,
  }
}

///| Construct a canonical TickReport with sorted findings, exact severity counts,
/// and honest verification metrics.
pub fn build_tick_report_with_metrics(
  timestamp_utc : String,
  tick_number : Int,
  repo_root : String,
  host : HostSnapshot,
  findings : Array[Finding],
  metrics : AuditMetrics,
) -> TickReport {
  let inv = default_tick_inventory_for_scope(metrics.scope)
  build_tick_report_with_inventory(
    timestamp_utc,
    tick_number,
    repo_root,
    host,
    findings,
    metrics,
    inv,
  )
}

///| Construct a canonical TickReport with sorted findings and exact severity counts.
pub fn build_tick_report(
  timestamp_utc : String,
  tick_number : Int,
  repo_root : String,
  host : HostSnapshot,
  findings : Array[Finding],
) -> TickReport {
  build_tick_report_with_metrics(
    timestamp_utc,
    tick_number,
    repo_root,
    host,
    findings,
    AuditMetrics::empty(),
  )
}

///| Exit code for `warden gate`: 0 if no blocking findings, else 1.
pub fn gate_exit_code(report : TickReport, strict : Bool) -> Int {
  if report.critical_count > 0 || report.high_count > 0 {
    return 1
  }
  if strict && report.medium_count > 0 {
    return 1
  }
  0
}

///| Render initial append-safe WARDEN-LOG.md header.
pub fn render_init_header(session_name : String) -> String {
  let name = if session_name == "" { "Selune Session" } else { session_name }
  "# " +
  name +
  " — Warden Process Audit Log\n\n" +
  "Append-only meta-process audit log covering zero-Python hygiene, attribution leaks, MARS code_pin and vacuity checks, formal mirror and .mbti staleness, host safety, and workflow leverage.\n\n" +
  "---\n"
}

///| Render one append-only Markdown tick block for WARDEN-LOG.md.
pub fn render_markdown_tick(report : TickReport) -> String {
  let sb = StringBuilder()
  sb.write_string("\n## ")
  sb.write_string(report.timestamp_utc)
  sb.write_string(" — Tick ")
  sb.write_string(report.tick_number.to_string())
  sb.write_string(" (Warden Automated Audit)\n\n")
  sb.write_string("- **Repo:** `")
  sb.write_string(report.repo_root)
  sb.write_string("` HEAD=`")
  sb.write_string(report.host.git_head)
  sb.write_string("`, dirty=`")
  sb.write_string(report.host.dirty_count.to_string())
  sb.write_string("`, worktrees=`")
  sb.write_string(report.host.worktree_count.to_string())
  sb.write_string("`\n")
  sb.write_string("- **Host:** disk-governor STOP=`")
  sb.write_string(if report.host.stop_flag_present { "ACTIVE" } else { "absent" })
  sb.write_string("`, scratch `")
  sb.write_string(report.host.scratch_path)
  sb.write_string("` (device `")
  sb.write_string(report.host.scratch_device)
  sb.write_string("`)=`")
  sb.write_string(report.host.scratch_used_pct.to_string())
  sb.write_string("%`, `/tmp`=`")
  sb.write_string(report.host.tmp_used_mib.to_string())
  sb.write_string(" MiB`, `/dev/shm`=`")
  sb.write_string(report.host.shm_used_mib.to_string())
  sb.write_string(" MiB`\n")
  sb.write_string("- **Scope:** `")
  sb.write_string(report.metrics.scope)
  sb.write_string("`\n")
  sb.write_string(
    "- **Assurance Checks (honest counts; CAG ID presence is schema check only, not proof closure):** CAG IDs present=`",
  )
  sb.write_string(report.metrics.cag_ids_present.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.cag_ids_expected.to_string())
  sb.write_string("`, checklist receipts valid JSON=`")
  sb.write_string(report.metrics.cag_receipts_verified.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.cag_receipts_total.to_string())
  sb.write_string("`, MARS 64-hex pins matched=`")
  sb.write_string(report.metrics.mars_pins_verified.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.mars_pins_total.to_string())
  sb.write_string("`, mirror SHA-256 parity=`")
  sb.write_string(report.metrics.mirror_digests_verified.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.mirror_digests_total.to_string())
  sb.write_string("`\n")
  sb.write_string("- **Counts:** critical=`")
  sb.write_string(report.critical_count.to_string())
  sb.write_string("`, high=`")
  sb.write_string(report.high_count.to_string())
  sb.write_string("`, medium=`")
  sb.write_string(report.medium_count.to_string())
  sb.write_string("`, improvement=`")
  sb.write_string(report.improvement_count.to_string())
  sb.write_string("`\n\n")
  if report.findings.length() == 0 {
    sb.write_string("### Findings\n\n- All Warden checks passed with zero findings.\n")
  } else {
    sb.write_string("### Findings\n\n")
    for i = 0; i < report.findings.length(); i = i + 1 {
      let f = report.findings[i]
      sb.write_string((i + 1).to_string())
      sb.write_string(". **[")
      sb.write_string(f.severity.to_string())
      sb.write_string("] ")
      sb.write_string(f.id)
      sb.write_string(": ")
      sb.write_string(f.title)
      sb.write_string("**\n")
      sb.write_string("   - **Evidence:** ")
      sb.write_string(f.evidence)
      sb.write_string("\n")
      sb.write_string("   - **Fix:** ")
      sb.write_string(f.remediation)
      sb.write_string("\n")
    }
  }
  sb.to_string()
}

///|
fn write_json_escaped(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  let chars = s.to_array()
  for c in chars {
    match c {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => {
        let code = c.to_int()
        if code < 32 {
          sb.write_string("\\u00")
          sb.write_char(hex_nibble((code >> 4).reinterpret_as_uint()))
          sb.write_char(hex_nibble(code.reinterpret_as_uint()))
        } else {
          sb.write_char(c)
        }
      }
    }
  }
  sb.write_char('"')
}

///| Render compact machine-readable JSON for `warden tick --json`.
pub fn render_json_report(report : TickReport) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"selune.warden.tick.v1\",\"timestamp_utc\":")
  write_json_escaped(sb, report.timestamp_utc)
  sb.write_string(",\"tick_number\":")
  sb.write_string(report.tick_number.to_string())
  sb.write_string(",\"repo_root\":")
  write_json_escaped(sb, report.repo_root)
  sb.write_string(",\"host\":{\"stop_flag_present\":")
  sb.write_string(if report.host.stop_flag_present { "true" } else { "false" })
  sb.write_string(",\"scratch_used_pct\":")
  sb.write_string(report.host.scratch_used_pct.to_string())
  sb.write_string(",\"scratch_path\":")
  write_json_escaped(sb, report.host.scratch_path)
  sb.write_string(",\"scratch_device\":")
  write_json_escaped(sb, report.host.scratch_device)
  sb.write_string(",\"scratch_probe_error\":")
  write_json_escaped(sb, report.host.scratch_probe_error)
  sb.write_string(",\"tmp_used_mib\":")
  sb.write_string(report.host.tmp_used_mib.to_string())
  sb.write_string(",\"shm_used_mib\":")
  sb.write_string(report.host.shm_used_mib.to_string())
  sb.write_string(",\"worktree_count\":")
  sb.write_string(report.host.worktree_count.to_string())
  sb.write_string(",\"git_head\":")
  write_json_escaped(sb, report.host.git_head)
  sb.write_string(",\"dirty_count\":")
  sb.write_string(report.host.dirty_count.to_string())
  sb.write_string("},\"scope\":")
  write_json_escaped(sb, report.metrics.scope)
  sb.write_string(",\"metrics\":{\"cag_ids_present\":")
  sb.write_string(report.metrics.cag_ids_present.to_string())
  sb.write_string(",\"cag_ids_expected\":")
  sb.write_string(report.metrics.cag_ids_expected.to_string())
  sb.write_string(",\"cag_ids_note\":\"identifier_presence_only_not_proof_status\"")
  sb.write_string(",\"cag_receipts_verified\":")
  sb.write_string(report.metrics.cag_receipts_verified.to_string())
  sb.write_string(",\"cag_receipts_total\":")
  sb.write_string(report.metrics.cag_receipts_total.to_string())
  sb.write_string(",\"mars_pins_verified\":")
  sb.write_string(report.metrics.mars_pins_verified.to_string())
  sb.write_string(",\"mars_pins_total\":")
  sb.write_string(report.metrics.mars_pins_total.to_string())
  sb.write_string(",\"mirror_digests_verified\":")
  sb.write_string(report.metrics.mirror_digests_verified.to_string())
  sb.write_string(",\"mirror_digests_total\":")
  sb.write_string(report.metrics.mirror_digests_total.to_string())
  sb.write_string("},\"counts\":{\"critical\":")
  sb.write_string(report.critical_count.to_string())
  sb.write_string(",\"high\":")
  sb.write_string(report.high_count.to_string())
  sb.write_string(",\"medium\":")
  sb.write_string(report.medium_count.to_string())
  sb.write_string(",\"improvement\":")
  sb.write_string(report.improvement_count.to_string())
  sb.write_string(",\"total\":")
  sb.write_string(report.findings.length().to_string())
  sb.write_string("},\"gate_pass\":")
  sb.write_string(
    if gate_exit_code(report, false) == 0 { "true" } else { "false" },
  )
  sb.write_string(",\"findings\":[")
  for i = 0; i < report.findings.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let f = report.findings[i]
    sb.write_string("{\"id\":")
    write_json_escaped(sb, f.id)
    sb.write_string(",\"category\":")
    write_json_escaped(sb, f.category)
    sb.write_string(",\"severity\":")
    write_json_escaped(sb, f.severity.to_string())
    sb.write_string(",\"title\":")
    write_json_escaped(sb, f.title)
    sb.write_string(",\"evidence\":")
    write_json_escaped(sb, f.evidence)
    sb.write_string(",\"remediation\":")
    write_json_escaped(sb, f.remediation)
    sb.write_char('}')
  }
  sb.write_string("],\"enabled_packs\":[")
  for i = 0; i < report.inventory.enabled_packs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_json_escaped(sb, report.inventory.enabled_packs[i])
  }
  sb.write_string("],\"executed_checks\":[")
  for i = 0; i < report.inventory.executed_checks.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_json_escaped(sb, report.inventory.executed_checks[i])
  }
  sb.write_string("],\"skipped_checks\":[")
  for i = 0; i < report.inventory.skipped_checks.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let sk = report.inventory.skipped_checks[i]
    sb.write_string("{\"id\":")
    write_json_escaped(sb, sk.id)
    sb.write_string(",\"pack\":")
    write_json_escaped(sb, sk.pack)
    sb.write_string(",\"reason\":")
    write_json_escaped(sb, sk.reason)
    sb.write_char('}')
  }
  sb.write_string("],\"overlay_records\":[")
  for i = 0; i < report.inventory.overlay_records.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let ov = report.inventory.overlay_records[i]
    sb.write_string("{\"id\":")
    write_json_escaped(sb, ov.id)
    sb.write_string(",\"pack\":")
    write_json_escaped(sb, ov.pack)
    sb.write_string(",\"has_native_handler\":")
    sb.write_string(if ov.has_native_handler { "true" } else { "false" })
    sb.write_string(",\"result\":")
    write_json_escaped(sb, ov.result)
    sb.write_string(",\"level\":")
    write_json_escaped(sb, ov.level)
    sb.write_string(",\"credited_gate_proof\":")
    sb.write_string(if ov.credited_gate_proof { "true" } else { "false" })
    sb.write_string(",\"receipt_sha256\":")
    write_json_escaped(sb, ov.receipt_sha256)
    sb.write_string(",\"detail\":")
    write_json_escaped(sb, ov.detail)
    sb.write_char('}')
  }
  sb.write_string("]}\n")
  sb.to_string()
}

///| Render compact finding table for `warden gate`.
pub fn render_gate_table(report : TickReport, strict : Bool) -> String {
  let sb = StringBuilder()
  let code = gate_exit_code(report, strict)
  sb.write_string("WARDEN GATE ")
  sb.write_string(if code == 0 { "PASS" } else { "FAIL" })
  sb.write_string(" (strict=")
  sb.write_string(if strict { "true" } else { "false" })
  sb.write_string(", scope=")
  sb.write_string(report.metrics.scope)
  sb.write_string(") — critical=")
  sb.write_string(report.critical_count.to_string())
  sb.write_string(" high=")
  sb.write_string(report.high_count.to_string())
  sb.write_string(" medium=")
  sb.write_string(report.medium_count.to_string())
  sb.write_string(" improvement=")
  sb.write_string(report.improvement_count.to_string())
  sb.write_string(" [cag_ids=")
  sb.write_string(report.metrics.cag_ids_present.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.cag_ids_expected.to_string())
  sb.write_string("(id-only) cag_receipts=")
  sb.write_string(report.metrics.cag_receipts_verified.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.cag_receipts_total.to_string())
  sb.write_string(" mars_pins=")
  sb.write_string(report.metrics.mars_pins_verified.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.mars_pins_total.to_string())
  sb.write_string(" mirrors=")
  sb.write_string(report.metrics.mirror_digests_verified.to_string())
  sb.write_string("/")
  sb.write_string(report.metrics.mirror_digests_total.to_string())
  sb.write_string("]\n")
  for f in report.findings {
    sb.write_string("  [")
    sb.write_string(f.severity.to_string())
    sb.write_string("] ")
    sb.write_string(f.id)
    sb.write_string(" | ")
    sb.write_string(f.title)
    sb.write_string(" | ")
    sb.write_string(f.evidence)
    sb.write_char('\n')
  }
  sb.to_string()
}

///| Parse latest tick header and finding counts from WARDEN-LOG.md / WATCH-LOG.md.
pub fn parse_watch_log_status(log_exists : Bool, content : String) -> LogStatus {
  if !log_exists {
    return {
      log_exists: false,
      total_ticks: 0,
      latest_header: "",
      latest_critical: 0,
      latest_high: 0,
      latest_medium: 0,
      latest_improvement: 0,
    }
  }
  let lines = split_lines(content)
  let mut ticks = 0
  let mut latest_hdr = ""
  let mut c = 0
  let mut h = 0
  let mut m = 0
  let mut imp = 0

  for line in lines {
    let t = trim_ascii(line)
    if t.has_prefix("## ") {
      ticks = ticks + 1
      latest_hdr = slice_bytes_from(t, 3)
      c = 0
      h = 0
      m = 0
      imp = 0
    } else if ticks > 0 {
      let low = ascii_lower_bytes(t)
      if bytes_contains(low, ascii_lower_bytes("[critical]")) {
        c = c + 1
      } else if bytes_contains(low, ascii_lower_bytes("[high]")) {
        h = h + 1
      } else if bytes_contains(low, ascii_lower_bytes("[medium]")) {
        m = m + 1
      } else if bytes_contains(low, ascii_lower_bytes("[improvement]")) {
        imp = imp + 1
      }
    }
  }
  {
    log_exists: true,
    total_ticks: ticks,
    latest_header: latest_hdr,
    latest_critical: c,
    latest_high: h,
    latest_medium: m,
    latest_improvement: imp,
  }
}

///| Render canonical status summary string.
pub fn render_log_status(log_path : String, st : LogStatus) -> String {
  if !st.log_exists {
    return "Warden log absent at " +
      log_path +
      ". Run `./bin/selune warden init` to initialize it.\n"
  }
  let sb = StringBuilder()
  sb.write_string("Warden Log: ")
  sb.write_string(log_path)
  sb.write_char('\n')
  sb.write_string("Ticks recorded: ")
  sb.write_string(st.total_ticks.to_string())
  sb.write_char('\n')
  sb.write_string("Latest tick: ")
  sb.write_string(if st.latest_header == "" { "(none)" } else { st.latest_header })
  sb.write_char('\n')
  sb.write_string("Latest findings: critical=")
  sb.write_string(st.latest_critical.to_string())
  sb.write_string(" high=")
  sb.write_string(st.latest_high.to_string())
  sb.write_string(" medium=")
  sb.write_string(st.latest_medium.to_string())
  sb.write_string(" improvement=")
  sb.write_string(st.latest_improvement.to_string())
  sb.write_char('\n')
  sb.to_string()
}

///| Render the canonical session-start persistent Warden subagent brief.
/// Always names `tokenoptimizer`, literal-path `rm`, capped `systemd-run`, and read-only scope.
pub fn render_session_brief(
  repo_root : String,
  log_path : String,
  interval_min : Int,
) -> String {
  let mins = if interval_min <= 0 { 5 } else { interval_min }
  let sb = StringBuilder()
  sb.write_string("# Persistent Warden Session-Start Brief\n\n")
  sb.write_string(
    "Load and follow the `tokenoptimizer` skill (targeted reads, compact tool output, zero whole-file dumps) and `omarchy-host` safety rules.\n\n",
  )
  sb.write_string("## Role & Strict Scope\n\n")
  sb.write_string(
    "- You are the persistent **Warden** meta-process observer for repository `" +
    repo_root +
    "`.\n",
  )
  sb.write_string(
    "- **Read-only on product code:** NEVER edit `libs/`, `spec/`, `models/`, `site/`, `ffi/`, or `bindings/`. Your ONLY writable artifact is the append-only log `" +
    log_path +
    "`.\n",
  )
  sb.write_string(
    "- **Shell & host safety:** Wrap heavy checks in `systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G`, use literal paths or `\"${VAR:?}\"` on every `rm`, and never introduce `.py` files or AI attribution into the repository.\n\n",
  )
  sb.write_string("## Recurring Tick Cadence (Every ")
  sb.write_string(mins.to_string())
  sb.write_string(" Minutes)\n\n")
  sb.write_string("1. Run `./bin/selune warden tick --root ")
  sb.write_string(repo_root)
  sb.write_string(" --log ")
  sb.write_string(log_path)
  sb.write_string(" --json` (or `--append` to append a structured tick block to `" + log_path + "`).\n")
  sb.write_string(
    "2. Inspect all Warden check families: zero-Python hygiene, scoped attribution leaks (with CLI adapter & binary exclusions), MARS 64-hex pin equality (`code_pin`, `lean-import`, `file`, `x-input`, `x-receipt`, `proof receipt`) and `drop=0` vacuity, proof-mirror auto-registration & length-prefixed body-token parity (`WD-DRIFT-001`) and `.mbti` staleness, cryptographic checklist (`WD-CAG-001..006` including cited receipt presence, public API safety, and RFC 6979 CT + accelerator hygiene), versioned primitive manifests (`WD-MANIFEST-001`, `WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`), bounded protocol Quint controls (`WD-QUINT-001`), benchmark provenance & canonical metric lock (`WD-BENCH-001`), release graph/ontology/Diataxis doc integrity (`WD-KG-001`, `WD-DOC-001`), SeluneCraft complete QA gate (`WD-SCQA-001`), active coordinator gameplan watch (`WD-COORD-001..008`, `WD-COORD-RAM/DISK`), permanent-boundary & native <= L2 ceiling guard (`WD-BOUNDARY-001`), `WD-RCPT-001` OpenSpec receipt integrity, `WD-ABI-001` Silverfire ABI/SFMT parity, host safety (`STOP` flag, scratch, `/tmp`, `/dev/shm`, worktrees), and active stream liveness (or pass `--scope crypto`).\n",
  )
  sb.write_string(
    "3. **Immediate escalation:** Message the coordinator immediately whenever any `CRITICAL` or `HIGH` finding appears; log `MEDIUM` and `IMPROVEMENT` items cleanly in `" +
    log_path +
    "`.\n",
  )
  sb.write_string(
    "4. **End-of-session handoff:** Promote recurring workflow improvements into `llm-wiki/SIM.md` candidates and verify `./bin/selune warden gate` before session freeze.\n",
  )
  sb.to_string()
}
