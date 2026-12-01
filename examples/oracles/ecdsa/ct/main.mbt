// CLI entrypoint for the Selune ECDSA native constant-time evidence harness.

///|
fn parse_int_or_default(s : String, fallback : Int) -> Int {
  let bytes = @utf8.encode(s)
  if bytes.length() == 0 {
    return fallback
  }
  let mut start = 0
  let mut neg = false
  if bytes[0] == b'-' {
    neg = true
    start = 1
  }
  if start >= bytes.length() {
    return fallback
  }
  let mut acc = 0
  for i = start; i < bytes.length(); i = i + 1 {
    let b = bytes[i]
    if b < b'0' || b > b'9' {
      return fallback
    }
    acc = acc * 10 + (b.to_int() - b'0'.to_int())
  }
  if neg {
    -acc
  } else {
    acc
  }
}

///|
fn split_csv_nonempty(s : String) -> Array[String] {
  let out : Array[String] = []
  if s.length() == 0 {
    return out
  }
  let bytes = @utf8.encode(s)
  let mut cur : Array[Byte] = []
  for i = 0; i < bytes.length(); i = i + 1 {
    let b = bytes[i]
    if b == b',' {
      if !cur.is_empty() {
        out.push(@utf8.decode_lossy(Bytes::from_array(cur)))
        cur = []
      }
    } else {
      cur.push(b)
    }
  }
  if !cur.is_empty() {
    out.push(@utf8.decode_lossy(Bytes::from_array(cur)))
  }
  out
}

///|
fn main {
  let args = @env.args()
  let mut out_path = ""
  let mut samples = 20000
  let mut warmup = 1000
  let mut req_pin_cpu = -1
  let mut probe_only = false

  let mut repo_root_arg = ""
  let mut toolchain_version = "moonbit-native-dev"
  let mut build_flags : Array[String] = [
    "moon build --release --target native",
  ]
  let mut branch_tool_name = "objdump-aarch64-disasm-cfg-and-dudect"
  let mut branch_leak_count = 0
  let mut branch_notes = "Static disassembly CFG audit via objdump -d + empirical dudect timing"
  let mut checked_instructions : Array[String] = [
    "udiv", "sdiv", "mul", "umulh", "smulh", "madd", "msub", "csel",
  ]
  let mut flagged_instructions : Array[String] = []
  let mut inspected_symbols : Array[String] = []

  let mut i = 1
  while i < args.length() {
    let flag = args[i]
    if flag == "--source-digest" || flag == "--binary-digest" {
      abort(
        "refused caller-supplied " +
        flag +
        ": source_digest and binary_digest are strictly tool-computed from on-disk crypto sources and /proc/self/exe",
      )
    } else if flag == "--probe-only" {
      probe_only = true
      i = i + 1
    } else if i + 1 < args.length() {
      let val = args[i + 1]
      if flag == "--out" {
        out_path = val
      } else if flag == "--repo-root" {
        repo_root_arg = val
      } else if flag == "--samples" {
        samples = parse_int_or_default(val, 20000)
      } else if flag == "--warmup" {
        warmup = parse_int_or_default(val, 1000)
      } else if flag == "--pin-cpu" {
        req_pin_cpu = parse_int_or_default(val, -1)
      } else if flag == "--toolchain-version" {
        toolchain_version = val
      } else if flag == "--build-flags" {
        build_flags = split_csv_nonempty(val)
      } else if flag == "--branch-tool" {
        branch_tool_name = val
      } else if flag == "--branch-leaks" {
        branch_leak_count = parse_int_or_default(val, 0)
      } else if flag == "--branch-notes" {
        branch_notes = val
      } else if flag == "--checked-insns" {
        checked_instructions = split_csv_nonempty(val)
      } else if flag == "--flagged-insns" {
        flagged_instructions = split_csv_nonempty(val)
      } else if flag == "--inspected-symbols" {
        inspected_symbols = split_csv_nonempty(val)
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }

  let repo_root = match resolve_repo_root(repo_root_arg) {
    Ok(r) => r
    Err(msg) => abort("failed to resolve repo root for source_digest: " + msg)
  }
  let (source_digest, source_files_hashed) = match
    compute_canonical_source_digest(repo_root) {
    Ok(v) => v
    Err(msg) => abort("failed to compute canonical source_digest: " + msg)
  }
  let argv0 = if args.length() > 0 { args[0] } else { "" }
  let (binary_digest, binary_sha256) = match compute_self_binary_digest(argv0) {
    Ok(v) => v
    Err(msg) => abort("failed to compute self binary_digest: " + msg)
  }

  let mut actual_pinned_cpu = -1
  if req_pin_cpu >= 0 {
    if pin_cpu(req_pin_cpu) {
      actual_pinned_cpu = req_pin_cpu
    }
  }

  let hw = probe_hardware()
  if probe_only {
    println(
      "PROBE host=" +
      hw.hostname +
      " arch=" +
      hw.machine +
      " kernel=" +
      hw.kernel_release +
      " cntfrq_hz=" +
      hw.cntfrq_hz.to_string() +
      " hwcap_dit=" +
      hw.hwcap_dit.to_string() +
      " pstate_dit=" +
      hw.pstate_dit.to_string() +
      " cpu=" +
      hw.current_cpu.to_string() +
      " source_digest=" +
      source_digest +
      " binary_digest=" +
      binary_digest +
      " source_files=" +
      source_files_hashed.length().to_string(),
    )
    return
  }

  let suite = run_full_ct_suite(warmup, samples)
  let audit : BinaryAuditInput = {
    source_digest,
    binary_digest,
    binary_sha256,
    source_files_hashed,
    toolchain_version,
    build_flags,
    branch_tool_name,
    branch_leak_count,
    branch_notes,
    checked_instructions,
    flagged_instructions,
    inspected_symbols,
    pinned_cpu: actual_pinned_cpu,
  }
  let eval = build_and_validate_receipt(hw, suite, audit)
  let json = render_receipt_json(hw, suite, audit, eval)

  // Print concise honest measurement summary to stdout.
  println(
    "DIGESTS source_digest=" +
    source_digest +
    " binary_digest=" +
    binary_digest +
    " binary_sha256=" +
    binary_sha256 +
    " source_files=" +
    source_files_hashed.length().to_string(),
  )
  println(
    "HOST=" +
    hw.hostname +
    " ARCH=" +
    hw.machine +
    " CNTFRQ_HZ=" +
    hw.cntfrq_hz.to_string() +
    " HWCAP_DIT=" +
    hw.hwcap_dit.to_string() +
    " PSTATE_DIT=" +
    hw.pstate_dit.to_string() +
    " PINNED_CPU=" +
    actual_pinned_cpu.to_string(),
  )
  for m in suite.shipped_ct {
    println(
      "SHIPPED " +
      m.name +
      " raw=" +
      m.stats.raw_samples.to_string() +
      " cropped=" +
      m.stats.cropped_samples.to_string() +
      " reps=" +
      m.inner_reps.to_string() +
      " |t|=" +
      format_milli_decimal(m.stats.abs_t_milli_ceil) +
      " (t_milli=" +
      m.stats.t_milli_signed.to_string() +
      ") p95_ticks=" +
      m.stats.p95_cutoff.to_string() +
      " wall_ms=" +
      (m.wall_ns / 1_000_000UL).to_string(),
    )
  }
  println(
    "BASELINE " +
    suite.clean_baseline.name +
    " cropped=" +
    suite.clean_baseline.stats.cropped_samples.to_string() +
    " |t|=" +
    format_milli_decimal(suite.clean_baseline.stats.abs_t_milli_ceil),
  )
  println(
    "POSITIVE_CONTROL " +
    suite.positive_control.name +
    " cropped=" +
    suite.positive_control.stats.cropped_samples.to_string() +
    " |t|_floor=" +
    format_milli_decimal(suite.positive_control.stats.abs_t_milli_floor) +
    " detected=" +
    eval.receipt.timing.positive_control_detected.to_string(),
  )
  match eval.verdict {
    @core.ConstantTimeGateVerdict::Admitted =>
      println(
        "VERDICT=Admitted max_shipped_|t|=" +
        format_milli_decimal(eval.max_shipped_abs_t_milli) +
        " (" +
        eval.max_shipped_primitive +
        ")",
      )
    @core.ConstantTimeGateVerdict::Rejected(code, reasons) => {
      let mut rs = ""
      for idx = 0; idx < reasons.length(); idx = idx + 1 {
        if idx > 0 {
          rs = rs + ","
        }
        rs = rs + rejection_reason_str(reasons[idx])
      }
      println(
        "VERDICT=Rejected code=" +
        code.code().to_string() +
        " reasons=" +
        rs +
        " max_shipped_|t|=" +
        format_milli_decimal(eval.max_shipped_abs_t_milli),
      )
    }
  }

  if out_path.length() > 0 {
    if !write_text_file_atomic(out_path, json) {
      abort("failed to write receipt JSON to " + out_path)
    }
    println("WROTE_RECEIPT=" + out_path)
  } else {
    println(json)
  }
}
